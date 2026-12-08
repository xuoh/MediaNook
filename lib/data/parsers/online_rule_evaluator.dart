import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Safe, pure-Dart declarative rule evaluator (zero arbitrary JS execution)
/// supporting unified JSONPath, CSS selectors, Legado-style shorthand selectors,
/// regular expressions, `||` fallback chains, `&&` concatenation, and
/// `##regex##replacement` post-processing across HTML, JSON, and plain text.
abstract final class OnlineRuleEvaluator {
  static const Set<String> _knownAttrKeywords = {
    'text',
    'textnodes',
    'owntext',
    'html',
    'innerhtml',
    'outerhtml',
    'href',
    'src',
    'data-src',
    'data-original',
    'data-lazy-src',
    'style',
    'title',
    'alt',
    'content',
    'value',
  };

  /// Evaluates [expression] against [node] (a decoded JSON value, a
  /// `dom.Document`, a `dom.Element`, or a raw HTML/JSON/text `String`) and
  /// returns a list of matched child nodes for iterating search results / TOC.
  static List<dynamic> selectNodes(dynamic node, String expression) {
    var expr = expression.trim();
    if (expr.isEmpty || node == null) return const [];

    // Support Legado leading `-` reverse list prefix (e.g. `-id.list@li@a`).
    var reverseList = false;
    if (expr.startsWith('-') && expr.length > 1 && !expr.startsWith('--')) {
      reverseList = true;
      expr = expr.substring(1).trim();
    }

    // Support `||` fallback chains (first non-empty branch wins).
    if (expr.contains('||')) {
      for (final branch in expr.split('||')) {
        final hit = selectNodes(node, branch);
        if (hit.isNotEmpty) {
          return reverseList ? hit.reversed.toList() : hit;
        }
      }
      return const [];
    }

    // Support `&&` union concatenation of node lists (e.g. `class.top&&class.list@tag.li`).
    if (expr.contains('&&')) {
      final combined = <dynamic>[];
      for (final branch in expr.split('&&')) {
        combined.addAll(selectNodes(node, branch));
      }
      return reverseList ? combined.reversed.toList() : combined;
    }

    // Try JSON navigation if node is JSON or string looks like JSON.
    final jsonNode = _tryAsJson(node);
    if (jsonNode != null &&
        (expr.startsWith(r'$') ||
            expr.startsWith('json:') ||
            (!expr.contains('@') &&
                !expr.startsWith('regex:') &&
                !expr.startsWith(':regex(') &&
                !expr.contains(' ') &&
                !expr.contains('>')))) {
      final clean = expr.startsWith('json:') ? expr.substring(5).trim() : expr;
      final res = _evalJsonPath(jsonNode, clean);
      if (res.isNotEmpty) return reverseList ? res.reversed.toList() : res;
    }

    // Regex node extraction (`regex:pattern` or `:regex(pattern)`).
    final regexMatch = _extractRegexPattern(expr);
    if (regexMatch != null) {
      final text = _nodeToRawString(node);
      final reg = RegExp(regexMatch, multiLine: true, dotAll: true);
      final res = [
        for (final m in reg.allMatches(text))
          if ((m.groupCount >= 1 ? m.group(1) : m.group(0)) != null)
            (m.groupCount >= 1 ? m.group(1)! : m.group(0)!),
      ];
      return reverseList ? res.reversed.toList() : res;
    }

    // HTML / CSS selector evaluation.
    final root = _asDomRoot(node);
    if (root == null) return const [];
    final nodes = _queryHtmlNodes(root, expr);
    return reverseList ? nodes.reversed.toList() : nodes;
  }

  /// Evaluates [expression] against [node] and returns a list of extracted
  /// strings (e.g. comic page URLs or multi-match fields).
  static List<String> extractStrings(dynamic node, String expression) {
    final expr = expression.trim();
    if (expr.isEmpty || node == null) return const [];

    // Support `||` fallback chains.
    if (expr.contains('||')) {
      for (final branch in expr.split('||')) {
        final res = extractStrings(node, branch);
        if (res.isNotEmpty) return res;
      }
      return const [];
    }

    // Split optional `##regex##replacement` post-processing suffix.
    String ruleBody = expr;
    String? postRegex;
    String postReplace = '';
    final hashIdx = expr.indexOf('##');
    if (hashIdx >= 0) {
      ruleBody = expr.substring(0, hashIdx).trim();
      final rest = expr.substring(hashIdx + 2);
      final secondHash = rest.indexOf('##');
      if (secondHash >= 0) {
        postRegex = rest.substring(0, secondHash);
        postReplace = rest.substring(secondHash + 2);
      } else {
        postRegex = rest;
        postReplace = '';
      }
    }

    List<String> applyPost(List<String> raw) {
      if (postRegex == null || postRegex.isEmpty) {
        return raw.where((s) => s.trim().isNotEmpty).toList();
      }
      try {
        final reg = RegExp(postRegex, multiLine: true, dotAll: true);
        final hasGroupRef = postReplace.contains(r'$');
        final out = <String>[];
        for (final s in raw) {
          final replaced = hasGroupRef
              ? s.replaceAllMapped(reg, (m) => _expandRegexReplacement(postReplace, m))
              : s.replaceAll(reg, postReplace);
          if (replaced.trim().isNotEmpty) {
            out.add(replaced.trim());
          }
        }
        return out;
      } catch (_) {
        return raw;
      }
    }

    if (ruleBody.isEmpty) {
      return applyPost([_nodeToRawString(node)]);
    }

    // Support `&&` concatenation of sub-rules.
    if (ruleBody.contains('&&')) {
      final parts = <String>[];
      for (final sub in ruleBody.split('&&')) {
        parts.addAll(extractStrings(node, sub));
      }
      return applyPost(parts);
    }

    // Regex extraction (`regex:...` or `:regex(...)`).
    final regexPattern = _extractRegexPattern(ruleBody);
    if (regexPattern != null) {
      final text = _nodeToRawString(node);
      try {
        final reg = RegExp(regexPattern, multiLine: true, dotAll: true);
        final out = <String>[];
        for (final m in reg.allMatches(text)) {
          final v = m.groupCount >= 1 ? m.group(1) : m.group(0);
          if (v != null && v.trim().isNotEmpty) out.add(v.trim());
        }
        return applyPost(out);
      } catch (_) {
        return const [];
      }
    }

    // JSONPath extraction if node is JSON.
    final jsonNode = _tryAsJson(node);
    if (jsonNode != null &&
        (ruleBody.startsWith(r'$') ||
            ruleBody.startsWith('json:') ||
            (!ruleBody.contains('@') &&
                !ruleBody.contains(' ') &&
                !ruleBody.contains('>')))) {
      final clean =
          ruleBody.startsWith('json:') ? ruleBody.substring(5).trim() : ruleBody;
      final hits = _evalJsonPath(jsonNode, clean);
      final out = <String>[];
      for (final h in hits) {
        if (h == null) continue;
        if (h is String) {
          if (h.trim().isNotEmpty) out.add(h.trim());
        } else if (h is num || h is bool) {
          out.add('$h');
        } else {
          out.add(jsonEncode(h));
        }
      }
      if (out.isNotEmpty) return applyPost(out);
    }

    // HTML / CSS selector + `@attr` / `@text` / `@html` / `@ownText`.
    final root = _asDomRoot(node);
    if (root == null) {
      return const [];
    }

    String selectorPart = ruleBody;
    String attrPart = 'text';

    // Handle Legado bare attribute keywords on the current element
    // (e.g. `text`, `href`, `src`, `html`, `ownText`, `style`).
    if (_knownAttrKeywords.contains(ruleBody.toLowerCase())) {
      selectorPart = '';
      attrPart = ruleBody;
    } else if (ruleBody.startsWith('@')) {
      selectorPart = '';
      attrPart = ruleBody.substring(1).trim();
    } else if (ruleBody.contains('@')) {
      final lastAt = ruleBody.lastIndexOf('@');
      final trailing = ruleBody.substring(lastAt + 1).trim();
      final trailingLow = trailing.toLowerCase();
      // Only treat the segment after the last `@` as an attribute when it is
      // NOT another Legado selector step (`tag.a`, `class.foo`, `id.bar`).
      final looksLikeSelectorStep = trailingLow.startsWith('tag.') ||
          trailingLow.startsWith('class.') ||
          trailingLow.startsWith('id.') ||
          trailingLow.startsWith('children');
      if (!looksLikeSelectorStep &&
          (_knownAttrKeywords.contains(trailingLow) ||
              RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]*$').hasMatch(trailing))) {
        selectorPart = ruleBody.substring(0, lastAt).trim();
        attrPart = trailing;
      } else {
        selectorPart = ruleBody;
        attrPart = 'text';
      }
    }

    final targets = selectorPart.isEmpty
        ? [if (root is dom.Element) root else if (root is dom.Document && root.body != null) root.body!]
        : _queryHtmlNodes(root, selectorPart);

    final out = <String>[];
    for (final el in targets) {
      final val = _readElementAttr(el, attrPart);
      if (val != null && val.trim().isNotEmpty) {
        out.add(val.trim());
      }
    }
    return applyPost(out);
  }

  /// Evaluates [expression] against [node] and returns the first non-empty
  /// string (or joined string when [joinWith] is specified).
  static String extractString(
    dynamic node,
    String expression, {
    String joinWith = '\n',
  }) {
    final list = extractStrings(node, expression);
    if (list.isEmpty) return '';
    if (list.length == 1) return list.first;
    return list.join(joinWith);
  }

  /// Evaluates [expression] against [node] and returns only the first non-empty
  /// extracted value (ideal for single-value URL, cover, and title fields so
  /// multi-element selectors never join two URLs with `\n`).
  static String extractFirstString(dynamic node, String expression) {
    final list = extractStrings(node, expression);
    for (final item in list) {
      final t = item.trim();
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  /// Extracts the first non-empty trimmed line from a potentially multi-line
  /// string (defending against `%0A`-corrupted URLs when a selector matches
  /// multiple anchor/image elements).
  static String firstNonEmptyLine(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.contains('\n') && !trimmed.contains('\r')) return trimmed;
    for (final line in trimmed.split(RegExp(r'\r?\n'))) {
      final t = line.trim();
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  /// Resolves [rawUrl] against [baseUrl] into an absolute `http`/`https` URL,
  /// preserving any trailing Legado `,{"headers":{...}}` option block intact.
  static String resolveUrl(String baseUrl, String rawUrl) {
    final clean = firstNonEmptyLine(rawUrl);
    if (clean.isEmpty) return '';

    String urlPart = clean;
    String suffix = '';
    final commaBrace = clean.indexOf(',{');
    if (commaBrace > 0 && clean.endsWith('}')) {
      urlPart = clean.substring(0, commaBrace).trim();
      suffix = clean.substring(commaBrace);
    }
    urlPart = urlPart.replaceAll(RegExp(r'[\r\n\t]+'), '').trim();
    if (urlPart.isEmpty) return '';
    if (urlPart.startsWith('data:')) {
      return urlPart;
    }

    String resolved;
    if (urlPart.startsWith('http://') || urlPart.startsWith('https://')) {
      resolved = urlPart;
    } else if (urlPart.startsWith('//')) {
      final scheme = baseUrl.startsWith('http://') ? 'http:' : 'https:';
      resolved = '$scheme$urlPart';
    } else {
      try {
        final base = Uri.parse(firstNonEmptyLine(baseUrl));
        resolved = base.resolve(urlPart).toString();
      } catch (_) {
        resolved = urlPart;
      }
    }
    return suffix.isEmpty ? resolved : '$resolved$suffix';
  }

  /// Applies Legado-style newline-separated `pattern##replacement` regex rules
  /// to [input] (used for both chapter prose cleanup and audio/video stream URL
  /// rewriting).
  static String applyReplaceRegex(String input, String replaceRegex) {
    if (input.isEmpty || replaceRegex.trim().isEmpty) return input;
    var working = input;
    for (final line in replaceRegex.split('\n')) {
      final rule = line.trim();
      if (rule.isEmpty) continue;
      final cleanRule = rule.startsWith('##') ? rule.substring(2) : rule;
      final parts = cleanRule.split('##');
      final pattern = parts.first;
      if (pattern.isEmpty) continue;
      final rep = parts.length > 1 ? parts[1] : '';
      try {
        final reg = RegExp(pattern, multiLine: true, dotAll: true);
        if (rep.contains(r'$')) {
          working = working.replaceAllMapped(reg, (m) {
            return rep.replaceAllMapped(RegExp(r'\$(\d+)'), (gm) {
              final idx = int.tryParse(gm.group(1) ?? '') ?? -1;
              if (idx >= 0 && idx <= m.groupCount) {
                return m.group(idx) ?? '';
              }
              return gm.group(0) ?? '';
            });
          });
        } else {
          working = working.replaceAll(reg, rep);
        }
      } catch (_) {}
    }
    return working;
  }

  /// Converts an HTML chapter body or plain prose text into clean, readable
  /// paragraphs (stripping `<script>`, `<style>`, ads, and collapsing whitespace).
  static List<String> htmlOrTextToParagraphs(
    String raw, {
    String replaceRegex = '',
  }) {
    final htmlRules = <({String pattern, String replacement})>[];
    final textRules = <({String pattern, String replacement})>[];
    if (replaceRegex.trim().isNotEmpty) {
      for (final line in replaceRegex.split('\n')) {
        final rule = line.trim();
        if (rule.isEmpty) continue;
        final cleanRule = rule.startsWith('##') ? rule.substring(2) : rule;
        final parts = cleanRule.split('##');
        final pattern = parts.first;
        if (pattern.isEmpty) continue;
        final rep = parts.length > 1 ? parts[1] : '';
        if (pattern.contains('<')) {
          htmlRules.add((pattern: pattern, replacement: rep));
        } else {
          textRules.add((pattern: pattern, replacement: rep));
        }
      }
    }

    var working = raw;
    for (final r in htmlRules) {
      try {
        working = working.replaceAll(
          RegExp(r.pattern, multiLine: true, dotAll: true),
          r.replacement,
        );
      } catch (_) {}
    }

    final trimmed = working.trim();
    if (trimmed.isEmpty) return const [];

    if (trimmed.contains('<') && trimmed.contains('>')) {
      // Replace `<br>` / `</p>` / `</div>` boundaries with newlines before DOM strip.
      final withBreaks = trimmed
          .replaceAll(RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false, dotAll: true), '')
          .replaceAll(RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true), '')
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</(?:p|div|li|h[1-6]|section|article|blockquote)>', caseSensitive: false), '\n');
      final doc = html_parser.parseFragment(withBreaks);
      working = doc.text ?? '';
    }

    var normalized = working
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u3000', ' ');

    for (final r in textRules) {
      try {
        normalized = normalized.replaceAll(
          RegExp(r.pattern, multiLine: true),
          r.replacement,
        );
      } catch (_) {}
    }

    final paragraphs = <String>[];
    for (final line in normalized.split('\n')) {
      final clean = line.trim();
      if (clean.isNotEmpty) {
        paragraphs.add(clean);
      }
    }
    return paragraphs;
  }

  // ---- Internal JSONPath evaluator ----

  static dynamic _tryAsJson(dynamic node) {
    if (node is Map || node is List) return node;
    if (node is String) {
      final t = node.trimLeft();
      if (t.startsWith('{') || t.startsWith('[')) {
        try {
          return jsonDecode(t);
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  /// Evaluates common JSONPath expressions:
  /// - `$` (root)
  /// - `$.data.items[*]`
  /// - `$.items[0].title`
  /// - `data.list.name`
  /// - `$.items[*].url`
  static List<dynamic> _evalJsonPath(dynamic root, String path) {
    var clean = path.trim();
    if (clean.isEmpty || clean == r'$') {
      if (root is List) return List<dynamic>.of(root);
      return [root];
    }
    if (clean.startsWith(r'$.')) {
      clean = clean.substring(2);
    } else if (clean.startsWith(r'$')) {
      clean = clean.substring(1);
    }

    // Legado trailing-rule shorthand after `</js>`: `result` refers to the
    // JS output root itself, and `result.foo` accesses `foo` on the root when
    // no literal `"result"` key exists.
    if (clean == 'result') {
      if (root is Map && root.containsKey('result')) {
        final v = root['result'];
        return v is List ? List<dynamic>.of(v) : (v != null ? [v] : const []);
      }
      if (root is List) return List<dynamic>.of(root);
      return root != null ? [root] : const [];
    }
    if (clean.startsWith('result.') &&
        (root is! Map || !root.containsKey('result'))) {
      clean = clean.substring(7);
    }

    // Tokenize segments: `a.b[0].c[*]` -> ['a', 'b', '[0]', 'c', '[*]']
    final tokens = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < clean.length; i++) {
      final ch = clean[i];
      if (ch == '.') {
        if (buf.isNotEmpty) {
          tokens.add(buf.toString());
          buf.clear();
        }
      } else if (ch == '[') {
        if (buf.isNotEmpty) {
          tokens.add(buf.toString());
          buf.clear();
        }
        final close = clean.indexOf(']', i + 1);
        if (close > i) {
          tokens.add(clean.substring(i, close + 1));
          i = close;
        }
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) tokens.add(buf.toString());

    var current = <dynamic>[root];
    for (final rawTok in tokens) {
      final tok = rawTok.trim();
      if (tok.isEmpty) continue;
      final next = <dynamic>[];
      if (tok == '[*]' || tok == '*') {
        for (final item in current) {
          if (item is List) {
            next.addAll(item);
          } else if (item is Map) {
            next.addAll(item.values);
          }
        }
      } else if (tok.startsWith('[') && tok.endsWith(']')) {
        final inner = tok.substring(1, tok.length - 1).trim();
        final idx = int.tryParse(inner);
        if (idx != null) {
          for (final item in current) {
            if (item is List) {
              final resolved = idx < 0 ? item.length + idx : idx;
              if (resolved >= 0 && resolved < item.length) {
                next.add(item[resolved]);
              }
            }
          }
        } else {
          final unquoted = inner.replaceAll(RegExp('^["\']|["\']\$'), '');
          for (final item in current) {
            if (item is Map && item.containsKey(unquoted)) {
              next.add(item[unquoted]);
            }
          }
        }
      } else {
        for (final item in current) {
          if (item is Map && item.containsKey(tok)) {
            final v = item[tok];
            if (v != null) next.add(v);
          } else if (item is List) {
            for (final sub in item) {
              if (sub is Map && sub.containsKey(tok) && sub[tok] != null) {
                next.add(sub[tok]);
              }
            }
          }
        }
      }
      current = next;
      if (current.isEmpty) break;
    }

    // Flatten single wrapped list when selecting a list node (e.g. `$.data.items`).
    if (current.length == 1 && current.first is List) {
      return List<dynamic>.of(current.first as List);
    }
    return current;
  }

  // ---- Internal HTML / CSS / Legado shorthand evaluator ----

  static dynamic _asDomRoot(dynamic node) {
    if (node is dom.Document || node is dom.Element) return node;
    if (node is String) return html_parser.parse(node);
    return null;
  }

  static List<dom.Element> _queryHtmlNodes(dynamic root, String rawSelector) {
    var sel = rawSelector.trim();
    if (sel.isEmpty) return const [];
    if (sel.startsWith('@css:')) {
      sel = sel.substring(5).trim();
    } else if (sel.startsWith('@@')) {
      sel = sel.substring(2).trim();
    } else if (sel.toLowerCase().startsWith('default:')) {
      sel = sel.substring(8).trim();
    }
    if (sel.isEmpty) return const [];

    // Handle Legado shorthand chains like `class.book-item@tag.a.0`,
    // `id.detail-list-select-1@li@a`, `text.目录`, or `tag.li!0:2`
    if (sel.startsWith('class.') ||
        sel.startsWith('tag.') ||
        sel.startsWith('id.') ||
        sel.startsWith('text.') ||
        sel.startsWith('children') ||
        sel.contains('@') ||
        RegExp(r'\[[-!\d:,]+\]$').hasMatch(sel)) {
      return _queryLegadoShorthand(root, sel);
    }

    // Support optional `.N` index suffix at the end of a CSS selector (e.g. `a.0`)
    int? pickIndex;
    final idxMatch = RegExp(r'^(.+?)\.(-?\d+)$').firstMatch(sel);
    if (idxMatch != null) {
      sel = idxMatch.group(1)!.trim();
      pickIndex = int.tryParse(idxMatch.group(2)!);
    }

    try {
      final List<dom.Element> matched = root is dom.Document
          ? root.querySelectorAll(sel)
          : (root is dom.Element ? root.querySelectorAll(sel) : const []);
      if (pickIndex != null) {
        final resolved = pickIndex < 0 ? matched.length + pickIndex : pickIndex;
        if (resolved >= 0 && resolved < matched.length) {
          return [matched[resolved]];
        }
        return const [];
      }
      return matched;
    } catch (_) {
      return const [];
    }
  }

  static List<dom.Element> _queryLegadoShorthand(dynamic root, String chain) {
    final steps = chain.split('@').map((s) => s.trim()).where((s) => s.isNotEmpty);
    List<dynamic> current = [root];

    for (final rawStep in steps) {
      var step = rawStep;
      Set<int>? excludedIndices;
      String? bracketSpec;

      // Support Legado bracket index/slice suffix: `[0]`, `[-1]`, `[1:]`, `[0:10]`, `[!0:12]`.
      final bracketMatch = RegExp(r'^(.+?)\[([-!\d:,]+)\]$').firstMatch(step);
      if (bracketMatch != null) {
        step = bracketMatch.group(1)!.trim();
        bracketSpec = bracketMatch.group(2)!.trim();
      }

      // Support optional `!idx1:idx2` index exclusion suffix (e.g. `tag.dd!0:12`).
      final bangIdx = step.indexOf('!');
      if (bangIdx > 0) {
        final exclPart = step.substring(bangIdx + 1).trim();
        step = step.substring(0, bangIdx).trim();
        excludedIndices = _parseIndexSpec(exclPart);
      }

      if (step == 'children') {
        final next = <dom.Element>[];
        for (final node in current) {
          if (node is dom.Element) {
            next.addAll(node.children);
          } else if (node is dom.Document && node.body != null) {
            next.addAll(node.body!.children);
          }
        }
        current = _applyBracketSlice(
          _filterExcluded(next, excludedIndices),
          bracketSpec,
        );
        if (current.isEmpty) break;
        continue;
      }

      // Legado `text.<needle>` step matches elements whose text contains needle.
      if (step.startsWith('text.')) {
        final needle = step.substring(5).trim();
        final next = <dom.Element>[];
        for (final node in current) {
          final allEls = node is dom.Document
              ? node.querySelectorAll('*')
              : (node is dom.Element ? node.querySelectorAll('*') : const <dom.Element>[]);
          for (final el in allEls) {
            if (needle.isNotEmpty && el.text.contains(needle)) {
              next.add(el);
            }
          }
        }
        current = _applyBracketSlice(
          _filterExcluded(next, excludedIndices),
          bracketSpec,
        );
        if (current.isEmpty) break;
        continue;
      }

      String css;
      int? idx;
      if (step.startsWith('class.') ||
          step.startsWith('id.') ||
          step.startsWith('tag.')) {
        final parts = step.split('.');
        final kind = parts[0];
        String target;
        if (parts.length >= 3 && int.tryParse(parts.last) != null) {
          idx = int.tryParse(parts.last);
          target = parts.sublist(1, parts.length - 1).join('.');
        } else {
          target = parts.sublist(1).join('.');
        }
        if (kind == 'class') {
          // Support space-separated multi-class Legado selectors like `class.book-list clearfix`.
          final classes = target
              .split(RegExp(r'\s+'))
              .map((c) => c.trim())
              .where((c) => c.isNotEmpty)
              .toList();
          css = classes.isEmpty ? '' : classes.map((c) => '.$c').join();
        } else if (kind == 'id') {
          css = '#${target.trim()}';
        } else {
          css = target.trim();
        }
      } else {
        // Bare CSS / tag step inside `@` chain (e.g. `li`, `a`, `a.0`, `div.item`).
        final idxMatch = RegExp(r'^(.+?)\.(-?\d+)$').firstMatch(step);
        if (idxMatch != null) {
          css = idxMatch.group(1)!.trim();
          idx = int.tryParse(idxMatch.group(2)!);
        } else {
          css = step;
        }
      }

      if (css.isEmpty) continue;
      final next = <dom.Element>[];
      for (final node in current) {
        try {
          final List<dom.Element> hits = node is dom.Document
              ? node.querySelectorAll(css)
              : (node is dom.Element ? node.querySelectorAll(css) : const []);
          var filtered = _filterExcluded(hits, excludedIndices);
          filtered = _applyBracketSlice(filtered, bracketSpec);
          if (idx != null) {
            final r = idx < 0 ? filtered.length + idx : idx;
            if (r >= 0 && r < filtered.length) next.add(filtered[r]);
          } else {
            next.addAll(filtered);
          }
        } catch (_) {}
      }
      current = next;
      if (current.isEmpty) break;
    }

    return current.whereType<dom.Element>().toList();
  }

  static List<dom.Element> _applyBracketSlice(
    List<dom.Element> hits,
    String? spec,
  ) {
    if (spec == null || spec.isEmpty || hits.isEmpty) return hits;
    if (spec.startsWith('!')) {
      return _filterExcluded(hits, _parseIndexSpec(spec.substring(1)));
    }
    if (spec.contains(':')) {
      final parts = spec.split(':');
      final startRaw = parts[0].trim().isEmpty ? 0 : int.tryParse(parts[0].trim()) ?? 0;
      final endRaw = parts.length > 1 && parts[1].trim().isNotEmpty
          ? int.tryParse(parts[1].trim())
          : null;
      final start = (startRaw < 0 ? hits.length + startRaw : startRaw)
          .clamp(0, hits.length);
      final end = endRaw == null
          ? hits.length
          : (endRaw < 0 ? hits.length + endRaw : endRaw + 1)
              .clamp(0, hits.length);
      if (start >= end) return const [];
      return hits.sublist(start, end);
    }
    if (spec.contains(',')) {
      final out = <dom.Element>[];
      for (final tok in spec.split(',')) {
        final rawIdx = int.tryParse(tok.trim());
        if (rawIdx == null) continue;
        final resolved = rawIdx < 0 ? hits.length + rawIdx : rawIdx;
        if (resolved >= 0 && resolved < hits.length) {
          out.add(hits[resolved]);
        }
      }
      return out;
    }
    final single = int.tryParse(spec);
    if (single == null) return hits;
    final resolved = single < 0 ? hits.length + single : single;
    if (resolved >= 0 && resolved < hits.length) return [hits[resolved]];
    return const [];
  }

  static Set<int> _parseIndexSpec(String spec) {
    final out = <int>{};
    for (final tok in spec.split(RegExp(r'[:,]'))) {
      final v = int.tryParse(tok.trim());
      if (v != null) out.add(v);
    }
    return out;
  }

  static List<dom.Element> _filterExcluded(
    List<dom.Element> hits,
    Set<int>? excluded,
  ) {
    if (excluded == null || excluded.isEmpty) return hits;
    final resolved = <int>{
      for (final i in excluded) i < 0 ? hits.length + i : i,
    };
    return [
      for (var i = 0; i < hits.length; i++)
        if (!resolved.contains(i)) hits[i],
    ];
  }

  static String _expandRegexReplacement(String template, Match m) {
    return template.replaceAllMapped(RegExp(r'\$(\d+)'), (ref) {
      final idx = int.tryParse(ref.group(1)!) ?? 0;
      if (idx <= m.groupCount) {
        return m.group(idx) ?? '';
      }
      return '';
    });
  }

  /// Extracts all `<img>` image URLs from an HTML fragment (used when a comic
  /// rule returns HTML containing `<img>` tags instead of bare URL strings,
  /// including Legado JS output such as `<img src="url,{"headers":{...}}">`).
  static List<String> extractImgUrlsFromHtml(String htmlFragment) {
    if (!htmlFragment.contains('<img') && !htmlFragment.contains('<IMG')) {
      return const [];
    }
    final urls = <String>[];
    final tagReg = RegExp(r'<img\b[^>]*>', caseSensitive: false);
    final legadoJsonSrcReg = RegExp(
      r'''src\s*=\s*"([^"]+,\{[^>]*\})"\s*/?>''',
      caseSensitive: false,
    );
    final matches = tagReg.allMatches(htmlFragment).toList();
    if (matches.isEmpty) return const [];

    for (final m in matches) {
      final tag = m.group(0)!;
      final legadoHit = legadoJsonSrcReg.firstMatch(tag);
      if (legadoHit != null) {
        final raw = legadoHit.group(1)!.trim();
        if (raw.isNotEmpty) {
          urls.add(raw);
          continue;
        }
      }
      final frag = html_parser.parseFragment(tag);
      for (final el in frag.querySelectorAll('img')) {
        final src = _firstNonEmptyAttr(
          el,
          const ['data-original', 'data-src', 'data-lazy-src', 'src'],
        );
        if (src != null && src.isNotEmpty) urls.add(src);
      }
    }
    return urls;
  }

  static String? _readElementAttr(dom.Element el, String attr) {
    final low = attr.toLowerCase();
    return switch (low) {
      '' || 'text' || 'textnodes' => el.text,
      'owntext' => el.nodes
          .whereType<dom.Text>()
          .map((t) => t.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' '),
      'html' || 'innerhtml' => el.innerHtml,
      'outerhtml' => el.outerHtml,
      'src' => _firstRealImageAttr(
          el,
          const [
            'data-original',
            'data-src',
            'data-lazy-src',
            'data-lazy',
            'data-echo',
            'data-url',
            'data-img',
            '_src',
            'src',
          ],
        ),
      _ => el.attributes[attr] ?? el.attributes[low],
    };
  }

  static String? _firstRealImageAttr(dom.Element el, List<String> keys) {
    String? dataUriFallback;
    for (final k in keys) {
      final v = el.attributes[k]?.trim();
      if (v == null || v.isEmpty) continue;
      if (v.startsWith('data:image/')) {
        dataUriFallback ??= v;
        continue;
      }
      return v;
    }
    return dataUriFallback;
  }

  static String? _firstNonEmptyAttr(dom.Element el, List<String> keys) {
    for (final k in keys) {
      final v = el.attributes[k]?.trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  static String? _extractRegexPattern(String expr) {
    if (expr.startsWith('regex:')) {
      return expr.substring(6).trim();
    }
    if (expr.startsWith(':regex(') && expr.endsWith(')')) {
      return expr.substring(7, expr.length - 1).trim();
    }
    return null;
  }

  /// Serializes any evaluator node (DOM Element/Document, JSON Map/List, or
  /// String) into a String payload suitable for passing into the QuickJS
  /// sandbox.
  static String serializeNodeForJs(dynamic node) => _nodeToRawString(node);

  /// Splits a Legado per-image URL entry such as
  /// `https://cdn.example/1.jpg,{"headers":{"Referer":"https://..."}}` into its
  /// clean URL and optional inline HTTP headers.
  static ({String url, Map<String, String> headers}) parseLegadoImageEntry(
    String raw,
  ) {
    final trimmed = raw.trim();
    final commaBrace = trimmed.indexOf(',{');
    if (commaBrace > 0 && trimmed.endsWith('}')) {
      final urlPart = trimmed.substring(0, commaBrace).trim();
      final optPart = trimmed.substring(commaBrace + 1);
      try {
        final decoded = jsonDecode(optPart);
        if (decoded is Map) {
          final headers = <String, String>{};
          final rawHeaders = decoded['headers'];
          if (rawHeaders is Map) {
            rawHeaders.forEach((k, v) {
              if (k is String && v != null && k.trim().isNotEmpty) {
                headers[k.trim()] = v.toString();
              }
            });
          }
          return (url: urlPart, headers: headers);
        }
      } catch (_) {}
    }
    return (url: trimmed, headers: const {});
  }

  static String _nodeToRawString(dynamic node) {
    if (node is String) return node;
    if (node is dom.Element) return node.outerHtml;
    if (node is dom.Document) return node.outerHtml;
    try {
      return jsonEncode(node);
    } catch (_) {
      return '$node';
    }
  }
}
