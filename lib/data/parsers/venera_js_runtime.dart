import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:qjs/qjs.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../datasources/remote/sync_winhttp_client.dart';
import 'online_js_crypto.dart';

/// Isolated QuickJS-ng runtime adapter for **Venera `.js` ComicSource** scripts.
///
/// Runs inside a background worker Isolate with strict memory & deadline caps
/// and SSRF-protected synchronous WinHTTP networking, exposing Venera's core
/// `ComicSource`, `Network`, `HtmlDocument`/`HtmlElement`, `Convert`, `Comic`,
/// `ComicDetails`, `ImageLoadingConfig`, `Cookie`, and `UI` API surface.
abstract final class VeneraJsRuntime {
  static Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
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
    return _mapComicList(source, res);
  }

  static Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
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
    return _mapComicList(source, res);
  }

  static Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
    bool useBackgroundIsolate = true,
  }) async {
    final comicId = _extractVeneraComicId(item.detailUrl);
    final res = await _invoke(
      source: source,
      op: 'loadInfo',
      params: {'comicId': comicId},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    if (res is! Map) {
      throw StateError('Venera loadInfo returned empty detail');
    }
    final map = Map<String, dynamic>.from(res);
    final title = (map['title']?.toString().trim().isNotEmpty ?? false)
        ? map['title'].toString().trim()
        : item.title;
    final cover = (map['cover']?.toString().trim().isNotEmpty ?? false)
        ? map['cover'].toString().trim()
        : item.coverUrl;
    final summary = (map['description']?.toString().trim().isNotEmpty ?? false)
        ? map['description'].toString().trim()
        : item.summary;

    String? author = item.author;
    final tags = map['tags'];
    if (tags is Map) {
      for (final key in const ['Author', 'author', '作者', 'Artist', 'artist']) {
        final v = tags[key];
        if (v is List && v.isNotEmpty) {
          author = v.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).join(', ');
          break;
        }
      }
    }

    final chapters = <OnlineChapter>[];
    final rawChapters = map['chapters'];
    if (rawChapters is Map) {
      // Support both flat `{ epId: epTitle }` and grouped `{ group: { epId: epTitle } }`.
      rawChapters.forEach((k, v) {
        if (v is Map) {
          final groupPrefix = rawChapters.length > 1 ? '[$k] ' : '';
          v.forEach((epId, epTitle) {
            final epIdStr = epId.toString();
            final titleStr = epTitle?.toString().trim() ?? epIdStr;
            chapters.add(
              OnlineChapter(
                index: chapters.length,
                title: '$groupPrefix$titleStr',
                url: _encodeVeneraEpisodeRef(comicId, epIdStr),
              ),
            );
          });
        } else {
          final epIdStr = k.toString();
          final titleStr = v?.toString().trim() ?? epIdStr;
          chapters.add(
            OnlineChapter(
              index: chapters.length,
              title: titleStr,
              url: _encodeVeneraEpisodeRef(comicId, epIdStr),
            ),
          );
        }
      });
    } else if (rawChapters is List) {
      for (var i = 0; i < rawChapters.length; i++) {
        final e = rawChapters[i];
        if (e is Map) {
          final epId = (e['id'] ?? '$i').toString();
          final epTitle = (e['title'] ?? e['name'] ?? 'Chapter ${i + 1}').toString();
          chapters.add(
            OnlineChapter(
              index: chapters.length,
              title: epTitle,
              url: _encodeVeneraEpisodeRef(comicId, epId),
            ),
          );
        }
      }
    }

    return OnlineWorkDetail(
      source: source,
      title: title,
      detailUrl: item.detailUrl,
      chapters: chapters,
      author: author,
      coverUrl: cover,
      summary: summary,
      category: item.category,
    );
  }

  static Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 15),
    bool useBackgroundIsolate = true,
  }) async {
    final ref = _decodeVeneraEpisodeRef(chapter.url);
    final res = await _invoke(
      source: source,
      op: 'loadEp',
      params: {'comicId': ref.comicId, 'epId': ref.epId},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    if (res is! Map) {
      return OnlineComicChapterPages(title: chapter.title, imageUrls: const []);
    }
    final map = Map<String, dynamic>.from(res);
    final rawImages = map['images'];
    final urls = <String>[];
    final headers = <String, String>{...source.headers};
    if (map['headers'] is Map) {
      (map['headers'] as Map).forEach((k, v) {
        if (k is String && v != null && k.trim().isNotEmpty) {
          headers[k.trim()] = v.toString();
        }
      });
    }
    if (rawImages is List) {
      for (final entry in rawImages) {
        if (entry is String && entry.trim().isNotEmpty) {
          urls.add(entry.trim());
        } else if (entry is Map) {
          final u = entry['url']?.toString().trim() ?? '';
          if (u.isNotEmpty) urls.add(u);
          if (entry['headers'] is Map) {
            (entry['headers'] as Map).forEach((k, v) {
              if (k is String && v != null && k.trim().isNotEmpty) {
                headers[k.trim()] = v.toString();
              }
            });
          }
        }
      }
    }
    return OnlineComicChapterPages(
      title: chapter.title,
      imageUrls: urls,
      headers: headers,
    );
  }

  static String _encodeVeneraComicRef(String comicId) =>
      'venera-comic://${Uri.encodeComponent(comicId)}';

  static String _extractVeneraComicId(String detailUrl) {
    const prefix = 'venera-comic://';
    if (detailUrl.startsWith(prefix)) {
      return Uri.decodeComponent(detailUrl.substring(prefix.length));
    }
    return detailUrl;
  }

  static String _encodeVeneraEpisodeRef(String comicId, String epId) =>
      'venera-ep://${Uri.encodeComponent(comicId)}/${Uri.encodeComponent(epId)}';

  static ({String comicId, String epId}) _decodeVeneraEpisodeRef(String url) {
    const prefix = 'venera-ep://';
    if (url.startsWith(prefix)) {
      final rest = url.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash >= 0) {
        return (
          comicId: Uri.decodeComponent(rest.substring(0, slash)),
          epId: Uri.decodeComponent(rest.substring(slash + 1)),
        );
      }
    }
    return (comicId: '', epId: url);
  }

  static List<OnlineSearchResult> _mapComicList(
    OnlineRuleSource source,
    dynamic raw,
  ) {
    if (raw is! List) return const [];
    final out = <OnlineSearchResult>[];
    final seen = <String>{};
    for (final e in raw) {
      if (e is! Map) continue;
      final id = (e['id'] ?? '').toString().trim();
      final title = (e['title'] ?? e['name'] ?? '').toString().trim();
      if (id.isEmpty || title.isEmpty) continue;
      if (!seen.add(id)) continue;
      final cover = (e['cover'] ?? '').toString().trim();
      final subTitle = (e['subTitle'] ?? '').toString().trim();
      final desc = (e['description'] ?? '').toString().trim();
      out.add(
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: MediaType.comic,
          title: title,
          detailUrl: _encodeVeneraComicRef(id),
          author: subTitle.isEmpty ? null : subTitle,
          coverUrl: cover.isEmpty ? null : cover,
          summary: desc.isEmpty ? null : desc,
        ),
      );
    }
    return out;
  }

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
      throw StateError('Venera scriptCode is empty');
    }
    final payload = _VeneraInvokePayload(
      scriptCode: script,
      op: op,
      paramsJson: jsonEncode(params),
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

  static String _invokeSync(_VeneraInvokePayload payload) {
    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: true,
        memoryLimit: 64 * 1024 * 1024,
        maxStackSize: 1024 * 1024,
      ),
    );

    final domDocs = <int, dom.Document>{};
    final domElements = <int, dom.Element>{};
    var nextDomId = 1;
    var networkCount = 0;

    int registerEl(dom.Element el) {
      final id = nextDomId++;
      domElements[id] = el;
      return id;
    }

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
              case 'network':
                if (!payload.allowNetwork) {
                  throw StateError('JS network access is disabled in Settings');
                }
                if (++networkCount > 24) {
                  throw StateError('Venera script exceeded max network requests');
                }
                final method = arg(1, 'GET').toUpperCase();
                final url = arg(2);
                final headersRaw = arg(3);
                final bodyStr = arg(4);
                final mergedHeaders = <String, String>{...payload.sourceHeaders};
                if (headersRaw.trim().startsWith('{')) {
                  final parsed = jsonDecode(headersRaw);
                  if (parsed is Map) {
                    parsed.forEach((k, v) {
                      if (k is String && v != null) {
                        mergedHeaders[k] = v.toString();
                      }
                    });
                  }
                }
                final resp = SyncWinHttpClient.fetchTextSync(
                  url: url,
                  method: method,
                  body: bodyStr.isEmpty ? null : bodyStr,
                  headers: mergedHeaders,
                  manualProxy: payload.httpProxy,
                  followSystemProxy: payload.followSystemProxy,
                  allowLoopbackForTest: payload.allowLoopbackForTest,
                );
                return JSValue.string(
                  rt,
                  jsonEncode({
                    'status': resp.statusCode,
                    'body': resp.body,
                    'headers': <String, String>{},
                  }),
                );

              case 'domParse':
                final doc = html_parser.parse(arg(1));
                final id = nextDomId++;
                domDocs[id] = doc;
                return JSValue.string(rt, '$id');

              case 'domQuery':
                final id = int.tryParse(arg(1)) ?? 0;
                final sel = arg(2);
                final single = arg(3) == 'true';
                final doc = domDocs[id];
                final el = domElements[id];
                if (single) {
                  final hit = doc != null
                      ? doc.querySelector(sel)
                      : el?.querySelector(sel);
                  return JSValue.string(
                    rt,
                    hit == null ? '' : '${registerEl(hit)}',
                  );
                }
                final hits = doc != null
                    ? doc.querySelectorAll(sel)
                    : (el?.querySelectorAll(sel) ?? const <dom.Element>[]);
                return JSValue.string(
                  rt,
                  jsonEncode([for (final h in hits) registerEl(h)]),
                );

              case 'domGetById':
                final id = int.tryParse(arg(1)) ?? 0;
                final targetId = arg(2);
                final doc = domDocs[id];
                final hit = doc?.getElementById(targetId);
                return JSValue.string(
                  rt,
                  hit == null ? '' : '${registerEl(hit)}',
                );

              case 'domProp':
                final id = int.tryParse(arg(1)) ?? 0;
                final prop = arg(2);
                final el = domElements[id];
                if (el == null) return JSValue.string(rt, '');
                return switch (prop) {
                  'text' => JSValue.string(rt, el.text),
                  'innerHTML' => JSValue.string(rt, el.innerHtml),
                  'outerHTML' => JSValue.string(rt, el.outerHtml),
                  'localName' => JSValue.string(rt, el.localName ?? ''),
                  'classNames' => JSValue.string(rt, jsonEncode(el.classes.toList())),
                  'attributes' => JSValue.string(
                      rt,
                      jsonEncode({
                        for (final e in el.attributes.entries)
                          e.key.toString(): e.value,
                      }),
                    ),
                  'children' => JSValue.string(
                      rt,
                      jsonEncode([for (final c in el.children) registerEl(c)]),
                    ),
                  'parent' => JSValue.string(
                      rt,
                      el.parent == null ? '' : '${registerEl(el.parent!)}',
                    ),
                  'previousElementSibling' => JSValue.string(
                      rt,
                      el.previousElementSibling == null
                          ? ''
                          : '${registerEl(el.previousElementSibling!)}',
                    ),
                  'nextElementSibling' => JSValue.string(
                      rt,
                      el.nextElementSibling == null
                          ? ''
                          : '${registerEl(el.nextElementSibling!)}',
                    ),
                  _ => JSValue.string(rt, ''),
                };

              case 'b64Encode':
                final bytes = _decodeByteListJson(arg(1));
                return JSValue.string(rt, base64Encode(bytes));

              case 'b64Decode':
                final rawB64 = arg(1).replaceAll(RegExp(r'\s+'), '');
                final pad = (4 - rawB64.length % 4) % 4;
                final bytes = base64Decode(rawB64 + ('=' * pad));
                return JSValue.string(rt, jsonEncode(bytes));

              case 'utf8Encode':
                return JSValue.string(rt, jsonEncode(utf8.encode(arg(1))));

              case 'utf8Decode':
                return JSValue.string(
                  rt,
                  utf8.decode(_decodeByteListJson(arg(1)), allowMalformed: true),
                );

              case 'digest':
                final algo = arg(1).trim().toLowerCase();
                final text = utf8.decode(
                  _decodeByteListJson(arg(2)),
                  allowMalformed: true,
                );
                final hex = switch (algo) {
                  'md5' => OnlineJsCrypto.md5Hex(text),
                  'sha1' || 'sha-1' => OnlineJsCrypto.sha1Hex(text),
                  'sha512' || 'sha-512' => OnlineJsCrypto.sha512Hex(text),
                  _ => OnlineJsCrypto.sha256Hex(text),
                };
                return JSValue.string(rt, hex);

              case 'hmacHex':
                final algo = arg(1);
                final keyBytes = _decodeByteListJson(arg(2));
                final dataBytes = _decodeByteListJson(arg(3));
                final hex = OnlineJsCrypto.hmacHex(
                  algo,
                  utf8.decode(keyBytes, allowMalformed: true),
                  utf8.decode(dataBytes, allowMalformed: true),
                );
                return JSValue.string(rt, hex);

              case 'aes':
                final mode = arg(1); // ECB / CBC
                final dir = arg(2); // encrypt / decrypt
                final dataBytes = _decodeByteListJson(arg(3));
                final keyBytes = _decodeByteListJson(arg(4));
                final ivBytes = _decodeByteListJson(arg(5));
                final out = OnlineJsCrypto.symmetricTransform(
                  transformation: 'AES/$mode/PKCS5Padding',
                  encrypt: dir == 'encrypt',
                  data: dataBytes,
                  key: keyBytes,
                  iv: ivBytes.isEmpty ? null : ivBytes,
                );
                return JSValue.string(rt, jsonEncode(out));

              default:
                return JSValue.string(rt, '');
            }
          } catch (e) {
            return JSValue.string(rt, '__VN_HOST_ERR__:$e');
          }
        },
      );

      rt.global['__vnHost'] = hostFn.asValue;
      rt.global['__vnReqJson'] = JSValue.string(
        rt,
        jsonEncode({'op': payload.op, 'params': jsonDecode(payload.paramsJson)}),
      );
      rt.setDeadline(Duration(milliseconds: payload.timeoutMs));

      // 1. Inject Venera runtime shim.
      rt.evaluateJavascript(_veneraBootstrapJs, sourceUrl: 'venera_bootstrap.js');

      // 2. Transform and evaluate the Venera `.js` script to instantiate ComicSource.
      final preparedScript = _prepareVeneraUserScript(payload.scriptCode);
      rt.evaluateJavascript(preparedScript, sourceUrl: 'venera_source.js');

      // 3. Dispatch the requested async operation and pump QuickJS microtasks.
      rt.evaluateJavascript(_veneraDispatchJs, sourceUrl: 'venera_dispatch.js');
      for (var step = 0; step < 512; step++) {
        final doneVal = rt.global['__vnDone'];
        if (doneVal.isBoolean && doneVal.asBoolean) break;
        final progressed = rt.drainMicrotasks(maxMicrotasksHint: 64);
        if (!progressed) break;
      }

      rt.clearDeadline();

      final errVal = rt.global['__vnError'];
      if (!errVal.isNull && !errVal.isUndefined) {
        final errStr = _jsStr(rt, errVal);
        if (errStr.isNotEmpty) {
          throw StateError('Venera JS error: $errStr');
        }
      }

      final resVal = rt.global['__vnResultJson'];
      if (resVal.isNull || resVal.isUndefined) return '';
      return _jsStr(rt, resVal);
    } on JSException catch (e) {
      throw StateError('Venera JS error: $e');
    } on JSNativeException catch (e) {
      throw StateError('Venera JS native error: $e');
    } finally {
      domDocs.clear();
      domElements.clear();
      rt.release();
    }
  }

  static String _prepareVeneraUserScript(String rawScript) {
    // Strip `export default` if present so script runs smoothly in global eval.
    var code = rawScript.replaceFirst(
      RegExp(r'\bexport\s+default\s+'),
      '',
    );
    final m = RegExp(
      r'\bclass\s+([A-Za-z_$][A-Za-z0-9_$]*)\s+extends\s+ComicSource\b',
    ).firstMatch(code);
    if (m == null) {
      throw StateError('Script does not declare `class ... extends ComicSource`');
    }
    final className = m.group(1)!;
    return '$code\n;globalThis.__vnSource = new $className();\n';
  }

  static Uint8List _decodeByteListJson(String raw) {
    if (raw.trim().isEmpty) return Uint8List(0);
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return Uint8List.fromList([
        for (final n in decoded) (n as num).toInt() & 0xFF,
      ]);
    }
    return Uint8List(0);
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

  static const String _veneraBootstrapJs = r'''
(function() {
  function __host(op) {
    var args = Array.prototype.slice.call(arguments);
    var r = __vnHost.apply(null, args);
    if (typeof r === 'string' && r.indexOf('__VN_HOST_ERR__:') === 0) {
      throw new Error(r.substring('__VN_HOST_ERR__:'.length));
    }
    return r;
  }

  function __toByteArray(v) {
    if (v instanceof Uint8Array) return Array.from(v);
    if (Array.isArray(v)) return v;
    if (typeof v === 'string') return JSON.parse(__host('utf8Encode', v));
    return [];
  }

  globalThis.APP = { version: '1.4.0', locale: 'zh_CN', platform: 'windows' };
  globalThis.UI = {
    showMessage: function() {},
    showLoading: function() { return 0; },
    dismissLoading: function() {},
    showDialog: function() { return Promise.resolve(); }
  };
  globalThis.console = {
    log: function() {},
    warn: function() {},
    error: function() {}
  };
  globalThis.createUuid = function() {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function(c) {
      var r = Math.random() * 16 | 0;
      var v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  };
  globalThis.randomInt = function(min, max) {
    return Math.floor(Math.random() * (max - min + 1)) + min;
  };
  globalThis.atob = function(s) {
    var arr = JSON.parse(__host('b64Decode', String(s || '')));
    var out = '';
    for (var i = 0; i < arr.length; i++) out += String.fromCharCode(arr[i]);
    return out;
  };
  globalThis.btoa = function(s) {
    var str = String(s || '');
    var arr = [];
    for (var i = 0; i < str.length; i++) arr.push(str.charCodeAt(i) & 0xff);
    return __host('b64Encode', JSON.stringify(arr));
  };

  // Cookie & memory store
  var __cookies = {};
  globalThis.Cookie = function(obj) {
    Object.assign(this, obj || {});
  };

  function __cookieHeaderFor(url) {
    var parts = [];
    for (var k in __cookies) {
      if (Object.prototype.hasOwnProperty.call(__cookies, k)) {
        parts.push(k + '=' + __cookies[k]);
      }
    }
    return parts.join('; ');
  }

  globalThis.Network = {
    sendRequest: function(method, url, headers, data) {
      var h = Object.assign({}, headers || {});
      var ck = __cookieHeaderFor(url);
      if (ck && !h.Cookie && !h.cookie) h.Cookie = ck;
      var body = '';
      if (data !== undefined && data !== null) {
        body = typeof data === 'string' ? data : JSON.stringify(data);
      }
      var res = JSON.parse(__host('network', String(method || 'GET'), String(url || ''), JSON.stringify(h), body));
      return Promise.resolve({
        status: res.status || 200,
        headers: res.headers || {},
        body: res.body || ''
      });
    },
    get: function(url, headers) { return globalThis.Network.sendRequest('GET', url, headers, null); },
    post: function(url, headers, data) { return globalThis.Network.sendRequest('POST', url, headers, data); },
    put: function(url, headers, data) { return globalThis.Network.sendRequest('PUT', url, headers, data); },
    patch: function(url, headers, data) { return globalThis.Network.sendRequest('PATCH', url, headers, data); },
    delete: function(url, headers) { return globalThis.Network.sendRequest('DELETE', url, headers, null); },
    getCookies: function(url) {
      var list = [];
      for (var k in __cookies) {
        if (Object.prototype.hasOwnProperty.call(__cookies, k)) {
          list.push(new Cookie({ name: k, value: __cookies[k] }));
        }
      }
      return Promise.resolve(list);
    },
    setCookies: function(url, cookies) {
      if (Array.isArray(cookies)) {
        for (var i = 0; i < cookies.length; i++) {
          if (cookies[i] && cookies[i].name) __cookies[cookies[i].name] = cookies[i].value || '';
        }
      }
      return Promise.resolve();
    },
    deleteCookies: function() { __cookies = {}; return Promise.resolve(); }
  };

  // HtmlElement & HtmlDocument backed by Dart `package:html`
  function HtmlElement(id) {
    this.__id = id;
  }
  HtmlElement.prototype.querySelector = function(sel) {
    var hit = __host('domQuery', String(this.__id), String(sel || ''), 'true');
    return hit ? new HtmlElement(Number(hit)) : null;
  };
  HtmlElement.prototype.querySelectorAll = function(sel) {
    var ids = JSON.parse(__host('domQuery', String(this.__id), String(sel || ''), 'false'));
    return ids.map(function(i) { return new HtmlElement(i); });
  };
  Object.defineProperties(HtmlElement.prototype, {
    text: { get: function() { return __host('domProp', String(this.__id), 'text'); } },
    innerHTML: { get: function() { return __host('domProp', String(this.__id), 'innerHTML'); } },
    outerHTML: { get: function() { return __host('domProp', String(this.__id), 'outerHTML'); } },
    localName: { get: function() { return __host('domProp', String(this.__id), 'localName'); } },
    classNames: { get: function() { return JSON.parse(__host('domProp', String(this.__id), 'classNames') || '[]'); } },
    attributes: { get: function() { return JSON.parse(__host('domProp', String(this.__id), 'attributes') || '{}'); } },
    children: { get: function() {
      var ids = JSON.parse(__host('domProp', String(this.__id), 'children') || '[]');
      return ids.map(function(i) { return new HtmlElement(i); });
    } },
    parent: { get: function() {
      var pid = __host('domProp', String(this.__id), 'parent');
      return pid ? new HtmlElement(Number(pid)) : null;
    } },
    previousElementSibling: { get: function() {
      var sid = __host('domProp', String(this.__id), 'previousElementSibling');
      return sid ? new HtmlElement(Number(sid)) : null;
    } },
    nextElementSibling: { get: function() {
      var sid = __host('domProp', String(this.__id), 'nextElementSibling');
      return sid ? new HtmlElement(Number(sid)) : null;
    } }
  });

  function HtmlDocument(html) {
    this.__id = Number(__host('domParse', String(html || '')));
  }
  HtmlDocument.prototype.querySelector = function(sel) {
    var hit = __host('domQuery', String(this.__id), String(sel || ''), 'true');
    return hit ? new HtmlElement(Number(hit)) : null;
  };
  HtmlDocument.prototype.querySelectorAll = function(sel) {
    var ids = JSON.parse(__host('domQuery', String(this.__id), String(sel || ''), 'false'));
    return ids.map(function(i) { return new HtmlElement(i); });
  };
  HtmlDocument.prototype.getElementById = function(id) {
    var hit = __host('domGetById', String(this.__id), String(id || ''));
    return hit ? new HtmlElement(Number(hit)) : null;
  };
  HtmlDocument.prototype.dispose = function() {};
  globalThis.HtmlDocument = HtmlDocument;
  globalThis.HtmlElement = HtmlElement;

  // Convert utility surface
  globalThis.Convert = {
    encodeUtf8: function(str) { return new Uint8Array(JSON.parse(__host('utf8Encode', String(str || '')))); },
    decodeUtf8: function(bytes) { return __host('utf8Decode', JSON.stringify(__toByteArray(bytes))); },
    encodeBase64: function(bytes) { return __host('b64Encode', JSON.stringify(__toByteArray(bytes))); },
    decodeBase64: function(str) { return new Uint8Array(JSON.parse(__host('b64Decode', String(str || '')))); },
    hexEncode: function(bytes) {
      var arr = __toByteArray(bytes);
      return arr.map(function(b) { return (b < 16 ? '0' : '') + b.toString(16); }).join('');
    },
    md5: function(bytes) { return __host('digest', 'MD5', JSON.stringify(__toByteArray(bytes))); },
    sha1: function(bytes) { return __host('digest', 'SHA-1', JSON.stringify(__toByteArray(bytes))); },
    sha256: function(bytes) { return __host('digest', 'SHA-256', JSON.stringify(__toByteArray(bytes))); },
    sha512: function(bytes) { return __host('digest', 'SHA-512', JSON.stringify(__toByteArray(bytes))); },
    hmacString: function(key, value, hash) {
      return __host('hmacHex', String(hash || 'sha256'), JSON.stringify(__toByteArray(key)), JSON.stringify(__toByteArray(value)));
    },
    decryptAesEcb: function(val, key) {
      return new Uint8Array(JSON.parse(__host('aes', 'ECB', 'decrypt', JSON.stringify(__toByteArray(val)), JSON.stringify(__toByteArray(key)), '[]')));
    },
    decryptAesCbc: function(val, key, iv) {
      return new Uint8Array(JSON.parse(__host('aes', 'CBC', 'decrypt', JSON.stringify(__toByteArray(val)), JSON.stringify(__toByteArray(key)), JSON.stringify(__toByteArray(iv)))));
    },
    encryptAesEcb: function(val, key) {
      return new Uint8Array(JSON.parse(__host('aes', 'ECB', 'encrypt', JSON.stringify(__toByteArray(val)), JSON.stringify(__toByteArray(key)), '[]')));
    },
    encryptAesCbc: function(val, key, iv) {
      return new Uint8Array(JSON.parse(__host('aes', 'CBC', 'encrypt', JSON.stringify(__toByteArray(val)), JSON.stringify(__toByteArray(key)), JSON.stringify(__toByteArray(iv)))));
    }
  };

  // Venera domain classes
  globalThis.Comic = class Comic {
    constructor(obj) { Object.assign(this, obj || {}); }
  };
  globalThis.ComicDetails = class ComicDetails {
    constructor(obj) { Object.assign(this, obj || {}); }
  };
  globalThis.ImageLoadingConfig = class ImageLoadingConfig {
    constructor(obj) { Object.assign(this, obj || {}); }
  };

  globalThis.ComicSource = class ComicSource {
    constructor() {
      this.__data = {};
      this.__settings = {};
    }
    get isLogged() { return false; }
    init() {}
    loadSetting(key) {
      if (Object.prototype.hasOwnProperty.call(this.__settings, key)) {
        return this.__settings[key];
      }
      if (this.settings && this.settings[key] && this.settings[key].default !== undefined) {
        return this.settings[key].default;
      }
      return null;
    }
    loadData(key) { return this.__data[key] !== undefined ? this.__data[key] : null; }
    saveData(key, data) { this.__data[key] = data; }
    deleteData(key) { delete this.__data[key]; }
    translate(key) { return key; }
  };
})();
''';

  static const String _veneraDispatchJs = r'''
globalThis.__vnDone = false;
globalThis.__vnResultJson = '';
globalThis.__vnError = null;

(async function() {
  try {
    var req = JSON.parse(__vnReqJson);
    var src = globalThis.__vnSource;
    if (!src) throw new Error('Venera source instance missing');
    if (typeof src.init === 'function') {
      await src.init();
    }

    function normalizeMap(m) {
      if (!m) return {};
      if (m instanceof Map) {
        var obj = {};
        m.forEach(function(v, k) {
          obj[String(k)] = (v instanceof Map) ? normalizeMap(v) : v;
        });
        return obj;
      }
      if (typeof m === 'object') {
        var out = {};
        for (var k in m) {
          if (Object.prototype.hasOwnProperty.call(m, k)) {
            out[k] = (m[k] instanceof Map) ? normalizeMap(m[k]) : m[k];
          }
        }
        return out;
      }
      return {};
    }

    var op = req.op;
    var p = req.params || {};
    var out = null;

    if (op === 'explore') {
      var list = [];
      if (Array.isArray(src.explore) && src.explore.length > 0) {
        var exp = src.explore[0];
        if (exp && typeof exp.load === 'function') {
          var r = await exp.load(p.page || 1);
          if (Array.isArray(r)) {
            // multiPartPage: [{title, comics: [...]}] or plain comic array
            for (var i = 0; i < r.length; i++) {
              if (r[i] && Array.isArray(r[i].comics)) {
                list = list.concat(r[i].comics);
              } else if (r[i] && r[i].id) {
                list.push(r[i]);
              }
            }
          } else if (r && Array.isArray(r.comics)) {
            list = r.comics;
          } else if (r && typeof r === 'object') {
            for (var k in r) {
              if (Array.isArray(r[k])) list = list.concat(r[k]);
            }
          }
        }
      }
      out = list;
    } else if (op === 'search') {
      var sList = [];
      if (src.search && typeof src.search.load === 'function') {
        var sr = await src.search.load(p.keyword || '', [], p.page || 1);
        if (sr && Array.isArray(sr.comics)) sList = sr.comics;
        else if (Array.isArray(sr)) sList = sr;
      } else if (src.search && typeof src.search.loadNext === 'function') {
        var sn = await src.search.loadNext(p.keyword || '', [], null);
        if (sn && Array.isArray(sn.comics)) sList = sn.comics;
      }
      out = sList;
    } else if (op === 'loadInfo') {
      if (!src.comic || typeof src.comic.loadInfo !== 'function') {
        throw new Error('Venera source missing comic.loadInfo');
      }
      var info = await src.comic.loadInfo(p.comicId || '');
      out = {
        title: info.title || '',
        cover: info.cover || '',
        description: info.description || '',
        tags: normalizeMap(info.tags),
        chapters: normalizeMap(info.chapters)
      };
    } else if (op === 'loadEp') {
      if (!src.comic || typeof src.comic.loadEp !== 'function') {
        throw new Error('Venera source missing comic.loadEp');
      }
      var epRes = await src.comic.loadEp(p.comicId || '', p.epId || '');
      var imgs = (epRes && Array.isArray(epRes.images)) ? epRes.images : (Array.isArray(epRes) ? epRes : []);
      var mappedImgs = [];
      var sharedHeaders = {};
      var hasOnImg = typeof src.comic.onImageLoad === 'function';
      for (var j = 0; j < imgs.length; j++) {
        var imgUrl = String(imgs[j] || '');
        if (!imgUrl) continue;
        if (hasOnImg) {
          try {
            var cfg = await src.comic.onImageLoad(imgUrl, p.comicId || '', p.epId || '');
            if (cfg && typeof cfg === 'object') {
              var finalUrl = cfg.url ? String(cfg.url) : imgUrl;
              var hdrs = cfg.headers && typeof cfg.headers === 'object' ? cfg.headers : {};
              Object.assign(sharedHeaders, hdrs);
              mappedImgs.push({ url: finalUrl, headers: hdrs });
              continue;
            }
          } catch (_) {}
        }
        mappedImgs.push(imgUrl);
      }
      out = { images: mappedImgs, headers: sharedHeaders };
    }

    globalThis.__vnResultJson = JSON.stringify(out === undefined ? null : out);
  } catch (e) {
    globalThis.__vnError = (e && e.message) ? String(e.message) : String(e);
  } finally {
    globalThis.__vnDone = true;
  }
})();
''';
}

class _VeneraInvokePayload {
  const _VeneraInvokePayload({
    required this.scriptCode,
    required this.op,
    required this.paramsJson,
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
  final Map<String, String> sourceHeaders;
  final String? httpProxy;
  final bool followSystemProxy;
  final bool allowNetwork;
  final bool allowLoopbackForTest;
  final int timeoutMs;
}
