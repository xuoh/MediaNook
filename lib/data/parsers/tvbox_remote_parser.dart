import 'dart:convert';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// Parsed response from a TVBox `type: 4` remote spider home / category / search endpoint.
class TvBoxRemoteListResult {
  const TvBoxRemoteListResult({
    required this.items,
    this.firstClassId,
  });

  final List<OnlineSearchResult> items;
  final String? firstClassId;
}

/// Parsed response from a TVBox `type: 4` remote spider `?play=...&flag=...` endpoint.
class TvBoxRemotePlayResult {
  const TvBoxRemotePlayResult({
    required this.url,
    required this.headers,
    this.needsSniff = false,
    this.danmakuUrl,
    this.subtitleUrl,
  });

  final String url;
  final Map<String, String> headers;
  final bool needsSniff;
  final String? danmakuUrl;
  final String? subtitleUrl;
}

/// Pure-Dart protocol parser for **TVBox `type: 4` Remote HTTP Spiders**
/// (explore / category / search / detail / play JSON API).
abstract final class TvBoxRemoteParser {
  /// Builds a query URL for [source], preserving any base query parameters and
  /// automatically attaching `ext` from `engineConfig` when configured.
  static String buildUrl(
    OnlineRuleSource source,
    Map<String, String> params,
  ) {
    final base = Uri.parse(source.normalizedBaseUrl);
    final merged = <String, String>{...base.queryParameters};
    final ext = (source.engineConfig['ext'] ?? '').toString().trim();
    if (ext.isNotEmpty && !merged.containsKey('ext')) {
      merged['ext'] = ext;
    }
    merged.addAll(params);
    return base.replace(queryParameters: merged).toString();
  }

  /// Encodes a TVBox `type: 4` work ID into a portable synthetic detail URL.
  static String encodeDetailRef(String vodId) =>
      'tvbox4://detail?id=${Uri.encodeQueryComponent(vodId)}';

  /// Extracts a work ID from a synthetic `tvbox4://detail?id=...` URL.
  static String extractDetailId(String detailUrl) {
    final uri = Uri.tryParse(detailUrl);
    if (uri != null && uri.scheme == 'tvbox4') {
      final id = uri.queryParameters['id']?.trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return detailUrl.trim();
  }

  /// Encodes a route flag + episode play ID into a synthetic chapter URL so
  /// `resolveStream` can query `?play=<id>&flag=<flag>` on the remote spider.
  static String encodePlayRef({
    required String flag,
    required String playId,
  }) =>
      'tvbox4://play?flag=${Uri.encodeQueryComponent(flag)}'
      '&id=${Uri.encodeQueryComponent(playId)}';

  /// Decodes a `tvbox4://play?flag=...&id=...` chapter URL.
  static ({String flag, String playId})? decodePlayRef(String chapterUrl) {
    final uri = Uri.tryParse(chapterUrl);
    if (uri == null || uri.scheme != 'tvbox4' || uri.host != 'play') {
      return null;
    }
    final flag = uri.queryParameters['flag'] ?? '';
    final id = uri.queryParameters['id'] ?? '';
    if (id.isEmpty) return null;
    return (flag: flag, playId: id);
  }

  /// Parses a TVBox `type: 4` home, category, or search JSON response.
  static TvBoxRemoteListResult parseHomeOrList(
    OnlineRuleSource source,
    String body,
  ) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      return const TvBoxRemoteListResult(items: []);
    }
    try {
      final decoded = jsonDecode(trimmed);
      String? firstClassId;
      dynamic rawList;
      if (decoded is Map) {
        rawList = decoded['list'];
        final classes = decoded['class'];
        if (classes is List) {
          for (final c in classes) {
            if (c is Map) {
              final cid = (c['type_id'] ?? c['id'] ?? '').toString().trim();
              if (cid.isNotEmpty) {
                firstClassId = cid;
                break;
              }
            }
          }
        }
      } else if (decoded is List) {
        rawList = decoded;
      }

      final items = <OnlineSearchResult>[];
      final seen = <String>{};
      if (rawList is List) {
        for (final entry in rawList) {
          if (entry is! Map) continue;
          final id = (entry['vod_id'] ?? entry['id'] ?? '').toString().trim();
          final name =
              (entry['vod_name'] ?? entry['name'] ?? '').toString().trim();
          if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
          final pic = (entry['vod_pic'] ?? entry['pic'] ?? '').toString().trim();
          final remarks = (entry['vod_remarks'] ?? '').toString().trim();
          final typeName = (entry['type_name'] ?? '').toString().trim();
          final actor = (entry['vod_actor'] ?? entry['vod_director'] ?? '')
              .toString()
              .trim();
          final blurb = _stripHtml(
            (entry['vod_blurb'] ?? entry['vod_content'] ?? '').toString(),
          );
          items.add(
            OnlineSearchResult(
              sourceUuid: source.uuid,
              sourceName: source.name,
              mediaType: MediaType.video,
              title: name,
              detailUrl: encodeDetailRef(id),
              author: actor.isEmpty ? null : actor,
              coverUrl: pic.isEmpty ? null : pic,
              summary: blurb.isEmpty ? null : blurb,
              latestChapter: remarks.isEmpty ? null : remarks,
              category: typeName.isEmpty ? null : typeName,
            ),
          );
        }
      }
      return TvBoxRemoteListResult(items: items, firstClassId: firstClassId);
    } catch (_) {
      return const TvBoxRemoteListResult(items: []);
    }
  }

  /// Parses a TVBox `type: 4` `?ac=detail&ids=<id>` JSON response into an
  /// [OnlineWorkDetail] with ordered multi-route episodes.
  static OnlineWorkDetail parseDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String body,
  ) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      return _emptyDetail(source, item);
    }
    try {
      final decoded = jsonDecode(trimmed);
      Map<String, dynamic>? v;
      if (decoded is Map && decoded['list'] is List) {
        final list = decoded['list'] as List;
        if (list.isNotEmpty && list.first is Map) {
          v = Map<String, dynamic>.from(list.first as Map);
        }
      } else if (decoded is Map && decoded.containsKey('vod_play_url')) {
        v = Map<String, dynamic>.from(decoded);
      } else if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        v = Map<String, dynamic>.from(decoded.first as Map);
      }
      if (v == null) return _emptyDetail(source, item);

      final title = (v['vod_name'] ?? '').toString().trim();
      final pic = (v['vod_pic'] ?? '').toString().trim();
      final actor =
          (v['vod_actor'] ?? v['vod_director'] ?? '').toString().trim();
      final content = _stripHtml(
        (v['vod_content'] ?? v['vod_blurb'] ?? '').toString(),
      );
      final typeName = (v['type_name'] ?? '').toString().trim();
      final playFrom = (v['vod_play_from'] ?? '').toString();
      final playUrl = (v['vod_play_url'] ?? '').toString();

      final chapters = parsePlayRoutes(playFrom, playUrl);
      return OnlineWorkDetail(
        source: source,
        title: title.isNotEmpty ? title : item.title,
        detailUrl: item.detailUrl,
        chapters: chapters,
        author: actor.isNotEmpty ? actor : item.author,
        coverUrl: pic.isNotEmpty ? pic : item.coverUrl,
        summary: content.isNotEmpty ? content : item.summary,
        category: typeName.isNotEmpty ? typeName : item.category,
      );
    } catch (_) {
      return _emptyDetail(source, item);
    }
  }

  /// Parses `vod_play_from` + `vod_play_url` into chapters whose URLs are
  /// encoded as `tvbox4://play?flag=...&id=...`.
  static List<OnlineChapter> parsePlayRoutes(
    String rawFrom,
    String rawPlayUrl,
  ) {
    if (rawPlayUrl.trim().isEmpty) return const [];
    final routeNames = rawFrom.split(r'$$$').map((s) => s.trim()).toList();
    final routeBodies = rawPlayUrl.split(r'$$$');
    final multiRoute = routeBodies.where((b) => b.trim().isNotEmpty).length > 1;
    final chapters = <OnlineChapter>[];

    for (var i = 0; i < routeBodies.length; i++) {
      final body = routeBodies[i].trim();
      if (body.isEmpty) continue;
      final flag = (i < routeNames.length && routeNames[i].isNotEmpty)
          ? routeNames[i]
          : 'Route ${i + 1}';

      var epNum = 0;
      for (final seg in body.split('#')) {
        final s = seg.trim();
        if (s.isEmpty) continue;
        epNum++;
        final dollar = s.indexOf(r'$');
        final String epTitle;
        final String epId;
        if (dollar >= 0) {
          epTitle = s.substring(0, dollar).trim();
          epId = s.substring(dollar + 1).trim();
        } else {
          epTitle = 'Episode $epNum';
          epId = s;
        }
        if (epId.isEmpty) continue;
        final label = epTitle.isNotEmpty ? epTitle : 'Episode $epNum';
        chapters.add(
          OnlineChapter(
            index: chapters.length,
            title: multiRoute ? '[$flag] $label' : label,
            url: encodePlayRef(flag: flag, playId: epId),
          ),
        );
      }
    }
    return chapters;
  }

  /// Parses a TVBox `type: 4` `?play=<id>&flag=<flag>` JSON response.
  static TvBoxRemotePlayResult? parsePlayResponse(
    String body, {
    Map<String, String> defaultHeaders = const {},
  }) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;

      final url = _extractStreamUrl(decoded['url']);
      if (url.isEmpty) return null;

      final headers = <String, String>{...defaultHeaders};
      _mergeHeaders(headers, decoded['header'] ?? decoded['headers']);

      final parseVal = decoded['parse'];
      final jxVal = decoded['jx'];
      final needsSniff = parseVal == 1 ||
          parseVal == '1' ||
          parseVal == true ||
          jxVal == 1 ||
          jxVal == '1';

      final danmaku = (decoded['danmaku'] ?? '').toString().trim();
      final subtitle = _extractSubtitleUrl(decoded['sub'] ?? decoded['subs']);

      return TvBoxRemotePlayResult(
        url: url,
        headers: headers,
        needsSniff: needsSniff,
        danmakuUrl: danmaku.isEmpty ? null : danmaku,
        subtitleUrl: subtitle,
      );
    } catch (_) {
      return null;
    }
  }

  static String _extractStreamUrl(dynamic raw) {
    if (raw is String) return raw.trim();
    // Some TVBox T4 servers return alternating `["HD", "https://...", "SD", "https://..."]`.
    if (raw is List) {
      for (final item in raw) {
        final s = (item ?? '').toString().trim();
        if (s.startsWith('http://') || s.startsWith('https://')) return s;
      }
      if (raw.isNotEmpty) return raw.first.toString().trim();
    }
    return '';
  }

  static String? _extractSubtitleUrl(dynamic raw) {
    if (raw is String) {
      final t = raw.trim();
      return t.isEmpty ? null : t;
    }
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          final u = (entry['url'] ?? '').toString().trim();
          if (u.isNotEmpty) return u;
        } else if (entry is String && entry.trim().isNotEmpty) {
          return entry.trim();
        }
      }
    }
    return null;
  }

  static void _mergeHeaders(Map<String, String> target, dynamic rawHeader) {
    if (rawHeader == null) return;
    Map<dynamic, dynamic>? map;
    if (rawHeader is Map) {
      map = rawHeader;
    } else if (rawHeader is String && rawHeader.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawHeader.trim());
        if (decoded is Map) map = decoded;
      } catch (_) {}
    }
    if (map == null) return;
    map.forEach((k, v) {
      final key = k?.toString().trim() ?? '';
      final val = v?.toString().trim() ?? '';
      if (key.isNotEmpty && val.isNotEmpty) {
        target[key] = val;
      }
    });
  }

  static OnlineWorkDetail _emptyDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
  ) {
    return OnlineWorkDetail(
      source: source,
      title: item.title,
      detailUrl: item.detailUrl,
      chapters: const [],
      author: item.author,
      coverUrl: item.coverUrl,
      summary: item.summary,
      category: item.category,
    );
  }

  static String _stripHtml(String raw) {
    if (raw.isEmpty) return '';
    return raw
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
