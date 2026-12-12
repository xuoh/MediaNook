import 'package:path/path.dart' as p;

import '../../domain/entities/media_enums.dart';
import '../database/app_database.dart';
import '../parsers/nfo_parser.dart';

/// Discovered chapter or video episode during a directory walk.
class ScannedChapterNode {
  const ScannedChapterNode({
    required this.title,
    required this.relativePath,
    required this.containerType,
    required this.sortIndex,
    required this.fileSize,
    required this.fileModifiedAt,
    this.pageCount = 0,
    this.localArtworkPath,
    this.seasonNumber,
    this.episodeNumber,
    this.seasonName,
    this.summary,
    this.manualNumbering = false,
  });

  final String title;
  final String relativePath;
  final ChapterContainerType containerType;
  final int sortIndex;
  final int fileSize;
  final DateTime fileModifiedAt;
  final int pageCount;

  /// Optional sidecar thumbnail (`<ep>-thumb.jpg`, `<ep>-poster.jpg`, `<ep>.jpg`).
  final String? localArtworkPath;

  /// Optional pre-parsed season & episode numbers for TV / Anime videos
  /// (or disc & track numbers for multi-track audio albums).
  final int? seasonNumber;
  final int? episodeNumber;

  /// Optional named season group (e.g. `剧场版`, spin-off folder, or audio disc subfolder).
  final String? seasonName;

  /// Optional track-level artist/subtitle metadata (used by audio tracks).
  final String? summary;
  final bool manualNumbering;

  ScannedChapterNode withSortIndex(int index) => ScannedChapterNode(
    title: title, relativePath: relativePath, containerType: containerType,
    sortIndex: index, fileSize: fileSize, fileModifiedAt: fileModifiedAt,
    pageCount: pageCount, localArtworkPath: localArtworkPath,
    seasonNumber: seasonNumber, episodeNumber: episodeNumber,
    seasonName: seasonName, summary: summary, manualNumbering: manualNumbering,
  );
}

/// Discovered top-level work (comic, book, single video, or video collection).
class ScannedItemNode {
  const ScannedItemNode({
    required this.mediaType,
    required this.subType,
    required this.title,
    required this.relativePath,
    required this.fileSize,
    required this.fileModifiedAt,
    required this.unitCount,
    this.chapters = const [],
    this.localArtworkPath,
    this.localArtworkModifiedMs,
    this.nfo,
    this.videoSeriesPath,
    this.videoSeriesRole,
    this.autoCollectionTitle,
  });

  final MediaType mediaType;
  final MediaSubType subType;
  final String title;
  final String relativePath;
  final int fileSize;
  final DateTime fileModifiedAt;
  final int unitCount;
  final List<ScannedChapterNode> chapters;

  /// Optional sidecar cover/poster (`poster.jpg`, `cover.png`, `<name>-poster.jpg`, etc.).
  final String? localArtworkPath;
  final int? localArtworkModifiedMs;

  /// Optional metadata parsed from a sidecar `.nfo` file.
  final NfoData? nfo;

  /// When a movie-series folder is automatically split into
  /// individual standalone movies, this records the parent folder title so the
  /// scanner can automatically group them into a box-set collection.
  final String? autoCollectionTitle;

  final String? videoSeriesPath;
  final VideoSeriesRole? videoSeriesRole;
}

/// Result of walking a single [MediaSource] root.
class SourceWalkResult {
  const SourceWalkResult({
    required this.items,
    this.failedDirs = const [],
    this.rootError,
  });

  const SourceWalkResult.rootFailed(String error)
      : items = const [],
        failedDirs = const [],
        rootError = error;

  final List<ScannedItemNode> items;
  final List<String> failedDirs;
  final String? rootError;
}

class PlannedItem {
  const PlannedItem({
    required this.node,
    this.existing,
    this.moved = false,
  });

  final ScannedItemNode node;
  final MediaItemsTableData? existing;
  final bool moved;
}

class PlannedChapter {
  const PlannedChapter({
    required this.node,
    this.existing,
    this.moved = false,
  });

  final ScannedChapterNode node;
  final MediaChaptersTableData? existing;
  final bool moved;
}

class SourceScanPlan {
  const SourceScanPlan({
    required this.items,
    required this.softDeleteItemUuids,
    required this.added,
    required this.moved,
  });

  final List<PlannedItem> items;
  final List<String> softDeleteItemUuids;
  final int added;
  final int moved;
}

class ChapterScanPlan {
  const ChapterScanPlan({
    required this.chapters,
    required this.softDeleteChapterUuids,
  });

  final List<PlannedChapter> chapters;
  final List<String> softDeleteChapterUuids;
}

/// Pure reconciliation planner comparing existing DB rows of one source with
/// freshly walked [discovered] nodes.
///
/// 1. Matches by normalized `relativePath` first (resurrecting soft-deleted rows
///    if a file reappears at the exact same path).
/// 2. Protects any vanished active rows residing inside [failedDirs] so
///    unreadable subdirectories never destroy indexed works or reading progress.
/// 3. Pairs vanished active rows with newly discovered ones sharing an
///    unambiguous `(subType, fileSize, fileModifiedAt, unitCount)` content
///    signature so moved or renamed files keep their `uuid`, reading progress,
///    bookmarks, and collection memberships.
SourceScanPlan planSourceScan({
  required List<MediaItemsTableData> existing,
  required List<ScannedItemNode> discovered,
  List<String> failedDirs = const [],
  Map<String, String> renamed = const {},
}) {
  final activeByPath = <String, MediaItemsTableData>{};
  final deletedByPath = <String, MediaItemsTableData>{};
  final gone = <String, MediaItemsTableData>{};

  for (final row in existing) {
    final key = _normPath(
      renamed[_normPath(row.relativePath)] ?? row.relativePath,
    );
    if (row.isDeleted) {
      deletedByPath[key] = row;
    } else {
      activeByPath[key] = row;
      gone[row.uuid] = row;
    }
  }

  final matched = <ScannedItemNode, MediaItemsTableData>{};
  final fresh = <ScannedItemNode>[];

  // Pass 1: Match active items by normalized relative path.
  for (final node in discovered) {
    final key = _normPath(node.relativePath);
    final active = activeByPath[key];
    if (active != null) {
      matched[node] = active;
      gone.remove(active.uuid);
    } else {
      fresh.add(node);
    }
  }

  // Protect items inside unreadable subdirectories.
  if (failedDirs.isNotEmpty && gone.isNotEmpty) {
    final normFailed = failedDirs.map(_normPath).toList();
    final protectedIds = <String>[
      for (final item in gone.values)
        if (normFailed.any((dir) => _isWithin(_normPath(item.relativePath), dir)))
          item.uuid,
    ];
    for (final id in protectedIds) {
      gone.remove(id);
    }
  }

  // A folder containing one video is indexed by its file path. When a
  // second episode arrives the folder becomes the work. Reuse the sole
  // matching file's identity before considering moves by signature.
  fresh.removeWhere((node) {
    if (node.subType != MediaSubType.videoCollection) return false;
    MediaItemsTableData? single;
    for (final chapter in node.chapters) {
      final old = activeByPath[_normPath(chapter.relativePath)];
      if (old == null ||
          old.subType != MediaSubType.videoSingle.value ||
          !gone.containsKey(old.uuid)) {
        continue;
      }
      if (single != null) return false;
      single = old;
    }
    if (single == null) return false;
    matched[node] = single;
    gone.remove(single.uuid);
    return true;
  });

  // Pass 2: Pair vanished active works with fresh ones by content signature.
  final movedNodes = <ScannedItemNode>{};
  if (fresh.isNotEmpty && gone.isNotEmpty) {
    final goneBySig = <String, List<MediaItemsTableData>>{};
    for (final row in gone.values) {
      final sig = computeItemSignature(
        row.subType,
        row.fileSize,
        row.fileModifiedAt,
        row.unitCount,
      );
      if (sig != null) {
        goneBySig.putIfAbsent(sig, () => []).add(row);
      }
    }

    final freshBySig = <String, List<ScannedItemNode>>{};
    for (final node in fresh) {
      final sig = computeItemSignature(
        node.subType.value,
        node.fileSize,
        node.fileModifiedAt.millisecondsSinceEpoch,
        node.unitCount,
      );
      if (sig != null && goneBySig.containsKey(sig)) {
        freshBySig.putIfAbsent(sig, () => []).add(node);
      }
    }

    void pair(ScannedItemNode node, MediaItemsTableData row) {
      matched[node] = row;
      movedNodes.add(node);
      gone.remove(row.uuid);
    }

    freshBySig.forEach((sig, nodes) {
      final rows = goneBySig[sig]!;
      // Prefer exact leaf filename matches first (e.g. parent folder renamed/moved).
      for (final node in [...nodes]) {
        final nodeBase = _leafName(node.relativePath);
        final sameName =
            rows.where((r) => _leafName(r.relativePath) == nodeBase).toList();
        final rivals =
            nodes.where((n) => _leafName(n.relativePath) == nodeBase).toList();
        if (sameName.length == 1 && rivals.length == 1) {
          pair(node, sameName.single);
          nodes.remove(node);
          rows.remove(sameName.single);
        }
      }
      // Otherwise pair when unambiguous (1 vanished, 1 fresh).
      if (nodes.length == 1 && rows.length == 1) {
        pair(nodes.single, rows.single);
      }
    });
  }

  // Pass 3: Resurrect soft-deleted rows at the exact path if still unmatched,
  // and assemble the final plan.
  var added = 0;
  final planned = <PlannedItem>[];
  for (final node in discovered) {
    var row = matched[node];
    final isMoved = movedNodes.contains(node);
    if (row == null) {
      final resurrected = deletedByPath[_normPath(node.relativePath)];
      if (resurrected != null) {
        row = resurrected;
      }
      added++;
    }
    planned.add(PlannedItem(node: node, existing: row, moved: isMoved));
  }

  return SourceScanPlan(
    items: planned,
    softDeleteItemUuids: gone.keys.toList(),
    added: added,
    moved: movedNodes.length,
  );
}

/// Pure reconciliation planner for chapters / episodes belonging to one item.
ChapterScanPlan planChapterScan({
  required List<MediaChaptersTableData> existing,
  required List<ScannedChapterNode> discovered,
  List<String> failedDirs = const [],
  Map<String, String> renamed = const {},
}) {
  final activeByPath = <String, MediaChaptersTableData>{};
  final deletedByPath = <String, MediaChaptersTableData>{};
  final gone = <String, MediaChaptersTableData>{};

  for (final row in existing) {
    final key = _normPath(
      renamed[_normPath(row.relativePath)] ?? row.relativePath,
    );
    if (row.isDeleted) {
      deletedByPath[key] = row;
    } else {
      activeByPath[key] = row;
      gone[row.uuid] = row;
    }
  }

  final matched = <ScannedChapterNode, MediaChaptersTableData>{};
  final fresh = <ScannedChapterNode>[];

  for (final node in discovered) {
    final key = _normPath(node.relativePath);
    final active = activeByPath[key];
    if (active != null) {
      matched[node] = active;
      gone.remove(active.uuid);
    } else {
      fresh.add(node);
    }
  }

  if (failedDirs.isNotEmpty && gone.isNotEmpty) {
    final normFailed = failedDirs.map(_normPath).toList();
    final protectedIds = <String>[
      for (final row in gone.values)
        if (normFailed.any((dir) => _isWithin(_normPath(row.relativePath), dir)))
          row.uuid,
    ];
    for (final id in protectedIds) {
      gone.remove(id);
    }
  }

  final movedNodes = <ScannedChapterNode>{};
  if (fresh.isNotEmpty && gone.isNotEmpty) {
    final goneBySig = <String, List<MediaChaptersTableData>>{};
    for (final row in gone.values) {
      final sig = _chapterSignature(
        row.containerType,
        row.fileSize,
        row.fileModifiedAt,
        row.pageCount,
      );
      if (sig != null) {
        goneBySig.putIfAbsent(sig, () => []).add(row);
      }
    }

    final freshBySig = <String, List<ScannedChapterNode>>{};
    for (final node in fresh) {
      final sig = _chapterSignature(
        node.containerType.value,
        node.fileSize,
        node.fileModifiedAt.millisecondsSinceEpoch,
        node.pageCount,
      );
      if (sig != null && goneBySig.containsKey(sig)) {
        freshBySig.putIfAbsent(sig, () => []).add(node);
      }
    }

    void pair(ScannedChapterNode node, MediaChaptersTableData row) {
      matched[node] = row;
      movedNodes.add(node);
      gone.remove(row.uuid);
    }

    freshBySig.forEach((sig, nodes) {
      final rows = goneBySig[sig]!;
      for (final node in [...nodes]) {
        final nodeBase = _leafName(node.relativePath);
        final sameName =
            rows.where((r) => _leafName(r.relativePath) == nodeBase).toList();
        final rivals =
            nodes.where((n) => _leafName(n.relativePath) == nodeBase).toList();
        if (sameName.length == 1 && rivals.length == 1) {
          pair(node, sameName.single);
          nodes.remove(node);
          rows.remove(sameName.single);
        }
      }
      if (nodes.length == 1 && rows.length == 1) {
        pair(nodes.single, rows.single);
      }
    });
  }

  final planned = <PlannedChapter>[];
  for (final node in discovered) {
    final row = matched[node] ?? deletedByPath[_normPath(node.relativePath)];
    planned.add(
      PlannedChapter(
        node: node,
        existing: row,
        moved: movedNodes.contains(node),
      ),
    );
  }

  return ChapterScanPlan(
    chapters: planned,
    softDeleteChapterUuids: gone.keys.toList(),
  );
}

String _normPath(String path) =>
    path.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '').toLowerCase();

String _leafName(String path) =>
    p.posix.basename(path.replaceAll('\\', '/')).toLowerCase();

bool _isWithin(String relPath, String dir) =>
    relPath == dir || relPath.startsWith('$dir/');

String? computeItemSignature(
  String subType,
  int fileSize,
  int modifiedMs,
  int unitCount,
) {
  if (modifiedMs <= 0) return null;
  if (subType == MediaSubType.comicSeries.value ||
      subType == MediaSubType.videoCollection.value) {
    if (unitCount <= 0 && fileSize <= 0) return null;
    return '$subType:u$unitCount:s$fileSize:m$modifiedMs';
  }
  if (fileSize <= 0) return null;
  return '$subType:s$fileSize:m$modifiedMs';
}

String? _chapterSignature(
  String containerType,
  int fileSize,
  int modifiedMs,
  int pageCount,
) {
  if (modifiedMs <= 0) return null;
  if (containerType == ChapterContainerType.folder.value) {
    return pageCount > 0 ? '$containerType:p$pageCount:m$modifiedMs' : null;
  }
  return fileSize > 0 ? '$containerType:s$fileSize:m$modifiedMs' : null;
}
