import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:qjs/qjs.dart';

import '../../domain/entities/online_source_entities.dart';
import '../datasources/remote/sync_winhttp_client.dart';
import 'online_js_crypto.dart';

/// Isolated QuickJS-ng runtime for **LX Music (落雪音乐) `.js` custom sources**.
///
/// Runs inside a background worker Isolate with strict memory/stack/deadline
/// caps and SSRF-protected synchronous WinHTTP networking. Implements the LX
/// Music Desktop User API (`globalThis.lx`): `EVENT_NAMES`, `on`, `send`,
/// `request`, `currentScriptInfo`, `version`, `env`, and `utils`
/// (`buffer`, `crypto.md5/randomBytes/aesEncrypt`, `zlib.inflate/deflate`).
abstract final class LxMusicJsRuntime {
  /// Infers an LX Music platform code (`kw` / `kg` / `tx` / `wy` / `mg` or an
  /// exact custom code from [availableCodes]) from a source or track platform
  /// hint string.
  static String? inferPlatformCode(
    String hint, {
    Iterable<String>? availableCodes,
  }) {
    final normalized = hint.trim().toLowerCase();
    final avail = availableCodes
            ?.map((c) => c.trim().toLowerCase())
            .where((c) => c.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];

    if (normalized.isNotEmpty && avail.contains(normalized)) {
      return normalized;
    }

    String? mapped;
    if (normalized == 'kw' ||
        normalized.contains('kuwo') ||
        normalized.contains('酷我')) {
      mapped = 'kw';
    } else if (normalized == 'kg' ||
        normalized.contains('kugou') ||
        normalized.contains('酷狗')) {
      mapped = 'kg';
    } else if (normalized == 'tx' ||
        normalized == 'qq' ||
        normalized.contains('qq音乐') ||
        normalized.contains('qq music') ||
        normalized.contains('tencent') ||
        normalized.contains('企鹅')) {
      mapped = 'tx';
    } else if (normalized == 'wy' ||
        normalized == '163' ||
        normalized.contains('netease') ||
        normalized.contains('cloudmusic') ||
        normalized.contains('网易')) {
      mapped = 'wy';
    } else if (normalized == 'mg' ||
        normalized.contains('migu') ||
        normalized.contains('咪咕')) {
      mapped = 'mg';
    }

    if (mapped != null) {
      if (avail.isEmpty || avail.contains(mapped)) return mapped;
    }
    if (avail.length == 1) return avail.first;
    return null;
  }

  /// Normalizes a track metadata map (e.g. from MusicFree or audio queue) into
  /// LX Music's expected `musicInfo` shape (`songmid`, `id`, `hash`, `name`,
  /// `singer`, `albumName`, `interval`, plus preserved plugin fields).
  static Map<String, dynamic> normalizeMusicInfo(Map<String, dynamic> raw) {
    final out = Map<String, dynamic>.from(raw);
    String rawId =
        (raw['songmid'] ?? raw['id'] ?? raw['hash'] ?? '').toString().trim();

    // Unwrap nested `_src` platform metadata or prefixed IDs (e.g. `netease_12345`)
    // produced by some multi-source MusicFree plugins when forwarding to LX Music.
    final rawSrc = raw['_src'];
    if (rawSrc is Map) {
      for (final entry in rawSrc.values) {
        if (entry is Map) {
          final nestedId = (entry['songmid'] ?? entry['id'] ?? entry['hash'] ?? '')
              .toString()
              .trim();
          if (nestedId.isNotEmpty) {
            rawId = nestedId;
            break;
          }
        }
      }
    }
    final prefixMatch = RegExp(
      r'^(?:netease|wy|qq|tx|kugou|kg|kuwo|kw|migu|mg)[_:-](.+)$',
      caseSensitive: false,
    ).firstMatch(rawId);
    final id = (prefixMatch?.group(1) ?? rawId).trim();

    final title = (raw['name'] ?? raw['title'] ?? '').toString().trim();
    final artist = (raw['singer'] ?? raw['artist'] ?? '').toString().trim();
    final album = (raw['albumName'] ?? raw['album'] ?? '').toString().trim();
    if (id.isNotEmpty) {
      if ((out['songmid'] ?? '').toString().trim().isEmpty ||
          prefixMatch != null ||
          rawSrc is Map) {
        out['songmid'] = id;
      }
      if ((out['id'] ?? '').toString().trim().isEmpty ||
          prefixMatch != null ||
          rawSrc is Map) {
        out['id'] = id;
      }
      if ((out['hash'] ?? '').toString().trim().isEmpty ||
          prefixMatch != null ||
          rawSrc is Map) {
        out['hash'] = id;
      }
    }
    if ((out['name'] ?? '').toString().trim().isEmpty && title.isNotEmpty) {
      out['name'] = title;
    }
    if ((out['singer'] ?? '').toString().trim().isEmpty && artist.isNotEmpty) {
      out['singer'] = artist;
    }
    if ((out['albumName'] ?? '').toString().trim().isEmpty && album.isNotEmpty) {
      out['albumName'] = album;
    }
    return out;
  }

  /// Evaluates [source] inside QuickJS and verifies its `lx.send('inited', ...)`
  /// handshake and `lx.on('request', ...)` handler registration.
  static Future<LxMusicScriptInfo> inspect({
    required OnlineRuleSource source,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
    bool useBackgroundIsolate = true,
  }) async {
    final res = await _invoke(
      source: source,
      op: 'inspect',
      params: const {},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    if (res is! Map) {
      throw StateError('LX Music script failed to initialize');
    }
    final map = Map<String, dynamic>.from(res);
    if (map['status'] == false) {
      final msg = (map['message'] ?? 'LX Music script reported status=false')
          .toString();
      throw StateError(msg);
    }
    if (map['hasRequestHandler'] != true) {
      throw StateError(
        'LX Music script did not register lx.on(EVENT_NAMES.request, ...)',
      );
    }
    final rawSources = map['sources'];
    final caps = <String, LxMusicPlatformCapability>{};
    if (rawSources is Map) {
      rawSources.forEach((k, v) {
        final code = k.toString().trim().toLowerCase();
        if (code.isEmpty || v is! Map) return;
        final name = (v['name'] ?? code).toString().trim();
        final rawActions = v['actions'];
        final actions = rawActions is List
            ? [
                for (final a in rawActions)
                  if (a != null && a.toString().trim().isNotEmpty)
                    a.toString().trim(),
              ]
            : const ['musicUrl'];
        // Official LX Music spec uses `qualitys` (and some scripts write `qualities`).
        final rawQuals = v['qualitys'] ?? v['qualities'];
        final qualities = rawQuals is List
            ? [
                for (final q in rawQuals)
                  if (q != null && q.toString().trim().isNotEmpty)
                    q.toString().trim(),
              ]
            : const ['128k', '320k', 'flac'];
        caps[code] = LxMusicPlatformCapability(
          code: code,
          name: name.isNotEmpty ? name : code,
          actions: actions,
          qualities: qualities,
        );
      });
    }
    if (caps.isEmpty) {
      throw StateError('LX Music script initialized with no audio platforms');
    }
    return LxMusicScriptInfo(
      name: (source.engineConfig['name'] ?? source.name).toString(),
      version: (source.engineConfig['version'] ?? '').toString(),
      author: (source.engineConfig['author'] ?? '').toString(),
      description: (source.engineConfig['description'] ?? '').toString(),
      sources: caps,
    );
  }

  /// Resolves a playable audio stream URL (and optional synced lyrics if
  /// supported by the script) using [preferredAudioQuality] with automatic
  /// quality downgrade cascade.
  static Future<OnlineResolvedStream> resolveMusicUrl({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
    bool followSystemProxy = true,
    bool allowNetwork = true,
    bool allowLoopbackForTest = false,
    Duration timeout = const Duration(seconds: 12),
    bool useBackgroundIsolate = true,
  }) async {
    final normalizedInfo = normalizeMusicInfo(musicInfo);
    final res = await _invoke(
      source: source,
      op: 'resolveMusicUrl',
      params: {
        'platformHint': platformHint,
        'musicInfo': normalizedInfo,
        'qualities': preferredAudioQuality.lxQualityCascade,
      },
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: timeout,
      useBackgroundIsolate: useBackgroundIsolate,
    );
    if (res is! Map) {
      throw StateError('LX Music request returned empty result');
    }
    final streamUrl = (res['url'] ?? '').toString().trim();
    if (streamUrl.isEmpty) {
      throw StateError('LX Music request returned no playable stream URL');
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

    final rawLrc = (res['lyric'] ?? '').toString().trim();
    final tlyric = (res['tlyric'] ?? '').toString().trim();
    String? combinedLyrics;
    if (rawLrc.isNotEmpty && tlyric.isNotEmpty) {
      combinedLyrics = '$rawLrc\n$tlyric';
    } else if (rawLrc.isNotEmpty) {
      combinedLyrics = rawLrc;
    } else if (tlyric.isNotEmpty) {
      combinedLyrics = tlyric;
    }

    final qualityStr = (res['quality'] ?? '').toString().trim();
    return OnlineResolvedStream(
      streamUrl: streamUrl,
      headers: headers,
      lyricsTextOrUrl: combinedLyrics,
      resolvedQuality: qualityStr.isEmpty ? null : qualityStr,
      resolvedByLx: true,
    );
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
      throw StateError('LX Music scriptCode is empty');
    }
    final payload = _LxInvokePayload(
      scriptCode: script,
      scriptInfoJson: jsonEncode({
        'name': (source.engineConfig['name'] ?? source.name).toString(),
        'description': (source.engineConfig['description'] ?? '').toString(),
        'version': (source.engineConfig['version'] ?? '').toString(),
        'author': (source.engineConfig['author'] ?? '').toString(),
        'homepage': source.normalizedBaseUrl,
        'rawScript': script,
      }),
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

  static String _invokeSync(_LxInvokePayload payload) {
    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: true,
        memoryLimit: 128 * 1024 * 1024,
        maxStackSize: 2 * 1024 * 1024,
      ),
    );
    final rng = Random.secure();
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
              case 'http':
                if (!payload.allowNetwork) {
                  throw StateError('JS network access is disabled in Settings');
                }
                if (++networkCount > 96) {
                  throw StateError('LX Music script exceeded max network requests');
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
                    'statusCode': resp.statusCode,
                    'statusMessage': '${resp.statusCode}',
                    'finalUrl': resp.finalUrl,
                    'headers': resp.headers,
                    'body': resp.body,
                    'isBinary': resp.isBinary,
                  }),
                );

              case 'md5':
                return JSValue.string(rt, OnlineJsCrypto.md5Hex(arg(1)));

              case 'randomBytes':
                final size = (int.tryParse(arg(1)) ?? 16).clamp(1, 256);
                final bytes = List<int>.generate(size, (_) => rng.nextInt(256));
                return JSValue.string(rt, OnlineJsCrypto.hexEncode(bytes));

              case 'aesEncrypt':
                final dataBytes = OnlineJsCrypto.hexDecode(arg(1));
                final rawMode = arg(2, 'aes-128-ecb').toLowerCase();
                final modePart = rawMode.contains('cbc') ? 'CBC' : 'ECB';
                final keyBytes = OnlineJsCrypto.hexDecode(arg(3));
                final ivHex = arg(4);
                final ivBytes =
                    ivHex.isEmpty ? null : OnlineJsCrypto.hexDecode(ivHex);
                final out = OnlineJsCrypto.symmetricTransform(
                  transformation: 'AES/$modePart/PKCS5Padding',
                  encrypt: true,
                  data: dataBytes,
                  key: keyBytes,
                  iv: ivBytes,
                );
                return JSValue.string(rt, OnlineJsCrypto.hexEncode(out));

              case 'zlibInflate':
                final compressed = OnlineJsCrypto.hexDecode(arg(1));
                final inflated = ZLibDecoder().decodeBytes(compressed);
                return JSValue.string(rt, OnlineJsCrypto.hexEncode(inflated));

              case 'zlibDeflate':
                final raw = OnlineJsCrypto.hexDecode(arg(1));
                final deflated = ZLibEncoder().encode(raw);
                return JSValue.string(rt, OnlineJsCrypto.hexEncode(deflated));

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
            return JSValue.string(rt, '__LX_HOST_ERR__:$e');
          }
        },
        name: '__lxHost',
        length: 6,
      );

      rt.global['__lxHost'] = hostFn.asValue;
      rt.global['__lxScriptInfoJson'] = JSValue.string(rt, payload.scriptInfoJson);
      rt.global['__lxOp'] = JSValue.string(rt, payload.op);
      rt.global['__lxParamsJson'] = JSValue.string(rt, payload.paramsJson);
      rt.setDeadline(Duration(milliseconds: payload.timeoutMs));

      // 1. Install globalThis.lx / window.lx / utils / Buffer shims.
      rt.evaluateJavascript(_lxBootstrapJs, sourceUrl: 'lx_bootstrap.js');

      // 2. Evaluate the LX Music custom source script (runs top-level init).
      rt.evaluateJavascript(payload.scriptCode, sourceUrl: 'lx_custom_source.js');

      // Drain any async initialization microtasks (e.g. async IIFE calling lx.send('inited')).
      for (var step = 0; step < 256; step++) {
        final initedVal = rt.global['__lxInited'];
        if (initedVal.isBoolean && initedVal.asBoolean) break;
        final progressed = rt.drainMicrotasks(maxMicrotasksHint: 64);
        if (!progressed) break;
      }

      // 3. Dispatch inspect or resolveMusicUrl and pump microtasks.
      rt.evaluateJavascript(_lxDispatchJs, sourceUrl: 'lx_dispatch.js');
      for (var step = 0; step < 512; step++) {
        final doneVal = rt.global['__lxDone'];
        if (doneVal.isBoolean && doneVal.asBoolean) break;
        final progressed = rt.drainMicrotasks(maxMicrotasksHint: 64);
        if (!progressed) break;
      }

      rt.clearDeadline();

      final errVal = rt.global['__lxError'];
      if (!errVal.isNull && !errVal.isUndefined) {
        final errStr = _jsStr(rt, errVal);
        if (errStr.isNotEmpty) {
          throw StateError('LX Music JS error: $errStr');
        }
      }

      final resVal = rt.global['__lxResultJson'];
      if (resVal.isNull || resVal.isUndefined) return '';
      return _jsStr(rt, resVal);
    } on JSException catch (e) {
      throw StateError('LX Music JS error: $e');
    } on JSNativeException catch (e) {
      throw StateError('LX Music JS native error: $e');
    } finally {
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

  static const String _lxBootstrapJs = r'''
(function() {
  function __host() {
    var args = Array.prototype.slice.call(arguments);
    var r = __lxHost.apply(null, args);
    if (typeof r === 'string' && r.indexOf('__LX_HOST_ERR__:') === 0) {
      throw new Error(r.substring('__LX_HOST_ERR__:'.length));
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
  // support; delayed timeout watchdogs (> 0) do not prematurely reject
  // synchronous WinHTTP requests (WinHTTP enforces real timeouts in Dart).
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

  if (typeof globalThis.URLSearchParams === 'undefined') {
    globalThis.URLSearchParams = function(init) {
      this._entries = [];
      if (typeof init === 'string') {
        var s = init.replace(/^\?/, '');
        if (s) {
          var self = this;
          s.split('&').forEach(function(pair) {
            var idx = pair.indexOf('=');
            if (idx < 0) self._entries.push([decodeURIComponent(pair), '']);
            else self._entries.push([decodeURIComponent(pair.slice(0, idx)), decodeURIComponent(pair.slice(idx + 1).replace(/\+/g, ' '))]);
          });
        }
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

  globalThis.module = { exports: {} };
  globalThis.exports = globalThis.module.exports;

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

  function LxBuffer(hex) {
    this._hex = hex || '';
    this.length = Math.floor(this._hex.length / 2);
  }
  LxBuffer.from = function(input, enc) {
    if (input instanceof LxBuffer) return new LxBuffer(input._hex);
    if (Array.isArray(input) || input instanceof Uint8Array) {
      var h = '';
      for (var i = 0; i < input.length; i++) {
        h += (Number(input[i]) & 0xFF).toString(16).padStart(2, '0');
      }
      return new LxBuffer(h);
    }
    var s = String(input || '');
    var e = String(enc || 'utf8').toLowerCase();
    if (e === 'hex') return new LxBuffer(s.replace(/[^0-9a-fA-F]/g, ''));
    if (e === 'base64' || e === 'base64url') return new LxBuffer(__host('b64ToHex', s));
    if (e === 'latin1' || e === 'binary') return new LxBuffer(__hexFromLatin1(s));
    return new LxBuffer(__host('utf8ToHex', s));
  };
  LxBuffer.alloc = function(size, fill) {
    var b = (Number(fill || 0) & 0xFF).toString(16).padStart(2, '0');
    return new LxBuffer(b.repeat(Math.max(0, Number(size || 0))));
  };
  LxBuffer.isBuffer = function(v) { return v instanceof LxBuffer; };
  LxBuffer.prototype.toString = function(enc) {
    var e = String(enc || 'utf8').toLowerCase();
    if (e === 'hex') return this._hex;
    if (e === 'base64') return __host('hexToB64', this._hex);
    if (e === 'latin1' || e === 'binary') return __latin1FromHex(this._hex);
    return __host('hexToUtf8', this._hex);
  };
  globalThis.Buffer = LxBuffer;

  globalThis.atob = function(b64) { return __latin1FromHex(__host('b64ToHex', String(b64 || ''))); };
  globalThis.btoa = function(str) { return __host('hexToB64', __hexFromLatin1(String(str || ''))); };

  function __toHex(v) {
    if (v instanceof LxBuffer) return v._hex;
    if (Array.isArray(v) || v instanceof Uint8Array) return LxBuffer.from(v)._hex;
    return __host('utf8ToHex', String(v || ''));
  }

  function __serializeForm(obj) {
    var parts = [];
    Object.keys(obj || {}).forEach(function(k) {
      var v = obj[k];
      if (v !== undefined && v !== null) {
        parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(v)));
      }
    });
    return parts.join('&');
  }

  var EVENT_NAMES = {
    inited: 'inited',
    request: 'request',
    updateAlert: 'updateAlert'
  };

  globalThis.__lxInited = false;
  globalThis.__lxInitData = null;
  globalThis.__lxRequestHandler = null;

  var scriptInfo = {};
  try { scriptInfo = JSON.parse(globalThis.__lxScriptInfoJson || '{}'); } catch (_) {}

  globalThis.lx = {
    EVENT_NAMES: EVENT_NAMES,
    version: '2.0.0',
    env: 'desktop',
    currentScriptInfo: scriptInfo,
    on: function(eventName, handler) {
      if (eventName === EVENT_NAMES.request && typeof handler === 'function') {
        globalThis.__lxRequestHandler = handler;
      }
    },
    send: function(eventName, data) {
      if (eventName === EVENT_NAMES.inited) {
        globalThis.__lxInited = true;
        globalThis.__lxInitData = data || {};
      }
      return Promise.resolve();
    },
    request: function(url, options, callback) {
      if (typeof options === 'function') {
        callback = options;
        options = {};
      }
      options = options || {};
      var method = String(options.method || 'GET').toUpperCase();
      var headers = Object.assign({}, options.headers || {});
      var body = '';
      if (options.form && typeof options.form === 'object') {
        body = __serializeForm(options.form);
        if (!headers['Content-Type'] && !headers['content-type']) {
          headers['Content-Type'] = 'application/x-www-form-urlencoded';
        }
      } else if (options.body !== undefined && options.body !== null) {
        if (typeof options.body === 'string') {
          body = options.body;
        } else if (typeof options.body === 'object') {
          body = JSON.stringify(options.body);
          if (!headers['Content-Type'] && !headers['content-type']) {
            headers['Content-Type'] = 'application/json';
          }
        } else {
          body = String(options.body);
        }
      }
      var followRedirects = (options.follow_max === 0 || options.maxRedirects === 0 || options.followRedirect === false) ? 'false' : 'true';
      var reqTimeout = (typeof options.timeout === 'number' && options.timeout > 0) ? String(Math.round(options.timeout)) : '';
      try {
        var raw = JSON.parse(__host('http', method, String(url || ''), JSON.stringify(headers), body, followRedirects, reqTimeout));
        var parsedBody = raw.body;
        if (!raw.isBinary && typeof parsedBody === 'string') {
          var t = parsedBody.trim();
          if ((t.startsWith('{') && t.endsWith('}')) || (t.startsWith('[') && t.endsWith(']'))) {
            try { parsedBody = JSON.parse(t); } catch (_) {}
          }
        }
        var respObj = {
          statusCode: raw.statusCode || 200,
          statusMessage: raw.statusMessage || '200',
          headers: raw.headers || {},
          body: parsedBody,
          raw: raw.body
        };
        if (typeof callback === 'function') {
          Promise.resolve().then(function() { callback(null, respObj, parsedBody); });
        }
      } catch (e) {
        if (typeof callback === 'function') {
          Promise.resolve().then(function() { callback(e, null, null); });
        }
      }
      return function cancelRequest() {};
    },
    utils: {
      buffer: {
        from: function(input, enc) { return LxBuffer.from(input, enc); },
        bufToString: function(buf, enc) {
          return (buf instanceof LxBuffer ? buf : LxBuffer.from(buf)).toString(enc || 'utf8');
        }
      },
      crypto: {
        md5: function(str) { return __host('md5', String(str || '')); },
        randomBytes: function(size) { return new LxBuffer(__host('randomBytes', String(size || 16))); },
        aesEncrypt: function(buf, mode, key, iv) {
          var outHex = __host('aesEncrypt', __toHex(buf), String(mode || 'aes-128-ecb'), __toHex(key), iv ? __toHex(iv) : '');
          return new LxBuffer(outHex);
        }
      },
      zlib: {
        inflate: function(buf) {
          return Promise.resolve(new LxBuffer(__host('zlibInflate', __toHex(buf))));
        },
        deflate: function(buf) {
          return Promise.resolve(new LxBuffer(__host('zlibDeflate', __toHex(buf))));
        }
      }
    }
  };
})();
''';

  static const String _lxDispatchJs = r'''
(function() {
  globalThis.__lxDone = false;
  globalThis.__lxError = null;
  globalThis.__lxResultJson = '';

  function finishOk(val) {
    try {
      globalThis.__lxResultJson = JSON.stringify(val === undefined ? null : val);
    } catch (e) {
      globalThis.__lxError = String(e);
    }
    globalThis.__lxDone = true;
  }
  function finishErr(err) {
    globalThis.__lxError = (err && err.message) ? String(err.message) : String(err);
    globalThis.__lxDone = true;
  }

  function inferPlatform(hint, available) {
    var h = String(hint || '').trim().toLowerCase();
    if (h && available.indexOf(h) >= 0) return h;
    var mapped = null;
    if (h === 'kw' || h.indexOf('kuwo') >= 0 || h.indexOf('酷我') >= 0) mapped = 'kw';
    else if (h === 'kg' || h.indexOf('kugou') >= 0 || h.indexOf('酷狗') >= 0) mapped = 'kg';
    else if (h === 'tx' || h === 'qq' || h.indexOf('tencent') >= 0 || h.indexOf('企鹅') >= 0) mapped = 'tx';
    else if (h === 'wy' || h === '163' || h.indexOf('netease') >= 0 || h.indexOf('网易') >= 0) mapped = 'wy';
    else if (h === 'mg' || h.indexOf('migu') >= 0 || h.indexOf('咪咕') >= 0) mapped = 'mg';
    if (mapped && available.indexOf(mapped) >= 0) return mapped;
    if (available.length === 1) return available[0];
    return null;
  }

  async function run() {
    var op = globalThis.__lxOp;
    var initData = globalThis.__lxInitData || {};
    var sources = (initData && typeof initData.sources === 'object') ? initData.sources : {};
    var hasHandler = typeof globalThis.__lxRequestHandler === 'function';

    if (op === 'inspect') {
      if (!globalThis.__lxInited) {
        throw new Error('LX Music script did not call lx.send(EVENT_NAMES.inited, ...)');
      }
      return {
        status: initData.status !== false,
        message: initData.message || '',
        hasRequestHandler: hasHandler,
        sources: sources
      };
    }

    if (op === 'resolveMusicUrl') {
      if (!hasHandler) {
        throw new Error('LX Music script has no registered request handler');
      }
      var params = JSON.parse(globalThis.__lxParamsJson || '{}');
      var available = Object.keys(sources);
      var targetSource = inferPlatform(params.platformHint || '', available);
      if (!targetSource) {
        throw new Error('No matching platform in LX Music source for hint: ' + (params.platformHint || 'unknown'));
      }
      var cap = sources[targetSource] || {};
      var declaredQuals = Array.isArray(cap.qualitys) ? cap.qualitys : (Array.isArray(cap.qualities) ? cap.qualities : []);
      var preferred = Array.isArray(params.qualities) && params.qualities.length > 0
        ? params.qualities
        : ['flac24bit', 'flac', '320k', '128k'];
      var tryQuals = declaredQuals.length > 0
        ? preferred.filter(function(q) { return declaredQuals.indexOf(q) >= 0; })
        : preferred;
      if (tryQuals.length === 0) tryQuals = declaredQuals.length > 0 ? declaredQuals : preferred;

      var url = '';
      var headers = {};
      var matchedQuality = '';
      var lastErr = null;
      for (var i = 0; i < tryQuals.length; i++) {
        try {
          var res = await globalThis.__lxRequestHandler({
            source: targetSource,
            action: 'musicUrl',
            info: {
              type: tryQuals[i],
              musicInfo: params.musicInfo || {}
            }
          });
          if (typeof res === 'string' && /^https?:\/\//i.test(res.trim())) {
            url = res.trim();
            matchedQuality = String(tryQuals[i] || '');
            break;
          }
          if (res && typeof res === 'object' && typeof res.url === 'string' && /^https?:\/\//i.test(res.url.trim())) {
            url = res.url.trim();
            matchedQuality = String(tryQuals[i] || '');
            if (res.headers && typeof res.headers === 'object') headers = res.headers;
            break;
          }
        } catch (e) {
          lastErr = e;
        }
      }
      if (!url) {
        throw lastErr || new Error('LX Music handler returned no playable URL');
      }

      var lyric = '';
      var tlyric = '';
      var actions = Array.isArray(cap.actions) ? cap.actions : [];
      if (actions.indexOf('lyric') >= 0) {
        try {
          var lyr = await globalThis.__lxRequestHandler({
            source: targetSource,
            action: 'lyric',
            info: { musicInfo: params.musicInfo || {} }
          });
          if (typeof lyr === 'string') {
            lyric = lyr;
          } else if (lyr && typeof lyr === 'object') {
            if (typeof lyr.lyric === 'string') lyric = lyr.lyric;
            if (typeof lyr.tlyric === 'string') tlyric = lyr.tlyric;
          }
        } catch (_) {}
      }

      return {
        url: url,
        headers: headers,
        lyric: lyric,
        tlyric: tlyric,
        platform: targetSource,
        quality: matchedQuality
      };
    }

    throw new Error('Unknown LX Music op: ' + op);
  }

  Promise.resolve().then(run).then(finishOk, finishErr);
})();
''';
}

class _LxInvokePayload {
  const _LxInvokePayload({
    required this.scriptCode,
    required this.scriptInfoJson,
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
  final String scriptInfoJson;
  final String op;
  final String paramsJson;
  final Map<String, String> sourceHeaders;
  final String? httpProxy;
  final bool followSystemProxy;
  final bool allowNetwork;
  final bool allowLoopbackForTest;
  final int timeoutMs;
}
