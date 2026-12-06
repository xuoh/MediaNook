import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../domain/datasources/video_scraper_service.dart';
import '../../../domain/entities/reader_settings.dart';
import '../../../domain/entities/video_scrape_result.dart';
import 'windows_proxy_resolver.dart';

/// Generates a Kodi / Emby / Jellyfin compatible `.nfo` XML document from
/// [metadata].
String buildNfoXml(
  VideoScrapeCandidate metadata, {
  required bool isCollection,
}) {
  final rootTag = isCollection ? 'tvshow' : 'movie';
  final buf = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..writeln('<$rootTag>')
    ..writeln('  <title>${_xmlEscape(metadata.title)}</title>');
  if (metadata.originalTitle != null &&
      metadata.originalTitle!.trim().isNotEmpty) {
    buf.writeln(
      '  <originaltitle>${_xmlEscape(metadata.originalTitle!.trim())}</originaltitle>',
    );
  }
  if (metadata.year != null) {
    buf.writeln('  <year>${metadata.year}</year>');
  }
  if (metadata.rating != null && metadata.rating! > 0) {
    final score = metadata.rating!.toStringAsFixed(1);
    buf
      ..writeln('  <rating>$score</rating>')
      ..writeln('  <ratings>')
      ..writeln('    <rating name="${_xmlEscape(metadata.provider)}" max="10" default="true">')
      ..writeln('      <value>$score</value>')
      ..writeln('    </rating>')
      ..writeln('  </ratings>');
  }
  if (metadata.summary != null && metadata.summary!.trim().isNotEmpty) {
    buf.writeln('  <plot>${_xmlEscape(metadata.summary!.trim())}</plot>');
  }
  for (final g in metadata.genres) {
    if (g.trim().isNotEmpty) {
      buf.writeln('  <genre>${_xmlEscape(g.trim())}</genre>');
    }
  }
  buf
    ..writeln(
      '  <uniqueid type="${_xmlEscape(metadata.provider)}" default="true">${_xmlEscape(metadata.providerId)}</uniqueid>',
    )
    ..writeln('</$rootTag>');
  return buf.toString();
}

String _xmlEscape(String input) => input
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

/// Dual-source HTTP video metadata scraper supporting **TMDB** (auto-detecting
/// v3 API Key & v4 Bearer Read Access Token) and **Bangumi** (Japanese anime),
/// plus optional `.nfo` + `poster.jpg` + `fanart.jpg` export.
class DualSourceVideoScraperClient implements VideoScraperService {
  const DualSourceVideoScraperClient({this.followSystemProxy = true});

  final bool followSystemProxy;

  static const _userAgent =
      'MediaNook/1.3.0 (https://github.com/medianook/medianook)';
  static const _timeout = Duration(seconds: 12);

  HttpClient _createHttpClient(VideoScraperSettings? settings) {
    final client = HttpClient()..connectionTimeout = _timeout;
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: settings?.httpProxy,
      followSystemProxy: followSystemProxy,
    );
    return client;
  }

  @override
  Future<List<VideoScrapeCandidate>> search({
    required String query,
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
    VideoScraperSource? sourceOverride,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];

    final source = sourceOverride ?? settings.preferredSource;

    switch (source) {
      case VideoScraperSource.tmdb:
        if (!settings.hasTmdbKey) {
          throw StateError('请先在设置中填写 TMDB API Key 或 Read Access Token');
        }
        return _searchTmdb(
          cleanQuery,
          year: year,
          preferredMediaKind: preferredMediaKind,
          settings: settings,
        );

      case VideoScraperSource.bangumi:
        return _searchBangumi(cleanQuery, year: year, settings: settings);

      case VideoScraperSource.auto:
        final results = <VideoScrapeCandidate>[];
        if (settings.hasTmdbKey) {
          try {
            final tmdb = await _searchTmdb(
              cleanQuery,
              year: year,
              preferredMediaKind: preferredMediaKind,
              settings: settings,
            );
            results.addAll(tmdb);
          } catch (_) {
            // Fall back to Bangumi transparently in auto mode.
          }
        }
        if (results.isEmpty) {
          try {
            final bgm = await _searchBangumi(
              cleanQuery,
              year: year,
              settings: settings,
            );
            results.addAll(bgm);
          } catch (_) {
            if (!settings.hasTmdbKey) rethrow;
          }
        }
        return results;
    }
  }

  Future<List<VideoScrapeCandidate>> _searchTmdb(
    String query, {
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
  }) async {
    final key = settings.tmdbApiKey.trim();
    final isBearerToken = key.contains('.') || key.length > 40;
    final base = settings.effectiveTmdbApiBase;
    final imgBase = settings.effectiveTmdbImageBase;
    final lang =
        settings.language.trim().isEmpty ? 'zh-CN' : settings.language.trim();

    final queryParams = <String, String>{
      'query': query,
      'language': lang,
      'include_adult': 'false',
      'page': '1',
      if (!isBearerToken) 'api_key': key,
    };

    final uri = Uri.parse('$base/search/multi').replace(
      queryParameters: queryParams,
    );

    final jsonMap = await _getJson(
      uri,
      settings: settings,
      headers: {
        'Accept': 'application/json',
        'User-Agent': _userAgent,
        if (isBearerToken) 'Authorization': 'Bearer $key',
      },
    );

    final rawList = jsonMap['results'];
    if (rawList is! List) return const [];

    final candidates = <VideoScrapeCandidate>[];
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final mediaType = (entry['media_type'] as String? ?? '').toLowerCase();
      if (mediaType != 'movie' && mediaType != 'tv') continue;

      final id = entry['id']?.toString();
      if (id == null || id.isEmpty) continue;

      final title = (mediaType == 'movie'
              ? entry['title'] as String?
              : entry['name'] as String?)
          ?.trim();
      final originalTitle = (mediaType == 'movie'
              ? entry['original_title'] as String?
              : entry['original_name'] as String?)
          ?.trim();
      if (title == null || title.isEmpty) continue;

      final dateStr = (mediaType == 'movie'
              ? entry['release_date'] as String?
              : entry['first_air_date'] as String?) ??
          '';
      final parsedYear =
          dateStr.length >= 4 ? int.tryParse(dateStr.substring(0, 4)) : null;

      final rawVote = (entry['vote_average'] as num?)?.toDouble();
      final rating = (rawVote != null && rawVote > 0)
          ? double.parse(rawVote.clamp(0.0, 10.0).toStringAsFixed(1))
          : null;

      final overview = (entry['overview'] as String?)?.trim();
      final posterPath = (entry['poster_path'] as String?)?.trim();
      final backdropPath = (entry['backdrop_path'] as String?)?.trim();

      candidates.add(
        VideoScrapeCandidate(
          provider: 'tmdb',
          providerId: id,
          mediaKind: mediaType,
          title: title,
          originalTitle:
              originalTitle != null && originalTitle.isNotEmpty && originalTitle != title
                  ? originalTitle
                  : null,
          year: parsedYear,
          rating: rating,
          summary: overview != null && overview.isNotEmpty ? overview : null,
          posterUrl: posterPath != null && posterPath.isNotEmpty
              ? '$imgBase/w500$posterPath'
              : null,
          backdropUrl: backdropPath != null && backdropPath.isNotEmpty
              ? '$imgBase/w1280$backdropPath'
              : null,
        ),
      );
    }

    if (candidates.length > 1) {
      final indexed = [
        for (var i = 0; i < candidates.length; i++) (idx: i, item: candidates[i]),
      ];
      indexed.sort((a, b) {
        if (preferredMediaKind != null) {
          final aKind = a.item.mediaKind == preferredMediaKind ? 0 : 1;
          final bKind = b.item.mediaKind == preferredMediaKind ? 0 : 1;
          if (aKind != bKind) return aKind.compareTo(bKind);
        }
        if (year != null) {
          final aYear = a.item.year == year ? 0 : 1;
          final bYear = b.item.year == year ? 0 : 1;
          if (aYear != bYear) return aYear.compareTo(bYear);
        }
        final aHasPoster = a.item.posterUrl != null ? 0 : 1;
        final bHasPoster = b.item.posterUrl != null ? 0 : 1;
        if (aHasPoster != bHasPoster) return aHasPoster.compareTo(bHasPoster);
        return a.idx.compareTo(b.idx);
      });
      return [for (final e in indexed.take(15)) e.item];
    }

    return candidates.take(15).toList();
  }

  Future<List<VideoScrapeCandidate>> _searchBangumi(
    String query, {
    int? year,
    VideoScraperSettings? settings,
  }) async {
    // Primary: Bangumi v0 search endpoint (returns rich fields + score + summary).
    try {
      final v0Uri = Uri.parse(
        'https://api.bgm.tv/v0/search/subjects?limit=15&offset=0',
      );
      final jsonMap = await _postJson(
        v0Uri,
        settings: settings,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=utf-8',
          'User-Agent': _userAgent,
        },
        body: {
          'keyword': query,
          'filter': {
            'type': [2], // 2 = Anime
          },
        },
      );
      final data = jsonMap['data'];
      if (data is List && data.isNotEmpty) {
        return _parseBangumiSubjects(data, targetYear: year);
      }
    } catch (_) {
      // Fallback to legacy GET search endpoint below.
    }

    final encoded = Uri.encodeComponent(query);
    final legacyUri = Uri.parse(
      'https://api.bgm.tv/search/subject/$encoded?type=2&responseGroup=large&max_results=15',
    );
    final legacyMap = await _getJson(
      legacyUri,
      settings: settings,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': _userAgent,
      },
    );
    final list = legacyMap['list'];
    if (list is! List) return const [];
    return _parseBangumiSubjects(list, targetYear: year);
  }

  List<VideoScrapeCandidate> _parseBangumiSubjects(
    List<dynamic> rawList, {
    int? targetYear,
  }) {
    final candidates = <VideoScrapeCandidate>[];
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final id = entry['id']?.toString();
      if (id == null || id.isEmpty) continue;

      final nameCn = (entry['name_cn'] as String?)?.trim() ?? '';
      final nameOrig = (entry['name'] as String?)?.trim() ?? '';
      final title = nameCn.isNotEmpty ? nameCn : nameOrig;
      if (title.isEmpty) continue;

      final dateStr = (entry['date'] as String?) ??
          (entry['air_date'] as String?) ??
          '';
      final parsedYear =
          dateStr.length >= 4 ? int.tryParse(dateStr.substring(0, 4)) : null;

      double? rating;
      final rawRating = entry['rating'];
      if (rawRating is Map<String, dynamic>) {
        final s = (rawRating['score'] as num?)?.toDouble();
        if (s != null && s > 0) {
          rating = double.parse(s.clamp(0.0, 10.0).toStringAsFixed(1));
        }
      } else if (entry['score'] is num) {
        final s = (entry['score'] as num).toDouble();
        if (s > 0) {
          rating = double.parse(s.clamp(0.0, 10.0).toStringAsFixed(1));
        }
      }

      String? posterUrl;
      final images = entry['images'];
      if (images is Map<String, dynamic>) {
        posterUrl = (images['large'] as String?) ??
            (images['common'] as String?) ??
            (images['medium'] as String?);
      } else if (entry['image'] is String) {
        posterUrl = entry['image'] as String;
      }
      if (posterUrl != null && posterUrl.startsWith('http://')) {
        posterUrl = posterUrl.replaceFirst('http://', 'https://');
      }

      final summary = (entry['summary'] as String?)?.trim();

      final genres = <String>[];
      final tags = entry['tags'];
      if (tags is List) {
        for (final t in tags.take(5)) {
          if (t is Map<String, dynamic>) {
            final n = (t['name'] as String?)?.trim();
            if (n != null && n.isNotEmpty) genres.add(n);
          }
        }
      }

      candidates.add(
        VideoScrapeCandidate(
          provider: 'bangumi',
          providerId: id,
          mediaKind: 'anime',
          title: title,
          originalTitle:
              nameOrig.isNotEmpty && nameOrig != title ? nameOrig : null,
          year: parsedYear,
          rating: rating,
          summary: summary != null && summary.isNotEmpty ? summary : null,
          posterUrl: posterUrl,
          genres: genres,
        ),
      );
    }

    if (targetYear != null && candidates.length > 1) {
      candidates.sort((a, b) {
        final aExact = a.year == targetYear ? 0 : 1;
        final bExact = b.year == targetYear ? 0 : 1;
        return aExact.compareTo(bExact);
      });
    }

    return candidates.take(15).toList();
  }

  @override
  Future<List<VideoEpisodeMetadata>> fetchEpisodes({
    required VideoScrapeCandidate series,
    required int seasonNumber,
    required VideoScraperSettings settings,
  }) async {
    // Standalone movie candidates (e.g. theatrical films inside a franchise
    // folder) synthesize a single rich entry carrying backdrop/poster artwork.
    if (series.mediaKind == 'movie') {
      return [
        VideoEpisodeMetadata(
          seasonNumber: seasonNumber,
          episodeNumber: 1,
          title: series.title,
          summary: series.summary,
          stillUrl: series.backdropUrl ?? series.posterUrl,
        ),
      ];
    }
    if (series.provider == 'tmdb' && series.mediaKind == 'tv') {
      return _fetchTmdbSeasonEpisodes(
        series.providerId,
        seasonNumber: seasonNumber,
        fallbackStillUrl: series.backdropUrl ?? series.posterUrl,
        settings: settings,
      );
    }
    if (series.provider == 'bangumi') {
      return _fetchBangumiEpisodes(
        series,
        seasonNumber: seasonNumber,
        settings: settings,
      );
    }
    return const [];
  }

  Future<List<VideoEpisodeMetadata>> _fetchTmdbSeasonEpisodes(
    String tvId, {
    required int seasonNumber,
    String? fallbackStillUrl,
    required VideoScraperSettings settings,
  }) async {
    final key = settings.tmdbApiKey.trim();
    if (key.isEmpty) return const [];
    final isBearerToken = key.contains('.') || key.length > 40;
    final base = settings.effectiveTmdbApiBase;
    final imgBase = settings.effectiveTmdbImageBase;
    final lang =
        settings.language.trim().isEmpty ? 'zh-CN' : settings.language.trim();

    final uri = Uri.parse('$base/tv/$tvId/season/$seasonNumber').replace(
      queryParameters: {
        'language': lang,
        if (!isBearerToken) 'api_key': key,
      },
    );

    final jsonMap = await _getJson(
      uri,
      settings: settings,
      headers: {
        'Accept': 'application/json',
        'User-Agent': _userAgent,
        if (isBearerToken) 'Authorization': 'Bearer $key',
      },
    );

    final seasonPosterPath = (jsonMap['poster_path'] as String?)?.trim();
    final seasonFallbackStill =
        (seasonPosterPath != null && seasonPosterPath.isNotEmpty)
            ? '$imgBase/w500$seasonPosterPath'
            : fallbackStillUrl;

    final rawList = jsonMap['episodes'];
    if (rawList is! List) return const [];

    final out = <VideoEpisodeMetadata>[];
    for (final e in rawList) {
      if (e is! Map<String, dynamic>) continue;
      final epNum = (e['episode_number'] as num?)?.toInt();
      final name = (e['name'] as String?)?.trim();
      if (epNum == null || name == null || name.isEmpty) continue;
      final overview = (e['overview'] as String?)?.trim();
      final stillPath = (e['still_path'] as String?)?.trim();
      // Use TMDB's official `w300` still size (with automatic fallback in
      // `downloadImage`), falling back to season poster / series backdrop when
      // an individual episode has no still image on TMDB.
      final stillUrl = (stillPath != null && stillPath.isNotEmpty)
          ? '$imgBase/w300$stillPath'
          : seasonFallbackStill;
      out.add(
        VideoEpisodeMetadata(
          seasonNumber: (e['season_number'] as num?)?.toInt() ?? seasonNumber,
          episodeNumber: epNum,
          title: name,
          summary: overview != null && overview.isNotEmpty ? overview : null,
          stillUrl: stillUrl,
        ),
      );
    }
    return out;
  }

  Future<List<VideoEpisodeMetadata>> _fetchBangumiEpisodes(
    VideoScrapeCandidate series, {
    required int seasonNumber,
    required VideoScraperSettings settings,
  }) async {
    final subjectId = series.providerId;
    final fallbackStill = series.backdropUrl ?? series.posterUrl;

    Future<List<VideoEpisodeMetadata>> fetchWithQuery(String query) async {
      final uri = Uri.parse('https://api.bgm.tv/v0/episodes?$query');
      final jsonMap = await _getJson(
        uri,
        settings: settings,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': _userAgent,
        },
      );
      final data = jsonMap['data'];
      if (data is! List) return const [];

      final out = <VideoEpisodeMetadata>[];
      for (final e in data) {
        if (e is! Map<String, dynamic>) continue;
        final epNum =
            (e['ep'] as num?)?.toInt() ?? (e['sort'] as num?)?.toInt();
        if (epNum == null || epNum <= 0) continue;
        final nameCn = (e['name_cn'] as String?)?.trim() ?? '';
        final nameOrig = (e['name'] as String?)?.trim() ?? '';
        final title = nameCn.isNotEmpty ? nameCn : nameOrig;
        if (title.isEmpty) continue;
        final desc = (e['desc'] as String?)?.trim();
        out.add(
          VideoEpisodeMetadata(
            seasonNumber: seasonNumber,
            episodeNumber: epNum,
            title: title,
            summary: desc != null && desc.isNotEmpty ? desc : null,
            stillUrl: fallbackStill,
          ),
        );
      }
      return out;
    }

    var eps = await fetchWithQuery(
      'subject_id=$subjectId&type=0&limit=100&offset=0',
    );
    // Retry without `type=0` for OVA / SP / single-part finale subjects.
    if (eps.isEmpty) {
      eps = await fetchWithQuery('subject_id=$subjectId&limit=100&offset=0');
    }
    // Synthesize a single entry for Bangumi theatrical films / specials that
    // have no episode rows in `/v0/episodes`.
    if (eps.isEmpty) {
      return [
        VideoEpisodeMetadata(
          seasonNumber: seasonNumber,
          episodeNumber: 1,
          title: series.title,
          summary: series.summary,
          stillUrl: fallbackStill,
        ),
      ];
    }
    return eps;
  }

  @override
  Future<void> testTmdbConnection(VideoScraperSettings settings) async {
    final key = settings.tmdbApiKey.trim();
    if (key.isEmpty) {
      throw StateError('请先填写 TMDB API Key 或 Read Access Token');
    }
    final isBearerToken = key.contains('.') || key.length > 40;
    final base = settings.effectiveTmdbApiBase;
    final uri = Uri.parse('$base/configuration').replace(
      queryParameters: isBearerToken ? null : {'api_key': key},
    );
    await _getJson(
      uri,
      settings: settings,
      headers: {
        'Accept': 'application/json',
        'User-Agent': _userAgent,
        if (isBearerToken) 'Authorization': 'Bearer $key',
      },
    );
  }

  @override
  Future<Uint8List?> downloadImage(
    String url, {
    required VideoScraperSettings settings,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;

    final candidates = <String>[trimmed];
    // Automatic fallback across TMDB image size buckets if a mirror/CDN rejects
    // a specific size (e.g. `still_sizes` only permitting `w300`/`original`).
    final tmdbSizeMatch = RegExp(r'/(w300|w500|w780|w1280)/').firstMatch(trimmed);
    if (tmdbSizeMatch != null) {
      for (final alt in const ['w300', 'w500', 'original']) {
        final altUrl = trimmed.replaceFirst(tmdbSizeMatch.group(0)!, '/$alt/');
        if (!candidates.contains(altUrl)) candidates.add(altUrl);
      }
    }

    for (final target in candidates) {
      final bytes = await _downloadSingleImage(target, settings: settings);
      if (bytes != null && bytes.isNotEmpty) return bytes;
    }
    return null;
  }

  Future<Uint8List?> _downloadSingleImage(
    String url, {
    required VideoScraperSettings settings,
  }) async {
    final client = _createHttpClient(settings);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(_timeout);
      req.headers.set('User-Agent', _userAgent);
      final resp = await req.close().timeout(_timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in resp.timeout(_timeout)) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> exportNfoAndPoster({
    required String sourceRootPath,
    required String relativePath,
    required bool isCollection,
    required VideoScrapeCandidate metadata,
    Uint8List? posterBytes,
    Uint8List? backdropBytes,
  }) async {
    final nativeTarget = p.join(
      sourceRootPath,
      relativePath.replaceAll('/', p.separator),
    );
    final nfoXml = buildNfoXml(metadata, isCollection: isCollection);

    if (isCollection) {
      final dir = Directory(nativeTarget);
      if (!await dir.exists()) return;
      await _writeStringIfAbsent(File(p.join(dir.path, 'tvshow.nfo')), nfoXml);
      if (posterBytes != null && posterBytes.isNotEmpty) {
        await _writeBytesIfAbsent(
          File(p.join(dir.path, 'poster.jpg')),
          posterBytes,
        );
      }
      if (backdropBytes != null && backdropBytes.isNotEmpty) {
        await _writeBytesIfAbsent(
          File(p.join(dir.path, 'fanart.jpg')),
          backdropBytes,
        );
      }
    } else {
      final videoFile = File(nativeTarget);
      final dir = videoFile.parent;
      if (!await dir.exists()) return;
      final stem = p.basenameWithoutExtension(videoFile.path);
      await _writeStringIfAbsent(File(p.join(dir.path, '$stem.nfo')), nfoXml);
      if (posterBytes != null && posterBytes.isNotEmpty) {
        await _writeBytesIfAbsent(
          File(p.join(dir.path, '$stem-poster.jpg')),
          posterBytes,
        );
      }
      if (backdropBytes != null && backdropBytes.isNotEmpty) {
        await _writeBytesIfAbsent(
          File(p.join(dir.path, '$stem-fanart.jpg')),
          backdropBytes,
        );
      }
    }
  }

  /// Atomically creates and writes [content] to [file] only when it does not
  /// already exist (`exclusive: true`) so original user sidecars in local media
  /// folders are never silently overwritten even under concurrent exports.
  static Future<void> _writeStringIfAbsent(File file, String content) async {
    try {
      await file.create(exclusive: true);
    } on PathExistsException {
      return;
    }
    await file.writeAsString(content, encoding: utf8);
  }

  /// Atomically creates and writes [bytes] to [file] only when absent.
  static Future<void> _writeBytesIfAbsent(File file, Uint8List bytes) async {
    try {
      await file.create(exclusive: true);
    } on PathExistsException {
      return;
    }
    await file.writeAsBytes(bytes);
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    required Map<String, String> headers,
    VideoScraperSettings? settings,
  }) async {
    final client = _createHttpClient(settings);
    try {
      final req = await client.getUrl(uri).timeout(_timeout);
      headers.forEach(req.headers.set);
      final resp = await req.close().timeout(_timeout);
      final body = await resp.transform(utf8.decoder).join().timeout(_timeout);
      if (resp.statusCode == 401) {
        throw StateError('API Key 无效或未授权 (HTTP 401)，请检查 TMDB 密钥');
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('刮削请求失败 (HTTP ${resp.statusCode})');
      }
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      return const {};
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    VideoScraperSettings? settings,
  }) async {
    final client = _createHttpClient(settings);
    try {
      final req = await client.postUrl(uri).timeout(_timeout);
      headers.forEach(req.headers.set);
      final encoded = utf8.encode(jsonEncode(body));
      req.headers.contentLength = encoded.length;
      req.add(encoded);
      final resp = await req.close().timeout(_timeout);
      final respBody =
          await resp.transform(utf8.decoder).join().timeout(_timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('刮削请求失败 (HTTP ${resp.statusCode})');
      }
      final decoded = jsonDecode(respBody);
      if (decoded is Map<String, dynamic>) return decoded;
      return const {};
    } finally {
      client.close(force: true);
    }
  }
}
