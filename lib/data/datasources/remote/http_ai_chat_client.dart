import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../domain/datasources/ai_assistant_service.dart';
import '../../../domain/entities/ai_assistant_entities.dart';
import 'windows_proxy_resolver.dart';

/// OpenAI-compatible HTTP client supporting SSE chat completions with function
/// tool calling, `/models` discovery, and multipart `/audio/transcriptions` ASR.
class HttpAiChatClient implements AiChatService {
  const HttpAiChatClient();

  @override
  Stream<AiStreamDelta> streamChatCompletion({
    required AiModelProfile profile,
    required List<AiChatTurnMessage> messages,
    required List<Map<String, dynamic>> tools,
    String? httpProxy,
    bool followSystemProxy = true,
    bool Function()? isCancelled,
  }) async* {
    final uri = resolveOpenAiCompatibleUri(
      profile.baseUrl,
      '/chat/completions',
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25)
      ..idleTimeout = const Duration(seconds: 60);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );

    try {
      final request = await client.postUrl(uri);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'text/event-stream, application/json',
      );
      final apiKey = profile.apiKey.trim();
      if (apiKey.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      }

      final bodyMap = <String, dynamic>{
        'model': profile.model.trim(),
        'messages': [for (final m in messages) m.toOpenAiJson()],
        'temperature': profile.temperature,
        'stream': true,
        if (tools.isNotEmpty) 'tools': tools,
        if (tools.isNotEmpty) 'tool_choice': 'auto',
      };
      request.add(utf8.encode(jsonEncode(bodyMap)));

      final response = await request.close();
      final contentType =
          response.headers.contentType?.mimeType.toLowerCase() ?? '';

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final rawErr = await response.transform(utf8.decoder).join();
        final detail = _extractErrorDetail(rawErr);
        throw StateError(
          detail.isNotEmpty
              ? 'HTTP ${response.statusCode}: $detail'
              : 'HTTP ${response.statusCode} (${uri.host})',
        );
      }

      // Fallback when an OpenAI-compatible gateway returns a full JSON object
      // instead of text/event-stream (common on some tool-calling relays).
      if (contentType.contains('application/json')) {
        final rawBody = await response.transform(utf8.decoder).join();
        final decoded = jsonDecode(rawBody);
        if (decoded is Map<String, dynamic>) {
          if (decoded['error'] != null) {
            throw StateError(_extractErrorDetail(rawBody));
          }
          final choices = decoded['choices'];
          if (choices is List && choices.isNotEmpty && choices.first is Map) {
            final msg = (choices.first as Map)['message'];
            if (msg is Map) {
              final text = msg['content'] as String? ?? '';
              final parsedCalls = <AiToolCall>[];
              final rawCalls = msg['tool_calls'];
              if (rawCalls is List) {
                for (var i = 0; i < rawCalls.length; i++) {
                  final item = rawCalls[i];
                  if (item is Map<String, dynamic>) {
                    final parsed = AiToolCall.fromOpenAiJson(item);
                    parsedCalls.add(
                      parsed.id.isNotEmpty
                          ? parsed
                          : AiToolCall(
                              id: 'call_$i',
                              name: parsed.name,
                              argumentsJson: parsed.argumentsJson,
                            ),
                    );
                  }
                }
              }
              yield AiStreamDelta(
                textDelta: text,
                toolCalls: parsedCalls,
                isDone: true,
              );
              return;
            }
          }
        }
        yield const AiStreamDelta(isDone: true);
        return;
      }

      // Parse standard Server-Sent Events (`data: {...}\n\n`).
      final toolAccumulators = <int, _ToolCallAccumulator>{};
      final lines = response
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final rawLine in lines) {
        if (isCancelled?.call() == true) {
          client.close(force: true);
          return;
        }
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith(':')) continue;
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload.isEmpty) continue;
        if (payload == '[DONE]') break;

        Map<String, dynamic> chunk;
        try {
          final parsed = jsonDecode(payload);
          if (parsed is! Map<String, dynamic>) continue;
          chunk = parsed;
        } catch (_) {
          continue;
        }

        if (chunk['error'] != null) {
          throw StateError(_extractErrorDetail(payload));
        }

        final choices = chunk['choices'];
        if (choices is! List || choices.isEmpty || choices.first is! Map) {
          continue;
        }
        final firstChoice = choices.first as Map;
        final delta = firstChoice['delta'];
        if (delta is! Map) continue;

        final textPiece = delta['content'];
        if (textPiece is String && textPiece.isNotEmpty) {
          yield AiStreamDelta(textDelta: textPiece);
        }

        final deltaCalls = delta['tool_calls'];
        if (deltaCalls is List) {
          for (var pos = 0; pos < deltaCalls.length; pos++) {
            final tc = deltaCalls[pos];
            if (tc is! Map) continue;
            final idx = (tc['index'] as num?)?.toInt() ?? pos;
            final acc = toolAccumulators.putIfAbsent(
              idx,
              () => _ToolCallAccumulator(),
            );
            final id = tc['id'];
            if (id is String && id.isNotEmpty) {
              acc.id = id;
            }
            final fn = tc['function'];
            if (fn is Map) {
              final fnName = fn['name'];
              if (fnName is String && fnName.isNotEmpty) {
                acc.name.write(fnName);
              }
              final fnArgs = fn['arguments'];
              if (fnArgs is String && fnArgs.isNotEmpty) {
                acc.arguments.write(fnArgs);
              }
            }
          }
        }
      }

      if (isCancelled?.call() == true) return;

      final sortedKeys = toolAccumulators.keys.toList()..sort();
      final assembled = <AiToolCall>[];
      for (final idx in sortedKeys) {
        final acc = toolAccumulators[idx]!;
        final fnName = acc.name.toString().trim();
        if (fnName.isEmpty) continue;
        final rawArgs = acc.arguments.toString().trim();
        assembled.add(
          AiToolCall(
            id: acc.id.isNotEmpty ? acc.id : 'call_$idx',
            name: fnName,
            argumentsJson: rawArgs.isEmpty ? '{}' : rawArgs,
          ),
        );
      }

      yield AiStreamDelta(toolCalls: assembled, isDone: true);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<List<String>> fetchModels({
    required String baseUrl,
    required String apiKey,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final uri = resolveOpenAiCompatibleUri(baseUrl, '/models');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final cleanKey = apiKey.trim();
      if (cleanKey.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $cleanKey');
      }
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = _extractErrorDetail(body);
        throw StateError(
          detail.isNotEmpty
              ? 'HTTP ${response.statusCode}: $detail'
              : 'HTTP ${response.statusCode} (${uri.host})',
        );
      }
      final decoded = jsonDecode(body);
      final ids = <String>{};
      final list = decoded is Map<String, dynamic>
          ? (decoded['data'] ?? decoded['models'])
          : decoded;
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final rawId = (item['id'] ?? item['name'])?.toString().trim() ?? '';
            if (rawId.isNotEmpty) ids.add(rawId);
          } else if (item is String && item.trim().isNotEmpty) {
            ids.add(item.trim());
          }
        }
      }
      final sorted = ids.toList()..sort();
      return sorted;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<AiModelTestResult> testModelConnection({
    required AiModelProfile profile,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final sw = Stopwatch()..start();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    try {
      final uri = resolveOpenAiCompatibleUri(
        profile.baseUrl,
        '/chat/completions',
      );
      final request = await client.postUrl(uri);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final cleanKey = profile.apiKey.trim();
      if (cleanKey.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $cleanKey');
      }
      final payload = jsonEncode({
        'model': profile.model.trim(),
        'messages': const [
          {'role': 'user', 'content': 'Reply with only OK.'},
        ],
        'stream': false,
      });
      request.add(utf8.encode(payload));
      final response = await request.close().timeout(
        const Duration(seconds: 25),
      );
      final body = await response.transform(utf8.decoder).join();
      sw.stop();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = _extractErrorDetail(body);
        return AiModelTestResult(
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          error: detail.isNotEmpty
              ? 'HTTP ${response.statusCode}: $detail'
              : 'HTTP ${response.statusCode} (${uri.host})',
        );
      }
      var reply = '';
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['error'] != null) {
            return AiModelTestResult(
              ok: false,
              latencyMs: sw.elapsedMilliseconds,
              error: _extractErrorDetail(body),
            );
          }
          final choices = decoded['choices'];
          if (choices is List && choices.isNotEmpty && choices.first is Map) {
            final msg = (choices.first as Map)['message'];
            if (msg is Map && msg['content'] is String) {
              reply = (msg['content'] as String).trim();
            }
          }
        }
      } catch (_) {}
      return AiModelTestResult(
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        replyPreview: reply.length > 48 ? '${reply.substring(0, 48)}…' : reply,
      );
    } catch (e) {
      sw.stop();
      return AiModelTestResult(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: e.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String> transcribeAudio({
    required AiAsrConfig asr,
    required AiModelProfile? fallbackProfile,
    required Uint8List wavBytes,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final effectiveBase = asr.baseUrl.trim().isNotEmpty
        ? asr.baseUrl.trim()
        : (fallbackProfile?.baseUrl.trim() ?? '');
    if (effectiveBase.isEmpty) {
      throw const FormatException('ASR endpoint Base URL is not configured.');
    }
    final effectiveKey = asr.apiKey.trim().isNotEmpty
        ? asr.apiKey.trim()
        : (fallbackProfile?.apiKey.trim() ?? '');
    final model = asr.model.trim().isEmpty ? 'whisper-1' : asr.model.trim();
    final language = asr.language.trim();

    final uri = resolveOpenAiCompatibleUri(
      effectiveBase,
      '/audio/transcriptions',
    );
    final boundary =
        '----MediaNookAsr${DateTime.now().microsecondsSinceEpoch}';
    final builder = BytesBuilder(copy: false);

    void addField(String name, String value) {
      builder.add(
        utf8.encode(
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="$name"\r\n\r\n'
          '$value\r\n',
        ),
      );
    }

    addField('model', model);
    addField('response_format', 'json');
    if (language.isNotEmpty && language.toLowerCase() != 'auto') {
      addField('language', language);
    }

    builder.add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="recording.wav"\r\n'
        'Content-Type: audio/wav\r\n\r\n',
      ),
    );
    builder.add(wavBytes);
    builder.add(utf8.encode('\r\n--$boundary--\r\n'));

    final payloadBytes = builder.takeBytes();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    try {
      final request = await client.postUrl(uri);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (effectiveKey.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $effectiveKey',
        );
      }
      request.contentLength = payloadBytes.length;
      request.add(payloadBytes);

      final response = await request.close().timeout(
        const Duration(seconds: 45),
      );
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = _extractErrorDetail(body);
        throw StateError(
          detail.isNotEmpty
              ? 'ASR HTTP ${response.statusCode}: $detail'
              : 'ASR HTTP ${response.statusCode} (${uri.host})',
        );
      }
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final text = decoded['text'];
          if (text is String) return text.trim();
        }
      } catch (_) {
        // Some compatible endpoints return plain text directly.
      }
      return body.trim();
    } finally {
      client.close(force: true);
    }
  }

  static String _extractErrorDetail(String rawBody) {
    final trimmed = rawBody.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map && err['message'] is String) {
          return (err['message'] as String).trim();
        }
        if (err is String && err.trim().isNotEmpty) return err.trim();
        if (decoded['message'] is String) {
          return (decoded['message'] as String).trim();
        }
        if (decoded['detail'] is String) {
          return (decoded['detail'] as String).trim();
        }
      }
    } catch (_) {}
    return trimmed.length > 220 ? '${trimmed.substring(0, 220)}…' : trimmed;
  }
}

class _ToolCallAccumulator {
  String id = '';
  final StringBuffer name = StringBuffer();
  final StringBuffer arguments = StringBuffer();
}
