import 'dart:convert';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// A single playable live stream line belonging to an IPTV channel.
class IptvChannelRoute {
  const IptvChannelRoute({
    required this.url,
    this.label,
    this.headers = const {},
  });

  final String url;
  final String? label;
  final Map<String, String> headers;
}

/// An aggregated IPTV channel containing one or more backup stream lines.
class IptvChannel {
  const IptvChannel({
    required this.name,
    required this.group,
    this.logoUrl,
    required this.routes,
  });

  final String name;
  final String group;
  final String? logoUrl;
  final List<IptvChannelRoute> routes;
}

/// Pure-Dart parser for **IPTV Live Playlists** supporting both standard
/// `#EXTM3U` (`#EXTINF` / `#EXTVLCOPT`) and TVBox TXT (`Group,#genre#` +
/// `Channel,url1#url2`) formats.
abstract final class IptvLiveParser {
  /// Parses raw M3U or TVBox TXT playlist text into grouped, deduplicated
  /// [IptvChannel] entries (combining backup routes under the same channel).
  static List<IptvChannel> parseChannels(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    final head = trimmed.length > 512 ? trimmed.substring(0, 512) : trimmed;
    if (head.toUpperCase().startsWith('#EXTM3U')) {
      return _parseM3u(trimmed);
    }
    return _parseTvBoxTxt(trimmed);
  }

  /// Converts parsed [channels] into MediaNook [OnlineSearchResult] cards.
  static List<OnlineSearchResult> toSearchResults(
    OnlineRuleSource source,
    List<IptvChannel> channels, {
    String query = '',
    int page = 1,
    int pageSize = 80,
  }) {
    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? channels
        : channels
            .where(
              (c) =>
                  c.name.toLowerCase().contains(q) ||
                  c.group.toLowerCase().contains(q),
            )
            .toList(growable: false);

    final start = ((page - 1) * pageSize).clamp(0, filtered.length);
    final end = (start + pageSize).clamp(0, filtered.length);
    final slice = filtered.sublist(start, end);

    return [
      for (final ch in slice)
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: MediaType.video,
          title: ch.name,
          detailUrl: encodeChannelRef(group: ch.group, name: ch.name),
          coverUrl: ch.logoUrl,
          category: ch.group.isEmpty ? null : ch.group,
          latestChapter: ch.routes.length > 1
              ? '${ch.routes.length} 条线路'
              : '直播源',
        ),
    ];
  }

  /// Builds an [OnlineWorkDetail] for a single IPTV channel with all of its
  /// backup stream routes exposed as selectable chapters/lines.
  static OnlineWorkDetail buildChannelDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    List<IptvChannel> channels,
  ) {
    final ref = decodeChannelRef(item.detailUrl);
    IptvChannel? matched;
    if (ref != null) {
      for (final ch in channels) {
        if (ch.group == ref.group && ch.name == ref.name) {
          matched = ch;
          break;
        }
      }
      matched ??= channels
          .where((c) => c.name.toLowerCase() == ref.name.toLowerCase())
          .firstOrNull;
    }
    matched ??= channels
        .where((c) => c.name.toLowerCase() == item.title.toLowerCase())
        .firstOrNull;

    if (matched == null) {
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: const [],
        coverUrl: item.coverUrl,
        category: item.category,
      );
    }

    final chapters = <OnlineChapter>[];
    for (var i = 0; i < matched.routes.length; i++) {
      final route = matched.routes[i];
      final suffix = (route.label != null && route.label!.isNotEmpty)
          ? route.label!
          : '线路 ${i + 1}';
      chapters.add(
        OnlineChapter(
          index: i,
          title: '${matched.name} · $suffix',
          url: encodeRouteRef(route),
        ),
      );
    }

    return OnlineWorkDetail(
      source: source,
      title: matched.name,
      detailUrl: item.detailUrl,
      chapters: chapters,
      coverUrl: matched.logoUrl ?? item.coverUrl,
      category: matched.group.isEmpty ? item.category : matched.group,
      summary: '共 ${matched.routes.length} 条直播线路',
    );
  }

  static String encodeChannelRef({
    required String group,
    required String name,
  }) =>
      'iptv://channel?g=${Uri.encodeQueryComponent(group)}'
      '&n=${Uri.encodeQueryComponent(name)}';

  static ({String group, String name})? decodeChannelRef(String detailUrl) {
    final uri = Uri.tryParse(detailUrl);
    if (uri == null || uri.scheme != 'iptv' || uri.host != 'channel') {
      return null;
    }
    final name = uri.queryParameters['n'] ?? '';
    if (name.isEmpty) return null;
    return (group: uri.queryParameters['g'] ?? '', name: name);
  }

  static String encodeRouteRef(IptvChannelRoute route) {
    if (route.headers.isEmpty) return route.url;
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'url': route.url, 'headers': route.headers})),
    );
    return 'iptv-route://$payload';
  }

  static ({String url, Map<String, String> headers}) decodeRouteRef(
    String chapterUrl,
  ) {
    const prefix = 'iptv-route://';
    if (chapterUrl.startsWith(prefix)) {
      try {
        final b64 = chapterUrl.substring(prefix.length);
        final decoded = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(b64))),
        );
        if (decoded is Map) {
          final url = (decoded['url'] ?? '').toString().trim();
          final headers = <String, String>{};
          if (decoded['headers'] is Map) {
            (decoded['headers'] as Map).forEach((k, v) {
              final ks = k?.toString().trim() ?? '';
              final vs = v?.toString().trim() ?? '';
              if (ks.isNotEmpty && vs.isNotEmpty) headers[ks] = vs;
            });
          }
          if (url.isNotEmpty) return (url: url, headers: headers);
        }
      } catch (_) {}
    }
    return _parseInlineStreamParams(chapterUrl);
  }

  // ---- Format Parsers ----

  static List<IptvChannel> _parseM3u(String raw) {
    final lines = const LineSplitter().convert(raw);
    final builders = <String, _ChannelBuilder>{};

    String? pendingName;
    String pendingGroup = '直播';
    String? pendingLogo;
    final pendingHeaders = <String, String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.toUpperCase().startsWith('#EXTINF:')) {
        pendingGroup = _extractM3uAttr(line, 'group-title') ?? '直播';
        pendingLogo = _extractM3uAttr(line, 'tvg-logo');
        final commaIdx = line.lastIndexOf(',');
        pendingName = commaIdx >= 0
            ? line.substring(commaIdx + 1).trim()
            : (_extractM3uAttr(line, 'tvg-name') ?? '');
        pendingHeaders.clear();
        continue;
      }

      if (line.toUpperCase().startsWith('#EXTVLCOPT:')) {
        final opt = line.substring('#EXTVLCOPT:'.length).trim();
        final eq = opt.indexOf('=');
        if (eq > 0) {
          final key = opt.substring(0, eq).trim().toLowerCase();
          final val = opt.substring(eq + 1).trim();
          if (val.isNotEmpty) {
            if (key == 'http-user-agent') pendingHeaders['User-Agent'] = val;
            if (key == 'http-referrer') pendingHeaders['Referer'] = val;
          }
        }
        continue;
      }

      if (line.startsWith('#')) continue;

      if (line.startsWith('http://') ||
          line.startsWith('https://') ||
          line.startsWith('rtmp://') ||
          line.startsWith('rtsp://')) {
        final name = (pendingName != null && pendingName.isNotEmpty)
            ? pendingName
            : (Uri.tryParse(line)?.pathSegments.lastOrNull ?? 'Channel');
        final parsed = _parseInlineStreamParams(line);
        final headers = <String, String>{...pendingHeaders, ...parsed.headers};
        _addRoute(
          builders,
          group: pendingGroup,
          name: name,
          logo: pendingLogo,
          route: IptvChannelRoute(url: parsed.url, headers: headers),
        );
        pendingName = null;
        pendingLogo = null;
        pendingHeaders.clear();
      }
    }

    return [for (final b in builders.values) b.build()];
  }

  static List<IptvChannel> _parseTvBoxTxt(String raw) {
    final lines = const LineSplitter().convert(raw);
    final builders = <String, _ChannelBuilder>{};
    var currentGroup = '直播';

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('//')) {
        continue;
      }
      final comma = line.indexOf(',');
      if (comma <= 0) continue;

      final left = line.substring(0, comma).trim();
      final right = line.substring(comma + 1).trim();
      if (left.isEmpty || right.isEmpty) continue;

      if (right.toLowerCase() == '#genre#') {
        currentGroup = left;
        continue;
      }

      // TVBox TXT allows multiple backup streams separated by `#`.
      final urlParts = _splitTxtRoutes(right);
      for (final part in urlParts) {
        String rawUrl = part;
        String? label;
        final dollarIdx = part.lastIndexOf(r'$');
        if (dollarIdx > 8) {
          final candidateLabel = part.substring(dollarIdx + 1).trim();
          final beforeDollar = part.substring(0, dollarIdx).trim();
          if (candidateLabel.isNotEmpty &&
              !candidateLabel.contains('/') &&
              (beforeDollar.startsWith('http://') ||
                  beforeDollar.startsWith('https://'))) {
            rawUrl = beforeDollar;
            label = candidateLabel;
          }
        }
        final parsed = _parseInlineStreamParams(rawUrl);
        if (parsed.url.isEmpty) continue;
        _addRoute(
          builders,
          group: currentGroup,
          name: left,
          route: IptvChannelRoute(
            url: parsed.url,
            label: label,
            headers: parsed.headers,
          ),
        );
      }
    }

    return [for (final b in builders.values) b.build()];
  }

  static List<String> _splitTxtRoutes(String rawRight) {
    final out = <String>[];
    for (final piece in rawRight.split(RegExp(r'#(?=(?:https?|rtmp|rtsp)://)'))) {
      final t = piece.trim();
      if (t.startsWith('http://') ||
          t.startsWith('https://') ||
          t.startsWith('rtmp://') ||
          t.startsWith('rtsp://')) {
        out.add(t);
      }
    }
    return out;
  }

  static ({String url, Map<String, String> headers}) _parseInlineStreamParams(
    String raw,
  ) {
    final trimmed = raw.trim();
    final pipe = trimmed.indexOf('|');
    if (pipe <= 0) return (url: trimmed, headers: const {});

    final url = trimmed.substring(0, pipe).trim();
    final paramStr = trimmed.substring(pipe + 1).trim();
    final headers = <String, String>{};
    for (final kv in paramStr.split('&')) {
      final eq = kv.indexOf('=');
      if (eq <= 0) continue;
      final k = Uri.decodeComponent(kv.substring(0, eq).trim());
      final v = Uri.decodeComponent(kv.substring(eq + 1).trim());
      if (k.isNotEmpty && v.isNotEmpty) {
        headers[k] = v;
      }
    }
    return (url: url, headers: headers);
  }

  static String? _extractM3uAttr(String line, String attr) {
    final m = RegExp(
      '$attr\\s*=\\s*"([^"]*)"',
      caseSensitive: false,
    ).firstMatch(line);
    final val = m?.group(1)?.trim() ?? '';
    return val.isEmpty ? null : val;
  }

  static void _addRoute(
    Map<String, _ChannelBuilder> builders, {
    required String group,
    required String name,
    String? logo,
    required IptvChannelRoute route,
  }) {
    final key = '${group.toLowerCase()}::${name.toLowerCase()}';
    final builder = builders.putIfAbsent(
      key,
      () => _ChannelBuilder(name: name, group: group, logoUrl: logo),
    );
    builder.logoUrl ??= logo;
    if (builder.seenUrls.add(route.url)) {
      builder.routes.add(route);
    }
  }
}

class _ChannelBuilder {
  _ChannelBuilder({
    required this.name,
    required this.group,
    this.logoUrl,
  });

  final String name;
  final String group;
  String? logoUrl;
  final List<IptvChannelRoute> routes = [];
  final Set<String> seenUrls = {};

  IptvChannel build() => IptvChannel(
        name: name,
        group: group,
        logoUrl: logoUrl,
        routes: List.unmodifiable(routes),
      );
}
