import 'dart:convert';

import 'package:xml/xml.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// Pure-Dart parser for standard **MacCMS / 苹果 CMS** JSON (`type: 1`) and
/// XML (`type: 0`) video APIs imported from TVBox / 影视仓 / 猫影视 configs.
abstract final class MacCmsParser {
  /// Builds an API query URL for [source] appending [params] cleanly.
  static String buildApiUrl(
    OnlineRuleSource source,
    Map<String, String> params,
  ) {
    final base = Uri.parse(source.normalizedBaseUrl);
    final merged = <String, String>{...base.queryParameters, ...params};
    return base.replace(queryParameters: merged).toString();
  }

  /// Extracts a `vod_id` encoded in a synthetic MacCMS detail URL.
  static String? extractVodId(String detailUrl) {
    final uri = Uri.tryParse(detailUrl);
    if (uri == null) return null;
    final ids = uri.queryParameters['ids']?.trim();
    if (ids != null && ids.isNotEmpty) return ids;
    return null;
  }

  /// Parses either a MacCMS JSON (`{"list":[...]}`) or XML (`<rss><list>...`)
  /// search/explore response into [OnlineSearchResult] items.
  static List<OnlineSearchResult> parseList(
    OnlineRuleSource source,
    String body,
  ) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return _parseJsonList(source, trimmed);
    }
    if (trimmed.startsWith('<')) {
      return _parseXmlList(source, trimmed);
    }
    return const [];
  }

  /// Parses a MacCMS `?ac=detail&ids=...` JSON or XML response into a full
  /// [OnlineWorkDetail] with ordered playable episode chapters.
  static OnlineWorkDetail parseDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String body,
  ) {
    final trimmed = body.trim();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return _parseJsonDetail(source, item, trimmed);
    }
    if (trimmed.startsWith('<')) {
      return _parseXmlDetail(source, item, trimmed);
    }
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

  static List<OnlineSearchResult> _parseJsonList(
    OnlineRuleSource source,
    String raw,
  ) {
    try {
      final decoded = jsonDecode(raw);
      final list = decoded is Map ? decoded['list'] : decoded;
      if (list is! List) return const [];
      final out = <OnlineSearchResult>[];
      final seen = <String>{};
      for (final entry in list) {
        if (entry is! Map) continue;
        final id = (entry['vod_id'] ?? entry['id'] ?? '').toString().trim();
        final name = (entry['vod_name'] ?? entry['name'] ?? '').toString().trim();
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
        out.add(
          OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: MediaType.video,
            title: name,
            detailUrl: buildApiUrl(source, {'ac': 'detail', 'ids': id}),
            author: actor.isEmpty ? null : actor,
            coverUrl: pic.isEmpty ? null : pic,
            summary: blurb.isEmpty ? null : blurb,
            latestChapter: remarks.isEmpty ? null : remarks,
            category: typeName.isEmpty ? null : typeName,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static List<OnlineSearchResult> _parseXmlList(
    OnlineRuleSource source,
    String raw,
  ) {
    try {
      final doc = XmlDocument.parse(raw);
      final out = <OnlineSearchResult>[];
      final seen = <String>{};
      for (final video in doc.findAllElements('video')) {
        String textOf(String tag) =>
            video.findElements(tag).firstOrNull?.innerText.trim() ?? '';
        final id = textOf('id');
        final name = textOf('name');
        if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
        final pic = textOf('pic');
        final note = textOf('note');
        final type = textOf('type');
        final actor = textOf('actor');
        final des = _stripHtml(textOf('des'));
        out.add(
          OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: MediaType.video,
            title: name,
            detailUrl: buildApiUrl(source, {'ac': 'detail', 'ids': id}),
            author: actor.isEmpty ? null : actor,
            coverUrl: pic.isEmpty ? null : pic,
            summary: des.isEmpty ? null : des,
            latestChapter: note.isEmpty ? null : note,
            category: type.isEmpty ? null : type,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static OnlineWorkDetail _parseJsonDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String raw,
  ) {
    final decoded = jsonDecode(raw);
    final list = decoded is Map ? decoded['list'] : decoded;
    if (list is! List || list.isEmpty || list.first is! Map) {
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
    final v = Map<String, dynamic>.from(list.first as Map);
    final title = (v['vod_name'] ?? '').toString().trim();
    final pic = (v['vod_pic'] ?? '').toString().trim();
    final actor = (v['vod_actor'] ?? v['vod_director'] ?? '').toString().trim();
    final content = _stripHtml(
      (v['vod_content'] ?? v['vod_blurb'] ?? '').toString(),
    );
    final typeName = (v['type_name'] ?? '').toString().trim();
    final playFrom = (v['vod_play_from'] ?? '').toString();
    final playUrl = (v['vod_play_url'] ?? '').toString();

    final chapters = _parsePlayUrlRoutes(playFrom, playUrl);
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
  }

  static OnlineWorkDetail _parseXmlDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String raw,
  ) {
    final doc = XmlDocument.parse(raw);
    final video = doc.findAllElements('video').firstOrNull;
    if (video == null) {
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
    String textOf(String tag) =>
        video.findElements(tag).firstOrNull?.innerText.trim() ?? '';
    final title = textOf('name');
    final pic = textOf('pic');
    final actor = textOf('actor');
    final des = _stripHtml(textOf('des'));
    final type = textOf('type');

    final froms = <String>[];
    final urls = <String>[];
    for (final dd in video.findAllElements('dd')) {
      final flag = (dd.getAttribute('flag') ?? '').trim();
      final body = dd.innerText.trim();
      if (body.isNotEmpty) {
        froms.add(flag.isNotEmpty ? flag : 'Route ${froms.length + 1}');
        urls.add(body);
      }
    }
    final chapters = _parsePlayUrlRoutes(froms.join(r'$$$'), urls.join(r'$$$'));
    return OnlineWorkDetail(
      source: source,
      title: title.isNotEmpty ? title : item.title,
      detailUrl: item.detailUrl,
      chapters: chapters,
      author: actor.isNotEmpty ? actor : item.author,
      coverUrl: pic.isNotEmpty ? pic : item.coverUrl,
      summary: des.isNotEmpty ? des : item.summary,
      category: type.isNotEmpty ? type : item.category,
    );
  }

  /// Parses MacCMS `vod_play_from` + `vod_play_url` (`route1$$$route2`,
  /// `ep1$url1#ep2$url2`), preferring direct `.m3u8`/`.mp4` playable routes
  /// ahead of HTML iframe routes.
  static List<OnlineChapter> _parsePlayUrlRoutes(
    String rawFrom,
    String rawPlayUrl,
  ) {
    if (rawPlayUrl.trim().isEmpty) return const [];
    final routeNames = rawFrom.split(r'$$$').map((s) => s.trim()).toList();
    final routeBodies = rawPlayUrl.split(r'$$$');

    final parsedRoutes = <({
      String routeName,
      bool isDirectMedia,
      List<({String title, String url})> episodes,
    })>[];

    for (var r = 0; r < routeBodies.length; r++) {
      final routeBody = routeBodies[r].trim();
      if (routeBody.isEmpty) continue;
      final routeName = (r < routeNames.length && routeNames[r].isNotEmpty)
          ? routeNames[r]
          : 'Route ${r + 1}';
      final eps = <({String title, String url})>[];
      var directHits = 0;

      for (final rawEp in routeBody.split('#')) {
        final ep = rawEp.trim();
        if (ep.isEmpty) continue;
        final dollar = ep.indexOf(r'$');
        var epUrl = dollar >= 0 ? ep.substring(dollar + 1).trim() : ep;
        final epTitle = dollar >= 0 ? ep.substring(0, dollar).trim() : 'EP ${eps.length + 1}';
        if (epUrl.startsWith('//')) {
          epUrl = 'https:$epUrl';
        }
        if (epUrl.isEmpty ||
            !(epUrl.startsWith('http://') || epUrl.startsWith('https://'))) {
          continue;
        }
        final lowUrl = epUrl.toLowerCase();
        if (lowUrl.contains('.m3u8') ||
            lowUrl.contains('.mp4') ||
            lowUrl.contains('.flv') ||
            lowUrl.contains('.mkv')) {
          directHits++;
        }
        eps.add((
          title: epTitle.isNotEmpty ? epTitle : 'EP ${eps.length + 1}',
          url: epUrl,
        ));
      }

      if (eps.isNotEmpty) {
        parsedRoutes.add((
          routeName: routeName,
          isDirectMedia: directHits > 0 || routeName.toLowerCase().contains('m3u8'),
          episodes: eps,
        ));
      }
    }

    if (parsedRoutes.isEmpty) return const [];
    // Sort direct playable `.m3u8`/`.mp4` routes first.
    parsedRoutes.sort((a, b) {
      if (a.isDirectMedia == b.isDirectMedia) return 0;
      return a.isDirectMedia ? -1 : 1;
    });

    final chapters = <OnlineChapter>[];
    final multiRoute = parsedRoutes.length > 1;
    for (final route in parsedRoutes) {
      final prefix = multiRoute ? '[${route.routeName}] ' : '';
      for (final ep in route.episodes) {
        chapters.add(
          OnlineChapter(
            index: chapters.length,
            title: '$prefix${ep.title}',
            url: ep.url,
          ),
        );
      }
    }
    return chapters;
  }

  static String _stripHtml(String raw) {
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
