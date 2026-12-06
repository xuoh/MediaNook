import 'dart:convert';

import '../entities/reader_settings.dart';

/// Portable, secret-free sync snapshot exchanged with WebDAV servers.
/// Uses normalized relative paths + UUIDs + UTC `updatedAtMs` + `isDeleted`
/// soft-delete tombstones so two Windows PCs with different drive roots merge
/// reading progress, highlights, bookmarks, and online favorites cleanly.
class WebDavSyncPayload {
  const WebDavSyncPayload({
    this.schemaVersion = 1,
    required this.exportedAtMs,
    this.readingProgress = const [],
    this.bookmarks = const [],
    this.onlineFavorites = const [],
    this.onlineProgress = const [],
  });

  final int schemaVersion;
  final int exportedAtMs;
  final List<Map<String, dynamic>> readingProgress;
  final List<Map<String, dynamic>> bookmarks;
  final List<Map<String, dynamic>> onlineFavorites;
  final List<Map<String, dynamic>> onlineProgress;

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'exportedAtMs': exportedAtMs,
        'readingProgress': readingProgress,
        'bookmarks': bookmarks,
        'onlineFavorites': onlineFavorites,
        'onlineProgress': onlineProgress,
      };

  String toJsonString() => jsonEncode(toJson());

  factory WebDavSyncPayload.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> parseList(String key) {
      final raw = json[key];
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }

    return WebDavSyncPayload(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      exportedAtMs: (json['exportedAtMs'] as num?)?.toInt() ?? 0,
      readingProgress: parseList('readingProgress'),
      bookmarks: parseList('bookmarks'),
      onlineFavorites: parseList('onlineFavorites'),
      onlineProgress: parseList('onlineProgress'),
    );
  }
}

class WebDavMergeResult {
  const WebDavMergeResult({
    required this.merged,
    required this.remoteNewerProgress,
    required this.remoteNewerBookmarks,
    required this.remoteNewerFavorites,
    required this.remoteNewerOnlineProgress,
    required this.pushedCount,
  });

  final WebDavSyncPayload merged;
  final List<Map<String, dynamic>> remoteNewerProgress;
  final List<Map<String, dynamic>> remoteNewerBookmarks;
  final List<Map<String, dynamic>> remoteNewerFavorites;
  final List<Map<String, dynamic>> remoteNewerOnlineProgress;
  final int pushedCount;

  int get appliedFromRemoteCount =>
      remoteNewerProgress.length +
      remoteNewerBookmarks.length +
      remoteNewerFavorites.length +
      remoteNewerOnlineProgress.length;
}

/// Deterministic Last-Write-Wins (LWW) merger comparing [local] and [remote]
/// records by `updatedAtMs` while honoring `isDeleted` soft-delete tombstones.
WebDavMergeResult mergeWebDavSyncPayloads({
  required WebDavSyncPayload local,
  required WebDavSyncPayload? remote,
  int? nowMs,
}) {
  final ts = nowMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
  if (remote == null) {
    final totalLocal = local.readingProgress.length +
        local.bookmarks.length +
        local.onlineFavorites.length +
        local.onlineProgress.length;
    return WebDavMergeResult(
      merged: WebDavSyncPayload(
        exportedAtMs: ts,
        readingProgress: local.readingProgress,
        bookmarks: local.bookmarks,
        onlineFavorites: local.onlineFavorites,
        onlineProgress: local.onlineProgress,
      ),
      remoteNewerProgress: const [],
      remoteNewerBookmarks: const [],
      remoteNewerFavorites: const [],
      remoteNewerOnlineProgress: const [],
      pushedCount: totalLocal,
    );
  }

  var pushed = 0;

  ({
    List<Map<String, dynamic>> merged,
    List<Map<String, dynamic>> remoteNewer,
  }) mergeFamily(
    List<Map<String, dynamic>> localRows,
    List<Map<String, dynamic>> remoteRows,
    String Function(Map<String, dynamic> row) keyOf,
  ) {
    final byKey = <String, Map<String, dynamic>>{};
    final remoteNewer = <Map<String, dynamic>>[];

    for (final row in localRows) {
      final k = keyOf(row);
      if (k.isEmpty) continue;
      byKey[k] = row;
    }

    final remoteKeys = <String>{};
    for (final rRow in remoteRows) {
      final k = keyOf(rRow);
      if (k.isEmpty) continue;
      remoteKeys.add(k);
      final lRow = byKey[k];
      if (lRow == null) {
        byKey[k] = rRow;
        remoteNewer.add(rRow);
      } else {
        final lUpd = (lRow['updatedAtMs'] as num?)?.toInt() ?? 0;
        final rUpd = (rRow['updatedAtMs'] as num?)?.toInt() ?? 0;
        if (rUpd > lUpd) {
          byKey[k] = rRow;
          remoteNewer.add(rRow);
        } else if (lUpd > rUpd) {
          pushed++;
        }
      }
    }

    for (final lRow in localRows) {
      final k = keyOf(lRow);
      if (k.isNotEmpty && !remoteKeys.contains(k)) {
        pushed++;
      }
    }

    return (merged: byKey.values.toList(growable: false), remoteNewer: remoteNewer);
  }

  final progressMerged = mergeFamily(
    local.readingProgress,
    remote.readingProgress,
    (r) => '${r['mediaType'] ?? ''}::${(r['relativePath'] ?? '').toString().toLowerCase()}',
  );
  final bookmarksMerged = mergeFamily(
    local.bookmarks,
    remote.bookmarks,
    (r) => (r['uuid'] ?? '').toString(),
  );
  final favMerged = mergeFamily(
    local.onlineFavorites,
    remote.onlineFavorites,
    (r) => '${r['sourceUuid'] ?? ''}::${r['workKey'] ?? ''}',
  );
  final onlineProgMerged = mergeFamily(
    local.onlineProgress,
    remote.onlineProgress,
    (r) => '${r['sourceUuid'] ?? ''}::${r['workKey'] ?? ''}',
  );

  return WebDavMergeResult(
    merged: WebDavSyncPayload(
      exportedAtMs: ts,
      readingProgress: progressMerged.merged,
      bookmarks: bookmarksMerged.merged,
      onlineFavorites: favMerged.merged,
      onlineProgress: onlineProgMerged.merged,
    ),
    remoteNewerProgress: progressMerged.remoteNewer,
    remoteNewerBookmarks: bookmarksMerged.remoteNewer,
    remoteNewerFavorites: favMerged.remoteNewer,
    remoteNewerOnlineProgress: onlineProgMerged.remoteNewer,
    pushedCount: pushed,
  );
}

class WebDavSyncResult {
  const WebDavSyncResult({
    required this.appliedFromRemote,
    required this.pushedToRemote,
    required this.remoteUri,
    required this.syncedAt,
  });

  final int appliedFromRemote;
  final int pushedToRemote;
  final String remoteUri;
  final DateTime syncedAt;
}

abstract interface class WebDavSyncService {
  Future<void> testConnection(
    WebDavSyncSettings settings, {
    String? httpProxy,
    bool followSystemProxy = true,
  });

  Future<WebDavSyncResult> syncNow(
    WebDavSyncSettings settings, {
    String? httpProxy,
    bool followSystemProxy = true,
  });
}
