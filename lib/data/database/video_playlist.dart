import 'package:drift/drift.dart';

import 'app_database.dart';

/// Reconstructs the stored playback order for a playlist checkpoint during a library scan.
Future<List<MediaChaptersTableData>> storedVideoPlaylist(
  AppDatabase db,
  String owner,
) async {
  final chapters =
      await (db.select(db.mediaChaptersTable)
            ..where(
              (t) => t.mediaItemUuid.equals(owner) & t.isDeleted.equals(false),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.sortIndex)]))
          .get();
  // The player shows numbered seasons first and specials last.
  final groupOrders = <String, int>{};
  for (final ch in chapters) {
    final name = ch.seasonName;
    if (name != null) {
      groupOrders.putIfAbsent(name, () => 500 + groupOrders.length);
    }
  }
  int seasonOrder(MediaChaptersTableData ch) {
    final namedOrder = groupOrders[ch.seasonName];
    if (namedOrder != null) return namedOrder;
    return ch.seasonNumber == 0 ? 9999 : ch.seasonNumber ?? 1;
  }

  chapters.sort((a, b) {
    final bySeason = seasonOrder(a).compareTo(seasonOrder(b));
    if (bySeason != 0) return bySeason;
    return a.sortIndex.compareTo(b.sortIndex);
  });
  return chapters;
}
