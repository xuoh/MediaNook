import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:enough_convert/enough_convert.dart';
import 'package:qjs/qjs.dart';

import '../../../core/utils/text_encoding.dart';
import '../datasources/remote/sync_winhttp_client.dart';
import 'online_js_crypto.dart';
import 'online_rule_evaluator.dart';

/// Immutable snapshot of execution inputs passed into an isolated QuickJS
/// sandbox run (all fields are Isolate-sendable primitives/collections).
class OnlineJsEvalContext {
  const OnlineJsEvalContext({
    required this.script,
    this.result = '',
    this.nodeRaw,
    this.baseUrl = '',
    this.key = '',
    this.page = 1,
    this.title = '',
    this.jsLib = '',
    this.sourceName = '',
    this.sourceUrl = '',
    this.sourceGroup = '',
    this.sourceHeaders = const {},
    this.charset = '',
    this.variables = const {},
    this.httpProxy,
    this.followSystemProxy = true,
    this.allowNetwork = true,
    this.allowLoopbackForTest = false,
    this.timeout = const Duration(seconds: 3),
    this.memoryLimitBytes = 32 * 1024 * 1024,
    this.maxNetworkRequests = 5,
  });

  final String script;

  /// String representation of the current `result` variable in JS.
  final String result;

  /// Raw JSON or HTML representation of the active element node for
  /// `java.getString(...)` / `java.getElements(...)` queries (defaults to
  /// [result] when omitted).
  final String? nodeRaw;

  final String baseUrl;
  final String key;
  final int page;
  final String title;
  final String jsLib;
  final String sourceName;
  final String sourceUrl;
  final String sourceGroup;
  final Map<String, String> sourceHeaders;
  final String charset;
  final Map<String, String> variables;
  final String? httpProxy;
  final bool followSystemProxy;
  final bool allowNetwork;
  final bool allowLoopbackForTest;
  final Duration timeout;
  final int memoryLimitBytes;
  final int maxNetworkRequests;
}

/// Output returned from a single sandboxed QuickJS script evaluation.
class OnlineJsEvalOutput {
  const OnlineJsEvalOutput({
    required this.value,
    required this.variables,
    this.logs = const [],
  });

  /// Evaluated return value coerced to String (JSON-encoded when JS returned
  /// an Object or Array).
  final String value;

  /// Updated Legado variable map (`java.put` / `book.putVariable`).
  final Map<String, String> variables;

  /// Captured `java.log` / `console.log` entries (capped at 32).
  final List<String> logs;
}

/// Sandboxed QuickJS-ng execution engine for Legado-compatible `@js:` / `<js>`
/// / `{{expr}}` rules.
///
/// Security guarantees:
/// - Zero filesystem, registry, process, or environment APIs exposed to JS;
/// - Hard heap limit (default 32 MB) and stack limit (512 KB);
/// - Uncatchable deadline interruption (default 3 seconds) kills infinite loops;
/// - Optional `java.ajax` / `java.get` / `java.post` bridge enforces strict
///   SSRF protection (blocks loopback/private/metadata IPs & non-HTTP schemes)
///   and caps sub-requests per evaluation.
abstract final class OnlineJsSandbox {
  /// Evaluates [ctx] in a fresh background Dart [Isolate] so heavy scripts or
  /// synchronous `java.ajax` calls never block the Flutter UI thread.
  static Future<OnlineJsEvalOutput> evaluate(OnlineJsEvalContext ctx) {
    return Isolate.run(() => evaluateSync(ctx));
  }

  /// Evaluates a homogeneous batch of item scripts (e.g. computing chapter URLs
  /// across hundreds or thousands of TOC items) inside ONE background Isolate
  /// and ONE reused QuickJS runtime so 2,000 chapters finish in milliseconds
  /// while keeping strict memory & deadline isolation.
  static Future<({List<String> values, Map<String, String> variables})>
      evaluateBatch({
    required List<({String script, String result, String nodeRaw, String title})>
        items,
    required OnlineJsEvalContext template,
    bool useBackgroundIsolate = true,
  }) async {
    if (items.isEmpty) {
      return (values: const <String>[], variables: template.variables);
    }
    if (!useBackgroundIsolate) {
      return evaluateBatchSync(items: items, template: template);
    }
    return Isolate.run(
      () => evaluateBatchSync(items: items, template: template),
    );
  }

  static ({List<String> values, Map<String, String> variables})
      evaluateBatchSync({
    required List<({String script, String result, String nodeRaw, String title})>
        items,
    required OnlineJsEvalContext template,
  }) {
    if (items.isEmpty) {
      return (values: const <String>[], variables: template.variables);
    }
    final vars = Map<String, String>.from(template.variables);
    var currentNodeRaw = template.nodeRaw ?? template.result;
    var currentBaseUrl = template.baseUrl;
    var networkCount = 0;

    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: false,
        memoryLimit: template.memoryLimitBytes < 48 * 1024 * 1024
            ? 48 * 1024 * 1024
            : template.memoryLimitBytes,
        maxStackSize: 512 * 1024,
      ),
    );

    try {
      final hostBridge = _createHostBridge(
        rt: rt,
        ctx: template,
        vars: vars,
        logs: <String>[],
        getNodeRaw: () => currentNodeRaw,
        setNodeRaw: (v) => currentNodeRaw = v,
        getBaseUrl: () => currentBaseUrl,
        setBaseUrl: (v) => currentBaseUrl = v,
        nextNetworkCount: () => ++networkCount,
      );
      rt.global['__mnHost'] = hostBridge.asValue;
      rt.global['__mnInitJson'] = JSValue.string(
        rt,
        jsonEncode({
          'result': '',
          'src': '',
          'baseUrl': template.baseUrl,
          'key': template.key,
          'page': template.page,
          'title': template.title,
          'sourceName': template.sourceName,
          'sourceUrl': template.sourceUrl,
          'sourceGroup': template.sourceGroup,
        }),
      );

      final batchTimeout = Duration(
        milliseconds: (template.timeout.inMilliseconds * 4).clamp(6000, 20000),
      );
      rt.setDeadline(batchTimeout);
      rt.evaluateJavascript(_sandboxBootstrapJs, sourceUrl: 'mn_bootstrap.js');
      if (template.jsLib.trim().isNotEmpty) {
        rt.evaluateJavascript(template.jsLib, sourceUrl: 'source_jslib.js');
      }

      final values = List<String>.filled(items.length, '');
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        currentNodeRaw = item.nodeRaw;
        currentBaseUrl = template.baseUrl;
        rt.global['result'] = JSValue.string(rt, item.result);
        rt.global['src'] = JSValue.string(rt, item.nodeRaw);
        rt.global['baseUrl'] = JSValue.string(rt, template.baseUrl);
        rt.global['title'] = JSValue.string(rt, item.title);
        try {
          // Wrap each item in an IIFE so `let`/`const` declarations in the rule
          // script don't collide across iterations!
          final wrapped = '(function(){\nreturn eval(${jsonEncode(item.script)});\n})()';
          final evaluated = rt.evaluateJavascript(
            wrapped,
            sourceUrl: 'rule_item_$i.js',
          );
          values[i] = _extractFinalJsResult(rt, evaluated);
        } catch (_) {
          values[i] = '';
        }
      }
      rt.clearDeadline();
      return (values: values, variables: vars);
    } on JSException catch (e) {
      throw StateError(e.toString());
    } on JSNativeException catch (e) {
      throw StateError(e.toString());
    } finally {
      rt.release();
    }
  }

  /// Synchronous evaluation (safe to invoke directly inside worker isolates or
  /// tests; [customNetworkHandler] is a test-only override for `java.ajax`).
  static OnlineJsEvalOutput evaluateSync(
    OnlineJsEvalContext ctx, {
    String Function({
      required String url,
      required String method,
      String? body,
      required Map<String, String> headers,
    })? customNetworkHandler,
  }) {
    final vars = Map<String, String>.from(ctx.variables);
    final logs = <String>[];
    var currentNodeRaw = ctx.nodeRaw ?? ctx.result;
    var currentBaseUrl = ctx.baseUrl;
    var networkCount = 0;

    final rt = JSRuntime.create(
      JSRuntimeConfig(
        enableEval: true,
        es6Proxy: true,
        microtaskQueue: false,
        memoryLimit: ctx.memoryLimitBytes,
        maxStackSize: 512 * 1024,
      ),
    );

    try {
      final hostBridge = _createHostBridge(
        rt: rt,
        ctx: ctx,
        vars: vars,
        logs: logs,
        getNodeRaw: () => currentNodeRaw,
        setNodeRaw: (v) => currentNodeRaw = v,
        getBaseUrl: () => currentBaseUrl,
        setBaseUrl: (v) => currentBaseUrl = v,
        nextNetworkCount: () => ++networkCount,
        customNetworkHandler: customNetworkHandler,
      );

      rt.global['__mnHost'] = hostBridge.asValue;
      rt.global['__mnInitJson'] = JSValue.string(
        rt,
        jsonEncode({
          'result': ctx.result,
          'src': currentNodeRaw,
          'baseUrl': ctx.baseUrl,
          'key': ctx.key,
          'page': ctx.page,
          'title': ctx.title,
          'sourceName': ctx.sourceName,
          'sourceUrl': ctx.sourceUrl,
          'sourceGroup': ctx.sourceGroup,
        }),
      );

      rt.setDeadline(ctx.timeout);

      // 1. Bootstrap sandbox globals, `java.*`, `atob`/`btoa`, and Rhino
      //    `JavaImporter` + `javax.crypto` / `android.util.Base64` shim.
      rt.evaluateJavascript(_sandboxBootstrapJs, sourceUrl: 'mn_bootstrap.js');

      // 2. Load optional source-level `jsLib`.
      if (ctx.jsLib.trim().isNotEmpty) {
        rt.evaluateJavascript(ctx.jsLib, sourceUrl: 'source_jslib.js');
      }

      // 3. Evaluate the user rule script directly in non-strict global scope
      //    (so Legado `with(javaImport)` and implicit `result` expression value
      //    behave identically to Rhino).
      final evaluated = rt.evaluateJavascript(
        ctx.script,
        sourceUrl: 'rule_script.js',
      );

      final outStr = _extractFinalJsResult(rt, evaluated);
      rt.clearDeadline();

      return OnlineJsEvalOutput(
        value: outStr,
        variables: vars,
        logs: logs,
      );
    } on JSException catch (e) {
      throw StateError(e.toString());
    } on JSNativeException catch (e) {
      throw StateError(e.toString());
    } finally {
      rt.release();
    }
  }

  static JSFunction _createHostBridge({
    required JSRuntime rt,
    required OnlineJsEvalContext ctx,
    required Map<String, String> vars,
    required List<String> logs,
    required String Function() getNodeRaw,
    required void Function(String) setNodeRaw,
    required String Function() getBaseUrl,
    required void Function(String) setBaseUrl,
    required int Function() nextNetworkCount,
    String Function({
      required String url,
      required String method,
      String? body,
      required Map<String, String> headers,
    })? customNetworkHandler,
  }) {
    return JSFunction.createFromHostFunction(
      rt,
      (rt, thisVal, args) {
        if (args.isEmpty) return JSValue.string(rt, '');
        final op = _jsToString(rt, args[0]);
        String arg(int i, [String fallback = '']) =>
            i < args.length ? _jsToString(rt, args[i]) : fallback;

        try {
          switch (op) {
            case 'getString':
              final rule = arg(1);
              final isUrl = arg(2) == 'true';
              final extracted =
                  OnlineRuleEvaluator.extractString(getNodeRaw(), rule);
              if (isUrl && extracted.isNotEmpty) {
                return JSValue.string(
                  rt,
                  OnlineRuleEvaluator.resolveUrl(getBaseUrl(), extracted),
                );
              }
              return JSValue.string(rt, extracted);

            case 'getStringList':
              final rule = arg(1);
              final isUrl = arg(2) == 'true';
              var list =
                  OnlineRuleEvaluator.extractStrings(getNodeRaw(), rule);
              if (isUrl) {
                list = list
                    .map((u) => OnlineRuleEvaluator.resolveUrl(getBaseUrl(), u))
                    .toList();
              }
              return JSValue.string(rt, jsonEncode(list));

            case 'getElements':
              final rule = arg(1);
              final nodes =
                  OnlineRuleEvaluator.selectNodes(getNodeRaw(), rule);
              final serialized = nodes
                  .map(OnlineRuleEvaluator.serializeNodeForJs)
                  .toList();
              return JSValue.string(rt, jsonEncode(serialized));

            case 'setContent':
              setNodeRaw(arg(1));
              final newBase = arg(2);
              if (newBase.isNotEmpty) setBaseUrl(newBase);
              return JSValue.string(rt, '');

            case 'putVar':
              final k = arg(1);
              final v = arg(2);
              if (k.isNotEmpty) vars[k] = v;
              return JSValue.string(rt, v);

            case 'getVar':
              return JSValue.string(rt, vars[arg(1)] ?? '');

            case 'strToBytes':
              final text = arg(1);
              final charset = arg(2, 'utf-8');
              final bytes = _encodeTextBytes(text, charset);
              return JSValue.string(rt, base64Encode(bytes));

            case 'bytesToStr':
              final b64 = arg(1);
              final charset = arg(2, 'utf-8');
              final bytes = OnlineJsCrypto.base64DecodeTolerant(b64);
              return JSValue.string(rt, _decodeTextBytes(bytes, charset));

            case 'b64Encode':
              final raw = arg(1);
              final isB64Bytes = arg(2) == 'bytes';
              final urlSafe = arg(3) == 'url';
              final bytes = isB64Bytes
                  ? OnlineJsCrypto.base64DecodeTolerant(raw)
                  : Uint8List.fromList(utf8.encode(raw));
              return JSValue.string(
                rt,
                OnlineJsCrypto.base64EncodeStandard(bytes, urlSafe: urlSafe),
              );

            case 'b64DecodeBytes':
              final raw = arg(1);
              final bytes = OnlineJsCrypto.base64DecodeTolerant(raw);
              return JSValue.string(rt, base64Encode(bytes));

            case 'b64DecodeStr':
              final raw = arg(1);
              final charset = arg(2, 'utf-8');
              final bytes = OnlineJsCrypto.base64DecodeTolerant(raw);
              return JSValue.string(rt, _decodeTextBytes(bytes, charset));

            case 'hexEncode':
              final raw = arg(1);
              final isB64Bytes = arg(2) == 'bytes';
              final bytes = isB64Bytes
                  ? OnlineJsCrypto.base64DecodeTolerant(raw)
                  : Uint8List.fromList(utf8.encode(raw));
              return JSValue.string(rt, OnlineJsCrypto.hexEncode(bytes));

            case 'hexDecodeStr':
              final bytes = OnlineJsCrypto.hexDecode(arg(1));
              return JSValue.string(
                rt,
                utf8.decode(bytes, allowMalformed: true),
              );

            case 'hexDecodeBytes':
              final bytes = OnlineJsCrypto.hexDecode(arg(1));
              return JSValue.string(rt, base64Encode(bytes));

            case 'md5':
              return JSValue.string(rt, OnlineJsCrypto.md5Hex(arg(1)));

            case 'md5_16':
              return JSValue.string(rt, OnlineJsCrypto.md5Hex16(arg(1)));

            case 'digestHex':
              final algo = arg(1).trim().toLowerCase();
              final text = arg(2);
              final digest = switch (algo) {
                'md5' => OnlineJsCrypto.md5Hex(text),
                'sha1' || 'sha-1' => OnlineJsCrypto.sha1Hex(text),
                'sha512' || 'sha-512' => OnlineJsCrypto.sha512Hex(text),
                _ => OnlineJsCrypto.sha256Hex(text),
              };
              return JSValue.string(rt, digest);

            case 'hmacHex':
              return JSValue.string(
                rt,
                OnlineJsCrypto.hmacHex(arg(1), arg(2), arg(3)),
              );

            case 'crypto':
              final transformation = arg(1);
              final encrypt = arg(2) == 'encrypt';
              final data = OnlineJsCrypto.base64DecodeTolerant(arg(3));
              final key = OnlineJsCrypto.base64DecodeTolerant(arg(4));
              final ivStr = arg(5);
              final iv = ivStr.isEmpty
                  ? null
                  : OnlineJsCrypto.base64DecodeTolerant(ivStr);
              final transformed = OnlineJsCrypto.symmetricTransform(
                transformation: transformation,
                encrypt: encrypt,
                data: data,
                key: key,
                iv: iv,
              );
              return JSValue.string(rt, base64Encode(transformed));

            case 'encodeURI':
              final text = arg(1);
              final charset = arg(2, 'utf-8');
              return JSValue.string(rt, _encodeUriWithCharset(text, charset));

            case 'htmlFormat':
              final paras = OnlineRuleEvaluator.htmlOrTextToParagraphs(arg(1));
              return JSValue.string(rt, paras.join('\n'));

            case 'timeFormat':
              final rawMs = num.tryParse(arg(1).trim())?.toInt() ?? 0;
              final ms = rawMs > 0 && rawMs < 100000000000
                  ? rawMs * 1000
                  : rawMs;
              final dt = DateTime.fromMillisecondsSinceEpoch(ms);
              String p2(int n) => n.toString().padLeft(2, '0');
              return JSValue.string(
                rt,
                '${dt.year}-${p2(dt.month)}-${p2(dt.day)} ${p2(dt.hour)}:${p2(dt.minute)}',
              );

            case 'network':
              if (!ctx.allowNetwork) {
                throw StateError('已在设置中关闭 JS 沙箱网络请求权限（java.ajax）');
              }
              if (nextNetworkCount() > ctx.maxNetworkRequests) {
                throw StateError(
                  '单次规则脚本网络请求超出上限（最多 ${ctx.maxNetworkRequests} 次）',
                );
              }
              final netResult = _handleNetworkOp(
                ctx: ctx,
                currentBaseUrl: getBaseUrl(),
                rawUrl: arg(1),
                defaultMethod: arg(2, 'GET'),
                defaultBody: arg(3),
                headersJson: arg(4),
                customNetworkHandler: customNetworkHandler,
              );
              return JSValue.string(rt, jsonEncode(netResult));

            case 'log':
              if (logs.length < 32) {
                logs.add(arg(1));
              }
              return JSValue.string(rt, '');

            default:
              return JSValue.string(rt, '');
          }
        } catch (e) {
          throw JSException(JSError.create(rt, '$e'));
        }
      },
      name: '__mnHost',
      length: 6,
    );
  }

  static Map<String, dynamic> _handleNetworkOp({
    required OnlineJsEvalContext ctx,
    required String currentBaseUrl,
    required String rawUrl,
    required String defaultMethod,
    required String defaultBody,
    required String headersJson,
    String Function({
      required String url,
      required String method,
      String? body,
      required Map<String, String> headers,
    })? customNetworkHandler,
  }) {
    var urlPart = rawUrl.trim();
    var method = defaultMethod.trim().isEmpty
        ? 'GET'
        : defaultMethod.trim().toUpperCase();
    String? body = defaultBody.isEmpty ? null : defaultBody;
    var charset = ctx.charset;
    final headers = <String, String>{
      if (currentBaseUrl.isNotEmpty) 'Referer': currentBaseUrl,
      ...ctx.sourceHeaders,
    };

    if (headersJson.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(headersJson);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v != null) headers[k] = v.toString();
          });
        }
      } catch (_) {}
    }

    // Support Legado inline `url,{"method":"POST","body":"...","headers":{...}}`.
    final commaBrace = urlPart.indexOf(',{');
    if (commaBrace > 0 && urlPart.endsWith('}')) {
      try {
        final opt = jsonDecode(urlPart.substring(commaBrace + 1));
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
              if (k is String && v != null) headers[k] = v.toString();
            });
          }
        }
      } catch (_) {}
    }

    final resolvedUrl = OnlineRuleEvaluator.resolveUrl(currentBaseUrl, urlPart);

    // Always validate SSRF before even invoking custom test handlers.
    SyncWinHttpClient.validatePublicHttpUri(
      resolvedUrl,
      allowLoopbackForTest: ctx.allowLoopbackForTest,
    );

    if (customNetworkHandler != null) {
      final text = customNetworkHandler(
        url: resolvedUrl,
        method: method,
        body: body,
        headers: headers,
      );
      return {'status': 200, 'body': text, 'url': resolvedUrl};
    }

    final resp = SyncWinHttpClient.fetchTextSync(
      url: resolvedUrl,
      method: method,
      body: body,
      headers: headers,
      charsetHint: charset,
      manualProxy: ctx.httpProxy,
      followSystemProxy: ctx.followSystemProxy,
      allowLoopbackForTest: ctx.allowLoopbackForTest,
    );
    return {
      'status': resp.statusCode,
      'body': resp.body,
      'url': resp.finalUrl,
    };
  }

  static String _jsToString(JSRuntime rt, JSValue val) {
    if (val.isUndefined || val.isNull) return '';
    if (val.isString) return val.asDartString;
    if (val.isBoolean) return val.asBoolean ? 'true' : 'false';
    if (val.isNumber) {
      final d = val.asNumber;
      return d == d.truncateToDouble() ? d.toInt().toString() : d.toString();
    }
    if (val.isObject) {
      final fn = rt.global['__mnCoerceStr'].asFunctionOrNull;
      if (fn != null) {
        final s = fn([val]);
        if (s.isString) return s.asDartString;
      }
    }
    return '';
  }

  static String _extractFinalJsResult(JSRuntime rt, JSValue val) {
    if (val.isUndefined || val.isNull) {
      // Fallback: if script mutated `result` without returning a final expression,
      // read global `result`.
      final globalRes = rt.global['result'];
      if (!globalRes.isUndefined && !globalRes.isNull) {
        return _extractFinalJsResult(rt, globalRes);
      }
      return '';
    }
    if (val.isString) return val.asDartString;
    if (val.isBoolean) return val.asBoolean ? 'true' : 'false';
    if (val.isNumber) {
      final d = val.asNumber;
      return d == d.truncateToDouble() ? d.toInt().toString() : d.toString();
    }
    final fn = rt.global['__mnSerializeReturn'].asFunctionOrNull;
    if (fn != null) {
      final s = fn([val]);
      if (s.isString) return s.asDartString;
    }
    return '';
  }

  static Uint8List _encodeTextBytes(String text, String charset) {
    final cs = charset.trim().toLowerCase();
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      try {
        return Uint8List.fromList(const GbkEncoder().convert(text));
      } catch (_) {
        return Uint8List.fromList(utf8.encode(text));
      }
    }
    if (cs == 'latin1' || cs == 'iso-8859-1') {
      return Uint8List.fromList(latin1.encode(text));
    }
    return Uint8List.fromList(utf8.encode(text));
  }

  static String _decodeTextBytes(Uint8List bytes, String charset) {
    if (bytes.isEmpty) return '';
    final cs = charset.trim().toLowerCase();
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      return TextEncodingDetector.decodeWithEncoding(bytes, TextEncoding.gbk)
          .text;
    }
    if (cs == 'big5') {
      return TextEncodingDetector.decodeWithEncoding(bytes, TextEncoding.big5)
          .text;
    }
    if (cs == 'shift-jis' || cs == 'shift_jis' || cs == 'sjis') {
      return TextEncodingDetector.decodeWithEncoding(
        bytes,
        TextEncoding.shiftJis,
      ).text;
    }
    if (cs == 'latin1' || cs == 'iso-8859-1') {
      return latin1.decode(bytes);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _encodeUriWithCharset(String text, String charset) {
    final cs = charset.trim().toLowerCase();
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      final bytes = _encodeTextBytes(text, 'gbk');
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
        } else {
          sb.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
        }
      }
      return sb.toString();
    }
    return Uri.encodeComponent(text);
  }

  /// Pure-JS Legado compatibility bootstrap injected into every isolated
  /// QuickJS context before running rule scripts.
  static const String _sandboxBootstrapJs = r'''
(function() {
  var __init = JSON.parse(__mnInitJson);
  var __NativeString = globalThis.String;

  // Helpers used by Dart host bridge to convert JS objects cleanly.
  globalThis.__mnCoerceStr = function(v) {
    if (v === null || v === undefined) return '';
    if (typeof v === 'string') return v;
    if (v && typeof v === 'object' && typeof v.__mnBytesB64 === 'string') {
      return __mnHost('bytesToStr', v.__mnBytesB64, 'utf-8');
    }
    if (typeof v === 'object') {
      try {
        if (typeof v.toString === 'function' && v.toString !== Object.prototype.toString) {
          return __NativeString(v.toString());
        }
        return JSON.stringify(v);
      } catch (_) {
        return __NativeString(v);
      }
    }
    return __NativeString(v);
  };

  globalThis.__mnSerializeReturn = function(v) {
    if (v === null || v === undefined) return '';
    if (typeof v === 'string') return v;
    if (v && typeof v === 'object' && typeof v.__mnBytesB64 === 'string') {
      return __mnHost('bytesToStr', v.__mnBytesB64, 'utf-8');
    }
    if (Array.isArray(v) || typeof v === 'object') {
      try { return JSON.stringify(v); } catch (_) {}
    }
    return __NativeString(v);
  };

  function __wrapBytes(b64) {
    return {
      __mnBytesB64: b64 || '',
      toString: function() { return __mnHost('bytesToStr', this.__mnBytesB64, 'utf-8'); }
    };
  }

  function __toBytesB64(input, charset) {
    if (input === null || input === undefined) return '';
    if (typeof input === 'object' && typeof input.__mnBytesB64 === 'string') {
      return input.__mnBytesB64;
    }
    if (Array.isArray(input)) {
      var chars = '';
      for (var i = 0; i < input.length; i++) chars += String.fromCharCode(input[i] & 0xff);
      return __mnHost('strToBytes', chars, 'latin1');
    }
    return __mnHost('strToBytes', __NativeString(input), charset || 'utf-8');
  }

  // Non-enumerable Java-compatible String.prototype.getBytes() helper
  if (!String.prototype.getBytes) {
    Object.defineProperty(String.prototype, 'getBytes', {
      value: function(charset) {
        return __wrapBytes(__mnHost('strToBytes', __NativeString(this), charset || 'utf-8'));
      },
      configurable: true,
      writable: true
    });
  }

  // Standard browser Base64 helpers (often used by comic/book JS rules)
  globalThis.atob = function(s) {
    return __mnHost('b64DecodeStr', __NativeString(s || ''), 'latin1');
  };
  globalThis.btoa = function(s) {
    var b64Bytes = __mnHost('strToBytes', __NativeString(s || ''), 'latin1');
    return __mnHost('b64Encode', b64Bytes, 'bytes', '');
  };

  // Legado global variables
  globalThis.result = __init.result;
  globalThis.src = __init.src !== undefined ? __init.src : __init.result;
  globalThis.baseUrl = __init.baseUrl;
  globalThis.key = __init.key;
  globalThis.page = __init.page;
  globalThis.title = __init.title;

  var __srcVar = '';
  globalThis.source = {
    bookSourceName: __init.sourceName,
    bookSourceUrl: __init.sourceUrl,
    bookSourceGroup: __init.sourceGroup,
    getKey: function() { return __init.sourceUrl; },
    getVariable: function() { return __srcVar; },
    setVariable: function(v) { __srcVar = __NativeString(v || ''); return __srcVar; }
  };

  globalThis.book = {
    name: __init.title,
    bookUrl: __init.baseUrl,
    tocUrl: __init.baseUrl,
    origin: __init.sourceUrl,
    getVariable: function(k) { return __mnHost('getVar', __NativeString(k || '')); },
    putVariable: function(k, v) { return __mnHost('putVar', __NativeString(k || ''), __mnCoerceStr(v)); }
  };

  globalThis.chapter = {
    title: __init.title,
    url: __init.baseUrl,
    index: 0
  };

  var __memCookies = {};
  globalThis.cookie = {
    getCookie: function(u) { return __memCookies[__NativeString(u || '')] || ''; },
    setCookie: function(u, c) { __memCookies[__NativeString(u || '')] = __NativeString(c || ''); },
    removeCookie: function(u) { delete __memCookies[__NativeString(u || '')]; }
  };

  var __memCache = {};
  globalThis.cache = {
    get: function(k) { return __memCache[__NativeString(k || '')] || null; },
    put: function(k, v) { __memCache[__NativeString(k || '')] = __mnCoerceStr(v); },
    delete: function(k) { delete __memCache[__NativeString(k || '')]; }
  };

  globalThis.console = {
    log: function() {
      var parts = [];
      for (var i = 0; i < arguments.length; i++) parts.push(__mnCoerceStr(arguments[i]));
      __mnHost('log', parts.join(' '));
    },
    warn: function() { globalThis.console.log.apply(null, arguments); },
    error: function() { globalThis.console.log.apply(null, arguments); }
  };

  function __makeResponse(resObj) {
    return {
      status: resObj.status,
      url: function() { return resObj.url || ''; },
      body: function() { return resObj.body || ''; },
      code: function() { return resObj.status || 0; },
      toString: function() { return resObj.body || ''; }
    };
  }

  function __makeCryptoObject(transformation, key, iv) {
    var keyB64 = __toBytesB64(key);
    var ivB64 = iv !== undefined && iv !== null ? __toBytesB64(iv) : '';
    return {
      decrypt: function(data) {
        var dataB64 = __toBytesB64(data);
        return __wrapBytes(__mnHost('crypto', transformation, 'decrypt', dataB64, keyB64, ivB64));
      },
      decryptStr: function(data) {
        var dataB64 = (typeof data === 'string')
          ? __mnHost('b64DecodeBytes', data)
          : __toBytesB64(data);
        var outB64 = __mnHost('crypto', transformation, 'decrypt', dataB64, keyB64, ivB64);
        return __mnHost('bytesToStr', outB64, 'utf-8');
      },
      decryptHex: function(hexStr) {
        var dataB64 = __mnHost('hexDecodeBytes', __NativeString(hexStr || ''));
        var outB64 = __mnHost('crypto', transformation, 'decrypt', dataB64, keyB64, ivB64);
        return __mnHost('bytesToStr', outB64, 'utf-8');
      },
      encrypt: function(data) {
        var dataB64 = __toBytesB64(data);
        return __wrapBytes(__mnHost('crypto', transformation, 'encrypt', dataB64, keyB64, ivB64));
      },
      encryptBase64: function(data) {
        var dataB64 = __toBytesB64(data);
        return __mnHost('crypto', transformation, 'encrypt', dataB64, keyB64, ivB64);
      },
      encryptHex: function(data) {
        var dataB64 = __toBytesB64(data);
        var outB64 = __mnHost('crypto', transformation, 'encrypt', dataB64, keyB64, ivB64);
        return __mnHost('hexEncode', outB64, 'bytes');
      }
    };
  }

  // Legado `java.*` whitelisted API surface
  globalThis.java = {
    getString: function(rule, isUrl) {
      return __mnHost('getString', __NativeString(rule || ''), isUrl ? 'true' : 'false');
    },
    getStringList: function(rule, isUrl) {
      var raw = __mnHost('getStringList', __NativeString(rule || ''), isUrl ? 'true' : 'false');
      try { return JSON.parse(raw); } catch (_) { return []; }
    },
    getElements: function(rule) {
      var raw = __mnHost('getElements', __NativeString(rule || ''));
      var arr = [];
      try { arr = JSON.parse(raw); } catch (_) { arr = []; }
      arr.size = function() { return arr.length; };
      arr.get = function(idx) { return arr[idx]; };
      return arr;
    },
    setContent: function(content, newBaseUrl) {
      var coerced = __mnCoerceStr(content);
      globalThis.src = coerced;
      if (newBaseUrl) globalThis.baseUrl = __NativeString(newBaseUrl);
      __mnHost('setContent', coerced, __NativeString(newBaseUrl || ''));
      return globalThis.java;
    },
    put: function(k, v) {
      return __mnHost('putVar', __NativeString(k || ''), __mnCoerceStr(v));
    },
    get: function(k, headers) {
      if (typeof k === 'string' && /^https?:\/\//i.test(k.trim())) {
        var hJson = headers ? JSON.stringify(headers) : '';
        var r = JSON.parse(__mnHost('network', k, 'GET', '', hJson));
        return __makeResponse(r);
      }
      return __mnHost('getVar', __NativeString(k || ''));
    },
    ajax: function(url) {
      if (Array.isArray(url)) {
        return url.map(function(u) { return globalThis.java.ajax(u); });
      }
      var r = JSON.parse(__mnHost('network', __NativeString(url || ''), 'GET', '', ''));
      return r.body || '';
    },
    ajaxAll: function(urls) {
      if (!Array.isArray(urls)) return [];
      return urls.map(function(u) {
        var r = JSON.parse(__mnHost('network', __NativeString(u || ''), 'GET', '', ''));
        return __makeResponse(r);
      });
    },
    connect: function(url, headers) {
      var hJson = headers ? JSON.stringify(headers) : '';
      var r = JSON.parse(__mnHost('network', __NativeString(url || ''), 'GET', '', hJson));
      return __makeResponse(r);
    },
    post: function(url, body, headers) {
      var bStr = typeof body === 'string' ? body : (body ? JSON.stringify(body) : '');
      var hJson = headers ? JSON.stringify(headers) : '';
      var r = JSON.parse(__mnHost('network', __NativeString(url || ''), 'POST', bStr, hJson));
      return __makeResponse(r);
    },
    base64Encode: function(str, flags) {
      var isBytes = str && typeof str === 'object' && typeof str.__mnBytesB64 === 'string';
      var urlSafe = (typeof flags === 'number' && (flags & 8) !== 0) ? 'url' : '';
      return __mnHost('b64Encode', isBytes ? str.__mnBytesB64 : __NativeString(str || ''), isBytes ? 'bytes' : 'str', urlSafe);
    },
    base64Decode: function(str, charset) {
      return __mnHost('b64DecodeStr', __NativeString(str || ''), __NativeString(charset || 'utf-8'));
    },
    base64DecodeToByteArray: function(str) {
      return __wrapBytes(__mnHost('b64DecodeBytes', __NativeString(str || '')));
    },
    hexDecodeToString: function(hex) {
      return __mnHost('hexDecodeStr', __NativeString(hex || ''));
    },
    hexEncodeToString: function(str) {
      return __mnHost('hexEncode', __NativeString(str || ''), 'str');
    },
    md5Encode: function(str) {
      return __mnHost('md5', __NativeString(str || ''));
    },
    md5Encode16: function(str) {
      return __mnHost('md5_16', __NativeString(str || ''));
    },
    digestHex: function(str, algo) {
      return __mnHost('digestHex', __NativeString(algo || 'SHA-256'), __NativeString(str || ''));
    },
    hmacHex: function(str, algo, key) {
      return __mnHost('hmacHex', __NativeString(algo || 'HmacSHA256'), __NativeString(key || ''), __NativeString(str || ''));
    },
    encodeURI: function(str, enc) {
      return __mnHost('encodeURI', __NativeString(str || ''), __NativeString(enc || 'utf-8'));
    },
    htmlFormat: function(html) {
      return __mnHost('htmlFormat', __NativeString(html || ''));
    },
    timeFormat: function(ms) {
      return __mnHost('timeFormat', __NativeString(ms || 0));
    },
    timeFormatUTC: function(ms) {
      return __mnHost('timeFormat', __NativeString(ms || 0));
    },
    createSymmetricCrypto: function(transformation, key, iv) {
      return __makeCryptoObject(__NativeString(transformation || 'AES/CBC/PKCS5Padding'), key, iv);
    },
    aesDecodeToString: function(data, key, transformation, iv) {
      return __makeCryptoObject(transformation || 'AES/CBC/PKCS5Padding', key, iv).decryptStr(data);
    },
    aesBase64DecodeToString: function(data, key, transformation, iv) {
      return __makeCryptoObject(transformation || 'AES/CBC/PKCS5Padding', key, iv).decryptStr(data);
    },
    desDecodeToString: function(data, key, transformation, iv) {
      return __makeCryptoObject(transformation || 'DES/CBC/PKCS5Padding', key, iv).decryptStr(data);
    },
    desBase64DecodeToString: function(data, key, transformation, iv) {
      return __makeCryptoObject(transformation || 'DES/CBC/PKCS5Padding', key, iv).decryptStr(data);
    },
    log: function(v) {
      __mnHost('log', __mnCoerceStr(v));
      return v;
    },
    toast: function() {},
    longToast: function() {}
  };

  // Lightweight Rhino `JavaImporter` & `Packages.*` crypto/encoding shim
  // (pure Dart crypto bridge, zero JVM / OS access).
  function JavaStringCtor(input, charset) {
    if (input && typeof input === 'object' && typeof input.__mnBytesB64 === 'string') {
      return __mnHost('bytesToStr', input.__mnBytesB64, charset || 'utf-8');
    }
    return __NativeString(input === undefined ? '' : input);
  }

  function SecretKeySpecCtor(keyBytes, algo) {
    return {
      __mnKeyB64: __toBytesB64(keyBytes),
      algorithm: __NativeString(algo || 'AES')
    };
  }

  function IvParameterSpecCtor(ivBytes) {
    return {
      __mnIvB64: __toBytesB64(ivBytes)
    };
  }

  var AndroidBase64 = {
    DEFAULT: 0,
    NO_PADDING: 1,
    NO_WRAP: 2,
    CRLF: 4,
    URL_SAFE: 8,
    NO_CLOSE: 16,
    decode: function(input, flags) {
      var s = (input && typeof input === 'object' && typeof input.__mnBytesB64 === 'string')
        ? __mnHost('bytesToStr', input.__mnBytesB64, 'utf-8')
        : __NativeString(input || '');
      return __wrapBytes(__mnHost('b64DecodeBytes', s));
    },
    encodeToString: function(input, flags) {
      var b64Bytes = __toBytesB64(input);
      var urlSafe = (typeof flags === 'number' && (flags & 8) !== 0) ? 'url' : '';
      return __mnHost('b64Encode', b64Bytes, 'bytes', urlSafe);
    },
    encode: function(input, flags) {
      var encoded = AndroidBase64.encodeToString(input, flags);
      return __wrapBytes(__mnHost('strToBytes', encoded, 'utf-8'));
    }
  };

  var JavaCipher = {
    ENCRYPT_MODE: 1,
    DECRYPT_MODE: 2,
    getInstance: function(transformation) {
      var mode = 2;
      var keyB64 = '';
      var ivB64 = '';
      return {
        init: function(opmode, keySpec, ivSpec) {
          mode = (opmode === 1) ? 1 : 2;
          keyB64 = (keySpec && keySpec.__mnKeyB64 !== undefined)
            ? keySpec.__mnKeyB64
            : __toBytesB64(keySpec);
          ivB64 = (ivSpec && ivSpec.__mnIvB64 !== undefined)
            ? ivSpec.__mnIvB64
            : (ivSpec ? __toBytesB64(ivSpec) : '');
        },
        doFinal: function(input) {
          var dataB64 = __toBytesB64(input);
          var outB64 = __mnHost(
            'crypto',
            __NativeString(transformation || 'AES/CBC/PKCS5Padding'),
            mode === 1 ? 'encrypt' : 'decrypt',
            dataB64,
            keyB64,
            ivB64
          );
          return __wrapBytes(outB64);
        }
      };
    }
  };

  var JavaUtilBase64 = {
    getDecoder: function() {
      return { decode: function(s) { return AndroidBase64.decode(s, 0); } };
    },
    getEncoder: function() {
      return {
        encodeToString: function(b) { return AndroidBase64.encodeToString(b, 0); },
        encode: function(b) { return AndroidBase64.encode(b, 0); }
      };
    }
  };

  globalThis.Packages = {
    java: {
      lang: {
        String: JavaStringCtor,
        Integer: { parseInt: function(s, r) { return parseInt(s, r || 10); } },
        Long: { parseLong: function(s, r) { return parseInt(s, r || 10); } },
        System: { currentTimeMillis: function() { return Date.now(); } }
      },
      util: {
        Base64: JavaUtilBase64
      },
      net: {
        URLEncoder: {
          encode: function(s, enc) { return __mnHost('encodeURI', __NativeString(s || ''), __NativeString(enc || 'utf-8')); }
        },
        URLDecoder: {
          decode: function(s) { return decodeURIComponent(__NativeString(s || '').replace(/\+/g, '%20')); }
        }
      },
      security: {
        MessageDigest: {
          getInstance: function(algo) {
            var buf = '';
            return {
              update: function(b) { buf += __mnCoerceStr(b); },
              digest: function(b) {
                if (b !== undefined) buf += __mnCoerceStr(b);
                var hex = __mnHost('digestHex', __NativeString(algo || 'MD5'), buf);
                return __wrapBytes(__mnHost('hexDecodeBytes', hex));
              }
            };
          }
        }
      }
    },
    javax: {
      crypto: {
        Cipher: JavaCipher,
        spec: {
          SecretKeySpec: SecretKeySpecCtor,
          IvParameterSpec: IvParameterSpecCtor
        }
      }
    },
    android: {
      util: {
        Base64: AndroidBase64
      }
    }
  };

  globalThis.JavaImporter = function() {
    var scope = {};
    scope.importPackage = function() {
      for (var i = 0; i < arguments.length; i++) {
        var pkg = arguments[i];
        if (pkg && typeof pkg === 'object') {
          var keys = Object.keys(pkg);
          for (var j = 0; j < keys.length; j++) {
            scope[keys[j]] = pkg[keys[j]];
          }
        }
      }
    };
    scope.importClass = function() {
      for (var i = 0; i < arguments.length; i++) {
        var cls = arguments[i];
        if (cls && cls.name) scope[cls.name] = cls;
      }
    };
    scope.importPackage.apply(scope, arguments);
    return scope;
  };
})();
''';
}
