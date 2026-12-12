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
