import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show Padding, SizedBox, Widget, WidgetSpan;

import '../../domain/entities/reflow_book.dart';

/// Shared typography & CSS box specification used identically by both
/// `ReflowPaginator` (`TextPainter` measurement) and `ReflowPageView`
/// (`RichText` + box/table rendering).
class ReflowTypography {
  const ReflowTypography({
    required this.baseStyle,
    required this.quoteColor,
    required this.fontSize,
    required this.lineHeight,
    this.letterSpacing = 0.0,
    this.paragraphSpacing = 14.0,
    this.maxColumnWidthOverride,
    this.locale,
    this.highlightQuery,
    this.highlightBgColor,
    this.savedHighlights = const [],
    this.savedHighlightBgColor,
    this.speechHighlightBgColor,
  });

  final TextStyle baseStyle;
  final Color quoteColor;
  final double fontSize;
  final double lineHeight;
  final double letterSpacing;
  final double paragraphSpacing;
  final double? maxColumnWidthOverride;
  final Locale? locale;

  /// Optional active search keyword to highlight in rendered prose without
  /// altering glyph widths, line breaks, or justification metrics.
  final String? highlightQuery;
  final Color? highlightBgColor;

  /// Optional user-highlighted passages persisted via bookmarks.
  final List<String> savedHighlights;
  final Color? savedHighlightBgColor;

  /// Optional distinct background tint for the actively spoken TTS sentence.
  final Color? speechHighlightBgColor;

  static const List<double> _headingScale = [
    1.0,
    1.48,
    1.34,
    1.22,
    1.12,
    1.05,
    1.0,
  ];

  /// Comfortable maximum prose column width (~42 full-width characters, or user override).
  double get maxScrollColumnWidth =>
      (maxColumnWidthOverride ?? (fontSize * 42)).clamp(480.0, 1200.0);

  ReflowBoxStyle? boxStyleOf(ReflowBlock block) => switch (block) {
        ReflowHeadingBlock(:final boxStyle) => boxStyle,
        ReflowParagraphBlock(:final boxStyle) => boxStyle,
        _ => null,
      };

  double fontSizeOf(ReflowBlock block) => switch (block) {
        ReflowHeadingBlock(:final level) =>
          fontSize * _headingScale[level.clamp(1, 6)],
        ReflowParagraphBlock(isPreformatted: true) => fontSize * 0.9,
        _ => fontSize,
      };

  /// Exact integer-pixel height of one standard visual line of [block].
  double lineExtentOf(ReflowBlock block) =>
      (fontSizeOf(block) * lineHeight).roundToDouble().clamp(14.0, 240.0);

  /// Exact integer-pixel height of one visual line of body prose.
  double get bodyLineExtent =>
      (fontSize * lineHeight).roundToDouble().clamp(14.0, 240.0);

  /// True when [block] contains scaled display text (`font-size > 1.08em`) or
  /// inline images whose natural height exceeds the fixed body strut.
  bool hasVariableLineHeight(ReflowBlock block) {
    final runs = _runsOf(block);
    for (final r in runs) {
      if (r.isInlineImage || (r.effectiveScale - 1.0).abs() > 0.08) {
        return true;
      }
    }
    return false;
  }

  /// Left inset from the column edge (used for blockquotes + CSS `margin-left`).
  double insetOf(ReflowBlock block, [double columnWidth = 600.0]) {
    var left = switch (block) {
      ReflowParagraphBlock(isQuote: true) => fontSize * 1.4,
      _ => 0.0,
    };
    final box = boxStyleOf(block);
    if (box != null) {
      left += box.leftMarginEm * fontSize + box.leftMarginRatio * columnWidth;
    }
    return left.clamp(0.0, math.max(0.0, columnWidth * 0.65));
  }

  double rightInsetOf(ReflowBlock block, [double columnWidth = 600.0]) {
    final box = boxStyleOf(block);
    if (box == null) return 0.0;
    final right =
        box.rightMarginEm * fontSize + box.rightMarginRatio * columnWidth;
    return right.clamp(0.0, math.max(0.0, columnWidth * 0.65));
  }

  /// Resolves explicit constrained width of a styled box (if CSS specified `width`).
  double? constrainedBoxWidth(ReflowBlock block, double availableWidth) {
    final box = boxStyleOf(block);
    if (box == null) return null;
    if (box.widthEm != null) {
      return (box.widthEm! * fontSize).clamp(48.0, availableWidth);
    }
    if (box.widthRatio != null) {
      return (box.widthRatio! * availableWidth).clamp(48.0, availableWidth);
    }
    if (box.isCircularBadge) {
      return (fontSize * 6.2).clamp(84.0, math.min(220.0, availableWidth));
    }
    return null;
  }

  EdgeInsets boxInnerPadding(ReflowBlock block) {
    final box = boxStyleOf(block);
    if (box == null || !box.hasVisualBox) return EdgeInsets.zero;
    if (box.isCircularBadge) {
      final pad = math.max(fontSize * 0.75, box.paddingEm * fontSize);
      return EdgeInsets.all(pad);
    }
    final vPad =
        box.paddingEm > 0 ? box.paddingEm * fontSize : fontSize * 0.55;
    final hPad =
        box.paddingEm > 0 ? box.paddingEm * fontSize : fontSize * 0.85;
    return EdgeInsets.symmetric(horizontal: hPad, vertical: vPad);
  }

  /// First-line 2-em indent for standard body paragraphs (suppressed when CSS
  /// sets `text-indent: 0`, inside centered/right/left blocks, badges, or tables).
  double indentOf(ReflowBlock block) {
    final box = boxStyleOf(block);
    if (box != null && box.noFirstLineIndent) return 0.0;
    return switch (block) {
      ReflowParagraphBlock(
        isQuote: false,
        isPreformatted: false,
        isCentered: false,
      ) =>
        fontSize * 2.0,
      _ => 0.0,
    };
  }

  /// Vertical gap above [block] when preceded by another item on the same page.
  double spaceBefore(ReflowBlock block) => switch (block) {
        ReflowHeadingBlock() => (fontSize * 1.15).roundToDouble(),
        _ => paragraphSpacing,
      };

  TextAlign alignOf(ReflowBlock block) {
    final boxAlign = boxStyleOf(block)?.align;
    if (boxAlign != null) {
      return switch (boxAlign) {
        ReflowBlockAlign.center => TextAlign.center,
        ReflowBlockAlign.right => TextAlign.right,
        ReflowBlockAlign.left => TextAlign.start,
        ReflowBlockAlign.justify => TextAlign.justify,
      };
    }
    return switch (block) {
      ReflowHeadingBlock(isCentered: true) => TextAlign.center,
      ReflowParagraphBlock(isCentered: true) => TextAlign.center,
      ReflowParagraphBlock(isPreformatted: true) => TextAlign.start,
      ReflowParagraphBlock() => TextAlign.justify,
      _ => TextAlign.start,
    };
  }

  StrutStyle strutOf(ReflowBlock block) {
    final size = fontSizeOf(block);
    final extent = lineExtentOf(block);
    final isCode = block is ReflowParagraphBlock && block.isPreformatted;
    final variable = hasVariableLineHeight(block);
    return StrutStyle(
      fontFamily: isCode ? 'Consolas' : baseStyle.fontFamily,
      fontFamilyFallback: isCode
          ? const ['Courier New', 'monospace']
          : baseStyle.fontFamilyFallback,
      fontSize: size,
      height: extent / size,
      leadingDistribution: TextLeadingDistribution.even,
      forceStrutHeight: !variable,
    );
  }

  TextStyle styleOf(ReflowBlock block) {
    final size = fontSizeOf(block);
    final extent = lineExtentOf(block);
    final spacing = letterSpacing == 0.0 ? null : letterSpacing;
    final box = boxStyleOf(block);
    // Ensure high contrast on light/bright author-colored badges even when the
    // reader is in Dark Mode and the EPUB left `color` unspecified!
    Color? autoBoxFg;
    if (box?.backgroundColorArgb != null) {
      final bg = box!.backgroundColorArgb!;
      final r = (bg >> 16) & 0xFF;
      final g = (bg >> 8) & 0xFF;
      final b = bg & 0xFF;
      final luma = 0.299 * r + 0.587 * g + 0.114 * b;
      if (luma > 135) {
        autoBoxFg = const Color(0xFF1A1A1A);
      } else {
        autoBoxFg = const Color(0xFFFDFDFD);
      }
    }

    final base = autoBoxFg != null
        ? baseStyle.copyWith(color: autoBoxFg)
        : baseStyle;

    return switch (block) {
      ReflowHeadingBlock() => base.copyWith(
          fontSize: size,
          height: extent / size,
          letterSpacing: spacing,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w700,
          locale: locale,
        ),
      ReflowParagraphBlock(isPreformatted: true) => base.copyWith(
          fontFamily: 'Consolas',
          fontFamilyFallback: const ['Courier New', 'monospace'],
          fontSize: size,
          height: extent / size,
          leadingDistribution: TextLeadingDistribution.even,
          locale: locale,
        ),
      ReflowParagraphBlock(isQuote: true) => base.copyWith(
          fontSize: size,
          height: extent / size,
          letterSpacing: spacing,
          leadingDistribution: TextLeadingDistribution.even,
          fontStyle: FontStyle.italic,
          color: autoBoxFg ?? quoteColor,
          locale: locale,
        ),
      _ => base.copyWith(
          fontSize: size,
          height: extent / size,
          letterSpacing: spacing,
          leadingDistribution: TextLeadingDistribution.even,
          locale: locale,
        ),
    };
  }

  String rawTextOf(ReflowBlock block) => switch (block) {
        ReflowHeadingBlock(:final text) => text,
        ReflowParagraphBlock(:final text) => text,
        _ => '',
      };

  List<ReflowTextRun> _runsOf(ReflowBlock block) => switch (block) {
        ReflowHeadingBlock(:final effectiveRuns) => effectiveRuns,
        ReflowParagraphBlock(:final effectiveRuns) => effectiveRuns,
        _ => const [],
      };

  /// Computes the display pixel size of an inline `<img>` run so `TextPainter`
  /// placeholder dimensions and `RichText` `WidgetSpan` match 1:1.
  Size inlineImageSize(
    ReflowTextRun run,
    Map<String, Size> imageSizes,
    double maxWidth,
  ) {
    final natural =
        run.inlineImagePath != null ? imageSizes[run.inlineImagePath!] : null;
    final aspect = (natural != null && natural.height > 0 && natural.width > 0)
        ? (natural.width / natural.height)
        : 0.85;

    double h;
    double w;
    if (run.inlineImageHeightEm != null) {
      h = run.inlineImageHeightEm! * fontSize;
      w = run.inlineImageWidthEm != null
          ? run.inlineImageWidthEm! * fontSize
          : h * aspect;
    } else if (run.inlineImageWidthEm != null) {
      w = run.inlineImageWidthEm! * fontSize;
      h = w / aspect;
    } else if (natural != null && natural.height > 0) {
      // Scale chibi / character icons naturally around ~3.4em height
      final targetH = (fontSize * 3.4).clamp(28.0, 112.0);
      h = math.min(natural.height, targetH);
      w = h * aspect;
    } else {
      h = (fontSize * 3.2).clamp(28.0, 96.0);
      w = h * aspect;
    }

    final safeMaxW = math.max(36.0, maxWidth * 0.55);
    if (w > safeMaxW) {
      final s = safeMaxW / w;
      w *= s;
      h *= s;
    }
    return Size(
      w.roundToDouble().clamp(12.0, safeMaxW),
      h.roundToDouble().clamp(12.0, 220.0),
    );
  }

  /// Character length in the coordinate space of [spanOf] (where the inline
  /// first-line indent placeholder occupies offset `0` and each inline image
  /// occupies 1 `\uFFFC` code unit).
  int displayLength(ReflowBlock block) {
    final runs = _runsOf(block);
    var sum = indentOf(block) > 0 ? 1 : 0;
    for (final r in runs) {
      sum += r.isInlineImage ? 1 : r.text.length;
    }
    return sum;
  }

  /// Cached indent spacer widgets keyed by `round(width * 100)` so identical
  /// paragraphs return `RenderComparison.identical` in `WidgetSpan.compareTo`
  /// instead of triggering `RenderParagraph` selection-fragment disposal.
  static final Map<int, SizedBox> _indentSpacerCache = <int, SizedBox>{};

  static SizedBox _indentSpacer(double width) {
    final key = (width * 100).round();
    return _indentSpacerCache.putIfAbsent(
      key,
      () => SizedBox(width: width, height: 1),
    );
  }

  /// Builds the [TextSpan] measured by `TextPainter` and drawn by `RichText`.
  ///
  /// [blockHighlightRanges] provides exact `(start, end)` character intervals
  /// in the block's concatenated text (excluding indent/inline-image
  /// placeholders), supporting highlights that span styled runs without
  /// falsely lighting up identical characters elsewhere in the book.
  TextSpan spanOf(
    ReflowBlock block, {
    Map<String, Size> imageSizes = const {},
    double maxColumnWidth = 600.0,
    Widget Function(ReflowTextRun run, Size size)? inlineImageBuilder,
    List<({int start, int end})> blockHighlightRanges = const [],
    ({int start, int end})? speechHighlightRange,
  }) {
    final indent = indentOf(block);
    final baseBlockSize = fontSizeOf(block);
    final runs = _runsOf(block);
    final query = highlightQuery?.trim();
    final lowerQuery =
        (query != null && query.isNotEmpty) ? query.toLowerCase() : null;
    final searchBgColor = highlightBgColor;

    final children = <InlineSpan>[
      if (indent > 0)
        WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: _indentSpacer(indent),
        ),
    ];

    // Precompute block-level per-character background map across all text runs
    // so both exact range highlights AND search/legacy snippet highlights work
    // seamlessly even across inline bold/italic/color run boundaries.
    final fullTextBuf = StringBuffer();
    for (final run in runs) {
      if (!run.isInlineImage) fullTextBuf.write(run.text);
    }
    final fullBlockText = fullTextBuf.toString();
    final hasAnyBgDecor = fullBlockText.isNotEmpty &&
        ((savedHighlightBgColor != null &&
                (blockHighlightRanges.isNotEmpty ||
                    savedHighlights.isNotEmpty)) ||
            (lowerQuery != null && searchBgColor != null) ||
            (speechHighlightBgColor != null && speechHighlightRange != null));

    List<Color?>? blockBgPerChar;
    var anyBlockHighlight = false;
    if (hasAnyBgDecor) {
      blockBgPerChar = List<Color?>.filled(fullBlockText.length, null);
      if (savedHighlightBgColor != null) {
        for (final r in blockHighlightRanges) {
          final s = r.start.clamp(0, fullBlockText.length);
          final e = r.end.clamp(0, fullBlockText.length);
          if (e > s) {
            anyBlockHighlight = true;
            for (var c = s; c < e; c++) {
              blockBgPerChar[c] = savedHighlightBgColor;
            }
          }
        }
        if (savedHighlights.isNotEmpty) {
          final lowerFull = fullBlockText.toLowerCase();
          for (final rawTerm in savedHighlights) {
            final term = rawTerm.trim().toLowerCase();
            if (term.isEmpty) continue;
            var pos = 0;
            while (pos < lowerFull.length) {
              final hit = lowerFull.indexOf(term, pos);
              if (hit < 0) break;
              anyBlockHighlight = true;
              final end = math.min(fullBlockText.length, hit + term.length);
              for (var c = hit; c < end; c++) {
                blockBgPerChar[c] = savedHighlightBgColor;
              }
              pos = end;
            }
          }
        }
      }
      if (lowerQuery != null && searchBgColor != null) {
        final lowerFull = fullBlockText.toLowerCase();
        var pos = 0;
        while (pos < lowerFull.length) {
          final hit = lowerFull.indexOf(lowerQuery, pos);
          if (hit < 0) break;
          anyBlockHighlight = true;
          final end = math.min(fullBlockText.length, hit + lowerQuery.length);
          for (var c = hit; c < end; c++) {
            blockBgPerChar[c] = searchBgColor;
          }
          pos = end;
        }
      }
      if (speechHighlightBgColor != null && speechHighlightRange != null) {
        final s = speechHighlightRange.start.clamp(0, fullBlockText.length);
        final e = speechHighlightRange.end.clamp(0, fullBlockText.length);
        if (e > s) {
          anyBlockHighlight = true;
          for (var c = s; c < e; c++) {
            blockBgPerChar[c] = speechHighlightBgColor;
          }
        }
      }
    }

    var blockCharCursor = 0;
    for (final run in runs) {
      if (run.isInlineImage) {
        final sz = inlineImageSize(run, imageSizes, maxColumnWidth);
        children.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                width: sz.width,
                height: sz.height,
                child: inlineImageBuilder != null
                    ? inlineImageBuilder(run, sz)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        );
        continue;
      }

      final scale = run.effectiveScale;
      final decorations = <TextDecoration>[
        if (run.underline) TextDecoration.underline,
        if (run.strikethrough) TextDecoration.lineThrough,
      ];
      final hasCustomStyle = run.bold ||
          run.italic ||
          (scale - 1.0).abs() > 0.01 ||
          decorations.isNotEmpty ||
          run.textColorArgb != null ||
          run.bgColorArgb != null;

      final TextStyle? runStyle = hasCustomStyle
          ? TextStyle(
              fontWeight: run.bold ? FontWeight.w700 : null,
              fontStyle: run.italic ? FontStyle.italic : null,
              fontSize:
                  (scale - 1.0).abs() > 0.01 ? baseBlockSize * scale : null,
              height: scale > 1.15 ? 1.18 : null,
              decoration: decorations.isEmpty
                  ? null
                  : TextDecoration.combine(decorations),
              color:
                  run.textColorArgb != null ? Color(run.textColorArgb!) : null,
              backgroundColor:
                  run.bgColorArgb != null ? Color(run.bgColorArgb!) : null,
            )
          : null;

      final text = run.text;
      final runStart = blockCharCursor;
      blockCharCursor += text.length;

      if (!anyBlockHighlight || blockBgPerChar == null || text.isEmpty) {
        children.add(TextSpan(text: text, style: runStyle));
        continue;
      }

      var hasHitInRun = false;
      for (var i = 0; i < text.length; i++) {
        if (blockBgPerChar[runStart + i] != null) {
          hasHitInRun = true;
          break;
        }
      }
      if (!hasHitInRun) {
        children.add(TextSpan(text: text, style: runStyle));
        continue;
      }

      var segStart = 0;
      while (segStart < text.length) {
        final segColor = blockBgPerChar[runStart + segStart];
        var segEnd = segStart + 1;
        while (segEnd < text.length &&
            blockBgPerChar[runStart + segEnd] == segColor) {
          segEnd++;
        }
        children.add(
          TextSpan(
            text: text.substring(segStart, segEnd),
            style: segColor == null
                ? runStyle
                : (runStyle ?? const TextStyle()).copyWith(
                    backgroundColor: segColor,
                  ),
          ),
        );
        segStart = segEnd;
      }
    }

    return TextSpan(style: styleOf(block), children: children);
  }

  List<PlaceholderDimensions> placeholdersOf(
    ReflowBlock block, {
    Map<String, Size> imageSizes = const {},
    double maxColumnWidth = 600.0,
  }) {
    final dims = <PlaceholderDimensions>[];
    final indent = indentOf(block);
    if (indent > 0) {
      dims.add(
        PlaceholderDimensions(
          size: Size(indent, 1),
          alignment: PlaceholderAlignment.bottom,
        ),
      );
    }
    for (final run in _runsOf(block)) {
      if (run.isInlineImage) {
        final sz = inlineImageSize(run, imageSizes, maxColumnWidth);
        dims.add(
          PlaceholderDimensions(
            size: Size(sz.width + 8, sz.height),
            alignment: PlaceholderAlignment.middle,
          ),
        );
      }
    }
    return dims;
  }

  @override
  bool operator ==(Object other) =>
      other is ReflowTypography &&
      other.baseStyle == baseStyle &&
      other.quoteColor == quoteColor &&
      other.fontSize == fontSize &&
      other.lineHeight == lineHeight &&
      other.letterSpacing == letterSpacing &&
      other.paragraphSpacing == paragraphSpacing &&
      other.maxColumnWidthOverride == maxColumnWidthOverride &&
      other.locale == locale &&
      other.highlightQuery == highlightQuery &&
      other.highlightBgColor == highlightBgColor &&
      other.savedHighlightBgColor == savedHighlightBgColor &&
      other.speechHighlightBgColor == speechHighlightBgColor &&
      listEquals(other.savedHighlights, savedHighlights);

  @override
  int get hashCode => Object.hash(
        baseStyle,
        quoteColor,
        fontSize,
        lineHeight,
        letterSpacing,
        paragraphSpacing,
        maxColumnWidthOverride,
        locale,
        highlightQuery,
        highlightBgColor,
        savedHighlightBgColor,
        speechHighlightBgColor,
        Object.hashAll(savedHighlights),
      );
}
