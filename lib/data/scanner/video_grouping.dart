import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/video_grouping_change.dart';
import '../database/app_database.dart';
import 'scan_plan.dart';

class VideoGrouping {
  VideoGrouping(this.source, this.files);
  final String source;
  final Map<String, VideoAssignment> files;
  final _samples = <String, String>{};
  final renamed = <String, String>{};
  bool dirty = false;

  static String key(String source) => 'video.grouping.v1.$source';

  static Future<VideoGrouping> load(AppDatabase db, String source) async {
    final pref = await (db.select(
      db.appPreferencesTable,
    )..where((row) => row.key.equals(key(source)))).getSingleOrNull();
    final json = jsonDecode(pref?.valueJson ?? '{}') as Map<String, dynamic>;
    final grouping = VideoGrouping(source, {
      for (final entry in json.entries)
        entry.key: VideoAssignment.fromJson(
          entry.value as Map<String, dynamic>,
        ),
    });
    for (final entry in json.entries) {
      final sample = entry.value['sample'];
      if (sample is String) grouping._samples[entry.key] = sample;
    }
    return grouping;
  }

  Future<void> save(AppDatabase db, int now) async {
    await db
        .into(db.appPreferencesTable)
        .insertOnConflictUpdate(
          AppPreferencesTableCompanion.insert(
            key: key(source),
            valueJson: jsonEncode({
              for (final e in files.entries)
                e.key: {...e.value.toJson(), 'sample': _samples[e.key]},
            }),
            updatedAt: now,
          ),
        );
  }

  static Future<String?> _fingerprint(
    MediaFileSource fs,
    String root,
    String path,
  ) async {
    RandomAccessByteSource? input;
    try {
      input = await fs.openRandomAccess(root, path);
      if (input.length <= 0) return null;
      final size = math.min(input.length, 16384);
      final end = input.length - size;
      final data = <int>[];
      for (final start in {0, end ~/ 2, end}) {
        final chunk = await input.readRange(start, size);
        if (chunk.length != size) return null;
        data.addAll(chunk);
      }
      return '${input.length}:${sha256.convert(data)}';
    } catch (_) {
      return null;
    } finally {
      await input?.close();
    }
  }

  /// Only move a lock when both the missing file and its replacement are
  /// unique. Older locks lack a content sample until the first complete scan.
  Future<void> reconcilePaths(
    MediaFileSource fs,
    String root,
    List<ScannedItemNode> scanned,
    Iterable<MediaChaptersTableData> previous,
  ) async {
    if (files.isEmpty) return;
    final current = {
      for (final work in scanned)
        for (final ch in work.chapters) ch.relativePath.toLowerCase(): ch,
    };
    final old = {
      for (final ch in previous)
        if (!ch.isDeleted) ch.relativePath.toLowerCase(): ch,
    };
    final fresh = <int, List<ScannedChapterNode>>{};
    for (final e in current.entries) {
      if (!old.containsKey(e.key) && !files.containsKey(e.key)) {
        (fresh[e.value.fileSize] ??= []).add(e.value);
      }
    }
    final samples = <String, String?>{};
    Future<String?> sample(ScannedChapterNode ch) async {
      final key = ch.relativePath.toLowerCase();
      if (!samples.containsKey(key)) {
        samples[key] = await _fingerprint(fs, root, ch.relativePath);
      }
      return samples[key];
    }

    final missingByStat = <(int, int), int>{};
    for (final entry in old.entries) {
      if (current.containsKey(entry.key)) continue;
      final stat = (entry.value.fileSize, entry.value.fileModifiedAt);
      missingByStat[stat] = (missingByStat[stat] ?? 0) + 1;
    }
    final matches = <String, List<String>>{};
    for (final key in files.keys) {
      final ch = current[key];
      final prior = old[key];
      if (ch != null) {
        if (_samples[key] == null ||
            prior?.fileSize != ch.fileSize ||
            prior?.fileModifiedAt != ch.fileModifiedAt.millisecondsSinceEpoch) {
          final value = await sample(ch);
          if (value != null) {
            _samples[key] = value;
            dirty = true;
          }
        }
        continue;
      }
      final saved = _samples[key];
      final size = saved == null
          ? prior?.fileSize
          : int.tryParse(saved.split(':').first);
      if (size == null || size <= 0) continue;
      for (final candidate in fresh[size] ?? const <ScannedChapterNode>[]) {
        if (saved != null) {
          if (await sample(candidate) != saved) continue;
        } else if (prior == null ||
            prior.fileModifiedAt <= 0 ||
            missingByStat[(prior.fileSize, prior.fileModifiedAt)] != 1 ||
            prior.fileModifiedAt !=
                candidate.fileModifiedAt.millisecondsSinceEpoch) {
          continue;
        }
        (matches[key] ??= []).add(candidate.relativePath);
      }
    }
    final counts = <String, int>{};
    for (final path in matches.values.expand((v) => v)) {
      counts[path] = (counts[path] ?? 0) + 1;
    }
    for (final entry in matches.entries) {
      if (entry.value.length != 1 || counts[entry.value.single] != 1) continue;
      final path = entry.value.single;
      renamed[entry.key] = path;
      final hash =
          _samples.remove(entry.key) ??
          await sample(current[path.toLowerCase()]!);
      if (hash != null) _samples[path.toLowerCase()] = hash;
    }
    if (renamed.isEmpty) return;
    dirty = true;
    String moved(String path) => renamed[path.toLowerCase()] ?? path;
    final updated = {
      for (final e in files.entries)
        moved(e.key).toLowerCase(): VideoAssignment(
          owner: moved(e.value.owner),
          series: moved(e.value.series),
          title: e.value.title,
          role: e.value.role,
          single: e.value.single,
          season: e.value.season,
          episode: e.value.episode,
        ),
    };
    files
      ..clear()
      ..addAll(updated);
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
