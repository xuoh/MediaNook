import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:qjs/qjs.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../datasources/remote/local_hls_proxy_server.dart';
import '../datasources/remote/sync_winhttp_client.dart';
import 'online_js_crypto.dart';
import 'tvbox_remote_parser.dart';

/// Isolated QuickJS-ng runtime adapter for **TVBox `drpy` / `drpy2` declarative
/// rules** (`var rule = { ... }`) and **functional TVBox JS video spiders**
/// (`init` / `home` / `homeVod` / `category` / `search` / `detail` / `play`).
///
/// Runs inside a background worker Isolate with strict heap/stack/deadline caps
/// and SSRF-protected synchronous WinHTTP networking.
abstract final class DrpyJsRuntime {
  static Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 14),
    bool useBackgroundIsolate = true,
  }) async {
    final res = await _invoke(
      source: source,
      op: 'explore',
      params: {'page': page},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    return _mapVodList(source, res);
  }

  static Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 14),
    bool useBackgroundIsolate = true,
  }) async {
    final res = await _invoke(
      source: source,
      op: 'search',
      params: {'keyword': query, 'page': page},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    return _mapVodList(source, res);
  }

  static Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 14),
    bool useBackgroundIsolate = true,
  }) async {
    final vodId = decodeDetailRef(item.detailUrl);
    final res = await _invoke(
      source: source,
      op: 'detail',
      params: {'id': vodId, 'title': item.title},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    if (res is! Map) {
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

    Map<String, dynamic> vod = Map<String, dynamic>.from(res);
    if (vod['list'] is List && (vod['list'] as List).isNotEmpty) {
      final first = (vod['list'] as List).first;
      if (first is Map) vod = Map<String, dynamic>.from(first);
    }

    final title = (vod['vod_name'] ?? vod['title'] ?? '').toString().trim();
    final pic = (vod['vod_pic'] ?? vod['pic'] ?? '').toString().trim();
    final actor =
        (vod['vod_actor'] ?? vod['vod_director'] ?? '').toString().trim();
    final summary = _stripHtml(
      (vod['vod_content'] ?? vod['vod_blurb'] ?? vod['desc'] ?? '').toString(),
    );
    final category = (vod['type_name'] ?? '').toString().trim();
    final playFrom = (vod['vod_play_from'] ?? '').toString();
    final playUrl = (vod['vod_play_url'] ?? '').toString();

    final chapters = _buildChapters(playFrom, playUrl);
    return OnlineWorkDetail(
      source: source,
      title: title.isNotEmpty ? title : item.title,
      detailUrl: item.detailUrl,
      chapters: chapters,
      author: actor.isNotEmpty ? actor : item.author,
      coverUrl: pic.isNotEmpty ? pic : item.coverUrl,
      summary: summary.isNotEmpty ? summary : item.summary,
      category: category.isNotEmpty ? category : item.category,
    );
  }

  static Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 16),
    bool useBackgroundIsolate = true,
  }) async {
    final ref = decodePlayRef(chapter.url);
    final res = await _invoke(
      source: source,
      op: 'play',
      params: {'flag': ref.flag, 'id': ref.url},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );

    String resolvedUrl = ref.url;
    final headers = <String, String>{...source.headers};
    String? danmaku;
    String? subtitle;

    if (res is Map) {
      final parsed = TvBoxRemoteParser.parsePlayResponse(
        jsonEncode(res),
        defaultHeaders: headers,
      );
      if (parsed != null && parsed.url.isNotEmpty) {
        resolvedUrl = parsed.url;
        headers.addAll(parsed.headers);
        danmaku = parsed.danmakuUrl;
        subtitle = parsed.subtitleUrl;
      }
    } else if (res is String && res.trim().isNotEmpty) {
      resolvedUrl = res.trim();
    }

    resolvedUrl = LocalHlsProxyServer.unwrapEmbeddedStreamParam(resolvedUrl);
    if (resolvedUrl.isEmpty) {
      throw StateError('DRPY script returned empty stream URL');
    }

    final uri = Uri.tryParse(resolvedUrl);
    if (uri != null &&
        uri.hasScheme &&
        uri.host.isNotEmpty &&
        !headers.keys.any((k) => k.toLowerCase() == 'referer')) {
      headers['Referer'] = '${uri.scheme}://${uri.host}/';
    }

    return OnlineResolvedStream(
      streamUrl: resolvedUrl,
      headers: headers,
      danmakuUrl: danmaku,
      subtitleUrl: subtitle,
      isHlsStream: LocalHlsProxyServer.looksLikeHlsUrl(resolvedUrl),
    );
  }

  static String encodeDetailRef(String vodId) =>
      'drpy://detail?id=${Uri.encodeQueryComponent(vodId)}';

  static String decodeDetailRef(String detailUrl) {
    final uri = Uri.tryParse(detailUrl);
    if (uri != null && uri.scheme == 'drpy' && uri.host == 'detail') {
      final id = uri.queryParameters['id']?.trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return detailUrl.trim();
  }

  static String encodePlayRef({required String flag, required String url}) =>
      'drpy://play?flag=${Uri.encodeQueryComponent(flag)}'
      '&url=${Uri.encodeQueryComponent(url)}';

  static ({String flag, String url}) decodePlayRef(String chapterUrl) {
    final uri = Uri.tryParse(chapterUrl);
    if (uri != null && uri.scheme == 'drpy' && uri.host == 'play') {
      return (
        flag: uri.queryParameters['flag'] ?? '',
        url: uri.queryParameters['url'] ?? '',
      );
    }
    return (flag: '', url: chapterUrl.trim());
  }

  static List<OnlineSearchResult> _mapVodList(
    OnlineRuleSource source,
    dynamic raw,
  ) {
    final List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['list'] is List) {
      list = raw['list'] as List<dynamic>;
    } else {
      return const [];
    }

    final out = <OnlineSearchResult>[];
    final seen = <String>{};
    for (final entry in list) {
      if (entry is! Map) continue;
      final id = (entry['vod_id'] ?? entry['id'] ?? entry['url'] ?? '')
          .toString()
          .trim();
      final name =
          (entry['vod_name'] ?? entry['title'] ?? entry['name'] ?? '')
              .toString()
              .trim();
      if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
      final pic = (entry['vod_pic'] ?? entry['pic'] ?? entry['img'] ?? '')
          .toString()
          .trim();
      final remarks =
          (entry['vod_remarks'] ?? entry['desc'] ?? '').toString().trim();
      final typeName = (entry['type_name'] ?? '').toString().trim();
      final blurb = _stripHtml(
        (entry['vod_blurb'] ?? entry['vod_content'] ?? '').toString(),
      );
      out.add(
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: MediaType.video,
          title: name,
          detailUrl: encodeDetailRef(id),
          coverUrl: pic.isEmpty ? null : pic,
          summary: blurb.isEmpty ? null : blurb,
          latestChapter: remarks.isEmpty ? null : remarks,
          category: typeName.isEmpty ? null : typeName,
        ),
      );
    }
    return out;
  }

  static List<OnlineChapter> _buildChapters(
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
        final String epUrl;
        if (dollar >= 0) {
          epTitle = s.substring(0, dollar).trim();
          epUrl = s.substring(dollar + 1).trim();
        } else {
          epTitle = 'Episode $epNum';
          epUrl = s;
        }
        if (epUrl.isEmpty) continue;
        final label = epTitle.isNotEmpty ? epTitle : 'Episode $epNum';
        chapters.add(
          OnlineChapter(
            index: chapters.length,
            title: multiRoute ? '[$flag] $label' : label,
            url: encodePlayRef(flag: flag, url: epUrl),
          ),
        );
      }
    }
    return chapters;
  }

  // ---- Isolate Execution & QuickJS Host Bridge ----

  static Future<dynamic> _invoke({
    required OnlineRuleSource source,
    required String op,
    required Map<String, dynamic> params,
    required String? httpProxy,
    required bool followSystemProxy,
    required bool allowNetwork,
    required bool allowLoopbackForTest,
    required Duration timeout,
    required bool useBackgroundIsolate,
  }) async {
    final script = source.scriptCode;
    if (script.trim().isEmpty) {
      throw StateError('DRPY scriptCode is empty');
    }
    final payload = _DrpyInvokePayload(
      scriptCode: script,
      op: op,
      paramsJson: jsonEncode(params),
      ext: (source.engineConfig['ext'] ?? '').toString(),
      sourceBaseUrl: source.normalizedBaseUrl,
      sourceHeaders: Map<String, String>.from(source.headers),
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeoutMs: timeout.inMilliseconds,
    );
    final rawJson = useBackgroundIsolate
        ? await Isolate.run(() => _invokeSync(payload))
        : _invokeSync(payload);
    if (rawJson.isEmpty) return null;
    return jsonDecode(rawJson);
  }

  static String _invokeSync(_DrpyInvokePayload payload) {
    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: true,
        memoryLimit: 128 * 1024 * 1024,
        maxStackSize: 2 * 1024 * 1024,
      ),
    );
    var networkCount = 0;

    try {
      final hostFn = JSFunction.createFromHostFunction(
        rt,
        (rt, thisVal, args) {
          if (args.isEmpty) return JSValue.string(rt, '');
          final op = _jsStr(rt, args[0]);
          String arg(int i, [String fallback = '']) =>
              i < args.length ? _jsStr(rt, args[i]) : fallback;

          try {
            switch (op) {
              case 'request':
                if (!payload.allowNetwork) {
                  throw StateError('JS network access is disabled in Settings');
                }
                if (++networkCount > 28) {
                  throw StateError('DRPY script exceeded max network requests');
                }
                final url = arg(1).trim();
                final optRaw = arg(2);
                var method = 'GET';
                String? bodyStr;
                final headers = <String, String>{...payload.sourceHeaders};
                if (optRaw.trim().startsWith('{')) {
                  final parsed = jsonDecode(optRaw);
                  if (parsed is Map) {
                    if (parsed['method'] is String) {
                      method = (parsed['method'] as String).trim().toUpperCase();
                    }
                    final rawBody = parsed['body'] ?? parsed['data'];
                    if (rawBody is String) {
                      bodyStr = rawBody;
                    } else if (rawBody is Map || rawBody is List) {
                      bodyStr = jsonEncode(rawBody);
                    }
                    if (parsed['headers'] is Map) {
                      (parsed['headers'] as Map).forEach((k, v) {
                        if (k is String && v != null && k.trim().isNotEmpty) {
                          headers[k.trim()] = v.toString();
                        }
                      });
                    }
                  }
                }
                final resp = SyncWinHttpClient.fetchTextSync(
                  url: url,
                  method: method,
                  body: (bodyStr == null || bodyStr.isEmpty) ? null : bodyStr,
                  headers: headers,
                  manualProxy: payload.httpProxy,
                  followSystemProxy: payload.followSystemProxy,
                  allowLoopbackForTest: payload.allowLoopbackForTest,
                );
                return JSValue.string(
                  rt,
                  jsonEncode({
                    'status': resp.statusCode,
                    'code': resp.statusCode,
                    'body': resp.body,
                    'content': resp.body,
                    'headers': resp.headers,
                  }),
                );

              case 'pdfa':
                final html = arg(1);
                final rule = arg(2);
                final matches = evaluateDrpyPdfa(html, rule);
                return JSValue.string(rt, jsonEncode(matches));

              case 'pdfh':
                final html = arg(1);
                final rule = arg(2);
                final baseUrl = arg(3);
                final extracted = evaluateDrpyPdfh(html, rule, baseUrl: baseUrl);
                return JSValue.string(rt, extracted);

              case 'sniffVideo':
                final html = arg(1);
                final baseUrl = arg(2);
                final found =
                    LocalHlsProxyServer.extractPlayableUrlFromHtml(html, baseUrl);
                return JSValue.string(rt, found ?? '');

              case 'md5':
                return JSValue.string(
                  rt,
                  OnlineJsCrypto.md5Hex(arg(1)),
                );

              case 'b64Encode':
                return JSValue.string(
                  rt,
                  base64.encode(utf8.encode(arg(1))),
                );

              case 'b64Decode':
                final clean = arg(1)
                    .replaceAll(RegExp(r'\s+'), '')
                    .replaceAll('-', '+')
                    .replaceAll('_', '/');
                return JSValue.string(
                  rt,
                  utf8.decode(
                    base64.decode(base64.normalize(clean)),
                    allowMalformed: true,
                  ),
                );

              case 'aes':
                final transformation = arg(1, 'AES/CBC/PKCS5Padding');
                final encrypt = arg(2) == 'true';
                final dataBytes = base64.decode(base64.normalize(arg(3)));
                final keyBytes = base64.decode(base64.normalize(arg(4)));
                final ivRaw = arg(5);
                final ivBytes = ivRaw.isEmpty
                    ? null
                    : base64.decode(base64.normalize(ivRaw));
                final out = OnlineJsCrypto.symmetricTransform(
                  transformation: transformation,
                  encrypt: encrypt,
                  data: Uint8List.fromList(dataBytes),
                  key: Uint8List.fromList(keyBytes),
                  iv: ivBytes == null ? null : Uint8List.fromList(ivBytes),
                );
                return JSValue.string(rt, base64.encode(out));

              default:
                return JSValue.string(rt, '');
            }
          } catch (e) {
            return JSValue.string(rt, '__DRPY_HOST_ERR__:$e');
          }
        },
      );

      rt.global['__drpyHost'] = hostFn.asValue;
      rt.global['__drpyReqJson'] = JSValue.string(
        rt,
        jsonEncode({
          'op': payload.op,
          'params': jsonDecode(payload.paramsJson),
          'ext': payload.ext,
          'baseUrl': payload.sourceBaseUrl,
        }),
      );
      rt.setDeadline(Duration(milliseconds: payload.timeoutMs));

      // 1. Load drpy2 / CatVod JS runtime bootstrap & helpers.
      rt.evaluateJavascript(_drpyBootstrapJs, sourceUrl: 'drpy_bootstrap.js');

      // 2. Load user script (declarative `var rule = {...}` or functional spider).
      final prepared = _prepareUserScript(payload.scriptCode);
      rt.evaluateJavascript(prepared, sourceUrl: 'drpy_user_rule.js');

      // 3. Dispatch operation and drain QuickJS microtask queue.
      rt.evaluateJavascript(_drpyDispatchJs, sourceUrl: 'drpy_dispatch.js');
      for (var step = 0; step < 512; step++) {
        final doneVal = rt.global['__drpyDone'];
        if (doneVal.isBoolean && doneVal.asBoolean) break;
        final progressed = rt.drainMicrotasks(maxMicrotasksHint: 64);
        if (!progressed) break;
      }

      rt.clearDeadline();

      final errVal = rt.global['__drpyError'];
      if (!errVal.isNull && !errVal.isUndefined) {
        final errStr = _jsStr(rt, errVal);
        if (errStr.isNotEmpty) {
          throw StateError('DRPY JS error: $errStr');
        }
      }

      final resVal = rt.global['__drpyResultJson'];
      if (resVal.isNull || resVal.isUndefined) return '';
      return _jsStr(rt, resVal);
    } on JSException catch (e) {
      throw StateError('DRPY JS error: $e');
    } on JSNativeException catch (e) {
      throw StateError('DRPY JS native error: $e');
    } finally {
      rt.release();
    }
  }

  static String _prepareUserScript(String rawScript) {
    var code = rawScript;
    // Neutralize ES module `import ...` statements referencing TVBox asset shims
    // since equivalent globals (`CryptoJS`, `req`, `pdfa`, `pdfh`, `pd`) are pre-injected.
    code = code.replaceAll(
      RegExp(r'^\s*import\s+[^;\r\n]+;?\s*$', multiLine: true),
      '',
    );
    // Transform `export default ...` into global assignment.
    code = code.replaceFirst(
      RegExp(r'\bexport\s+default\s+'),
      'globalThis.__drpyExport = ',
    );
    // Transform `export function __jsEvalReturn` (CatVod ES module spider).
    code = code.replaceAll(
      RegExp(r'\bexport\s+(async\s+)?function\s+'),
      r'$1function ',
    );
    code = code.replaceAll(
      RegExp(r'\bexport\s+(const|let|var)\s+'),
      r'$1 ',
    );

    return '''
$code
;
if (typeof rule !== 'undefined' && rule && typeof rule === 'object') {
  globalThis.__drpyRule = rule;
}
if (typeof __jsEvalReturn === 'function' && !globalThis.__drpyExport) {
  try { globalThis.__drpyExport = __jsEvalReturn(); } catch (_) {}
}
''';
  }

  // ---- Native Dart `drpy2` Selector Evaluator (`pdfa` / `pdfh` / `pd`) ----

  /// Evaluates a `drpy2` `&&`-chained DOM selector (`pdfa`) returning each
  /// matched node's `outerHtml`.
  static List<String> evaluateDrpyPdfa(String html, String parseRule) {
    final trimmed = parseRule.trim();
    if (html.trim().isEmpty || trimmed.isEmpty) return const [];

    // Support `||` top-level fallback branches.
    for (final branch in trimmed.split('||')) {
      final b = branch.trim();
      if (b.isEmpty) continue;
      final nodes = _selectChain(html, b.split('&&'));
      if (nodes.isNotEmpty) {
        return [for (final n in nodes) n.outerHtml];
      }
    }
    return const [];
  }

  /// Evaluates a `drpy2` `&&`-chained selector + terminal attribute (`pdfh` / `pd`).
  ///
  /// When [baseUrl] is non-empty, relative URLs are resolved against it.
  static String evaluateDrpyPdfh(
    String html,
    String parseRule, {
    String baseUrl = '',
  }) {
    final trimmed = parseRule.trim();
    if (html.trim().isEmpty || trimmed.isEmpty) return '';

    final parts = trimmed.split('&&').map((s) => s.trim()).toList();
    if (parts.isEmpty) return '';

    final lastSegment = parts.last;
    final hasExplicitTerminal = parts.length > 1 ||
        _isTerminalAttrToken(lastSegment);

    final List<String> selectorSteps;
    final String terminalSpec;
    if (hasExplicitTerminal) {
      selectorSteps = parts.sublist(0, parts.length - 1);
      terminalSpec = lastSegment;
    } else {
      selectorSteps = parts;
      terminalSpec = 'Text';
    }

    final nodes = selectorSteps.isEmpty
        ? _rootElements(html)
        : _selectChain(html, selectorSteps);
    if (nodes.isEmpty) return '';

    final target = nodes.first;
    final raw = _extractTerminalValue(target, terminalSpec);
    if (raw.isEmpty) return '';
    if (baseUrl.trim().isEmpty) return raw;
    return _resolveUrl(baseUrl.trim(), raw);
  }

  static bool _isTerminalAttrToken(String spec) {
    final first = spec.split('||').first.trim();
    const known = {
      'Text',
      'Html',
      'OuterHtml',
      'text',
      'html',
      'href',
      'src',
      'data-src',
      'data-original',
      'data-lazy-src',
      'title',
      'alt',
      'content',
      'value',
      'style',
    };
    return known.contains(first);
  }

  static List<dom.Element> _rootElements(String html) {
    final doc = html_parser.parse(html);
    final body = doc.body;
    if (body != null) {
      if (body.children.length == 1) return [body.children.first];
      return [body];
    }
    final root = doc.documentElement;
    return root == null ? const [] : [root];
  }

  static List<dom.Element> _selectChain(String html, List<String> rawSteps) {
    final doc = html_parser.parse(html);
    List<dom.Element> current = [
      if (doc.documentElement != null) doc.documentElement!,
    ];
    if (current.isEmpty) return const [];

    for (var i = 0; i < rawSteps.length; i++) {
      final step = rawSteps[i].trim();
      if (step.isEmpty) continue;
      if (step.toLowerCase() == 'body') {
        if (doc.body != null) current = [doc.body!];
        continue;
      }

      // Support `--` child exclusion syntax (e.g. `p--span` removes `span` clones).
      final exclParts = step.split('--');
      final coreStep = exclParts.first.trim();
      final excludes = exclParts
          .skip(1)
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

      // Parse optional `:eq(n)` / `:first` / `:last` pseudo-index suffix.
      int? eqIndex;
      String cssSel = coreStep;
      final eqMatch = RegExp(r':eq\(\s*(-?\d+)\s*\)$').firstMatch(cssSel);
      if (eqMatch != null) {
        eqIndex = int.tryParse(eqMatch.group(1)!);
        cssSel = cssSel.substring(0, eqMatch.start).trim();
      } else if (cssSel.endsWith(':first')) {
        eqIndex = 0;
        cssSel = cssSel.substring(0, cssSel.length - ':first'.length).trim();
      } else if (cssSel.endsWith(':last')) {
        eqIndex = -1;
        cssSel = cssSel.substring(0, cssSel.length - ':last'.length).trim();
      }

      final next = <dom.Element>[];
      for (final node in current) {
        List<dom.Element> found;
        if (cssSel.isEmpty) {
          found = [node];
        } else {
          try {
            found = node.querySelectorAll(cssSel);
            // Also check self-match when operating on an isolated fragment node
            // returned by `pdfa` (e.g., `pdfh(liHtml, 'a&&href')` where root is `<a>`).
            if (found.isEmpty && _matchesSimpleSelector(node, cssSel)) {
              found = [node];
            } else if (found.isEmpty &&
                node.localName == 'html' &&
                node.querySelector('body') != null) {
              final bodyKids = node.querySelector('body')!.children;
              if (bodyKids.length == 1 &&
                  _matchesSimpleSelector(bodyKids.first, cssSel)) {
                found = [bodyKids.first];
              }
            }
          } catch (_) {
            found = const [];
          }
        }

        if (eqIndex != null && found.isNotEmpty) {
          final idx = eqIndex < 0 ? found.length + eqIndex : eqIndex;
          if (idx >= 0 && idx < found.length) {
            found = [found[idx]];
          } else {
            found = const [];
          }
        }

        for (final el in found) {
          if (excludes.isEmpty) {
            next.add(el);
          } else {
            final cloned = el.clone(true);
            for (final ex in excludes) {
              try {
                for (final rm in cloned.querySelectorAll(ex)) {
                  rm.remove();
                }
              } catch (_) {}
            }
            next.add(cloned);
          }
        }
      }
      current = next;
      if (current.isEmpty) break;
    }

    return current;
  }

  static bool _matchesSimpleSelector(dom.Element el, String selector) {
    final s = selector.trim();
    if (s.isEmpty) return false;
    if (s.contains(' ') || s.contains('>') || s.contains('+') || s.contains('~')) {
      return false;
    }
    final m = RegExp(r'^([a-zA-Z0-9_-]*)(#[a-zA-Z0-9_-]+)?((?:\.[a-zA-Z0-9_-]+)*)$')
        .firstMatch(s);
    if (m == null) return false;
    final tag = m.group(1) ?? '';
    final idPart = m.group(2) ?? '';
    final clsPart = m.group(3) ?? '';
    if (tag.isNotEmpty && el.localName?.toLowerCase() != tag.toLowerCase()) {
      return false;
    }
    if (idPart.isNotEmpty && el.id != idPart.substring(1)) return false;
    if (clsPart.isNotEmpty) {
      for (final c in clsPart.split('.').where((x) => x.isNotEmpty)) {
        if (!el.classes.contains(c)) return false;
      }
    }
    return true;
  }

  static String _extractTerminalValue(dom.Element el, String terminalSpec) {
    for (final alt in terminalSpec.split('||')) {
      final token = alt.trim();
      if (token.isEmpty) continue;
      if (token == 'Text' || token == 'text') {
        final txt = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (txt.isNotEmpty) return txt;
        continue;
      }
      if (token == 'Html' || token == 'html') {
        final h = el.innerHtml.trim();
        if (h.isNotEmpty) return h;
        continue;
      }
      if (token == 'OuterHtml') {
        final h = el.outerHtml.trim();
        if (h.isNotEmpty) return h;
        continue;
      }
      final attrVal = (el.attributes[token] ?? '').trim();
      if (attrVal.isNotEmpty) return attrVal;
    }
    return '';
  }

  static String _resolveUrl(String baseUrl, String raw) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    if (t.startsWith('http://') || t.startsWith('https://')) return t;
    if (t.startsWith('//')) return 'https:$t';
    final base = Uri.tryParse(baseUrl);
    if (base == null) return t;
    try {
      return base.resolve(t).toString();
    } catch (_) {
      return t;
    }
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

  static String _jsStr(JSRuntime rt, JSValue v) {
    if (v.isNull || v.isUndefined) return '';
    if (v.isString) return v.asDartString;
    if (v.isBoolean) return v.asBoolean ? 'true' : 'false';
    if (v.isNumber) {
      final d = v.asNumber;
      return d == d.truncateToDouble() ? d.toInt().toString() : d.toString();
    }
    return v.toString();
  }

  // ---- Sandboxed QuickJS Bootstrap & Dispatcher ----

  static const String _drpyBootstrapJs = r'''
(function() {
  var reqCtx = JSON.parse(__drpyReqJson);
  globalThis.RULE_EXT = reqCtx.ext || '';
  globalThis.HOST = (reqCtx.baseUrl || '').replace(/\/+$/, '');
  globalThis.MY_URL = globalThis.HOST;
  globalThis.KEY = '';
  globalThis.MY_PAGE = 1;
  globalThis.module = { exports: {} };
  globalThis.exports = globalThis.module.exports;
  globalThis.console = {
    log: function() {},
    warn: function() {},
    error: function() {},
    info: function() {}
  };
  globalThis.log = function() {};

  function _checkHost(res) {
    if (typeof res === 'string' && res.indexOf('__DRPY_HOST_ERR__:') === 0) {
      throw new Error(res.slice('__DRPY_HOST_ERR__:'.length));
    }
    return res;
  }

  globalThis.urljoin = function(base, rel) {
    if (!rel) return '';
    rel = String(rel).trim();
    if (/^https?:\/\//i.test(rel)) return rel;
    if (rel.indexOf('//') === 0) return 'https:' + rel;
    base = String(base || globalThis.MY_URL || globalThis.HOST || '').trim();
    if (!base) return rel;
    var m = base.match(/^(https?:\/\/[^\/]+)(\/.*)?$/i);
    if (!m) return rel;
    var origin = m[1];
    if (rel.charAt(0) === '/') return origin + rel;
    var path = m[2] || '/';
    var slash = path.lastIndexOf('/');
    var dir = slash >= 0 ? path.slice(0, slash + 1) : '/';
    return origin + dir + rel;
  };
  globalThis.joinUrl = globalThis.urljoin;

  globalThis.base64Encode = function(s) {
    return _checkHost(__drpyHost('b64Encode', String(s == null ? '' : s)));
  };
  globalThis.base64Decode = function(s) {
    return _checkHost(__drpyHost('b64Decode', String(s == null ? '' : s)));
  };
  globalThis.btoa = globalThis.base64Encode;
  globalThis.atob = globalThis.base64Decode;
  globalThis.md5X = function(s) {
    return _checkHost(__drpyHost('md5', String(s == null ? '' : s)));
  };

  function _hexToB64(hex) {
    hex = String(hex || '').replace(/\s+/g, '');
    var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    var bytes = [];
    for (var i = 0; i + 1 < hex.length; i += 2) {
      bytes.push(parseInt(hex.substr(i, 2), 16) & 255);
    }
    var out = '';
    for (var j = 0; j < bytes.length; j += 3) {
      var b0 = bytes[j];
      var b1 = j + 1 < bytes.length ? bytes[j + 1] : 0;
      var b2 = j + 2 < bytes.length ? bytes[j + 2] : 0;
      out += chars[b0 >> 2];
      out += chars[((b0 & 3) << 4) | (b1 >> 4)];
      out += j + 1 < bytes.length ? chars[((b1 & 15) << 2) | (b2 >> 6)] : '=';
      out += j + 2 < bytes.length ? chars[b2 & 63] : '=';
    }
    return out;
  }

  function _wrapWord(b64) {
    return {
      __b64: b64,
      toString: function(enc) {
        if (enc === globalThis.CryptoJS.enc.Base64) return b64;
        return globalThis.base64Decode(b64);
      }
    };
  }

  globalThis.CryptoJS = {
    enc: {
      Utf8: {
        parse: function(s) { return _wrapWord(globalThis.base64Encode(s)); },
        stringify: function(w) { return globalThis.base64Decode(w.__b64 || String(w)); }
      },
      Base64: {
        parse: function(s) { return _wrapWord(String(s)); },
        stringify: function(w) { return w.__b64 || String(w); }
      },
      Hex: {
        parse: function(s) { return _wrapWord(_hexToB64(s)); }
      }
    },
    mode: { CBC: 'CBC', ECB: 'ECB' },
    pad: { Pkcs7: 'PKCS5Padding', ZeroPadding: 'ZeroPadding', NoPadding: 'NoPadding' },
    MD5: function(s) {
      var h = globalThis.md5X(typeof s === 'object' && s && s.__b64 ? globalThis.base64Decode(s.__b64) : String(s));
      return { toString: function() { return h; } };
    },
    AES: {
      encrypt: function(data, key, cfg) {
        cfg = cfg || {};
        var mode = cfg.mode || 'CBC';
        var pad = cfg.padding || 'PKCS5Padding';
        var dB64 = (typeof data === 'object' && data && data.__b64) ? data.__b64 : globalThis.base64Encode(String(data));
        var kB64 = (typeof key === 'object' && key && key.__b64) ? key.__b64 : globalThis.base64Encode(String(key));
        var ivB64 = cfg.iv ? ((typeof cfg.iv === 'object' && cfg.iv.__b64) ? cfg.iv.__b64 : globalThis.base64Encode(String(cfg.iv))) : '';
        var outB64 = _checkHost(__drpyHost('aes', 'AES/' + mode + '/' + pad, 'true', dB64, kB64, ivB64));
        return { ciphertext: _wrapWord(outB64), toString: function() { return outB64; } };
      },
      decrypt: function(cipher, key, cfg) {
        cfg = cfg || {};
        var mode = cfg.mode || 'CBC';
        var pad = cfg.padding || 'PKCS5Padding';
        var cB64 = (typeof cipher === 'object' && cipher && cipher.ciphertext)
          ? cipher.ciphertext.__b64
          : ((typeof cipher === 'object' && cipher && cipher.__b64) ? cipher.__b64 : String(cipher));
        var kB64 = (typeof key === 'object' && key && key.__b64) ? key.__b64 : globalThis.base64Encode(String(key));
        var ivB64 = cfg.iv ? ((typeof cfg.iv === 'object' && cfg.iv.__b64) ? cfg.iv.__b64 : globalThis.base64Encode(String(cfg.iv))) : '';
        var outB64 = _checkHost(__drpyHost('aes', 'AES/' + mode + '/' + pad, 'false', cB64, kB64, ivB64));
        return _wrapWord(outB64);
      }
    }
  };

  globalThis._rawRequest = function(url, options) {
    var fullUrl = globalThis.urljoin(globalThis.HOST, url);
    var opts = Object.assign({}, options || {});
    if (globalThis.__drpyRule && globalThis.__drpyRule.headers) {
      opts.headers = Object.assign({}, globalThis.__drpyRule.headers, opts.headers || {});
    }
    var raw = _checkHost(__drpyHost('request', fullUrl, JSON.stringify(opts)));
    return JSON.parse(raw);
  };

  globalThis.request = function(url, options) {
    return globalThis._rawRequest(url, options).body || '';
  };
  globalThis.fetch = globalThis.request;
  globalThis.post = function(url, options) {
    var opts = Object.assign({}, options || {}, { method: 'POST' });
    return globalThis.request(url, opts);
  };
  globalThis.req = function(url, options) {
    return Promise.resolve(globalThis._rawRequest(url, options));
  };

  globalThis.pdfa = function(html, rule) {
    var raw = _checkHost(__drpyHost('pdfa', String(html || ''), String(rule || '')));
    return raw ? JSON.parse(raw) : [];
  };
  globalThis.pdfh = function(html, rule) {
    return _checkHost(__drpyHost('pdfh', String(html || ''), String(rule || ''), ''));
  };
  globalThis.pd = function(html, rule, baseUrl) {
    var b = baseUrl || globalThis.MY_URL || globalThis.HOST || '';
    return _checkHost(__drpyHost('pdfh', String(html || ''), String(rule || ''), String(b)));
  };
  globalThis.jsp = { pdfa: globalThis.pdfa, pdfh: globalThis.pdfh, pd: globalThis.pd };

  globalThis._sniffVideo = function(html, baseUrl) {
    return _checkHost(__drpyHost('sniffVideo', String(html || ''), String(baseUrl || '')));
  };
})();
''';

  static const String _drpyDispatchJs = r'''
(function() {
  var req = JSON.parse(__drpyReqJson);
  var op = req.op;
  var params = req.params || {};
  var ext = req.ext || '';

  function _normalizeResult(val) {
    if (typeof val === 'string') {
      try { return JSON.parse(val); } catch (_) { return val; }
    }
    return val;
  }

  function _getByJsonPath(obj, path) {
    if (!obj || !path) return '';
    var parts = String(path).split('.');
    var cur = obj;
    for (var i = 0; i < parts.length; i++) {
      if (cur == null) return '';
      cur = cur[parts[i]];
    }
    return cur == null ? '' : cur;
  }

  function _runJsBlock(code, ctx) {
    var clean = String(code || '').replace(/^js:/i, '');
    var fn = new Function(
      'HOST', 'MY_URL', 'KEY', 'MY_PAGE', 'input', 'html', 'VODS', 'VOD', 'flag', 'rule',
      clean + '\n;return { VODS: VODS, VOD: VOD, input: input };'
    );
    var ret = fn(
      ctx.HOST, ctx.MY_URL, ctx.KEY, ctx.MY_PAGE,
      ctx.input, ctx.html, ctx.VODS, ctx.VOD, ctx.flag, ctx.rule
    );
    return ret;
  }

  function _parseListWithRule(html, listRule, baseUrl, ruleObj) {
    if (!listRule || !html) return [];
    if (typeof listRule === 'string' && listRule.trim().toLowerCase().indexOf('js:') === 0) {
      var ctx = {
        HOST: globalThis.HOST,
        MY_URL: baseUrl,
        KEY: globalThis.KEY,
        MY_PAGE: globalThis.MY_PAGE,
        input: html,
        html: html,
        VODS: [],
        VOD: {},
        flag: '',
        rule: ruleObj
      };
      var res = _runJsBlock(listRule, ctx);
      return Array.isArray(res.VODS) ? res.VODS : [];
    }
    if (typeof listRule === 'string' && listRule.trim().toLowerCase().indexOf('json:') === 0) {
      var spec = listRule.trim().slice(5).split(';');
      var parsed = _normalizeResult(html);
      var arr = spec[0] ? _getByJsonPath(parsed, spec[0]) : parsed;
      if (!Array.isArray(arr)) return [];
      return arr.map(function(item) {
        var title = spec[1] ? String(_getByJsonPath(item, spec[1]) || '') : String(item.vod_name || item.title || '');
        var pic = spec[2] ? String(_getByJsonPath(item, spec[2]) || '') : String(item.vod_pic || item.pic || '');
        var desc = spec[3] ? String(_getByJsonPath(item, spec[3]) || '') : String(item.vod_remarks || item.desc || '');
        var id = spec[4] ? String(_getByJsonPath(item, spec[4]) || '') : String(item.vod_id || item.id || '');
        return {
          vod_id: id,
          vod_name: title,
          vod_pic: pic ? urljoin(baseUrl, pic) : '',
          vod_remarks: desc
        };
      }).filter(function(v) { return v.vod_id && v.vod_name; });
    }

    var parts = String(listRule).split(';').map(function(s) { return s.trim(); });
    if (parts.length < 2) return [];
    var listSel = parts[0];
    var titleSel = parts[1];
    var picSel = parts[2] || '';
    var descSel = parts[3] || '';
    var linkSel = parts[4] || '';
    var nodes = pdfa(html, listSel);
    var out = [];
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i];
      var title = pdfh(n, titleSel);
      var link = linkSel ? pd(n, linkSel, baseUrl) : '';
      if (!title || !link) continue;
      var pic = picSel ? pd(n, picSel, baseUrl) : '';
      var desc = descSel ? pdfh(n, descSel) : '';
      out.push({
        vod_id: link,
        vod_name: title,
        vod_pic: pic,
        vod_remarks: desc
      });
    }
    return out;
  }

  function _execDeclarativeRule(ruleObj) {
    if (ruleObj.host) {
      globalThis.HOST = String(ruleObj.host).replace(/\/+$/, '');
    }

    if (op === 'explore') {
      var page = Number(params.page || 1);
      globalThis.MY_PAGE = page;
      var recRule = ruleObj['推荐'];
      if (recRule === '*') recRule = ruleObj['一级'];
      if (page === 1 && recRule) {
        var homeUrl = urljoin(globalThis.HOST, ruleObj.homeUrl || '/');
        globalThis.MY_URL = homeUrl;
        var homeHtml = request(homeUrl);
        var items = _parseListWithRule(homeHtml, recRule, homeUrl, ruleObj);
        if (items.length > 0) return { list: items };
      }

      var firstRule = ruleObj['一级'];
      var urlTpl = ruleObj.url || '';
      if (firstRule && urlTpl) {
        var firstCid = '';
        if (ruleObj.class_url) {
          firstCid = String(ruleObj.class_url).split('&')[0].trim();
        }
        var catUrl = urljoin(
          globalThis.HOST,
          urlTpl.replace(/fyclass/g, firstCid).replace(/fypage/g, String(page))
        );
        globalThis.MY_URL = catUrl;
        var catHtml = request(catUrl);
        return { list: _parseListWithRule(catHtml, firstRule, catUrl, ruleObj) };
      }
      return { list: [] };
    }

    if (op === 'search') {
      var keyword = String(params.keyword || '');
      var sPage = Number(params.page || 1);
      globalThis.KEY = keyword;
      globalThis.MY_PAGE = sPage;
      var sTpl = String(ruleObj.searchUrl || '');
      if (!sTpl) return { list: [] };

      var isPost = false;
      var postBody = '';
      var segs = sTpl.split(';');
      var rawPath = segs[0];
      if (segs.length >= 2 && segs[1].trim().toLowerCase() === 'post') {
        isPost = true;
        postBody = (segs[2] || '').replace(/\*\*/g, encodeURIComponent(keyword)).replace(/fypage/g, String(sPage));
      }
      var sUrl = urljoin(
        globalThis.HOST,
        rawPath.replace(/\*\*/g, encodeURIComponent(keyword)).replace(/fypage/g, String(sPage))
      );
      globalThis.MY_URL = sUrl;
      var sHtml = isPost ? post(sUrl, { body: postBody }) : request(sUrl);
      var sRule = ruleObj['搜索'];
      if (!sRule || sRule === '*') sRule = ruleObj['一级'] || ruleObj['推荐'];
      return { list: _parseListWithRule(sHtml, sRule, sUrl, ruleObj) };
    }

    if (op === 'detail') {
      var vid = String(params.id || '');
      var dUrl = vid;
      if (ruleObj.detailUrl && !/^https?:\/\//i.test(vid)) {
        dUrl = urljoin(globalThis.HOST, String(ruleObj.detailUrl).replace(/fyid/g, vid));
      } else {
        dUrl = urljoin(globalThis.HOST, vid);
      }
      globalThis.MY_URL = dUrl;

      var dRule = ruleObj['二级'];
      if (dRule === '*') {
        return {
          vod_id: vid,
          vod_name: String(params.title || 'Video'),
          vod_play_from: 'Default',
          vod_play_url: 'Play$' + dUrl
        };
      }

      var dHtml = request(dUrl);
      if (typeof dRule === 'string' && dRule.trim().toLowerCase().indexOf('js:') === 0) {
        var dCtx = {
          HOST: globalThis.HOST,
          MY_URL: dUrl,
          KEY: '',
          MY_PAGE: 1,
          input: dHtml,
          html: dHtml,
          VODS: [],
          VOD: { vod_id: vid, vod_name: String(params.title || '') },
          flag: '',
          rule: ruleObj
        };
        var dRes = _runJsBlock(dRule, dCtx);
        return dRes.VOD || {};
      }

      if (dRule && typeof dRule === 'object') {
        var titleSpec = String(dRule.title || '').split(';');
        var vodName = titleSpec[0] ? pdfh(dHtml, titleSpec[0]) : String(params.title || '');
        var typeName = titleSpec[1] ? pdfh(dHtml, titleSpec[1]) : '';
        var vodPic = dRule.img ? pd(dHtml, dRule.img, dUrl) : '';
        var vodContent = dRule.content ? pdfh(dHtml, dRule.content) : '';
        var descSpec = String(dRule.desc || '').split(';');
        var vodActor = descSpec[3] ? pdfh(dHtml, descSpec[3]) : (descSpec[0] ? pdfh(dHtml, descSpec[0]) : '');

        var tabs = [];
        if (dRule.tabs) {
          var tabNodes = pdfa(dHtml, dRule.tabs);
          for (var t = 0; t < tabNodes.length; t++) {
            tabs.push(pdfh(tabNodes[t], 'Text') || ('Route ' + (t + 1)));
          }
        }
        var listsSpec = String(dRule.lists || '');
        var playUrls = [];
        var listTextSel = dRule.list_text || 'a&&Text';
        var listUrlSel = dRule.list_url || 'a&&href';
        if (listsSpec) {
          if (listsSpec.indexOf('#id') >= 0) {
            var count = Math.max(tabs.length, 1);
            for (var r = 0; r < count; r++) {
              var resolvedSel = listsSpec.replace(/#id/g, String(r));
              var epNodes = pdfa(dHtml, resolvedSel);
              var epPairs = [];
              for (var e = 0; e < epNodes.length; e++) {
                var epName = pdfh(epNodes[e], listTextSel) || ('Episode ' + (e + 1));
                var epHref = pd(epNodes[e], listUrlSel, dUrl);
                if (epHref) epPairs.push(epName + '$' + epHref);
              }
              if (epPairs.length > 0) playUrls.push(epPairs.join('#'));
            }
          } else {
            var epNodes2 = pdfa(dHtml, listsSpec);
            var epPairs2 = [];
            for (var e2 = 0; e2 < epNodes2.length; e2++) {
              var epName2 = pdfh(epNodes2[e2], listTextSel) || ('Episode ' + (e2 + 1));
              var epHref2 = pd(epNodes2[e2], listUrlSel, dUrl);
              if (epHref2) epPairs2.push(epName2 + '$' + epHref2);
            }
            if (epPairs2.length > 0) playUrls.push(epPairs2.join('#'));
          }
        }
        if (tabs.length < playUrls.length) {
          for (var k = tabs.length; k < playUrls.length; k++) {
            tabs.push('Route ' + (k + 1));
          }
        }
        return {
          vod_id: vid,
          vod_name: vodName || String(params.title || ''),
          vod_pic: vodPic,
          vod_actor: vodActor,
          vod_content: vodContent,
          type_name: typeName,
          vod_play_from: tabs.slice(0, playUrls.length).join('$$$'),
          vod_play_url: playUrls.join('$$$')
        };
      }
      return {};
    }

    if (op === 'play') {
      var playUrl = String(params.id || '');
      var flag = String(params.flag || '');
      globalThis.MY_URL = playUrl;

      var resultObj = { url: playUrl, header: ruleObj.headers || {} };
      if (ruleObj.lazy) {
        if (typeof ruleObj.lazy === 'function') {
          var fnOut = ruleObj.lazy(playUrl, flag);
          if (typeof fnOut === 'string') resultObj.url = fnOut;
          else if (fnOut && typeof fnOut === 'object') resultObj = Object.assign(resultObj, fnOut);
        } else if (typeof ruleObj.lazy === 'string') {
          var lCtx = {
            HOST: globalThis.HOST,
            MY_URL: playUrl,
            KEY: '',
            MY_PAGE: 1,
            input: playUrl,
            html: '',
            VODS: [],
            VOD: {},
            flag: flag,
            rule: ruleObj
          };
          var lRes = _runJsBlock(ruleObj.lazy, lCtx);
          if (typeof lRes.input === 'string' && lRes.input) {
            resultObj.url = lRes.input;
          } else if (lRes.input && typeof lRes.input === 'object') {
            resultObj = Object.assign(resultObj, lRes.input);
          }
        }
      }

      var candidate = String(resultObj.url || '');
      var low = candidate.toLowerCase();
      var isDirect = low.indexOf('.m3u8') >= 0 || low.indexOf('.mp4') >= 0 ||
          low.indexOf('.flv') >= 0 || low.indexOf('.mkv') >= 0 || low.indexOf('.webm') >= 0;
      if (!isDirect && /^https?:\/\//i.test(candidate)) {
        try {
          var pageHtml = request(candidate);
          if (pageHtml.trim().indexOf('#EXTM3U') === 0) {
            resultObj.url = candidate;
          } else {
            var sniffed = _sniffVideo(pageHtml, candidate);
            if (sniffed) {
              resultObj.url = sniffed;
              resultObj.header = Object.assign({ Referer: candidate }, resultObj.header || {});
            }
          }
        } catch (_) {}
      }
      return resultObj;
    }

    return null;
  }

  async function _execSpider(spider) {
    if (typeof spider.init === 'function') {
      await spider.init(ext);
    }
    if (op === 'explore') {
      var page = Number(params.page || 1);
      if (page === 1 && typeof spider.homeVod === 'function') {
        var hv = _normalizeResult(await spider.homeVod());
        if (hv && Array.isArray(hv.list) && hv.list.length > 0) return hv;
      }
      if (typeof spider.home === 'function') {
        var h = _normalizeResult(await spider.home(true));
        if (h && Array.isArray(h.list) && h.list.length > 0 && page === 1) return h;
        var classes = h && Array.isArray(h.class) ? h.class : [];
        if (classes.length > 0 && typeof spider.category === 'function') {
          var tid = String(classes[0].type_id || classes[0].id || '');
          if (tid) {
            return _normalizeResult(await spider.category(tid, String(page), false, {}));
          }
        }
      }
      return { list: [] };
    }
    if (op === 'search') {
      if (typeof spider.search !== 'function') return { list: [] };
      return _normalizeResult(
        await spider.search(String(params.keyword || ''), false, String(params.page || 1))
      );
    }
    if (op === 'detail') {
      if (typeof spider.detail !== 'function') return {};
      return _normalizeResult(await spider.detail(String(params.id || '')));
    }
    if (op === 'play') {
      if (typeof spider.play !== 'function') return { url: String(params.id || '') };
      return _normalizeResult(
        await spider.play(String(params.flag || ''), String(params.id || ''), [])
      );
    }
    return null;
  }

  async function _run() {
    var spider = globalThis.__JS_SPIDER__ ||
        globalThis.__drpyExport ||
        (globalThis.module && globalThis.module.exports &&
          (typeof globalThis.module.exports.detail === 'function' ||
           typeof globalThis.module.exports.homeVod === 'function' ||
           typeof globalThis.module.exports.home === 'function')
          ? globalThis.module.exports
          : null);

    var out;
    if (spider && (typeof spider.detail === 'function' || typeof spider.play === 'function')) {
      out = await _execSpider(spider);
    } else if (globalThis.__drpyRule && typeof globalThis.__drpyRule === 'object') {
      out = _execDeclarativeRule(globalThis.__drpyRule);
    } else {
      throw new Error('Script does not export a TVBox `var rule = {...}` or spider object');
    }

    globalThis.__drpyResultJson = JSON.stringify(out == null ? {} : out);
    globalThis.__drpyDone = true;
  }

  _run().catch(function(err) {
    globalThis.__drpyError = (err && err.message) ? String(err.message) : String(err);
    globalThis.__drpyDone = true;
  });
})();
''';
}

class _DrpyInvokePayload {
  const _DrpyInvokePayload({
    required this.scriptCode,
    required this.op,
    required this.paramsJson,
    required this.ext,
    required this.sourceBaseUrl,
    required this.sourceHeaders,
    required this.httpProxy,
    required this.followSystemProxy,
    required this.allowNetwork,
    required this.allowLoopbackForTest,
    required this.timeoutMs,
  });

  final String scriptCode;
  final String op;
  final String paramsJson;
  final String ext;
  final String sourceBaseUrl;
  final Map<String, String> sourceHeaders;
  final String? httpProxy;
  final bool followSystemProxy;
  final bool allowNetwork;
  final bool allowLoopbackForTest;
  final int timeoutMs;
}
