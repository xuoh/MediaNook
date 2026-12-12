import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Device-only settings and bounded observations. No source URLs or headers.
class MediaPreferences {
  MediaPreferences(this.db);
  final AppDatabase db;

  Future<void> put(String key, Object? value) async {
    if (value == null) {
      await (db.delete(
        db.appPreferencesTable,
      )..where((r) => r.key.equals(key))).go();
      return;
    }
    await db
        .into(db.appPreferencesTable)
        .insertOnConflictUpdate(
          AppPreferencesTableCompanion.insert(
            key: key,
            valueJson: jsonEncode(value),
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<Object?> get(String key) async {
    final row = await (db.select(
      db.appPreferencesTable,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
    return _decode(row?.valueJson);
  }

  Object? _decode(String? value) {
    try {
      return value == null ? null : jsonDecode(value);
    } on FormatException {
      return null;
    }
  }

  Stream<Map<String, Object?>> watch(String prefix) =>
      (db.select(
        db.appPreferencesTable,
      )..where((r) => r.key.like('$prefix%'))).watch().map(
        (rows) => {
          for (final row in rows)
            if (row.key.startsWith(prefix))
              row.key.substring(prefix.length): _decode(row.valueJson),
        },
      );

  Future<void> append(String key, List<int> observation, {int limit = 30}) =>
      db.transaction(() async {
        final current = await get(key);
        final values = [
          observation,
          if (current is List) ...current.take(limit - 1),
        ];
        await put(key, values);
      });
}
