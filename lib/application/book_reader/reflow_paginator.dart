import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../domain/entities/reflow_book.dart';
import 'reflow_typography.dart';

/// Character range `[start, end)` inside a single reflowable block's raw text
/// (excluding synthetic indent/image placeholders).
class ReflowHighlightRange {
  const ReflowHighlightRange({
    required this.chapterIndex,
    required this.blockIndex,
    required this.start,
    required this.end,
  });

  final int chapterIndex;
  final int blockIndex;
  final int start;
  final int end;

  bool get isValid => end > start && start >= 0;

  bool overlapsOrTouches(ReflowHighlightRange other) =>
      chapterIndex == other.chapterIndex &&
      blockIndex == other.blockIndex &&
      start <= other.end &&
      other.start <= end;

  bool strictlyOverlaps(ReflowHighlightRange other) =>
      chapterIndex == other.chapterIndex &&
      blockIndex == other.blockIndex &&
      start < other.end &&
      other.start < end;

  List<int> toJsonList() => [chapterIndex, blockIndex, start, end];

  static ReflowHighlightRange? fromJsonDynamic(dynamic raw) {
    if (raw is! List || raw.length < 4) return null;
    final ch = (raw[0] as num?)?.toInt();
    final blk = (raw[1] as num?)?.toInt();
    final s = (raw[2] as num?)?.toInt();
    final e = (raw[3] as num?)?.toInt();
    if (ch == null || blk == null || s == null || e == null || e <= s || s < 0) {
      return null;
    }
    return ReflowHighlightRange(
      chapterIndex: ch,
      blockIndex: blk,
      start: s,
      end: e,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReflowHighlightRange &&
      other.chapterIndex == chapterIndex &&
      other.blockIndex == blockIndex &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(chapterIndex, blockIndex, start, end);
}

/// Normalizes and merges overlapping or adjacent highlight ranges into minimal
/// sorted disjoint intervals.
List<ReflowHighlightRange> mergeHighlightRanges(
  Iterable<ReflowHighlightRange> ranges,
) {
  final valid = ranges.where((r) => r.isValid).toList()
    ..sort((a, b) {
      final c = a.chapterIndex.compareTo(b.chapterIndex);
      if (c != 0) return c;
      final blk = a.blockIndex.compareTo(b.blockIndex);
      if (blk != 0) return blk;
      final s = a.start.compareTo(b.start);
      return s != 0 ? s : a.end.compareTo(b.end);
    });
  if (valid.isEmpty) return const [];
  final out = <ReflowHighlightRange>[valid.first];
  for (var i = 1; i < valid.length; i++) {
    final cur = valid[i];
    final prev = out.last;
    if (prev.overlapsOrTouches(cur)) {
      out[out.length - 1] = ReflowHighlightRange(
        chapterIndex: prev.chapterIndex,
        blockIndex: prev.blockIndex,
        start: math.min(prev.start, cur.start),
        end: math.max(prev.end, cur.end),
      );
    } else {
      out.add(cur);
    }
  }
  return out;
}

/// Subtracts [cutouts] from [base], returning any remaining disjoint intervals.
List<ReflowHighlightRange> subtractHighlightRanges(
  Iterable<ReflowHighlightRange> base,
  Iterable<ReflowHighlightRange> cutouts,
) {
  var current = mergeHighlightRanges(base);
  final cuts = mergeHighlightRanges(cutouts);
  if (current.isEmpty || cuts.isEmpty) return current;

  for (final cut in cuts) {
    final next = <ReflowHighlightRange>[];
    for (final seg in current) {
      if (!seg.strictlyOverlaps(cut)) {
        next.add(seg);
        continue;
      }
      if (seg.start < cut.start) {
        next.add(
          ReflowHighlightRange(
            chapterIndex: seg.chapterIndex,
            blockIndex: seg.blockIndex,
            start: seg.start,
            end: cut.start,
          ),
        );
      }
      if (cut.end < seg.end) {
        next.add(
          ReflowHighlightRange(
            chapterIndex: seg.chapterIndex,
            blockIndex: seg.blockIndex,
            start: cut.end,
            end: seg.end,
          ),
        );
      }
    }
    current = next;
  }
  return current;
}

/// Returns true iff every character in [query] is covered by [coveredBy].
bool areHighlightRangesCovered(
  Iterable<ReflowHighlightRange> query,
  Iterable<ReflowHighlightRange> coveredBy,
) {
  final normalizedQuery = mergeHighlightRanges(query);
  if (normalizedQuery.isEmpty) return false;
  return subtractHighlightRanges(normalizedQuery, coveredBy).isEmpty;
}

/// Layout-independent bookmark / reading-progress anchor inside a reflowable
/// book (`EPUB` or `TXT`), plus optional cumulative reading seconds.
class ReflowBookLocator {
  const ReflowBookLocator({
    required this.chapterIndex,
    this.blockIndex = 0,
    this.charOffset = 0,
    this.legacySubPage,
    this.readSeconds = 0,
    this.isHighlight = false,
    this.highlightRanges = const [],
  });

  final int chapterIndex;
  final int blockIndex;
  final int charOffset;

  /// Legacy v1 sub-page index retained for backward compatibility with older
  /// `reading_progress` / `bookmarks` rows.
  final int? legacySubPage;

  /// Cumulative reading time on this book in seconds.
  final int readSeconds;

  /// Whether this bookmark entry also highlights its [excerpt] passage in prose.
  final bool isHighlight;

  /// Exact `(chapterIndex, blockIndex, start, end)` ranges for highlight entries.
  /// Empty for legacy excerpt-only highlights or normal page bookmarks.
  final List<ReflowHighlightRange> highlightRanges;

  String toJsonString({int? currentSubPage, int? readSecondsOverride}) =>
      jsonEncode({
        'chapterIndex': chapterIndex,
        'block': blockIndex,
        'offset': charOffset,
        'subPage': ?currentSubPage,
        'readSeconds': readSecondsOverride ?? readSeconds,
        if (isHighlight) 'isHighlight': true,
        if (highlightRanges.isNotEmpty)
          'hr': [for (final r in highlightRanges) r.toJsonList()],
      });

  static ReflowBookLocator fromSaved({
    String? locatorJson,
    required int fallbackChapter,
  }) {
    if (locatorJson == null || locatorJson.isEmpty) {
      return ReflowBookLocator(chapterIndex: fallbackChapter);
    }
    try {
      final map = jsonDecode(locatorJson) as Map<String, dynamic>;
      final chapter = (map['chapterIndex'] as num?)?.toInt() ?? fallbackChapter;
      final secs =
          ((map['readSeconds'] as num?)?.toInt() ?? 0).clamp(0, 99999999);
      final isHl = map['isHighlight'] == true;
      final rawRanges = map['hr'];
      final parsedRanges = <ReflowHighlightRange>[
        if (rawRanges is List)
          for (final item in rawRanges)
            ?ReflowHighlightRange.fromJsonDynamic(item),
      ];
      if (map.containsKey('block')) {
        return ReflowBookLocator(
          chapterIndex: chapter,
          blockIndex: ((map['block'] as num?)?.toInt() ?? 0).clamp(0, 9999999),
          charOffset: ((map['offset'] as num?)?.toInt() ?? 0).clamp(0, 9999999),
          legacySubPage: (map['subPage'] as num?)?.toInt(),
          readSeconds: secs,
          isHighlight: isHl,
          highlightRanges: parsedRanges,
        );
      }
      return ReflowBookLocator(
        chapterIndex: chapter,
        legacySubPage: (map['subPage'] as num?)?.toInt(),
        readSeconds: secs,
        isHighlight: isHl,
        highlightRanges: parsedRanges,
      );
    } catch (_) {
      return ReflowBookLocator(chapterIndex: fallbackChapter);
    }
  }
}

/// Measured vertical slice for one visual line inside a text/heading block.
class MeasuredTextLine {
  const MeasuredTextLine({
    required this.top,
    required this.height,
    required this.startOffset,
  });

  final double top;
  final double height;
  final int startOffset;

  double get bottom => top + height;
}

/// One positioned visual item inside a paginated column: a window of lines
/// from a text/heading block, a decorated badge/box, a multi-column table,
/// a fitted illustration, or a scene-break rule.
class ReflowPageItem {
  const ReflowPageItem({
    required this.blockIndex,
    required this.top,
    required this.height,
    this.firstLine = 0,
    this.clipTop = 0.0,
    this.startOffset = 0,
    this.isWholeBox = false,
  });

  /// Index into `ReflowChapterContent.blocks`.
  final int blockIndex;

  /// Vertical offset from the top of the column.
  final double top;
  final double height;

  /// For text/heading blocks: 0-based line index of the first visible line.
  final int firstLine;

  /// Exact vertical pixel offset inside the laid-out paragraph to clip from.
  final double clipTop;

  /// For text/heading blocks: character offset of [firstLine]'s first glyph
  /// inside `ReflowTypography.spanOf(block)`.
  final int startOffset;

  /// True when the block renders as a whole decorated container (e.g. circular
  /// colored badge or bordered callout box) rather than a clipped line window.
  final bool isWholeBox;
}

/// One laid-out column page produced by [ReflowPaginator].
class ReflowPage {
  const ReflowPage(this.items);

  final List<ReflowPageItem> items;

  int get firstBlock => items.isEmpty ? 0 : items.first.blockIndex;
  int get firstOffset => items.isEmpty ? 0 : items.first.startOffset;
}

/// Vertical metric of a single block in Continuous Scroll mode so scroll pixel
/// offsets map bi-directionally to `(blockIndex, charOffset)`.
class ScrollBlockMetric {
  const ScrollBlockMetric({
    required this.blockIndex,
    required this.top,
    required this.height,
    this.lineStarts = const [0],
    this.lineExtent = 24.0,
  });

  final int blockIndex;
  final double top;
  final double height;
  final List<int> lineStarts;
  final double lineExtent;
}

/// Pure Flutter `TextPainter` line-window paginator & scroll-offset mapper
/// (zero `fluent_ui`, `material`, or `dart:io` imports).
class ReflowPaginator {
  const ReflowPaginator._();

  /// Returns the index of the page containing `(blockIndex, charOffset)`.
  static int pageIndexForLocator(
    List<ReflowPage> pages,
    int blockIndex,
    int charOffset,
  ) {
    var result = 0;
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      if (page.items.isEmpty) continue;
      if (page.firstBlock < blockIndex ||
          (page.firstBlock == blockIndex && page.firstOffset <= charOffset)) {
        result = i;
      } else {
        break;
      }
    }
    return result;
  }

  /// Measures every visual line's exact vertical bounds & character start
  /// offset in [block] when laid out in a column of [columnWidth].
  static List<MeasuredTextLine> measureLines(
    ReflowBlock block,
    ReflowTypography type,
    double columnWidth, {
    Map<String, Size> imageSizes = const {},
  }) {
    final extent = type.lineExtentOf(block);
    final length = type.displayLength(block);
    final leftInset = type.insetOf(block, columnWidth);
    final rightInset = type.rightInsetOf(block, columnWidth);
    final availW = math.max(extent, columnWidth - leftInset - rightInset);
    final boxW = type.constrainedBoxWidth(block, availW);
    final boxPad = type.boxInnerPadding(block);
    final textMaxW =
        math.max(extent, (boxW ?? availW) - boxPad.horizontal);

    final painter = TextPainter(
      text: type.spanOf(
        block,
        imageSizes: imageSizes,
        maxColumnWidth: textMaxW,
      ),
      textAlign: type.alignOf(block),
      textDirection: TextDirection.ltr,
      strutStyle: type.strutOf(block),
      textScaler: TextScaler.noScaling,
      locale: type.locale,
    );
    try {
      painter
        ..setPlaceholderDimensions(
          type.placeholdersOf(
            block,
            imageSizes: imageSizes,
            maxColumnWidth: textMaxW,
          ),
        )
        ..layout(maxWidth: textMaxW);

      if (!type.hasVariableLineHeight(block)) {
        final linesCount = math.max(1, (painter.height / extent).round());
        final out = <MeasuredTextLine>[];
        var prevOffset = 0;
        for (var line = 0; line < linesCount; line++) {
          final top = line * extent;
          final offset = line == 0
              ? 0
              : painter
                  .getPositionForOffset(Offset(0, top + extent / 2))
                  .offset
                  .clamp(prevOffset, length);
          prevOffset = offset;
          out.add(
            MeasuredTextLine(
              top: top,
              height: extent,
              startOffset: offset,
            ),
          );
        }
        return out;
      }

      final rawMetrics = painter.computeLineMetrics();
      if (rawMetrics.isEmpty) {
        return [
          MeasuredTextLine(
            top: 0,
            height: math.max(extent, painter.height),
            startOffset: 0,
          ),
        ];
      }

      final out = <MeasuredTextLine>[];
      var cursorTop = 0.0;
      var prevOffset = 0;
      for (var i = 0; i < rawMetrics.length; i++) {
        final LineMetrics lm = rawMetrics[i];
        final h = math.max(14.0, lm.height.ceilToDouble());
        final midY = lm.baseline - lm.ascent * 0.4;
        final offset = i == 0
            ? 0
            : painter
                .getPositionForOffset(Offset(0, math.max(0.0, midY)))
                .offset
                .clamp(prevOffset, length);
        prevOffset = offset;
        out.add(
          MeasuredTextLine(
            top: cursorTop,
            height: h,
            startOffset: offset,
          ),
        );
        cursorTop += h;
      }
      return out;
    } finally {
      painter.dispose();
    }
  }

  /// Backward-compatible helper returning character start offsets per visual line.
  static List<int> measureLineStarts(
    ReflowBlock block,
    ReflowTypography type,
    double columnWidth, {
    Map<String, Size> imageSizes = const {},
  }) {
    return [
      for (final l
          in measureLines(block, type, columnWidth, imageSizes: imageSizes))
        l.startOffset,
    ];
  }

  /// Measures total outer height of a decorated box/badge block (such as a
  /// circular orange badge or bordered callout).
  static Size measureDecoratedBoxSize(
    ReflowBlock block,
    ReflowTypography type,
    double columnWidth,
    Map<String, Size> imageSizes,
  ) {
    final box = type.boxStyleOf(block)!;
    final leftInset = type.insetOf(block, columnWidth);
    final rightInset = type.rightInsetOf(block, columnWidth);
    final availW = math.max(64.0, columnWidth - leftInset - rightInset);
    final explicitW = type.constrainedBoxWidth(block, availW);
    final pad = type.boxInnerPadding(block);
    final lines = measureLines(block, type, columnWidth, imageSizes: imageSizes);
    final textH = lines.isEmpty ? type.bodyLineExtent : lines.last.bottom;

    if (box.isCircularBadge) {
      final diameter = math
          .max(explicitW ?? 0.0, textH + pad.vertical)
          .clamp(72.0, math.min(260.0, availW))
          .toDouble();
      return Size(diameter, diameter);
    }

    final w = explicitW ?? availW;
    final h = textH + pad.vertical + box.borderWidth * 2;
    return Size(w, h);
  }

  /// Fits an illustration of [natural] pixel size inside a column of [content],
  /// respecting optional CSS `width` (`widthRatio` / `widthEm`) on [block].
  static Size fitImage(
    Size? natural,
    Size content, {
    ReflowImageBlock? block,
    double baseFontSize = 18.0,
  }) {
    final maxH = (content.height * 0.76).clamp(100.0, content.height);
    var targetMaxW = content.width;
    if (block?.widthEm != null) {
      targetMaxW = (block!.widthEm! * baseFontSize).clamp(24.0, content.width);
    } else if (block?.widthRatio != null) {
      targetMaxW =
          (block!.widthRatio! * content.width).clamp(24.0, content.width);
    }

    if (natural == null || natural.width <= 0 || natural.height <= 0) {
      final w = math.min(targetMaxW, content.width * 0.72);
      return Size(w, math.min(w * 0.68, maxH));
    }
    var scale = math.min(1.0, targetMaxW / natural.width);
    if (block?.widthEm != null || block?.widthRatio != null) {
      scale = targetMaxW / natural.width;
    }
    if (natural.height * scale > maxH) {
      scale = maxH / natural.height;
    }
    return Size(
      math.max(1.0, (natural.width * scale).floorToDouble()),
      math.max(1.0, (natural.height * scale).floorToDouble()),
    );
  }

  /// Measures the total vertical height of a multi-column [ReflowTableBlock].
  static double measureTableHeight(
    ReflowTableBlock table,
    ReflowTypography type,
    double columnWidth,
    Map<String, Size> imageSizes,
  ) {
    if (table.rows.isEmpty) return 0.0;
    var maxCols = 1;
    for (final r in table.rows) {
      final cols = r.fold<int>(0, (sum, c) => sum + c.colSpan);
      if (cols > maxCols) maxCols = cols;
    }

    final tableW = table.widthRatio != null
        ? (columnWidth * table.widthRatio!).clamp(120.0, columnWidth)
        : (table.isCompactColumns
            ? math.min(columnWidth, math.max(140.0, maxCols * type.fontSize * 7.0))
            : columnWidth);
    final unitColW = math.max(36.0, (tableW - (maxCols - 1) * 12.0) / maxCols);

    var totalH = 0.0;
    for (var rIdx = 0; rIdx < table.rows.length; rIdx++) {
      final row = table.rows[rIdx];
      var rowMaxH = 0.0;
      for (final cell in row) {
        final cellW = math.max(32.0, unitColW * cell.colSpan - 8.0);
        var cellH = 0.0;
        for (var bIdx = 0; bIdx < cell.blocks.length; bIdx++) {
          final cb = cell.blocks[bIdx];
          if (bIdx > 0) cellH += type.fontSize * 0.35;
          switch (cb) {
            case ReflowHeadingBlock():
            case ReflowParagraphBlock():
              if (type.boxStyleOf(cb)?.hasVisualBox ?? false) {
                cellH +=
                    measureDecoratedBoxSize(cb, type, cellW, imageSizes).height;
              } else {
                final ls =
                    measureLines(cb, type, cellW, imageSizes: imageSizes);
                cellH += ls.isEmpty ? 0.0 : ls.last.bottom;
              }
            case ReflowImageBlock():
              cellH += fitImage(
                imageSizes[cb.resourcePath],
                Size(cellW, 240),
                block: cb,
                baseFontSize: type.fontSize,
              ).height;
            case ReflowDividerBlock():
              cellH += type.bodyLineExtent * 0.6;
            case ReflowTableBlock():
              cellH += measureTableHeight(cb, type, cellW, imageSizes);
          }
        }
        rowMaxH = math.max(rowMaxH, cellH + (table.hasBorders ? 12.0 : 4.0));
      }
      totalH += rowMaxH;
    }
    return math.max(type.bodyLineExtent, totalH);
  }

  /// Synchronous pagination entry point for columns of [content] size.
  static List<ReflowPage> paginateSync({
    required List<ReflowBlock> blocks,
    required ReflowTypography type,
    required Size content,
    Map<String, Size> imageSizes = const {},
  }) {
    if (content.width <= 40 || content.height <= 40 || blocks.isEmpty) {
      return const [ReflowPage([])];
    }

    final pages = <ReflowPage>[];
    var items = <ReflowPageItem>[];
    var y = 0.0;
    final bodyLine = type.bodyLineExtent;

    void newPage() {
      pages.add(ReflowPage(List.unmodifiable(items)));
      items = <ReflowPageItem>[];
      y = 0.0;
    }

    for (var index = 0; index < blocks.length; index++) {
      _placeBlock(
        index: index,
        block: blocks[index],
        type: type,
        content: content,
        bodyLine: bodyLine,
        imageSizes: imageSizes,
        getItems: () => items,
        getY: () => y,
        setY: (nextY) => y = nextY,
        newPage: newPage,
      );
    }

    if (items.isNotEmpty || pages.isEmpty) {
      pages.add(ReflowPage(List.unmodifiable(items)));
    }
    return pages;
  }

  /// Asynchronous pagination spreading very long chapters across event-loop
  /// turns so the UI stays responsive; returns `const []` if [isCancelled] turns true.
  static Future<List<ReflowPage>> paginate({
    required List<ReflowBlock> blocks,
    required ReflowTypography type,
    required Size content,
    Map<String, Size> imageSizes = const {},
    bool Function()? isCancelled,
  }) async {
    if (content.width <= 40 || content.height <= 40 || blocks.isEmpty) {
      return const [ReflowPage([])];
    }

    final pages = <ReflowPage>[];
    var items = <ReflowPageItem>[];
    var y = 0.0;
    final bodyLine = type.bodyLineExtent;

    void newPage() {
      pages.add(ReflowPage(List.unmodifiable(items)));
      items = <ReflowPageItem>[];
      y = 0.0;
    }

    for (var index = 0; index < blocks.length; index++) {
      if (index % 120 == 119) {
        await Future<void>.delayed(Duration.zero);
        if (isCancelled?.call() ?? false) return const [];
      }
      _placeBlock(
        index: index,
        block: blocks[index],
        type: type,
        content: content,
        bodyLine: bodyLine,
        imageSizes: imageSizes,
        getItems: () => items,
        getY: () => y,
        setY: (nextY) => y = nextY,
        newPage: newPage,
      );
    }

    if (items.isNotEmpty || pages.isEmpty) {
      pages.add(ReflowPage(List.unmodifiable(items)));
    }
    return pages;
  }

  static void _placeBlock({
    required int index,
    required ReflowBlock block,
    required ReflowTypography type,
    required Size content,
    required double bodyLine,
    required Map<String, Size> imageSizes,
    required List<ReflowPageItem> Function() getItems,
    required double Function() getY,
    required void Function(double) setY,
    required void Function() newPage,
  }) {
    switch (block) {
      case ReflowHeadingBlock():
      case ReflowParagraphBlock():
        final box = type.boxStyleOf(block);
        if (box != null && box.hasVisualBox) {
          final boxSize =
              measureDecoratedBoxSize(block, type, content.width, imageSizes);
          final clampedH = math.min(boxSize.height, content.height);
          var gap = getItems().isEmpty ? 0.0 : type.spaceBefore(block);
          if (getItems().isNotEmpty && getY() + gap + clampedH > content.height) {
            newPage();
            gap = 0.0;
          }
          final y = getY();
          getItems().add(
            ReflowPageItem(
              blockIndex: index,
              top: y + gap,
              height: clampedH,
              isWholeBox: true,
            ),
          );
          setY(y + gap + clampedH);
          return;
        }

        final lines =
            measureLines(block, type, content.width, imageSizes: imageSizes);
        final lineCount = lines.length;
        if (lineCount == 0) return;

        // Keep headings attached to at least two body lines of following prose.
        if (block is ReflowHeadingBlock && getItems().isNotEmpty) {
          final needed =
              type.spaceBefore(block) + lines.last.bottom + 2 * bodyLine;
          if (getY() + needed > content.height) {
            newPage();
          }
        }

        var line = 0;
        while (line < lineCount) {
          final currentItems = getItems();
          final y = getY();
          final gap = line == 0 && currentItems.isNotEmpty
              ? type.spaceBefore(block)
              : 0.0;
          final availH = content.height - y - gap;

          var take = 0;
          var accH = 0.0;
          for (var k = line; k < lineCount; k++) {
            final lh = lines[k].height;
            if (accH + lh <= availH + 0.5) {
              accH += lh;
              take++;
            } else {
              break;
            }
          }

          if (take <= 0) {
            if (currentItems.isNotEmpty) {
              newPage();
              continue;
            }
            // Guarantee forward progress even if a giant display glyph exceeds viewport
            take = 1;
            accH = math.min(lines[line].height, content.height);
          }

          currentItems.add(
            ReflowPageItem(
              blockIndex: index,
              top: y + gap,
              height: accH,
              firstLine: line,
              clipTop: lines[line].top,
              startOffset: lines[line].startOffset,
            ),
          );
          setY(y + gap + accH);
          line += take;
          if (line < lineCount) newPage();
        }

      case ReflowImageBlock():
        final size = fitImage(
          imageSizes[block.resourcePath],
          content,
          block: block,
          baseFontSize: type.fontSize,
        );
        var gap = getItems().isEmpty ? 0.0 : type.spaceBefore(block);
        if (getItems().isNotEmpty &&
            getY() + gap + size.height > content.height) {
          newPage();
          gap = 0.0;
        }
        final y = getY();
        getItems().add(
          ReflowPageItem(
            blockIndex: index,
            top: y + gap,
            height: size.height,
          ),
        );
        setY(y + gap + size.height);

      case ReflowTableBlock():
        final rawH =
            measureTableHeight(block, type, content.width, imageSizes);
        final h = math.min(rawH, content.height);
        var gap = getItems().isEmpty ? 0.0 : type.spaceBefore(block);
        if (getItems().isNotEmpty && getY() + gap + h > content.height) {
          newPage();
          gap = 0.0;
        }
        final y = getY();
        getItems().add(
          ReflowPageItem(
            blockIndex: index,
            top: y + gap,
            height: h,
            isWholeBox: true,
          ),
        );
        setY(y + gap + h);

      case ReflowDividerBlock():
        var gap = getItems().isEmpty ? 0.0 : type.spaceBefore(block);
        if (getItems().isNotEmpty && getY() + gap + bodyLine > content.height) {
          newPage();
          gap = 0.0;
        }
        final y = getY();
        getItems().add(
          ReflowPageItem(
            blockIndex: index,
            top: y + gap,
            height: bodyLine,
          ),
        );
        setY(y + gap + bodyLine);
    }
  }

  /// Measures exact vertical positions of [blocks] in Continuous Scroll mode so
  /// scroll pixel offsets map accurately to/from `(blockIndex, charOffset)`.
  static List<ScrollBlockMetric> measureScrollMetrics({
    required List<ReflowBlock> blocks,
    required ReflowTypography type,
    required double columnWidth,
    double maxImageHeight = 520.0,
    Map<String, Size> imageSizes = const {},
  }) {
    if (blocks.isEmpty || columnWidth <= 40) return const [];
    final metrics = <ScrollBlockMetric>[];
    var y = 0.0;

    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      final gap = i == 0 ? 0.0 : type.spaceBefore(block);
      final top = y + gap;

      switch (block) {
        case ReflowHeadingBlock():
        case ReflowParagraphBlock():
          final box = type.boxStyleOf(block);
          if (box != null && box.hasVisualBox) {
            final sz =
                measureDecoratedBoxSize(block, type, columnWidth, imageSizes);
            metrics.add(
              ScrollBlockMetric(
                blockIndex: i,
                top: top,
                height: sz.height,
                lineExtent: sz.height,
              ),
            );
            y = top + sz.height;
          } else {
            final extent = type.lineExtentOf(block);
            final lines =
                measureLines(block, type, columnWidth, imageSizes: imageSizes);
            final h = lines.isEmpty ? extent : lines.last.bottom;
            metrics.add(
              ScrollBlockMetric(
                blockIndex: i,
                top: top,
                height: h,
                lineStarts: [for (final l in lines) l.startOffset],
                lineExtent: extent,
              ),
            );
            y = top + h;
          }

        case ReflowImageBlock():
          final sz = fitImage(
            imageSizes[block.resourcePath],
            Size(columnWidth, maxImageHeight),
            block: block,
            baseFontSize: type.fontSize,
          );
          metrics.add(
            ScrollBlockMetric(
              blockIndex: i,
              top: top,
              height: sz.height,
            ),
          );
          y = top + sz.height;

        case ReflowTableBlock():
          final h = measureTableHeight(block, type, columnWidth, imageSizes);
          metrics.add(
            ScrollBlockMetric(
              blockIndex: i,
              top: top,
              height: h,
            ),
          );
          y = top + h;

        case ReflowDividerBlock():
          final h = type.bodyLineExtent;
          metrics.add(
            ScrollBlockMetric(
              blockIndex: i,
              top: top,
              height: h,
            ),
          );
          y = top + h;
      }
    }
    return metrics;
  }

  /// Resolves `(blockIndex, charOffset)` at content vertical offset [contentY].
  static ({int blockIndex, int charOffset}) locatorForScrollOffset(
    List<ScrollBlockMetric> metrics,
    double contentY,
  ) {
    if (metrics.isEmpty || contentY <= 0) {
      return (blockIndex: 0, charOffset: 0);
    }
    var chosen = metrics.first;
    for (final m in metrics) {
      if (m.top <= contentY + 2.0) {
        chosen = m;
      } else {
        break;
      }
    }
    if (chosen.lineStarts.length <= 1 || chosen.lineExtent <= 0) {
      return (blockIndex: chosen.blockIndex, charOffset: 0);
    }
    final line = ((contentY - chosen.top) / chosen.lineExtent)
        .floor()
        .clamp(0, chosen.lineStarts.length - 1);
    return (
      blockIndex: chosen.blockIndex,
      charOffset: chosen.lineStarts[line],
    );
  }

  /// Resolves the target content vertical offset `Y` for `(blockIndex, charOffset)`
  /// inside Continuous Scroll mode.
  static double scrollOffsetForLocator(
    List<ScrollBlockMetric> metrics,
    int blockIndex,
    int charOffset,
  ) {
    if (metrics.isEmpty) return 0.0;
    final idx = blockIndex.clamp(0, metrics.length - 1);
    final m = metrics[idx];
    if (m.lineStarts.length <= 1) return m.top;

    var line = 0;
    for (var i = 0; i < m.lineStarts.length; i++) {
      if (m.lineStarts[i] <= charOffset) {
        line = i;
      } else {
        break;
      }
    }
    return m.top + line * m.lineExtent;
  }
}
