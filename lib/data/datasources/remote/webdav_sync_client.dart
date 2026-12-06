import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../../../domain/datasources/webdav_sync_service.dart';
import '../../../domain/entities/reader_settings.dart';
import '../../database/app_database.dart';
import 'windows_proxy_resolver.dart';

/// Standard WebDAV sync client (`PROPFIND` / `OPTIONS` / `MKCOL` / `GET` / `PUT`)
/// exchanging a secret-free LWW snapshot (`medianook_sync_v1.json`) with
/// Nutstore, Nextcloud, Alist, Synology, or any RFC 4918 WebDAV endpoint.
class HttpWebDavSyncClient implements WebDavSyncService {
  HttpWebDavSyncClient({required this.db});

  final AppDatabase db;
  AppDatabase get _db => db;

  static const String syncFileName = 'medianook_sync_v1.json';
  static const int _maxPayloadBytes = 32 * 1024 * 1024;
  static const _redirectCodes = {301, 302, 303, 307, 308};

  static Uri validateServerUri(String rawUrl) {
    final uri = Uri.parse(rawUrl.trim());
    if (!{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
      throw const FormatException('Expected an absolute HTTP(S) WebDAV URL');
    }
    return uri;
  }

  /// Resolves the normalized WebDAV directory segments & target file URI from
  /// [serverUrl], [remoteDir], and [fileName].
  static ({List<Uri> directoryChain, Uri fileUri}) resolveRemotePaths({
    required String serverUrl,
    required String remoteDir,
    String fileName = syncFileName,
  }) {
    final base = validateServerUri(serverUrl);
    final baseSegments = [
      for (final seg in base.pathSegments)
        if (seg.trim().isNotEmpty) seg.trim(),
    ];
    final dirSegments = [
      for (final seg in remoteDir.replaceAll('\\', '/').split('/'))
        if (seg.trim().isNotEmpty && seg.trim() != '.' && seg.trim() != '..')
          seg.trim(),
    ];

    final chain = <Uri>[];
    final acc = List<String>.of(baseSegments);
    for (final seg in dirSegments) {
      acc.add(seg);
      chain.add(base.replace(pathSegments: [...acc, ''], query: null, fragment: null));
    }
    final fileUri = base.replace(
      pathSegments: [...acc, fileName],
      query: null,
      fragment: null,
    );
    return (directoryChain: chain, fileUri: fileUri);
  }

  static String _basicAuthHeader(WebDavSyncSettings settings) {
    final token = base64Encode(
      utf8.encode('${settings.username.trim()}:${settings.password}'),
    );
    return 'Basic $token';
  }

  Future<({int statusCode, List<int> bytes})> _sendRequest({
    required String method,
    required Uri uri,
    required WebDavSyncSettings settings,
    Map<String, String> extraHeaders = const {},
    List<int>? bodyBytes,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    final timer = Timer(const Duration(seconds: 25), () {
      client.close(force: true);
    });

    var currentUri = uri;
    final headers = <String, String>{
      'Authorization': _basicAuthHeader(settings),
      ...extraHeaders,
    };

    try {
      for (var hop = 0; hop <= 4; hop++) {
        final req = await client.openUrl(method, currentUri);
        req.followRedirects = false;
        headers.forEach(req.headers.set);
        if (bodyBytes != null) {
          req.contentLength = bodyBytes.length;
          req.add(bodyBytes);
        }
        final resp = await req.close();

        if (_redirectCodes.contains(resp.statusCode)) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain<void>();
          if (loc == null || loc.trim().isEmpty || hop == 4) {
            return (statusCode: resp.statusCode, bytes: const <int>[]);
          }
          final nextUri = currentUri.resolve(loc.trim());
          final crossOrigin =
              nextUri.scheme != currentUri.scheme ||
              nextUri.host != currentUri.host ||
              nextUri.port != currentUri.port;
          if (crossOrigin) {
            headers.remove('Authorization');
          }
          currentUri = nextUri;
          continue;
        }

        final builder = BytesBuilder(copy: false);
        await for (final chunk in resp) {
          if (builder.length + chunk.length > _maxPayloadBytes) {
            throw StateError('WebDAV response exceeds 32 MiB limit');
          }
          builder.add(chunk);
        }
        return (statusCode: resp.statusCode, bytes: builder.takeBytes());
      }
      throw StateError('Too many WebDAV redirects');
    } finally {
      timer.cancel();
      client.close(force: true);
    }
  }

  @override
  Future<void> testConnection(
    WebDavSyncSettings settings, {
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final base = validateServerUri(settings.serverUrl);
    if (settings.username.trim().isEmpty || settings.password.isEmpty) {
      throw const FormatException('Username and password are required');
    }

    final propfind = await _sendRequest(
      method: 'PROPFIND',
      uri: base,
      settings: settings,
      extraHeaders: const {'Depth': '0'},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    if (propfind.statusCode == 207 ||
        (propfind.statusCode >= 200 && propfind.statusCode < 300)) {
      return;
    }
    if (propfind.statusCode == 405) {
      final opts = await _sendRequest(
        method: 'OPTIONS',
        uri: base,
        settings: settings,
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
      );
      if (opts.statusCode >= 200 && opts.statusCode < 300) return;
      throw StateError('HTTP ${opts.statusCode} (${base.host})');
    }
    throw StateError('HTTP ${propfind.statusCode} (${base.host})');
  }

  @override
  Future<WebDavSyncResult> syncNow(
    WebDavSyncSettings settings, {
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    if (settings.username.trim().isEmpty || settings.password.isEmpty) {
      throw const FormatException('Username and password are required');
    }
    final resolved = resolveRemotePaths(
      serverUrl: settings.serverUrl,
      remoteDir: settings.remoteDir,
    );

    // 1. Ensure remote folder chain exists (`MKCOL`).
    for (final dirUri in resolved.directoryChain) {
      final mk = await _sendRequest(
        method: 'MKCOL',
        uri: dirUri,
        settings: settings,
        httpProxy: httpProxy,
        followSystemProxy: followSystemProxy,
      );
      // 201 Created, 405 Method Not Allowed (already exists), 301/409 already exists.
      if (mk.statusCode == 401 || mk.statusCode == 403) {
        throw StateError('HTTP ${mk.statusCode} (${dirUri.host})');
      }
    }

    // 2. Pull remote snapshot if present.
    WebDavSyncPayload? remotePayload;
    final getRes = await _sendRequest(
      method: 'GET',
      uri: resolved.fileUri,
      settings: settings,
      extraHeaders: const {'Accept': 'application/json'},
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    if (getRes.statusCode == 200 && getRes.bytes.isNotEmpty) {
      final decoded = jsonDecode(utf8.decode(getRes.bytes));
      if (decoded is Map<String, dynamic>) {
        remotePayload = WebDavSyncPayload.fromJson(decoded);
      }
    } else if (getRes.statusCode != 404) {
      throw StateError(
        'HTTP ${getRes.statusCode} (${resolved.fileUri.host})',
      );
    }

    // 3. Export local DB snapshot, merge LWW, apply remote-newer rows atomically.
    final localPayload = await _exportLocalPayload();
    final merge = mergeWebDavSyncPayloads(
      local: localPayload,
      remote: remotePayload,
    );

    if (merge.appliedFromRemoteCount > 0) {
      await _applyRemoteChanges(merge);
    }

    // 4. Upload merged snapshot (`PUT`).
    final putBytes = utf8.encode(merge.merged.toJsonString());
    final putRes = await _sendRequest(
      method: 'PUT',
      uri: resolved.fileUri,
      settings: settings,
      extraHeaders: const {'Content-Type': 'application/json; charset=utf-8'},
      bodyBytes: putBytes,
      httpProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
      throw StateError(
        'HTTP ${putRes.statusCode} (${resolved.fileUri.host})',
      );
    }

    return WebDavSyncResult(
      appliedFromRemote: merge.appliedFromRemoteCount,
      pushedToRemote: merge.pushedCount,
      remoteUri: resolved.fileUri.toString(),
      syncedAt: DateTime.now().toUtc(),
    );
  }

  Future<WebDavSyncPayload> _exportLocalPayload() async {
    final items = await _db.select(_db.mediaItemsTable).get();
    final itemByUuid = {for (final i in items) i.uuid: i};
    final chapters = await _db.select(_db.mediaChaptersTable).get();
    final chapterByUuid = {for (final c in chapters) c.uuid: c};

    final progressRows = await _db.select(_db.readingProgressTable).get();
    final exportedProgress = <Map<String, dynamic>>[];
    for (final row in progressRows) {
      final item = itemByUuid[row.mediaItemUuid];
      if (item == null) continue;
      final ch = row.chapterUuid != null ? chapterByUuid[row.chapterUuid!] : null;
      exportedProgress.add({
        'uuid': row.uuid,
        'mediaType': item.mediaType,
        'relativePath': item.relativePath,
        if (ch != null) 'chapterRelativePath': ch.relativePath,
        'pageIndex': row.pageIndex,
        'totalPages': row.totalPages,
        'scrollFraction': row.scrollFraction,
        'progressRatio': row.progressRatio,
        if (row.locatorJson != null) 'locatorJson': row.locatorJson,
        'lastReadAtMs': row.lastReadAt,
        'createdAtMs': row.createdAt,
        'updatedAtMs': row.updatedAt,
        'isDeleted': row.isDeleted,
      });
    }

    final bookmarkRows = await _db.select(_db.bookmarksTable).get();
    final exportedBookmarks = <Map<String, dynamic>>[];
    for (final row in bookmarkRows) {
      final item = itemByUuid[row.mediaItemUuid];
      final ch = row.chapterUuid != null ? chapterByUuid[row.chapterUuid!] : null;
      exportedBookmarks.add({
        'uuid': row.uuid,
        'mediaItemUuid': row.mediaItemUuid,
        if (item != null) 'mediaType': item.mediaType,
        if (item != null) 'relativePath': item.relativePath,
        if (ch != null) 'chapterRelativePath': ch.relativePath,
        'title': row.title,
        'excerpt': row.excerpt,
        'pageIndex': row.pageIndex,
        if (row.locatorJson != null) 'locatorJson': row.locatorJson,
        'createdAtMs': row.createdAt,
        'updatedAtMs': row.updatedAt,
        'isDeleted': row.isDeleted,
      });
    }

    final favRows = await _db.select(_db.onlineFavoritesTable).get();
    final exportedFavs = [
      for (final row in favRows)
        {
          'uuid': row.uuid,
          'sourceUuid': row.sourceUuid,
          'workKey': row.workKey,
          'mediaType': row.mediaType,
          'title': row.title,
          if (row.author != null) 'author': row.author,
          if (row.coverUrl != null) 'coverUrl': row.coverUrl,
          if (row.summary != null) 'summary': row.summary,
          if (row.latestChapter != null) 'latestChapter': row.latestChapter,
          if (row.category != null) 'category': row.category,
          'savedAtMs': row.savedAt,
          'createdAtMs': row.createdAt,
          'updatedAtMs': row.updatedAt,
          'isDeleted': row.isDeleted,
        },
    ];

    final onlineProgRows =
        await _db.select(_db.onlineReadingProgressTable).get();
    final exportedOnlineProg = [
      for (final row in onlineProgRows)
        {
          'uuid': row.uuid,
          'sourceUuid': row.sourceUuid,
          'workKey': row.workKey,
          'mediaType': row.mediaType,
          'workTitle': row.workTitle,
          if (row.coverUrl != null) 'coverUrl': row.coverUrl,
          if (row.author != null) 'author': row.author,
          'chapterKey': row.chapterKey,
          'chapterTitle': row.chapterTitle,
          'chapterIndex': row.chapterIndex,
          'pageIndex': row.pageIndex,
          'totalPages': row.totalPages,
          'scrollFraction': row.scrollFraction,
          'progressRatio': row.progressRatio,
          'positionMs': row.positionMs,
          'durationMs': row.durationMs,
          if (row.locatorJson != null) 'locatorJson': row.locatorJson,
          'lastReadAtMs': row.lastReadAt,
          'createdAtMs': row.createdAt,
          'updatedAtMs': row.updatedAt,
          'isDeleted': row.isDeleted,
        },
    ];

    return WebDavSyncPayload(
      exportedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      readingProgress: exportedProgress,
      bookmarks: exportedBookmarks,
      onlineFavorites: exportedFavs,
      onlineProgress: exportedOnlineProg,
    );
  }

  Future<void> _applyRemoteChanges(WebDavMergeResult merge) async {
    final items = await (_db.select(_db.mediaItemsTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    final itemByPortableKey = <String, MediaItemsTableData>{
      for (final i in items)
        '${i.mediaType}::${i.relativePath.toLowerCase()}': i,
    };
    final chapters = await (_db.select(_db.mediaChaptersTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    final chapterByKey = <String, String>{
      for (final c in chapters)
        '${c.mediaItemUuid}::${c.relativePath.toLowerCase()}': c.uuid,
    };

    await _db.transaction(() async {
      // 1. Local reading progress matched by portable (mediaType, relativePath)
      for (final row in merge.remoteNewerProgress) {
        final key =
            '${row['mediaType'] ?? ''}::${(row['relativePath'] ?? '').toString().toLowerCase()}';
        final item = itemByPortableKey[key];
        if (item == null) continue;
        final chRel = (row['chapterRelativePath'] as String?)?.toLowerCase();
        final chUuid =
            chRel != null ? chapterByKey['${item.uuid}::$chRel'] : null;
        final existing = await (_db.select(_db.readingProgressTable)
              ..where((t) => t.mediaItemUuid.equals(item.uuid)))
            .getSingleOrNull();
        final uuid = existing?.uuid ?? (row['uuid'] as String? ?? item.uuid);
        final updatedMs = (row['updatedAtMs'] as num?)?.toInt() ??
            DateTime.now().toUtc().millisecondsSinceEpoch;
        final createdMs = (row['createdAtMs'] as num?)?.toInt() ?? updatedMs;
        final lastReadMs = (row['lastReadAtMs'] as num?)?.toInt() ?? updatedMs;

        await _db.into(_db.readingProgressTable).insertOnConflictUpdate(
              ReadingProgressTableCompanion(
                uuid: Value(uuid),
                mediaItemUuid: Value(item.uuid),
                chapterUuid: Value(chUuid),
                pageIndex: Value((row['pageIndex'] as num?)?.toInt() ?? 0),
                totalPages: Value((row['totalPages'] as num?)?.toInt() ?? 0),
                scrollFraction: Value(
                  (row['scrollFraction'] as num?)?.toDouble() ?? 0.0,
                ),
                progressRatio: Value(
                  (row['progressRatio'] as num?)?.toDouble() ?? 0.0,
                ),
                locatorJson: Value(row['locatorJson'] as String?),
                lastReadAt: Value(lastReadMs),
                createdAt: Value(createdMs),
                updatedAt: Value(updatedMs),
                isDeleted: Value(row['isDeleted'] as bool? ?? false),
              ),
            );
      }

      // 2. Bookmarks & Highlights (both local portable items and online `online::...` UUIDs)
      for (final row in merge.remoteNewerBookmarks) {
        final bmUuid = (row['uuid'] as String?)?.trim() ?? '';
        if (bmUuid.isEmpty) continue;
        String? targetItemUuid;
        final rawMediaUuid = (row['mediaItemUuid'] as String?)?.trim() ?? '';
        if (row['mediaType'] != null && row['relativePath'] != null) {
          final portableKey =
              '${row['mediaType']}::${row['relativePath'].toString().toLowerCase()}';
          targetItemUuid = itemByPortableKey[portableKey]?.uuid;
        }
        if (targetItemUuid == null && rawMediaUuid.startsWith('online::')) {
          targetItemUuid = rawMediaUuid;
        }
        if (targetItemUuid == null) continue;

        final chRel = (row['chapterRelativePath'] as String?)?.toLowerCase();
        final chUuid =
            chRel != null ? chapterByKey['$targetItemUuid::$chRel'] : null;
        final updatedMs = (row['updatedAtMs'] as num?)?.toInt() ??
            DateTime.now().toUtc().millisecondsSinceEpoch;
        final createdMs = (row['createdAtMs'] as num?)?.toInt() ?? updatedMs;

        await _db.into(_db.bookmarksTable).insertOnConflictUpdate(
              BookmarksTableCompanion(
                uuid: Value(bmUuid),
                mediaItemUuid: Value(targetItemUuid),
                chapterUuid: Value(chUuid),
                title: Value(row['title'] as String? ?? ''),
                excerpt: Value(row['excerpt'] as String? ?? ''),
                pageIndex: Value((row['pageIndex'] as num?)?.toInt() ?? 0),
                locatorJson: Value(row['locatorJson'] as String?),
                createdAt: Value(createdMs),
                updatedAt: Value(updatedMs),
                isDeleted: Value(row['isDeleted'] as bool? ?? false),
              ),
            );
      }

      // 3. Online favorites
      for (final row in merge.remoteNewerFavorites) {
        final srcUuid = (row['sourceUuid'] as String?)?.trim() ?? '';
        final workKey = (row['workKey'] as String?)?.trim() ?? '';
        if (srcUuid.isEmpty || workKey.isEmpty) continue;
        final existing = await (_db.select(_db.onlineFavoritesTable)
              ..where(
                (t) => t.sourceUuid.equals(srcUuid) & t.workKey.equals(workKey),
              ))
            .getSingleOrNull();
        final uuid = existing?.uuid ??
            ((row['uuid'] as String?)?.trim().isNotEmpty == true
                ? (row['uuid'] as String).trim()
                : '$srcUuid::$workKey');
        final updatedMs = (row['updatedAtMs'] as num?)?.toInt() ??
            DateTime.now().toUtc().millisecondsSinceEpoch;
        final createdMs = (row['createdAtMs'] as num?)?.toInt() ?? updatedMs;
        final savedAtMs = (row['savedAtMs'] as num?)?.toInt() ?? createdMs;

        await _db.into(_db.onlineFavoritesTable).insertOnConflictUpdate(
              OnlineFavoritesTableCompanion(
                uuid: Value(uuid),
                sourceUuid: Value(srcUuid),
                workKey: Value(workKey),
                mediaType: Value(row['mediaType'] as String? ?? 'book'),
                title: Value(row['title'] as String? ?? ''),
                author: Value(row['author'] as String?),
                coverUrl: Value(row['coverUrl'] as String?),
                summary: Value(row['summary'] as String?),
                latestChapter: Value(row['latestChapter'] as String?),
                category: Value(row['category'] as String?),
                savedAt: Value(savedAtMs),
                createdAt: Value(createdMs),
                updatedAt: Value(updatedMs),
                isDeleted: Value(row['isDeleted'] as bool? ?? false),
              ),
            );
      }

      // 4. Online reading/watching progress
      for (final row in merge.remoteNewerOnlineProgress) {
        final srcUuid = (row['sourceUuid'] as String?)?.trim() ?? '';
        final workKey = (row['workKey'] as String?)?.trim() ?? '';
        if (srcUuid.isEmpty || workKey.isEmpty) continue;
        final existing = await (_db.select(_db.onlineReadingProgressTable)
              ..where(
                (t) => t.sourceUuid.equals(srcUuid) & t.workKey.equals(workKey),
              ))
            .getSingleOrNull();
        final uuid = existing?.uuid ??
            ((row['uuid'] as String?)?.trim().isNotEmpty == true
                ? (row['uuid'] as String).trim()
                : '$srcUuid::$workKey');
        final updatedMs = (row['updatedAtMs'] as num?)?.toInt() ??
            DateTime.now().toUtc().millisecondsSinceEpoch;
        final createdMs = (row['createdAtMs'] as num?)?.toInt() ?? updatedMs;
        final lastReadMs = (row['lastReadAtMs'] as num?)?.toInt() ?? updatedMs;

        await _db.into(_db.onlineReadingProgressTable).insertOnConflictUpdate(
              OnlineReadingProgressTableCompanion(
                uuid: Value(uuid),
                sourceUuid: Value(srcUuid),
                workKey: Value(workKey),
                mediaType: Value(row['mediaType'] as String? ?? 'book'),
                workTitle: Value(row['workTitle'] as String? ?? ''),
                coverUrl: Value(row['coverUrl'] as String?),
                author: Value(row['author'] as String?),
                chapterKey: Value(row['chapterKey'] as String? ?? ''),
                chapterTitle: Value(row['chapterTitle'] as String? ?? ''),
                chapterIndex: Value((row['chapterIndex'] as num?)?.toInt() ?? 0),
                pageIndex: Value((row['pageIndex'] as num?)?.toInt() ?? 0),
                totalPages: Value((row['totalPages'] as num?)?.toInt() ?? 0),
                scrollFraction: Value(
                  (row['scrollFraction'] as num?)?.toDouble() ?? 0.0,
                ),
                progressRatio: Value(
                  (row['progressRatio'] as num?)?.toDouble() ?? 0.0,
                ),
                positionMs: Value((row['positionMs'] as num?)?.toInt() ?? 0),
                durationMs: Value((row['durationMs'] as num?)?.toInt() ?? 0),
                locatorJson: Value(row['locatorJson'] as String?),
                lastReadAt: Value(lastReadMs),
                createdAt: Value(createdMs),
                updatedAt: Value(updatedMs),
                isDeleted: Value(row['isDeleted'] as bool? ?? false),
              ),
            );
      }
    });
  }
}
