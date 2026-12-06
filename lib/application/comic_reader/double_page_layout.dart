/// Pure Dart double-page comic spread pairing engine supporting:
/// - LTR (Left-to-Right) and RTL (Japanese Manga Right-to-Left)
/// - Separate cover page offset (page 0 displayed solo)
/// - Automatic single-spread display for wide double-page illustrations
class ComicSpread {
  const ComicSpread({
    this.leftPageIndex,
    this.rightPageIndex,
    required this.primaryPageIndex,
  });

  /// Visual left page index (null if single spread or empty slot).
  final int? leftPageIndex;

  /// Visual right page index (null if single spread or empty slot).
  final int? rightPageIndex;

  /// Canonical lowest page index contained in this spread (for progress tracking).
  final int primaryPageIndex;

  bool get isSingle => leftPageIndex == null || rightPageIndex == null;

  int get singlePageIndex => leftPageIndex ?? rightPageIndex ?? primaryPageIndex;

  List<int> get pageIndices => [
        ?leftPageIndex,
        ?rightPageIndex,
      ];

  bool containsPage(int pageIndex) =>
      leftPageIndex == pageIndex || rightPageIndex == pageIndex;
}

class ComicSpreadLayout {
  const ComicSpreadLayout._();

  static List<ComicSpread> buildSpreads({
    required int pageCount,
    required bool separateCoverPage,
    required bool autoSingleWideSpread,
    required bool isRtl,
    required bool Function(int pageIndex) isWidePage,
  }) {
    if (pageCount <= 0) return const [];

    final spreads = <ComicSpread>[];
    var i = 0;

    if (separateCoverPage) {
      spreads.add(
        ComicSpread(
          leftPageIndex: 0,
          rightPageIndex: null,
          primaryPageIndex: 0,
        ),
      );
      i = 1;
    }

    while (i < pageCount) {
      final currentWide = autoSingleWideSpread && isWidePage(i);
      if (currentWide || i + 1 >= pageCount) {
        spreads.add(
          ComicSpread(
            leftPageIndex: i,
            rightPageIndex: null,
            primaryPageIndex: i,
          ),
        );
        i += 1;
        continue;
      }

      final nextWide = autoSingleWideSpread && isWidePage(i + 1);
      if (nextWide) {
        // Keep current page solo so the next wide spread gets its own full screen
        spreads.add(
          ComicSpread(
            leftPageIndex: i,
            rightPageIndex: null,
            primaryPageIndex: i,
          ),
        );
        i += 1;
        continue;
      }

      // Pair (i, i + 1) according to reading direction
      if (isRtl) {
        // Manga RTL: earlier page `i` is on the RIGHT, later page `i+1` on the LEFT
        spreads.add(
          ComicSpread(
            leftPageIndex: i + 1,
            rightPageIndex: i,
            primaryPageIndex: i,
          ),
        );
      } else {
        // Western/Chinese LTR: earlier page `i` is on the LEFT, later page `i+1` on the RIGHT
        spreads.add(
          ComicSpread(
            leftPageIndex: i,
            rightPageIndex: i + 1,
            primaryPageIndex: i,
          ),
        );
      }
      i += 2;
    }

    return spreads;
  }

  static int findSpreadIndexForPage(List<ComicSpread> spreads, int pageIndex) {
    for (var i = 0; i < spreads.length; i++) {
      if (spreads[i].containsPage(pageIndex)) return i;
    }
    return 0;
  }
}
