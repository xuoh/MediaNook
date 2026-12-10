import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../core/utils/text_encoding.dart';
import '../../../core/utils/video_title_cleaner.dart';
import '../../../domain/datasources/video_enhancements_service.dart';
import '../../../domain/entities/video_player_entities.dart';
import '../../parsers/danmaku_parser.dart';
import 'windows_proxy_resolver.dart';

/// Implements local & online custom-source danmaku loading (DandanPlay v2 API,
/// generic custom JSON/XML API templates, direct URLs, and local `.xml`/`.ass`
/// files).
class HttpDanmakuClient implements DanmakuService {
  HttpDanmakuClient({this.followSystemProxy = true});

  final bool followSystemProxy;

  static const Duration _connectTimeout = Duration(seconds: 20);
  static const Duration _requestTimeout = Duration(seconds: 35);
  static const Duration _commentTimeout = Duration(seconds: 60);
  static const int _isolateParseThresholdBytes = 64 * 1024;
  static const int _dandanHashBytes = 16 * 1024 * 1024; // 16 MB per DandanPlay spec

  static final RegExp _sxxExxPattern = RegExp(
    r'(?:^|[\s._\-])S(\d{1,2})E(\d{1,4})(?:$|[\s._\-])',
    caseSensitive: false,
  );
  static final RegExp _explicitEpisodePattern = RegExp(
    r'(?:第\s*(\d{1,4})\s*[集话話期回]|(?:^|[\s._\-])EP?\s*(\d{1,4})(?:$|[\s._\-]))',
    caseSensitive: false,
  );
  static final RegExp _videoExtPattern = RegExp(
    r'\.(mkv|mp4|avi|mov|wmv|flv|webm|m4v|ts|m2ts)$',
    caseSensitive: false,
  );
  static final RegExp _nonWordDigitPattern = RegExp(r'[\s._\-\[\]()【】（）\d]+');
  static final RegExp _trailingSeparatorsPattern = RegExp(r'[\s._\-:：]+$');

  HttpClient _createHttpClient(String? httpProxy) {
    final client = HttpClient()..connectionTimeout = _connectTimeout;
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    return client;
  }

  /// Normalizes a local filename or online `"WorkTitle 第05集"` title into a
  /// DandanPlay-friendly `fileName` string (converting CJK/EP episode markers
  /// into `S01E05.mp4` and stripping online stream quality suffixes).
  static String buildDandanMatchFileName({
    required String fallbackTitle,
    String? localFileName,
  }) {
    final rawLocal = localFileName?.trim() ?? '';
    final rawFallback = fallbackTitle.trim();
    final extMatch = _videoExtPattern.firstMatch(rawLocal);
    final ext = extMatch?.group(0) ?? '.mp4';

    if (rawLocal.isNotEmpty) {
      final localSe = _sxxExxPattern.firstMatch(rawLocal);
      if (localSe != null) {
        final prefix = rawLocal
            .substring(0, localSe.start)
            .replaceAll(_nonWordDigitPattern, '');
        if (prefix.length >= 2) {
          return rawLocal;
        }
      }
    }

    final localStem =
        rawLocal.isEmpty ? '' : rawLocal.replaceFirst(_videoExtPattern, '');
    final localHasMeaningfulTitle =
        localStem.replaceAll(_explicitEpisodePattern, '')
            .replaceAll(_nonWordDigitPattern, '')
            .length >= 2;
    final sourceText =
        rawFallback.isNotEmpty ? rawFallback : (localHasMeaningfulTitle ? localStem : rawLocal);
    if (sourceText.isEmpty) return rawLocal;

    final seMatch = _sxxExxPattern.firstMatch(sourceText);
    if (seMatch != null) {
      final season = int.tryParse(seMatch.group(1) ?? '') ?? 1;
      final ep = int.tryParse(seMatch.group(2) ?? '') ?? 1;
      final prefixRaw = sourceText
          .substring(0, seMatch.start)
          .replaceFirst(_trailingSeparatorsPattern, '')
          .trim();
      final base = prefixRaw.isNotEmpty
          ? prefixRaw
          : cleanVideoTitleForScrape(sourceText).query;
      if (base.isNotEmpty) {
        return '$base S${season.toString().padLeft(2, '0')}'
            'E${ep.toString().padLeft(2, '0')}$ext';
      }
    }

    final epMatch = _explicitEpisodePattern.firstMatch(sourceText);
    if (epMatch != null) {
      final epStr = epMatch.group(1) ?? epMatch.group(2) ?? '';
      final ep = int.tryParse(epStr);
      if (ep != null && ep > 0) {
        final prefixRaw = sourceText
            .substring(0, epMatch.start)
            .replaceAll(RegExp(r'(\[[^\]]*\]|【[^】]*】|\([^\)]*\)|（[^）]*）)'), ' ')
            .replaceFirst(_trailingSeparatorsPattern, '')
            .replaceAll(RegExp(r'\s{2,}'), ' ')
            .trim();
        final cleanedPrefix = prefixRaw.isNotEmpty
            ? prefixRaw
            : cleanVideoTitleForScrape(sourceText).query;
        if (cleanedPrefix.isNotEmpty) {
          return '$cleanedPrefix S01E${ep.toString().padLeft(2, '0')}$ext';
        }
      }
    }

    if (rawLocal.isNotEmpty && localHasMeaningfulTitle) {
      return rawLocal;
    }

    final cleaned = cleanVideoTitleForScrape(sourceText).query.trim();
    return cleaned.isNotEmpty ? cleaned : sourceText;
  }

  /// Extracts an explicit episode number (e.g. from `"第05集"`, `"S01E05"`,
  /// `"EP05"`) for prioritizing matching episode candidates in picker lists.
  static int? extractEpisodeNumberHint(String title) {
    final se = _sxxExxPattern.firstMatch(title);
    if (se != null) {
      return int.tryParse(se.group(2) ?? '');
    }
    final ep = _explicitEpisodePattern.firstMatch(title);
    if (ep != null) {
      return int.tryParse(ep.group(1) ?? ep.group(2) ?? '');
    }
    return null;
  }

  static List<DanmakuComment> _decodeAndParseDanmakuBytes(
    Uint8List bytes,
    String? sourceName,
  ) {
    if (bytes.isEmpty) return const [];
    final decoded = TextEncodingDetector.decodeBytes(bytes);
    return DanmakuParser.parseAny(decoded.text, sourceName: sourceName);
  }

  static Future<List<DanmakuComment>> _parseBytesAsync(
    Uint8List bytes, {
    String? sourceName,
  }) async {
    if (bytes.isEmpty) return const [];
    if (bytes.length >= _isolateParseThresholdBytes) {
      return Isolate.run(
        () => _decodeAndParseDanmakuBytes(bytes, sourceName),
      );
    }
    return _decodeAndParseDanmakuBytes(bytes, sourceName);
  }

  @override
  Future<List<DanmakuComment>> loadLocalDanmakuFile(String nativeFilePath) async {
    final file = File(nativeFilePath);
    if (!await file.exists()) return const [];
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return const [];
    return _parseBytesAsync(bytes, sourceName: p.basename(nativeFilePath));
  }

  @override
  Future<({String fileName, List<DanmakuComment> comments})?>
      findAutoSidecarDanmaku(String nativeVideoPath) async {
    final videoFile = File(nativeVideoPath);
    final dir = videoFile.parent;
    if (!await dir.exists()) return null;
    final stem = p.basenameWithoutExtension(videoFile.path);
    final candidates = [
      '$stem.xml',
      '$stem.danmaku.xml',
      '$stem.danmaku.json',
      '$stem.danmaku.ass',
    ];
    for (final name in candidates) {
      final f = File(p.join(dir.path, name));
      if (await f.exists()) {
        final comments = await loadLocalDanmakuFile(f.path);
        if (comments.isNotEmpty) {
          return (fileName: name, comments: comments);
        }
      }
    }
    return null;
  }

  @override
  Future<List<DanmakuMatchCandidate>> matchVideoFile({
    required String nativeVideoPath,
    required String fallbackTitle,
    required List<DanmakuSourceConfig> sources,
    String? httpProxy,
    bool allowSearchFallback = true,
  }) async {
    final enabled = sources
        .where((s) => s.enabled && s.baseUrl.trim().isNotEmpty)
        .toList();
    if (enabled.isEmpty) return const [];

    final trimmedPath = nativeVideoPath.trim();
    final file = trimmedPath.isEmpty ? null : File(trimmedPath);
    final exists = file != null && await file.exists();
    final localName = exists ? p.basename(file.path) : null;
    final fileName = buildDandanMatchFileName(
      fallbackTitle: fallbackTitle,
      localFileName: localName,
    );
    final fileSize = exists ? await file.length() : 0;
    final fileHash = exists && fileSize > 0 ? await _computeFirst16MbMd5(file) : '';

    final results = <DanmakuMatchCandidate>[];
    Object? firstError;
    StackTrace? firstStack;
    var anySucceeded = false;

    for (final src in enabled) {
      try {
        if (src.apiType == DanmakuApiType.dandanplay) {
          final matched = await _matchDandanPlay(
            source: src,
            fileName: fileName,
            fileHash: fileHash,
            fileSize: fileSize,
            httpProxy: httpProxy,
          );
          anySucceeded = true;
          if (matched.isNotEmpty) {
            results.addAll(matched);
            continue;
          }
          if (!allowSearchFallback) continue;
          final cleaned = cleanVideoTitleForScrape(fallbackTitle).query;
          if (cleaned.isNotEmpty) {
            results.addAll(
              await _searchDandanPlay(
                source: src,
                query: cleaned,
                httpProxy: httpProxy,
              ),
            );
          }
        } else if (!allowSearchFallback) {
          continue;
        } else if (src.apiType == DanmakuApiType.genericApi) {
          final cleaned = cleanVideoTitleForScrape(fallbackTitle).query;
          results.addAll(
            await _searchGenericApi(
              source: src,
              query: cleaned.isNotEmpty ? cleaned : fallbackTitle,
              httpProxy: httpProxy,
            ),
          );
          anySucceeded = true;
        } else if (src.apiType == DanmakuApiType.directUrl) {
          final url = src.baseUrl
              .replaceAll('{title}', Uri.encodeComponent(fallbackTitle))
              .replaceAll('{query}', Uri.encodeComponent(fallbackTitle))
              .replaceAll('{episode}', '1');
          results.add(
            DanmakuMatchCandidate(
              episodeId: url,
              animeTitle: fallbackTitle,
              episodeTitle: src.name,
              sourceId: src.id,
              sourceName: src.name,
              commentUrl: url,
            ),
          );
          anySucceeded = true;
        }
      } catch (e, st) {
        firstError ??= e;
        firstStack ??= st;
      }
    }
    if (results.isEmpty && !anySucceeded && firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
    return results;
  }

  @override
  Future<List<DanmakuMatchCandidate>> searchEpisodes({
    required String query,
    required List<DanmakuSourceConfig> sources,
    String? httpProxy,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];
    final enabled = sources
        .where((s) => s.enabled && s.baseUrl.trim().isNotEmpty)
        .toList();
    if (enabled.isEmpty) return const [];

    final out = <DanmakuMatchCandidate>[];
    Object? firstError;
    StackTrace? firstStack;
    var anySucceeded = false;

    for (final src in enabled) {
      try {
        switch (src.apiType) {
          case DanmakuApiType.dandanplay:
            out.addAll(
              await _searchDandanPlay(
                source: src,
                query: cleanQuery,
                httpProxy: httpProxy,
              ),
            );
          case DanmakuApiType.genericApi:
            out.addAll(
              await _searchGenericApi(
                source: src,
                query: cleanQuery,
                httpProxy: httpProxy,
              ),
            );
          case DanmakuApiType.directUrl:
            final url = src.baseUrl
                .replaceAll('{title}', Uri.encodeComponent(cleanQuery))
                .replaceAll('{query}', Uri.encodeComponent(cleanQuery))
                .replaceAll('{episode}', '1');
            out.add(
              DanmakuMatchCandidate(
                episodeId: url,
                animeTitle: cleanQuery,
                episodeTitle: src.name,
                sourceId: src.id,
                sourceName: src.name,
                commentUrl: url,
              ),
            );
        }
        anySucceeded = true;
      } catch (e, st) {
        firstError ??= e;
        firstStack ??= st;
      }
    }
    if (out.isEmpty && !anySucceeded && firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
    return out;
  }

  @override
  Future<List<DanmakuComment>> fetchComments({
    required DanmakuMatchCandidate candidate,
    required DanmakuSourceConfig source,
    String? httpProxy,
  }) async {
    final String url;
    if (candidate.commentUrl != null && candidate.commentUrl!.isNotEmpty) {
      url = candidate.commentUrl!;
    } else if (source.apiType == DanmakuApiType.dandanplay) {
      final path = source.commentPath.trim().isNotEmpty
          ? source.commentPath
              .trim()
              .replaceAll('{id}', Uri.encodeComponent(candidate.episodeId))
          : '/api/v2/comment/${Uri.encodeComponent(candidate.episodeId)}?withRelated=true';
      url = path.startsWith('http') ? path : '${source.dandanPlayBaseUrl}$path';
    } else {
      final tpl = source.commentPath.trim().isNotEmpty
          ? source.commentPath.trim()
          : source.baseUrl.trim();
      final resolved =
          tpl.replaceAll('{id}', Uri.encodeComponent(candidate.episodeId));
      url = resolved.startsWith('http')
          ? resolved
          : '${source.normalizedBaseUrl}$resolved';
    }
    return fetchDirectUrl(
      url: url,
      headers: source.customHeaders,
      httpProxy: httpProxy,
    );
  }

  @override
  Future<List<DanmakuComment>> fetchDirectUrl({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) {
      throw StateError('Invalid danmaku URL: $url');
    }
    final bytes = await _getBytes(
      uri,
      headers: headers,
      httpProxy: httpProxy,
      timeout: _commentTimeout,
    );
    return _parseBytesAsync(bytes, sourceName: uri.host);
  }

  Future<List<DanmakuMatchCandidate>> _matchDandanPlay({
    required DanmakuSourceConfig source,
    required String fileName,
    required String fileHash,
    required int fileSize,
    String? httpProxy,
  }) async {
    final uri = Uri.parse('${source.dandanPlayBaseUrl}/api/v2/match');
    final respText = await _postJson(
      uri,
      headers: source.customHeaders,
      body: {
        'fileName': fileName,
        if (fileHash.isNotEmpty) 'fileHash': fileHash,
        if (fileSize > 0) 'fileSize': fileSize,
        'matchMode': fileHash.isNotEmpty ? 'hashAndFileName' : 'fileNameOnly',
      },
      httpProxy: httpProxy,
    );
    final decoded = jsonDecode(respText);
    if (decoded is! Map<String, dynamic>) return const [];
    final matches = decoded['matches'];
    if (matches is! List) return const [];
    final out = <DanmakuMatchCandidate>[];
    for (final m in matches) {
      if (m is! Map) continue;
      final epId = m['episodeId']?.toString() ?? '';
      if (epId.isEmpty) continue;
      out.add(
        DanmakuMatchCandidate(
          episodeId: epId,
          animeTitle: m['animeTitle']?.toString() ?? fileName,
          episodeTitle: m['episodeTitle']?.toString() ?? 'EP',
          sourceId: source.id,
          sourceName: source.name,
          shiftSec: (m['shift'] is num) ? (m['shift'] as num).toDouble() : 0.0,
          isDirectMatch: true,
        ),
      );
    }
    return out;
  }

  Future<List<DanmakuMatchCandidate>> _searchDandanPlay({
    required DanmakuSourceConfig source,
    required String query,
    String? httpProxy,
  }) async {
    final uri = Uri.parse(
      '${source.dandanPlayBaseUrl}/api/v2/search/episodes',
    ).replace(queryParameters: {'anime': query});
    final respText = await _getString(
      uri,
      headers: source.customHeaders,
      httpProxy: httpProxy,
    );
    final decoded = jsonDecode(respText);
    if (decoded is! Map<String, dynamic>) return const [];
    final animes = decoded['animes'];
    if (animes is! List) return const [];
    final out = <DanmakuMatchCandidate>[];
    for (final anime in animes) {
      if (anime is! Map) continue;
      final animeTitle = anime['animeTitle']?.toString() ?? query;
      final episodes = anime['episodes'];
      if (episodes is! List) continue;
      for (final ep in episodes) {
        if (ep is! Map) continue;
        final epId = ep['episodeId']?.toString() ?? '';
        if (epId.isEmpty) continue;
        out.add(
          DanmakuMatchCandidate(
            episodeId: epId,
            animeTitle: animeTitle,
            episodeTitle: ep['episodeTitle']?.toString() ?? 'EP',
            sourceId: source.id,
            sourceName: source.name,
          ),
        );
      }
    }
    return out;
  }

  Future<List<DanmakuMatchCandidate>> _searchGenericApi({
    required DanmakuSourceConfig source,
    required String query,
    String? httpProxy,
  }) async {
    final rawTemplate = source.searchPath.trim().isNotEmpty
        ? (source.searchPath.startsWith('http')
            ? source.searchPath.trim()
            : '${source.normalizedBaseUrl}${source.searchPath.trim()}')
        : source.baseUrl.trim();
    final urlStr = rawTemplate.contains('{query}')
        ? rawTemplate.replaceAll('{query}', Uri.encodeComponent(query))
        : (rawTemplate.contains('?')
            ? '$rawTemplate&query=${Uri.encodeComponent(query)}'
            : '$rawTemplate?query=${Uri.encodeComponent(query)}');

    final respText = await _getString(
      Uri.parse(urlStr),
      headers: source.customHeaders,
      httpProxy: httpProxy,
    );
    final decoded = jsonDecode(respText);
    final List<dynamic>? list = decoded is List
        ? decoded
        : (decoded is Map
            ? (decoded['results'] ?? decoded['data'] ?? decoded['episodes'] ?? decoded['matches'])
                as List<dynamic>?
            : null);
    if (list == null) return const [];
    final out = <DanmakuMatchCandidate>[];
    for (final item in list) {
      if (item is! Map) continue;
      final id = (item['episodeId'] ?? item['id'] ?? '').toString();
      final commentUrl =
          (item['commentUrl'] ?? item['danmakuUrl'] ?? item['url'])?.toString();
      if (id.isEmpty && (commentUrl == null || commentUrl.isEmpty)) continue;
      out.add(
        DanmakuMatchCandidate(
          episodeId: id.isNotEmpty ? id : commentUrl!,
          animeTitle:
              (item['animeTitle'] ?? item['title'] ?? query).toString(),
          episodeTitle:
              (item['episodeTitle'] ?? item['episode'] ?? '').toString(),
          sourceId: source.id,
          sourceName: source.name,
          commentUrl: commentUrl,
        ),
      );
    }
    return out;
  }

  Future<Uint8List> _getBytes(
    Uri uri, {
    Map<String, String> headers = const {},
    String? httpProxy,
    Duration timeout = _requestTimeout,
  }) async {
    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.getUrl(uri).timeout(_connectTimeout);
      req.headers.set('Accept', 'application/json, application/xml, text/xml, */*');
      req.headers.set('User-Agent', 'MediaNook/2.6');
      headers.forEach(req.headers.set);
      final resp = await req.close().timeout(timeout);
      final bytes = await _readResponseBytes(resp, timeout: timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('HTTP ${resp.statusCode}');
      }
      return bytes;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _getString(
    Uri uri, {
    Map<String, String> headers = const {},
    String? httpProxy,
    Duration timeout = _requestTimeout,
  }) async {
    final bytes = await _getBytes(
      uri,
      headers: headers,
      httpProxy: httpProxy,
      timeout: timeout,
    );
    return TextEncodingDetector.decodeBytes(bytes).text;
  }

  Future<String> _postJson(
    Uri uri, {
    Map<String, String> headers = const {},
    required Map<String, dynamic> body,
    String? httpProxy,
    Duration timeout = _requestTimeout,
  }) async {
    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.postUrl(uri).timeout(_connectTimeout);
      req.headers.contentType = ContentType.json;
      req.headers.set('Accept', 'application/json');
      req.headers.set('User-Agent', 'MediaNook/2.6');
      headers.forEach(req.headers.set);
      final encoded = utf8.encode(jsonEncode(body));
      req.headers.contentLength = encoded.length;
      req.add(encoded);
      final resp = await req.close().timeout(timeout);
      final bytes = await _readResponseBytes(resp, timeout: timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('HTTP ${resp.statusCode}');
      }
      return TextEncodingDetector.decodeBytes(bytes).text;
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> _readResponseBytes(
    HttpClientResponse resp, {
    required Duration timeout,
  }) async {
    Future<Uint8List> collect() async {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in resp.timeout(timeout)) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    }

    return collect().timeout(timeout);
  }

  /// Computes lowercase hex MD5 of the first 16 MB of [file] (DandanPlay match spec).
  static Future<String> _computeFirst16MbMd5(File file) async {
    final raf = await file.open(mode: FileMode.read);
    try {
      final total = math.min(await raf.length(), _dandanHashBytes);
      final data = await raf.read(total);
      return _md5Hex(data);
    } finally {
      await raf.close();
    }
  }

  /// Pure-Dart RFC 1321 MD5 implementation (zero external package overhead).
  static String _md5Hex(Uint8List message) {
    const s = <int>[
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ];
    const k = <int>[
      0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
      0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
      0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
      0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
      0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
      0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
      0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
      0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
      0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
      0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
      0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
      0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
      0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
      0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
      0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
      0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
    ];

    final bitLen = message.length * 8;
    final padLen = ((56 - ((message.length + 1) % 64)) + 64) % 64;
    final padded = Uint8List(message.length + 1 + padLen + 8);
    padded.setAll(0, message);
    padded[message.length] = 0x80;
    final bd = ByteData.sublistView(padded);
    bd.setUint32(padded.length - 8, bitLen & 0xFFFFFFFF, Endian.little);
    bd.setUint32(padded.length - 4, (bitLen ~/ 0x100000000) & 0xFFFFFFFF, Endian.little);

    var a0 = 0x67452301;
    var b0 = 0xefcdab89;
    var c0 = 0x98badcfe;
    var d0 = 0x10325476;

    final m = Uint32List(16);
    for (var offset = 0; offset < padded.length; offset += 64) {
      for (var i = 0; i < 16; i++) {
        m[i] = bd.getUint32(offset + i * 4, Endian.little);
      }
      var a = a0;
      var b = b0;
      var c = c0;
      var d = d0;
      for (var i = 0; i < 64; i++) {
        int f;
        int g;
        if (i < 16) {
          f = (b & c) | ((~b) & d);
          g = i;
        } else if (i < 32) {
          f = (d & b) | ((~d) & c);
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = b ^ c ^ d;
          g = (3 * i + 5) % 16;
        } else {
          f = c ^ (b | (~d));
          g = (7 * i) % 16;
        }
        f = (f + a + k[i] + m[g]) & 0xFFFFFFFF;
        a = d;
        d = c;
        c = b;
        final shift = s[i];
        final rot = ((f << shift) | (f >>> (32 - shift))) & 0xFFFFFFFF;
        b = (b + rot) & 0xFFFFFFFF;
      }
      a0 = (a0 + a) & 0xFFFFFFFF;
      b0 = (b0 + b) & 0xFFFFFFFF;
      c0 = (c0 + c) & 0xFFFFFFFF;
      d0 = (d0 + d) & 0xFFFFFFFF;
    }

    final out = ByteData(16)
      ..setUint32(0, a0, Endian.little)
      ..setUint32(4, b0, Endian.little)
      ..setUint32(8, c0, Endian.little)
      ..setUint32(12, d0, Endian.little);
    final hex = StringBuffer();
    for (var i = 0; i < 16; i++) {
      hex.write(out.getUint8(i).toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }
}
