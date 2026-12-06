import 'dart:convert';
import 'dart:isolate';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:qjs/qjs.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../datasources/remote/sync_winhttp_client.dart';
import 'online_js_crypto.dart';

/// Isolated QuickJS-ng CommonJS runtime for **MusicFree `.js` audio plugins**.
///
/// Runs inside a background worker Isolate with strict memory/stack/deadline
/// caps and SSRF-protected synchronous WinHTTP networking. Provides lightweight
/// CommonJS `require(...)` shims for the standard MusicFree plugin library set
/// (`axios`, `cheerio`, `crypto-js`, `qs`, `he`, `dayjs`, `buffer`, `env`).
abstract final class MusicFreeJsRuntime {
  static const String _itemRefPrefix = 'musicfree://item?b64=';

  /// Encodes a MusicFree item payload (`music` / `album` / `sheet` / `toplist`)
  /// into a compact lossless URI carried in `detailUrl` / `chapter.url`.
  static String encodeItemRef(Map<String, dynamic> item, {String kind = 'music'}) {
    final compact = _compactMusicItem(item, kind: kind);
    final b64 = base64UrlEncode(utf8.encode(jsonEncode(compact)));
    return '$_itemRefPrefix$b64';
  }

  /// Decodes a MusicFree item payload previously created by [encodeItemRef].
  static Map<String, dynamic>? decodeItemRef(String url) {
    if (!url.startsWith(_itemRefPrefix)) return null;
    try {
      final b64 = url.substring(_itemRefPrefix.length);
      final raw = utf8.decode(base64Url.decode(base64Url.normalize(b64)));
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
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
      params: {'query': query, 'page': page},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    return _mapResultList(source, res);
  }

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
    return _mapResultList(source, res);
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
    final decoded = decodeItemRef(item.detailUrl);
    if (decoded == null) {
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

    final kind = (decoded['_mnKind'] ?? 'music').toString();
    if (kind == 'music') {
      final trackTitle = _formatTrackTitle(decoded, fallback: item.title);
      return OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: [
          OnlineChapter(index: 0, title: trackTitle, url: item.detailUrl),
        ],
        author: item.author,
        coverUrl: item.coverUrl,
        summary: item.summary,
        category: item.category,
      );
    }

    final res = await _invoke(
      source: source,
      op: 'detail',
      params: {'kind': kind, 'item': decoded, 'page': 1},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );

    final tracks = <OnlineChapter>[];
    String? title = item.title;
    String? author = item.author;
    String? cover = item.coverUrl;
    String? summary = item.summary;

    if (res is Map) {
      final info = res['info'];
      if (info is Map) {
        final t = (info['title'] ?? '').toString().trim();
        final a = (info['artist'] ?? '').toString().trim();
        final c = (info['artwork'] ?? info['coverImg'] ?? '').toString().trim();
        final d = (info['description'] ?? '').toString().trim();
        if (t.isNotEmpty) title = t;
        if (a.isNotEmpty) author = a;
        if (c.isNotEmpty) cover = c;
        if (d.isNotEmpty) summary = d;
      }
      final list = res['musicList'];
      if (list is List) {
        for (final raw in list) {
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          final trackTitle = _formatTrackTitle(
            map,
            fallback: 'Track ${tracks.length + 1}',
          );
          tracks.add(
            OnlineChapter(
              index: tracks.length,
              title: trackTitle,
              url: encodeItemRef(map, kind: 'music'),
            ),
          );
        }
      }
    }

    return OnlineWorkDetail(
      source: source,
      title: title,
      detailUrl: item.detailUrl,
      chapters: tracks,
      author: author,
      coverUrl: cover,
      summary: summary,
      category: item.category,
    );
  }

  static Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
    bool useBackgroundIsolate = true,
  }) async {
    final decoded = decodeItemRef(chapter.url);
    if (decoded == null) {
      return OnlineResolvedStream(
        streamUrl: chapter.url,
        headers: Map<String, String>.from(source.headers),
      );
    }

    final res = await _invoke(
      source: source,
      op: 'resolveStream',
      params: {
        'item': decoded,
        'qualities': preferredAudioQuality.musicFreeQualityCascade,
      },
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );

    if (res is! Map) {
      throw StateError('MusicFree getMediaSource returned no playable stream');
    }
    final streamUrl = (res['url'] ?? '').toString().trim();
    if (streamUrl.isEmpty) {
      throw StateError('MusicFree getMediaSource returned empty stream URL');
    }

    final headers = <String, String>{...source.headers};
    final rawHeaders = res['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) {
        if (k is String && v != null && k.trim().isNotEmpty) {
          headers[k.trim()] = v.toString();
        }
      });
    }
    final ua = (res['userAgent'] ?? '').toString().trim();
    if (ua.isNotEmpty && !headers.containsKey('User-Agent')) {
      headers['User-Agent'] = ua;
    }

    final rawLrc = (res['rawLrc'] ?? '').toString().trim();
    final translation = (res['translation'] ?? '').toString().trim();
    String? lyricsText;
    if (rawLrc.isNotEmpty && translation.isNotEmpty) {
      lyricsText = '$rawLrc\n$translation';
    } else if (rawLrc.isNotEmpty) {
      lyricsText = rawLrc;
    } else if (translation.isNotEmpty) {
      lyricsText = translation;
    }

    final qualityStr = (res['quality'] ?? '').toString().trim();
    return OnlineResolvedStream(
      streamUrl: streamUrl,
      headers: headers,
      lyricsTextOrUrl: lyricsText,
      resolvedQuality: qualityStr.isEmpty ? null : qualityStr,
    );
  }

  static String _formatTrackTitle(
    Map<String, dynamic> map, {
    required String fallback,
  }) {
    final title = (map['title'] ?? map['name'] ?? '').toString().trim();
    final artist = (map['artist'] ?? '').toString().trim();
    final base = title.isNotEmpty ? title : fallback;
    if (artist.isNotEmpty && !base.contains(artist)) {
      return '$base - $artist';
    }
    return base;
  }

  static Map<String, dynamic> _compactMusicItem(
    Map<String, dynamic> raw, {
    required String kind,
  }) {
    final out = <String, dynamic>{'_mnKind': kind};
    var approxChars = 0;
    raw.forEach((key, value) {
      if (key == '_mnKind' || value == null) return;
      if (approxChars > 3200) return;
      if (value is String) {
        final s = value.length > 600 ? value.substring(0, 600) : value;
        out[key] = s;
        approxChars += key.length + s.length;
      } else if (value is num || value is bool) {
        out[key] = value;
        approxChars += key.length + 12;
      } else if (value is Map || value is List) {
        try {
          final enc = jsonEncode(value);
          if (enc.length <= 800 && approxChars + enc.length <= 3600) {
            out[key] = value;
            approxChars += key.length + enc.length;
          }
        } catch (_) {}
      }
    });
    return out;
  }

  static List<OnlineSearchResult> _mapResultList(
    OnlineRuleSource source,
    dynamic raw,
  ) {
    if (raw is! Map) return const [];
    final kind = (raw['kind'] ?? 'music').toString();
    final items = raw['data'];
    if (items is! List) return const [];
    final out = <OnlineSearchResult>[];
    final seen = <String>{};

    for (final e in items) {
      if (e is! Map) continue;
      final map = Map<String, dynamic>.from(e);
      final title = (map['title'] ?? map['name'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final itemKind = (map['_mnKind'] ?? kind).toString();
      final detailRef = encodeItemRef(map, kind: itemKind);
      final dedupKey = '${map['id'] ?? title}::$itemKind';
      if (!seen.add(dedupKey)) continue;

      final artist = (map['artist'] ?? '').toString().trim();
      final album = (map['album'] ?? '').toString().trim();
      final cover =
          (map['artwork'] ?? map['coverImg'] ?? map['cover'] ?? '').toString().trim();
      final desc = (map['description'] ?? '').toString().trim();
      final String? subtitleAuthor = artist.isNotEmpty
          ? (album.isNotEmpty && itemKind == 'music' ? '$artist · $album' : artist)
          : (album.isNotEmpty ? album : null);
      final category = switch (itemKind) {
        'album' => '专辑',
        'sheet' => '歌单',
        'toplist' => '榜单',
        _ => null,
      };

      out.add(
        OnlineSearchResult(
          sourceUuid: source.uuid,
          sourceName: source.name,
          mediaType: MediaType.audio,
          title: title,
          detailUrl: detailRef,
          author: subtitleAuthor,
          coverUrl: cover.isEmpty ? null : cover,
          summary: desc.isEmpty ? null : desc,
          category: category,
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
      throw StateError('MusicFree scriptCode is empty');
    }
    final payload = _MusicFreeInvokePayload(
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

  static String _invokeSync(_MusicFreeInvokePayload payload) {
    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: true,
        memoryLimit: 128 * 1024 * 1024,
        maxStackSize: 2 * 1024 * 1024,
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
              case 'http':
                if (!payload.allowNetwork) {
                  throw StateError('JS network access is disabled in Settings');
                }
                if (++networkCount > 96) {
                  throw StateError(
                    'MusicFree plugin exceeded max network requests',
                  );
                }
                final method = arg(1, 'GET').toUpperCase();
                final url = arg(2);
                final headersRaw = arg(3);
                final bodyStr = arg(4);
                final followRedirects = arg(5, 'true') != 'false';
                final reqTimeoutMs = int.tryParse(arg(6));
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
                  followRedirects: followRedirects,
                  timeoutMs: reqTimeoutMs,
                  allowLoopbackForTest: payload.allowLoopbackForTest,
                );
                return JSValue.string(
                  rt,
                  jsonEncode({
                    'status': resp.statusCode,
                    'body': resp.body,
                    'finalUrl': resp.finalUrl,
                    'headers': resp.headers,
                    'isBinary': resp.isBinary,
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
                final doc = domDocs[id];
                final el = domElements[id];
                final hits = doc != null
                    ? doc.querySelectorAll(sel)
                    : (el?.querySelectorAll(sel) ?? const <dom.Element>[]);
                return JSValue.string(
                  rt,
                  jsonEncode([for (final h in hits) registerEl(h)]),
                );

              case 'domChildren':
                final id = int.tryParse(arg(1)) ?? 0;
                final el = domElements[id];
                final kids = el?.children ?? const <dom.Element>[];
                return JSValue.string(
                  rt,
                  jsonEncode([for (final k in kids) registerEl(k)]),
                );

              case 'domParent':
                final id = int.tryParse(arg(1)) ?? 0;
                final parent = domElements[id]?.parent;
                return JSValue.string(
                  rt,
                  parent == null ? '' : '${registerEl(parent)}',
                );

              case 'domText':
                final id = int.tryParse(arg(1)) ?? 0;
                final text =
                    domElements[id]?.text ?? domDocs[id]?.body?.text ?? '';
                return JSValue.string(rt, text);

              case 'domHtml':
                final id = int.tryParse(arg(1)) ?? 0;
                final html = domElements[id]?.innerHtml ??
                    domDocs[id]?.body?.innerHtml ??
                    '';
                return JSValue.string(rt, html);

              case 'domAttr':
                final id = int.tryParse(arg(1)) ?? 0;
                final attr = arg(2);
                final val = domElements[id]?.attributes[attr];
                return val == null
                    ? JSValue.undefined(rt)
                    : JSValue.string(rt, val);

              case 'hash':
                final algo = arg(1).toLowerCase();
                final msg = arg(2);
                final hex = switch (algo) {
                  'md5' => OnlineJsCrypto.md5Hex(msg),
                  'sha1' => OnlineJsCrypto.sha1Hex(msg),
                  'sha512' => OnlineJsCrypto.sha512Hex(msg),
                  _ => OnlineJsCrypto.sha256Hex(msg),
                };
                return JSValue.string(rt, hex);

              case 'hmac':
                return JSValue.string(
                  rt,
                  OnlineJsCrypto.hmacHex(arg(1), arg(2), arg(3)),
                );

              case 'symmetric':
                final transformation = arg(1, 'AES/CBC/PKCS5Padding');
                final encrypt = arg(2) == 'encrypt';
                final dataBytes = OnlineJsCrypto.hexDecode(arg(3));
                final keyBytes = OnlineJsCrypto.hexDecode(arg(4));
                final ivHex = arg(5);
                final ivBytes =
                    ivHex.isEmpty ? null : OnlineJsCrypto.hexDecode(ivHex);
                final out = OnlineJsCrypto.symmetricTransform(
                  transformation: transformation,
                  encrypt: encrypt,
                  data: dataBytes,
                  key: keyBytes,
                  iv: ivBytes,
                );
                return JSValue.string(rt, OnlineJsCrypto.hexEncode(out));

              case 'utf8ToHex':
                return JSValue.string(
                  rt,
                  OnlineJsCrypto.hexEncode(utf8.encode(arg(1))),
                );

              case 'hexToUtf8':
                return JSValue.string(
                  rt,
                  utf8.decode(
                    OnlineJsCrypto.hexDecode(arg(1)),
                    allowMalformed: true,
                  ),
                );

              case 'b64ToHex':
                return JSValue.string(
                  rt,
                  OnlineJsCrypto.hexEncode(
                    OnlineJsCrypto.base64DecodeTolerant(arg(1)),
                  ),
                );

              case 'hexToB64':
                return JSValue.string(
                  rt,
                  OnlineJsCrypto.base64EncodeStandard(
                    OnlineJsCrypto.hexDecode(arg(1)),
                  ),
                );

              default:
                return JSValue.string(rt, '');
            }
          } catch (e) {
            return JSValue.string(rt, '__MF_HOST_ERR__:$e');
          }
        },
        name: '__mfHost',
        length: 6,
      );

      rt.global['__mfHost'] = hostFn.asValue;
      rt.global['__mfOp'] = JSValue.string(rt, payload.op);
      rt.global['__mfParamsJson'] = JSValue.string(rt, payload.paramsJson);
      rt.setDeadline(Duration(milliseconds: payload.timeoutMs));

      // 1. Install CommonJS + axios/cheerio/crypto-js/qs/he/dayjs/Buffer shims.
      rt.evaluateJavascript(_musicFreeBootstrapJs, sourceUrl: 'mf_bootstrap.js');

      // 2. Evaluate the MusicFree CommonJS plugin inside a module wrapper.
      final wrapped =
          '(function(exports, require, module) {\n${payload.scriptCode}\n})(globalThis.__mfModule.exports, globalThis.require, globalThis.__mfModule);';
      rt.evaluateJavascript(wrapped, sourceUrl: 'musicfree_plugin.js');

      // 3. Dispatch the requested operation and drain QuickJS microtasks.
      rt.evaluateJavascript(_musicFreeDispatchJs, sourceUrl: 'mf_dispatch.js');
      for (var step = 0; step < 512; step++) {
        final doneVal = rt.global['__mfDone'];
        if (doneVal.isBoolean && doneVal.asBoolean) break;
        final progressed = rt.drainMicrotasks(maxMicrotasksHint: 64);
        if (!progressed) break;
      }

      rt.clearDeadline();

      final errVal = rt.global['__mfError'];
      if (!errVal.isNull && !errVal.isUndefined) {
        final errStr = _jsStr(rt, errVal);
        if (errStr.isNotEmpty) {
          throw StateError('MusicFree JS error: $errStr');
        }
      }

      final resVal = rt.global['__mfResultJson'];
      if (resVal.isNull || resVal.isUndefined) return '';
      return _jsStr(rt, resVal);
    } on JSException catch (e) {
      throw StateError('MusicFree JS error: $e');
    } on JSNativeException catch (e) {
      throw StateError('MusicFree JS native error: $e');
    } finally {
      domDocs.clear();
      domElements.clear();
      rt.release();
    }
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

  static const String _musicFreeBootstrapJs = r'''
(function() {
  function __host() {
    var args = Array.prototype.slice.call(arguments);
    var r = __mfHost.apply(null, args);
    if (typeof r === 'string' && r.indexOf('__MF_HOST_ERR__:') === 0) {
      throw new Error(r.substring('__MF_HOST_ERR__:'.length));
    }
    return r;
  }

  globalThis.window = globalThis;
  globalThis.global = globalThis;
  globalThis.process = {
    env: {},
    platform: 'win32',
    version: 'v20.0.0',
    nextTick: function(fn) {
      var rest = Array.prototype.slice.call(arguments, 1);
      if (typeof fn === 'function') Promise.resolve().then(function() { fn.apply(null, rest); });
    }
  };
  globalThis.console = {
    log: function() {},
    info: function() {},
    warn: function() {},
    error: function() {},
    debug: function() {}
  };

  // Safe timers: immediate timers (delay <= 0) run as microtasks with cancel
  // support; delayed watchdog timers (> 0) never prematurely abort synchronous
  // WinHTTP requests (WinHTTP enforces real network timeouts in Dart).
  var __nextTimerId = 1;
  var __cancelledTimers = {};
  globalThis.setTimeout = function(fn, delay) {
    var id = __nextTimerId++;
    var ms = Number(delay || 0);
    var rest = Array.prototype.slice.call(arguments, 2);
    if (typeof fn === 'function' && (!ms || ms <= 0)) {
      Promise.resolve().then(function() {
        if (!__cancelledTimers[id]) fn.apply(null, rest);
      });
    }
    return id;
  };
  globalThis.clearTimeout = function(id) { __cancelledTimers[id] = true; };
  globalThis.setInterval = function() { return __nextTimerId++; };
  globalThis.clearInterval = function(id) { __cancelledTimers[id] = true; };

  // AbortController / AbortSignal polyfill
  globalThis.AbortController = function() {
    var listeners = [];
    this.signal = {
      aborted: false,
      reason: undefined,
      addEventListener: function(ev, fn) { if (ev === 'abort' && typeof fn === 'function') listeners.push(fn); },
      removeEventListener: function(ev, fn) { listeners = listeners.filter(function(x) { return x !== fn; }); }
    };
    this.abort = function(reason) {
      if (this.signal.aborted) return;
      this.signal.aborted = true;
      this.signal.reason = reason;
      listeners.slice().forEach(function(fn) { try { fn(); } catch (_) {} });
    };
  };

  // TextEncoder / TextDecoder polyfill backed by Dart UTF-8 host
  globalThis.TextEncoder = function() {};
  globalThis.TextEncoder.prototype.encode = function(str) {
    var hex = __host('utf8ToHex', String(str || ''));
    var out = new Uint8Array(Math.floor(hex.length / 2));
    for (var i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
    return out;
  };
  globalThis.TextDecoder = function(label) { this.encoding = String(label || 'utf-8').toLowerCase(); };
  globalThis.TextDecoder.prototype.decode = function(input) {
    if (!input) return '';
    if (typeof input === 'string') return input;
    var bytes = input instanceof Uint8Array
      ? input
      : (input instanceof ArrayBuffer ? new Uint8Array(input) : (input.buffer ? new Uint8Array(input.buffer, input.byteOffset || 0, input.byteLength || input.length || 0) : input));
    if (bytes instanceof SimpleBuffer) return bytes.toString('utf8');
    var hex = '';
    for (var i = 0; i < bytes.length; i++) hex += (Number(bytes[i]) & 0xFF).toString(16).padStart(2, '0');
    return __host('hexToUtf8', hex);
  };

  // Case-insensitive Web Headers polyfill
  globalThis.Headers = function(init) {
    this._map = {};
    if (init instanceof globalThis.Headers) {
      var self = this;
      Object.keys(init._map).forEach(function(k) { self._map[k] = init._map[k]; });
    } else if (Array.isArray(init)) {
      for (var i = 0; i < init.length; i++) this.append(init[i][0], init[i][1]);
    } else if (init && typeof init === 'object') {
      var self2 = this;
      Object.keys(init).forEach(function(k) {
        if (init[k] !== undefined && init[k] !== null) self2.set(k, init[k]);
      });
    }
  };
  globalThis.Headers.prototype.set = function(k, v) { this._map[String(k).toLowerCase()] = String(v); };
  globalThis.Headers.prototype.append = function(k, v) {
    var key = String(k).toLowerCase();
    this._map[key] = this._map[key] ? (this._map[key] + ', ' + String(v)) : String(v);
  };
  globalThis.Headers.prototype.get = function(k) {
    var key = String(k).toLowerCase();
    return Object.prototype.hasOwnProperty.call(this._map, key) ? this._map[key] : null;
  };
  globalThis.Headers.prototype.has = function(k) { return Object.prototype.hasOwnProperty.call(this._map, String(k).toLowerCase()); };
  globalThis.Headers.prototype.delete = function(k) { delete this._map[String(k).toLowerCase()]; };
  globalThis.Headers.prototype.forEach = function(fn) {
    var self = this;
    Object.keys(this._map).forEach(function(k) { fn(self._map[k], k, self); });
  };
  globalThis.Headers.prototype.entries = function() {
    var self = this;
    return Object.keys(this._map).map(function(k) { return [k, self._map[k]]; })[Symbol.iterator]();
  };
  globalThis.Headers.prototype.toPlainObject = function() { return Object.assign({}, this._map); };

  globalThis.atob = function(b64) {
    var hex = __host('b64ToHex', String(b64 || ''));
    var out = '';
    for (var i = 0; i < hex.length; i += 2) {
      out += String.fromCharCode(parseInt(hex.substr(i, 2), 16));
    }
    return out;
  };
  globalThis.btoa = function(str) {
    var s = String(str || '');
    var hex = '';
    for (var i = 0; i < s.length; i++) {
      hex += (s.charCodeAt(i) & 0xFF).toString(16).padStart(2, '0');
    }
    return __host('hexToB64', hex);
  };

  function __hexFromLatin1(s) {
    var hex = '';
    for (var i = 0; i < s.length; i++) {
      hex += (s.charCodeAt(i) & 0xFF).toString(16).padStart(2, '0');
    }
    return hex;
  }
  function __latin1FromHex(hex) {
    var out = '';
    for (var i = 0; i < hex.length; i += 2) {
      out += String.fromCharCode(parseInt(hex.substr(i, 2), 16));
    }
    return out;
  }

  // ---- Lightweight Buffer polyfill ----
  function SimpleBuffer(hex) {
    this._hex = hex || '';
    this.length = Math.floor(this._hex.length / 2);
  }
  SimpleBuffer.from = function(input, enc) {
    if (input instanceof SimpleBuffer) return new SimpleBuffer(input._hex);
    if (Array.isArray(input) || input instanceof Uint8Array) {
      var h = '';
      for (var i = 0; i < input.length; i++) {
        h += (Number(input[i]) & 0xFF).toString(16).padStart(2, '0');
      }
      return new SimpleBuffer(h);
    }
    var s = String(input || '');
    var e = String(enc || 'utf8').toLowerCase();
    if (e === 'hex') return new SimpleBuffer(s.replace(/[^0-9a-fA-F]/g, ''));
    if (e === 'base64' || e === 'base64url') return new SimpleBuffer(__host('b64ToHex', s));
    if (e === 'latin1' || e === 'binary') return new SimpleBuffer(__hexFromLatin1(s));
    return new SimpleBuffer(__host('utf8ToHex', s));
  };
  SimpleBuffer.alloc = function(size, fill) {
    var b = (Number(fill || 0) & 0xFF).toString(16).padStart(2, '0');
    return new SimpleBuffer(b.repeat(Math.max(0, Number(size || 0))));
  };
  SimpleBuffer.isBuffer = function(v) { return v instanceof SimpleBuffer; };
  SimpleBuffer.prototype.toString = function(enc) {
    var e = String(enc || 'utf8').toLowerCase();
    if (e === 'hex') return this._hex;
    if (e === 'base64') return __host('hexToB64', this._hex);
    if (e === 'latin1' || e === 'binary') return __latin1FromHex(this._hex);
    return __host('hexToUtf8', this._hex);
  };
  globalThis.Buffer = SimpleBuffer;

  // ---- qs shim ----
  var qsShim = {
    stringify: function(obj) {
      if (!obj || typeof obj !== 'object') return '';
      var parts = [];
      Object.keys(obj).forEach(function(k) {
        var v = obj[k];
        if (v === undefined || v === null) return;
        if (Array.isArray(v)) {
          v.forEach(function(item) {
            parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(item)));
          });
        } else {
          parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(v)));
        }
      });
      return parts.join('&');
    },
    parse: function(str) {
      var out = {};
      var s = String(str || '').replace(/^\?/, '');
      if (!s) return out;
      s.split('&').forEach(function(pair) {
        var idx = pair.indexOf('=');
        if (idx < 0) {
          out[decodeURIComponent(pair)] = '';
        } else {
          out[decodeURIComponent(pair.slice(0, idx))] = decodeURIComponent(pair.slice(idx + 1).replace(/\+/g, ' '));
        }
      });
      return out;
    }
  };

  // ---- URLSearchParams polyfill ----
  if (typeof globalThis.URLSearchParams === 'undefined') {
    globalThis.URLSearchParams = function(init) {
      this._entries = [];
      if (typeof init === 'string') {
        var parsed = qsShim.parse(init);
        var self = this;
        Object.keys(parsed).forEach(function(k) { self._entries.push([k, parsed[k]]); });
      } else if (init && typeof init === 'object') {
        var self2 = this;
        Object.keys(init).forEach(function(k) { self2._entries.push([k, String(init[k])]); });
      }
    };
    globalThis.URLSearchParams.prototype.append = function(k, v) { this._entries.push([String(k), String(v)]); };
    globalThis.URLSearchParams.prototype.set = function(k, v) {
      this._entries = this._entries.filter(function(p) { return p[0] !== String(k); });
      this._entries.push([String(k), String(v)]);
    };
    globalThis.URLSearchParams.prototype.get = function(k) {
      for (var i = 0; i < this._entries.length; i++) if (this._entries[i][0] === String(k)) return this._entries[i][1];
      return null;
    };
    globalThis.URLSearchParams.prototype.toString = function() {
      return this._entries.map(function(p) { return encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1]); }).join('&');
    };
  }

  // ---- Web URL polyfill ----
  if (typeof globalThis.URL === 'undefined') {
    globalThis.URL = function(input, base) {
      var raw = String(input || '').trim();
      if (base && !/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(raw)) {
        var b = new globalThis.URL(String(base));
        if (raw.startsWith('//')) raw = b.protocol + raw;
        else if (raw.startsWith('/')) raw = b.origin + raw;
        else raw = b.origin + b.pathname.replace(/\/[^/]*$/, '/') + raw;
      }
      var m = /^([a-zA-Z][a-zA-Z0-9+.-]*:)\/\/([^/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/.exec(raw);
      if (!m) throw new TypeError('Invalid URL: ' + raw);
      this.protocol = m[1].toLowerCase();
      var authority = m[2] || '';
      var atIdx = authority.lastIndexOf('@');
      var hostPart = atIdx >= 0 ? authority.slice(atIdx + 1) : authority;
      var colonIdx = hostPart.lastIndexOf(':');
      if (colonIdx >= 0 && hostPart.indexOf(']') < colonIdx) {
        this.hostname = hostPart.slice(0, colonIdx).toLowerCase();
        this.port = hostPart.slice(colonIdx + 1);
      } else {
        this.hostname = hostPart.toLowerCase();
        this.port = '';
      }
      this.host = this.port ? (this.hostname + ':' + this.port) : this.hostname;
      this.origin = this.protocol + '//' + this.host;
      this.pathname = m[3] || '/';
      this.search = m[4] || '';
      this.hash = m[5] || '';
      this.searchParams = new globalThis.URLSearchParams(this.search);
      this.href = this.toString();
    };
    globalThis.URL.prototype.toString = function() {
      var q = this.searchParams ? this.searchParams.toString() : this.search.replace(/^\?/, '');
      var s = q ? ('?' + q) : '';
      return this.origin + this.pathname + s + this.hash;
    };
  }

  function __normalizeHeadersObj(h) {
    if (!h) return {};
    if (h instanceof globalThis.Headers) return h.toPlainObject();
    if (Array.isArray(h)) {
      var outA = {};
      for (var i = 0; i < h.length; i++) outA[String(h[i][0])] = String(h[i][1]);
      return outA;
    }
    var out = {};
    Object.keys(h).forEach(function(k) {
      if (h[k] !== undefined && h[k] !== null) out[k] = String(h[k]);
    });
    return out;
  }

  function __toArrayBuffer(text, isBinary) {
    if (isBinary) {
      var u = new Uint8Array(text.length);
      for (var i = 0; i < text.length; i++) u[i] = text.charCodeAt(i) & 0xFF;
      return u.buffer;
    }
    return new globalThis.TextEncoder().encode(text).buffer;
  }

  // ---- Web fetch() polyfill backed by SSRF-protected SyncWinHttpClient ----
  globalThis.fetch = function(input, init) {
    init = init || {};
    var url = (typeof input === 'string') ? input : (input && input.url ? String(input.url) : String(input || ''));
    var method = String(init.method || 'GET').toUpperCase();
    var headers = __normalizeHeadersObj(init.headers);
    var body = '';
    if (init.body !== undefined && init.body !== null) {
      body = typeof init.body === 'string'
        ? init.body
        : (init.body instanceof globalThis.URLSearchParams ? init.body.toString() : JSON.stringify(init.body));
    }
    var followRedirects = String(init.redirect || 'follow').toLowerCase() !== 'manual';
    var reqTimeout = (typeof init.timeout === 'number' && init.timeout > 0) ? String(Math.round(init.timeout)) : '';
    try {
      var raw = JSON.parse(__host('http', method, url, JSON.stringify(headers), body, followRedirects ? 'true' : 'false', reqTimeout));
      var status = raw.status || 200;
      var respText = String(raw.body || '');
      var isBinary = !!raw.isBinary;
      var respHeaders = new globalThis.Headers(raw.headers || {});
      return Promise.resolve({
        ok: status >= 200 && status < 300,
        status: status,
        statusText: String(status),
        url: raw.finalUrl || url,
        headers: respHeaders,
        text: function() { return Promise.resolve(respText); },
        json: function() { return Promise.resolve(JSON.parse(respText)); },
        arrayBuffer: function() { return Promise.resolve(__toArrayBuffer(respText, isBinary)); }
      });
    } catch (e) {
      return Promise.reject(e);
    }
  };

  // ---- he (HTML entity) shim ----
  var heShim = {
    decode: function(s) {
      return String(s || '')
        .replace(/&amp;/g, '&')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/&quot;/g, '"')
        .replace(/&#39;|&apos;/g, "'")
        .replace(/&nbsp;/g, ' ')
        .replace(/&#x([0-9a-fA-F]+);/g, function(_, h) { return String.fromCodePoint(parseInt(h, 16)); })
        .replace(/&#(\d+);/g, function(_, d) { return String.fromCodePoint(parseInt(d, 10)); });
    },
    encode: function(s) {
      return String(s || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
    }
  };

  // ---- dayjs shim ----
  function makeDayjs(input) {
    var d = (input instanceof Date) ? new Date(input.getTime())
      : (typeof input === 'number' ? new Date(input) : (input ? new Date(input) : new Date()));
    function pad2(n) { return String(n).padStart(2, '0'); }
    return {
      valueOf: function() { return d.getTime(); },
      unix: function() { return Math.floor(d.getTime() / 1000); },
      year: function() { return d.getFullYear(); },
      month: function() { return d.getMonth(); },
      date: function() { return d.getDate(); },
      hour: function() { return d.getHours(); },
      minute: function() { return d.getMinutes(); },
      second: function() { return d.getSeconds(); },
      format: function(fmt) {
        var f = String(fmt || 'YYYY-MM-DDTHH:mm:ssZ');
        return f
          .replace(/YYYY/g, String(d.getFullYear()))
          .replace(/MM/g, pad2(d.getMonth() + 1))
          .replace(/DD/g, pad2(d.getDate()))
          .replace(/HH/g, pad2(d.getHours()))
          .replace(/mm/g, pad2(d.getMinutes()))
          .replace(/ss/g, pad2(d.getSeconds()));
      }
    };
  }
  makeDayjs.unix = function(sec) { return makeDayjs(Number(sec || 0) * 1000); };

  // ---- crypto-js shim backed by pure Dart OnlineJsCrypto ----
  function WordArray(hex) {
    this._hex = String(hex || '');
  }
  WordArray.prototype.toString = function(encoder) {
    if (encoder && typeof encoder.stringify === 'function') {
      return encoder.stringify(this);
    }
    return this._hex;
  };
  var encUtf8 = {
    parse: function(s) { return new WordArray(__host('utf8ToHex', String(s || ''))); },
    stringify: function(wa) { return __host('hexToUtf8', wa instanceof WordArray ? wa._hex : String(wa || '')); }
  };
  var encBase64 = {
    parse: function(s) { return new WordArray(__host('b64ToHex', String(s || ''))); },
    stringify: function(wa) { return __host('hexToB64', wa instanceof WordArray ? wa._hex : String(wa || '')); }
  };
  var encHex = {
    parse: function(s) { return new WordArray(String(s || '').replace(/[^0-9a-fA-F]/g, '')); },
    stringify: function(wa) { return wa instanceof WordArray ? wa._hex : String(wa || ''); }
  };
  var encLatin1 = {
    parse: function(s) { return new WordArray(__hexFromLatin1(String(s || ''))); },
    stringify: function(wa) { return __latin1FromHex(wa instanceof WordArray ? wa._hex : String(wa || '')); }
  };
  function __toHex(v) {
    if (v instanceof WordArray) return v._hex;
    if (v instanceof SimpleBuffer) return v._hex;
    return __host('utf8ToHex', String(v || ''));
  }
  function __toUtf8(v) {
    if (v instanceof WordArray) return __host('hexToUtf8', v._hex);
    if (v instanceof SimpleBuffer) return v.toString('utf8');
    return String(v || '');
  }
  function __makeCipher(algo) {
    return {
      encrypt: function(message, key, cfg) {
        cfg = cfg || {};
        var mode = (cfg.mode && cfg.mode._name) ? cfg.mode._name : 'CBC';
        var pad = (cfg.padding && cfg.padding._name) ? cfg.padding._name : 'PKCS5Padding';
        var ivHex = cfg.iv ? __toHex(cfg.iv) : '';
        var outHex = __host('symmetric', algo + '/' + mode + '/' + pad, 'encrypt', __toHex(message), __toHex(key), ivHex);
        var ct = new WordArray(outHex);
        return {
          ciphertext: ct,
          toString: function(enc) {
            if (enc && typeof enc.stringify === 'function') return enc.stringify(ct);
            return encBase64.stringify(ct);
          }
        };
      },
      decrypt: function(cipherInput, key, cfg) {
        cfg = cfg || {};
        var mode = (cfg.mode && cfg.mode._name) ? cfg.mode._name : 'CBC';
        var pad = (cfg.padding && cfg.padding._name) ? cfg.padding._name : 'PKCS5Padding';
        var ivHex = cfg.iv ? __toHex(cfg.iv) : '';
        var dataHex;
        if (cipherInput && cipherInput.ciphertext instanceof WordArray) {
          dataHex = cipherInput.ciphertext._hex;
        } else if (cipherInput instanceof WordArray) {
          dataHex = cipherInput._hex;
        } else {
          dataHex = __host('b64ToHex', String(cipherInput || ''));
        }
        var outHex = __host('symmetric', algo + '/' + mode + '/' + pad, 'decrypt', dataHex, __toHex(key), ivHex);
        return new WordArray(outHex);
      }
    };
  }
  var cryptoJsShim = {
    enc: { Utf8: encUtf8, Base64: encBase64, Hex: encHex, Latin1: encLatin1 },
    mode: { CBC: { _name: 'CBC' }, ECB: { _name: 'ECB' } },
    pad: {
      Pkcs7: { _name: 'PKCS5Padding' },
      ZeroPadding: { _name: 'ZeroPadding' },
      NoPadding: { _name: 'NoPadding' }
    },
    MD5: function(m) { return new WordArray(__host('hash', 'md5', __toUtf8(m))); },
    SHA1: function(m) { return new WordArray(__host('hash', 'sha1', __toUtf8(m))); },
    SHA256: function(m) { return new WordArray(__host('hash', 'sha256', __toUtf8(m))); },
    SHA512: function(m) { return new WordArray(__host('hash', 'sha512', __toUtf8(m))); },
    HmacMD5: function(m, k) { return new WordArray(__host('hmac', 'md5', __toUtf8(k), __toUtf8(m))); },
    HmacSHA1: function(m, k) { return new WordArray(__host('hmac', 'sha1', __toUtf8(k), __toUtf8(m))); },
    HmacSHA256: function(m, k) { return new WordArray(__host('hmac', 'sha256', __toUtf8(k), __toUtf8(m))); },
    HmacSHA512: function(m, k) { return new WordArray(__host('hmac', 'sha512', __toUtf8(k), __toUtf8(m))); },
    AES: __makeCipher('AES'),
    DES: __makeCipher('DES'),
    TripleDES: __makeCipher('DESede')
  };

  // ---- cheerio shim backed by Dart package:html ----
  function makeCheerioCollection(ids) {
    var col = {
      _ids: ids || [],
      length: (ids || []).length,
      find: function(sel) {
        var out = [];
        for (var i = 0; i < this._ids.length; i++) {
          var hits = JSON.parse(__host('domQuery', String(this._ids[i]), String(sel || '')));
          for (var j = 0; j < hits.length; j++) out.push(hits[j]);
        }
        return makeCheerioCollection(out);
      },
      children: function() {
        var out = [];
        for (var i = 0; i < this._ids.length; i++) {
          var hits = JSON.parse(__host('domChildren', String(this._ids[i])));
          for (var j = 0; j < hits.length; j++) out.push(hits[j]);
        }
        return makeCheerioCollection(out);
      },
      parent: function() {
        var out = [];
        for (var i = 0; i < this._ids.length; i++) {
          var pid = __host('domParent', String(this._ids[i]));
          if (pid) out.push(Number(pid));
        }
        return makeCheerioCollection(out);
      },
      eq: function(idx) {
        var i = idx < 0 ? this._ids.length + idx : idx;
        return makeCheerioCollection(i >= 0 && i < this._ids.length ? [this._ids[i]] : []);
      },
      first: function() { return this.eq(0); },
      last: function() { return this.eq(this._ids.length - 1); },
      text: function() {
        var out = '';
        for (var i = 0; i < this._ids.length; i++) out += __host('domText', String(this._ids[i]));
        return out;
      },
      html: function() {
        if (this._ids.length === 0) return null;
        return __host('domHtml', String(this._ids[0]));
      },
      attr: function(name) {
        if (this._ids.length === 0) return undefined;
        return __host('domAttr', String(this._ids[0]), String(name || ''));
      },
      each: function(fn) {
        for (var i = 0; i < this._ids.length; i++) {
          var elObj = { _id: this._ids[i] };
          if (fn.call(elObj, i, elObj) === false) break;
        }
        return this;
      },
      map: function(fn) {
        var res = [];
        for (var i = 0; i < this._ids.length; i++) {
          var elObj = { _id: this._ids[i] };
          var v = fn.call(elObj, i, elObj);
          if (v !== undefined && v !== null) res.push(v);
        }
        return { get: function() { return res; }, toArray: function() { return res; } };
      },
      toArray: function() {
        return this._ids.map(function(id) { return { _id: id }; });
      }
    };
    for (var k = 0; k < col._ids.length; k++) {
      col[k] = { _id: col._ids[k] };
    }
    return col;
  }

  var cheerioShim = {
    load: function(html) {
      var docId = Number(__host('domParse', String(html || '')));
      var $ = function(sel, ctx) {
        if (sel && typeof sel === 'object') {
          if (sel._ids) return sel;
          if (typeof sel._id === 'number') return makeCheerioCollection([sel._id]);
          return makeCheerioCollection([]);
        }
        var rootId = docId;
        if (ctx && typeof ctx === 'object') {
          if (typeof ctx._id === 'number') rootId = ctx._id;
          else if (ctx._ids && ctx._ids.length > 0) rootId = ctx._ids[0];
        }
        var hits = JSON.parse(__host('domQuery', String(rootId), String(sel || '')));
        return makeCheerioCollection(hits);
      };
      $.html = function() { return __host('domHtml', String(docId)); };
      $.text = function() { return __host('domText', String(docId)); };
      return $;
    }
  };

  // ---- axios shim backed by SSRF-protected SyncWinHttpClient ----
  function buildAxios(defaultCfg) {
    defaultCfg = defaultCfg || {};
    function mergeUrl(base, url) {
      if (!base) return url || '';
      if (!url) return base;
      if (/^https?:\/\//i.test(url)) return url;
      return base.replace(/\/+$/, '') + '/' + url.replace(/^\/+/, '');
    }
    function appendParams(url, params) {
      if (!params || typeof params !== 'object') return url;
      var q = qsShim.stringify(params);
      if (!q) return url;
      return url + (url.indexOf('?') >= 0 ? '&' : '?') + q;
    }
    function axiosCall(configOrUrl, maybeConfig) {
      var cfg = typeof configOrUrl === 'string'
        ? Object.assign({ url: configOrUrl }, maybeConfig || {})
        : Object.assign({}, configOrUrl || {});
      var method = String(cfg.method || defaultCfg.method || 'GET').toUpperCase();
      var fullUrl = appendParams(mergeUrl(cfg.baseURL || defaultCfg.baseURL || '', cfg.url || ''), cfg.params);
      var headers = Object.assign({}, __normalizeHeadersObj(defaultCfg.headers), __normalizeHeadersObj(cfg.headers));
      var body = '';
      if (cfg.data !== undefined && cfg.data !== null) {
        if (typeof cfg.data === 'string') {
          body = cfg.data;
        } else if (cfg.data instanceof URLSearchParams) {
          body = cfg.data.toString();
        } else if (typeof cfg.data === 'object') {
          var ct = '';
          Object.keys(headers).forEach(function(k) {
            if (k.toLowerCase() === 'content-type') ct = String(headers[k]).toLowerCase();
          });
          if (ct.indexOf('application/x-www-form-urlencoded') >= 0) {
            body = qsShim.stringify(cfg.data);
          } else {
            body = JSON.stringify(cfg.data);
            if (!ct) headers['Content-Type'] = 'application/json';
          }
        } else {
          body = String(cfg.data);
        }
      }
      var followRedirects = (cfg.maxRedirects === 0) ? false : true;
      var rawTo = (typeof cfg.timeout === 'number' && cfg.timeout > 0)
        ? cfg.timeout
        : ((typeof defaultCfg.timeout === 'number' && defaultCfg.timeout > 0) ? defaultCfg.timeout : 0);
      var reqTimeout = rawTo > 0 ? String(Math.round(rawTo)) : '';
      try {
        var raw = JSON.parse(__host('http', method, fullUrl, JSON.stringify(headers), body, followRedirects ? 'true' : 'false', reqTimeout));
        var data = raw.body;
        var rt = String(cfg.responseType || '').toLowerCase();
        if (rt === 'arraybuffer') {
          data = __toArrayBuffer(String(raw.body || ''), !!raw.isBinary);
        } else if (rt !== 'text' && !raw.isBinary && typeof data === 'string') {
          var t = data.trim();
          if ((t.startsWith('{') && t.endsWith('}')) || (t.startsWith('[') && t.endsWith(']'))) {
            try { data = JSON.parse(t); } catch (_) {}
          }
        }
        var status = raw.status || 200;
        var responseObj = {
          data: data,
          status: status,
          statusText: String(status),
          headers: raw.headers || {},
          config: cfg,
          request: { responseURL: raw.finalUrl || fullUrl }
        };
        var validateStatus = typeof cfg.validateStatus === 'function'
          ? cfg.validateStatus
          : function(s) { return s >= 200 && s < 300; };
        if (!validateStatus(status)) {
          var err = new Error('Request failed with status code ' + status);
          err.response = responseObj;
          err.status = status;
          return Promise.reject(err);
        }
        return Promise.resolve(responseObj);
      } catch (e) {
        return Promise.reject(e);
      }
    }
    axiosCall.request = function(cfg) { return axiosCall(cfg); };
    axiosCall.get = function(url, cfg) { return axiosCall(Object.assign({}, cfg || {}, { url: url, method: 'GET' })); };
    axiosCall.delete = function(url, cfg) { return axiosCall(Object.assign({}, cfg || {}, { url: url, method: 'DELETE' })); };
    axiosCall.head = function(url, cfg) { return axiosCall(Object.assign({}, cfg || {}, { url: url, method: 'HEAD' })); };
    axiosCall.post = function(url, data, cfg) { return axiosCall(Object.assign({}, cfg || {}, { url: url, data: data, method: 'POST' })); };
    axiosCall.put = function(url, data, cfg) { return axiosCall(Object.assign({}, cfg || {}, { url: url, data: data, method: 'PUT' })); };
    axiosCall.create = function(defs) { return buildAxios(Object.assign({}, defaultCfg, defs || {})); };
    axiosCall.defaults = defaultCfg;
    axiosCall.default = axiosCall;
    return axiosCall;
  }
  var axiosShim = buildAxios({});

  var envShim = {
    getUserVariables: function() { return {}; },
    os: 'windows'
  };

  var modules = {
    'axios': axiosShim,
    'cheerio': cheerioShim,
    'crypto-js': cryptoJsShim,
    'qs': qsShim,
    'he': heShim,
    'dayjs': makeDayjs,
    'buffer': { Buffer: SimpleBuffer },
    'env': envShim
  };

  globalThis.require = function(name) {
    var key = String(name || '').trim();
    if (modules[key]) return modules[key];
    throw new Error('Unsupported require module in MediaNook MusicFree sandbox: ' + key);
  };

  globalThis.__mfModule = { exports: {} };
})();
''';

  static const String _musicFreeDispatchJs = r'''
(function() {
  globalThis.__mfDone = false;
  globalThis.__mfError = null;
  globalThis.__mfResultJson = '';

  function finishOk(val) {
    try {
      globalThis.__mfResultJson = JSON.stringify(val === undefined ? null : val);
    } catch (e) {
      globalThis.__mfError = String(e);
    }
    globalThis.__mfDone = true;
  }
  function finishErr(err) {
    globalThis.__mfError = (err && err.message) ? String(err.message) : String(err);
    globalThis.__mfDone = true;
  }

  async function run() {
    var mod = globalThis.__mfModule.exports;
    var plugin = (mod && mod.default && typeof mod.default === 'object') ? mod.default : mod;
    if (!plugin || typeof plugin !== 'object') {
      throw new Error('MusicFree plugin exported no object');
    }
    var params = JSON.parse(globalThis.__mfParamsJson || '{}');
    var op = globalThis.__mfOp;

    if (op === 'search') {
      if (typeof plugin.search !== 'function') {
        return { kind: 'music', data: [] };
      }
      var supported = Array.isArray(plugin.supportedSearchType) && plugin.supportedSearchType.length > 0
        ? plugin.supportedSearchType
        : ['music'];
      var tryOrder = [];
      ['music', 'album', 'sheet'].forEach(function(t) {
        if (supported.indexOf(t) >= 0) tryOrder.push(t);
      });
      if (tryOrder.length === 0) tryOrder.push(supported[0] || 'music');

      for (var i = 0; i < tryOrder.length; i++) {
        var kind = tryOrder[i];
        var res = await plugin.search(params.query || '', params.page || 1, kind);
        var data = (res && Array.isArray(res.data)) ? res.data : (Array.isArray(res) ? res : []);
        if (data.length > 0) {
          return { kind: kind, data: data };
        }
      }
      return { kind: tryOrder[0], data: [] };
    }

    if (op === 'explore') {
      if (typeof plugin.getTopLists === 'function') {
        var groups = await plugin.getTopLists();
        var flat = [];
        if (Array.isArray(groups)) {
          groups.forEach(function(g) {
            if (g && Array.isArray(g.data)) {
              g.data.forEach(function(item) {
                if (item && typeof item === 'object') flat.push(item);
              });
            } else if (g && typeof g === 'object') {
              flat.push(g);
            }
          });
        }
        if (flat.length > 0) {
          return { kind: 'toplist', data: flat };
        }
      }
      if (typeof plugin.getRecommendSheetsByTag === 'function') {
        var tag = { id: '', title: '' };
        if (typeof plugin.getRecommendSheetTags === 'function') {
          try {
            var tags = await plugin.getRecommendSheetTags();
            if (tags && Array.isArray(tags.pinned) && tags.pinned.length > 0) {
              tag = tags.pinned[0];
            } else if (tags && Array.isArray(tags.data) && tags.data.length > 0 && Array.isArray(tags.data[0].data) && tags.data[0].data.length > 0) {
              tag = tags.data[0].data[0];
            }
          } catch (_) {}
        }
        var sheets = await plugin.getRecommendSheetsByTag(tag, params.page || 1);
        var sList = (sheets && Array.isArray(sheets.data)) ? sheets.data : [];
        if (sList.length > 0) {
          return { kind: 'sheet', data: sList };
        }
      }
      return { kind: 'music', data: [] };
    }

    if (op === 'detail') {
      var kind = params.kind || 'music';
      var item = params.item || {};
      if (kind === 'toplist' && typeof plugin.getTopListDetail === 'function') {
        var tl = await plugin.getTopListDetail(item);
        return {
          info: (tl && tl.topListItem) ? tl.topListItem : item,
          musicList: (tl && Array.isArray(tl.musicList)) ? tl.musicList : []
        };
      }
      if (kind === 'album' && typeof plugin.getAlbumInfo === 'function') {
        var al = await plugin.getAlbumInfo(item, params.page || 1);
        return {
          info: (al && al.albumItem) ? al.albumItem : item,
          musicList: (al && Array.isArray(al.musicList)) ? al.musicList : []
        };
      }
      if (kind === 'sheet' && typeof plugin.getMusicSheetInfo === 'function') {
        var sh = await plugin.getMusicSheetInfo(item, params.page || 1);
        return {
          info: (sh && sh.sheetItem) ? sh.sheetItem : item,
          musicList: (sh && Array.isArray(sh.musicList)) ? sh.musicList : []
        };
      }
      return { info: item, musicList: [item] };
    }

    if (op === 'resolveStream') {
      var musicItem = params.item || {};
      var url = '';
      var headers = {};
      var userAgent = '';
      var matchedQuality = '';

      if (typeof plugin.getMediaSource === 'function') {
        var qualities = (Array.isArray(params.qualities) && params.qualities.length > 0)
          ? params.qualities.slice()
          : ['super', 'high', 'standard', 'low'];
        if (musicItem.qualities && typeof musicItem.qualities === 'object') {
          var qKeys = Object.keys(musicItem.qualities);
          if (qKeys.length > 0) {
            var qRankMap = {
              'super': ['super', 'flac24bit', 'hires', 'master', 'flac', 'ape', 'wav'],
              'high': ['high', '320k', 'hq', 'flac'],
              'standard': ['standard', '192k', '128k', 'mp3'],
              'low': ['low', '128k', '96k', '64k']
            };
            var preferredAvail = [];
            qualities.forEach(function(q) {
              var aliases = qRankMap[q] || [q];
              aliases.forEach(function(a) {
                for (var ki = 0; ki < qKeys.length; ki++) {
                  if (qKeys[ki].toLowerCase() === a && preferredAvail.indexOf(qKeys[ki]) < 0) {
                    preferredAvail.push(qKeys[ki]);
                  }
                }
              });
            });
            var remaining = qKeys.filter(function(q) { return preferredAvail.indexOf(q) < 0; });
            qualities = preferredAvail.concat(remaining);
          }
        }
        var lastErr = null;
        for (var qi = 0; qi < qualities.length; qi++) {
          try {
            var src = await plugin.getMediaSource(musicItem, qualities[qi]);
            if (src && typeof src.url === 'string' && src.url.trim()) {
              url = src.url.trim();
              matchedQuality = String(qualities[qi] || '');
              if (src.headers && typeof src.headers === 'object') headers = src.headers;
              if (src.userAgent) userAgent = String(src.userAgent);
              break;
            }
          } catch (e) {
            lastErr = e;
          }
        }
        if (!url && typeof musicItem.url === 'string' && /^https?:\/\//i.test(musicItem.url)) {
          url = musicItem.url.trim();
        }
        if (!url && lastErr) throw lastErr;
      } else if (typeof musicItem.url === 'string' && musicItem.url.trim()) {
        url = musicItem.url.trim();
      }

      var rawLrc = (typeof musicItem.rawLrc === 'string') ? musicItem.rawLrc : '';
      var translation = '';
      if (typeof plugin.getLyric === 'function') {
        try {
          var lyr = await plugin.getLyric(musicItem);
          if (lyr && typeof lyr === 'object') {
            if (typeof lyr.rawLrc === 'string' && lyr.rawLrc.trim()) rawLrc = lyr.rawLrc;
            if (typeof lyr.translation === 'string' && lyr.translation.trim()) translation = lyr.translation;
          } else if (typeof lyr === 'string' && lyr.trim()) {
            rawLrc = lyr;
          }
        } catch (_) {}
      }

      return {
        url: url,
        headers: headers,
        userAgent: userAgent,
        rawLrc: rawLrc,
        translation: translation,
        quality: matchedQuality
      };
    }

    throw new Error('Unknown MusicFree op: ' + op);
  }

  Promise.resolve().then(run).then(finishOk, finishErr);
})();
''';
}

class _MusicFreeInvokePayload {
  const _MusicFreeInvokePayload({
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
