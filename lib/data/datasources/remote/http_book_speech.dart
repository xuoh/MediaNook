import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../domain/datasources/book_speech.dart';
import 'windows_proxy_resolver.dart';

export '../../../domain/datasources/book_speech.dart'
    show LegadoSpeechRule, SpeechRequest;

class HttpBookSpeech implements BookSpeechBackend, RemoteSpeechDiscoveryService {
  HttpBookSpeech(this.proxy);
  final String? proxy;

  static const _maxRedirects = 5;
  static const _redirectCodes = {301, 302, 303, 307, 308};

  @override
  Future<List<String>> voices() async => [];

  Future<({int statusCode, Object? json, String? error})> _getJson(
    Uri startUri,
    String apiKey,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    WindowsProxyResolver.configureHttpClient(client, manualProxy: proxy);
    var timedOut = false;
    final timer = Timer(const Duration(seconds: 12), () {
      timedOut = true;
      client.close(force: true);
    });

    var currentUri = startUri;
    final headers = <String, String>{
      'Accept': 'application/json',
      if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}',
    };

    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final request = await client.getUrl(currentUri);
        request.followRedirects = false;
        headers.forEach(request.headers.set);
        final response = await request.close();

        if (_redirectCodes.contains(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.trim().isEmpty) {
            return (
              statusCode: response.statusCode,
              json: null,
              error:
                  'HTTP ${response.statusCode} redirect missing Location (${currentUri.host})',
            );
          }
          if (hop == _maxRedirects) {
            return (
              statusCode: response.statusCode,
              json: null,
              error: 'Too many redirects (${currentUri.host})',
            );
          }
          final nextUri = SpeechRequest.validateEndpoint(
            currentUri.resolve(location.trim()).toString(),
          );
          final crossOrigin =
              nextUri.scheme != currentUri.scheme ||
              nextUri.host != currentUri.host ||
              nextUri.port != currentUri.port;
          if (crossOrigin) {
            headers.removeWhere(
              (key, _) => key.toLowerCase() == 'authorization',
            );
          }
          currentUri = nextUri;
          continue;
        }

        final bodyBytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (bodyBytes.length + chunk.length > 2 * 1024 * 1024) {
            return (
              statusCode: response.statusCode,
              json: null,
              error: 'Discovery response too large (${currentUri.host})',
            );
          }
          bodyBytes.add(chunk);
        }

        if (response.statusCode != 200) {
          final text = utf8.decode(bodyBytes.takeBytes(), allowMalformed: true);
          final detail = SpeechRequest.extractErrorDetail(text);
          return (
            statusCode: response.statusCode,
            json: null,
            error: detail != null
                ? 'HTTP ${response.statusCode} (${currentUri.host}): $detail'
                : 'HTTP ${response.statusCode} (${currentUri.host})',
          );
        }
        final text = utf8.decode(bodyBytes.takeBytes(), allowMalformed: true);
        return (statusCode: 200, json: jsonDecode(text), error: null);
      }
      return (
        statusCode: 0,
        json: null,
        error: 'Too many redirects (${currentUri.host})',
      );
    } on SocketException catch (e) {
      if (timedOut) {
        return (
          statusCode: 0,
          json: null,
          error: 'Request timed out (${currentUri.host})',
        );
      }
      return (
        statusCode: 0,
        json: null,
        error: 'Connection failed (${currentUri.host}): ${e.message}',
      );
    } on HttpException catch (e) {
      if (timedOut) {
        return (
          statusCode: 0,
          json: null,
          error: 'Request timed out (${currentUri.host})',
        );
      }
      return (
        statusCode: 0,
        json: null,
        error: 'Request failed (${currentUri.host}): ${e.message}',
      );
    } on FormatException {
      return (
        statusCode: 200,
        json: null,
        error: 'Invalid JSON response (${currentUri.host})',
      );
    } finally {
      timer.cancel();
      client.close(force: true);
    }
  }

  @override
  Future<SpeechCatalog> discover({
    required String endpoint,
    String apiKey = '',
  }) async {
    final validated = SpeechRequest.validateEndpoint(endpoint);
    if (SpeechRequest.isFishAudioEndpoint(validated)) {
      return _discoverFishAudio(endpoint, apiKey);
    }

    final base = SpeechRequest.deriveDiscoveryBase(endpoint);
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    final modelsUri = base.replace(path: '$basePath/models');
    final audioVoicesUri = base.replace(path: '$basePath/audio/voices');
    final voicesUri = base.replace(path: '$basePath/voices');

    final (modelsRes, audioVoicesRes) = await (
      _getJson(modelsUri, apiKey),
      _getJson(audioVoicesUri, apiKey),
    ).wait;

    var discoveredModels = modelsRes.error == null
        ? SpeechRequest.parseDiscoveredModels(modelsRes.json)
        : const <String>[];
    var parsedVoices = audioVoicesRes.error == null
        ? SpeechRequest.parseDiscoveredVoicesWithLabels(audioVoicesRes.json)
        : (voices: const <String>[], labels: const <String, String>{});

    String? voicesError = audioVoicesRes.error;
    if (parsedVoices.voices.isEmpty) {
      final altRes = await _getJson(voicesUri, apiKey);
      if (altRes.error == null) {
        parsedVoices = SpeechRequest.parseDiscoveredVoicesWithLabels(
          altRes.json,
        );
        voicesError = null;
      } else {
        voicesError ??= altRes.error;
      }
    }

    // If neither endpoint succeeded (e.g. invalid API key 401/403 or unreachable
    // server), surface the concrete failure instead of pretending presets came
    // from the server.
    if (modelsRes.error != null && parsedVoices.voices.isEmpty) {
      throw StateError(modelsRes.error ?? voicesError ?? 'Discovery failed');
    }

    final modelsFromServer = discoveredModels.isNotEmpty;
    final voicesFromServer = parsedVoices.voices.isNotEmpty;
    return SpeechCatalog(
      models: modelsFromServer
          ? discoveredModels
          : SpeechCatalog.openAiPresetModels,
      voices: voicesFromServer
          ? parsedVoices.voices
          : SpeechCatalog.openAiPresetVoices,
      voiceLabels: voicesFromServer ? parsedVoices.labels : const {},
      modelsFromServer: modelsFromServer,
      voicesFromServer: voicesFromServer,
    );
  }

  Future<SpeechCatalog> _discoverFishAudio(
    String endpoint,
    String apiKey,
  ) async {
    final origin = SpeechRequest.deriveFishAudioOrigin(endpoint);
    final basePath = origin.path.replaceFirst(RegExp(r'/+$'), '');
    final selfModelsUri = origin.replace(
      path: '$basePath/model',
      queryParameters: const {
        'self_only': 'true',
        'page_size': '50',
        'sort_by': 'task_count',
      },
    );
    final publicModelsUri = origin.replace(
      path: '$basePath/model',
      queryParameters: const {
        'page_size': '50',
        'sort_by': 'task_count',
      },
    );

    final (selfRes, publicRes) = await (
      _getJson(selfModelsUri, apiKey),
      _getJson(publicModelsUri, apiKey),
    ).wait;

    // Never silently ignore authentication failures on either endpoint.
    if (selfRes.statusCode == 401 || selfRes.statusCode == 403) {
      throw StateError(selfRes.error ?? 'HTTP ${selfRes.statusCode}');
    }
    if (publicRes.statusCode == 401 || publicRes.statusCode == 403) {
      throw StateError(publicRes.error ?? 'HTTP ${publicRes.statusCode}');
    }

    final combinedItems = <Object?>[];
    void collect(Object? json) {
      if (json is Map) {
        final items = json['items'] ?? json['data'];
        if (items is List) combinedItems.addAll(items);
      } else if (json is List) {
        combinedItems.addAll(json);
      }
    }

    if (selfRes.error == null) collect(selfRes.json);
    if (publicRes.error == null) collect(publicRes.json);

    var parsed = SpeechRequest.parseFishAudioVoices(combinedItems);

    if (selfRes.error != null && publicRes.error != null) {
      // Self-hosted Fish Speech servers may expose `/v1/references/list`
      // instead of the cloud `/model` catalog.
      if (selfRes.statusCode == 404 || publicRes.statusCode == 404) {
        final refListUri = origin.replace(path: '$basePath/v1/references/list');
        final refRes = await _getJson(refListUri, apiKey);
        if (refRes.error == null) {
          parsed = SpeechRequest.parseFishAudioVoices(refRes.json);
        } else {
          throw StateError(
            publicRes.error ?? selfRes.error ?? refRes.error ?? 'Discovery failed',
          );
        }
      } else {
        throw StateError(
          publicRes.error ?? selfRes.error ?? 'Discovery failed',
        );
      }
    }

    return SpeechCatalog(
      models: SpeechCatalog.fishAudioPresetModels,
      voices: parsed.voices,
      voiceLabels: parsed.labels,
      modelsFromServer: false,
      voicesFromServer: parsed.voices.isNotEmpty,
    );
  }

  @override
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  ) async {
    final spec = SpeechRequest.build(profile, text);
    if (token.cancelled) throw StateError('Cancelled');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    WindowsProxyResolver.configureHttpClient(client, manualProxy: proxy);

    var timedOut = false;
    void abort() => client.close(force: true);
    token.onCancel(abort);
    final timer = Timer(const Duration(seconds: 30), () {
      timedOut = true;
      abort();
    });

    var currentUri = spec.uri;
    var currentMethod = spec.method;
    var currentHeaders = Map<String, String>.from(spec.headers);
    var currentBody = spec.body;

    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final request = await client.openUrl(currentMethod, currentUri);
        request.followRedirects = false;
        currentHeaders.forEach(request.headers.set);
        if (currentBody != null) {
          final bodyBytes = utf8.encode(currentBody);
          request.contentLength = bodyBytes.length;
          request.add(bodyBytes);
        }
        final response = await request.close();

        if (_redirectCodes.contains(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw StateError(
              'HTTP ${response.statusCode} redirect missing Location (${currentUri.host})',
            );
          }
          if (hop == _maxRedirects) {
            throw StateError('Too many redirects (${currentUri.host})');
          }
          final nextUri = SpeechRequest.validateEndpoint(
            currentUri.resolve(location.trim()).toString(),
          );
          final crossOrigin =
              nextUri.scheme != currentUri.scheme ||
              nextUri.host != currentUri.host ||
              nextUri.port != currentUri.port;
          if (crossOrigin) {
            currentHeaders.removeWhere(
              (key, _) => key.toLowerCase() == 'authorization',
            );
          }
          if (response.statusCode == 303 ||
              ((response.statusCode == 301 || response.statusCode == 302) &&
                  currentMethod != 'GET' &&
                  currentMethod != 'HEAD')) {
            currentMethod = 'GET';
            currentBody = null;
            currentHeaders.removeWhere(
              (key, _) => key.toLowerCase() == 'content-type',
            );
          }
          currentUri = nextUri;
          continue;
        }

        if (response.statusCode != 200) {
          final errBytes = BytesBuilder(copy: false);
          await for (final chunk in response) {
            if (errBytes.length < 8192) {
              final remaining = 8192 - errBytes.length;
              errBytes.add(
                chunk.length <= remaining ? chunk : chunk.sublist(0, remaining),
              );
            }
          }
          final detail = SpeechRequest.extractErrorDetail(
            utf8.decode(errBytes.takeBytes(), allowMalformed: true),
          );
          throw StateError(
            detail != null
                ? 'HTTP ${response.statusCode} (${currentUri.host}): $detail'
                : 'HTTP ${response.statusCode} (${currentUri.host})',
          );
        }
        final mime = response.headers.contentType?.mimeType;
        if (mime != null &&
            !(mime.startsWith('audio/') ||
                mime == 'application/octet-stream' ||
                mime == 'binary/octet-stream' ||
                mime == 'application/ogg')) {
          await response.drain<void>();
          throw FormatException(
            'Expected audio response, got $mime (${currentUri.host})',
          );
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (bytes.length + chunk.length > 8 * 1024 * 1024) {
            throw FormatException('Audio exceeds 8 MiB (${currentUri.host})');
          }
          bytes.add(chunk);
        }
        if (bytes.isEmpty) {
          throw FormatException('Empty audio response (${currentUri.host})');
        }
        return bytes.takeBytes();
      }
      throw StateError('Too many redirects (${currentUri.host})');
    } on SocketException catch (e) {
      if (timedOut) {
        throw StateError('TTS request timed out after 30s (${currentUri.host})');
      }
      throw StateError(
        'TTS connection failed (${currentUri.host}): ${e.message}',
      );
    } on HttpException catch (e) {
      if (timedOut) {
        throw StateError('TTS request timed out after 30s (${currentUri.host})');
      }
      throw StateError('TTS request failed (${currentUri.host}): ${e.message}');
    } finally {
      timer.cancel();
      token.remove(abort);
      abort();
    }
  }
}
