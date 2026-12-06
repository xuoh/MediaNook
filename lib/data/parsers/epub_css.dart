import 'dart:math' as math;

import 'package:html/dom.dart' as dom;

import '../../domain/entities/reflow_book.dart';

/// Pure-Dart CSS parser and cascade resolver tailored for EPUB2/EPUB3 XHTML
/// documents (supports external `.css` stylesheets, `<style>` blocks, and
/// inline `style="..."` attributes).
class EpubStyleSheet {
  EpubStyleSheet._(this._rules);

  static final EpubStyleSheet empty = EpubStyleSheet._(const []);

  final List<_CssRule> _rules;

  bool get isEmpty => _rules.isEmpty;

  /// Parses one or more CSS stylesheet strings in order of appearance.
  static EpubStyleSheet parseAll(Iterable<String> sources) {
    final rules = <_CssRule>[];
    var order = 0;
    for (final src in sources) {
      if (src.trim().isEmpty) continue;
      order = _parseInto(src, rules, order);
    }
    return rules.isEmpty ? empty : EpubStyleSheet._(rules);
  }

  static int _parseInto(String rawCss, List<_CssRule> out, int startOrder) {
    var order = startOrder;
    // Strip /* ... */ comments
    final noComments = rawCss.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
    var i = 0;
    final len = noComments.length;

    while (i < len) {
      while (i < len && noComments.codeUnitAt(i) <= 0x20) {
        i++;
      }
      if (i >= len) break;

      // Handle @-rules
      if (noComments.codeUnitAt(i) == 0x40 /* '@' */) {
        final semiIdx = noComments.indexOf(';', i);
        final braceIdx = noComments.indexOf('{', i);
        if (semiIdx >= 0 && (braceIdx < 0 || semiIdx < braceIdx)) {
          i = semiIdx + 1;
          continue;
        }
        if (braceIdx >= 0) {
          final header =
              noComments.substring(i, braceIdx).trim().toLowerCase();
          final closeBrace = _findMatchingBrace(noComments, braceIdx);
          final inner = noComments.substring(braceIdx + 1, closeBrace);
          // Recurse into screen-applicable @media / @supports blocks; skip @font-face / @keyframes
          if (header.startsWith('@media') &&
              !header.contains('print') &&
              !header.contains('speech')) {
            order = _parseInto(inner, out, order);
          } else if (header.startsWith('@supports')) {
            order = _parseInto(inner, out, order);
          }
          i = closeBrace + 1;
          continue;
        }
        break;
      }

      final braceIdx = noComments.indexOf('{', i);
      if (braceIdx < 0) break;
      final selectorGroup = noComments.substring(i, braceIdx).trim();
      final closeBrace = _findMatchingBrace(noComments, braceIdx);
      final body = noComments.substring(braceIdx + 1, closeBrace);
      i = closeBrace + 1;

      if (selectorGroup.isEmpty) continue;
      final decls = parseDeclarations(body);
      if (decls.isEmpty) continue;

      for (final rawSel in selectorGroup.split(',')) {
        final sel = _CssSelector.tryParse(rawSel.trim());
        if (sel != null) {
          out.add(_CssRule(sel, decls, order++));
        }
      }
    }
    return order;
  }

  static int _findMatchingBrace(String s, int openIdx) {
    var depth = 0;
    for (var i = openIdx; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c == 0x7B /* '{' */) {
        depth++;
      } else if (c == 0x7D /* '}' */) {
        depth--;
        if (depth <= 0) return i;
      }
    }
    return s.length;
  }

  /// Parses `prop: value; prop2: value2` into lowercase property -> raw value.
  static Map<String, String> parseDeclarations(String raw) {
    final map = <String, String>{};
    for (final part in raw.split(';')) {
      final colon = part.indexOf(':');
      if (colon <= 0) continue;
      final prop = part.substring(0, colon).trim().toLowerCase();
      var val = part.substring(colon + 1).trim();
      if (prop.isEmpty || val.isEmpty) continue;
      val = val.replaceAll(RegExp(r'\s*!important\s*$', caseSensitive: false), '').trim();
      if (val.isNotEmpty) {
        map[prop] = val;
      }
    }
    return map;
  }

  /// Resolves all matching stylesheet rules + HTML presentational attributes +
  /// inline `style="..."` for [element], merged with [parent] inherited props.
  EpubComputedStyle computeForElement(
    dom.Element element,
    EpubComputedStyle parent,
  ) {
    final matched = <_CssRule>[];
    for (final rule in _rules) {
      if (rule.selector.matches(element)) {
        matched.add(rule);
      }
    }
    if (matched.length > 1) {
      matched.sort((a, b) {
        final cmp = a.selector.specificity.compareTo(b.selector.specificity);
        return cmp != 0 ? cmp : a.order.compareTo(b.order);
      });
    }

    final merged = <String, String>{};
    for (final r in matched) {
      merged.addAll(r.declarations);
    }

    // Legacy HTML presentational attributes (`align`, `color`, `bgcolor`, `width`)
    final attrs = element.attributes;
    final alignAttr = attrs['align']?.trim().toLowerCase();
    if (alignAttr != null && alignAttr.isNotEmpty) {
      merged.putIfAbsent('text-align', () => alignAttr);
    }
    final bgAttr = attrs['bgcolor']?.trim();
    if (bgAttr != null && bgAttr.isNotEmpty) {
      merged.putIfAbsent('background-color', () => bgAttr);
    }
    final fgAttr = attrs['color']?.trim();
    if (fgAttr != null && fgAttr.isNotEmpty) {
      merged.putIfAbsent('color', () => fgAttr);
    }
    final widthAttr = attrs['width']?.trim();
    if (widthAttr != null && widthAttr.isNotEmpty) {
      merged.putIfAbsent(
        'width',
        () => RegExp(r'^\d+$').hasMatch(widthAttr) ? '${widthAttr}px' : widthAttr,
      );
    }
    final heightAttr = attrs['height']?.trim();
    if (heightAttr != null && heightAttr.isNotEmpty) {
      merged.putIfAbsent(
        'height',
        () => RegExp(r'^\d+$').hasMatch(heightAttr) ? '${heightAttr}px' : heightAttr,
      );
    }

    // Inline `style="..."` has highest priority
    final inlineRaw = attrs['style'];
    if (inlineRaw != null && inlineRaw.isNotEmpty) {
      merged.addAll(parseDeclarations(inlineRaw));
    }

    return parent.deriveChild(element.localName?.toLowerCase() ?? '', merged);
  }
}

class _CssRule {
  const _CssRule(this.selector, this.declarations, this.order);

  final _CssSelector selector;
  final Map<String, String> declarations;
  final int order;
}

enum _Combinator { descendant, child }

class _CompoundPart {
  const _CompoundPart({
    this.tag,
    this.id,
    this.classes = const [],
    this.combinatorToRight,
  });

  final String? tag;
  final String? id;
  final List<String> classes;
  final _Combinator? combinatorToRight;

  bool matchesSingle(dom.Element el) {
    if (tag != null && tag != '*' && el.localName?.toLowerCase() != tag) {
      return false;
    }
    if (id != null && (el.attributes['id'] ?? '') != id) {
      return false;
    }
    if (classes.isNotEmpty) {
      final elClasses = el.classes;
      for (final c in classes) {
        if (!elClasses.contains(c)) return false;
      }
    }
    return true;
  }
}

class _CssSelector {
  const _CssSelector(this.parts, this.specificity);

  /// Ordered from leftmost ancestor to rightmost target element.
  final List<_CompoundPart> parts;
  final int specificity;

  static _CssSelector? tryParse(String raw) {
    if (raw.isEmpty) return null;
    // Strip harmless pseudo-elements/classes except `:not` / `:nth` which we ignore safely
    var cleaned = raw
        .replaceAll(RegExp(r'::?[a-zA-Z-]+(\([^)]*\))?'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .trim();
    if (cleaned.isEmpty) return null;

    // Normalize `>` child combinators
    cleaned = cleaned.replaceAll('>', ' > ');
    final tokens =
        cleaned.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return null;

    final rawParts = <({String token, _Combinator? nextComb})>[];
    var i = 0;
    while (i < tokens.length) {
      final tok = tokens[i];
      if (tok == '>' || tok == '+' || tok == '~') {
        if (tok != '>') return null; // Sibling combinators rarely matter in EPUB
        i++;
        continue;
      }
      _Combinator? comb;
      if (i + 1 < tokens.length) {
        if (tokens[i + 1] == '>') {
          comb = _Combinator.child;
          i += 2;
        } else {
          comb = _Combinator.descendant;
          i += 1;
        }
      } else {
        i += 1;
      }
      rawParts.add((token: tok, nextComb: comb));
    }
    if (rawParts.isEmpty) return null;

    var idCount = 0;
    var classCount = 0;
    var tagCount = 0;
    final parsedParts = <_CompoundPart>[];

    for (final rp in rawParts) {
      String? tag;
      String? id;
      final classes = <String>[];

      final matches =
          RegExp(r'([#.])?([a-zA-Z0-9_-]+|\*)').allMatches(rp.token);
      for (final m in matches) {
        final prefix = m.group(1);
        final name = m.group(2)!;
        if (prefix == '#') {
          id = name;
          idCount++;
        } else if (prefix == '.') {
          classes.add(name);
          classCount++;
        } else {
          tag = name.toLowerCase();
          if (tag != '*') tagCount++;
        }
      }
      if (tag == null && id == null && classes.isEmpty) return null;
      parsedParts.add(
        _CompoundPart(
          tag: tag,
          id: id,
          classes: classes,
          combinatorToRight: rp.nextComb,
        ),
      );
    }

    final spec = idCount * 10000 + classCount * 100 + tagCount;
    return _CssSelector(parsedParts, spec);
  }

  bool matches(dom.Element element) {
    if (!parts.last.matchesSingle(element)) return false;
    if (parts.length == 1) return true;
    return _matchAncestors(element, parts.length - 2, parts[parts.length - 2].combinatorToRight!);
  }

  bool _matchAncestors(dom.Element current, int partIdx, _Combinator comb) {
    final part = parts[partIdx];
    if (comb == _Combinator.child) {
      final p = current.parent;
      if (p == null) return false;
      if (!part.matchesSingle(p)) return false;
      if (partIdx == 0) return true;
      return _matchAncestors(p, partIdx - 1, parts[partIdx - 1].combinatorToRight!);
    }

    dom.Element? p = current.parent;
    while (p != null) {
      if (part.matchesSingle(p)) {
        if (partIdx == 0) return true;
        if (_matchAncestors(
          p,
          partIdx - 1,
          parts[partIdx - 1].combinatorToRight!,
        )) {
          return true;
        }
      }
      p = p.parent;
    }
    return false;
  }
}

/// Resolved CSS properties for a DOM node (combining inherited text styles and
/// non-inherited box/layout properties).
class EpubComputedStyle {
  const EpubComputedStyle({
    this.displayHidden = false,
    this.displayInline = false,
    this.displayInlineBlock = false,
    this.floatSide,
    this.isVerticalWriting = false,
    this.align,
    this.explicitZeroIndent = false,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.fontSizeScale = 1.0,
    this.textColorArgb,
    this.hasAncestorBackground = false,
    this.backgroundColorArgb,
    this.borderColorArgb,
    this.borderWidth = 0.0,
    this.borderRadius = 0.0,
    this.isCircularBadge = false,
    this.leftMarginEm = 0.0,
    this.rightMarginEm = 0.0,
    this.leftMarginRatio = 0.0,
    this.rightMarginRatio = 0.0,
    this.autoHorizontalMargin = false,
    this.autoLeftMargin = false,
    this.widthEm,
    this.widthRatio,
    this.heightEm,
    this.paddingEm = 0.0,
  });

  static const EpubComputedStyle root = EpubComputedStyle();

  final bool displayHidden;
  final bool displayInline;
  final bool displayInlineBlock;
  final String? floatSide; // 'left' | 'right'
  final bool isVerticalWriting;

  // Inherited text properties
  final ReflowBlockAlign? align;
  final bool explicitZeroIndent;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final double fontSizeScale;
  final int? textColorArgb;
  final bool hasAncestorBackground;

  // Non-inherited box properties on this element
  final int? backgroundColorArgb;
  final int? borderColorArgb;
  final double borderWidth;
  final double borderRadius;
  final bool isCircularBadge;
  final double leftMarginEm;
  final double rightMarginEm;
  final double leftMarginRatio;
  final double rightMarginRatio;
  final bool autoHorizontalMargin;
  final bool autoLeftMargin;
  final double? widthEm;
  final double? widthRatio;
  final double? heightEm;
  final double paddingEm;

  EpubComputedStyle deriveChild(String tag, Map<String, String> decls) {
    final disp = decls['display']?.toLowerCase();
    final vis = decls['visibility']?.toLowerCase();
    if (disp == 'none' || vis == 'hidden') {
      return const EpubComputedStyle(displayHidden: true);
    }

    // Inherited properties start from parent
    var nextAlign = align;
    var nextZeroIndent = explicitZeroIndent;
    var nextBold = bold || tag == 'b' || tag == 'strong' || tag == 'th';
    var nextItalic =
        italic || tag == 'i' || tag == 'em' || tag == 'cite' || tag == 'dfn';
    var nextUnderline = underline || tag == 'u' || tag == 'ins';
    var nextStrike =
        strikethrough || tag == 's' || tag == 'strike' || tag == 'del';
    var nextScale = fontSizeScale;
    if (tag == 'small' || tag == 'sub' || tag == 'sup') {
      nextScale *= 0.8;
    } else if (tag == 'big') {
      nextScale *= 1.2;
    }
    var nextVertical = isVerticalWriting;

    // Writing mode (`vertical-rl` / `-epub-writing-mode` / `-webkit-writing-mode`)
    final wm = (decls['writing-mode'] ??
            decls['-epub-writing-mode'] ??
            decls['-webkit-writing-mode'] ??
            '')
        .toLowerCase();
    if (wm.contains('vertical')) {
      nextVertical = true;
    } else if (wm.contains('horizontal')) {
      nextVertical = false;
    }

    // Text alignment
    final ta = decls['text-align']?.toLowerCase();
    if (ta != null) {
      if (ta.contains('center')) {
        nextAlign = ReflowBlockAlign.center;
      } else if (ta.contains('right') || ta == 'end') {
        nextAlign = ReflowBlockAlign.right;
      } else if (ta.contains('left') || ta == 'start') {
        nextAlign = ReflowBlockAlign.left;
      } else if (ta.contains('justify')) {
        nextAlign = ReflowBlockAlign.justify;
      }
    } else if (tag == 'center') {
      nextAlign = ReflowBlockAlign.center;
    }

    // Text indent
    final ti = decls['text-indent']?.trim().toLowerCase();
    if (ti != null) {
      final parsedTi = _parseLength(ti);
      if (parsedTi.em != null && parsedTi.em!.abs() < 0.05 ||
          parsedTi.ratio != null && parsedTi.ratio!.abs() < 0.01 ||
          ti == '0') {
        nextZeroIndent = true;
      } else if ((parsedTi.em ?? 0) >= 0.5) {
        nextZeroIndent = false;
      }
    }

    // Font weight / style / decoration
    final fw = decls['font-weight']?.toLowerCase();
    if (fw != null) {
      if (fw == 'bold' ||
          fw == 'bolder' ||
          (int.tryParse(fw) != null && int.parse(fw) >= 600)) {
        nextBold = true;
      } else if (fw == 'normal' ||
          fw == 'lighter' ||
          (int.tryParse(fw) != null && int.parse(fw) <= 400)) {
        nextBold = false;
      }
    }
    final fs = decls['font-style']?.toLowerCase();
    if (fs != null) {
      if (fs.contains('italic') || fs.contains('oblique')) {
        nextItalic = true;
      } else if (fs == 'normal') {
        nextItalic = false;
      }
    }
    final td =
        (decls['text-decoration'] ?? decls['text-decoration-line'] ?? '')
            .toLowerCase();
    if (td.isNotEmpty) {
      if (td.contains('none')) {
        nextUnderline = false;
        nextStrike = false;
      } else {
        if (td.contains('underline')) nextUnderline = true;
        if (td.contains('line-through')) nextStrike = true;
      }
    }

    // Font size scale (relative to parent `nextScale`, clamped to reasonable range)
    final fsize = decls['font-size']?.trim().toLowerCase();
    if (fsize != null && fsize.isNotEmpty) {
      nextScale = _resolveFontSizeScale(fsize, nextScale).clamp(0.55, 3.6);
    }

    // Background color on this element
    int? ownBg = _parseColorFromBackground(
      decls['background-color'] ?? decls['background'],
    );
    if (ownBg != null && ((ownBg >> 24) & 0xFF) < 12) {
      ownBg = null; // Ignore `transparent`
    }
    final effectiveHasBg = hasAncestorBackground || ownBg != null;

    // Foreground text color
    var nextFg = textColorArgb;
    final rawColor = decls['color'];
    if (rawColor != null) {
      final parsedFg = parseCssColor(rawColor);
      if (parsedFg != null) {
        // Keep dark black text only if sitting inside a colored box (e.g. black
        // text on an orange badge); otherwise let reader theme control default black!
        if (effectiveHasBg || !_isNearBlackBodyDefault(parsedFg)) {
          nextFg = parsedFg;
        } else {
          nextFg = null;
        }
      }
    }

    // Border & border-radius
    int? bColor;
    var bWidth = 0.0;
    final borderShorthand = decls['border'] ?? decls['border-left'];
    if (borderShorthand != null && !borderShorthand.contains('none')) {
      bWidth = _extractBorderWidthPx(borderShorthand);
      bColor = _extractColorToken(borderShorthand) ?? 0x66888888;
    }
    if (decls['border-color'] != null) {
      bColor = parseCssColor(decls['border-color']!) ?? bColor;
    }
    if (decls['border-width'] != null) {
      bWidth = _extractBorderWidthPx(decls['border-width']!);
    }

    var bRadius = 0.0;
    var circular = false;
    final rawRadius = decls['border-radius']?.trim().toLowerCase();
    if (rawRadius != null && rawRadius.isNotEmpty) {
      final firstToken = rawRadius.split(RegExp(r'[\s/]')).first;
      if (firstToken.endsWith('%')) {
        final pct = double.tryParse(firstToken.substring(0, firstToken.length - 1)) ?? 0;
        if (pct >= 45) {
          circular = true;
          bRadius = 999.0;
        } else {
          bRadius = (pct * 0.4).clamp(0.0, 48.0);
        }
      } else {
        final len = _parseLength(firstToken);
        bRadius = ((len.em ?? 0) * 16.0).clamp(0.0, 999.0);
        if (bRadius >= 80 && ownBg != null) circular = true;
      }
    }

    // Margins & Padding
    var mLeftEm = 0.0;
    var mRightEm = 0.0;
    var mLeftRatio = 0.0;
    var mRightRatio = 0.0;
    var autoHoriz = false;
    var autoLeft = false;

    void applyLeftMargin(String raw) {
      final v = raw.trim().toLowerCase();
      if (v == 'auto') {
        autoLeft = true;
        return;
      }
      final len = _parseLength(v);
      if (len.ratio != null) {
        mLeftRatio = len.ratio!.clamp(0.0, 0.7);
      } else if (len.em != null && len.em! > 0) {
        mLeftEm = len.em!.clamp(0.0, 24.0);
      }
    }

    void applyRightMargin(String raw) {
      final v = raw.trim().toLowerCase();
      if (v == 'auto') {
        if (autoLeft) autoHoriz = true;
        return;
      }
      final len = _parseLength(v);
      if (len.ratio != null) {
        mRightRatio = len.ratio!.clamp(0.0, 0.7);
      } else if (len.em != null && len.em! > 0) {
        mRightEm = len.em!.clamp(0.0, 24.0);
      }
    }

    final marginShort = decls['margin'];
    if (marginShort != null) {
      final parts =
          marginShort.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
      if (parts.length == 1) {
        applyLeftMargin(parts[0]);
        applyRightMargin(parts[0]);
      } else if (parts.length == 2 || parts.length == 3) {
        applyLeftMargin(parts[1]);
        applyRightMargin(parts[1]);
      } else if (parts.length >= 4) {
        applyRightMargin(parts[1]);
        applyLeftMargin(parts[3]);
      }
    }
    if (decls['margin-left'] != null) applyLeftMargin(decls['margin-left']!);
    if (decls['margin-right'] != null) applyRightMargin(decls['margin-right']!);
    if (decls['padding-left'] != null && ownBg == null && bWidth == 0) {
      applyLeftMargin(decls['padding-left']!);
    }

    var padEm = 0.0;
    final padShort = decls['padding'] ?? decls['padding-top'];
    if (padShort != null) {
      final first = padShort.trim().split(RegExp(r'\s+')).first;
      final len = _parseLength(first);
      padEm = (len.em ?? ((len.ratio ?? 0) * 16)).clamp(0.0, 4.0);
    }

    // Width / Height
    double? wEm;
    double? wRatio;
    final rawW = decls['width'] ?? decls['max-width'];
    if (rawW != null && rawW.toLowerCase() != 'auto') {
      final len = _parseLength(rawW);
      if (len.ratio != null) {
        wRatio = len.ratio!.clamp(0.05, 1.0);
      } else if (len.em != null && len.em! > 0) {
        wEm = len.em!.clamp(0.5, 48.0);
      }
    }

    double? hEm;
    final rawH = decls['height'] ?? decls['max-height'];
    if (rawH != null && rawH.toLowerCase() != 'auto') {
      final len = _parseLength(rawH);
      if (len.em != null && len.em! > 0) {
        hEm = len.em!.clamp(0.5, 40.0);
      }
    }

    final rawFloat = decls['float']?.trim().toLowerCase();
    final floatSide =
        (rawFloat == 'left' || rawFloat == 'right') ? rawFloat : null;

    if (autoHoriz && nextAlign == null && (wEm != null || wRatio != null)) {
      nextAlign = ReflowBlockAlign.center;
    } else if (autoLeft && !autoHoriz && nextAlign == null) {
      nextAlign = ReflowBlockAlign.right;
    }

    return EpubComputedStyle(
      displayHidden: false,
      displayInline: disp == 'inline',
      displayInlineBlock: disp == 'inline-block',
      floatSide: floatSide,
      isVerticalWriting: nextVertical,
      align: nextAlign,
      explicitZeroIndent: nextZeroIndent,
      bold: nextBold,
      italic: nextItalic,
      underline: nextUnderline,
      strikethrough: nextStrike,
      fontSizeScale: nextScale,
      textColorArgb: nextFg,
      hasAncestorBackground: effectiveHasBg,
      backgroundColorArgb: ownBg,
      borderColorArgb: bColor,
      borderWidth: bWidth,
      borderRadius: bRadius,
      isCircularBadge: circular,
      leftMarginEm: mLeftEm,
      rightMarginEm: mRightEm,
      leftMarginRatio: mLeftRatio,
      rightMarginRatio: mRightRatio,
      autoHorizontalMargin: autoHoriz,
      autoLeftMargin: autoLeft,
      widthEm: wEm,
      widthRatio: wRatio,
      heightEm: hEm,
      paddingEm: padEm,
    );
  }

  static double _resolveFontSizeScale(String raw, double parentScale) {
    switch (raw) {
      case 'xx-small':
        return 0.65;
      case 'x-small':
        return 0.75;
      case 'small':
        return 0.86;
      case 'medium':
      case 'normal':
        return 1.0;
      case 'large':
        return 1.2;
      case 'x-large':
        return 1.5;
      case 'xx-large':
        return 2.0;
      case 'xxx-large':
        return 2.6;
      case 'smaller':
        return parentScale * 0.85;
      case 'larger':
        return parentScale * 1.2;
    }
    if (raw.endsWith('rem')) {
      final v = double.tryParse(raw.substring(0, raw.length - 3));
      return v ?? parentScale;
    }
    if (raw.endsWith('em')) {
      final v = double.tryParse(raw.substring(0, raw.length - 2));
      return v != null ? parentScale * v : parentScale;
    }
    if (raw.endsWith('%')) {
      final v = double.tryParse(raw.substring(0, raw.length - 1));
      return v != null ? parentScale * (v / 100.0) : parentScale;
    }
    if (raw.endsWith('px')) {
      final v = double.tryParse(raw.substring(0, raw.length - 2));
      return v != null ? (v / 16.0) : parentScale;
    }
    if (raw.endsWith('pt')) {
      final v = double.tryParse(raw.substring(0, raw.length - 2));
      return v != null ? (v / 12.0) : parentScale;
    }
    return parentScale;
  }

  static ({double? em, double? ratio}) _parseLength(String raw) {
    final s = raw.trim().toLowerCase();
    if (s == '0' || s == '0px' || s == '0em' || s == '0%') {
      return (em: 0.0, ratio: null);
    }
    if (s.endsWith('%')) {
      final v = double.tryParse(s.substring(0, s.length - 1));
      return (em: null, ratio: v != null ? v / 100.0 : null);
    }
    if (s.endsWith('rem')) {
      return (em: double.tryParse(s.substring(0, s.length - 3)), ratio: null);
    }
    if (s.endsWith('em')) {
      return (em: double.tryParse(s.substring(0, s.length - 2)), ratio: null);
    }
    if (s.endsWith('px')) {
      final v = double.tryParse(s.substring(0, s.length - 2));
      return (em: v != null ? v / 16.0 : null, ratio: null);
    }
    if (s.endsWith('pt')) {
      final v = double.tryParse(s.substring(0, s.length - 2));
      return (em: v != null ? v / 12.0 : null, ratio: null);
    }
    return (em: null, ratio: null);
  }

  static double _extractBorderWidthPx(String raw) {
    for (final tok in raw.toLowerCase().split(RegExp(r'\s+'))) {
      if (tok == 'thin') return 1.0;
      if (tok == 'medium') return 2.0;
      if (tok == 'thick') return 3.0;
      if (tok.endsWith('px')) {
        final v = double.tryParse(tok.substring(0, tok.length - 2));
        if (v != null) return v.clamp(0.0, 8.0);
      }
      if (tok.endsWith('pt') || tok.endsWith('em')) {
        final v = double.tryParse(tok.substring(0, tok.length - 2));
        if (v != null) return (v * 1.33).clamp(0.0, 8.0);
      }
    }
    return 1.0;
  }

  static int? _parseColorFromBackground(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.toLowerCase().contains('url(')) return null;
    return _extractColorToken(raw);
  }

  static int? _extractColorToken(String raw) {
    final rgbMatch = RegExp(r'rgba?\([^)]+\)', caseSensitive: false).firstMatch(raw);
    if (rgbMatch != null) return parseCssColor(rgbMatch.group(0)!);
    for (final tok in raw.split(RegExp(r'\s+'))) {
      final c = parseCssColor(tok);
      if (c != null) return c;
    }
    return null;
  }

  static bool _isNearBlackBodyDefault(int argb) {
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    // Pure black / near-black (`#000` .. `#2b2b2b`) with negligible saturation
    return maxC <= 46 && (maxC - minC) <= 18;
  }

  static int? parseCssColor(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty || s == 'inherit' || s == 'initial' || s == 'currentcolor') {
      return null;
    }
    if (s == 'transparent') return 0x00000000;

    final named = _namedColors[s];
    if (named != null) return named;

    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 3) {
        final r = int.tryParse('${hex[0]}${hex[0]}', radix: 16);
        final g = int.tryParse('${hex[1]}${hex[1]}', radix: 16);
        final b = int.tryParse('${hex[2]}${hex[2]}', radix: 16);
        if (r != null && g != null && b != null) {
          return 0xFF000000 | (r << 16) | (g << 8) | b;
        }
      } else if (hex.length == 6) {
        final v = int.tryParse(hex, radix: 16);
        if (v != null) return 0xFF000000 | v;
      } else if (hex.length == 8) {
        final rgba = int.tryParse(hex, radix: 16);
        if (rgba != null) {
          final rrggbb = (rgba >> 8) & 0xFFFFFF;
          final aa = rgba & 0xFF;
          return (aa << 24) | rrggbb;
        }
      }
      return null;
    }

    if (s.startsWith('rgb')) {
      final open = s.indexOf('(');
      final close = s.lastIndexOf(')');
      if (open > 0 && close > open) {
        final parts = s
            .substring(open + 1, close)
            .split(RegExp(r'[,/\s]+'))
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.length >= 3) {
          int? chan(String p) {
            if (p.endsWith('%')) {
              final pct = double.tryParse(p.substring(0, p.length - 1));
              return pct != null ? ((pct * 2.55).round().clamp(0, 255)) : null;
            }
            final v = double.tryParse(p);
            return v?.round().clamp(0, 255);
          }

          final r = chan(parts[0]);
          final g = chan(parts[1]);
          final b = chan(parts[2]);
          var a = 255;
          if (parts.length >= 4) {
            final ap = parts[3];
            if (ap.endsWith('%')) {
              final pct = double.tryParse(ap.substring(0, ap.length - 1));
              if (pct != null) a = (pct * 2.55).round().clamp(0, 255);
            } else {
              final av = double.tryParse(ap);
              if (av != null) {
                a = (av <= 1.0 ? (av * 255).round() : av.round()).clamp(0, 255);
              }
            }
          }
          if (r != null && g != null && b != null) {
            return (a << 24) | (r << 16) | (g << 8) | b;
          }
        }
      }
    }
    return null;
  }

  static const Map<String, int> _namedColors = {
    'black': 0xFF000000,
    'white': 0xFFFFFFFF,
    'red': 0xFFE53935,
    'darkred': 0xFF8B0000,
    'crimson': 0xFFDC143C,
    'firebrick': 0xFFB22222,
    'pink': 0xFFFF80AB,
    'deeppink': 0xFFFF1493,
    'hotpink': 0xFFFF69B4,
    'magenta': 0xFFFF00FF,
    'fuchsia': 0xFFFF00FF,
    'orange': 0xFFFF8C00,
    'darkorange': 0xFFFF6D00,
    'orangered': 0xFFFF4500,
    'coral': 0xFFFF7F50,
    'tomato': 0xFFFF6347,
    'gold': 0xFFD4AF37,
    'yellow': 0xFFFBC02D,
    'green': 0xFF2E7D32,
    'darkgreen': 0xFF1B5E20,
    'teal': 0xFF008080,
    'cyan': 0xFF00ACC1,
    'blue': 0xFF1E88E5,
    'darkblue': 0xFF0D47A1,
    'navy': 0xFF001F5B,
    'royalblue': 0xFF4169E1,
    'dodgerblue': 0xFF1E90FF,
    'steelblue': 0xFF4682B4,
    'purple': 0xFF7B1FA2,
    'indigo': 0xFF4B0082,
    'violet': 0xFF8E24AA,
    'brown': 0xFF6D4C41,
    'maroon': 0xFF800000,
    'sienna': 0xFFA0522D,
    'gray': 0xFF757575,
    'grey': 0xFF757575,
    'darkgray': 0xFF616161,
    'darkgrey': 0xFF616161,
    'dimgray': 0xFF696969,
    'silver': 0xFF9E9E9E,
    'lightgray': 0xFFD6D6D6,
    'lightgrey': 0xFFD6D6D6,
  };
}
