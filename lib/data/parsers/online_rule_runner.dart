import 'dart:convert';

import '../../domain/entities/online_source_entities.dart';
import 'online_js_sandbox.dart';
import 'online_rule_evaluator.dart';

/// Unified rule execution pipeline bridging pure declarative evaluation
/// ([OnlineRuleEvaluator]) with the sandboxed QuickJS runtime
/// ([OnlineJsSandbox]).
///
/// Supports:
/// - Pure declarative JSONPath / CSS / Legado shorthand / regex (zero JS cost);
/// - `<js>...</js>` prefix/infix/chained scripts with trailing rules
///   (e.g. `<js>decrypt(...)</js>result.book_list`);
/// - `@js:...` post-processing scripts (including `{{$.field}}` interpolation);
/// - Inline `{{expr}}` templates (both declarative `{{$.field}}` and JS);
/// - `@put:{k:rule}` and `@get:{k}` variable persistence across fields;
/// - Source-level `jsLib` preloading.
class OnlineRuleRunner {
  OnlineRuleRunner({
    required this.source,
    this.enableJsSandbox = true,
    this.allowJsNetwork = true,
    this.followSystemProxy = true,
    this.httpProxy,
    this.jsTimeout = const Duration(seconds: 3),
    this.allowLoopbackForTest = false,
    this.useBackgroundIsolate = true,
    Map<String, String>? initialVariables,
  }) : variables = Map<String, String>.from(initialVariables ?? const {});

  final OnlineRuleSource source;
  final bool enableJsSandbox;
  final bool allowJsNetwork;
  final bool followSystemProxy;
  final String? httpProxy;
  final Duration jsTimeout;
  final bool allowLoopbackForTest;

  /// Runs QuickJS inside `Isolate.run` by default so UI stays 60fps; set to
  /// `false` only when already running inside a worker isolate or fast tests.
  final bool useBackgroundIsolate;

  final Map<String, String> variables;

  static final RegExp _jsTagPattern = RegExp(
    r'<js>([\s\S]*?)</js>',
    caseSensitive: false,
  );
  static final RegExp _atJsPattern = RegExp(r'@js:', caseSensitive: false);
  static final RegExp _putPattern = RegExp(
    r'@put:\{([^}]+)\}',
    caseSensitive: false,
  );
  static final RegExp _getPattern = RegExp(
    r'@get:\{([^}]+)\}',
    caseSensitive: false,
  );
  static final RegExp _mustachePattern = RegExp(r'\{\{([\s\S]*?)\}\}');
  static final RegExp _pageBracketPattern = RegExp(r'<([^<>\s]+,[^<>\s]+)>');

  /// Resolves Legado angle-bracket page templates such as
  /// `/list-<hot/,hot-p2/,hot-p{{page}}/>` according to 1-based [page].
  static String resolveLegadoPageBrackets(String url, int page) {
    if (!url.contains('<') || !url.contains(',')) return url;
    return url.replaceAllMapped(_pageBracketPattern, (m) {
      final parts = m.group(1)!.split(',');
      if (parts.isEmpty) return m.group(0)!;
      final idx = (page - 1).clamp(0, parts.length - 1);
      return parts[idx];
    });
  }

  /// Evaluates a URL template (`searchUrl` or `exploreUrl`) that may contain
  /// `@js:`, `<js>...</js>`, or inline JS `{{...}}` expressions while keeping
  /// plain `{{key}}` / `{{page}}` placeholders intact for URL encoding.
  Future<String> evalUrlTemplate(
    String rawTemplate, {
    String key = '',
    int page = 1,
    String? baseUrl,
  }) async {
    var tpl = rawTemplate.trim();
    if (tpl.isEmpty) return '';

    final effectiveBase = baseUrl ?? source.normalizedBaseUrl;
    tpl = _substituteGetVars(tpl);

    if (_hasJsScriptTagOrAtJs(tpl)) {
      _assertJsAllowed(tpl);
      final out = await _evalScriptRuleToString(
        node: '',
        rule: tpl,
        baseUrl: effectiveBase,
        key: key,
        page: page,
        title: '',
      );
      return resolveLegadoPageBrackets(out.trim(), page);
    }

    // Evaluate any non-placeholder inline `{{expr}}` inside the URL.
    if (tpl.contains('{{')) {
      final matches = _mustachePattern.allMatches(tpl).toList();
      if (matches.isNotEmpty) {
        final sb = StringBuffer();
        var cursor = 0;
        for (final m in matches) {
          sb.write(tpl.substring(cursor, m.start));
          final inner = m.group(1)!.trim();
          final low = inner.toLowerCase();
          if (low == 'key' || low == 'page') {
            sb.write(m.group(0));
          } else {
            _assertJsAllowed(inner);
            final val = await _runJs(
              script: inner,
              resultStr: '',
              nodeRaw: '',
              baseUrl: effectiveBase,
              key: key,
              page: page,
              title: '',
            );
            sb.write(val);
          }
          cursor = m.end;
        }
        sb.write(tpl.substring(cursor));
        tpl = sb.toString();
      }
    }

    return resolveLegadoPageBrackets(tpl, page);
  }

  /// Evaluates a list-selection rule (`searchRule.list`, `exploreRule.list`,
  /// `tocRule.list`) supporting both declarative selectors and JS rules.
  Future<List<dynamic>> selectNodes(
    dynamic node,
    String rawRule, {
    String baseUrl = '',
    String key = '',
    int page = 1,
    String title = '',
  }) async {
    var rule = rawRule.trim();
    if (rule.isEmpty || node == null) return const [];

    rule = _processPutAndGet(node, rule);
    if (rule.isEmpty) return const [];

    if (!_hasJsScriptTagOrAtJs(rule)) {
      return OnlineRuleEvaluator.selectNodes(node, rule);
    }

    _assertJsAllowed(rule);

    // Handle `<js>...</js>` with optional prefix and trailing selector rule.
    final jsTag = _jsTagPattern.firstMatch(rule);
    if (jsTag != null) {
      final prefix = rule.substring(0, jsTag.start).trim();
      final jsCode = jsTag.group(1) ?? '';
      final suffix = rule.substring(jsTag.end).trim();

      final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
      final inputStr = prefix.isEmpty
          ? nodeRaw
          : OnlineRuleEvaluator.extractString(node, prefix);
      final interpolatedCode = _interpolateTemplatesInJs(node, jsCode);
      final jsOut = await _runJs(
        script: interpolatedCode,
        resultStr: inputStr,
        nodeRaw: nodeRaw,
        baseUrl: baseUrl,
        key: key,
        page: page,
        title: title,
      );

      if (suffix.isEmpty) {
        return _jsOutputToNodeList(jsOut);
      }
      return selectNodes(
        jsOut,
        suffix,
        baseUrl: baseUrl,
        key: key,
        page: page,
        title: title,
      );
    }

    // Handle `prefix@js:code`.
    final atJs = _atJsPattern.firstMatch(rule);
    if (atJs != null) {
      final prefix = rule.substring(0, atJs.start).trim();
      final jsCode = rule.substring(atJs.end).trim();
      final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
      final inputStr = prefix.isEmpty
          ? nodeRaw
          : OnlineRuleEvaluator.extractString(node, prefix);
      final interpolatedCode = _interpolateTemplatesInJs(node, jsCode);
      final jsOut = await _runJs(
        script: interpolatedCode,
        resultStr: inputStr,
        nodeRaw: nodeRaw,
        baseUrl: baseUrl,
        key: key,
        page: page,
        title: title,
      );
      return _jsOutputToNodeList(jsOut);
    }

    return OnlineRuleEvaluator.selectNodes(node, rule);
  }

  /// Evaluates [rawRule] across an entire list of [nodes] (e.g. 1,000+ TOC
  /// chapters) using ONE single QuickJS runtime + Isolate when the rule uses
  /// JS, or zero-overhead synchronous Dart evaluation for declarative rules.
  Future<List<String>> extractStringBatch(
    List<dynamic> nodes,
    String rawRule, {
    String baseUrl = '',
    String key = '',
    int page = 1,
  }) async {
    if (nodes.isEmpty) return const [];
    final trimmed = rawRule.trim();
    if (trimmed.isEmpty) return List<String>.filled(nodes.length, '');

    final needsJs = _hasJsScriptTagOrAtJs(trimmed) ||
        (trimmed.contains('{{') &&
            _mustachePattern.allMatches(trimmed).any(
                  (m) => !_looksLikePureDeclarativeMustache(m.group(1)!.trim()),
                ));

    // Fast declarative path (including `@put` / `@get` / declarative `{{$.x}}`).
    if (!needsJs) {
      final out = List<String>.filled(nodes.length, '');
      for (var i = 0; i < nodes.length; i++) {
        out[i] = await extractString(
          nodes[i],
          trimmed,
          baseUrl: baseUrl,
          key: key,
          page: page,
        );
      }
      return out;
    }

    // Simple `@js:` batch fast path (covers `searchRule.url` & `tocRule.url` across
    // hundreds/thousands of entries in a single reused QuickJS runtime!).
    final atJs = _atJsPattern.firstMatch(trimmed);
    if (atJs != null && !_jsTagPattern.hasMatch(trimmed)) {
      _assertJsAllowed(trimmed);
      final prefixTemplate = trimmed.substring(0, atJs.start).trim();
      final jsCodeTemplate = trimmed.substring(atJs.end).trim();
      final batchItems =
          <({String script, String result, String nodeRaw, String title})>[];

      for (final node in nodes) {
        final cleanPrefix = _processPutAndGet(node, prefixTemplate);
        final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
        final inputStr = cleanPrefix.isEmpty
            ? nodeRaw
            : OnlineRuleEvaluator.extractString(node, cleanPrefix);
        final script = _interpolateTemplatesInJs(
          node,
          _substituteGetVars(jsCodeTemplate),
        );
        batchItems.add((
          script: script,
          result: inputStr,
          nodeRaw: nodeRaw,
          title: '',
        ));
      }

      final template = OnlineJsEvalContext(
        script: '',
        baseUrl: baseUrl.isNotEmpty ? baseUrl : source.normalizedBaseUrl,
        key: key,
        page: page,
        jsLib: source.jsLib,
        sourceName: source.name,
        sourceUrl: source.normalizedBaseUrl,
        sourceGroup: source.groupName,
        sourceHeaders: source.headers,
        charset: source.charset,
        variables: Map<String, String>.from(variables),
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
        allowNetwork: allowJsNetwork,
        allowLoopbackForTest: allowLoopbackForTest,
        timeout: jsTimeout,
      );
      final batchRes = await OnlineJsSandbox.evaluateBatch(
        items: batchItems,
        template: template,
        useBackgroundIsolate: useBackgroundIsolate,
      );
      variables.addAll(batchRes.variables);
      return batchRes.values;
    }

    // General fallback for `<js>...</js>suffix` or mixed `{{...}}` templates.
    final out = List<String>.filled(nodes.length, '');
    for (var i = 0; i < nodes.length; i++) {
      out[i] = await extractString(
        nodes[i],
        trimmed,
        baseUrl: baseUrl,
        key: key,
        page: page,
      );
    }
    return out;
  }

  /// Evaluates a field rule to a single String (supporting `@put`, `@get`,
  /// `<js>...</js>`, `@js:`, and inline `{{expr}}`).
  Future<String> extractString(
    dynamic node,
    String rawRule, {
    String baseUrl = '',
    String key = '',
    int page = 1,
    String title = '',
  }) async {
    final list = await extractStrings(
      node,
      rawRule,
      baseUrl: baseUrl,
      key: key,
      page: page,
      title: title,
    );
    return list.isEmpty ? '' : list.join('\n');
  }

  /// Evaluates a field rule to a list of extracted Strings (e.g. comic pages
  /// or multi-value fields).
  Future<List<String>> extractStrings(
    dynamic node,
    String rawRule, {
    String baseUrl = '',
    String key = '',
    int page = 1,
    String title = '',
  }) async {
    var rule = rawRule.trim();
    if (rule.isEmpty || node == null) return const [];

    rule = _processPutAndGet(node, rule);
    if (rule.isEmpty) return const [];

    // Fast path for pure declarative rules (zero JS overhead).
    if (!_hasJsScriptTagOrAtJs(rule) && !rule.contains('{{')) {
      return OnlineRuleEvaluator.extractStrings(node, rule);
    }

    // Handle `<js>...</js>` or `@js:`.
    if (_hasJsScriptTagOrAtJs(rule)) {
      _assertJsAllowed(rule);
      final jsTag = _jsTagPattern.firstMatch(rule);
      if (jsTag != null) {
        final prefix = rule.substring(0, jsTag.start).trim();
        final jsCode = jsTag.group(1) ?? '';
        final suffix = rule.substring(jsTag.end).trim();

        final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
        final inputStr = prefix.isEmpty
            ? nodeRaw
            : OnlineRuleEvaluator.extractString(node, prefix);
        final interpolatedCode = _interpolateTemplatesInJs(node, jsCode);
        final jsOut = await _runJs(
          script: interpolatedCode,
          resultStr: inputStr,
          nodeRaw: nodeRaw,
          baseUrl: baseUrl,
          key: key,
          page: page,
          title: title,
        );
        if (suffix.isEmpty) {
          return _jsOutputToStringList(jsOut);
        }
        return extractStrings(
          jsOut,
          suffix,
          baseUrl: baseUrl,
          key: key,
          page: page,
          title: title,
        );
      }

      final atJs = _atJsPattern.firstMatch(rule);
      if (atJs != null) {
        final prefix = rule.substring(0, atJs.start).trim();
        final jsCode = rule.substring(atJs.end).trim();
        final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
        final inputStr = prefix.isEmpty
            ? nodeRaw
            : OnlineRuleEvaluator.extractString(node, prefix);
        final interpolatedCode = _interpolateTemplatesInJs(node, jsCode);
        final jsOut = await _runJs(
          script: interpolatedCode,
          resultStr: inputStr,
          nodeRaw: nodeRaw,
          baseUrl: baseUrl,
          key: key,
          page: page,
          title: title,
        );
        return _jsOutputToStringList(jsOut);
      }
    }

    // Handle inline `{{...}}` template strings (e.g. `{{$.tag}},{{java.timeFormat(...)}}`).
    final matches = _mustachePattern.allMatches(rule).toList();
    if (matches.isNotEmpty) {
      final nodeRaw = OnlineRuleEvaluator.serializeNodeForJs(node);
      final sb = StringBuffer();
      var cursor = 0;
      for (final m in matches) {
        sb.write(rule.substring(cursor, m.start));
        final inner = m.group(1)!.trim();
        if (inner.isNotEmpty) {
          if (_looksLikePureDeclarativeMustache(inner)) {
            sb.write(OnlineRuleEvaluator.extractString(node, inner));
          } else if (enableJsSandbox) {
            try {
              final val = await _runJs(
                script: inner,
                resultStr: nodeRaw,
                nodeRaw: nodeRaw,
                baseUrl: baseUrl,
                key: key,
                page: page,
                title: title,
              );
              sb.write(val);
            } catch (_) {
              // Tolerate non-critical decorative field expressions (e.g. category tags).
            }
          }
        }
        cursor = m.end;
      }
      sb.write(rule.substring(cursor));
      final rendered = sb.toString().trim();
      return rendered.isEmpty ? const [] : [rendered];
    }

    return OnlineRuleEvaluator.extractStrings(node, rule);
  }

  Future<String> _evalScriptRuleToString({
    required dynamic node,
    required String rule,
    required String baseUrl,
    required String key,
    required int page,
    required String title,
  }) async {
    final list = await extractStrings(
      node,
      rule,
      baseUrl: baseUrl,
      key: key,
      page: page,
      title: title,
    );
    return list.isEmpty ? '' : list.join('\n');
  }

  Future<String> _runJs({
    required String script,
    required String resultStr,
    required String nodeRaw,
    required String baseUrl,
    required String key,
    required int page,
    required String title,
  }) async {
    final ctx = OnlineJsEvalContext(
      script: script,
      result: resultStr,
      nodeRaw: nodeRaw,
      baseUrl: baseUrl.isNotEmpty ? baseUrl : source.normalizedBaseUrl,
      key: key,
      page: page,
      title: title,
      jsLib: source.jsLib,
      sourceName: source.name,
      sourceUrl: source.normalizedBaseUrl,
      sourceGroup: source.groupName,
      sourceHeaders: source.headers,
      charset: source.charset,
      variables: Map<String, String>.from(variables),
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
      allowNetwork: allowJsNetwork,
      allowLoopbackForTest: allowLoopbackForTest,
      timeout: jsTimeout,
    );

    final out = useBackgroundIsolate
        ? await OnlineJsSandbox.evaluate(ctx)
        : OnlineJsSandbox.evaluateSync(ctx);
    variables.addAll(out.variables);
    return out.value;
  }

  void _assertJsAllowed(String rule) {
    if (OnlineRuleSource.containsIncompatibleNativeApi(rule)) {
      throw StateError(
        '该规则调用了仅限安卓端原生的 JVM/系统接口，桌面端安全沙箱暂不支持',
      );
    }
    if (!enableJsSandbox) {
      throw StateError(
        '该规则依赖 Legado JS 脚本（@js:/<js>），请在「设置 → 在线源与网络」中开启「启用沙箱 JS 规则引擎」后重试',
      );
    }
  }

  static bool _hasJsScriptTagOrAtJs(String rule) {
    final low = rule.toLowerCase();
    return low.contains('<js>') || low.contains('@js:');
  }

  static bool _looksLikePureDeclarativeMustache(String inner) {
    final t = inner.trim();
    if (t.contains('(') ||
        t.contains('java.') ||
        t.contains('baseUrl') ||
        t.contains('result.') ||
        t.contains(';') ||
        t.contains('=>')) {
      return false;
    }
    return t.startsWith(r'$') ||
        t.startsWith('@') ||
        t.startsWith('class.') ||
        t.startsWith('tag.') ||
        t.startsWith('id.');
  }

  String _processPutAndGet(dynamic node, String rule) {
    var out = rule;
    if (out.contains('@put:') || out.contains('@PUT:')) {
      out = out.replaceAllMapped(_putPattern, (m) {
        final body = m.group(1) ?? '';
        for (final entry in body.split(',')) {
          final colon = entry.indexOf(':');
          if (colon <= 0) continue;
          final k = entry.substring(0, colon).trim().replaceAll(
                RegExp('^["\']|["\']\$'),
                '',
              );
          final expr = entry.substring(colon + 1).trim().replaceAll(
                RegExp('^["\']|["\']\$'),
                '',
              );
          if (k.isNotEmpty && expr.isNotEmpty) {
            final v = OnlineRuleEvaluator.extractString(node, expr).trim();
            if (v.isNotEmpty) variables[k] = v;
          }
        }
        return '';
      }).trim();
    }
    return _substituteGetVars(out);
  }

  String _substituteGetVars(String rule) {
    if (!rule.contains('@get:') && !rule.contains('@GET:')) return rule;
    return rule.replaceAllMapped(_getPattern, (m) {
      final k = (m.group(1) ?? '').trim();
      return variables[k] ?? '';
    });
  }

  /// Replaces declarative `{{$.field}}` / `{{@get:{k}}}` placeholders inside a
  /// JS snippet before running QuickJS (e.g. `@js:baseUrl.replace('/list','/{{$._id}}')`).
  String _interpolateTemplatesInJs(dynamic node, String jsCode) {
    if (!jsCode.contains('{{')) return jsCode;
    return jsCode.replaceAllMapped(_mustachePattern, (m) {
      final inner = m.group(1)!.trim();
      if (inner.startsWith('@get:')) {
        return _substituteGetVars(inner);
      }
      if (_looksLikePureDeclarativeMustache(inner)) {
        return OnlineRuleEvaluator.extractString(node, inner);
      }
      return m.group(0)!;
    });
  }

  static List<dynamic> _jsOutputToNodeList(String jsOut) {
    final trimmed = jsOut.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return [trimmed];
  }

  static List<String> _jsOutputToStringList(String jsOut) {
    final trimmed = jsOut.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return decoded
              .map((e) => e == null ? '' : '$e'.trim())
              .where((s) => s.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }
    return [trimmed];
  }
}
