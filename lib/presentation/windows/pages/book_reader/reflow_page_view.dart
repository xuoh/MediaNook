import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../../core/l10n/app_localizations.dart';

import '../../../../application/book_reader/reflow_paginator.dart';
import '../../../../application/book_reader/reflow_typography.dart';
import '../../../../domain/entities/reflow_book.dart';
import '../../theme/app_icons.dart';

/// Tracks active `Selectable` text fragments rendered by [ReflowRichBlock] so
/// the reader can extract exact `(chapterIndex, blockIndex, start, end)`
/// highlight ranges and paragraph-aware (`\n`-separated) plain text without
/// triggering widget rebuilds during selection drags.
class ReflowSelectionTracker {
  final Map<Selectable, _TrackedBlockRef> _entries =
      <Selectable, _TrackedBlockRef>{};

  void _register(Selectable selectable, _TrackedBlockRef info) {
    _entries[selectable] = info;
  }

  void _unregister(Selectable selectable) {
    _entries.remove(selectable);
  }

  void clear() {
    _entries.clear();
  }

  /// Returns merged exact highlight ranges for all currently selected text.
  List<ReflowHighlightRange> extractSelectedRanges() {
    final ranges = <ReflowHighlightRange>[];
    for (final entry in _entries.entries) {
      final sel = entry.key.getSelection();
      if (sel == null) continue;
      final sDisp = math.min(sel.startOffset, sel.endOffset);
      final eDisp = math.max(sel.startOffset, sel.endOffset);
      if (eDisp <= sDisp) continue;
      final info = entry.value;
      final rawStart = displayOffsetToRawOffset(info.block, info.type, sDisp);
      final rawEnd = displayOffsetToRawOffset(info.block, info.type, eDisp);
      if (rawEnd > rawStart) {
        ranges.add(
          ReflowHighlightRange(
            chapterIndex: info.chapterIndex,
            blockIndex: info.blockIndex,
            start: rawStart,
            end: rawEnd,
          ),
        );
      }
    }
    return mergeHighlightRanges(ranges);
  }

  /// Extracts selected plain text in reading order, inserting `\n` between
  /// distinct paragraphs/blocks.
  String extractSelectedPlainText() {
    final byBlock = <(int, int), List<({int start, String text})>>{};
    for (final entry in _entries.entries) {
      final sel = entry.key.getSelection();
      if (sel == null) continue;
      final sDisp = math.min(sel.startOffset, sel.endOffset);
      final eDisp = math.max(sel.startOffset, sel.endOffset);
      if (eDisp <= sDisp) continue;
      final content = entry.key.getSelectedContent();
      final text = content?.plainText ?? '';
      if (text.isEmpty) continue;
      final info = entry.value;
      byBlock
          .putIfAbsent((info.chapterIndex, info.blockIndex), () => [])
          .add((start: sDisp, text: text));
    }
    if (byBlock.isEmpty) return '';
    final keys = byBlock.keys.toList()
      ..sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
    final paraTexts = <String>[];
    for (final key in keys) {
      final frags = byBlock[key]!..sort((a, b) => a.start.compareTo(b.start));
      final joined = frags.map((f) => f.text).join();
      if (joined.isNotEmpty) paraTexts.add(joined);
    }
    return paraTexts.join('\n');
  }

  /// Computes the tight bounding [Rect] of all currently selected text
  /// fragments in [ancestor]'s local coordinate system, or `null` when no
  /// attached selection geometry is available.
  Rect? computeSelectionBoundsIn(RenderObject? ancestor) {
    if (ancestor == null || !ancestor.attached) return null;
    Rect? union;
    for (final selectable in _entries.keys) {
      final Object candidate = selectable;
      if (candidate is RenderObject && !candidate.attached) continue;
      final geom = selectable.value;
      if (!geom.hasSelection) continue;
      Matrix4 transform;
      try {
        transform = selectable.getTransformTo(ancestor);
      } catch (_) {
        continue;
      }
      if (geom.selectionRects.isNotEmpty) {
        for (final localRect in geom.selectionRects) {
          if (localRect.isEmpty) continue;
          final mapped = MatrixUtils.transformRect(transform, localRect);
          union = union == null ? mapped : union.expandToInclude(mapped);
        }
      } else {
        for (final pt in [geom.startSelectionPoint, geom.endSelectionPoint]) {
          if (pt == null) continue;
          final bottom =
              MatrixUtils.transformPoint(transform, pt.localPosition);
          final top = MatrixUtils.transformPoint(
            transform,
            Offset(pt.localPosition.dx, pt.localPosition.dy - pt.lineHeight),
          );
          final rect = Rect.fromPoints(top, bottom);
          union = union == null ? rect : union.expandToInclude(rect);
        }
      }
    }
    return union;
  }

  static int displayOffsetToRawOffset(
    ReflowBlock block,
    ReflowTypography type,
    int displayOffset,
  ) {
    var displayPos = 0;
    var rawPos = 0;
    if (type.indentOf(block) > 0) {
      if (displayOffset <= 0) return 0;
      displayPos += 1;
    }
    final runs = switch (block) {
      ReflowHeadingBlock(:final effectiveRuns) => effectiveRuns,
      ReflowParagraphBlock(:final effectiveRuns) => effectiveRuns,
      _ => const <ReflowTextRun>[],
    };
    for (final run in runs) {
      if (run.isInlineImage) {
        if (displayOffset <= displayPos) return rawPos;
        displayPos += 1;
      } else {
        final len = run.text.length;
        if (displayOffset <= displayPos + len) {
          return rawPos + (displayOffset - displayPos).clamp(0, len);
        }
        displayPos += len;
        rawPos += len;
      }
    }
    return rawPos;
  }
}

class _TrackedBlockRef {
  _TrackedBlockRef({
    required this.chapterIndex,
    required this.blockIndex,
    required this.block,
    required this.type,
  });

  int chapterIndex;
  int blockIndex;
  ReflowBlock block;
  ReflowTypography type;
}

class _BlockSelectionRegistrarProxy implements SelectionRegistrar {
  _BlockSelectionRegistrarProxy({
    required this.delegate,
    required this.tracker,
    required this.info,
  });

  SelectionRegistrar delegate;
  ReflowSelectionTracker tracker;
  final _TrackedBlockRef info;
  final Set<Selectable> _owned = <Selectable>{};

  @override
  void add(Selectable selectable) {
    _owned.add(selectable);
    tracker._register(selectable, info);
    delegate.add(selectable);
  }

  @override
  void remove(Selectable selectable) {
    _owned.remove(selectable);
    tracker._unregister(selectable);
    delegate.remove(selectable);
  }

  void detachFromTracker() {
    for (final s in _owned) {
      tracker._unregister(s);
    }
    _owned.clear();
  }
}

/// Groups a single paged column inside its own [SelectionContainer] so
/// two-column spreads select strictly down the left column before entering
/// the right column.
class ReflowColumnSelectionScope extends StatefulWidget {
  const ReflowColumnSelectionScope({super.key, required this.child});

  final Widget child;

  @override
  State<ReflowColumnSelectionScope> createState() =>
      _ReflowColumnSelectionScopeState();
}

class _ReflowColumnSelectionScopeState
    extends State<ReflowColumnSelectionScope> {
  final StaticSelectionContainerDelegate _delegate =
      StaticSelectionContainerDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (SelectionContainer.maybeOf(context) == null) {
      return widget.child;
    }
    return SelectionContainer(delegate: _delegate, child: widget.child);
  }
}

/// Per-book in-memory cache of embedded EPUB illustrations and their natural
/// pixel dimensions so [ReflowPaginator] can lay out both standalone and
/// inline images accurately.
class ReflowBookImageCache {
  ReflowBookImageCache(this._book);

  final ReflowBookHandle? _book;
  final Map<String, Future<Uint8List?>> _byteFutures = {};
  final Map<String, Size> _sizes = {};

  Map<String, Size> get knownSizes => _sizes;

  Future<Uint8List?> loadBytes(
    String resourcePath, {
    VoidCallback? onDimensionResolved,
  }) {
    return _byteFutures.putIfAbsent(resourcePath, () async {
      final data = await _book?.loadResourceBytes(resourcePath);
      if (data != null && data.isNotEmpty && !_sizes.containsKey(resourcePath)) {
        try {
          final buffer = await ui.ImmutableBuffer.fromUint8List(data);
          final descriptor = await ui.ImageDescriptor.encoded(buffer);
          final w = descriptor.width.toDouble();
          final h = descriptor.height.toDouble();
          descriptor.dispose();
          buffer.dispose();
          if (w > 0 && h > 0) {
            _sizes[resourcePath] = Size(w, h);
            onDimensionResolved?.call();
          }
        } catch (_) {}
      }
      return data;
    });
  }
}

/// Renders one text/heading block (including inline CSS colors, font-size
/// scaling, and inline `<img>` stickers) with the exact parameters measured by
/// [ReflowPaginator], switching to an I-beam text cursor when selectable.
class ReflowRichBlock extends StatefulWidget {
  const ReflowRichBlock({
    super.key,
    required this.block,
    required this.type,
    this.images,
    this.mutedColor = const Color(0xFF888888),
    this.maxColumnWidth = 600.0,
    this.onImageDimensionResolved,
    this.chapterIndex,
    this.blockIndex,
    this.selectionTracker,
    this.blockHighlightRanges = const [],
    this.speechHighlightRange,
  });

  final ReflowBlock block;
  final ReflowTypography type;
  final ReflowBookImageCache? images;
  final Color mutedColor;
  final double maxColumnWidth;
  final VoidCallback? onImageDimensionResolved;
  final int? chapterIndex;
  final int? blockIndex;
  final ReflowSelectionTracker? selectionTracker;
  final List<({int start, int end})> blockHighlightRanges;
  final ({int start, int end})? speechHighlightRange;

  @override
  State<ReflowRichBlock> createState() => _ReflowRichBlockState();
}

class _ReflowRichBlockState extends State<ReflowRichBlock> {
  _BlockSelectionRegistrarProxy? _proxy;

  @override
  void dispose() {
    _proxy?.detachFromTracker();
    _proxy = null;
    super.dispose();
  }

  SelectionRegistrar? _resolveRegistrar(SelectionRegistrar? parent) {
    final tracker = widget.selectionTracker;
    final chIdx = widget.chapterIndex;
    final blkIdx = widget.blockIndex;
    if (parent == null || tracker == null || chIdx == null || blkIdx == null) {
      _proxy?.detachFromTracker();
      _proxy = null;
      return parent;
    }
    final existing = _proxy;
    if (existing != null &&
        identical(existing.delegate, parent) &&
        identical(existing.tracker, tracker)) {
      existing.info
        ..chapterIndex = chIdx
        ..blockIndex = blkIdx
        ..block = widget.block
        ..type = widget.type;
      return existing;
    }
    existing?.detachFromTracker();
    final created = _BlockSelectionRegistrarProxy(
      delegate: parent,
      tracker: tracker,
      info: _TrackedBlockRef(
        chapterIndex: chIdx,
        blockIndex: blkIdx,
        block: widget.block,
        type: widget.type,
      ),
    );
    _proxy = created;
    return created;
  }

  @override
  Widget build(BuildContext context) {
    final cache = widget.images;
    final parentRegistrar = SelectionContainer.maybeOf(context);
    final registrar = _resolveRegistrar(parentRegistrar);
    final selectionColor = DefaultSelectionStyle.of(context).selectionColor ??
        FluentTheme.of(context)
            .accentColor
            .defaultBrushFor(FluentTheme.of(context).brightness)
            .withValues(alpha: 0.25);
    final richText = RichText(
      selectionRegistrar: registrar,
      selectionColor: registrar != null ? selectionColor : null,
      text: widget.type.spanOf(
        widget.block,
        imageSizes: cache?.knownSizes ?? const {},
        maxColumnWidth: widget.maxColumnWidth,
        blockHighlightRanges: widget.blockHighlightRanges,
        speechHighlightRange: widget.speechHighlightRange,
        inlineImageBuilder: cache == null
            ? null
            : (run, _) => SelectionContainer.disabled(
                  child: ReflowEmbeddedImage(
                    resourcePath: run.inlineImagePath!,
                    images: cache,
                    mutedColor: widget.mutedColor,
                    borderRadius: 0,
                    onDimensionResolved: widget.onImageDimensionResolved,
                  ),
                ),
      ),
      textAlign: widget.type.alignOf(widget.block),
      textDirection: TextDirection.ltr,
      strutStyle: widget.type.strutOf(widget.block),
      textScaler: TextScaler.noScaling,
      locale: widget.type.locale,
    );
    if (registrar == null) return richText;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: richText,
    );
  }
}

/// Renders a paragraph or heading carrying CSS visual box decoration
/// (`background-color`, `border`, or `border-radius: 50%` circular badge).
class ReflowDecoratedBoxBlock extends StatelessWidget {
  const ReflowDecoratedBoxBlock({
    super.key,
    required this.block,
    required this.type,
    required this.availableWidth,
    required this.images,
    required this.mutedColor,
    this.onImageDimensionResolved,
    this.chapterIndex,
    this.blockIndex,
    this.selectionTracker,
    this.blockHighlightRanges = const [],
    this.speechHighlightRange,
  });

  final ReflowBlock block;
  final ReflowTypography type;
  final double availableWidth;
  final ReflowBookImageCache images;
  final Color mutedColor;
  final VoidCallback? onImageDimensionResolved;
  final int? chapterIndex;
  final int? blockIndex;
  final ReflowSelectionTracker? selectionTracker;
  final List<({int start, int end})> blockHighlightRanges;
  final ({int start, int end})? speechHighlightRange;

  @override
  Widget build(BuildContext context) {
    final box = type.boxStyleOf(block);
    if (box == null || !box.hasVisualBox) {
      return ReflowRichBlock(
        block: block,
        type: type,
        images: images,
        mutedColor: mutedColor,
        maxColumnWidth: availableWidth,
        onImageDimensionResolved: onImageDimensionResolved,
        chapterIndex: chapterIndex,
        blockIndex: blockIndex,
        selectionTracker: selectionTracker,
        blockHighlightRanges: blockHighlightRanges,
        speechHighlightRange: speechHighlightRange,
      );
    }

    final boxSize = ReflowPaginator.measureDecoratedBoxSize(
      block,
      type,
      availableWidth,
      images.knownSizes,
    );
    final pad = type.boxInnerPadding(block);
    final bgColor =
        box.backgroundColorArgb != null ? Color(box.backgroundColorArgb!) : null;
    final borderColor = box.borderColorArgb != null
        ? Color(box.borderColorArgb!)
        : mutedColor.withValues(alpha: 0.45);

    final Widget decorated;
    if (box.isCircularBadge) {
      decorated = Container(
        width: boxSize.width,
        height: boxSize.height,
        padding: pad,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          shape: BoxShape.circle,
          border: box.borderWidth > 0
              ? Border.all(color: borderColor, width: box.borderWidth)
              : null,
        ),
        child: ReflowRichBlock(
          block: block,
          type: type,
          images: images,
          mutedColor: mutedColor,
          maxColumnWidth: math.max(36.0, boxSize.width - pad.horizontal),
          onImageDimensionResolved: onImageDimensionResolved,
          chapterIndex: chapterIndex,
          blockIndex: blockIndex,
          selectionTracker: selectionTracker,
          blockHighlightRanges: blockHighlightRanges,
          speechHighlightRange: speechHighlightRange,
        ),
      );
    } else {
      final radius = box.borderRadius > 0 ? box.borderRadius : 10.0;
      decorated = Container(
        width: boxSize.width,
        padding: pad,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(radius),
          border: box.borderWidth > 0
              ? Border.all(color: borderColor, width: box.borderWidth)
              : null,
        ),
        child: ReflowRichBlock(
          block: block,
          type: type,
          images: images,
          mutedColor: mutedColor,
          maxColumnWidth: math.max(40.0, boxSize.width - pad.horizontal),
          onImageDimensionResolved: onImageDimensionResolved,
          chapterIndex: chapterIndex,
          blockIndex: blockIndex,
          selectionTracker: selectionTracker,
          blockHighlightRanges: blockHighlightRanges,
          speechHighlightRange: speechHighlightRange,
        ),
      );
    }

    final align = switch (box.align) {
      ReflowBlockAlign.center => Alignment.center,
      ReflowBlockAlign.right => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    if (boxSize.width < availableWidth - 1.0) {
      return Align(alignment: align, child: decorated);
    }
    return decorated;
  }
}

/// Renders a multi-column [ReflowTableBlock] (HTML `<table>`, floated
/// side-by-side image+text row, or `vertical-rl` signature columns).
class ReflowTableBlockView extends StatelessWidget {
  const ReflowTableBlockView({
    super.key,
    required this.table,
    required this.type,
    required this.columnWidth,
    required this.images,
    required this.mutedColor,
    this.onImageDimensionResolved,
  });

  final ReflowTableBlock table;
  final ReflowTypography type;
  final double columnWidth;
  final ReflowBookImageCache images;
  final Color mutedColor;
  final VoidCallback? onImageDimensionResolved;

  Widget _buildCellBlock(ReflowBlock cb, double cellMaxW) {
    switch (cb) {
      case ReflowHeadingBlock():
      case ReflowParagraphBlock():
        if (type.boxStyleOf(cb)?.hasVisualBox ?? false) {
          return ReflowDecoratedBoxBlock(
            block: cb,
            type: type,
            availableWidth: cellMaxW,
            images: images,
            mutedColor: mutedColor,
            onImageDimensionResolved: onImageDimensionResolved,
          );
        }
        return ReflowRichBlock(
          block: cb,
          type: type,
          images: images,
          mutedColor: mutedColor,
          maxColumnWidth: cellMaxW,
          onImageDimensionResolved: onImageDimensionResolved,
        );
      case ReflowImageBlock():
        final sz = ReflowPaginator.fitImage(
          images.knownSizes[cb.resourcePath],
          Size(cellMaxW, 220),
          block: cb,
          baseFontSize: type.fontSize,
        );
        return SizedBox(
          width: sz.width,
          height: sz.height,
          child: ReflowEmbeddedImage(
            resourcePath: cb.resourcePath,
            images: images,
            mutedColor: mutedColor,
            borderRadius: 0,
            onDimensionResolved: onImageDimensionResolved,
          ),
        );
      case ReflowDividerBlock():
        return ReflowRule(color: mutedColor);
      case ReflowTableBlock():
        return ReflowTableBlockView(
          table: cb,
          type: type,
          columnWidth: cellMaxW,
          images: images,
          mutedColor: mutedColor,
          onImageDimensionResolved: onImageDimensionResolved,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) return const SizedBox.shrink();

    // Compact borderless layout (e.g. floated chibi+text or right-aligned vertical-rl credits)
    if (table.isCompactColumns && !table.hasBorders) {
      final rowWidgets = <Widget>[];
      for (var rIdx = 0; rIdx < table.rows.length; rIdx++) {
        final row = table.rows[rIdx];
        final perCellMaxW =
            math.max(48.0, (columnWidth - (row.length - 1) * 14.0) / math.max(1, row.length));
        rowWidgets.add(
          Padding(
            padding: EdgeInsets.only(top: rIdx == 0 ? 0 : 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var cIdx = 0; cIdx < row.length; cIdx++) ...[
                  if (cIdx > 0) const SizedBox(width: 14),
                  Flexible(
                    fit: FlexFit.loose,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: switch (row[cIdx].align) {
                        ReflowBlockAlign.center => CrossAxisAlignment.center,
                        ReflowBlockAlign.right => CrossAxisAlignment.end,
                        _ => CrossAxisAlignment.start,
                      },
                      children: [
                        for (var bIdx = 0;
                            bIdx < row[cIdx].blocks.length;
                            bIdx++) ...[
                          if (bIdx > 0) SizedBox(height: type.fontSize * 0.3),
                          _buildCellBlock(row[cIdx].blocks[bIdx], perCellMaxW),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }

      final align = switch (table.align) {
        ReflowBlockAlign.center => Alignment.center,
        ReflowBlockAlign.right => Alignment.centerRight,
        _ => Alignment.centerLeft,
      };
      return Align(
        alignment: align,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: switch (table.align) {
            ReflowBlockAlign.center => CrossAxisAlignment.center,
            ReflowBlockAlign.right => CrossAxisAlignment.end,
            _ => CrossAxisAlignment.start,
          },
          children: rowWidgets,
        ),
      );
    }

    // Standard full/proportional multi-column table
    final maxCols = table.rows.fold<int>(
      1,
      (prev, r) => math.max(prev, r.fold<int>(0, (s, c) => s + c.colSpan)),
    );
    final targetW = table.widthRatio != null
        ? (columnWidth * table.widthRatio!).clamp(140.0, columnWidth)
        : columnWidth;
    final unitW = math.max(36.0, targetW / maxCols);
    final borderColor = mutedColor.withValues(alpha: 0.35);

    final builtRows = <Widget>[];
    for (final row in table.rows) {
      builtRows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final cell in row)
                Expanded(
                  flex: cell.colSpan,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: table.hasBorders ? 8 : 4,
                      vertical: table.hasBorders ? 6 : 2,
                    ),
                    decoration: BoxDecoration(
                      color: cell.backgroundColorArgb != null
                          ? Color(cell.backgroundColorArgb!)
                          : null,
                      border: table.hasBorders
                          ? Border.all(color: borderColor, width: 0.75)
                          : null,
                    ),
                    alignment: switch (cell.align) {
                      ReflowBlockAlign.center => Alignment.center,
                      ReflowBlockAlign.right => Alignment.centerRight,
                      _ => Alignment.centerLeft,
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: switch (cell.align) {
                        ReflowBlockAlign.center => CrossAxisAlignment.center,
                        ReflowBlockAlign.right => CrossAxisAlignment.end,
                        _ => CrossAxisAlignment.start,
                      },
                      children: [
                        for (var bIdx = 0; bIdx < cell.blocks.length; bIdx++) ...[
                          if (bIdx > 0) SizedBox(height: type.fontSize * 0.3),
                          _buildCellBlock(
                            cell.blocks[bIdx],
                            math.max(32.0, unitW * cell.colSpan - 16),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final tableBox = SizedBox(
      width: targetW,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: builtRows,
      ),
    );
    if (targetW < columnWidth - 1.0) {
      final align = switch (table.align) {
        ReflowBlockAlign.center => Alignment.center,
        ReflowBlockAlign.right => Alignment.centerRight,
        _ => Alignment.centerLeft,
      };
      return Align(alignment: align, child: tableBox);
    }
    return tableBox;
  }
}

/// Clips a whole laid-out text/heading block to a vertical pixel window
/// `[clipTop, clipTop + height)`.
class ReflowTextLines extends StatelessWidget {
  const ReflowTextLines({
    super.key,
    required this.block,
    required this.type,
    required this.clipTop,
    required this.height,
    required this.quoteBarColor,
    required this.maxColumnWidth,
    this.images,
    this.mutedColor = const Color(0xFF888888),
    this.onImageDimensionResolved,
    this.chapterIndex,
    this.blockIndex,
    this.selectionTracker,
    this.blockHighlightRanges = const [],
    this.speechHighlightRange,
  });

  final ReflowBlock block;
  final ReflowTypography type;
  final double clipTop;
  final double height;
  final Color quoteBarColor;
  final double maxColumnWidth;
  final ReflowBookImageCache? images;
  final Color mutedColor;
  final VoidCallback? onImageDimensionResolved;
  final int? chapterIndex;
  final int? blockIndex;
  final ReflowSelectionTracker? selectionTracker;
  final List<({int start, int end})> blockHighlightRanges;
  final ({int start, int end})? speechHighlightRange;

  @override
  Widget build(BuildContext context) {
    final richBlock = ReflowRichBlock(
      block: block,
      type: type,
      images: images,
      mutedColor: mutedColor,
      maxColumnWidth: maxColumnWidth,
      onImageDimensionResolved: onImageDimensionResolved,
      chapterIndex: chapterIndex,
      blockIndex: blockIndex,
      selectionTracker: selectionTracker,
      blockHighlightRanges: blockHighlightRanges,
      speechHighlightRange: speechHighlightRange,
    );
    final clippedText = MouseRegion(
      cursor: SystemMouseCursors.text,
      child: ClipRect(
        child: SizedBox(
          height: height,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minHeight: 0,
            maxHeight: double.infinity,
            child: clipTop > 0.001
                ? Transform.translate(
                    offset: Offset(0, -clipTop),
                    child: richBlock,
                  )
                : richBlock,
          ),
        ),
      ),
    );

    if (block is ReflowParagraphBlock &&
        (block as ReflowParagraphBlock).isQuote) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -(type.fontSize * 1.4) + 2,
            top: 2,
            bottom: 2,
            width: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: quoteBarColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          clippedText,
        ],
      );
    }
    return clippedText;
  }
}

/// Centered horizontal scene-break rule.
class ReflowRule extends StatelessWidget {
  const ReflowRule({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 84,
        height: 1,
        color: color.withValues(alpha: 0.32),
      ),
    );
  }
}

/// Embedded book image loaded via [ReflowBookImageCache].
class ReflowEmbeddedImage extends StatefulWidget {
  const ReflowEmbeddedImage({
    super.key,
    required this.resourcePath,
    required this.images,
    required this.mutedColor,
    this.borderRadius = 6.0,
    this.onDimensionResolved,
  });

  final String resourcePath;
  final ReflowBookImageCache images;
  final Color mutedColor;
  final double borderRadius;
  final VoidCallback? onDimensionResolved;

  @override
  State<ReflowEmbeddedImage> createState() => _ReflowEmbeddedImageState();
}

class _ReflowEmbeddedImageState extends State<ReflowEmbeddedImage> {
  late Future<Uint8List?> _future = widget.images.loadBytes(
    widget.resourcePath,
    onDimensionResolved: widget.onDimensionResolved,
  );

  @override
  void didUpdateWidget(covariant ReflowEmbeddedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resourcePath != widget.resourcePath ||
        oldWidget.images != widget.images) {
      _future = widget.images.loadBytes(
        widget.resourcePath,
        onDimensionResolved: widget.onDimensionResolved,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Icon(
        AppIcons.image,
        color: widget.mutedColor.withValues(alpha: 0.45),
        size: 26,
      ),
    );
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null || data.isEmpty) {
          return snapshot.connectionState == ConnectionState.done
              ? fallback
              : const SizedBox.shrink();
        }
        final imgWidget = Image.memory(
          data,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        );
        final clipped = widget.borderRadius <= 0
            ? imgWidget
            : ClipRRect(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                child: imgWidget,
              );
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showIllustrationLightbox(context, data),
            child: clipped,
          ),
        );
      },
    );
  }
}

/// Opens a full-window high-resolution lightbox viewer for an EPUB illustration
/// with mouse-wheel zoom (`0.5x ~ 5.0x`), drag panning, double-click zoom
/// toggle, and `Esc` / backdrop-click dismissal.
Future<void> showIllustrationLightbox(
  BuildContext context,
  Uint8List imageBytes,
) async {
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'DismissIllustrationLightbox',
    barrierColor: const Color(0xD90E1118),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogCtx, _, _) =>
        _IllustrationLightboxOverlay(imageBytes: imageBytes),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _IllustrationLightboxOverlay extends StatefulWidget {
  const _IllustrationLightboxOverlay({required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<_IllustrationLightboxOverlay> createState() =>
      _IllustrationLightboxOverlayState();
}

class _IllustrationLightboxOverlayState
    extends State<_IllustrationLightboxOverlay> {
  final TransformationController _transform = TransformationController();
  final FocusNode _focusNode = FocusNode();
  double _scale = 1.0;

  @override
  void dispose() {
    _transform.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _setScale(double nextScale) {
    final clamped = nextScale.clamp(0.5, 5.0);
    setState(() {
      _scale = clamped;
      _transform.value = Matrix4.identity()..scaleByDouble(clamped, clamped, 1.0, 1.0);
    });
  }

  void _onDoubleTap() {
    _setScale(_scale > 1.25 ? 1.0 : 2.0);
  }

  @override
  Widget build(BuildContext context) {

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent) {
                  final step = signal.scrollDelta.dy < 0 ? 0.2 : -0.2;
                  _setScale(_scale + step);
                }
              },
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 56, 48, 72),
                  child: GestureDetector(
                    onTap: () {}, // Absorb tap on image so backdrop doesn't dismiss
                    onDoubleTap: _onDoubleTap,
                    child: InteractiveViewer(
                      transformationController: _transform,
                      minScale: 0.5,
                      maxScale: 5.0,
                      onInteractionEnd: (_) {
                        final cur = _transform.value.getMaxScaleOnAxis();
                        if ((cur - _scale).abs() > 0.02) {
                          setState(() => _scale = cur.clamp(0.5, 5.0));
                        }
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          widget.imageBytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 18,
            right: 22,
            child: _LightboxIconButton(
              icon: AppIcons.close,
              tooltip: AppLocalizations.of(context).closeEsc,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 20,
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xE01C202B),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LightboxIconButton(
                      icon: AppIcons.subtract,
                      tooltip: AppLocalizations.of(context).zoomOut2,
                      onPressed: () => _setScale(_scale - 0.25),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '${(_scale * 100).round()}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    _LightboxIconButton(
                      icon: AppIcons.add,
                      tooltip: AppLocalizations.of(context).zoomIn2,
                      onPressed: () => _setScale(_scale + 0.25),
                    ),
                    const SizedBox(width: 4),
                    _LightboxIconButton(
                      icon: AppIcons.refresh,
                      tooltip: AppLocalizations.of(context).reset100,
                      onPressed: () => _setScale(1.0),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LightboxIconButton extends StatelessWidget {
  const _LightboxIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: HoverButton(
        onPressed: onPressed,
        builder: (context, states) => Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: states.isHovered
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 13, color: Colors.white),
        ),
      ),
    );
  }
}

/// Renders one laid-out [ReflowPage] column at exact `Positioned` coordinates.
class ReflowPageView extends StatelessWidget {
  const ReflowPageView({
    super.key,
    required this.page,
    required this.blocks,
    required this.type,
    required this.content,
    required this.images,
    required this.mutedColor,
    this.onImageDimensionResolved,
    this.chapterIndex,
    this.selectionTracker,
    this.blockHighlights = const {},
    this.speechHighlight,
  });

  final ReflowPage page;
  final List<ReflowBlock> blocks;
  final ReflowTypography type;
  final Size content;
  final ReflowBookImageCache images;
  final Color mutedColor;
  final VoidCallback? onImageDimensionResolved;
  final int? chapterIndex;
  final ReflowSelectionTracker? selectionTracker;
  final Map<(int, int), List<({int start, int end})>> blockHighlights;
  final ({int chapter, int block, int start, int end})? speechHighlight;

  @override
  Widget build(BuildContext context) {
    final selectable = SelectionContainer.maybeOf(context) != null;
    var maxTextBottom = 0.0;
    if (selectable) {
      for (final item in page.items) {
        if (item.blockIndex >= 0 && item.blockIndex < blocks.length) {
          final b = blocks[item.blockIndex];
          if (b is ReflowParagraphBlock || b is ReflowHeadingBlock) {
            final bottom = item.top + item.height;
            if (bottom > maxTextBottom) maxTextBottom = bottom;
          }
        }
      }
    }
    return ReflowColumnSelectionScope(
      child: SizedBox(
        width: content.width,
        height: content.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (selectable && maxTextBottom > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: math.min(content.height, maxTextBottom + 6),
                child: const MouseRegion(
                  cursor: SystemMouseCursors.text,
                  opaque: false,
                  child: SizedBox.expand(),
                ),
              ),
            for (final item in page.items)
              if (item.blockIndex >= 0 && item.blockIndex < blocks.length)
                _buildPositionedItem(item, blocks[item.blockIndex]),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionedItem(ReflowPageItem item, ReflowBlock block) {
    final hlRanges = chapterIndex == null
        ? const <({int start, int end})>[]
        : (blockHighlights[(chapterIndex!, item.blockIndex)] ??
            const <({int start, int end})>[]);
    final sp = speechHighlight;
    final speechRange = (sp != null &&
            chapterIndex == sp.chapter &&
            item.blockIndex == sp.block)
        ? (start: sp.start, end: sp.end)
        : null;
    switch (block) {
      case ReflowHeadingBlock():
      case ReflowParagraphBlock():
        final left = type.insetOf(block, content.width);
        final right = type.rightInsetOf(block, content.width);
        final availW = math.max(40.0, content.width - left - right);

        if (item.isWholeBox || (type.boxStyleOf(block)?.hasVisualBox ?? false)) {
          return Positioned(
            top: item.top,
            left: left,
            right: right,
            height: item.height,
            child: ClipRect(
              child: ReflowDecoratedBoxBlock(
                block: block,
                type: type,
                availableWidth: availW,
                images: images,
                mutedColor: mutedColor,
                onImageDimensionResolved: onImageDimensionResolved,
                chapterIndex: chapterIndex,
                blockIndex: item.blockIndex,
                selectionTracker: selectionTracker,
                blockHighlightRanges: hlRanges,
                speechHighlightRange: speechRange,
              ),
            ),
          );
        }

        return Positioned(
          top: item.top,
          left: left,
          right: right,
          child: ReflowTextLines(
            block: block,
            type: type,
            clipTop: item.clipTop,
            height: item.height,
            quoteBarColor: mutedColor.withValues(alpha: 0.48),
            maxColumnWidth: availW,
            images: images,
            mutedColor: mutedColor,
            onImageDimensionResolved: onImageDimensionResolved,
            chapterIndex: chapterIndex,
            blockIndex: item.blockIndex,
            selectionTracker: selectionTracker,
            blockHighlightRanges: hlRanges,
            speechHighlightRange: speechRange,
          ),
        );

      case ReflowImageBlock():
        final size = ReflowPaginator.fitImage(
          images.knownSizes[block.resourcePath],
          content,
          block: block,
          baseFontSize: type.fontSize,
        );
        final left = switch (block.align) {
          ReflowBlockAlign.left => 0.0,
          ReflowBlockAlign.right => math.max(0.0, content.width - size.width),
          _ => (content.width - size.width) / 2,
        };
        return Positioned(
          top: item.top,
          left: left,
          width: size.width,
          height: item.height,
          child: SelectionContainer.disabled(
            child: ReflowEmbeddedImage(
              resourcePath: block.resourcePath,
              images: images,
              mutedColor: mutedColor,
              onDimensionResolved: onImageDimensionResolved,
            ),
          ),
        );

      case ReflowTableBlock():
        return Positioned(
          top: item.top,
          left: 0,
          right: 0,
          height: item.height,
          child: ClipRect(
            child: ReflowTableBlockView(
              table: block,
              type: type,
              columnWidth: content.width,
              images: images,
              mutedColor: mutedColor,
              onImageDimensionResolved: onImageDimensionResolved,
            ),
          ),
        );

      case ReflowDividerBlock():
        return Positioned(
          top: item.top,
          left: 0,
          right: 0,
          height: item.height,
          child: ReflowRule(color: mutedColor),
        );
    }
  }
}

/// Renders one whole [ReflowBlock] in Continuous Scroll mode using the exact
/// same [ReflowTypography] metrics and CSS box/table rendering as paged mode.
class ReflowScrollBlockView extends StatelessWidget {
  const ReflowScrollBlockView({
    super.key,
    required this.block,
    required this.type,
    required this.width,
    required this.maxImageHeight,
    required this.images,
    required this.mutedColor,
    required this.isFirst,
    this.onImageDimensionResolved,
    this.chapterIndex,
    this.blockIndex,
    this.selectionTracker,
    this.blockHighlightRanges = const [],
    this.speechHighlightRange,
  });

  final ReflowBlock block;
  final ReflowTypography type;
  final double width;
  final double maxImageHeight;
  final ReflowBookImageCache images;
  final Color mutedColor;
  final bool isFirst;
  final VoidCallback? onImageDimensionResolved;
  final int? chapterIndex;
  final int? blockIndex;
  final ReflowSelectionTracker? selectionTracker;
  final List<({int start, int end})> blockHighlightRanges;
  final ({int start, int end})? speechHighlightRange;

  @override
  Widget build(BuildContext context) {
    final b = block;
    final gap = isFirst ? 0.0 : type.spaceBefore(b);
    final Widget child;
    var isTextBlock = false;

    switch (b) {
      case ReflowHeadingBlock():
      case ReflowParagraphBlock():
        isTextBlock = true;
        final left = type.insetOf(b, width);
        final right = type.rightInsetOf(b, width);
        final availW = math.max(40.0, width - left - right);

        Widget inner;
        if (type.boxStyleOf(b)?.hasVisualBox ?? false) {
          inner = ReflowDecoratedBoxBlock(
            block: b,
            type: type,
            availableWidth: availW,
            images: images,
            mutedColor: mutedColor,
            onImageDimensionResolved: onImageDimensionResolved,
            chapterIndex: chapterIndex,
            blockIndex: blockIndex,
            selectionTracker: selectionTracker,
            blockHighlightRanges: blockHighlightRanges,
            speechHighlightRange: speechHighlightRange,
          );
        } else {
          inner = ReflowRichBlock(
            block: b,
            type: type,
            images: images,
            mutedColor: mutedColor,
            maxColumnWidth: availW,
            onImageDimensionResolved: onImageDimensionResolved,
            chapterIndex: chapterIndex,
            blockIndex: blockIndex,
            selectionTracker: selectionTracker,
            blockHighlightRanges: blockHighlightRanges,
            speechHighlightRange: speechHighlightRange,
          );
        }

        if (b is ReflowParagraphBlock && b.isQuote) {
          child = Padding(
            padding: EdgeInsets.only(
              left: math.max(0.0, left - type.fontSize * 1.4),
              right: right,
            ),
            child: Container(
              padding: EdgeInsets.only(left: type.fontSize * 1.4 - 3),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: mutedColor.withValues(alpha: 0.48),
                    width: 3,
                  ),
                ),
              ),
              child: inner,
            ),
          );
        } else if (left > 0 || right > 0) {
          child = Padding(
            padding: EdgeInsets.only(left: left, right: right),
            child: inner,
          );
        } else {
          child = inner;
        }

      case ReflowImageBlock(:final resourcePath):
        final size = ReflowPaginator.fitImage(
          images.knownSizes[resourcePath],
          Size(width, maxImageHeight),
          block: b,
          baseFontSize: type.fontSize,
        );
        final alignment = switch (b.align) {
          ReflowBlockAlign.left => Alignment.centerLeft,
          ReflowBlockAlign.right => Alignment.centerRight,
          _ => Alignment.center,
        };
        child = SelectionContainer.disabled(
          child: Align(
            alignment: alignment,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: ReflowEmbeddedImage(
                resourcePath: resourcePath,
                images: images,
                mutedColor: mutedColor,
                onDimensionResolved: onImageDimensionResolved,
              ),
            ),
          ),
        );

      case ReflowTableBlock():
        child = ReflowTableBlockView(
          table: b,
          type: type,
          columnWidth: width,
          images: images,
          mutedColor: mutedColor,
          onImageDimensionResolved: onImageDimensionResolved,
        );

      case ReflowDividerBlock():
        child = SizedBox(
          height: type.bodyLineExtent,
          child: ReflowRule(color: mutedColor),
        );
    }

    final contentBox = Padding(
      padding: EdgeInsets.only(top: gap),
      child: SizedBox(width: width, child: child),
    );
    if (isTextBlock && SelectionContainer.maybeOf(context) != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.text,
        child: contentBox,
      );
    }
    return contentBox;
  }
}
