import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/media_enums.dart';
import '../database/app_database.dart';
import '../database/video_playlist.dart';
import 'scan_plan.dart';

/// Route existing chapter rows into their new scan plans before the ordinary
/// per-work planner tries to match additions and removals by file signature.
VideoSeriesMigration planVideoSeriesMigration(
  List<PlannedItem> plan,
  Map<ScannedItemNode, String> itemIds,
  List<MediaItemsTableData> existing,
  Map<String, List<MediaChaptersTableData>> chaptersByItem,
) {
  final split = VideoSeriesMigration();
  // Rebuild standalone checkpoints against the new playlist even if
  // this series has no related films or spin-offs.
  for (final item in plan) {
    if (item.node.subType == MediaSubType.videoCollection &&
        item.existing?.subType == MediaSubType.videoSingle.value) {
      split.originalOwners.add(item.existing!.uuid);
    }
  }
  // Match the actual owner of each file, including reverse moves after
  // unlocking and merges between previously unrelated directories.
  if (!plan.any((p) => p.node.mediaType == MediaType.video)) return split;
  final owners = {for (final item in existing) item.uuid: item};
  final active = <String, MediaChaptersTableData>{};
  final deleted = <String, MediaChaptersTableData>{};
  for (final chapters in chaptersByItem.values) {
    for (final ch in chapters) {
      final index = ch.isDeleted || owners[ch.mediaItemUuid]?.isDeleted == true
          ? deleted
          : active;
      index[ch.relativePath.toLowerCase()] = ch;
    }
  }
  final transferred = <String>{};
  final pathsByTarget = <String, Set<String>>{};
  for (final item in plan) {
    final node = item.node;
    final target = itemIds[node]!;
    for (final child in node.chapters) {
      final file = child.relativePath.toLowerCase();
      final old = active[file] ?? deleted[file];
      if (old == null || old.mediaItemUuid == target) continue;
      final parent = owners[old.mediaItemUuid];
      if (parent == null) continue;
      if (node.videoSeriesPath == null && parent.videoSeriesPath == null) {
        continue;
      }
      final destination = chaptersByItem.putIfAbsent(target, () => []);
      final paths = pathsByTarget.putIfAbsent(
        target,
        () => {
          for (final ch in destination)
            if (!ch.isDeleted) ch.relativePath.toLowerCase(),
        },
      );
      if (!paths.add(file)) continue;
      split.destinations[old.uuid] = target;
      split.originalOwners.add(parent.uuid);
      if (item.existing != null) split.originalOwners.add(target);
      if (item.existing == null) {
        split.inheritedStatus[target] = parent.shelfStatus;
      }
      destination.add(old);
      transferred.add(old.uuid);
    }
  }
  for (final owner in split.originalOwners) {
    chaptersByItem[owner]?.removeWhere(
      (ch) =>
          transferred.contains(ch.uuid) && split.destinations[ch.uuid] != owner,
    );
  }
  return split;
}

class VideoSeriesMigration {
  final destinations = <String, String>{};
  final originalOwners = <String>{};
  final inheritedStatus = <String, String>{};

  final _movedWorkCheckpoints = <String>{};

  /// Some older libraries only have the per-work resume record. Materialize
  /// it before changing ownership, keeping any newer per-episode checkpoint.
  Future<void> captureWorkProgress(AppDatabase db) async {
    for (final owner in originalOwners) {
      final work =
          await (db.select(db.readingProgressTable)..where(
                (t) =>
                    t.mediaItemUuid.equals(owner) & t.isDeleted.equals(false),
              ))
              .getSingleOrNull();
      if (work == null) continue;
      String? title;
      double fraction = work.scrollFraction;
      try {
        final locator = jsonDecode(work.locatorJson ?? 'null');
        if (locator is Map) {
          if (locator['episodeTitle'] is String) {
            title = locator['episodeTitle'] as String;
          }
          final duration = locator['durationMs'];
          final position = locator['positionMs'];
          if (duration is num && duration > 0 && position is num) {
            fraction = (position / duration).clamp(0.0, 1.0);
          }
        }
      } on FormatException {
        // Legacy checkpoints may have only a playlist index and fraction.
      }
      var chapter = work.chapterUuid;
      if (chapter == null) {
        final oldPlaylist = await storedVideoPlaylist(db, owner);
        final matches = oldPlaylist.where((ch) => ch.title == title);
        chapter = matches.length == 1
            ? matches.first.uuid
            : oldPlaylist.elementAtOrNull(work.pageIndex)?.uuid;
      }
      if (chapter == null) continue;
      if (destinations.containsKey(chapter)) _movedWorkCheckpoints.add(owner);
      final checkpoint =
          await (db.select(db.chapterReadingProgressTable)..where(
                (t) =>
                    t.mediaItemUuid.equals(owner) &
                    t.chapterUuid.equals(chapter!),
              ))
              .getSingleOrNull();
      if (checkpoint != null && checkpoint.updatedAt >= work.updatedAt) {
        continue;
      }
      await db
          .into(db.chapterReadingProgressTable)
          .insertOnConflictUpdate(
            ChapterReadingProgressTableCompanion.insert(
              uuid: checkpoint?.uuid ?? const Uuid().v4(),
              mediaItemUuid: owner,
              chapterUuid: chapter,
              pageIndex: Value(work.pageIndex),
              totalPages: Value(work.totalPages),
              scrollFraction: Value(fraction),
              progressRatio: Value(fraction),
              locatorJson: Value(work.locatorJson),
              lastReadAt: work.lastReadAt,
              createdAt: work.createdAt,
              updatedAt: work.updatedAt,
              isDeleted: const Value(false),
            ),
          );
    }
  }

  Future<void> moveProgress(AppDatabase db, int now) async {
    for (final entry in destinations.entries) {
      await (db.update(db.chapterReadingProgressTable)..where(
            (t) =>
                t.chapterUuid.equals(entry.key) &
                t.mediaItemUuid.isIn(originalOwners),
          ))
          .write(
            ChapterReadingProgressTableCompanion(
              mediaItemUuid: Value(entry.value),
            ),
          );
      await (db.update(db.bookmarksTable)
            ..where((t) => t.chapterUuid.equals(entry.key)))
          .write(BookmarksTableCompanion(mediaItemUuid: Value(entry.value)));
    }
    for (final owner in {...originalOwners, ...destinations.values}) {
      final chapters = await storedVideoPlaylist(db, owner);
      final checkpoints =
          await (db.select(db.chapterReadingProgressTable)
                ..where(
                  (t) =>
                      t.mediaItemUuid.equals(owner) & t.isDeleted.equals(false),
                )
                ..orderBy([
                  (t) => OrderingTerm.desc(t.lastReadAt),
                  (t) => OrderingTerm.desc(t.updatedAt),
                ]))
              .get();
      final indexes = {
        for (var i = 0; i < chapters.length; i++) chapters[i].uuid: i,
      };
      final workTable = db.readingProgressTable;
      final work = await (db.select(
        workTable,
      )..where((t) => t.mediaItemUuid.equals(owner))).getSingleOrNull();
      final playable = checkpoints.where(
        (p) => indexes.containsKey(p.chapterUuid),
      );
      final newest = playable.firstOrNull;
      final latest =
          playable
              .where(
                (p) =>
                    p.chapterUuid == work?.chapterUuid &&
                    p.lastReadAt == newest?.lastReadAt &&
                    p.updatedAt == newest?.updatedAt,
              )
              .firstOrNull ??
          newest;
      for (final cp in checkpoints) {
        final index = indexes[cp.chapterUuid];
        if (index == null) continue;
        await (db.update(
          db.chapterReadingProgressTable,
        )..where((t) => t.uuid.equals(cp.uuid))).write(
          ChapterReadingProgressTableCompanion(
            pageIndex: Value(index),
            totalPages: Value(chapters.length),
          ),
        );
      }
      if (latest == null) {
        if (work == null || !_movedWorkCheckpoints.contains(owner)) continue;
        await (db.update(
          workTable,
        )..where((t) => t.uuid.equals(work.uuid))).write(
          ReadingProgressTableCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
          ),
        );
      } else {
        final index = indexes[latest.chapterUuid]!;
        await db
            .into(workTable)
            .insertOnConflictUpdate(
              ReadingProgressTableCompanion.insert(
                uuid: work?.uuid ?? const Uuid().v4(),
                mediaItemUuid: owner,
                chapterUuid: Value(latest.chapterUuid),
                pageIndex: Value(index),
                totalPages: Value(chapters.length),
                scrollFraction: Value(latest.scrollFraction),
                progressRatio: Value(
                  (index + latest.progressRatio) / chapters.length,
                ),
                locatorJson: Value(latest.locatorJson),
                lastReadAt: latest.lastReadAt,
                createdAt: work?.createdAt ?? latest.createdAt,
                updatedAt: now,
                isDeleted: const Value(false),
              ),
            );
      }
      await (db.update(
        db.mediaItemsTable,
      )..where((t) => t.uuid.equals(owner))).write(
        MediaItemsTableCompanion(lastOpenedAt: Value(latest?.lastReadAt)),
      );
    }
  }
}
