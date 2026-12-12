import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:win32/win32.dart';

import 'package:path/path.dart' as p;

import '../../domain/datasources/online_offline_cache_service.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../datasources/remote/windows_proxy_resolver.dart';
import 'secret_cipher.dart';

/// Disk-backed persistent offline cache for all four online media types
/// (`books`, `comics`, `videos`, `audios`) under `<dataDir>/online_offline_cache/`.
///
/// Uses SHA-256 deterministic keys and atomic temp-file rewrites so abrupt
/// process exits never leave corrupted manifests or partial media files.
class LocalOnlineOfflineCache implements OnlineOfflineCacheService {
  LocalOnlineOfflineCache({required String dataDirectoryPath})
      : _rootDirPath = p.join(dataDirectoryPath, 'online_offline_cache');

  final String _rootDirPath;

  String get _booksDir => p.join(_rootDirPath, 'books');
  String get _comicsDir => p.join(_rootDirPath, 'comics');
  String get _imagesDir => p.join(_rootDirPath, 'images');
  String get _videosDir => p.join(_rootDirPath, 'videos');
  String get _audiosDir => p.join(_rootDirPath, 'audios');

  static String _hashKey(String raw) =>
      sha256.convert(utf8.encode(raw)).toString();

  File _bookFile(String sourceUuid, String chapterUrl) =>
      File(p.join(_booksDir, '${_hashKey('$sourceUuid::$chapterUrl')}.json'));

  File _comicFile(String sourceUuid, String chapterUrl) =>
      File(p.join(_comicsDir, '${_hashKey('$sourceUuid::$chapterUrl')}.json'));

  File _imageFile(String imageUrl) =>
      File(p.join(_imagesDir, '${_hashKey(imageUrl)}.bin'));

  Directory _mediaStreamDir(
    MediaType mediaType,
    String sourceUuid,
    String chapterUrl,
  ) {
    final base = mediaType == MediaType.video ? _videosDir : _audiosDir;
    return Directory(p.join(base, _hashKey('$sourceUuid::$chapterUrl')));
  }

  File _mediaManifestFile(
    MediaType mediaType,
    String sourceUuid,
    String chapterUrl,
  ) =>
      File(
        p.join(
          _mediaStreamDir(mediaType, sourceUuid, chapterUrl).path,
          'manifest.json',
        ),
      );

  Future<void> _atomicWriteBytes(File target, List<int> bytes) async {
    final parent = target.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final tmp = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(target.path);
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<OnlineBookChapterContent?> readBookChapter({
    required String sourceUuid,
    required String chapterUrl,
  }) async {
    return _readBook(_bookFile(sourceUuid, chapterUrl));
  }

  Future<OnlineBookChapterContent?> _readBook(File file) async {
    try {
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      if (decoded is! Map<String, dynamic>) return null;
      final rawParas = decoded['paragraphs'];
      if (rawParas is! List || rawParas.any((p) => p is! String)) return null;
      final paragraphs = rawParas.cast<String>();
      if (!paragraphs.any((p) => p.trim().isNotEmpty)) return null;
      return OnlineBookChapterContent(
        title: decoded['title'] as String? ?? '',
        paragraphs: paragraphs,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeBookChapter({
    required String sourceUuid,
    required String chapterUrl,
    required OnlineBookChapterContent content,
  }) async {
    if (!content.paragraphs.any((p) => p.trim().isNotEmpty)) {
      throw const FormatException('Missing book content');
    }
    final payload = jsonEncode({
      'title': content.title,
      'paragraphs': content.paragraphs,
    });
    await _atomicWriteBytes(
      _bookFile(sourceUuid, chapterUrl),
      utf8.encode(payload),
    );
  }

  @override
  Future<Set<String>> listCachedBookChapterUrls({
    required String sourceUuid,
    required List<String> candidateUrls,
  }) async {
    final dir = Directory(_booksDir);
    if (!await dir.exists()) return const {};
    final out = <String>{};
    for (final url in candidateUrls) {
      if (await _readBook(_bookFile(sourceUuid, url)) != null) {
        out.add(url);
      }
    }
    return out;
  }

  @override
  Future<OnlineComicChapterPages?> readComicChapter({
    required String sourceUuid,
    required String chapterUrl,
  }) => _readComicManifest(_comicFile(sourceUuid, chapterUrl));

  Future<OnlineComicChapterPages?> _readComicManifest(File file) async {
    try {
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      if (decoded is! Map<String, dynamic>) return null;
      final rawUrls = decoded['imageUrls'];
      if (rawUrls is! List ||
          rawUrls.isEmpty ||
          rawUrls.any((u) => u is! String || u.trim().isEmpty)) {
        return null;
      }
      final urls = rawUrls.cast<String>();
      final headers = <String, String>{};
      final rawHeaders = decoded['headers'];
      if (rawHeaders is Map) {
        rawHeaders.forEach((k, v) {
          if (k is String && v is String) headers[k] = v;
        });
      }
      return OnlineComicChapterPages(
        title: decoded['title'] as String? ?? '',
        imageUrls: urls,
        headers: headers,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeComicChapter({
    required String sourceUuid,
    required String chapterUrl,
    required OnlineComicChapterPages pages,
  }) async {
    if (pages.imageUrls.isEmpty) return;
    final payload = jsonEncode({
      'title': pages.title,
      'imageUrls': pages.imageUrls,
      if (pages.headers.isNotEmpty) 'headers': pages.headers,
    });
    await _atomicWriteBytes(
      _comicFile(sourceUuid, chapterUrl),
      utf8.encode(payload),
    );
  }

  // Decode off the UI isolate and reuse a successful check while the same
  // file remains unchanged. An HTML error response can be non-empty too.
  final _verified = <String, (int, DateTime)>{};

  static Future<bool> _decodable(Uint8List bytes) async {
    if (bytes.isEmpty) return false;
    return Isolate.run(() {
      try {
        return img.decodeImage(bytes, frame: 0) != null;
      } catch (_) {
        return false;
      }
    });
  }

  Future<bool> _validImage(File file, [Uint8List? bytes]) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size <= 0) {
        return false;
      }
      final stamp = (stat.size, stat.modified);
      if (_verified[file.path] == stamp) return true;
      if (!await _decodable(bytes ?? await file.readAsBytes())) return false;
      _verified[file.path] = stamp;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Uint8List?> readComicImage(String imageUrl) async {
    final file = _imageFile(imageUrl);
    try {
      final bytes = await file.readAsBytes();
      return await _validImage(file, bytes) ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeComicImage(String imageUrl, Uint8List bytes) async {
    if (!await _decodable(bytes)) {
      throw const FormatException('Invalid comic image');
    }
    final file = _imageFile(imageUrl);
    await _atomicWriteBytes(file, bytes);
    final stat = await file.stat();
    _verified[file.path] = (stat.size, stat.modified);
  }

  Future<bool> _comicIsComplete(File manifest) async {
    final pages = await _readComicManifest(manifest);
    if (pages == null) return false;
    for (final url in pages.imageUrls.toSet()) {
      if (!await _validImage(_imageFile(url))) return false;
    }
    return true;
  }

  @override
  Future<Set<String>> listCachedComicChapterUrls({
    required String sourceUuid,
    required List<String> candidateUrls,
  }) async {
    final dir = Directory(_comicsDir);
    if (!await dir.exists()) return const {};
    final out = <String>{};
    for (final url in candidateUrls) {
      if (await _comicIsComplete(_comicFile(sourceUuid, url))) {
        out.add(url);
      }
    }
    return out;
  }

  @override
  Future<CachedMediaStreamRecord?> readCachedMediaStream({
    required String sourceUuid,
    required String chapterUrl,
    required MediaType mediaType,
  }) async {
    return _validatedStream(_mediaManifestFile(mediaType, sourceUuid, chapterUrl));
  }

  Future<Map<String, dynamic>?> _readStreamManifest(File manifest) async {
    try {
      final decoded = jsonDecode(await manifest.readAsString(encoding: utf8));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  // Used by the player, download queue, cache badges and storage statistics.
  // Older playlists have a total size but no per-part lengths.
  Future<CachedMediaStreamRecord?> _validatedStream(File manifest) async {
    try {
      final decoded = await _readStreamManifest(manifest);
      if (decoded == null) return null;
      final relEntry = decoded['entryFile'] as String? ?? '';
      final hls = decoded['isHls'] == true;
      if (hls ? relEntry != 'index.m3u8' : !RegExp(r'^media\.[a-z0-9]+$').hasMatch(relEntry)) {
        return null;
      }
      final entryFile = File(p.join(manifest.parent.path, relEntry));
      var size = await entryFile.length();
      if (size <= 0) return null;
      if (hls) {
        final text = await entryFile.readAsString();
        if (!text.trimLeft().startsWith('#EXTM3U')) return null;
        if (decoded['indexHash'] != null && decoded['indexHash'] != _hashKey(text)) {
          return null;
        }
        final parts = <String>{};
        var segments = 0;
        for (final raw in const LineSplitter().convert(text)) {
          final line = raw.trim();
          if (line.isEmpty) continue;
          if (line.startsWith('#EXT-X-KEY') || line.startsWith('#EXT-X-MAP')) {
            if (line.contains('METHOD=NONE')) continue;
            final key = _keyUriRegex.firstMatch(line)?.group(1);
            if (key == null || !_keyFile.hasMatch(key)) return null;
            parts.add(key);
          } else if (!line.startsWith('#')) {
            if (!_segmentFile.hasMatch(line)) return null;
            parts.add(line);
            segments++;
          }
        }
        final lengths = decoded['partSizes'] as Map?;
        if (segments == 0 || (lengths != null && lengths.length != parts.length)) {
          return null;
        }
        for (final name in parts) {
          final length = await File(p.join(manifest.parent.path, name)).length();
          if (length <= 0 || (lengths != null && lengths[name] != length)) return null;
          size += length;
        }
      }
      if (size != decoded['sizeBytes']) return null;
      return CachedMediaStreamRecord(
        localPath: entryFile.path,
        isHlsPlaylist: decoded['isHls'] as bool? ?? false,
        mimeType: decoded['mimeType'] as String? ?? '',
        lyrics: decoded['lyrics'] as String?,
        sizeBytes: (decoded['sizeBytes'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>> listCachedMediaStreamUrls({
    required String sourceUuid,
    required MediaType mediaType,
    required List<String> candidateUrls,
  }) async {
    final baseDir = Directory(
      mediaType == MediaType.video ? _videosDir : _audiosDir,
    );
    if (!await baseDir.exists()) return const {};
    final out = <String>{};
    for (final url in candidateUrls) {
      final file = _mediaManifestFile(mediaType, sourceUuid, url);
      if (await _validatedStream(file) != null) {
        out.add(url);
      }
    }
    return out;
  }

  HttpClient _buildHttpClient({
    String? httpProxy,
    bool followSystemProxy = true,
  }) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 25)
      ..autoUncompress = true;
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    return client;
  }

  Future<HttpClientResponse> _openGet(
    HttpClient client,
    Uri uri,
    Map<String, String> headers,
  ) async {
    var current = uri;
    for (var hops = 0; hops < 6; hops++) {
      final req = await client.getUrl(current);
      headers.forEach((k, v) {
        final lower = k.toLowerCase();
        if (lower == 'host' || lower == 'content-length') return;
        req.headers.set(k, v);
      });
      if (req.headers.value(HttpHeaders.userAgentHeader) == null) {
        req.headers.set(
          HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        );
      }
      req.followRedirects = false;
      final resp = await req.close();
      if (resp.statusCode >= 300 && resp.statusCode < 400) {
        final loc = resp.headers.value(HttpHeaders.locationHeader);
        await resp.drain<void>();
        if (loc == null || loc.trim().isEmpty) {
          throw HttpException('Redirect without Location', uri: current);
        }
        current = current.resolve(loc.trim());
        continue;
      }
      return resp;
    }
    throw HttpException('Too many redirects', uri: uri);
  }

  Future<Uint8List> _downloadBytes(
    HttpClient client,
    Uri uri,
    Map<String, String> headers, {
    void Function(int bytes)? onChunk,
  }) async {
    final resp = await _openGet(client, uri, headers);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      await resp.drain<void>();
      throw HttpException('HTTP ${resp.statusCode}', uri: uri);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp) {
      builder.add(chunk);
      onChunk?.call(chunk.length);
    }
    return builder.takeBytes();
  }

  /// Strips fake PNG/JPG header padding prepended before MPEG-TS sync byte `0x47`.
  static Uint8List _stripDisguisedTsHeader(Uint8List bytes) {
    if (bytes.length <= 188) return bytes;
    if (bytes[0] == 0x47 && bytes[188] == 0x47) return bytes;
    final limit = bytes.length - 376;
    final scanEnd = limit > 4096 ? 4096 : limit;
    for (var i = 1; i < scanEnd; i++) {
      if (bytes[i] == 0x47 &&
          bytes[i + 188] == 0x47 &&
          bytes[i + 376] == 0x47) {
        return Uint8List.sublistView(bytes, i);
      }
    }
    return bytes;
  }

  static String _guessMediaExtension(
    Uri uri,
    String mimeType,
    MediaType mediaType,
  ) {
    final pathLower = uri.path.toLowerCase();
    for (final ext in const [
      '.mp4',
      '.mkv',
      '.webm',
      '.mov',
      '.m4v',
      '.ts',
      '.mp3',
      '.flac',
      '.m4a',
      '.m4b',
      '.ogg',
      '.opus',
      '.wav',
      '.aac',
    ]) {
      if (pathLower.endsWith(ext)) return ext;
    }
    final mime = mimeType.toLowerCase();
    if (mime.contains('mp4')) return '.mp4';
    if (mime.contains('webm')) return '.webm';
    if (mime.contains('matroska')) return '.mkv';
    if (mime.contains('flac')) return '.flac';
    if (mime.contains('mpeg')) return '.mp3';
    if (mime.contains('ogg')) return '.ogg';
    if (mime.contains('wav')) return '.wav';
    return mediaType == MediaType.video ? '.mp4' : '.mp3';
  }

  @override
  Future<CachedMediaStreamRecord> downloadAndCacheMediaStream({
    required String sourceUuid,
    required String chapterUrl,
    required MediaType mediaType,
    required String streamUrl,
    Map<String, String> headers = const {},
    String? lyrics,
    String? httpProxy,
    bool followSystemProxy = true,
    bool Function()? isCancelled,
    void Function(int bytes, int expected)? onBytes,
    void Function(int completed, int total)? onParts,
  }) async {
    final targetUri = Uri.parse(streamUrl.trim());
    final dir = _mediaStreamDir(mediaType, sourceUuid, chapterUrl);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final client = _buildHttpClient(
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    try {
      final resp = await _openGet(client, targetUri, headers);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        await resp.drain<void>();
        throw HttpException('HTTP ${resp.statusCode}', uri: targetUri);
      }

      final mime = resp.headers.contentType?.mimeType ?? '';
      final urlLooksHls = targetUri.path.toLowerCase().contains('.m3u8');
      final mimeLooksHls = mime.toLowerCase().contains('mpegurl');

      if (urlLooksHls || mimeLooksHls) {
        final rawText = await resp.transform(utf8.decoder).join();
        if (rawText.trimLeft().startsWith('#EXTM3U')) {
          return await _cacheHlsPlaylist(
            client: client,
            playlistUri: targetUri,
            playlistText: rawText,
            headers: headers,
            dir: dir,
            mediaType: mediaType,
            sourceUuid: sourceUuid,
            chapterUrl: chapterUrl,
            lyrics: lyrics,
            isCancelled: isCancelled,
            onBytes: onBytes,
            onParts: onParts,
          );
        }
        throw const FormatException('Invalid HLS playlist');
      }

      // Direct stream (MP4 / MP3 / FLAC / etc.): stream straight to disk.
      final ext = _guessMediaExtension(targetUri, mime, mediaType);
      final mediaFile = File(p.join(dir.path, 'media$ext'));
      final tmpFile = File(
        '${mediaFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      final sink = tmpFile.openWrite();
      var totalBytes = 0;
      try {
        await for (final chunk in resp) {
          if (isCancelled?.call() == true) {
            throw StateError('Cancelled');
          }
          sink.add(chunk);
          totalBytes += chunk.length;
          onBytes?.call(chunk.length, resp.contentLength);
        }
        await sink.flush();
        await sink.close();
        if (totalBytes == 0) {
          throw StateError('Empty media stream response');
        }
        await tmpFile.rename(mediaFile.path);
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {}
        try {
          if (await tmpFile.exists()) await tmpFile.delete();
        } catch (_) {}
        rethrow;
      }

      return await _writeStreamManifest(
        mediaType: mediaType,
        sourceUuid: sourceUuid,
        chapterUrl: chapterUrl,
        entryFileName: 'media$ext',
        isHls: false,
        mimeType: mime,
        lyrics: lyrics,
        sizeBytes: totalBytes,
      );
    } finally {
      client.close(force: true);
    }
  }

  static final _keyUriRegex = RegExp(r'URI="([^"]+)"');
  static final _segmentFile = RegExp(r'^seg_\d+\.ts$');
  static final _keyFile = RegExp(r'^key_\d+\.bin$');

  Future<CachedMediaStreamRecord> _cacheHlsPlaylist({
    required HttpClient client,
    required Uri playlistUri,
    required String playlistText,
    required Map<String, String> headers,
    required Directory dir,
    required MediaType mediaType,
    required String sourceUuid,
    required String chapterUrl,
    String? lyrics,
    bool Function()? isCancelled,
    void Function(int bytes, int expected)? onBytes,
    void Function(int completed, int total)? onParts,
  }) async {
    var activeUri = playlistUri;
    var activeText = playlistText;

    // Resolve Master Playlist -> pick highest-bandwidth variant media playlist.
    if (activeText.contains('#EXT-X-STREAM-INF')) {
      final lines = const LineSplitter().convert(activeText);
      Uri? bestUri;
      var bestBw = -1;
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.startsWith('#EXT-X-STREAM-INF')) {
          final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(line);
          final bw = int.tryParse(bwMatch?.group(1) ?? '') ?? 0;
          for (var j = i + 1; j < lines.length; j++) {
            final next = lines[j].trim();
            if (next.isEmpty || next.startsWith('#')) continue;
            if (bw >= bestBw) {
              bestBw = bw;
              bestUri = activeUri.resolve(next);
            }
            break;
          }
        }
      }
      if (bestUri != null) {
        final variantBytes = await _downloadBytes(client, bestUri, headers);
        activeUri = bestUri;
        activeText = utf8.decode(variantBytes, allowMalformed: true);
      }
    }

    final lines = const LineSplitter().convert(activeText);
    final keyUrls = <String, String>{};
    final segmentTasks = <({int lineIdx, Uri uri, String fileName})>[];
    var segCounter = 0;
    var keyCounter = 0;

    final rewritten = List<String>.of(lines);
    if (!activeText.trimLeft().startsWith('#EXTM3U') ||
        activeText.contains('#EXT-X-STREAM-INF')) {
      throw const FormatException('Invalid HLS media playlist');
    }

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('#EXT-X-KEY') || trimmed.startsWith('#EXT-X-MAP')) {
        final m = _keyUriRegex.firstMatch(trimmed);
        if (m == null && !trimmed.contains('METHOD=NONE')) {
          throw const FormatException('Missing HLS resource URI');
        }
        if (m != null) {
          final rawKeyUri = m.group(1)!;
          final resolved = activeUri.resolve(rawKeyUri).toString();
          final localName = keyUrls.putIfAbsent(
            resolved,
            () => 'key_${keyCounter++}.bin',
          );
          rewritten[i] = trimmed.replaceFirst(
            'URI="$rawKeyUri"',
            'URI="$localName"',
          );
        }
        continue;
      }
      if (trimmed.startsWith('#')) continue;
      final segUri = activeUri.resolve(trimmed);
      final fileName =
          'seg_${(segCounter++).toString().padLeft(5, '0')}.ts';
      segmentTasks.add((lineIdx: i, uri: segUri, fileName: fileName));
      rewritten[i] = fileName;
    }

    if (segmentTasks.isEmpty) {
      throw StateError('HLS playlist contains zero media segments');
    }

    // Never reuse numbered segments across different variants/playlists.
    // Store only a fingerprint, not potentially signed network URLs.
    final manifest = File(p.join(dir.path, 'manifest.json'));
    final sourceHash = _hashKey(jsonEncode([activeUri.toString(), activeText]));
    final previous = await _readStreamManifest(manifest);
    final previousSizes = previous?['sourceHash'] == sourceHash &&
            previous?['partSizes'] is Map
        ? previous!['partSizes'] as Map
        : const {};
    final sizes = <String, int>{};

    Future<void> cachePart(String name, Uri uri, {bool segment = false}) async {
      if (isCancelled?.call() == true) throw StateError('Cancelled');
      final file = File(p.join(dir.path, name));
      final expected = previousSizes[name];
      if (expected is int && expected > 0 && (await file.stat()).size == expected) {
        sizes[name] = expected;
        return;
      }
      final raw = await _downloadBytes(
        client,
        uri,
        headers,
        onChunk: (bytes) => onBytes?.call(bytes, 0),
      );
      final bytes = segment ? _stripDisguisedTsHeader(raw) : raw;
      if (bytes.isEmpty) throw const FormatException('Empty HLS resource');
      await _atomicWriteBytes(file, bytes);
      sizes[name] = bytes.length;
    }

    // Keys and initialization data have the same retry semantics as segments.
    for (final entry in keyUrls.entries) {
      await cachePart(entry.value, Uri.parse(entry.key));
    }

    // Download media segments with bounded 3-way concurrency.
    var nextSeg = 0;
    var completedSegments = 0;
    Object? firstError;
    Future<void> worker() async {
      while (firstError == null) {
        if (isCancelled?.call() == true) {
          firstError ??= StateError('Cancelled');
          return;
        }
        if (nextSeg >= segmentTasks.length) return;
        final task = segmentTasks[nextSeg++];
        try {
          await cachePart(task.fileName, task.uri, segment: true);
          onParts?.call(++completedSegments, segmentTasks.length);
        } catch (e) {
          firstError ??= e;
          return;
        }
      }
    }

    await Future.wait([for (var w = 0; w < 3; w++) worker()]);
    if (firstError != null) {
      // A partial manifest has no entry file and cannot pass validation.
      await _atomicWriteBytes(manifest, utf8.encode(jsonEncode({
        'sourceHash': sourceHash,
        'partSizes': {...previousSizes, ...sizes},
      })));
      throw firstError!;
    }

    final indexText = '${rewritten.join('\n')}\n';
    final playlistBytes = utf8.encode(indexText);
    await _atomicWriteBytes(File(p.join(dir.path, 'index.m3u8')), playlistBytes);
    final totalBytes = sizes.values.fold<int>(playlistBytes.length, (a, b) => a + b);

    return _writeStreamManifest(
      mediaType: mediaType,
      sourceUuid: sourceUuid,
      chapterUrl: chapterUrl,
      entryFileName: 'index.m3u8',
      sourceHash: sourceHash,
      indexHash: _hashKey(indexText),
      partSizes: sizes,
      isHls: true,
      mimeType: 'application/vnd.apple.mpegurl',
      lyrics: lyrics,
      sizeBytes: totalBytes,
    );
  }

  Future<CachedMediaStreamRecord> _writeStreamManifest({
    required MediaType mediaType,
    required String sourceUuid,
    required String chapterUrl,
    required String entryFileName,
    required bool isHls,
    required String mimeType,
    String? lyrics,
    required int sizeBytes,
    String? sourceHash,
    String? indexHash,
    Map<String, int>? partSizes,
  }) async {
    final manifestFile = _mediaManifestFile(mediaType, sourceUuid, chapterUrl);
    final payload = jsonEncode({
      'entryFile': entryFileName,
      'isHls': isHls,
      'mimeType': mimeType,
      if (lyrics != null && lyrics.isNotEmpty) 'lyrics': lyrics,
      'sizeBytes': sizeBytes,
      'sourceHash': ?sourceHash,
      'indexHash': ?indexHash,
      'partSizes': ?partSizes,
    });
    await _atomicWriteBytes(manifestFile, utf8.encode(payload));
    return CachedMediaStreamRecord(
      localPath: p.join(manifestFile.parent.path, entryFileName),
      isHlsPlaylist: isHls,
      mimeType: mimeType,
      lyrics: lyrics,
      sizeBytes: sizeBytes,
    );
  }

  // Independent marker files allow concurrent chapter workers to update
  // failures without storing signed chapter URLs or overwriting each other.
  Directory _failures(OnlineWorkDetail detail) => Directory(p.join(
        _rootDirPath,
        'failures',
        _hashKey(jsonEncode([detail.source.uuid, detail.detailUrl])),
      ));

  @override
  Future<List<OnlineChapter>> failedChapters(OnlineWorkDetail detail) async {
    final dir = _failures(detail);
    if (!await dir.exists()) return const [];
    final keys = <String>{};
    await for (final file in dir.list(followLinks: false)) {
      if (file is File) keys.add(p.basename(file.path));
    }
    return [
      for (final chapter in detail.chapters)
        if (keys.remove(_hashKey(chapter.url))) chapter,
    ];
  }

  @override
  Future<void> setChapterFailure(
    OnlineWorkDetail detail,
    OnlineChapter chapter, {
    required bool failed,
  }) async {
    final marker = File(p.join(_failures(detail).path, _hashKey(chapter.url)));
    if (failed) {
      await marker.create(recursive: true);
      await File(
        p.join(
          _failures(detail).path,
          '.type-${detail.source.mediaType.value}',
        ),
      ).create();
    } else if (await marker.exists()) {
      await marker.delete();
    }
  }

  @override
  Future<void> clearFailures(OnlineWorkDetail detail) async {
    final dir = _failures(detail);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Directory get _tasks => Directory(p.join(_rootDirPath, 'tasks'));
  File _taskFile(String key) => File(p.join(_tasks.path, _hashKey(key)));

  Future<DownloadTask?> _readTask(File file) async {
    try {
      final json = jsonDecode(
        SecretCipher.unprotect(await file.readAsString()),
      );
      final task = DownloadTask.fromJson(json as Map<String, dynamic>);
      if (task.chapters.isNotEmpty &&
          p.basename(file.path) == _hashKey(task.key)) {
        return task;
      }
    } catch (_) {
      // A missing or unreadable task must not hide other downloads.
    }
    return null;
  }

  @override
  Future<DownloadTask?> loadTask(String key) => _readTask(_taskFile(key));

  @override
  Future<List<DownloadTask>> loadTasks() async {
    if (!await _tasks.exists()) return [];
    final tasks = <DownloadTask>[];
    await for (final file in _tasks.list(followLinks: false)) {
      if (file is! File || file.path.endsWith('.tmp')) continue;
      final task = await _readTask(file);
      if (task != null) tasks.add(task);
    }
    return tasks;
  }

  @override
  Future<void> saveTask(DownloadTask task) async {
    final payload = SecretCipher.protect(jsonEncode(task.toJson()));
    if (Platform.isWindows && !SecretCipher.isProtected(payload)) {
      throw StateError('Cannot protect local download task');
    }
    await _atomicWriteBytes(_taskFile(task.key), utf8.encode(payload));
  }

  @override
  Future<void> removeTask(String key) async {
    final file = _taskFile(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<int> taskBytes(DownloadTask task) async {
    var size = 0;
    final seen = <String>{};
    Future<void> count(File f) async {
      if (!seen.add(f.path) || f.path.endsWith('.tmp')) return;
      final stat = await f.stat();
      if (stat.type == FileSystemEntityType.file) size += stat.size;
    }

    for (final chapter in task.chapters) {
      final url = chapter.url;
      switch (task.mediaType) {
        case MediaType.book:
          await count(_bookFile(task.sourceUuid, url));
        case MediaType.comic:
          final file = _comicFile(task.sourceUuid, url);
          await count(file);
          final pages = await _readComicManifest(file);
          for (final image in pages?.imageUrls ?? const <String>[]) {
            await count(_imageFile(image));
          }
        case MediaType.audio:
        case MediaType.video:
          final dir = _mediaStreamDir(task.mediaType, task.sourceUuid, url);
          if (await dir.exists()) {
            await for (final f in dir.list(followLinks: false)) {
              if (f is File) await count(f);
            }
          }
      }
    }
    return size;
  }

  @override
  Future<int?> freeBytes() async {
    if (!Platform.isWindows) return null;
    return using((arena) {
      final path = arena.pcwstr(p.dirname(_rootDirPath));
      final available = arena<Uint64>();
      return GetDiskFreeSpaceEx(path, available, null, null).value
          ? available.value
          : null;
    });
  }

  @override
  Future<OnlineOfflineCacheStats> getStats() async {
    var totalBytes = 0;

    Future<int> scanFlatDir(String path) async {
      final dir = Directory(path);
      if (!await dir.exists()) return 0;
      var count = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        if (entity.path.endsWith('.tmp')) continue;
        final valid = path == _comicsDir
            ? await _comicIsComplete(entity)
            : path == _booksDir
            ? await _readBook(entity) != null
            : await _validImage(entity);
        if (valid) count++;
        try {
          totalBytes += (await entity.stat()).size;
        } catch (_) {}
      }
      return count;
    }

    Future<int> scanMediaStreamRoot(String path) async {
      final dir = Directory(path);
      if (!await dir.exists()) return 0;
      var count = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final manifest = File(p.join(entity.path, 'manifest.json'));
        if (await _validatedStream(manifest) != null) count++;
        await for (final child in entity.list(recursive: true, followLinks: false)) {
          if (child is File && !child.path.endsWith('.tmp')) {
            try {
              totalBytes += (await child.stat()).size;
            } catch (_) {}
          }
        }
      }
      return count;
    }

    final books = await scanFlatDir(_booksDir);
    final bookBytes = totalBytes;
    final comics = await scanFlatDir(_comicsDir);
    final images = await scanFlatDir(_imagesDir);
    final comicBytes = totalBytes - bookBytes;
    final videos = await scanMediaStreamRoot(_videosDir);
    final videoBytes = totalBytes - bookBytes - comicBytes;
    final audios = await scanMediaStreamRoot(_audiosDir);
    return OnlineOfflineCacheStats(
      bytesByType: {
        MediaType.book: bookBytes,
        MediaType.comic: comicBytes,
        MediaType.video: videoBytes,
        MediaType.audio: totalBytes - bookBytes - comicBytes - videoBytes,
      },
      cachedBookChapters: books,
      cachedComicChapters: comics,
      cachedComicImages: images,
      cachedVideoEpisodes: videos,
      cachedAudioTracks: audios,
      totalBytes: totalBytes,
    );
  }

  @override
  Future<void> clearCachedChapters({
    required String sourceUuid,
    required MediaType mediaType,
    required List<String> chapterUrls,
  }) async {
    // A cover or a recurring page can be referenced by several chapters.
    final retainedImages = <String>{};
    if (mediaType == MediaType.comic && chapterUrls.isNotEmpty) {
      final removing = {
        for (final url in chapterUrls) _comicFile(sourceUuid, url).path,
      };
      final dir = Directory(_comicsDir);
      if (await dir.exists()) {
        await for (final file in dir.list(followLinks: false)) {
          if (file is File &&
              file.path.endsWith('.json') &&
              !removing.contains(file.path)) {
            final pages = await _readComicManifest(file);
            if (pages != null) retainedImages.addAll(pages.imageUrls);
          }
        }
      }
    }
    for (final url in chapterUrls) {
      switch (mediaType) {
        case MediaType.book:
          final f = _bookFile(sourceUuid, url);
          if (await f.exists()) await f.delete();
        case MediaType.comic:
          final f = _comicFile(sourceUuid, url);
          final manifest = await _readComicManifest(f);
          if (manifest != null) {
            for (final imgUrl in manifest.imageUrls) {
              if (retainedImages.contains(imgUrl)) continue;
              final imgFile = _imageFile(imgUrl);
              if (await imgFile.exists()) await imgFile.delete();
            }
          }
          if (await f.exists()) await f.delete();
        case MediaType.video:
        case MediaType.audio:
          final d = _mediaStreamDir(mediaType, sourceUuid, url);
          if (await d.exists()) await d.delete(recursive: true);
      }
    }
  }

  @override
  Future<void> clearWorkCache({
    required String sourceUuid,
    required List<String> chapterUrls,
    required bool isComic,
  }) =>
      clearCachedChapters(
        sourceUuid: sourceUuid,
        mediaType: isComic ? MediaType.comic : MediaType.book,
        chapterUrls: chapterUrls,
      );

  @override
  Future<void> clearTypes(Set<MediaType> types) async {
    if (types.isEmpty) return;
    if (types.containsAll(MediaType.values)) return clearAll();
    final tasks = await loadTasks();
    final folders = [
      if (types.contains(MediaType.book)) _booksDir,
      if (types.contains(MediaType.comic)) ...[_comicsDir, _imagesDir],
      if (types.contains(MediaType.video)) _videosDir,
      if (types.contains(MediaType.audio)) _audiosDir,
    ];
    for (final path in folders) {
      final dir = Directory(path);
      if (await dir.exists()) await dir.delete(recursive: true);
    }
    if (types.contains(MediaType.comic)) _verified.clear();
    for (final task in tasks.where((t) => types.contains(t.mediaType))) {
      final dir = Directory(
        p.join(
          _rootDirPath,
          'failures',
          _hashKey(jsonEncode([task.sourceUuid, task.detailUrl])),
        ),
      );
      if (await dir.exists()) await dir.delete(recursive: true);
      await removeTask(task.key);
    }
    final failures = Directory(p.join(_rootDirPath, 'failures'));
    if (await failures.exists()) {
      await for (final child in failures.list(followLinks: false)) {
        if (child is! Directory) continue;
        for (final type in types) {
          if (await File(p.join(child.path, '.type-${type.value}')).exists()) {
            await child.delete(recursive: true);
            break;
          }
        }
      }
    }
  }

  @override
  Future<void> clearAll() async {
    final root = Directory(_rootDirPath);
    if (await root.exists()) await root.delete(recursive: true);
    _verified.clear();
  }
}
