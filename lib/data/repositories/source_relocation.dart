import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/media_source.dart';
import '../database/app_database.dart';

class RootPreview {
  const RootPreview(
    this.source,
    this.target,
    this.total,
    this.exact,
    this.changed,
    this.missing,
    this.snapshot,
    this.targetFiles,
    this.found,
  );
  final MediaSource source;
  final String target;
  final int total;
  final int exact;
  final List<String> changed;
  final List<String> missing;
  final List<(String, String, int, bool)> snapshot;
  final List<(int, DateTime)> targetFiles;
  final int found;
  bool get canApply => total == 0 || found > 0;
  bool get needsReview => changed.isNotEmpty || missing.isNotEmpty;
}

class SourceRelocation {
  SourceRelocation(this.db, this.fs);
  final AppDatabase db;
  final MediaFileSource fs;

  Future<bool> reachable(String root) async {
    try {
      final stat = await fs.stat(root, '');
      return stat.exists && stat.isDirectory;
    } catch (_) {
      return false;
    }
  }

  Future<List<(String, String, int, bool)>> _snapshot(
    MediaSource source,
  ) async {
    final works = db.mediaItemsTable;
    final chapters = db.mediaChaptersTable;
    final query =
        db.select(works).join([
            leftOuterJoin(
              chapters,
              chapters.mediaItemUuid.equalsExp(works.uuid) &
                  chapters.isDeleted.equals(false),
            ),
          ])
          ..where(
            works.sourceUuid.equals(source.uuid) &
                works.isDeleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.asc(works.uuid),
            OrderingTerm.asc(chapters.uuid),
          ]);
    final rows = await query.get();
    final result = <(String, String, int, bool)>[];
    for (final row in rows) {
      final work = row.readTable(works);
      final ch = row.readTableOrNull(chapters);
      result.add((
        work.uuid,
        ch?.relativePath ?? work.relativePath,
        ch?.fileSize ?? work.fileSize,
        ch?.containerType == 'folder',
      ));
    }
    if (result.isEmpty) {
      for (final file in source.includedFiles) {
        result.add((file, file, 0, false));
      }
    }
    return result;
  }

  Future<RootPreview> preview(MediaSource source, String path) async {
    final target = p.normalize(path);
    if (!p.isAbsolute(target) ||
        p.equals(p.normalize(source.rootPath), target) ||
        !await reachable(target)) {
      throw StateError('invalid root');
    }
    final rows = await _snapshot(source);
    final missing = <String>[], changed = <String>[];
    final targetFiles = <(int, DateTime)>[];
    final all = <String>{}, issues = <String>{}, found = <String>{};
    for (final (id, relative, size, folder) in rows) {
      all.add(id);
      if (p.isAbsolute(relative) || p.split(relative).contains('..')) {
        throw StateError('invalid path');
      }
      try {
        final stat = await fs.stat(target, relative);
        if (!stat.exists || stat.isDirectory != folder) {
          missing.add(relative);
          issues.add(id);
        } else {
          found.add(id);
          if (!folder) targetFiles.add((stat.size, stat.modifiedAt));
          if (!folder && size > 0 && stat.size != size) {
            changed.add(relative);
            issues.add(id);
          }
        }
      } catch (_) {
        missing.add(relative);
        issues.add(id);
      }
    }
    return RootPreview(
      source,
      target,
      all.length,
      all.difference(issues).length,
      changed,
      missing,
      rows,
      targetFiles,
      found.length,
    );
  }

  Future<void> apply(RootPreview plan, {bool acceptDifferences = false}) async {
    if (!plan.canApply || (plan.needsReview && !acceptDifferences)) {
      throw StateError('review required');
    }
    final current = await preview(plan.source, plan.target);
    if (!current.canApply ||
        !_equal(plan.targetFiles, current.targetFiles) ||
        !_equal(plan.missing, current.missing) ||
        !_equal(plan.changed, current.changed)) {
      throw StateError('files changed');
    }
    await db.transaction(() async {
      final sources = db.mediaSourcesTable;
      final rows = await (db.select(
        sources,
      )..where((s) => s.isDeleted.equals(false))).get();
      final old = rows.singleWhere((s) => s.uuid == plan.source.uuid);
      if (old.mediaType != plan.source.mediaType.value ||
          old.rootPath != plan.source.rootPath ||
          old.updatedAt != plan.source.updatedAt.millisecondsSinceEpoch ||
          !_equal(plan.snapshot, await _snapshot(plan.source))) {
        throw StateError('stale preview');
      }
      if (rows.any(
        (s) =>
            s.uuid != old.uuid &&
            s.mediaType == old.mediaType &&
            p.equals(p.normalize(s.rootPath), plan.target),
      )) {
        throw StateError('root in use');
      }
      // All media paths, locks, bookmarks and checkpoints are relative to this stable source ID.
      await (db.update(sources)..where((s) => s.uuid.equals(old.uuid))).write(
        MediaSourcesTableCompanion(
          rootPath: Value(plan.target),
          lastScanError: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );
    });
  }

  static bool _equal<T>(List<T> a, List<T> b) =>
      a.length == b.length &&
      a.asMap().entries.every((e) => b[e.key] == e.value);
}
