import 'dart:typed_data';

/// Horizontal alignment for reflowable blocks and table cells.
enum ReflowBlockAlign {
  justify,
  left,
  center,
  right,
}

/// Optional CSS box/alignment styling attached to a [ReflowHeadingBlock] or
/// [ReflowParagraphBlock] (pure Dart, zero UI framework imports).
class ReflowBoxStyle {
  const ReflowBoxStyle({
    this.align,
    this.noFirstLineIndent = false,
    this.leftMarginEm = 0.0,
    this.rightMarginEm = 0.0,
    this.leftMarginRatio = 0.0,
    this.rightMarginRatio = 0.0,
    this.widthEm,
    this.widthRatio,
    this.backgroundColorArgb,
    this.borderColorArgb,
    this.borderWidth = 0.0,
    this.borderRadius = 0.0,
    this.isCircularBadge = false,
    this.paddingEm = 0.0,
  });

  final ReflowBlockAlign? align;
  final bool noFirstLineIndent;
  final double leftMarginEm;
  final double rightMarginEm;
  final double leftMarginRatio;
  final double rightMarginRatio;
  final double? widthEm;
  final double? widthRatio;
  final int? backgroundColorArgb;
  final int? borderColorArgb;
  final double borderWidth;
  final double borderRadius;
  final bool isCircularBadge;
  final double paddingEm;

  bool get hasVisualBox =>
      backgroundColorArgb != null ||
      (borderColorArgb != null && borderWidth > 0) ||
      isCircularBadge;
}

/// Inline styled text span (or inline image placeholder) inside a
/// [ReflowHeadingBlock] or [ReflowParagraphBlock].
class ReflowTextRun {
  const ReflowTextRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.small = false,
    this.underline = false,
    this.strikethrough = false,
    this.fontSizeScale = 1.0,
    this.textColorArgb,
    this.bgColorArgb,
    this.inlineImagePath,
    this.inlineImageWidthEm,
    this.inlineImageHeightEm,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool small;
  final bool underline;
  final bool strikethrough;
  final double fontSizeScale;
  final int? textColorArgb;
  final int? bgColorArgb;

  /// When non-null, this run represents an inline image (`\uFFFC` placeholder
  /// in [text]) laid out inline alongside surrounding characters.
  final String? inlineImagePath;
  final double? inlineImageWidthEm;
  final double? inlineImageHeightEm;

  bool get isInlineImage => inlineImagePath != null;

  double get effectiveScale =>
      fontSizeScale != 1.0 ? fontSizeScale : (small ? 0.78 : 1.0);

  bool sameStyle(ReflowTextRun other) =>
      !isInlineImage &&
      !other.isInlineImage &&
      bold == other.bold &&
      italic == other.italic &&
      small == other.small &&
      underline == other.underline &&
      strikethrough == other.strikethrough &&
      fontSizeScale == other.fontSizeScale &&
      textColorArgb == other.textColorArgb &&
      bgColorArgb == other.bgColorArgb;
}

/// Unified pure-Dart document model for reflowable books (EPUB & TXT).
class ReflowTocEntry {
  const ReflowTocEntry({
    required this.title,
    required this.chapterIndex,
    this.anchorId,
    this.depth = 0,
  });

  final String title;
  final int chapterIndex;

  /// Optional HTML element `id` / `name` fragment within [chapterIndex].
  final String? anchorId;
  final int depth;
}

sealed class ReflowBlock {
  const ReflowBlock();
}

final class ReflowHeadingBlock extends ReflowBlock {
  const ReflowHeadingBlock({
    required this.text,
    this.level = 2,
    this.isCentered = false,
    this.runs,
    this.boxStyle,
  });

  final String text;
  final int level;
  final bool isCentered;
  final List<ReflowTextRun>? runs;
  final ReflowBoxStyle? boxStyle;

  List<ReflowTextRun> get effectiveRuns => runs ?? [ReflowTextRun(text)];
}

final class ReflowParagraphBlock extends ReflowBlock {
  const ReflowParagraphBlock({
    required this.text,
    this.isQuote = false,
    this.isPreformatted = false,
    this.isCentered = false,
    this.runs,
    this.boxStyle,
  });

  final String text;
  final bool isQuote;
  final bool isPreformatted;
  final bool isCentered;
  final List<ReflowTextRun>? runs;
  final ReflowBoxStyle? boxStyle;

  List<ReflowTextRun> get effectiveRuns => runs ?? [ReflowTextRun(text)];
}

final class ReflowImageBlock extends ReflowBlock {
  const ReflowImageBlock({
    required this.resourcePath,
    this.altText = '',
    this.align = ReflowBlockAlign.center,
    this.widthRatio,
    this.widthEm,
  });

  final String resourcePath;
  final String altText;
  final ReflowBlockAlign align;
  final double? widthRatio;
  final double? widthEm;
}

final class ReflowDividerBlock extends ReflowBlock {
  const ReflowDividerBlock();
}

/// One cell inside a multi-column [ReflowTableBlock].
class ReflowTableCell {
  const ReflowTableCell({
    required this.blocks,
    this.colSpan = 1,
    this.align = ReflowBlockAlign.left,
    this.backgroundColorArgb,
    this.borderColorArgb,
  });

  final List<ReflowBlock> blocks;
  final int colSpan;
  final ReflowBlockAlign align;
  final int? backgroundColorArgb;
  final int? borderColorArgb;

  String get plainText => blocks
      .map(
        (b) => switch (b) {
          ReflowHeadingBlock(:final text) => text,
          ReflowParagraphBlock(:final text) => text,
          _ => '',
        },
      )
      .where((s) => s.isNotEmpty)
      .join(' ');
}

/// Multi-column table, side-by-side float/flex row, or vertical-rl column group.
final class ReflowTableBlock extends ReflowBlock {
  const ReflowTableBlock({
    required this.rows,
    this.align = ReflowBlockAlign.left,
    this.widthRatio,
    this.hasBorders = false,
    this.isCompactColumns = false,
  });

  final List<List<ReflowTableCell>> rows;
  final ReflowBlockAlign align;
  final double? widthRatio;
  final bool hasBorders;

  /// True when columns should size to intrinsic width (e.g. right-aligned
  /// author signature columns or vertical-rl character columns).
  final bool isCompactColumns;

  String get plainText =>
      rows.expand((r) => r.map((c) => c.plainText)).join(' ');
}

class ReflowChapterContent {
  const ReflowChapterContent({
    required this.chapterIndex,
    required this.title,
    required this.blocks,
    this.anchors = const {},
  });

  final int chapterIndex;
  final String title;
  final List<ReflowBlock> blocks;

  /// Maps HTML `id` / `<a name="...">` fragments to target block indices.
  final Map<String, int> anchors;
}

/// Computes overall book progress `[0.0 .. 1.0]` weighted by chapter byte size
/// so short front-matter or illustration pages do not skew whole-book percentage.
double computeWeightedBookProgress({
  required List<int> chapterWeights,
  required int chapterCount,
  required int chapterIndex,
  required double intraChapterRatio,
}) {
  if (chapterCount <= 0) return 0.0;
  final clampedChapter = chapterIndex.clamp(0, chapterCount - 1);
  final clampedIntra = intraChapterRatio.clamp(0.0, 1.0);

  if (chapterWeights.length != chapterCount) {
    return ((clampedChapter + clampedIntra) / chapterCount).clamp(0.0, 1.0);
  }

  var totalWeight = 0;
  for (final w in chapterWeights) {
    totalWeight += w > 0 ? w : 1;
  }
  if (totalWeight <= 0) {
    return ((clampedChapter + clampedIntra) / chapterCount).clamp(0.0, 1.0);
  }

  var completedBefore = 0;
  for (var i = 0; i < clampedChapter; i++) {
    final w = chapterWeights[i];
    completedBefore += w > 0 ? w : 1;
  }
  final curWeight =
      chapterWeights[clampedChapter] > 0 ? chapterWeights[clampedChapter] : 1;
  return ((completedBefore + curWeight * clampedIntra) / totalWeight)
      .clamp(0.0, 1.0);
}

/// Abstract open handle for a reflowable book (EPUB or TXT).
abstract interface class ReflowBookHandle {
  String get title;
  String? get author;
  String? get detectedEncoding;
  List<ReflowTocEntry> get toc;
  int get chapterCount;

  /// Relative byte/character weight of each chapter for accurate overall progress.
  List<int> get chapterWeights;

  Future<ReflowChapterContent> loadChapter(int chapterIndex);

  Future<Uint8List?> loadResourceBytes(String resourcePath);

  Future<void> close();
}
