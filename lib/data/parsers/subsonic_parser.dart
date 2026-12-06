import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// Pure-Dart **Navidrome / Subsonic / OpenSubsonic** REST API builder & parser
/// (zero `dart:io` / UI imports).
///
/// Uses Subsonic 1.13+ salted MD5 token authentication (`u`, `t=md5(pass+salt)`,
/// `s`, `v=1.16.1`, `c=MediaNook`, `f=json`) decoded at runtime from the
/// DPAPI-protected `Authorization: Basic ...` header.
abstract final class SubsonicParser {
  static const String apiVersion = '1.16.1';
  static const String clientName = 'MediaNook';
  static final Random _rng = Random.secure();

  static ({String username, String password}) extractCredentials(
    OnlineRuleSource source,
  ) {
    final auth = source.headers['Authorization'] ??
        source.headers['authorization'] ??
        '';
    if (auth.startsWith('Basic ')) {
      try {
        final decoded = utf8.decode(base64Decode(auth.substring(6).trim()));
        final colon = decoded.indexOf(':');
        if (colon >= 0) {
          return (
            username: decoded.substring(0, colon),
            password: decoded.substring(colon + 1),
          );
        }
      } catch (_) {}
    }
    return (
      username: (source.engineConfig['username'] ?? '').toString().trim(),
      password: '',
    );
  }

  static String _generateSalt() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(8, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  /// Builds a signed Subsonic REST endpoint URI (`<base>/rest/<endpoint>.view`).
  static String buildEndpointUrl(
    OnlineRuleSource source,
    String endpoint, {
    Map<String, String> extraParams = const {},
    String? fixedSaltForTest,
  }) {
    final base = source.normalizedBaseUrl;
    final cleanEndpoint = endpoint.endsWith('.view') ? endpoint : '$endpoint.view';
    final pathBase = base.endsWith('/rest')
        ? '$base/$cleanEndpoint'
        : '$base/rest/$cleanEndpoint';

    final creds = extractCredentials(source);
    final salt = fixedSaltForTest ?? _generateSalt();
    final token = crypto.md5.convert(utf8.encode('${creds.password}$salt')).toString();

    final params = <String, String>{
      if (creds.username.isNotEmpty) 'u': creds.username,
      if (creds.username.isNotEmpty || creds.password.isNotEmpty) ...{
        't': token,
        's': salt,
      },
      'v': apiVersion,
      'c': clientName,
      'f': 'json',
      ...extraParams,
    };
    return Uri.parse(pathBase).replace(queryParameters: params).toString();
  }

  static String coverArtUrl(OnlineRuleSource source, String coverArtId) {
    return buildEndpointUrl(
      source,
      'getCoverArt',
      extraParams: {'id': coverArtId, 'size': '500'},
    );
  }

  static String streamUrl(OnlineRuleSource source, String songId) {
    return buildEndpointUrl(
      source,
      'stream',
      extraParams: {'id': songId},
    );
  }

  static String encodeDetailRef(
    OnlineRuleSource source,
    String kind,
    String id,
  ) =>
      '${source.normalizedBaseUrl}/__mn_sub/${Uri.encodeComponent(kind)}/${Uri.encodeComponent(id)}';

  static ({String kind, String id})? decodeDetailRef(String detailUrl) {
    const marker = '/__mn_sub/';
    final idx = detailUrl.indexOf(marker);
    if (idx < 0) return null;
    final rest = detailUrl.substring(idx + marker.length);
    final slash = rest.indexOf('/');
    if (slash < 0) return null;
    return (
      kind: Uri.decodeComponent(rest.substring(0, slash)),
      id: Uri.decodeComponent(rest.substring(slash + 1)),
    );
  }

  static String encodeTrackRef(
    OnlineRuleSource source, {
    required String songId,
    String artist = '',
    String title = '',
  }) =>
      '${source.normalizedBaseUrl}/__mn_sub_track/${Uri.encodeComponent(songId)}'
      '?artist=${Uri.encodeQueryComponent(artist)}'
      '&title=${Uri.encodeQueryComponent(title)}';

  static ({String songId, String artist, String title})? decodeTrackRef(
    String trackUrl,
  ) {
    const marker = '/__mn_sub_track/';
    final idx = trackUrl.indexOf(marker);
    if (idx < 0) return null;
    final uri = Uri.tryParse(trackUrl);
    final rawTail = trackUrl.substring(idx + marker.length);
    final qIdx = rawTail.indexOf('?');
    final songId = Uri.decodeComponent(
      qIdx >= 0 ? rawTail.substring(0, qIdx) : rawTail,
    );
    return (
      songId: songId,
      artist: uri?.queryParameters['artist'] ?? '',
      title: uri?.queryParameters['title'] ?? '',
    );
  }

  /// Unwraps `subsonic-response` and throws a clear error when `status == 'failed'`.
  static Map<String, dynamic> unwrapResponse(String jsonBody) {
    final decoded = jsonDecode(jsonBody);
    if (decoded is! Map) {
      throw StateError('Invalid Subsonic JSON response');
    }
    final inner = decoded['subsonic-response'];
    if (inner is! Map) {
      throw StateError('Missing subsonic-response envelope');
    }
    final map = Map<String, dynamic>.from(inner);
    final status = (map['status'] ?? '').toString().toLowerCase();
    if (status == 'failed') {
      final err = map['error'];
      final msg = err is Map
          ? (err['message'] ?? 'Subsonic error ${err['code'] ?? ''}').toString()
          : 'Subsonic request failed';
      throw StateError(msg);
    }
    return map;
  }

  static List<OnlineSearchResult> parseAlbumList(
    OnlineRuleSource source,
    String jsonBody,
  ) {
    final resp = unwrapResponse(jsonBody);
    final container = resp['albumList2'] ?? resp['albumList'];
    if (container is! Map) return const [];
    final albums = container['album'];
    if (albums is! List) return const [];
    return _mapAlbums(source, albums);
  }

  static List<OnlineSearchResult> parseSearch3(
    OnlineRuleSource source,
    String jsonBody,
  ) {
    final resp = unwrapResponse(jsonBody);
    final sr = resp['searchResult3'] ?? resp['searchResult2'];
    if (sr is! Map) return const [];

    final out = <OnlineSearchResult>[];
    final albums = sr['album'];
    if (albums is List) {
      out.addAll(_mapAlbums(source, albums));
    }
    final songs = sr['song'];
    if (songs is List) {
      for (final raw in songs) {
        if (raw is! Map) continue;
        final id = (raw['id'] ?? '').toString().trim();
        final title = (raw['title'] ?? '').toString().trim();
        if (id.isEmpty || title.isEmpty) continue;
        final artist = (raw['artist'] ?? '').toString().trim();
        final album = (raw['album'] ?? '').toString().trim();
        final coverId = (raw['coverArt'] ?? '').toString().trim();
        final author = artist.isNotEmpty
            ? (album.isNotEmpty ? '$artist · $album' : artist)
            : (album.isNotEmpty ? album : null);
        out.add(
          OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: MediaType.audio,
            title: title,
            detailUrl: encodeDetailRef(source, 'song', id),
            author: author,
            coverUrl: coverId.isNotEmpty ? coverArtUrl(source, coverId) : null,
            category: '单曲',
          ),
        );
      }
    }
    return out;
  }

  static List<OnlineSearchResult> _mapAlbums(
    OnlineRuleSource source,
    List<dynamic> albums,
  ) {
    final out = <OnlineSearchResult>[];
    for (final raw in albums) {
      if (raw is! Map) continue;
      final id = (raw['id'] ?? '').toString().trim();
      final name = (raw['name'] ?? raw['title'] ?? '').toString().trim();
      if (id.isEmpty || name.isEmpty) continue;
      final artist = (raw['artist'] ?? '').toString().trim();
      final year = raw['year']?.toString().trim() ?? '';
      final songCount = (raw['songCount'] as num?)?.toInt();
      final coverId = (raw['coverArt'] ?? '').toString().trim();
      final genre = (raw['genre'] ?? '').toString().trim();
      out.add(
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: MediaType.audio,
          title: name,
          detailUrl: encodeDetailRef(source, 'album', id),
          author: artist.isNotEmpty
              ? (year.isNotEmpty ? '$artist · $year' : artist)
              : (year.isNotEmpty ? year : null),
          coverUrl: coverId.isNotEmpty ? coverArtUrl(source, coverId) : null,
          latestChapter: songCount != null ? '$songCount 首' : null,
          category: genre.isNotEmpty ? genre : '专辑',
        ),
      );
    }
    return out;
  }

  static OnlineWorkDetail parseAlbumDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String jsonBody,
  ) {
    final resp = unwrapResponse(jsonBody);
    final album = resp['album'];
    if (album is! Map) {
      throw StateError('Subsonic getAlbum returned no album payload');
    }
    final name = (album['name'] ?? item.title).toString().trim();
    final artist = (album['artist'] ?? item.author ?? '').toString().trim();
    final coverId = (album['coverArt'] ?? '').toString().trim();
    final rawSongs = album['song'] is List ? album['song'] as List : const [];
    final tracks = _mapSongsToChapters(source, rawSongs);

    return OnlineWorkDetail(
      source: source,
      title: name.isNotEmpty ? name : item.title,
      detailUrl: item.detailUrl,
      chapters: tracks,
      author: artist.isNotEmpty ? artist : item.author,
      coverUrl: coverId.isNotEmpty ? coverArtUrl(source, coverId) : item.coverUrl,
      summary: item.summary,
      category: (album['genre'] ?? item.category)?.toString(),
    );
  }

  static OnlineWorkDetail parsePlaylistDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String jsonBody,
  ) {
    final resp = unwrapResponse(jsonBody);
    final pl = resp['playlist'];
    if (pl is! Map) {
      throw StateError('Subsonic getPlaylist returned no playlist payload');
    }
    final name = (pl['name'] ?? item.title).toString().trim();
    final rawSongs = pl['entry'] is List ? pl['entry'] as List : const [];
    final tracks = _mapSongsToChapters(source, rawSongs);

    return OnlineWorkDetail(
      source: source,
      title: name.isNotEmpty ? name : item.title,
      detailUrl: item.detailUrl,
      chapters: tracks,
      author: item.author,
      coverUrl: item.coverUrl,
      summary: (pl['comment'] ?? item.summary)?.toString(),
      category: item.category,
    );
  }

  static OnlineWorkDetail parseSingleSongDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String jsonBody,
  ) {
    final resp = unwrapResponse(jsonBody);
    final song = resp['song'];
    if (song is! Map) {
      throw StateError('Subsonic getSong returned no song payload');
    }
    final tracks = _mapSongsToChapters(source, [song]);
    final coverId = (song['coverArt'] ?? '').toString().trim();
    final artist = (song['artist'] ?? '').toString().trim();
    return OnlineWorkDetail(
      source: source,
      title: (song['title'] ?? item.title).toString().trim(),
      detailUrl: item.detailUrl,
      chapters: tracks,
      author: artist.isNotEmpty ? artist : item.author,
      coverUrl: coverId.isNotEmpty ? coverArtUrl(source, coverId) : item.coverUrl,
      summary: item.summary,
      category: (song['genre'] ?? item.category)?.toString(),
    );
  }

  static List<OnlineChapter> _mapSongsToChapters(
    OnlineRuleSource source,
    List<dynamic> rawSongs,
  ) {
    final discs = <int>{};
    for (final s in rawSongs) {
      if (s is Map && s['discNumber'] is num) {
        discs.add((s['discNumber'] as num).toInt());
      }
    }
    final multiDisc = discs.length > 1;
    final chapters = <OnlineChapter>[];
    for (final raw in rawSongs) {
      if (raw is! Map) continue;
      final id = (raw['id'] ?? '').toString().trim();
      final title = (raw['title'] ?? '').toString().trim();
      if (id.isEmpty) continue;
      final artist = (raw['artist'] ?? '').toString().trim();
      final disc = (raw['discNumber'] as num?)?.toInt();
      final trackNo = (raw['track'] as num?)?.toInt();
      final name = title.isNotEmpty ? title : 'Track ${chapters.length + 1}';
      final prefix = (multiDisc && disc != null && trackNo != null)
          ? 'D$disc-${trackNo.toString().padLeft(2, '0')} · '
          : (trackNo != null ? '${trackNo.toString().padLeft(2, '0')} · ' : '');
      chapters.add(
        OnlineChapter(
          index: chapters.length,
          title: '$prefix$name',
          url: encodeTrackRef(
            source,
            songId: id,
            artist: artist,
            title: name,
          ),
        ),
      );
    }
    return chapters;
  }

  /// Parses OpenSubsonic `getLyricsBySongId.view` (`lyricsList.structuredLyrics`)
  /// OR legacy Subsonic `getLyrics.view` (`lyrics.value`) into standard `.lrc`
  /// or plain lyrics text compatible with `LrcParser`.
  static String? parseLyricsToLrc(String jsonBody) {
    try {
      final resp = unwrapResponse(jsonBody);
      final lyricsList = resp['lyricsList'];
      if (lyricsList is Map && lyricsList['structuredLyrics'] is List) {
        final structured = lyricsList['structuredLyrics'] as List;
        // Prefer synced lyrics when multiple tracks exist.
        Map<dynamic, dynamic>? chosen;
        for (final entry in structured) {
          if (entry is! Map) continue;
          if (entry['synced'] == true) {
            chosen = entry;
            break;
          }
          chosen ??= entry;
        }
        if (chosen != null && chosen['line'] is List) {
          final lines = chosen['line'] as List;
          final synced = chosen['synced'] == true;
          final buf = StringBuffer();
          for (final ln in lines) {
            if (ln is! Map) continue;
            final text = (ln['value'] ?? '').toString().trim();
            if (text.isEmpty) continue;
            final startMs = (ln['start'] as num?)?.toInt();
            if (synced && startMs != null && startMs >= 0) {
              buf.writeln('${formatLrcTimestampMs(startMs)}$text');
            } else {
              buf.writeln(text);
            }
          }
          final out = buf.toString().trim();
          if (out.isNotEmpty) return out;
        }
      }
      final legacy = resp['lyrics'];
      if (legacy is Map) {
        final value = (legacy['value'] ?? '').toString().trim();
        if (value.isNotEmpty) return value;
      }
    } catch (_) {}
    return null;
  }

  static String formatLrcTimestampMs(int totalMs) {
    final safe = totalMs < 0 ? 0 : totalMs;
    final minutes = safe ~/ 60000;
    final seconds = (safe % 60000) ~/ 1000;
    final centis = (safe % 1000) ~/ 10;
    return '[${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${centis.toString().padLeft(2, '0')}]';
  }
}
