import 'dart:convert';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/video_grouping_change.dart';
import '../database/app_database.dart';
import 'scan_plan.dart';

class VideoGrouping {
  VideoGrouping(this.source, this.files);
  final String source;
  final Map<String, VideoAssignment> files;

  static String key(String source) => 'video.grouping.v1.$source';

  static Future<VideoGrouping> load(AppDatabase db, String source) async {
    final pref = await (db.select(
      db.appPreferencesTable,
    )..where((row) => row.key.equals(key(source)))).getSingleOrNull();
    final json = jsonDecode(pref?.valueJson ?? '{}') as Map<String, dynamic>;
    return VideoGrouping(source, {
      for (final entry in json.entries)
        entry.key: VideoAssignment.fromJson(
          entry.value as Map<String, dynamic>,
        ),
    });
  }

  Future<void> save(AppDatabase db, int now) async {
    await db
        .into(db.appPreferencesTable)
        .insertOnConflictUpdate(
          AppPreferencesTableCompanion.insert(
            key: key(source),
            valueJson: jsonEncode(files),
            updatedAt: now,
          ),
        );
  }

  void edit(VideoGroupingChange change, List<ScannedItemNode> scanned) {
    if (change.reset) {
      files.removeWhere((_, value) => value.series == change.series);
      return;
    }
    final available = {
      for (final item in scanned)
        for (final child in item.chapters) child.relativePath.toLowerCase(),
    };
    if (change.assignments.isEmpty ||
        change.assignments.keys.any(
          (file) => !available.contains(file.toLowerCase()),
        )) {
      throw StateError('Video files changed while editing');
    }
    for (final entry in change.assignments.entries) {
      files[entry.key.toLowerCase()] = entry.value;
    }
  }

  List<ScannedItemNode> apply(List<ScannedItemNode> scanned) {
    if (files.isEmpty) return scanned;
    final original = {for (final n in scanned) n.relativePath: n};
    final buckets = <String, List<ScannedChapterNode>>{};
    final overrides = <String, VideoAssignment>{};
    final affected = <String>{};
    for (final node in scanned) {
      for (final c in node.chapters) {
        final rule = files[c.relativePath.toLowerCase()];
        final path = rule?.owner ?? node.relativePath;
        if (rule != null) {
          affected.add(node.relativePath);
          affected.add(path);
          overrides[path] = rule;
        }
        (buckets[path] ??= []).add(c);
      }
    }
    final output = <ScannedItemNode>[
      for (final node in scanned)
        if (node.chapters.isEmpty && !buckets.containsKey(node.relativePath))
          node,
    ];
    for (final entry in buckets.entries) {
      final path = entry.key;
      final base = original[path];
      final spec = overrides[path];
      if (!affected.contains(path) && base != null) {
        output.add(base);
        continue;
      }
      final chapters = <ScannedChapterNode>[];
      for (final c in entry.value) {
        final rule = files[c.relativePath.toLowerCase()];
        final film = spec?.role == VideoSeriesRole.movie;
        chapters.add(
          ScannedChapterNode(
            title: c.title,
            relativePath: c.relativePath,
            containerType: c.containerType,
            sortIndex: chapters.length,
            fileSize: c.fileSize,
            fileModifiedAt: c.fileModifiedAt,
            localArtworkPath: c.localArtworkPath,
            seasonNumber: film ? null : rule?.season ?? c.seasonNumber,
            seasonName: film || rule?.season != null ? null : c.seasonName,
            episodeNumber: film ? null : rule?.episode ?? c.episodeNumber,
            summary: c.summary,
            manualNumbering: rule?.season != null,
          ),
        );
      }
      final single =
          chapters.length == 1 &&
          (spec?.single ?? (base?.subType == MediaSubType.videoSingle));
      if (!single && chapters.any((c) => c.manualNumbering)) {
        chapters.sort((a, b) {
          int season(ScannedChapterNode c) =>
              c.seasonNumber == 0 ? 9999 : c.seasonNumber ?? 1;
          final bySeason = season(a).compareTo(season(b));
          if (bySeason != 0) return bySeason;
          final byNumber = (a.episodeNumber ?? a.sortIndex + 1).compareTo(
            b.episodeNumber ?? b.sortIndex + 1,
          );
          return byNumber != 0 ? byNumber : a.sortIndex.compareTo(b.sortIndex);
        });
      }
      output.add(
        ScannedItemNode(
          mediaType: MediaType.video,
          subType: single
              ? MediaSubType.videoSingle
              : MediaSubType.videoCollection,
          title: spec?.title ?? base!.title,
          relativePath: path,
          fileSize: chapters.fold(0, (sum, c) => sum + c.fileSize),
          fileModifiedAt: chapters
              .map((c) => c.fileModifiedAt)
              .reduce((a, b) => a.isAfter(b) ? a : b),
          unitCount: chapters.length,
          chapters: [for (final (i, c) in chapters.indexed) c.withSortIndex(i)],
          nfo: base?.nfo,
          autoCollectionTitle: base?.autoCollectionTitle,
          localArtworkPath: base?.localArtworkPath,
          localArtworkModifiedMs: base?.localArtworkModifiedMs,
          videoSeriesPath: spec?.series ?? base?.videoSeriesPath,
          videoSeriesRole: spec?.role ?? base?.videoSeriesRole,
        ),
      );
    }
    return output;
  }
}
