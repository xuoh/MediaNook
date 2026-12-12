import 'package:drift/drift.dart';

import '../database/app_database.dart';

class ContinueHistory {
  ContinueHistory(this.db);
  final AppDatabase db;
  static const _prefix = 'continue.dismissed.';

  Stream<Map<String, int>> watch() =>
      (db.select(
        db.appPreferencesTable,
      )..where((t) => t.key.like('$_prefix%'))).watch().map(
        (rows) => {
          for (final row in rows)
            row.key.substring(_prefix.length): row.updatedAt,
        },
      );

  // An explicit status change should hide an older checkpoint. Ratings,
  // tags, artwork and rescans change item.updatedAt but not this marker.
  Future<void> markCompleted(
    List<String> ids,
    bool completed,
    DateTime now,
  ) async {
    final keys = [for (final id in ids) '${_prefix}completed.$id'];
    if (!completed) {
      await (db.delete(
        db.appPreferencesTable,
      )..where((t) => t.key.isIn(keys))).go();
      return;
    }
    await db.batch((batch) {
      for (final key in keys) {
        batch.insert(
          db.appPreferencesTable,
          AppPreferencesTableCompanion.insert(
            key: key,
            valueJson: 'true',
            updatedAt: now.millisecondsSinceEpoch,
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> dismiss(String key, DateTime activity) async {
    await db
        .into(db.appPreferencesTable)
        .insertOnConflictUpdate(
          AppPreferencesTableCompanion.insert(
            key: '$_prefix$key',
            valueJson: 'true',
            updatedAt: activity.millisecondsSinceEpoch,
          ),
        );
  }
}
