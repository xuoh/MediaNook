import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/text_encoding.dart';
import '../../../domain/datasources/video_enhancements_service.dart';
import '../../../domain/entities/video_player_entities.dart';
import '../local/subtitle_font_session.dart';
import 'windows_proxy_resolver.dart';

/// Implements local sidecar subtitle discovery (with CJK encoding auto-detection),
/// OpenSubtitles REST API v1 + custom online subtitle search/download, and
/// non-destructive sidecar saving.
class LocalAndOnlineSubtitleClient implements SubtitleService {
  LocalAndOnlineSubtitleClient({this.followSystemProxy = true});

  final bool followSystemProxy;

  @override
  SubtitleFontSession createFontSession() => LocalSubtitleFontSession();

  static const Duration _timeout = Duration(seconds: 15);
  static const Set<String> supportedSubtitleExtensions = {
    '.srt',
    '.ass',
    '.ssa',
    '.vtt',
    '.sub',
  };

  HttpClient _createHttpClient(String? httpProxy) {
    final client = HttpClient()..connectionTimeout = _timeout;
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    return client;
  }

  static String? _detectLanguageHint(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.contains('chs&eng') ||
        lower.contains('sc&en') ||
        lower.contains('双语') ||
        lower.contains('bilingual')) {
      return '中英双语';
    }
    if (lower.contains('.chs.') ||
        lower.contains('.sc.') ||
        lower.contains('.zh-cn') ||
        lower.contains('.zh_cn') ||
        lower.contains('简体') ||
        lower.contains('简中') ||
        lower.contains('.zh.')) {
      return '简体中文';
    }
    if (lower.contains('.cht.') ||
        lower.contains('.tc.') ||
        lower.contains('.zh-tw') ||
        lower.contains('.zh-hk') ||
        lower.contains('繁体') ||
        lower.contains('繁體')) {
      return '繁体中文';
    }
    if (lower.contains('.jpn.') ||
        lower.contains('.ja.') ||
        lower.contains('.jp.') ||
        lower.contains('日文') ||
        lower.contains('日语')) {
      return '日本語';
    }
    if (lower.contains('.eng.') ||
        lower.contains('.en.') ||
        lower.contains('english') ||
        lower.contains('英文')) {
      return 'English';
    }
    return null;
  }

  @override
  Future<List<LocalSubtitleFile>> discoverLocalSubtitles(
    String nativeVideoPath,
  ) async {
    final videoFile = File(nativeVideoPath);
    final dir = videoFile.parent;
    if (!await dir.exists()) return const [];

    final videoStemLower =
        p.basenameWithoutExtension(videoFile.path).toLowerCase();
    final dirsToScan = <Directory>[dir];
    for (final subFolder in const ['Subs', 'Subtitles', 'sub', 'subs']) {
      final subDir = Directory(p.join(dir.path, subFolder));
      if (await subDir.exists()) {
        dirsToScan.add(subDir);
      }
    }

    final found = <LocalSubtitleFile>[];
    final seen = <String>{};

    for (final scanDir in dirsToScan) {
      try {
        await for (final entity in scanDir.list(recursive: false)) {
          if (entity is! File) continue;
          final ext = p.extension(entity.path).toLowerCase();
          if (!supportedSubtitleExtensions.contains(ext)) continue;
          final normPath = p.normalize(entity.path);
          if (!seen.add(normPath.toLowerCase())) continue;

          final name = p.basename(entity.path);
          final stemLower = p.basenameWithoutExtension(name).toLowerCase();
          final exactStem = stemLower == videoStemLower ||
              stemLower.startsWith('$videoStemLower.') ||
              stemLower.startsWith('${videoStemLower}_') ||
              stemLower.startsWith('$videoStemLower-');
          final langHint = _detectLanguageHint(name);
          final label = langHint != null ? '$langHint · $name' : name;

          found.add(
            LocalSubtitleFile(
              nativePath: normPath,
              fileName: name,
              displayLabel: label,
              format: ext.replaceFirst('.', ''),
              languageHint: langHint,
              isExactStemMatch: exactStem,
            ),
          );
        }
      } catch (_) {}
    }

    // Sort: exact filename stem match first, then Chinese subtitles, then alpha.
    found.sort((a, b) {
      if (a.isExactStemMatch != b.isExactStemMatch) {
        return a.isExactStemMatch ? -1 : 1;
      }
      final aZh = (a.languageHint ?? '').contains('中') ? 0 : 1;
      final bZh = (b.languageHint ?? '').contains('中') ? 0 : 1;
      if (aZh != bZh) return aZh.compareTo(bZh);
      return a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase());
    });
    return found;
  }

  @override
  Future<String?> readLocalSubtitleText(String nativeSubtitlePath) async {
    final file = File(nativeSubtitlePath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return TextEncodingDetector.decodeBytes(bytes).text;
  }

  @override
  Future<List<OnlineSubtitleCandidate>> searchOnlineSubtitles({
    required String query,
    String? language,
    required VideoPlayerSettings playerSettings,
    String? httpProxy,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];
    if (!playerSettings.hasOpenSubtitlesKey &&
        !playerSettings.hasCustomSubtitleApi) {
      throw StateError('NO_SUBTITLE_PROVIDER');
    }

    final results = <OnlineSubtitleCandidate>[];
    String? lastError;

    if (playerSettings.hasOpenSubtitlesKey) {
      try {
        results.addAll(
          await _searchOpenSubtitles(
            query: cleanQuery,
            language: language,
            apiKey: playerSettings.openSubtitlesApiKey.trim(),
            httpProxy: httpProxy,
          ),
        );
      } catch (e) {
        lastError = '$e';
      }
    }

    if (playerSettings.hasCustomSubtitleApi) {
      try {
        results.addAll(
          await _searchCustomSubtitleApi(
            query: cleanQuery,
            language: language,
            endpointUrl: playerSettings.customSubtitleApiUrl.trim(),
            httpProxy: httpProxy,
          ),
        );
      } catch (e) {
        lastError = '$e';
      }
    }

    if (results.isEmpty && lastError != null) {
      throw StateError(lastError);
    }
    return results;
  }

  @override
  Future<DownloadedSubtitlePayload?> downloadOnlineSubtitle({
    required OnlineSubtitleCandidate candidate,
    required VideoPlayerSettings playerSettings,
    String? httpProxy,
  }) async {
    if (candidate.provider == 'opensubtitles' && candidate.fileId != null) {
      final apiKey = playerSettings.openSubtitlesApiKey.trim();
      if (apiKey.isEmpty) {
        throw StateError('OpenSubtitles API Key is required to download.');
      }
      final downloadUri =
          Uri.parse('https://api.opensubtitles.com/api/v1/download');
      final client = _createHttpClient(httpProxy);
      String? fileLink;
      String suggestedName = '${candidate.title}.${candidate.format}';
      try {
        final req = await client.postUrl(downloadUri).timeout(_timeout);
        req.headers.contentType = ContentType.json;
        req.headers.set('Api-Key', apiKey);
        req.headers.set('Accept', 'application/json');
        req.headers.set('User-Agent', 'MediaNook v2.6');
        final payload = utf8.encode(jsonEncode({'file_id': candidate.fileId}));
        req.headers.contentLength = payload.length;
        req.add(payload);
        final resp = await req.close().timeout(_timeout);
        final raw = await _readBytes(resp);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw StateError('OpenSubtitles download failed (HTTP ${resp.statusCode})');
        }
        final decoded = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        fileLink = decoded['link'] as String?;
        final fn = decoded['file_name'] as String?;
        if (fn != null && fn.trim().isNotEmpty) suggestedName = fn.trim();
      } finally {
        client.close(force: true);
      }
      if (fileLink == null || fileLink.isEmpty) return null;
      return _downloadDirectSubtitleUrl(
        url: fileLink,
        fallbackFormat: candidate.format,
        suggestedName: suggestedName,
        httpProxy: httpProxy,
      );
    }

    if (candidate.downloadUrl.trim().isEmpty) return null;
    return _downloadDirectSubtitleUrl(
      url: candidate.downloadUrl.trim(),
      fallbackFormat: candidate.format,
      suggestedName: '${candidate.title}.${candidate.format}',
      httpProxy: httpProxy,
    );
  }

  @override
  Future<String> saveSubtitleBesideVideo({
    required String nativeVideoPath,
    required String fileName,
    required String content,
  }) async {
    final videoFile = File(nativeVideoPath);
    final dir = videoFile.parent;
    await dir.create(recursive: true);

    final sanitized = fileName
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .trim();
    final ext = p.extension(sanitized).isNotEmpty
        ? p.extension(sanitized).toLowerCase()
        : '.srt';
    final videoStem = p.basenameWithoutExtension(videoFile.path);
    final baseStem = p.basenameWithoutExtension(sanitized).isNotEmpty
        ? '$videoStem.${p.basenameWithoutExtension(sanitized)}'
        : '$videoStem.online';

    // Non-destructive atomic creation: NEVER overwrite an existing file.
    var attempt = 0;
    while (true) {
      final candidateName =
          attempt == 0 ? '$baseStem$ext' : '$baseStem-$attempt$ext';
      final target = File(p.join(dir.path, candidateName));
      try {
        await target.create(exclusive: true);
        await target.writeAsString(content, encoding: utf8);
        return target.path;
      } on PathExistsException {
        attempt++;
        if (attempt > 99) {
          throw StateError('Unable to allocate unique subtitle filename.');
        }
      }
    }
  }

  Future<List<OnlineSubtitleCandidate>> _searchOpenSubtitles({
    required String query,
    String? language,
    required String apiKey,
    String? httpProxy,
  }) async {
    final params = <String, String>{'query': query};
    if (language != null && language.trim().isNotEmpty && language != 'all') {
      params['languages'] = language.trim();
    }
    final uri = Uri.https('api.opensubtitles.com', '/api/v1/subtitles', params);
    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.getUrl(uri).timeout(_timeout);
      req.headers.set('Api-Key', apiKey);
      req.headers.set('Accept', 'application/json');
      req.headers.set('User-Agent', 'MediaNook v2.6');
      final resp = await req.close().timeout(_timeout);
      final raw = await _readBytes(resp);
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        throw StateError('OpenSubtitles API Key 无效或未授权 (HTTP ${resp.statusCode})');
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('OpenSubtitles 搜索失败 (HTTP ${resp.statusCode})');
      }
      final decoded = jsonDecode(utf8.decode(raw));
      if (decoded is! Map<String, dynamic>) return const [];
      final data = decoded['data'];
      if (data is! List) return const [];

      final out = <OnlineSubtitleCandidate>[];
      for (final row in data) {
        if (row is! Map) continue;
        final attrs = row['attributes'];
        if (attrs is! Map) continue;
        final files = attrs['files'];
        if (files is! List || files.isEmpty || files.first is! Map) continue;
        final firstFile = files.first as Map;
        final fileId = (firstFile['file_id'] as num?)?.toInt();
        if (fileId == null) continue;
        final fileName = firstFile['file_name']?.toString() ?? '';
        final release = attrs['release']?.toString() ?? fileName;
        final ext = p.extension(fileName).replaceFirst('.', '').toLowerCase();
        out.add(
          OnlineSubtitleCandidate(
            id: row['id']?.toString() ?? '$fileId',
            title: fileName.isNotEmpty ? fileName : release,
            language: attrs['language']?.toString() ?? 'unknown',
            format: ext.isNotEmpty ? ext : 'srt',
            provider: 'opensubtitles',
            fileId: fileId,
            downloadCount: (attrs['download_count'] as num?)?.toInt(),
            rating: (attrs['ratings'] as num?)?.toDouble(),
            releaseName: release,
          ),
        );
      }
      return out;
    } finally {
      client.close(force: true);
    }
  }

  Future<List<OnlineSubtitleCandidate>> _searchCustomSubtitleApi({
    required String query,
    String? language,
    required String endpointUrl,
    String? httpProxy,
  }) async {
    final lang = (language == null || language == 'all') ? '' : language.trim();
    var urlStr = endpointUrl;
    if (urlStr.contains('{query}')) {
      urlStr = urlStr
          .replaceAll('{query}', Uri.encodeComponent(query))
          .replaceAll('{lang}', Uri.encodeComponent(lang));
    } else {
      final sep = urlStr.contains('?') ? '&' : '?';
      urlStr = '$urlStr${sep}query=${Uri.encodeComponent(query)}'
          '${lang.isNotEmpty ? '&lang=${Uri.encodeComponent(lang)}' : ''}';
    }

    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.getUrl(Uri.parse(urlStr)).timeout(_timeout);
      req.headers.set('Accept', 'application/json');
      req.headers.set('User-Agent', 'MediaNook/2.6');
      final resp = await req.close().timeout(_timeout);
      final raw = await _readBytes(resp);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('自定义字幕源请求失败 (HTTP ${resp.statusCode})');
      }
      final decoded = jsonDecode(TextEncodingDetector.decodeBytes(raw).text);
      final List<dynamic>? list = decoded is List
          ? decoded
          : (decoded is Map
              ? (decoded['results'] ?? decoded['data'] ?? decoded['subtitles'])
                  as List<dynamic>?
              : null);
      if (list == null) return const [];
      final out = <OnlineSubtitleCandidate>[];
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        if (item is! Map) continue;
        final url = (item['url'] ?? item['downloadUrl'] ?? item['link'] ?? '')
            .toString()
            .trim();
        if (url.isEmpty) continue;
        final title = (item['title'] ?? item['name'] ?? 'Subtitle ${i + 1}')
            .toString()
            .trim();
        final fmt = (item['format'] ??
                p.extension(title).replaceFirst('.', ''))
            .toString()
            .toLowerCase();
        out.add(
          OnlineSubtitleCandidate(
            id: (item['id'] ?? 'custom_$i').toString(),
            title: title,
            language: (item['language'] ?? item['lang'] ?? 'unknown').toString(),
            format: fmt.isNotEmpty ? fmt : 'srt',
            provider: 'custom',
            downloadUrl: url,
            downloadCount: (item['downloads'] as num?)?.toInt(),
            rating: (item['rating'] as num?)?.toDouble(),
            releaseName: item['release']?.toString(),
          ),
        );
      }
      return out;
    } finally {
      client.close(force: true);
    }
  }

  Future<DownloadedSubtitlePayload?> _downloadDirectSubtitleUrl({
    required String url,
    required String fallbackFormat,
    required String suggestedName,
    String? httpProxy,
  }) async {
    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(_timeout);
      req.headers.set('User-Agent', 'MediaNook/2.6');
      final resp = await req.close().timeout(_timeout);
      final raw = await _readBytes(resp);
      if (resp.statusCode < 200 || resp.statusCode >= 300 || raw.isEmpty) {
        return null;
      }

      // Auto-extract if the online provider returned a zipped subtitle package.
      if (raw.length >= 4 &&
          raw[0] == 0x50 &&
          raw[1] == 0x4B &&
          raw[2] == 0x03 &&
          raw[3] == 0x04) {
        try {
          final archive = ZipDecoder().decodeBytes(raw);
          for (final entry in archive) {
            if (!entry.isFile) continue;
            final ext = p.extension(entry.name).toLowerCase();
            if (supportedSubtitleExtensions.contains(ext)) {
              final bytes = Uint8List.fromList(entry.content as List<int>);
              return DownloadedSubtitlePayload(
                content: TextEncodingDetector.decodeBytes(bytes).text,
                format: ext.replaceFirst('.', ''),
                suggestedFileName: p.basename(entry.name),
              );
            }
          }
        } catch (_) {}
      }

      final text = TextEncodingDetector.decodeBytes(raw).text;
      final fmt = fallbackFormat.isNotEmpty ? fallbackFormat : 'srt';
      return DownloadedSubtitlePayload(
        content: text,
        format: fmt,
        suggestedFileName: suggestedName,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> _readBytes(HttpClientResponse resp) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp.timeout(_timeout)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }
}
