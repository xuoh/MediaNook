import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_convert/enough_convert.dart';

import '../../../core/utils/text_encoding.dart';
import '../../../domain/datasources/online_source_service.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/online_source_adapters.dart';
import '../../../domain/entities/online_source_entities.dart';
import '../../../domain/entities/reflow_book.dart';
import '../../parsers/drpy_js_runtime.dart';
import '../../parsers/epub_parser.dart';
import '../../parsers/iptv_live_parser.dart';
import '../../parsers/lx_music_js_runtime.dart';
import '../../parsers/maccms_parser.dart';
import '../../parsers/musicfree_js_runtime.dart';
import '../../parsers/online_rule_evaluator.dart';
import '../../parsers/online_rule_runner.dart';
import '../../parsers/podcast_rss_parser.dart';
import '../../parsers/self_hosted_media_parser.dart';
import '../../parsers/subsonic_parser.dart';
import '../../parsers/tvbox_config_unwrapper.dart';
import '../../parsers/tvbox_remote_parser.dart';
import '../../parsers/txt_parser.dart';
import '../../parsers/venera_js_runtime.dart';
import 'local_hls_proxy_server.dart';
import 'windows_proxy_resolver.dart';

/// Concrete HTTP & rule execution engine implementing [OnlineSourceService]
/// (all `dart:io` networking strictly isolated inside `lib/data/`).
class HttpOnlineSourceClient implements OnlineSourceService {
  HttpOnlineSourceClient({
    this.enableJsSandbox = true,
    this.allowJsNetwork = true,
    this.followSystemProxy = true,
    this.jsTimeout = const Duration(seconds: 3),
    this.allowLoopbackForJsTest = false,
  });

  final bool enableJsSandbox;
  final bool allowJsNetwork;
  final bool followSystemProxy;
  final Duration jsTimeout;
  final bool allowLoopbackForJsTest;

  static const Duration _timeout = Duration(seconds: 20);
  static final _requestPlaceholder = RegExp(
    r'\{\{\s*(key|page)\s*\}\}|\{(query|page)\}',
    caseSensitive: false,
  );
  static const int _maxRemoteBookBytes = 64 * 1024 * 1024;
  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  /// Bounded in-memory cache (max 3 archives) for downloaded OPDS / Jellyfin
  /// EPUB & TXT books so switching chapters is instant with zero temp files.
  final LinkedHashMap<String, Uint8List> _remoteBookBytesCache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, String> _jellyfinUserIdCache = <String, String>{};
  final LinkedHashMap<String, ({DateTime fetchedAt, List<IptvChannel> channels})>
      _iptvChannelCache =
      LinkedHashMap<String, ({DateTime fetchedAt, List<IptvChannel> channels})>();

  HttpClient _createHttpClient(String? httpProxy) {
    final client = HttpClient()..connectionTimeout = _timeout;
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    return client;
  }

  OnlineRuleRunner _runnerFor(OnlineRuleSource source, String? httpProxy) {
    return OnlineRuleRunner(
      source: source,
      enableJsSandbox: enableJsSandbox,
      allowJsNetwork: allowJsNetwork,
      followSystemProxy: followSystemProxy,
      httpProxy: httpProxy,
      jsTimeout: jsTimeout,
      allowLoopbackForTest: allowLoopbackForJsTest,
    );
  }

  /// Max auto-followed "next page" hops for multi-page TOC / chapter bodies.
  static const int maxContentPageHops = 40;

  /// Extracts the first runnable URL template from a Legado-style `exploreUrl`.
  static String _extractPrimaryExploreTemplate(String raw) {
    final entries = OnlineExploreEntry.parseAll(raw);
    return entries.isEmpty ? '' : entries.first.urlTemplate;
  }

  Future<String?> _extractNextPageUrl({
    required OnlineRuleRunner runner,
    required String body,
    required String pageUrl,
    required String nextRule,
  }) async {
    final rule = nextRule.trim();
    if (rule.isEmpty) return null;
    if (!enableJsSandbox && OnlineRuleSource.containsUnsupportedScript(rule)) {
      return null;
    }
    final raw = (await runner.extractString(
      body,
      rule,
      baseUrl: pageUrl,
    ))
        .trim();
    if (raw.isEmpty) return null;
    final resolved = OnlineRuleEvaluator.resolveUrl(pageUrl, raw);
    if (resolved.isEmpty || resolved == pageUrl) return null;
    return resolved;
  }

  static String _encodeQueryForCharset(String query, String charset) {
    final cs = charset.trim().toLowerCase();
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      try {
        final bytes = const GbkEncoder().convert(query);
        final sb = StringBuffer();
        for (final b in bytes) {
          final isUnreserved = (b >= 0x41 && b <= 0x5A) ||
              (b >= 0x61 && b <= 0x7A) ||
              (b >= 0x30 && b <= 0x39) ||
              b == 0x2D ||
              b == 0x5F ||
              b == 0x2E ||
              b == 0x7E;
          if (isUnreserved) {
            sb.writeCharCode(b);
          } else if (b == 0x20) {
            sb.write('+');
          } else {
            sb.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
          }
        }
        return sb.toString();
      } catch (_) {
        return Uri.encodeQueryComponent(query);
      }
    }
    return Uri.encodeQueryComponent(query);
  }

  /// Parses Legado-style `url,{"method":"POST","body":"...","headers":{...},"charset":"gbk"}`
  /// OR plain URL templates containing `{{key}}` / `{query}` / `{{page}}` / `{page}`.
  ({
    String url,
    String method,
    String? body,
    String charset,
    Map<String, String> extraHeaders,
  }) _resolveRequestSpec({
    required OnlineRuleSource source,
    required String rawTemplate,
    String query = '',
    int page = 1,
    String defaultMethod = 'GET',
    String defaultBody = '',
  }) {
    String urlPart = rawTemplate.trim();
    String method = defaultMethod.toUpperCase();
    String? body = defaultBody.trim().isEmpty ? null : defaultBody;
    String charset = source.charset;
    final extraHeaders = <String, String>{};

    // Detect Legado-style `,{"method":...}` JSON option block at the end.
    final commaBrace = urlPart.indexOf(',{');
    if (commaBrace > 0 && urlPart.endsWith('}')) {
      final optStr = urlPart.substring(commaBrace + 1);
      try {
        final opt = jsonDecode(optStr);
        if (opt is Map) {
          urlPart = urlPart.substring(0, commaBrace).trim();
          if (opt['method'] is String) {
            method = (opt['method'] as String).trim().toUpperCase();
          }
          if (opt['charset'] is String &&
              (opt['charset'] as String).trim().isNotEmpty) {
            charset = (opt['charset'] as String).trim();
          }
          if (opt['body'] is String) {
            body = opt['body'] as String;
          } else if (opt['body'] != null) {
            body = jsonEncode(opt['body']);
          }
          if (opt['headers'] is Map) {
            (opt['headers'] as Map).forEach((k, v) {
              if (k is String && v != null) extraHeaders[k] = v.toString();
            });
          }
        }
      } catch (_) {}
    }

    final encodedQuery = _encodeQueryForCharset(query, charset);
    String substitute(String template, String keyword) =>
        template.replaceAllMapped(_requestPlaceholder, (match) {
          final name = match[1] ?? match[2]!;
          return name.toLowerCase() == 'page' ? '$page' : keyword;
        });

    final resolvedUrl = OnlineRuleEvaluator.resolveUrl(
      source.normalizedBaseUrl,
      substitute(urlPart, encodedQuery),
    );
    String? resolvedBody;
    if (body != null) {
      final trimmed = body.trimLeft();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        final quoted = jsonEncode(query);
        resolvedBody = substitute(body, quoted.substring(1, quoted.length - 1));
      } else {
        resolvedBody = substitute(body, encodedQuery);
      }
    }

    return (
      url: resolvedUrl,
      method: method,
      body: resolvedBody,
      charset: charset,
      extraHeaders: extraHeaders,
    );
  }

  static const int _maxHttpRedirects = 6;

  Future<Uint8List> _fetchRawBytes({
    required String url,
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    var currentUri = Uri.parse(TvBoxConfigUnwrapper.encodeIdnUri(url));
    var currentMethod = method.trim().toUpperCase();
    var currentBody = body;
    var currentHeaders = Map<String, String>.from(headers);
    final client = _createHttpClient(httpProxy);
    try {
      for (var hop = 0; hop <= _maxHttpRedirects; hop++) {
        final HttpClientRequest req;
        if (currentMethod == 'POST') {
          req = await client.postUrl(currentUri).timeout(_timeout);
        } else {
          req = await client.getUrl(currentUri).timeout(_timeout);
        }
        // Handle redirects explicitly so POST requests (e.g. HTTP -> HTTPS 301/302
        // or 307/308 API redirects) are followed reliably instead of failing with HTTP 302.
        req.followRedirects = false;
        req.headers.set('User-Agent', _defaultUserAgent);
        req.headers.set('Accept', '*/*');
        currentHeaders.forEach(req.headers.set);

        if (currentMethod == 'POST' && currentBody != null) {
          final trimmed = currentBody.trimLeft();
          req.headers.contentType ??=
              (trimmed.startsWith('{') || trimmed.startsWith('['))
                  ? ContentType.json
                  : ContentType(
                      'application',
                      'x-www-form-urlencoded',
                      charset: 'utf-8',
                    );
          final encoded = utf8.encode(currentBody);
          req.headers.contentLength = encoded.length;
          req.add(encoded);
        }

        final resp = await req.close().timeout(_timeout);
        final status = resp.statusCode;
        final isRedirect = status == 301 ||
            status == 302 ||
            status == 303 ||
            status == 307 ||
            status == 308;
        final location = resp.headers.value(HttpHeaders.locationHeader)?.trim();
        if (isRedirect && location != null && location.isNotEmpty) {
          await resp.drain<void>();
          if (hop >= _maxHttpRedirects) {
            throw StateError('HTTP 重定向次数过多 ($currentUri)');
          }
          final nextUri = currentUri.resolve(
            TvBoxConfigUnwrapper.encodeIdnUri(location),
          );
          final sameHost =
              nextUri.host.toLowerCase() == currentUri.host.toLowerCase();
          if (!sameHost) {
            currentHeaders.removeWhere((k, _) {
              final low = k.toLowerCase();
              return low == 'authorization' || low == 'cookie';
            });
          }
          if (status == 303) {
            currentMethod = 'GET';
            currentBody = null;
          } else if ((status == 301 || status == 302) &&
              currentMethod == 'POST') {
            final isSchemeOrSamePathUpgrade =
                nextUri.path == currentUri.path &&
                    (currentUri.scheme == 'http' && nextUri.scheme == 'https' ||
                        sameHost);
            if (!isSchemeOrSamePathUpgrade) {
              currentMethod = 'GET';
              currentBody = null;
            }
          }
          currentUri = nextUri;
          continue;
        }

        final rawBytes = await _readBytes(resp);
        if (status < 200 || status >= 300) {
          throw StateError('HTTP $status ($currentUri)');
        }
        return rawBytes;
      }
      throw StateError('HTTP 重定向次数过多 ($url)');
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _fetchText({
    required String url,
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    String charsetHint = '',
    String? httpProxy,
  }) async {
    final rawBytes = await _fetchRawBytes(
      url: url,
      method: method,
      body: body,
      headers: headers,
      httpProxy: httpProxy,
    );
    if (rawBytes.isEmpty) return '';

    final cs = charsetHint.trim().toLowerCase();
    if (cs == 'utf-8' || cs == 'utf8') {
      return utf8.decode(rawBytes, allowMalformed: true);
    }
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.gbk,
      ).text;
    }
    if (cs == 'big5') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.big5,
      ).text;
    }
    if (cs == 'shift-jis' || cs == 'shift_jis' || cs == 'sjis') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.shiftJis,
      ).text;
    }
    return TextEncodingDetector.decodeBytes(rawBytes).text;
  }

  Future<List<OnlineSearchResult>> _parseListResponse({
    required OnlineRuleSource source,
    required OnlineRuleRunner runner,
    required OnlineListRule rule,
    required String body,
    required String pageUrl,
    String query = '',
    int page = 1,
  }) async {
    if (!rule.isConfigured) return const [];
    final nodes = await runner.selectNodes(
      body,
      rule.list,
      baseUrl: pageUrl,
      key: query,
      page: page,
    );
    if (nodes.isEmpty) return const [];

    final titles = await runner.extractStringBatch(
      nodes,
      rule.title,
      baseUrl: pageUrl,
      key: query,
      page: page,
    );
    final rawUrls = await runner.extractStringBatch(
      nodes,
      rule.url,
      baseUrl: pageUrl,
      key: query,
      page: page,
    );
    final rawCovers = rule.cover.isEmpty
        ? List<String>.filled(nodes.length, '')
        : await runner.extractStringBatch(
            nodes,
            rule.cover,
            baseUrl: pageUrl,
            key: query,
            page: page,
          );
    final authors = rule.author.isEmpty
        ? List<String>.filled(nodes.length, '')
        : await runner.extractStringBatch(
            nodes,
            rule.author,
            baseUrl: pageUrl,
            key: query,
            page: page,
          );
    final summaries = rule.summary.isEmpty
        ? List<String>.filled(nodes.length, '')
        : await runner.extractStringBatch(
            nodes,
            rule.summary,
            baseUrl: pageUrl,
            key: query,
            page: page,
          );
    final latests = rule.latestChapter.isEmpty
        ? List<String>.filled(nodes.length, '')
        : await runner.extractStringBatch(
            nodes,
            rule.latestChapter,
            baseUrl: pageUrl,
            key: query,
            page: page,
          );
    final cats = rule.category.isEmpty
        ? List<String>.filled(nodes.length, '')
        : await runner.extractStringBatch(
            nodes,
            rule.category,
            baseUrl: pageUrl,
            key: query,
            page: page,
          );

    final results = <OnlineSearchResult>[];
    final seenUrls = <String>{};

    for (var i = 0; i < nodes.length; i++) {
      final title = OnlineRuleEvaluator.firstNonEmptyLine(titles[i]);
      if (title.isEmpty) continue;
      final rawUrl = OnlineRuleEvaluator.firstNonEmptyLine(rawUrls[i]);
      final detailUrl = rawUrl.isEmpty
          ? pageUrl
          : OnlineRuleEvaluator.resolveUrl(pageUrl, rawUrl);
      if (detailUrl.isEmpty) continue;
      if (!seenUrls.add('$detailUrl::$title')) continue;

      final rawCover = OnlineRuleEvaluator.firstNonEmptyLine(rawCovers[i]);
      final coverUrl = rawCover.isEmpty
          ? null
          : OnlineRuleEvaluator.resolveUrl(pageUrl, rawCover);

      results.add(
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: source.mediaType,
          title: title,
          detailUrl: detailUrl,
          author: _nullIfEmpty(
            OnlineRuleEvaluator.firstNonEmptyLine(authors[i]),
          ),
          coverUrl: coverUrl,
          summary: _nullIfEmpty(summaries[i]),
          latestChapter: _nullIfEmpty(
            OnlineRuleEvaluator.firstNonEmptyLine(latests[i]),
          ),
          category: _nullIfEmpty(
            OnlineRuleEvaluator.firstNonEmptyLine(cats[i]),
          ),
        ),
      );
    }
    return results;
  }

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async {
    if (!source.hasSearch) return const [];
    switch (source.engineType) {
      case OnlineSourceEngineType.venera:
        if (!enableJsSandbox) {
          throw StateError('Venera .js sources require QuickJS sandbox enabled');
        }
        return VeneraJsRuntime.search(
          source: source,
          query: query.trim(),
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.musicFree:
        if (!enableJsSandbox) {
          throw StateError('MusicFree .js plugins require QuickJS sandbox enabled');
        }
        return MusicFreeJsRuntime.search(
          source: source,
          query: query.trim(),
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.lxMusic:
        return const [];
      case OnlineSourceEngineType.maccms:
        return _searchMacCms(source, query.trim(), page, httpProxy);
      case OnlineSourceEngineType.tvBoxRemote:
        return _searchTvBoxRemote(source, query.trim(), page, httpProxy);
      case OnlineSourceEngineType.drpyJs:
        if (!enableJsSandbox) {
          throw StateError('DRPY .js sources require QuickJS sandbox enabled');
        }
        return DrpyJsRuntime.search(
          source: source,
          query: query.trim(),
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 5).clamp(8000, 18000),
          ),
        );
      case OnlineSourceEngineType.iptvLive:
        final channels = await _loadIptvChannels(source, httpProxy);
        return IptvLiveParser.toSearchResults(
          source,
          channels,
          query: query.trim(),
          page: page,
        );
      case OnlineSourceEngineType.podcastRss:
        if (page > 1) return const [];
        final xml = await _fetchText(
          url: source.normalizedBaseUrl,
          headers: source.headers,
          httpProxy: httpProxy,
        );
        return PodcastRssParser.searchFeed(source, xml, query.trim());
      case OnlineSourceEngineType.subsonic:
        return _searchSubsonic(source, query.trim(), page, httpProxy);
      case OnlineSourceEngineType.jellyfin:
      case OnlineSourceEngineType.emby:
        return _queryJellyfinOrEmby(
          source: source,
          query: query.trim(),
          page: page,
          httpProxy: httpProxy,
        );
      case OnlineSourceEngineType.opds:
        return _searchOpds(source, query.trim(), httpProxy);
      case OnlineSourceEngineType.rule:
        break;
    }
    final runner = _runnerFor(source, httpProxy);
    final evaluatedSearchUrl = await runner.evalUrlTemplate(
      source.searchUrl,
      key: query.trim(),
      page: page,
    );
    if (evaluatedSearchUrl.isEmpty) return const [];
    final spec = _resolveRequestSpec(
      source: source,
      rawTemplate: evaluatedSearchUrl,
      query: query.trim(),
      page: page,
      defaultMethod: source.searchMethod,
      defaultBody: source.searchBody,
    );
    final mergedHeaders = <String, String>{
      'Referer': source.normalizedBaseUrl,
      ...source.headers,
      ...spec.extraHeaders,
    };
    final body = await _fetchText(
      url: spec.url,
      method: spec.method,
      body: spec.body,
      headers: mergedHeaders,
      charsetHint: spec.charset,
      httpProxy: httpProxy,
    );
    return _parseListResponse(
      source: source,
      runner: runner,
      rule: source.searchRule,
      body: body,
      pageUrl: spec.url,
      query: query.trim(),
      page: page,
    );
  }

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) async {
    switch (source.engineType) {
      case OnlineSourceEngineType.venera:
        if (!enableJsSandbox) {
          throw StateError('Venera .js sources require QuickJS sandbox enabled');
        }
        return VeneraJsRuntime.explore(
          source: source,
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.musicFree:
        if (!enableJsSandbox) {
          throw StateError('MusicFree .js plugins require QuickJS sandbox enabled');
        }
        return MusicFreeJsRuntime.explore(
          source: source,
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.lxMusic:
        return const [];
      case OnlineSourceEngineType.maccms:
        return _exploreMacCms(source, page, httpProxy);
      case OnlineSourceEngineType.tvBoxRemote:
        return _exploreTvBoxRemote(source, page, httpProxy);
      case OnlineSourceEngineType.drpyJs:
        if (!enableJsSandbox) {
          throw StateError('DRPY .js sources require QuickJS sandbox enabled');
        }
        return DrpyJsRuntime.explore(
          source: source,
          page: page,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 5).clamp(8000, 18000),
          ),
        );
      case OnlineSourceEngineType.iptvLive:
        final channels = await _loadIptvChannels(source, httpProxy);
        return IptvLiveParser.toSearchResults(
          source,
          channels,
          page: page,
        );
      case OnlineSourceEngineType.podcastRss:
        if (page > 1) return const [];
        final xml = await _fetchText(
          url: source.normalizedBaseUrl,
          headers: source.headers,
          httpProxy: httpProxy,
        );
        final parsed = PodcastRssParser.parseFeed(source, xml);
        return parsed.episodes.isEmpty ? const [] : [parsed.showItem];
      case OnlineSourceEngineType.subsonic:
        return _exploreSubsonic(source, page, httpProxy);
      case OnlineSourceEngineType.jellyfin:
      case OnlineSourceEngineType.emby:
        return _queryJellyfinOrEmby(
          source: source,
          query: '',
          page: page,
          httpProxy: httpProxy,
        );
      case OnlineSourceEngineType.opds:
        return _exploreOpds(source, httpProxy);
      case OnlineSourceEngineType.rule:
        break;
    }
    final templateRaw = (exploreUrl ?? source.exploreUrl).trim();
    if (templateRaw.isEmpty && !source.hasExplore) return const [];
    final runner = _runnerFor(source, httpProxy);
    var primaryExplore = exploreUrl != null && exploreUrl.trim().isNotEmpty
        ? exploreUrl.trim()
        : _extractPrimaryExploreTemplate(source.exploreUrl);
    if (primaryExplore.isEmpty) return const [];

    // If `source.exploreUrl` itself is a JS generator (`@js:` / `<js>`), evaluate
    // it first and extract the primary entry from its output.
    if (exploreUrl == null &&
        OnlineRuleSource.containsUnsupportedScript(source.exploreUrl)) {
      final generated = await runner.evalUrlTemplate(
        source.exploreUrl,
        page: page,
      );
      primaryExplore = _extractPrimaryExploreTemplate(generated);
      if (primaryExplore.isEmpty) return const [];
    } else {
      primaryExplore = await runner.evalUrlTemplate(
        primaryExplore,
        page: page,
      );
      if (primaryExplore.isEmpty) return const [];
    }

    final spec = _resolveRequestSpec(
      source: source,
      rawTemplate: primaryExplore,
      page: page,
    );
    final mergedHeaders = <String, String>{
      'Referer': source.normalizedBaseUrl,
      ...source.headers,
      ...spec.extraHeaders,
    };
    final body = await _fetchText(
      url: spec.url,
      method: spec.method,
      body: spec.body,
      headers: mergedHeaders,
      charsetHint: spec.charset,
      httpProxy: httpProxy,
    );
    final rule = source.exploreRule.isConfigured
        ? source.exploreRule
        : source.searchRule;
    return _parseListResponse(
      source: source,
      runner: runner,
      rule: rule,
      body: body,
      pageUrl: spec.url,
      page: page,
    );
  }

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) async {
    switch (source.engineType) {
      case OnlineSourceEngineType.venera:
        if (!enableJsSandbox) {
          throw StateError('Venera .js sources require QuickJS sandbox enabled');
        }
        return VeneraJsRuntime.fetchDetailAndToc(
          source: source,
          item: item,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.musicFree:
        if (!enableJsSandbox) {
          throw StateError('MusicFree .js plugins require QuickJS sandbox enabled');
        }
        return MusicFreeJsRuntime.fetchDetailAndToc(
          source: source,
          item: item,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
          ),
        );
      case OnlineSourceEngineType.lxMusic:
        return OnlineWorkDetail(
          source: source,
          title: item.title,
          detailUrl: item.detailUrl,
          chapters: [
            OnlineChapter(index: 0, title: item.title, url: item.detailUrl),
          ],
          author: item.author,
          coverUrl: item.coverUrl,
          summary: item.summary,
          category: item.category,
        );
      case OnlineSourceEngineType.maccms:
        return _fetchMacCmsDetail(source, item, httpProxy);
      case OnlineSourceEngineType.tvBoxRemote:
        return _fetchTvBoxRemoteDetail(source, item, httpProxy);
      case OnlineSourceEngineType.drpyJs:
        if (!enableJsSandbox) {
          throw StateError('DRPY .js sources require QuickJS sandbox enabled');
        }
        return DrpyJsRuntime.fetchDetailAndToc(
          source: source,
          item: item,
          httpProxy: httpProxy,
          followSystemProxy: followSystemProxy,
          allowNetwork: allowJsNetwork,
          allowLoopbackForTest: allowLoopbackForJsTest,
          timeout: Duration(
            milliseconds: (jsTimeout.inMilliseconds * 5).clamp(8000, 18000),
          ),
        );
      case OnlineSourceEngineType.iptvLive:
        final channels = await _loadIptvChannels(source, httpProxy);
        return IptvLiveParser.buildChannelDetail(source, item, channels);
      case OnlineSourceEngineType.subsonic:
        return _fetchSubsonicDetail(source, item, httpProxy);
      case OnlineSourceEngineType.podcastRss:
        final xml = await _fetchText(
          url: source.normalizedBaseUrl,
          headers: source.headers,
          httpProxy: httpProxy,
        );
        final parsed = PodcastRssParser.parseFeed(source, xml);
        return OnlineWorkDetail(
          source: source,
          title: parsed.showItem.title,
          detailUrl: item.detailUrl,
          chapters: parsed.episodes,
          author: parsed.showItem.author ?? item.author,
          coverUrl: parsed.showItem.coverUrl ?? item.coverUrl,
          summary: parsed.showItem.summary ?? item.summary,
          category: parsed.showItem.category ?? item.category,
        );
      case OnlineSourceEngineType.jellyfin:
      case OnlineSourceEngineType.emby:
        return _fetchJellyfinDetail(source, item, httpProxy);
      case OnlineSourceEngineType.opds:
        return _fetchOpdsBookDetail(source, item, httpProxy);
      case OnlineSourceEngineType.rule:
        break;
    }
    final runner = _runnerFor(source, httpProxy);
    final mergedHeaders = <String, String>{
      'Referer': source.normalizedBaseUrl,
      ...source.headers,
    };
    final detailBody = await _fetchText(
      url: item.detailUrl,
      headers: mergedHeaders,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );

    final dRule = source.detailRule;
    var detailNode = detailBody;
    if (dRule.init.isNotEmpty) {
      final initialized = (await runner.extractString(
        detailBody,
        dRule.init,
        baseUrl: item.detailUrl,
        title: item.title,
      ))
          .trim();
      if (initialized.isNotEmpty) {
        detailNode = initialized;
      }
    }

    final title = dRule.title.isNotEmpty
        ? (_nullIfEmpty(
              OnlineRuleEvaluator.firstNonEmptyLine(
                await runner.extractString(
                  detailNode,
                  dRule.title,
                  baseUrl: item.detailUrl,
                  title: item.title,
                ),
              ),
            ) ??
            item.title)
        : item.title;
    final author = dRule.author.isNotEmpty
        ? (_nullIfEmpty(
              OnlineRuleEvaluator.firstNonEmptyLine(
                await runner.extractString(
                  detailNode,
                  dRule.author,
                  baseUrl: item.detailUrl,
                  title: title,
                ),
              ),
            ) ??
            item.author)
        : item.author;
    final rawCover = dRule.cover.isNotEmpty
        ? OnlineRuleEvaluator.firstNonEmptyLine(
            await runner.extractString(
              detailNode,
              dRule.cover,
              baseUrl: item.detailUrl,
              title: title,
            ),
          )
        : '';
    final coverUrl = rawCover.isNotEmpty
        ? OnlineRuleEvaluator.resolveUrl(item.detailUrl, rawCover)
        : item.coverUrl;
    final summary = dRule.summary.isNotEmpty
        ? (_nullIfEmpty(
              await runner.extractString(
                detailNode,
                dRule.summary,
                baseUrl: item.detailUrl,
                title: title,
              ),
            ) ??
            item.summary)
        : item.summary;
    final category = dRule.category.isNotEmpty
        ? (_nullIfEmpty(
              OnlineRuleEvaluator.firstNonEmptyLine(
                await runner.extractString(
                  detailNode,
                  dRule.category,
                  baseUrl: item.detailUrl,
                  title: title,
                ),
              ),
            ) ??
            item.category)
        : item.category;

    String tocBody = detailNode;
    String tocPageUrl = item.detailUrl;
    if (dRule.tocUrl.isNotEmpty) {
      final rawTocUrl = OnlineRuleEvaluator.firstNonEmptyLine(
        await runner.extractString(
          detailNode,
          dRule.tocUrl,
          baseUrl: item.detailUrl,
          title: title,
        ),
      );
      if (rawTocUrl.isNotEmpty) {
        final tocSpec = _resolveRequestSpec(
          source: source,
          rawTemplate: rawTocUrl,
          defaultMethod: 'GET',
        );
        final resolvedTocUrl =
            OnlineRuleEvaluator.resolveUrl(item.detailUrl, tocSpec.url);
        if (resolvedTocUrl.isNotEmpty &&
            (resolvedTocUrl != item.detailUrl || tocSpec.method != 'GET')) {
          tocPageUrl = resolvedTocUrl;
          tocBody = await _fetchText(
            url: resolvedTocUrl,
            method: tocSpec.method,
            body: tocSpec.body,
            headers: {
              ...mergedHeaders,
              'Referer': item.detailUrl,
              ...tocSpec.extraHeaders,
            },
            charsetHint: tocSpec.charset,
            httpProxy: httpProxy,
          );
        }
      }
    }

    final chapters = <OnlineChapter>[];
    if (source.tocRule.isConfigured) {
      final seenTocPages = <String>{};
      var currentTocBody = tocBody;
      var currentTocUrl = tocPageUrl;
      final effectiveTitleRule = source.tocRule.title.trim().isNotEmpty
          ? source.tocRule.title
          : '@text';
      final effectiveUrlRule = source.tocRule.url.trim().isNotEmpty
          ? source.tocRule.url
          : '@href';

      for (var hop = 0; hop < maxContentPageHops; hop++) {
        if (currentTocUrl.isEmpty || !seenTocPages.add(currentTocUrl)) break;
        if (source.tocRule.preUpdateJs.isNotEmpty) {
          final updated = (await runner.extractString(
            currentTocBody,
            source.tocRule.preUpdateJs,
            baseUrl: currentTocUrl,
            title: title,
          ))
              .trim();
          if (updated.isNotEmpty) {
            currentTocBody = updated;
          }
        }
        var nodes = await runner.selectNodes(
          currentTocBody,
          source.tocRule.list,
          baseUrl: currentTocUrl,
          title: title,
        );
        if (nodes.isNotEmpty) {
          var chTitles = await runner.extractStringBatch(
            nodes,
            effectiveTitleRule,
            baseUrl: currentTocUrl,
          );
          var rawChUrls = await runner.extractStringBatch(
            nodes,
            effectiveUrlRule,
            baseUrl: currentTocUrl,
          );
          // Smart container fallback: if `tocRule.list` selected wrapper
          // elements (e.g. `<ul>` / `<dl>` / `<div>`) and yielded zero link
          // URLs, look for child `a[href]` anchors inside those containers.
          final hasAnyUrl = rawChUrls.any(
            (u) => OnlineRuleEvaluator.firstNonEmptyLine(u).isNotEmpty,
          );
          if (!hasAnyUrl && nodes.length <= 4) {
            final nestedAnchors = <dynamic>[];
            for (final n in nodes) {
              nestedAnchors.addAll(OnlineRuleEvaluator.selectNodes(n, 'a[href]'));
            }
            if (nestedAnchors.isNotEmpty) {
              nodes = nestedAnchors;
              chTitles = await runner.extractStringBatch(
                nodes,
                effectiveTitleRule,
                baseUrl: currentTocUrl,
              );
              rawChUrls = await runner.extractStringBatch(
                nodes,
                effectiveUrlRule,
                baseUrl: currentTocUrl,
              );
            }
          }
          for (var i = 0; i < nodes.length; i++) {
            final chTitle = OnlineRuleEvaluator.firstNonEmptyLine(chTitles[i]);
            final rawChUrl = OnlineRuleEvaluator.firstNonEmptyLine(rawChUrls[i]);
            if (chTitle.isEmpty && rawChUrl.isEmpty) continue;
            final resolvedUrl = rawChUrl.isEmpty
                ? currentTocUrl
                : OnlineRuleEvaluator.resolveUrl(currentTocUrl, rawChUrl);
            chapters.add(
              OnlineChapter(
                index: chapters.length,
                title: chTitle.isNotEmpty ? chTitle : '第 ${chapters.length + 1} 节',
                url: resolvedUrl,
              ),
            );
          }
        }
        final nextToc = await _extractNextPageUrl(
          runner: runner,
          body: currentTocBody,
          pageUrl: currentTocUrl,
          nextRule: source.tocRule.nextUrl,
        );
        if (nextToc == null) break;
        currentTocUrl = nextToc;
        currentTocBody = await _fetchText(
          url: currentTocUrl,
          headers: {
            ...mergedHeaders,
            'Referer': tocPageUrl,
          },
          charsetHint: source.charset,
          httpProxy: httpProxy,
        );
      }
      if (source.tocRule.isReverse && chapters.length > 1) {
        final reversed = chapters.reversed.toList();
        chapters
          ..clear()
          ..addAll([
            for (var i = 0; i < reversed.length; i++)
              OnlineChapter(
                index: i,
                title: reversed[i].title,
                url: reversed[i].url,
              ),
          ]);
      }
    } else if (source.contentRule.isDirectStream) {
      // Single-item direct playable work (e.g. standalone online movie/track).
      chapters.add(
        OnlineChapter(index: 0, title: title, url: item.detailUrl),
      );
    }

    return OnlineWorkDetail(
      source: source,
      title: title,
      detailUrl: item.detailUrl,
      chapters: chapters,
      author: author,
      coverUrl: coverUrl,
      summary: summary,
      category: category,
    );
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    if (source.engineType == OnlineSourceEngineType.opds ||
        ((source.engineType == OnlineSourceEngineType.jellyfin ||
                source.engineType == OnlineSourceEngineType.emby) &&
            chapter.url.contains('#__mn_ch='))) {
      return _fetchArchiveBookChapter(source, chapter, httpProxy);
    }
    final cRule = source.contentRule;
    final runner = _runnerFor(source, httpProxy);
    final paragraphs = <String>[];
    final seenPages = <String>{};
    var pageUrl = chapter.url;
    var referer = source.normalizedBaseUrl;
    for (var hop = 0; hop < maxContentPageHops; hop++) {
      if (pageUrl.isEmpty || !seenPages.add(pageUrl)) break;
      final body = await _fetchText(
        url: pageUrl,
        headers: {
          'Referer': referer,
          ...source.headers,
        },
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
      final extracted = cRule.content.isNotEmpty
          ? await runner.extractString(
              body,
              cRule.content,
              baseUrl: pageUrl,
              title: chapter.title,
            )
          : body;
      paragraphs.addAll(
        OnlineRuleEvaluator.htmlOrTextToParagraphs(
          extracted,
          replaceRegex: cRule.replaceRegex,
        ),
      );
      final next = await _extractNextPageUrl(
        runner: runner,
        body: body,
        pageUrl: pageUrl,
        nextRule: cRule.nextContentUrl,
      );
      if (next == null) break;
      referer = pageUrl;
      pageUrl = next;
    }
    return OnlineBookChapterContent(
      title: chapter.title,
      paragraphs: paragraphs,
    );
  }

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    if (source.engineType == OnlineSourceEngineType.venera) {
      if (!enableJsSandbox) {
        throw StateError('Venera .js sources require QuickJS sandbox enabled');
      }
      return VeneraJsRuntime.fetchComicPages(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
        allowNetwork: allowJsNetwork,
        allowLoopbackForTest: allowLoopbackForJsTest,
        timeout: Duration(
          milliseconds: (jsTimeout.inMilliseconds * 8).clamp(12000, 30000),
        ),
      );
    }
    final cRule = source.contentRule;
    final imgRule = cRule.images.isNotEmpty ? cRule.images : cRule.content;
    final runner = _runnerFor(source, httpProxy);
    final seenPages = <String>{};
    final seenImages = <String>{};
    final urls = <String>[];
    final inlineHeaders = <String, String>{};
    var pageUrl = chapter.url;
    var referer = source.normalizedBaseUrl;
    for (var hop = 0; hop < maxContentPageHops; hop++) {
      if (pageUrl.isEmpty || !seenPages.add(pageUrl)) break;
      final body = await _fetchText(
        url: pageUrl,
        headers: {
          'Referer': referer,
          ...source.headers,
        },
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
      final rawEntries = imgRule.isNotEmpty
          ? await runner.extractStrings(
              body,
              imgRule,
              baseUrl: pageUrl,
              title: chapter.title,
            )
          : const <String>[];
      for (final raw in rawEntries) {
        final candidates = raw.contains('<img') || raw.contains('<IMG')
            ? OnlineRuleEvaluator.extractImgUrlsFromHtml(raw)
            : [raw];
        for (final c in candidates) {
          final parsed = OnlineRuleEvaluator.parseLegadoImageEntry(c);
          if (parsed.headers.isNotEmpty) {
            inlineHeaders.addAll(parsed.headers);
          }
          final resolved = OnlineRuleEvaluator.resolveUrl(pageUrl, parsed.url);
          if (resolved.isNotEmpty && seenImages.add(resolved)) {
            urls.add(resolved);
          }
        }
      }
      final next = await _extractNextPageUrl(
        runner: runner,
        body: body,
        pageUrl: pageUrl,
        nextRule: cRule.nextContentUrl,
      );
      if (next == null) break;
      referer = pageUrl;
      pageUrl = next;
    }
    return OnlineComicChapterPages(
      title: chapter.title,
      imageUrls: urls,
      headers: {
        'Referer': chapter.url,
        ...source.headers,
        ...cRule.mediaHeaders,
        ...inlineHeaders,
      },
    );
  }

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async {
    if (source.engineType == OnlineSourceEngineType.musicFree) {
      if (!enableJsSandbox) {
        throw StateError('MusicFree .js plugins require QuickJS sandbox enabled');
      }
      return MusicFreeJsRuntime.resolveStream(
        source: source,
        chapter: chapter,
        preferredAudioQuality: preferredAudioQuality,
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
        allowNetwork: allowJsNetwork,
        allowLoopbackForTest: allowLoopbackForJsTest,
        timeout: Duration(
          milliseconds: (jsTimeout.inMilliseconds * 8).clamp(12000, 30000),
        ),
      );
    }
    if (source.engineType == OnlineSourceEngineType.lxMusic) {
      final decoded = OnlineSourceAdapters.decodeMusicFreeItemPayload(
        chapter.url,
      );
      return resolveWithLxMusic(
        source: source,
        platformHint: (decoded?['platform'] ?? source.name).toString(),
        musicInfo: decoded ?? {'name': chapter.title, 'id': chapter.url},
        preferredAudioQuality: preferredAudioQuality,
        httpProxy: httpProxy,
      );
    }
    if (source.engineType == OnlineSourceEngineType.subsonic) {
      return _resolveSubsonicStream(source, chapter, httpProxy);
    }
    if (source.engineType == OnlineSourceEngineType.maccms) {
      return _finalizeVideoStream(
        rawUrl: chapter.url,
        baseHeaders: source.headers,
        httpProxy: httpProxy,
      );
    }
    if (source.engineType == OnlineSourceEngineType.tvBoxRemote) {
      return _resolveTvBoxRemoteStream(source, chapter, httpProxy);
    }
    if (source.engineType == OnlineSourceEngineType.drpyJs) {
      if (!enableJsSandbox) {
        throw StateError('DRPY .js sources require QuickJS sandbox enabled');
      }
      return DrpyJsRuntime.resolveStream(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
        allowNetwork: allowJsNetwork,
        allowLoopbackForTest: allowLoopbackForJsTest,
        timeout: Duration(
          milliseconds: (jsTimeout.inMilliseconds * 6).clamp(10000, 22000),
        ),
      );
    }
    if (source.engineType == OnlineSourceEngineType.iptvLive) {
      final decoded = IptvLiveParser.decodeRouteRef(chapter.url);
      final headers = <String, String>{
        'User-Agent': _defaultUserAgent,
        'Accept': '*/*',
        ...source.headers,
        ...decoded.headers,
      };
      return OnlineResolvedStream(
        streamUrl: decoded.url,
        headers: headers,
        isHlsStream: LocalHlsProxyServer.looksLikeHlsUrl(decoded.url),
      );
    }
    if (source.engineType == OnlineSourceEngineType.podcastRss) {
      return OnlineResolvedStream(
        streamUrl: chapter.url,
        headers: {
          'User-Agent': _defaultUserAgent,
          ...source.headers,
        },
      );
    }
    if (source.engineType == OnlineSourceEngineType.jellyfin ||
        source.engineType == OnlineSourceEngineType.emby) {
      final jfHeaders = SelfHostedMediaParser.jellyfinAuthHeaders(source);
      String? lyricsLrc;
      final audioId =
          SelfHostedMediaParser.extractJellyfinAudioIdFromStreamUrl(chapter.url);
      if (audioId != null && audioId.isNotEmpty) {
        lyricsLrc = await _fetchJellyfinAudioLyrics(
          source,
          audioId,
          jfHeaders,
          httpProxy,
        );
      }
      return OnlineResolvedStream(
        streamUrl: chapter.url,
        headers: jfHeaders,
        lyricsTextOrUrl: lyricsLrc,
      );
    }
    final cRule = source.contentRule;
    final reqSpec = _resolveRequestSpec(
      source: source,
      rawTemplate: chapter.url,
    );
    final baseHeaders = <String, String>{
      'Referer': source.normalizedBaseUrl,
      ...source.headers,
      ...reqSpec.extraHeaders,
      ...cRule.mediaHeaders,
    };

    final directChapterUrl =
        LocalHlsProxyServer.unwrapEmbeddedStreamParam(reqSpec.url);
    final chapterLooksDirectMedia =
        LocalHlsProxyServer.looksLikeHlsUrl(directChapterUrl) ||
            LocalHlsProxyServer.looksLikeDirectAudioUrl(directChapterUrl) ||
            directChapterUrl.toLowerCase().contains('.mp4') ||
            directChapterUrl.toLowerCase().contains('.mkv') ||
            directChapterUrl.toLowerCase().contains('.flv');
    final streamRuleTrimmed = cRule.streamUrl.trim();
    final isJsStreamRule = streamRuleTrimmed.startsWith('@js:') ||
        streamRuleTrimmed.contains('<js>');

    if (cRule.isDirectStream ||
        (chapterLooksDirectMedia && !isJsStreamRule) ||
        (streamRuleTrimmed.isEmpty &&
            cRule.sourceRegex.trim().isEmpty &&
            chapterLooksDirectMedia)) {
      return OnlineResolvedStream(
        streamUrl: directChapterUrl,
        headers: baseHeaders,
        isHlsStream: LocalHlsProxyServer.looksLikeHlsUrl(directChapterUrl),
      );
    }

    final runner = _runnerFor(source, httpProxy);
    final body = await _fetchText(
      url: reqSpec.url,
      method: reqSpec.method,
      body: reqSpec.body,
      headers: {
        'Referer': source.normalizedBaseUrl,
        ...source.headers,
        ...reqSpec.extraHeaders,
      },
      charsetHint: reqSpec.charset,
      httpProxy: httpProxy,
    );

    final inlineStreamHeaders = <String, String>{};
    String rawStream = '';
    if (streamRuleTrimmed.isNotEmpty) {
      rawStream = (await runner.extractString(
        body,
        streamRuleTrimmed,
        baseUrl: reqSpec.url,
        title: chapter.title,
      ))
          .trim();
      if (rawStream.isNotEmpty && cRule.replaceRegex.trim().isNotEmpty) {
        rawStream = OnlineRuleEvaluator.applyReplaceRegex(
          rawStream,
          cRule.replaceRegex,
        ).trim();
      }
    }

    String candidateUrl = '';
    if (rawStream.isNotEmpty) {
      final firstLine = OnlineRuleEvaluator.firstNonEmptyLine(rawStream);
      final parsedEntry = OnlineRuleEvaluator.parseLegadoImageEntry(firstLine);
      if (parsedEntry.headers.isNotEmpty) {
        inlineStreamHeaders.addAll(parsedEntry.headers);
      }
      final cleaned = parsedEntry.url.trim();
      final looksLikeCleanUrl = cleaned.startsWith('http://') ||
          cleaned.startsWith('https://') ||
          cleaned.startsWith('//') ||
          (cleaned.startsWith('/') && !cleaned.contains(' ') && !cleaned.contains('<'));
      if (looksLikeCleanUrl) {
        candidateUrl = OnlineRuleEvaluator.resolveUrl(reqSpec.url, cleaned);
      } else {
        candidateUrl = LocalHlsProxyServer.extractPlayableAudioUrlFromHtml(
              rawStream,
              reqSpec.url,
              sourceRegex: cRule.sourceRegex,
            ) ??
            LocalHlsProxyServer.extractPlayableUrlFromHtml(
              rawStream,
              reqSpec.url,
            ) ??
            '';
      }
    }

    if (candidateUrl.isEmpty) {
      candidateUrl = LocalHlsProxyServer.extractPlayableAudioUrlFromHtml(
            body,
            reqSpec.url,
            sourceRegex: cRule.sourceRegex,
          ) ??
          LocalHlsProxyServer.extractPlayableUrlFromHtml(body, reqSpec.url) ??
          '';
    }

    if (candidateUrl.isEmpty && streamRuleTrimmed.isEmpty) {
      // Fallback: if no rule was configured and body is an HLS playlist or
      // direct endpoint, let the player attempt the chapter URL directly.
      candidateUrl = directChapterUrl;
    }

    if (candidateUrl.isEmpty) {
      throw StateError('未能按规则提取到可播放的流媒体地址');
    }

    final resolvedStream =
        LocalHlsProxyServer.unwrapEmbeddedStreamParam(candidateUrl);

    Future<String?> resolveOpt(String rule) async {
      if (rule.trim().isEmpty) return null;
      final v = (await runner.extractString(
        body,
        rule,
        baseUrl: reqSpec.url,
        title: chapter.title,
      ))
          .trim();
      if (v.isEmpty) return null;
      if (v.startsWith('http://') ||
          v.startsWith('https://') ||
          v.startsWith('/') ||
          v.startsWith('./')) {
        return OnlineRuleEvaluator.resolveUrl(reqSpec.url, v);
      }
      return v;
    }

    return OnlineResolvedStream(
      streamUrl: resolvedStream,
      headers: {
        'Referer': reqSpec.url,
        ...source.headers,
        ...reqSpec.extraHeaders,
        ...cRule.mediaHeaders,
        ...inlineStreamHeaders,
      },
      subtitleUrl: await resolveOpt(cRule.subtitles),
      lyricsTextOrUrl: await resolveOpt(cRule.lyrics),
      danmakuUrl: await resolveOpt(cRule.danmakuUrl),
      isHlsStream: LocalHlsProxyServer.looksLikeHlsUrl(resolvedStream) ||
          body.trimLeft().startsWith('#EXTM3U'),
    );
  }

  static bool _isLikelyNonImageContentType(String? contentType) {
    if (contentType == null || contentType.trim().isEmpty) return false;
    final lower = contentType.toLowerCase();
    return lower.startsWith('text/html') ||
        lower.startsWith('text/plain') ||
        lower.startsWith('application/json') ||
        lower.startsWith('application/xhtml');
  }

  static bool _looksLikeHtmlBytes(Uint8List bytes) {
    if (bytes.length < 12) return false;
    var i = 0;
    while (i < bytes.length &&
        (bytes[i] == 0x20 ||
            bytes[i] == 0x09 ||
            bytes[i] == 0x0A ||
            bytes[i] == 0x0D)) {
      i++;
    }
    if (i + 5 >= bytes.length) return false;
    if (bytes[i] != 0x3C) return false; // '<'
    final prefix = String.fromCharCodes(
      bytes.sublist(i, (i + 15).clamp(i, bytes.length)),
    ).toLowerCase();
    return prefix.startsWith('<!doctype') ||
        prefix.startsWith('<html') ||
        prefix.startsWith('<head') ||
        prefix.startsWith('<body');
  }

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    final raw = OnlineRuleEvaluator.firstNonEmptyLine(url);
    if (raw.isEmpty) return null;

    // Support inline base64 data URIs (`data:image/png;base64,...`).
    if (raw.startsWith('data:image/')) {
      final commaIdx = raw.indexOf(',');
      if (commaIdx > 0) {
        try {
          return Uint8List.fromList(
            base64Decode(raw.substring(commaIdx + 1).replaceAll(RegExp(r'\s+'), '')),
          );
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    // Support Legado inline image options such as `url,{"headers":{"Referer":...}}`.
    final parsed = OnlineRuleEvaluator.parseLegadoImageEntry(raw);
    var targetUrl = parsed.url.trim();
    if (targetUrl.isEmpty) return null;
    if (targetUrl.startsWith('//')) {
      targetUrl = 'https:$targetUrl';
    }
    final uri = Uri.tryParse(targetUrl);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return null;
    }

    final baseHeaders = <String, String>{
      ...headers,
      ...parsed.headers,
    };

    final attempts = <Map<String, String>>[baseHeaders];
    final hasReferer =
        baseHeaders.keys.any((k) => k.toLowerCase() == 'referer');
    if (hasReferer) {
      final noRef = Map<String, String>.from(baseHeaders)
        ..removeWhere((k, _) => k.toLowerCase() == 'referer');
      attempts.add(noRef);
    }
    final sameOriginRef = '${uri.scheme}://${uri.host}/';
    final currentRef = baseHeaders.entries
        .where((e) => e.key.toLowerCase() == 'referer')
        .map((e) => e.value)
        .firstOrNull;
    if (currentRef != sameOriginRef) {
      final selfRef = Map<String, String>.from(baseHeaders)
        ..removeWhere((k, _) => k.toLowerCase() == 'referer');
      selfRef['Referer'] = sameOriginRef;
      attempts.add(selfRef);
    }

    final client = _createHttpClient(httpProxy);
    try {
      for (final attemptHeaders in attempts) {
        try {
          final req = await client.getUrl(uri).timeout(_timeout);
          req.headers.set('User-Agent', _defaultUserAgent);
          req.headers.set(
            'Accept',
            'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
          );
          attemptHeaders.forEach(req.headers.set);
          final resp = await req.close().timeout(_timeout);
          if (resp.statusCode >= 200 && resp.statusCode < 300) {
            final bytes = await _readBytes(resp);
            final ct = resp.headers.value(HttpHeaders.contentTypeHeader);
            if (bytes.isNotEmpty &&
                !_isLikelyNonImageContentType(ct) &&
                !_looksLikeHtmlBytes(bytes)) {
              return bytes;
            }
            // Anti-hotlink HTML error page returned with HTTP 200 -> try next strategy.
            continue;
          }
          // Drain body before retrying with alternate Referer.
          await resp.drain<void>().catchError((_) {});
          if (resp.statusCode != 400 &&
              resp.statusCode != 401 &&
              resp.statusCode != 403) {
            return null;
          }
        } catch (_) {
          // Try next attempt if available.
        }
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String?> fetchText({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    if (url.trim().isEmpty) return null;
    try {
      return await _fetchText(
        url: url.trim(),
        headers: headers,
        httpProxy: httpProxy,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<OnlineRuleSource>> fetchSourcesFromUrl({
    required String url,
    String? httpProxy,
  }) async {
    final cleanUrl = TvBoxConfigUnwrapper.encodeIdnUri(url.trim());
    final fileNameHint = Uri.tryParse(cleanUrl)?.pathSegments.lastOrNull;

    Future<List<OnlineRuleSource>> parsePayloadText(String text) async {
      // Support Venera source repository `index.json` (fetches referenced `.js` scripts).
      final veneraScriptUrls =
          OnlineSourceAdapters.extractVeneraIndexScriptUrls(text, cleanUrl);
      if (veneraScriptUrls.isNotEmpty) {
        final fetched = <OnlineRuleSource>[];
        for (final scriptUrl in veneraScriptUrls.take(25)) {
          try {
            final scriptText = await _fetchText(
              url: scriptUrl,
              httpProxy: httpProxy,
            );
            final parsed = OnlineSourceAdapters.parseVeneraScript(
              scriptText,
              sourceUrlHint: scriptUrl,
              fileNameHint: Uri.tryParse(scriptUrl)?.pathSegments.lastOrNull,
            );
            if (parsed != null) fetched.add(parsed);
          } catch (_) {}
        }
        if (fetched.isNotEmpty) return fetched;
      }

      // Support MusicFree plugin subscription JSON (`{"plugins": [{name, url, version}]}`).
      final musicFreeEntries =
          OnlineSourceAdapters.extractMusicFreePluginEntries(text, cleanUrl);
      if (musicFreeEntries.isNotEmpty) {
        final targets = musicFreeEntries.take(25).toList(growable: false);
        final results = List<OnlineRuleSource?>.filled(targets.length, null);
        var nextIdx = 0;
        const concurrency = 4;

        Future<void> worker() async {
          while (true) {
            final i = nextIdx;
            if (i >= targets.length) return;
            nextIdx++;
            final entry = targets[i];
            try {
              final scriptText = await _fetchText(
                url: entry.url,
                httpProxy: httpProxy,
              );
              final parsed = OnlineSourceAdapters.parseMusicFreeScript(
                scriptText,
                sourceUrlHint: entry.url,
                fileNameHint: Uri.tryParse(entry.url)?.pathSegments.lastOrNull,
                nameHint: entry.name,
                versionHint: entry.version,
                force: true,
              );
              results[i] = parsed;
            } catch (_) {}
          }
        }

        await Future.wait([
          for (var w = 0;
              w < (targets.length < concurrency ? targets.length : concurrency);
              w++)
            worker(),
        ]);
        final fetched =
            results.whereType<OnlineRuleSource>().toList(growable: false);
        if (fetched.isNotEmpty) return fetched;
      }

      final parsed = OnlineSourceAdapters.parseAny(
        text,
        sourceUrlHint: cleanUrl,
        fileNameHint: fileNameHint,
      );
      if (parsed.sources.isEmpty) return const [];
      return _hydratePendingDrpySources(parsed.sources, httpProxy: httpProxy);
    }

    // Attempt 1: standard desktop User-Agent + TVBox binary/stego/crypto unwrapping.
    Object? firstError;
    try {
      final rawBytes = await _fetchRawBytes(
        url: cleanUrl,
        httpProxy: httpProxy,
      );
      final unwrapped = TvBoxConfigUnwrapper.unwrapRawBytes(
        rawBytes,
        sourceUrl: cleanUrl,
      );
      final sources = await parsePayloadText(unwrapped.text);
      if (sources.isNotEmpty) return sources;
    } catch (e) {
      firstError = e;
    }

    // Attempt 2: retry with TVBox standard `okhttp/3.15` UA for remote TVBox
    // configs that return fake HTML decoys or 403 to desktop browser UAs.
    try {
      final retryBytes = await _fetchRawBytes(
        url: cleanUrl,
        headers: const {'User-Agent': TvBoxConfigUnwrapper.okhttpUserAgent},
        httpProxy: httpProxy,
      );
      final unwrapped = TvBoxConfigUnwrapper.unwrapRawBytes(
        retryBytes,
        sourceUrl: cleanUrl,
      );
      final sources = await parsePayloadText(unwrapped.text);
      if (sources.isNotEmpty) return sources;
    } catch (_) {
      if (firstError != null) rethrow;
    }

    if (firstError != null) {
      throw firstError;
    }
    return const [];
  }

  /// Concurrently downloads `.js` rule scripts referenced by TVBox `type: 3`
  /// DRPY entries so every imported DRPY source is immediately executable.
  Future<List<OnlineRuleSource>> _hydratePendingDrpySources(
    List<OnlineRuleSource> rawSources, {
    String? httpProxy,
  }) async {
    final pendingIndices = <int>[];
    for (var i = 0; i < rawSources.length; i++) {
      final s = rawSources[i];
      if (s.engineType == OnlineSourceEngineType.drpyJs &&
          s.scriptCode.trim().isEmpty &&
          s.engineConfig['pendingScriptFetch'] == true) {
        pendingIndices.add(i);
      }
    }
    if (pendingIndices.isEmpty) return rawSources;

    final capped = pendingIndices.take(30).toList(growable: false);
    final hydrated = <int, OnlineRuleSource?>{};
    var nextIdx = 0;
    const concurrency = 4;

    Future<String> fetchScriptWithFallback(String scriptUrl) async {
      try {
        final t = await _fetchText(url: scriptUrl, httpProxy: httpProxy);
        if (t.trim().isNotEmpty && !_looksLikeHtmlText(t)) return t;
      } catch (_) {}
      return _fetchText(
        url: scriptUrl,
        headers: const {'User-Agent': TvBoxConfigUnwrapper.okhttpUserAgent},
        httpProxy: httpProxy,
      );
    }

    Future<void> worker() async {
      while (true) {
        final p = nextIdx;
        if (p >= capped.length) return;
        nextIdx++;
        final idx = capped[p];
        final src = rawSources[idx];
        final scriptUrl = (src.engineConfig['ruleScriptUrl'] ?? src.baseUrl)
            .toString()
            .trim();
        if (scriptUrl.isEmpty) {
          hydrated[idx] = null;
          continue;
        }
        try {
          final scriptText = await fetchScriptWithFallback(scriptUrl);
          if (scriptText.trim().isEmpty || _looksLikeHtmlText(scriptText)) {
            hydrated[idx] = null;
            continue;
          }
          final reparsed = OnlineSourceAdapters.parseDrpyScript(
            scriptText,
            sourceUrlHint: scriptUrl,
            fileNameHint: Uri.tryParse(scriptUrl)?.pathSegments.lastOrNull,
            nameHint: src.name,
            extHint: (src.engineConfig['ext'] ?? '').toString(),
            ruleScriptUrl: scriptUrl,
            force: true,
          );
          if (reparsed == null) {
            hydrated[idx] = null;
            continue;
          }
          final nextCfg = Map<String, dynamic>.from(src.engineConfig)
            ..remove('pendingScriptFetch')
            ..addAll(reparsed.engineConfig);
          if (src.isSearchDisabled) {
            nextCfg['searchable'] = false;
          }
          hydrated[idx] = src.copyWith(
            baseUrl: reparsed.baseUrl,
            scriptCode: scriptText,
            engineConfig: nextCfg,
          );
        } catch (_) {
          hydrated[idx] = null;
        }
      }
    }

    await Future.wait([
      for (var w = 0;
          w < (capped.length < concurrency ? capped.length : concurrency);
          w++)
        worker(),
    ]);

    final out = <OnlineRuleSource>[];
    for (var i = 0; i < rawSources.length; i++) {
      final s = rawSources[i];
      if (s.engineType == OnlineSourceEngineType.drpyJs &&
          s.scriptCode.trim().isEmpty) {
        final resolved = hydrated[i];
        if (resolved != null) out.add(resolved);
      } else {
        out.add(s);
      }
    }
    return out;
  }

  static bool _looksLikeHtmlText(String text) {
    final t = text.trimLeft().toLowerCase();
    return t.startsWith('<!doctype') ||
        t.startsWith('<html') ||
        t.startsWith('<head') ||
        t.startsWith('<body');
  }

  // ---- Multi-Ecosystem Protocol Handlers (MacCMS / TVBox4 / IPTV / Jellyfin / Emby / OPDS) ----

  Future<OnlineResolvedStream> _finalizeVideoStream({
    required String rawUrl,
    required Map<String, String> baseHeaders,
    String? danmakuUrl,
    String? subtitleUrl,
    bool forceSniff = false,
    String? httpProxy,
  }) async {
    var candidate = LocalHlsProxyServer.unwrapEmbeddedStreamParam(rawUrl);
    final low = candidate.toLowerCase();
    var detectedHls = LocalHlsProxyServer.looksLikeHlsUrl(candidate);
    final isDirectMedia = !forceSniff &&
        (detectedHls ||
            low.contains('.mp4') ||
            low.contains('.flv') ||
            low.contains('.mkv') ||
            low.contains('.webm'));
    final streamHeaders = <String, String>{
      'User-Agent': _defaultUserAgent,
      'Accept': '*/*',
      ...baseHeaders,
    };

    if (!isDirectMedia &&
        (candidate.startsWith('http://') || candidate.startsWith('https://'))) {
      try {
        final body = await _fetchText(
          url: candidate,
          headers: streamHeaders,
          httpProxy: httpProxy,
        );
        if (body.trimLeft().startsWith('#EXTM3U')) {
          detectedHls = true;
        } else {
          final sniffed = LocalHlsProxyServer.extractPlayableUrlFromHtml(
            body,
            candidate,
          );
          if (sniffed != null && sniffed.isNotEmpty) {
            streamHeaders.putIfAbsent('Referer', () => candidate);
            candidate = sniffed;
            detectedHls = LocalHlsProxyServer.looksLikeHlsUrl(candidate);
          }
        }
      } catch (_) {}
    }

    final uri = Uri.tryParse(candidate);
    if (uri != null &&
        uri.hasScheme &&
        uri.host.isNotEmpty &&
        !streamHeaders.keys.any((k) => k.toLowerCase() == 'referer')) {
      streamHeaders['Referer'] = '${uri.scheme}://${uri.host}/';
    }

    return OnlineResolvedStream(
      streamUrl: candidate,
      headers: streamHeaders,
      danmakuUrl: danmakuUrl,
      subtitleUrl: subtitleUrl,
      isHlsStream: detectedHls,
    );
  }

  Future<List<OnlineSearchResult>> _exploreTvBoxRemote(
    OnlineRuleSource source,
    int page,
    String? httpProxy,
  ) async {
    final homeUrl = TvBoxRemoteParser.buildUrl(
      source,
      {'ac': 'videolist', 'pg': '$page'},
    );
    final homeBody = await _fetchText(
      url: homeUrl,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    final parsed = TvBoxRemoteParser.parseHomeOrList(source, homeBody);
    if (parsed.items.isNotEmpty) return parsed.items;

    // Many TVBox T4 servers return only `{"class": [...]}` on home requests;
    // automatically query the first declared category so Discovery is populated.
    if (parsed.firstClassId != null && parsed.firstClassId!.isNotEmpty) {
      final catUrl = TvBoxRemoteParser.buildUrl(
        source,
        {'ac': 'detail', 't': parsed.firstClassId!, 'pg': '$page'},
      );
      final catBody = await _fetchText(
        url: catUrl,
        headers: source.headers,
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
      final catParsed = TvBoxRemoteParser.parseHomeOrList(source, catBody);
      if (catParsed.items.isNotEmpty) return catParsed.items;
    }

    final fallbackUrl = TvBoxRemoteParser.buildUrl(
      source,
      {'ac': 'detail', 'pg': '$page'},
    );
    final fbBody = await _fetchText(
      url: fallbackUrl,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    return TvBoxRemoteParser.parseHomeOrList(source, fbBody).items;
  }

  Future<List<OnlineSearchResult>> _searchTvBoxRemote(
    OnlineRuleSource source,
    String query,
    int page,
    String? httpProxy,
  ) async {
    final url = TvBoxRemoteParser.buildUrl(
      source,
      {'wd': query, 'quick': 'false', 'pg': '$page'},
    );
    final body = await _fetchText(
      url: url,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    return TvBoxRemoteParser.parseHomeOrList(source, body).items;
  }

  Future<OnlineWorkDetail> _fetchTvBoxRemoteDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String? httpProxy,
  ) async {
    final vodId = TvBoxRemoteParser.extractDetailId(item.detailUrl);
    final url = TvBoxRemoteParser.buildUrl(
      source,
      {'ac': 'detail', 'ids': vodId},
    );
    final body = await _fetchText(
      url: url,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    return TvBoxRemoteParser.parseDetail(source, item, body);
  }

  Future<OnlineResolvedStream> _resolveTvBoxRemoteStream(
    OnlineRuleSource source,
    OnlineChapter chapter,
    String? httpProxy,
  ) async {
    final ref = TvBoxRemoteParser.decodePlayRef(chapter.url);
    if (ref == null) {
      return _finalizeVideoStream(
        rawUrl: chapter.url,
        baseHeaders: source.headers,
        httpProxy: httpProxy,
      );
    }

    try {
      final playApiUrl = TvBoxRemoteParser.buildUrl(
        source,
        {'play': ref.playId, 'flag': ref.flag},
      );
      final body = await _fetchText(
        url: playApiUrl,
        headers: source.headers,
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
      final parsed = TvBoxRemoteParser.parsePlayResponse(
        body,
        defaultHeaders: source.headers,
      );
      if (parsed != null && parsed.url.isNotEmpty) {
        return await _finalizeVideoStream(
          rawUrl: parsed.url,
          baseHeaders: parsed.headers,
          danmakuUrl: parsed.danmakuUrl,
          subtitleUrl: parsed.subtitleUrl,
          forceSniff: parsed.needsSniff,
          httpProxy: httpProxy,
        );
      }
    } catch (_) {
      // Fall back to direct URL playback/sniffing if playId itself is an HTTP URL.
    }

    if (ref.playId.startsWith('http://') || ref.playId.startsWith('https://')) {
      return _finalizeVideoStream(
        rawUrl: ref.playId,
        baseHeaders: source.headers,
        httpProxy: httpProxy,
      );
    }
    throw StateError('TVBox T4 未返回有效的可播放流地址');
  }

  Future<List<IptvChannel>> _loadIptvChannels(
    OnlineRuleSource source,
    String? httpProxy,
  ) async {
    if (source.scriptCode.trim().isNotEmpty) {
      return IptvLiveParser.parseChannels(source.scriptCode);
    }
    final url = source.normalizedBaseUrl;
    if (url.isEmpty) return const [];

    final cacheKey = '${source.uuid}::$url';
    final cached = _iptvChannelCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) < const Duration(minutes: 5)) {
      return cached.channels;
    }

    String text = '';
    try {
      text = await _fetchText(
        url: url,
        headers: source.headers,
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
    } catch (_) {}

    if (text.trim().isEmpty || _looksLikeHtmlText(text)) {
      text = await _fetchText(
        url: url,
        headers: {
          ...source.headers,
          'User-Agent': TvBoxConfigUnwrapper.okhttpUserAgent,
        },
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
    }

    final channels = IptvLiveParser.parseChannels(text);
    _iptvChannelCache.remove(cacheKey);
    _iptvChannelCache[cacheKey] = (
      fetchedAt: DateTime.now(),
      channels: channels,
    );
    while (_iptvChannelCache.length > 8) {
      _iptvChannelCache.remove(_iptvChannelCache.keys.first);
    }
    return channels;
  }

  Future<List<OnlineSearchResult>> _exploreMacCms(
    OnlineRuleSource source,
    int page,
    String? httpProxy,
  ) async {
    final url = MacCmsParser.buildApiUrl(
      source,
      {'ac': 'detail', 'pg': '$page'},
    );
    final body = await _fetchText(
      url: url,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    var list = MacCmsParser.parseList(source, body);
    if (list.isEmpty) {
      final fallbackUrl = MacCmsParser.buildApiUrl(
        source,
        {'ac': 'videolist', 'pg': '$page'},
      );
      final fbBody = await _fetchText(
        url: fallbackUrl,
        headers: source.headers,
        charsetHint: source.charset,
        httpProxy: httpProxy,
      );
      list = MacCmsParser.parseList(source, fbBody);
    }
    return list;
  }

  Future<List<OnlineSearchResult>> _searchMacCms(
    OnlineRuleSource source,
    String query,
    int page,
    String? httpProxy,
  ) async {
    final detailUrl = MacCmsParser.buildApiUrl(
      source,
      {'ac': 'detail', 'wd': query, 'pg': '$page'},
    );
    final detailBody = await _fetchText(
      url: detailUrl,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    final detailHits = MacCmsParser.parseList(source, detailBody);
    if (detailHits.isNotEmpty) return detailHits;

    final listUrl = MacCmsParser.buildApiUrl(
      source,
      {'ac': 'list', 'wd': query, 'pg': '$page'},
    );
    final listBody = await _fetchText(
      url: listUrl,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    return MacCmsParser.parseList(source, listBody);
  }

  Future<OnlineWorkDetail> _fetchMacCmsDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String? httpProxy,
  ) async {
    final vodId = MacCmsParser.extractVodId(item.detailUrl);
    final url = vodId != null
        ? MacCmsParser.buildApiUrl(source, {'ac': 'detail', 'ids': vodId})
        : item.detailUrl;
    final body = await _fetchText(
      url: url,
      headers: source.headers,
      charsetHint: source.charset,
      httpProxy: httpProxy,
    );
    return MacCmsParser.parseDetail(source, item, body);
  }

  Future<String?> _resolveJellyfinUserId(
    OnlineRuleSource source,
    String? httpProxy,
  ) async {
    final configured = (source.engineConfig['userId'] ?? '').toString().trim();
    if (configured.isNotEmpty) return configured;
    final cached = _jellyfinUserIdCache[source.normalizedBaseUrl];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final usersJson = await _fetchText(
        url: '${source.normalizedBaseUrl}/Users',
        headers: SelfHostedMediaParser.jellyfinAuthHeaders(source),
        httpProxy: httpProxy,
      );
      final id = SelfHostedMediaParser.extractFirstJellyfinUserId(usersJson);
      if (id != null && id.isNotEmpty) {
        _jellyfinUserIdCache[source.normalizedBaseUrl] = id;
      }
      return id;
    } catch (_) {
      return null;
    }
  }

  Future<List<OnlineSearchResult>> _queryJellyfinOrEmby({
    required OnlineRuleSource source,
    required String query,
    required int page,
    String? httpProxy,
  }) async {
    final headers = SelfHostedMediaParser.jellyfinAuthHeaders(source);
    final userId = await _resolveJellyfinUserId(source, httpProxy);
    const limit = 30;
    final startIndex = ((page - 1) * limit).clamp(0, 100000);
    final path = (userId != null && userId.isNotEmpty)
        ? '${source.normalizedBaseUrl}/Users/$userId/Items'
        : '${source.normalizedBaseUrl}/Items';
    final uri = Uri.parse(path).replace(
      queryParameters: {
        'Recursive': 'true',
        'IncludeItemTypes':
            SelfHostedMediaParser.jellyfinIncludeTypesFor(source.mediaType),
        'Fields': 'Overview,Genres,ProductionYear,Artists,AlbumArtist',
        'SortBy': query.isEmpty ? 'DateCreated' : 'SortName',
        'SortOrder': query.isEmpty ? 'Descending' : 'Ascending',
        'Limit': '$limit',
        'StartIndex': '$startIndex',
        if (query.isNotEmpty) 'SearchTerm': query,
      },
    );
    final body = await _fetchText(
      url: uri.toString(),
      headers: headers,
      httpProxy: httpProxy,
    );
    return SelfHostedMediaParser.parseJellyfinItems(source, body);
  }

  Future<OnlineWorkDetail> _fetchJellyfinDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String? httpProxy,
  ) async {
    final headers = SelfHostedMediaParser.jellyfinAuthHeaders(source);
    final ref = SelfHostedMediaParser.decodeJellyfinDetailRef(item.detailUrl);
    if (ref == null) {
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: [OnlineChapter(index: 0, title: item.title, url: item.detailUrl)],
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    }

    final base = source.normalizedBaseUrl;
    final itemTypeLow = ref.itemType.toLowerCase();
    final userId = await _resolveJellyfinUserId(source, httpProxy);

    if (itemTypeLow == 'series') {
      final epUri = Uri.parse('$base/Shows/${ref.itemId}/Episodes').replace(
        queryParameters: {
          if (userId != null && userId.isNotEmpty) 'UserId': userId,
          'Fields': 'Overview',
        },
      );
      final epJson = await _fetchText(
        url: epUri.toString(),
        headers: headers,
        httpProxy: httpProxy,
      );
      final chapters = SelfHostedMediaParser.parseJellyfinChildChapters(
        source,
        epJson,
        isAudio: false,
      );
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: chapters,
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    }

    if (itemTypeLow == 'musicalbum' || itemTypeLow == 'audiobook') {
      final path = (userId != null && userId.isNotEmpty)
          ? '$base/Users/$userId/Items'
          : '$base/Items';
      final tracksUri = Uri.parse(path).replace(
        queryParameters: {
          'ParentId': ref.itemId,
          'IncludeItemTypes': 'Audio',
          'SortBy': 'ParentIndexNumber,IndexNumber,SortName',
          'SortOrder': 'Ascending',
        },
      );
      final tracksJson = await _fetchText(
        url: tracksUri.toString(),
        headers: headers,
        httpProxy: httpProxy,
      );
      final chapters = SelfHostedMediaParser.parseJellyfinChildChapters(
        source,
        tracksJson,
        isAudio: true,
      );
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: chapters,
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    }

    if (itemTypeLow == 'book') {
      final downloadUrl = '$base/Items/${ref.itemId}/Download';
      final dlItem = OnlineSearchResult(
        sourceUuid: item.sourceUuid,
        sourceName: item.sourceName,
        mediaType: item.mediaType,
        title: item.title,
        detailUrl: downloadUrl,
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
      return _fetchOpdsBookDetail(
        source,
        dlItem,
        httpProxy,
        overrideHeaders: headers,
      );
    }

    final isAudio = itemTypeLow == 'audio' || source.mediaType == MediaType.audio;
    final streamUrl = isAudio
        ? '$base/Audio/${ref.itemId}/stream?static=true'
        : '$base/Videos/${ref.itemId}/stream?static=true';
    return OnlineWorkDetail(
      source: source,
      title: item.title,
      detailUrl: item.detailUrl,
      chapters: [OnlineChapter(index: 0, title: item.title, url: streamUrl)],
      author: item.author,
      coverUrl: item.coverUrl,
      summary: item.summary,
      category: item.category,
    );
  }

  Future<List<OnlineSearchResult>> _exploreOpds(
    OnlineRuleSource source,
    String? httpProxy,
  ) async {
    final rootUrl = source.normalizedBaseUrl;
    final rootXml = await _fetchText(
      url: rootUrl,
      headers: source.headers,
      httpProxy: httpProxy,
    );
    final parsed = SelfHostedMediaParser.parseOpdsFeed(source, rootUrl, rootXml);
    if (parsed.entries.isNotEmpty) return parsed.entries;
    if (parsed.firstSubCatalogUrl != null) {
      final subXml = await _fetchText(
        url: parsed.firstSubCatalogUrl!,
        headers: source.headers,
        httpProxy: httpProxy,
      );
      return SelfHostedMediaParser.parseOpdsFeed(
        source,
        parsed.firstSubCatalogUrl!,
        subXml,
      ).entries;
    }
    return const [];
  }

  Future<List<OnlineSearchResult>> _searchOpds(
    OnlineRuleSource source,
    String query,
    String? httpProxy,
  ) async {
    final rootUrl = source.normalizedBaseUrl;
    final rootXml = await _fetchText(
      url: rootUrl,
      headers: source.headers,
      httpProxy: httpProxy,
    );
    final parsed = SelfHostedMediaParser.parseOpdsFeed(source, rootUrl, rootXml);

    String? searchUrl;
    if (parsed.openSearchUrl != null) {
      if (parsed.openSearchUrl!.contains('{searchTerms}')) {
        searchUrl = parsed.openSearchUrl!.replaceAll(
          '{searchTerms}',
          Uri.encodeComponent(query),
        );
      } else {
        try {
          final descXml = await _fetchText(
            url: parsed.openSearchUrl!,
            headers: source.headers,
            httpProxy: httpProxy,
          );
          final tpl = SelfHostedMediaParser.parseOpenSearchTemplate(
            parsed.openSearchUrl!,
            descXml,
          );
          if (tpl != null) {
            searchUrl = tpl.replaceAll('{searchTerms}', Uri.encodeComponent(query));
          }
        } catch (_) {}
      }
    }

    if (searchUrl != null && searchUrl.isNotEmpty) {
      final xml = await _fetchText(
        url: searchUrl,
        headers: source.headers,
        httpProxy: httpProxy,
      );
      return SelfHostedMediaParser.parseOpdsFeed(source, searchUrl, xml).entries;
    }

    // Fallback: filter visible acquisition feed locally by query.
    final entries = parsed.entries.isNotEmpty
        ? parsed.entries
        : (parsed.firstSubCatalogUrl != null
            ? SelfHostedMediaParser.parseOpdsFeed(
                source,
                parsed.firstSubCatalogUrl!,
                await _fetchText(
                  url: parsed.firstSubCatalogUrl!,
                  headers: source.headers,
                  httpProxy: httpProxy,
                ),
              ).entries
            : const <OnlineSearchResult>[]);
    final q = query.toLowerCase();
    return entries
        .where(
          (e) =>
              e.title.toLowerCase().contains(q) ||
              (e.author?.toLowerCase().contains(q) ?? false),
        )
        .toList(growable: false);
  }

  Future<Uint8List> _downloadRemoteBookBytes({
    required String url,
    required Map<String, String> headers,
    String? httpProxy,
  }) async {
    final cached = _remoteBookBytesCache.remove(url);
    if (cached != null) {
      _remoteBookBytesCache[url] = cached;
      return cached;
    }
    final client = _createHttpClient(httpProxy);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(_timeout);
      req.headers.set('User-Agent', _defaultUserAgent);
      headers.forEach(req.headers.set);
      final resp = await req.close().timeout(_timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('HTTP ${resp.statusCode} ($url)');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in resp) {
        if (builder.length + chunk.length > _maxRemoteBookBytes) {
          throw StateError('Remote book exceeds 64 MB in-memory limit');
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      _remoteBookBytesCache[url] = bytes;
      while (_remoteBookBytesCache.length > 3) {
        _remoteBookBytesCache.remove(_remoteBookBytesCache.keys.first);
      }
      return bytes;
    } finally {
      client.close(force: true);
    }
  }

  bool _looksLikeZip(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;

  Future<OnlineWorkDetail> _fetchOpdsBookDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String? httpProxy, {
    Map<String, String>? overrideHeaders,
  }) async {
    final bytes = await _downloadRemoteBookBytes(
      url: item.detailUrl,
      headers: overrideHeaders ?? source.headers,
      httpProxy: httpProxy,
    );
    final ReflowBookHandle handle;
    if (_looksLikeZip(bytes)) {
      handle = await EpubBookHandle.open(MemoryRandomAccessByteSource(bytes));
    } else {
      handle = TxtBookHandle.fromBytes(title: item.title, bytes: bytes);
    }
    try {
      final chapters = <OnlineChapter>[];
      final toc = handle.toc;
      for (var i = 0; i < handle.chapterCount; i++) {
        final tocEntry = toc.where((t) => t.chapterIndex == i).firstOrNull;
        final chTitle = (tocEntry?.title.trim().isNotEmpty ?? false)
            ? tocEntry!.title.trim()
            : 'Chapter ${i + 1}';
        chapters.add(
          OnlineChapter(
            index: i,
            title: chTitle,
            url: '${item.detailUrl}#__mn_ch=$i',
          ),
        );
      }
      return OnlineWorkDetail(
        source: source,
        title: handle.title.isNotEmpty ? handle.title : item.title,
        detailUrl: item.detailUrl,
        chapters: chapters,
        author: handle.author ?? item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    } finally {
      await handle.close();
    }
  }

  Future<OnlineBookChapterContent> _fetchArchiveBookChapter(
    OnlineRuleSource source,
    OnlineChapter chapter,
    String? httpProxy,
  ) async {
    const marker = '#__mn_ch=';
    final idx = chapter.url.lastIndexOf(marker);
    final baseUrl = idx >= 0 ? chapter.url.substring(0, idx) : chapter.url;
    final chIdx =
        idx >= 0 ? (int.tryParse(chapter.url.substring(idx + marker.length)) ?? 0) : 0;
    final headers = (source.engineType == OnlineSourceEngineType.jellyfin ||
            source.engineType == OnlineSourceEngineType.emby)
        ? SelfHostedMediaParser.jellyfinAuthHeaders(source)
        : source.headers;
    final bytes = await _downloadRemoteBookBytes(
      url: baseUrl,
      headers: headers,
      httpProxy: httpProxy,
    );
    final ReflowBookHandle handle = _looksLikeZip(bytes)
        ? await EpubBookHandle.open(MemoryRandomAccessByteSource(bytes))
        : TxtBookHandle.fromBytes(title: chapter.title, bytes: bytes);
    try {
      final loaded = await handle.loadChapter(chIdx);
      final paragraphs = <String>[];
      for (final block in loaded.blocks) {
        if (block is ReflowParagraphBlock && block.text.trim().isNotEmpty) {
          paragraphs.add(block.text.trim());
        } else if (block is ReflowHeadingBlock && block.text.trim().isNotEmpty) {
          paragraphs.add(block.text.trim());
        }
      }
      return OnlineBookChapterContent(
        title: loaded.title.isNotEmpty ? loaded.title : chapter.title,
        paragraphs: paragraphs,
      );
    } finally {
      await handle.close();
    }
  }

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async {
    if (!enableJsSandbox) {
      throw StateError('LX Music .js sources require QuickJS sandbox enabled');
    }
    return LxMusicJsRuntime.inspect(
      source: source,
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowJsNetwork,
      allowLoopbackForTest: allowLoopbackForJsTest,
      timeout: Duration(
        milliseconds: (jsTimeout.inMilliseconds * 4).clamp(6000, 15000),
      ),
    );
  }

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async {
    if (!enableJsSandbox) {
      throw StateError('LX Music .js sources require QuickJS sandbox enabled');
    }
    return LxMusicJsRuntime.resolveMusicUrl(
      source: source,
      platformHint: platformHint,
      musicInfo: musicInfo,
      preferredAudioQuality: preferredAudioQuality,
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowJsNetwork,
      allowLoopbackForTest: allowLoopbackForJsTest,
      timeout: Duration(
        milliseconds: (jsTimeout.inMilliseconds * 5).clamp(8000, 20000),
      ),
    );
  }

  @override
  Future<OnlineRuleTestReport> testSource({
    required OnlineRuleSource source,
    required String keyword,
    String? httpProxy,
  }) async {
    try {
      if (source.usesIncompatibleNativeApi) {
        return OnlineRuleTestReport(
          ok: false,
          summary:
              '规则不兼容：脚本调用了仅限安卓端原生的 JVM/系统接口，桌面端安全沙箱不支持执行',
          error: 'unsupported_native_api',
        );
      }
      if (!enableJsSandbox && source.usesUnsupportedScript) {
        return OnlineRuleTestReport(
          ok: false,
          summary:
              '规则依赖 JS 脚本（字段：${source.unsupportedScriptFields.join(', ')}），当前已在设置中关闭「沙箱 JS 规则引擎」',
          error: 'unsupported_js_script',
        );
      }
      if (source.engineType == OnlineSourceEngineType.lxMusic) {
        final info = await inspectLxMusicSource(
          source: source,
          httpProxy: httpProxy,
        );
        final platforms = info.platformCodes.join(', ');
        final allQuals = <String>{
          for (final c in info.sources.values) ...c.qualities,
        }.join(' / ');
        return OnlineRuleTestReport(
          ok: true,
          summary:
              '落雪自定义源初始化成功：支持 ${info.sources.length} 个平台 ($platforms)',
          searchCount: info.sources.length,
          firstResultTitle: info.name,
          chapterCount: info.sources.length,
          contentPreview: allQuals.isNotEmpty ? '支持音质：$allQuals' : null,
        );
      }
      final results = source.hasSearch && keyword.trim().isNotEmpty
          ? await search(source: source, query: keyword, httpProxy: httpProxy)
          : (source.hasExplore
              ? await explore(source: source, httpProxy: httpProxy)
              : const <OnlineSearchResult>[]);

      if (results.isEmpty) {
        return OnlineRuleTestReport(
          ok: false,
          summary: '搜索/发现返回 0 条结果，请检查 searchUrl 与 searchRule.list',
          searchCount: 0,
        );
      }

      final first = results.first;
      final detail = await fetchDetailAndToc(
        source: source,
        item: first,
        httpProxy: httpProxy,
      );
      if (detail.chapters.isEmpty) {
        return OnlineRuleTestReport(
          ok: false,
          summary: '命中 ${results.length} 条结果，但目录解析为 0 章/集，请检查 tocRule',
          searchCount: results.length,
          firstResultTitle: first.title,
          chapterCount: 0,
        );
      }

      final ch0 = detail.chapters.first;
      String? preview;
      switch (source.mediaType) {
        case MediaType.book:
          final content = await fetchBookChapter(
            source: source,
            chapter: ch0,
            httpProxy: httpProxy,
          );
          if (content.paragraphs.isEmpty) {
            return OnlineRuleTestReport(
              ok: false,
              summary: '目录正常（${detail.chapters.length} 章），但正文提取为空',
              searchCount: results.length,
              firstResultTitle: first.title,
              chapterCount: detail.chapters.length,
              firstChapterTitle: ch0.title,
            );
          }
          final joined = content.paragraphs.take(2).join(' ');
          preview = joined.length > 100 ? '${joined.substring(0, 100)}…' : joined;

        case MediaType.comic:
          final pages = await fetchComicPages(
            source: source,
            chapter: ch0,
            httpProxy: httpProxy,
          );
          if (pages.imageUrls.isEmpty) {
            return OnlineRuleTestReport(
              ok: false,
              summary: '目录正常（${detail.chapters.length} 话），但未提取到图片链接',
              searchCount: results.length,
              firstResultTitle: first.title,
              chapterCount: detail.chapters.length,
              firstChapterTitle: ch0.title,
            );
          }
          preview = '共 ${pages.imageUrls.length} 页 · ${pages.imageUrls.first}';

        case MediaType.video:
        case MediaType.audio:
          final stream = await resolveStream(
            source: source,
            chapter: ch0,
            httpProxy: httpProxy,
          );
          preview = stream.streamUrl;
      }

      return OnlineRuleTestReport(
        ok: true,
        summary:
            '测试通过：命中 ${results.length} 条，目录 ${detail.chapters.length} 章/集',
        searchCount: results.length,
        firstResultTitle: first.title,
        chapterCount: detail.chapters.length,
        firstChapterTitle: ch0.title,
        contentPreview: preview,
      );
    } catch (e) {
      return OnlineRuleTestReport(
        ok: false,
        summary: '规则测试失败：$e',
        error: '$e',
      );
    }
  }

  static final RegExp _routePrefixRe = RegExp(r'^\s*\[([^\]]+)\]\s*(.*)$');
  static final RegExp _httpStatusRe = RegExp(r'\bHTTP\s+(\d{3})\b', caseSensitive: false);
  static const int _maxProbePrefixBytes = 65536;
  static const Duration _probeTimeout = Duration(seconds: 15);

  static int? _extractHttpStatusFromObject(Object err) {
    final m = _httpStatusRe.firstMatch('$err');
    if (m == null) return null;
    return int.tryParse(m.group(1) ?? '');
  }

  static String? _extractHostFromErrorOrUrl(Object err, String fallbackUrl) {
    final urlMatch = RegExp(r'https?://[^\s)\]]+').firstMatch('$err');
    final parsedErr =
        urlMatch != null ? Uri.tryParse(urlMatch.group(0)!) : null;
    if (parsedErr != null && parsedErr.host.isNotEmpty) {
      return parsedErr.host;
    }
    final parsedFallback = Uri.tryParse(fallbackUrl.trim());
    if (parsedFallback != null && parsedFallback.host.isNotEmpty) {
      return parsedFallback.host;
    }
    return null;
  }

  static List<({OnlineChapter chapter, String routeLabel})>
      _selectDistinctRouteProbeChapters(List<OnlineChapter> chapters) {
    final picked = <({OnlineChapter chapter, String routeLabel})>[];
    final seenRoutes = <String>{};
    for (final ch in chapters) {
      final m = _routePrefixRe.firstMatch(ch.title);
      final route = m?.group(1)?.trim() ?? '';
      final key = route.isNotEmpty ? route.toLowerCase() : '__default__';
      if (seenRoutes.add(key)) {
        picked.add((
          chapter: ch,
          routeLabel: route.isNotEmpty ? route : ch.title,
        ));
        if (picked.length >= 2) break;
      }
    }
    if (picked.isEmpty && chapters.isNotEmpty) {
      picked.add((chapter: chapters.first, routeLabel: chapters.first.title));
    }
    return picked;
  }

  Future<({HttpClientResponse response, Uri finalUri})> _openProbeUpstream(
    HttpClient client,
    String url,
    Map<String, String> headers, {
    String? rangeHeader,
    bool omitReferer = false,
  }) async {
    var currentUri = Uri.parse(TvBoxConfigUnwrapper.encodeIdnUri(url));
    for (var hop = 0; hop <= _maxHttpRedirects; hop++) {
      final req = await client.getUrl(currentUri).timeout(_probeTimeout);
      req.followRedirects = false;
      req.headers.set('User-Agent', LocalHlsProxyServer.defaultUserAgent);
      req.headers.set('Accept', '*/*');
      headers.forEach((k, v) {
        final key = k.trim();
        if (key.isEmpty || v.trim().isEmpty) return;
        if (omitReferer && key.toLowerCase() == 'referer') return;
        req.headers.set(key, v.trim());
      });
      if (rangeHeader != null && rangeHeader.trim().isNotEmpty) {
        req.headers.set('Range', rangeHeader.trim());
      }
      final resp = await req.close().timeout(_probeTimeout);
      final status = resp.statusCode;
      final isRedir = status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308;
      final loc = resp.headers.value(HttpHeaders.locationHeader)?.trim();
      if (isRedir && loc != null && loc.isNotEmpty) {
        await resp.drain<void>().catchError((_) {});
        currentUri = currentUri.resolve(TvBoxConfigUnwrapper.encodeIdnUri(loc));
        continue;
      }
      if (status == HttpStatus.forbidden &&
          !omitReferer &&
          headers.keys.any((k) => k.toLowerCase() == 'referer')) {
        await resp.drain<void>().catchError((_) {});
        return _openProbeUpstream(
          client,
          currentUri.toString(),
          headers,
          rangeHeader: rangeHeader,
          omitReferer: true,
        );
      }
      return (response: resp, finalUri: currentUri);
    }
    throw StateError('HTTP 重定向次数过多 ($url)');
  }

  Future<Uint8List> _readPrefixBytes(
    HttpClientResponse resp, {
    int maxBytes = _maxProbePrefixBytes,
  }) async {
    final builder = BytesBuilder(copy: false);
    final completer = Completer<Uint8List>();
    late final StreamSubscription<List<int>> sub;

    void finish() {
      if (!completer.isCompleted) {
        completer.complete(builder.takeBytes());
      }
    }

    sub = resp.listen(
      (chunk) {
        if (completer.isCompleted) return;
        final remaining = maxBytes - builder.length;
        if (remaining <= 0) {
          unawaited(sub.cancel());
          finish();
          return;
        }
        if (chunk.length <= remaining) {
          builder.add(chunk);
        } else {
          builder.add(chunk.sublist(0, remaining));
        }
        if (builder.length >= maxBytes) {
          unawaited(sub.cancel());
          finish();
        }
      },
      onDone: finish,
      onError: (Object err, StackTrace st) {
        if (builder.length > 0) {
          finish();
        } else if (!completer.isCompleted) {
          completer.completeError(err, st);
        }
      },
      cancelOnError: true,
    );

    try {
      return await completer.future.timeout(_probeTimeout);
    } finally {
      unawaited(sub.cancel().catchError((_) {}));
    }
  }

  Future<OnlineVideoPlaybackProbeReport> _probeHlsUrl({
    required HttpClient client,
    required String manifestUrl,
    required Map<String, String> headers,
    required String sampleTitle,
    required String routeLabel,
    required Stopwatch sw,
    required int routesTried,
    String? preloadedManifestText,
    Uri? preloadedFinalUri,
    int depth = 0,
  }) async {
    String manifestText;
    Uri manifestUri;
    try {
      if (preloadedManifestText != null && preloadedFinalUri != null) {
        manifestText = preloadedManifestText;
        manifestUri = preloadedFinalUri;
      } else {
        final opened = await _openProbeUpstream(client, manifestUrl, headers);
        final status = opened.response.statusCode;
        final host = opened.finalUri.host;
        if (status < 200 || status >= 300) {
          await opened.response.drain<void>().catchError((_) {});
          return OnlineVideoPlaybackProbeReport(
            ok: false,
            stage: OnlineVideoProbeStage.manifest,
            sampleTitle: sampleTitle,
            testedRoute: routeLabel,
            streamUrl: manifestUrl,
            host: host,
            httpStatus: status,
            latencyMs: sw.elapsedMilliseconds,
            routesTried: routesTried,
            summary:
                '播放清单阶段失败（$host · HTTP $status）：${LocalHlsProxyServer.formatUpstreamStatusError(host, status, isSegment: false)}',
          );
        }
        final bytes = await _readPrefixBytes(
          opened.response,
          maxBytes: 256 * 1024,
        );
        manifestText = utf8.decode(bytes, allowMalformed: true);
        manifestUri = opened.finalUri;
      }
    } catch (e) {
      final host = _extractHostFromErrorOrUrl(e, manifestUrl);
      return OnlineVideoPlaybackProbeReport(
        ok: false,
        stage: OnlineVideoProbeStage.manifest,
        sampleTitle: sampleTitle,
        testedRoute: routeLabel,
        streamUrl: manifestUrl,
        host: host,
        httpStatus: _extractHttpStatusFromObject(e),
        latencyMs: sw.elapsedMilliseconds,
        routesTried: routesTried,
        summary:
            '播放清单阶段失败：${LocalHlsProxyServer.formatUpstreamTransportError(manifestUrl, e)}',
      );
    }

    if (!manifestText.trimLeft().startsWith('#EXTM3U')) {
      if (depth < 2) {
        final extracted = LocalHlsProxyServer.extractPlayableUrlFromHtml(
          manifestText,
          manifestUri.toString(),
        );
        if (extracted != null && extracted != manifestUrl) {
          return _probeHlsUrl(
            client: client,
            manifestUrl: extracted,
            headers: headers,
            sampleTitle: sampleTitle,
            routeLabel: routeLabel,
            sw: sw,
            routesTried: routesTried,
            depth: depth + 1,
          );
        }
      }
      return OnlineVideoPlaybackProbeReport(
        ok: false,
        stage: OnlineVideoProbeStage.manifest,
        sampleTitle: sampleTitle,
        testedRoute: routeLabel,
        streamUrl: manifestUrl,
        host: manifestUri.host,
        httpStatus: HttpStatus.ok,
        latencyMs: sw.elapsedMilliseconds,
        routesTried: routesTried,
        summary: '播放清单阶段失败（${manifestUri.host}）：返回的不是有效的 M3U8 播放列表',
      );
    }

    final target = LocalHlsProxyServer.extractFirstHlsTarget(
      manifestText,
      manifestUri,
    );
    if (target.variantPlaylistUrl != null && depth < 2) {
      return _probeHlsUrl(
        client: client,
        manifestUrl: target.variantPlaylistUrl!,
        headers: headers,
        sampleTitle: sampleTitle,
        routeLabel: routeLabel,
        sw: sw,
        routesTried: routesTried,
        depth: depth + 1,
      );
    }
    final firstSegUrl = target.firstSegmentUrl;
    if (firstSegUrl == null || firstSegUrl.isEmpty) {
      return OnlineVideoPlaybackProbeReport(
        ok: false,
        stage: OnlineVideoProbeStage.manifest,
        sampleTitle: sampleTitle,
        testedRoute: routeLabel,
        streamUrl: manifestUrl,
        host: manifestUri.host,
        httpStatus: HttpStatus.ok,
        latencyMs: sw.elapsedMilliseconds,
        routesTried: routesTried,
        summary: '播放清单阶段失败（${manifestUri.host}）：M3U8 中未找到可拉取的分片地址',
      );
    }

    try {
      final segOpened = await _openProbeUpstream(
        client,
        firstSegUrl,
        headers,
        rangeHeader: 'bytes=0-${_maxProbePrefixBytes - 1}',
      );
      final status = segOpened.response.statusCode;
      final segHost = segOpened.finalUri.host;
      if (status < 200 || status >= 300) {
        await segOpened.response.drain<void>().catchError((_) {});
        return OnlineVideoPlaybackProbeReport(
          ok: false,
          stage: OnlineVideoProbeStage.segment,
          sampleTitle: sampleTitle,
          testedRoute: routeLabel,
          streamUrl: manifestUrl,
          host: segHost,
          httpStatus: status,
          latencyMs: sw.elapsedMilliseconds,
          routesTried: routesTried,
          summary:
              '首分片阶段失败（$segHost · HTTP $status）：${LocalHlsProxyServer.formatUpstreamStatusError(segHost, status, isSegment: true)}',
        );
      }
      final segBytes = await _readPrefixBytes(segOpened.response);
      if (segBytes.isEmpty || _looksLikeHtmlBytes(segBytes)) {
        return OnlineVideoPlaybackProbeReport(
          ok: false,
          stage: OnlineVideoProbeStage.segment,
          sampleTitle: sampleTitle,
          testedRoute: routeLabel,
          streamUrl: manifestUrl,
          host: segHost,
          httpStatus: status,
          bytesRead: segBytes.length,
          latencyMs: sw.elapsedMilliseconds,
          routesTried: routesTried,
          summary: '首分片阶段失败（$segHost · HTTP $status）：返回内容为空或为 HTML 错误页',
        );
      }
      return OnlineVideoPlaybackProbeReport(
        ok: true,
        stage: OnlineVideoProbeStage.ok,
        sampleTitle: sampleTitle,
        testedRoute: routeLabel,
        streamUrl: manifestUrl,
        host: segHost,
        httpStatus: status,
        bytesRead: segBytes.length,
        latencyMs: sw.elapsedMilliseconds,
        routesTried: routesTried,
        summary:
            '抽检可播：$sampleTitle（$routeLabel · 首分片已读 ${(segBytes.length / 1024).toStringAsFixed(1)} KB · ${sw.elapsedMilliseconds} ms）',
      );
    } catch (e) {
      final segHost = _extractHostFromErrorOrUrl(e, firstSegUrl);
      return OnlineVideoPlaybackProbeReport(
        ok: false,
        stage: OnlineVideoProbeStage.segment,
        sampleTitle: sampleTitle,
        testedRoute: routeLabel,
        streamUrl: manifestUrl,
        host: segHost,
        httpStatus: _extractHttpStatusFromObject(e),
        latencyMs: sw.elapsedMilliseconds,
        routesTried: routesTried,
        summary:
            '首分片阶段失败：${LocalHlsProxyServer.formatUpstreamTransportError(firstSegUrl, e)}',
      );
    }
  }

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async {
    final sw = Stopwatch()..start();
    try {
      // 1. Sample list (prefer explore; fall back to search only when searchable).
      List<OnlineSearchResult> items = const [];
      Object? listError;
      if (source.hasExplore) {
        try {
          items = await explore(
            source: source,
            page: 1,
            httpProxy: httpProxy,
          ).timeout(_probeTimeout);
        } catch (e) {
          listError = e;
        }
      }
      if (items.isEmpty && source.hasSearch) {
        for (final kw in const ['的', 'the']) {
          try {
            items = await search(
              source: source,
              query: kw,
              page: 1,
              httpProxy: httpProxy,
            ).timeout(_probeTimeout);
            if (items.isNotEmpty) break;
          } catch (e) {
            listError ??= e;
          }
        }
      }
      if (items.isEmpty) {
        final host = listError != null
            ? _extractHostFromErrorOrUrl(listError, source.normalizedBaseUrl)
            : Uri.tryParse(source.normalizedBaseUrl)?.host;
        final status =
            listError != null ? _extractHttpStatusFromObject(listError) : null;
        return OnlineVideoPlaybackProbeReport(
          ok: false,
          stage: OnlineVideoProbeStage.list,
          host: host,
          httpStatus: status,
          latencyMs: sw.elapsedMilliseconds,
          summary: listError != null
              ? '列表阶段失败${host != null ? '（$host${status != null ? ' · HTTP $status' : ''}）' : ''}：$listError'
              : '列表阶段失败：发现页与搜索均返回 0 条可抽检作品',
        );
      }

      // 2. Detail & TOC (try up to first 2 sample items for chapters).
      OnlineWorkDetail? detail;
      Object? detailError;
      String sampleTitle = items.first.title;
      for (final item in items.take(2)) {
        sampleTitle = item.title;
        try {
          final d = await fetchDetailAndToc(
            source: source,
            item: item,
            httpProxy: httpProxy,
          ).timeout(_probeTimeout);
          if (d.chapters.isNotEmpty) {
            detail = d;
            sampleTitle = d.title.isNotEmpty ? d.title : item.title;
            break;
          }
        } catch (e) {
          detailError ??= e;
        }
      }
      if (detail == null || detail.chapters.isEmpty) {
        final host = detailError != null
            ? _extractHostFromErrorOrUrl(detailError, items.first.detailUrl)
            : Uri.tryParse(items.first.detailUrl)?.host;
        final status = detailError != null
            ? _extractHttpStatusFromObject(detailError)
            : null;
        return OnlineVideoPlaybackProbeReport(
          ok: false,
          stage: OnlineVideoProbeStage.detail,
          sampleTitle: sampleTitle,
          host: host,
          httpStatus: status,
          latencyMs: sw.elapsedMilliseconds,
          summary: detailError != null
              ? '详情目录阶段失败${host != null ? '（$host${status != null ? ' · HTTP $status' : ''}）' : ''}：$detailError'
              : '详情目录阶段失败：未解析到可播放剧集/线路',
        );
      }

      // 3. Probe up to 2 distinct routes using the same proxy & headers as the player.
      final candidates = _selectDistinctRouteProbeChapters(detail.chapters);
      OnlineVideoPlaybackProbeReport? firstFailure;

      final client = HttpClient()
        ..connectionTimeout = _probeTimeout
        ..badCertificateCallback = (_, _, _) => true;
      WindowsProxyResolver.configureHttpClient(
        client,
        manualProxy: httpProxy,
        followSystemProxy: followSystemProxy,
      );

      try {
        for (var i = 0; i < candidates.length; i++) {
          final cand = candidates[i];
          final triedCount = i + 1;
          OnlineResolvedStream stream;
          try {
            stream = await resolveStream(
              source: source,
              chapter: cand.chapter,
              httpProxy: httpProxy,
            ).timeout(_probeTimeout);
          } catch (e) {
            final fail = OnlineVideoPlaybackProbeReport(
              ok: false,
              stage: OnlineVideoProbeStage.resolve,
              sampleTitle: sampleTitle,
              testedRoute: cand.routeLabel,
              host: _extractHostFromErrorOrUrl(e, cand.chapter.url),
              httpStatus: _extractHttpStatusFromObject(e),
              latencyMs: sw.elapsedMilliseconds,
              routesTried: triedCount,
              summary: '解析地址阶段失败（${cand.routeLabel}）：$e',
            );
            firstFailure ??= fail;
            continue;
          }

          final streamUrl = stream.streamUrl.trim();
          if (streamUrl.isEmpty) {
            final fail = OnlineVideoPlaybackProbeReport(
              ok: false,
              stage: OnlineVideoProbeStage.resolve,
              sampleTitle: sampleTitle,
              testedRoute: cand.routeLabel,
              latencyMs: sw.elapsedMilliseconds,
              routesTried: triedCount,
              summary: '解析地址阶段失败（${cand.routeLabel}）：未返回有效流媒体链接',
            );
            firstFailure ??= fail;
            continue;
          }

          final isHls = stream.isHlsStream ||
              LocalHlsProxyServer.looksLikeHlsUrl(streamUrl);
          OnlineVideoPlaybackProbeReport routeReport;
          if (isHls) {
            routeReport = await _probeHlsUrl(
              client: client,
              manifestUrl: streamUrl,
              headers: stream.headers,
              sampleTitle: sampleTitle,
              routeLabel: cand.routeLabel,
              sw: sw,
              routesTried: triedCount,
            );
          } else {
            // Direct MP4 / FLV / MKV / WEBM stream: read only small initial byte prefix.
            try {
              final opened = await _openProbeUpstream(
                client,
                streamUrl,
                stream.headers,
                rangeHeader: 'bytes=0-${_maxProbePrefixBytes - 1}',
              );
              final status = opened.response.statusCode;
              final host = opened.finalUri.host;
              if (status < 200 || status >= 300) {
                await opened.response.drain<void>().catchError((_) {});
                routeReport = OnlineVideoPlaybackProbeReport(
                  ok: false,
                  stage: OnlineVideoProbeStage.directBytes,
                  sampleTitle: sampleTitle,
                  testedRoute: cand.routeLabel,
                  streamUrl: streamUrl,
                  host: host,
                  httpStatus: status,
                  latencyMs: sw.elapsedMilliseconds,
                  routesTried: triedCount,
                  summary:
                      '直链字节阶段失败（$host · HTTP $status）：${LocalHlsProxyServer.formatUpstreamStatusError(host, status, isSegment: false)}',
                );
              } else {
                final prefix = await _readPrefixBytes(opened.response);
                final maybeM3u8 = prefix.isNotEmpty
                    ? utf8.decode(
                        prefix.sublist(0, prefix.length > 256 ? 256 : prefix.length),
                        allowMalformed: true,
                      )
                    : '';
                if (maybeM3u8.trimLeft().startsWith('#EXTM3U')) {
                  final fullText = utf8.decode(prefix, allowMalformed: true);
                  routeReport = await _probeHlsUrl(
                    client: client,
                    manifestUrl: streamUrl,
                    headers: stream.headers,
                    sampleTitle: sampleTitle,
                    routeLabel: cand.routeLabel,
                    sw: sw,
                    routesTried: triedCount,
                    preloadedManifestText: fullText,
                    preloadedFinalUri: opened.finalUri,
                  );
                } else if (prefix.isEmpty || _looksLikeHtmlBytes(prefix)) {
                  routeReport = OnlineVideoPlaybackProbeReport(
                    ok: false,
                    stage: OnlineVideoProbeStage.directBytes,
                    sampleTitle: sampleTitle,
                    testedRoute: cand.routeLabel,
                    streamUrl: streamUrl,
                    host: host,
                    httpStatus: status,
                    bytesRead: prefix.length,
                    latencyMs: sw.elapsedMilliseconds,
                    routesTried: triedCount,
                    summary: '直链字节阶段失败（$host · HTTP $status）：返回内容为空或为 HTML 页面',
                  );
                } else {
                  routeReport = OnlineVideoPlaybackProbeReport(
                    ok: true,
                    stage: OnlineVideoProbeStage.ok,
                    sampleTitle: sampleTitle,
                    testedRoute: cand.routeLabel,
                    streamUrl: streamUrl,
                    host: host,
                    httpStatus: status,
                    bytesRead: prefix.length,
                    latencyMs: sw.elapsedMilliseconds,
                    routesTried: triedCount,
                    summary:
                        '抽检可播：$sampleTitle（${cand.routeLabel} · 直链已读 ${(prefix.length / 1024).toStringAsFixed(1)} KB · ${sw.elapsedMilliseconds} ms）',
                  );
                }
              }
            } catch (e) {
              final host = _extractHostFromErrorOrUrl(e, streamUrl);
              routeReport = OnlineVideoPlaybackProbeReport(
                ok: false,
                stage: OnlineVideoProbeStage.directBytes,
                sampleTitle: sampleTitle,
                testedRoute: cand.routeLabel,
                streamUrl: streamUrl,
                host: host,
                httpStatus: _extractHttpStatusFromObject(e),
                latencyMs: sw.elapsedMilliseconds,
                routesTried: triedCount,
                summary:
                    '直链字节阶段失败：${LocalHlsProxyServer.formatUpstreamTransportError(streamUrl, e)}',
              );
            }
          }

          if (routeReport.ok) {
            if (firstFailure != null) {
              final priorNote =
                  '首线路「${firstFailure.testedRoute ?? '线路1'}」异常'
                  '${firstFailure.httpStatus != null ? '（HTTP ${firstFailure.httpStatus}）' : ''}，'
                  '已通过「${routeReport.testedRoute ?? '其他线路'}」验证可播';
              return OnlineVideoPlaybackProbeReport(
                ok: true,
                stage: OnlineVideoProbeStage.ok,
                sampleTitle: routeReport.sampleTitle,
                testedRoute: routeReport.testedRoute,
                streamUrl: routeReport.streamUrl,
                host: routeReport.host,
                httpStatus: routeReport.httpStatus,
                bytesRead: routeReport.bytesRead,
                latencyMs: sw.elapsedMilliseconds,
                routesTried: triedCount,
                priorRouteWarning: priorNote,
                summary: '${routeReport.summary}（$priorNote）',
              );
            }
            return routeReport;
          }
          firstFailure ??= routeReport;
        }
      } finally {
        client.close(force: true);
      }

      return firstFailure ??
          OnlineVideoPlaybackProbeReport(
            ok: false,
            stage: OnlineVideoProbeStage.resolve,
            sampleTitle: sampleTitle,
            latencyMs: sw.elapsedMilliseconds,
            routesTried: candidates.length,
            summary: '抽检失败：未找到可播放线路',
          );
    } catch (e) {
      return OnlineVideoPlaybackProbeReport(
        ok: false,
        stage: OnlineVideoProbeStage.list,
        host: _extractHostFromErrorOrUrl(e, source.normalizedBaseUrl),
        httpStatus: _extractHttpStatusFromObject(e),
        latencyMs: sw.elapsedMilliseconds,
        summary: '抽检失败：$e',
      );
    }
  }

  // ---- Navidrome / Subsonic / OpenSubsonic & Jellyfin Audio Lyrics ----

  Future<List<OnlineSearchResult>> _exploreSubsonic(
    OnlineRuleSource source,
    int page,
    String? httpProxy,
  ) async {
    const size = 30;
    final offset = ((page - 1) * size).clamp(0, 10000);
    final url = SubsonicParser.buildEndpointUrl(
      source,
      'getAlbumList2',
      extraParams: {
        'type': 'newest',
        'size': '$size',
        'offset': '$offset',
      },
    );
    final body = await _fetchText(url: url, httpProxy: httpProxy);
    return SubsonicParser.parseAlbumList(source, body);
  }

  Future<List<OnlineSearchResult>> _searchSubsonic(
    OnlineRuleSource source,
    String query,
    int page,
    String? httpProxy,
  ) async {
    if (query.isEmpty) return _exploreSubsonic(source, page, httpProxy);
    final albumOffset = ((page - 1) * 15).clamp(0, 10000);
    final songOffset = ((page - 1) * 25).clamp(0, 10000);
    final url = SubsonicParser.buildEndpointUrl(
      source,
      'search3',
      extraParams: {
        'query': query,
        'artistCount': '0',
        'albumCount': '15',
        'albumOffset': '$albumOffset',
        'songCount': '25',
        'songOffset': '$songOffset',
      },
    );
    final body = await _fetchText(url: url, httpProxy: httpProxy);
    return SubsonicParser.parseSearch3(source, body);
  }

  Future<OnlineWorkDetail> _fetchSubsonicDetail(
    OnlineRuleSource source,
    OnlineSearchResult item,
    String? httpProxy,
  ) async {
    final ref = SubsonicParser.decodeDetailRef(item.detailUrl);
    if (ref == null) {
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: [OnlineChapter(index: 0, title: item.title, url: item.detailUrl)],
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    }
    if (ref.kind == 'album') {
      final url = SubsonicParser.buildEndpointUrl(
        source,
        'getAlbum',
        extraParams: {'id': ref.id},
      );
      final body = await _fetchText(url: url, httpProxy: httpProxy);
      return SubsonicParser.parseAlbumDetail(source, item, body);
    }
    if (ref.kind == 'playlist') {
      final url = SubsonicParser.buildEndpointUrl(
        source,
        'getPlaylist',
        extraParams: {'id': ref.id},
      );
      final body = await _fetchText(url: url, httpProxy: httpProxy);
      return SubsonicParser.parsePlaylistDetail(source, item, body);
    }
    final url = SubsonicParser.buildEndpointUrl(
      source,
      'getSong',
      extraParams: {'id': ref.id},
    );
    final body = await _fetchText(url: url, httpProxy: httpProxy);
    return SubsonicParser.parseSingleSongDetail(source, item, body);
  }

  Future<OnlineResolvedStream> _resolveSubsonicStream(
    OnlineRuleSource source,
    OnlineChapter chapter,
    String? httpProxy,
  ) async {
    final trackRef = SubsonicParser.decodeTrackRef(chapter.url);
    if (trackRef == null) {
      return OnlineResolvedStream(streamUrl: chapter.url);
    }
    final streamUrl = SubsonicParser.streamUrl(source, trackRef.songId);

    // Best-effort OpenSubsonic synced lyrics (`getLyricsBySongId`), falling
    // back to legacy Subsonic `getLyrics` when unavailable.
    String? lyricsLrc;
    try {
      final lyrUrl = SubsonicParser.buildEndpointUrl(
        source,
        'getLyricsBySongId',
        extraParams: {'id': trackRef.songId},
      );
      final lyrJson = await _fetchText(url: lyrUrl, httpProxy: httpProxy);
      lyricsLrc = SubsonicParser.parseLyricsToLrc(lyrJson);
    } catch (_) {}

    if (lyricsLrc == null &&
        (trackRef.artist.isNotEmpty || trackRef.title.isNotEmpty)) {
      try {
        final legacyUrl = SubsonicParser.buildEndpointUrl(
          source,
          'getLyrics',
          extraParams: {
            if (trackRef.artist.isNotEmpty) 'artist': trackRef.artist,
            if (trackRef.title.isNotEmpty) 'title': trackRef.title,
          },
        );
        final legacyJson =
            await _fetchText(url: legacyUrl, httpProxy: httpProxy);
        lyricsLrc = SubsonicParser.parseLyricsToLrc(legacyJson);
      } catch (_) {}
    }

    return OnlineResolvedStream(
      streamUrl: streamUrl,
      lyricsTextOrUrl: lyricsLrc,
    );
  }

  Future<String?> _fetchJellyfinAudioLyrics(
    OnlineRuleSource source,
    String audioId,
    Map<String, String> headers,
    String? httpProxy,
  ) async {
    try {
      final url = '${source.normalizedBaseUrl}/Audio/$audioId/Lyrics';
      final jsonBody = await _fetchText(
        url: url,
        headers: headers,
        httpProxy: httpProxy,
      );
      return SelfHostedMediaParser.parseJellyfinLyricsToLrc(jsonBody);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _readBytes(HttpClientResponse resp) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp.timeout(_timeout)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  String? _nullIfEmpty(String s) {
    final t = s.trim();
    return t.isEmpty ? null : t;
  }
}
