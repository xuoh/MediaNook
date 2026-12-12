import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_info.dart';
import '../../core/utils/natural_sort.dart';
import '../../core/utils/path_exclusion.dart';
import '../../core/utils/video_episode_fractions.dart';
import '../../domain/entities/book_collection.dart';
import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/media_source.dart';
import '../../domain/entities/online_reading_progress.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reader_settings.dart';
import '../../domain/entities/reading_progress.dart';
import '../../domain/repositories/repositories.dart';
import '../database/app_database.dart';
import '../database/video_playlist.dart';
import '../storage/online_rule_secrets.dart';
import '../storage/secret_cipher.dart';
import 'continue_history.dart';

MediaSource _mapSource(MediaSourcesTableData row) => MediaSource(
      uuid: row.uuid,
      name: row.name,
      rootPath: row.rootPath,
      mediaType: MediaType.fromValue(row.mediaType),
      providerType: row.providerType,
      lastScannedAt: row.lastScannedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.lastScannedAt!, isUtc: true)
          : null,
      lastScanError: row.lastScanError,
      excludedSubdirs: decodeExcludePatterns(row.excludedSubdirs),
      excludedItems: decodeExcludePatterns(row.excludedItems),
      includedFiles: decodeExcludePatterns(row.includedFiles),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

List<String> _decodeTagsJson(String raw) {
  if (raw.trim().isEmpty || raw == '[]') return const <String>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      final seen = <String>{};
      final out = <String>[];
      for (final item in decoded) {
        final clean = item?.toString().trim() ?? '';
        if (clean.isEmpty) continue;
        final lower = clean.toLowerCase();
        if (seen.add(lower)) out.add(clean);
      }
      return out;
    }
  } catch (_) {}
  return const <String>[];
}

String _encodeTagsJson(List<String> tags) {
  final seen = <String>{};
  final out = <String>[];
  for (final t in tags) {
    final clean = t.trim();
    if (clean.isEmpty) continue;
    final lower = clean.toLowerCase();
    if (seen.add(lower)) out.add(clean);
  }
  return jsonEncode(out);
}

final _videoRoles = VideoSeriesRole.values.asNameMap();

MediaItem _mapItem(MediaItemsTableData row) => MediaItem(
      uuid: row.uuid,
      sourceUuid: row.sourceUuid,
      mediaType: MediaType.fromValue(row.mediaType),
      subType: MediaSubType.fromValue(row.subType),
      title: row.title,
      relativePath: row.relativePath,
      fileSize: row.fileSize,
      fileModifiedAt:
          DateTime.fromMillisecondsSinceEpoch(row.fileModifiedAt, isUtc: true),
      coverCacheKey: row.coverCacheKey,
      unitCount: row.unitCount,
      lastOpenedAt: row.lastOpenedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.lastOpenedAt!, isUtc: true)
          : null,
      year: row.year,
      rating: row.rating,
      summary: row.summary,
      originalTitle: row.originalTitle,
      author: row.author,
      publisher: row.publisher,
      userEditedFields: decodeUserEditedFields(row.userEditedFields),
      shelfStatus: ShelfStatus.fromValue(row.shelfStatus),
      videoSeriesPath: row.videoSeriesPath,
      videoSeriesRole: _videoRoles[row.videoSeriesRole],
      userRating: row.userRating.clamp(0, 5),
      audioCategory: AudioCategory.fromValue(row.audioCategory),
      tags: _decodeTagsJson(row.tagsJson),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

MediaChapter _mapChapter(MediaChaptersTableData row) => MediaChapter(
      uuid: row.uuid,
      mediaItemUuid: row.mediaItemUuid,
      title: row.title,
      relativePath: row.relativePath,
      containerType: ChapterContainerType.fromValue(row.containerType),
      sortIndex: row.sortIndex,
      fileSize: row.fileSize,
      fileModifiedAt:
          DateTime.fromMillisecondsSinceEpoch(row.fileModifiedAt, isUtc: true),
      pageCount: row.pageCount,
      coverCacheKey: row.coverCacheKey,
      summary: row.summary,
      seasonNumber: row.seasonNumber,
      episodeNumber: row.episodeNumber,
      seasonName: row.seasonName,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

ReadingProgress _mapProgress(ReadingProgressTableData row) => ReadingProgress(
      uuid: row.uuid,
      mediaItemUuid: row.mediaItemUuid,
      chapterUuid: row.chapterUuid,
      pageIndex: row.pageIndex,
      totalPages: row.totalPages,
      scrollFraction: row.scrollFraction,
      progressRatio: row.progressRatio,
      locatorJson: row.locatorJson,
      lastReadAt:
          DateTime.fromMillisecondsSinceEpoch(row.lastReadAt, isUtc: true),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

BookBookmark _mapBookmark(BookmarksTableData row) => BookBookmark(
      uuid: row.uuid,
      mediaItemUuid: row.mediaItemUuid,
      chapterUuid: row.chapterUuid,
      title: row.title,
      excerpt: row.excerpt,
      pageIndex: row.pageIndex,
      locatorJson: row.locatorJson,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

class DriftMediaSourceRepository implements MediaSourceRepository {
  DriftMediaSourceRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Stream<List<MediaSource>> watchActiveSources() {
    final query = _db.select(_db.mediaSourcesTable)
      ..where((t) => t.isDeleted.equals(false))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return query.watch().map((rows) => rows.map(_mapSource).toList());
  }

  @override
  Future<List<MediaSource>> getActiveSources() async {
    final rows = await (_db.select(_db.mediaSourcesTable)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows.map(_mapSource).toList();
  }

  @override
  Future<MediaSource?> getByUuid(String uuid) async {
    final row = await (_db.select(_db.mediaSourcesTable)
          ..where((t) => t.uuid.equals(uuid)))
        .getSingleOrNull();
    return row == null ? null : _mapSource(row);
  }

  @override
  Future<MediaSource> addSource({
    required String name,
    required String rootPath,
    required MediaType mediaType,
    String providerType = MediaSource.providerLocal,
    List<String> excludedSubdirs = const [],
    List<String> includedFiles = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final uuid = _uuid.v4();
    final cleanExcludes = normalizeExcludePatterns(excludedSubdirs);
    final cleanIncludes = normalizeExcludePatterns(includedFiles);

    await _db.into(_db.mediaSourcesTable).insert(
          MediaSourcesTableCompanion.insert(
            uuid: uuid,
            name: name.trim(),
            rootPath: rootPath.trim(),
            mediaType: mediaType.value,
            providerType: Value(providerType),
            excludedSubdirs: Value(encodeExcludePatterns(cleanExcludes)),
            includedFiles: Value(encodeExcludePatterns(cleanIncludes)),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );

    return MediaSource(
      uuid: uuid,
      name: name.trim(),
      rootPath: rootPath.trim(),
      mediaType: mediaType,
      providerType: providerType,
      excludedSubdirs: cleanExcludes,
      includedFiles: cleanIncludes,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateSourceConfig({
    required String uuid,
    String? name,
    List<String>? excludedSubdirs,
    List<String>? excludedItems,
    List<String>? includedFiles,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaSourcesTable)..where((t) => t.uuid.equals(uuid)))
        .write(
      MediaSourcesTableCompanion(
        name: name != null && name.trim().isNotEmpty
            ? Value(name.trim())
            : const Value.absent(),
        excludedSubdirs: excludedSubdirs != null
            ? Value(encodeExcludePatterns(excludedSubdirs))
            : const Value.absent(),
        excludedItems: excludedItems != null
            ? Value(encodeExcludePatterns(excludedItems))
            : const Value.absent(),
        includedFiles: includedFiles != null
            ? Value(encodeExcludePatterns(includedFiles))
            : const Value.absent(),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> softDeleteSource(String uuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.mediaSourcesTable)
            ..where((t) => t.uuid.equals(uuid)))
          .write(
        MediaSourcesTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      await (_db.update(_db.mediaItemsTable)
            ..where((t) => t.sourceUuid.equals(uuid)))
          .write(
        MediaItemsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
    });
  }

  @override
  Future<void> updateLastScanned(
    String uuid,
    DateTime timestamp, {
    String? error,
  }) async {
    final tsMs = timestamp.toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaSourcesTable)..where((t) => t.uuid.equals(uuid)))
        .write(
      MediaSourcesTableCompanion(
        lastScannedAt: Value(tsMs),
        lastScanError: Value(error),
        updatedAt: Value(tsMs),
      ),
    );
  }
}

class DriftMediaLibraryRepository implements MediaLibraryRepository {
  DriftMediaLibraryRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<MediaItemWithProgress>> watchItemsByType(
    MediaType type, {
    String searchQuery = '',
    LibrarySortBy sortBy = LibrarySortBy.titleAsc,
  }) {
    final joined = _db.select(_db.mediaItemsTable).join([
      innerJoin(
        _db.mediaSourcesTable,
        _db.mediaSourcesTable.uuid.equalsExp(_db.mediaItemsTable.sourceUuid),
      ),
      leftOuterJoin(
        _db.readingProgressTable,
        _db.readingProgressTable.mediaItemUuid
                .equalsExp(_db.mediaItemsTable.uuid) &
            _db.readingProgressTable.isDeleted.equals(false),
      ),
    ])
      ..where(
        _db.mediaItemsTable.mediaType.equals(type.value) &
            _db.mediaItemsTable.isDeleted.equals(false) &
            _db.mediaSourcesTable.isDeleted.equals(false),
      );

    final trimmedQuery = searchQuery.trim().toLowerCase();

    return joined.watch().map((rows) {
      var list = rows.map((row) {
        final item = _mapItem(row.readTable(_db.mediaItemsTable));
        final src = row.readTable(_db.mediaSourcesTable);
        final progRow = row.readTableOrNull(_db.readingProgressTable);
        return MediaItemWithProgress(
          item: item,
          sourceRootPath: src.rootPath,
          progress: progRow == null ? null : _mapProgress(progRow),
        );
      }).toList();

      if (trimmedQuery.isNotEmpty) {
        list = list.where((e) {
          final it = e.item;
          if (it.title.toLowerCase().contains(trimmedQuery)) return true;
          if (it.originalTitle?.toLowerCase().contains(trimmedQuery) ?? false) {
            return true;
          }
          if (it.author?.toLowerCase().contains(trimmedQuery) ?? false) {
            return true;
          }
          if (it.publisher?.toLowerCase().contains(trimmedQuery) ?? false) {
            return true;
          }
          if (it.summary?.toLowerCase().contains(trimmedQuery) ?? false) {
            return true;
          }
          return false;
        }).toList();
      }

      switch (sortBy) {
        case LibrarySortBy.titleAsc:
          list = sortedNaturally(list, (e) => e.item.title);
        case LibrarySortBy.titleDesc:
          list = sortedNaturally(list, (e) => e.item.title).reversed.toList();
        case LibrarySortBy.addedDesc:
          list.sort((a, b) => b.item.createdAt.compareTo(a.item.createdAt));
        case LibrarySortBy.recentRead:
          final keys = {
            for (final e in list) e.item.uuid: NaturalKey(e.item.title),
          };
          list.sort((a, b) {
            final ta = a.progress?.lastReadAt ?? a.item.lastOpenedAt;
            final tb = b.progress?.lastReadAt ?? b.item.lastOpenedAt;
            if (ta == null && tb == null) {
              return keys[a.item.uuid]!.compareTo(keys[b.item.uuid]!);
            }
            if (ta == null) return 1;
            if (tb == null) return -1;
            return tb.compareTo(ta);
          });
        case LibrarySortBy.ratingDesc:
          list.sort((a, b) {
            final ra = a.item.rating ?? -1.0;
            final rb = b.item.rating ?? -1.0;
            final cmp = rb.compareTo(ra);
            if (cmp != 0) return cmp;
            return naturalCompare(a.item.title, b.item.title);
          });
        case LibrarySortBy.yearDesc:
          list.sort((a, b) {
            final ya = a.item.year ?? -1;
            final yb = b.item.year ?? -1;
            final cmp = yb.compareTo(ya);
            if (cmp != 0) return cmp;
            return naturalCompare(a.item.title, b.item.title);
          });
      }

      return list;
    });
  }

  @override
  Future<MediaItemWithProgress?> getItemByUuid(String uuid) async {
    final joined = _db.select(_db.mediaItemsTable).join([
      innerJoin(
        _db.mediaSourcesTable,
        _db.mediaSourcesTable.uuid.equalsExp(_db.mediaItemsTable.sourceUuid),
      ),
      leftOuterJoin(
        _db.readingProgressTable,
        _db.readingProgressTable.mediaItemUuid
                .equalsExp(_db.mediaItemsTable.uuid) &
            _db.readingProgressTable.isDeleted.equals(false),
      ),
    ])
      ..where(_db.mediaItemsTable.uuid.equals(uuid));

    final row = await joined.getSingleOrNull();
    if (row == null) return null;
    final progRow = row.readTableOrNull(_db.readingProgressTable);
    return MediaItemWithProgress(
      item: _mapItem(row.readTable(_db.mediaItemsTable)),
      sourceRootPath: row.readTable(_db.mediaSourcesTable).rootPath,
      progress: progRow == null ? null : _mapProgress(progRow),
    );
  }

  @override
  Future<List<MediaChapter>> getChaptersForItem(String mediaItemUuid) =>
      getChaptersForItems([mediaItemUuid]);

  @override
  Future<List<MediaChapter>> getChaptersForItems(List<String> itemUuids) async {
    final result = <MediaChapter>[];
    // Bound the number of SQLite variables even on older SQLite builds.
    for (var i = 0; i < itemUuids.length; i += 400) {
      final batch = itemUuids.skip(i).take(400);
      final rows =
          await (_db.select(_db.mediaChaptersTable)
                ..where(
                  (t) =>
                      t.mediaItemUuid.isIn(batch) & t.isDeleted.equals(false),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.sortIndex)]))
              .get();
      result.addAll(rows.map(_mapChapter));
    }
    return result;
  }

  @override
  Future<void> touchLastOpened(String mediaItemUuid, DateTime when) async {
    final ms = when.toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        lastOpenedAt: Value(ms),
        updatedAt: Value(ms),
      ),
    );
  }

  @override
  Future<void> updateCoverCacheKey(
    String mediaItemUuid,
    String? coverCacheKey,
  ) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        coverCacheKey: Value(coverCacheKey),
        updatedAt: Value(ms),
      ),
    );
  }

  @override
  Future<void> updateItemMetadata({
    required String mediaItemUuid,
    String? title,
    String? originalTitle,
    String? author,
    String? publisher,
    int? year,
    double? rating,
    String? summary,
    String? coverCacheKey,
    bool clearAuthor = false,
    bool clearSummary = false,
    bool markUserEdited = false,
    bool resetUserEditedFields = false,
  }) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    Value<String> editedFieldsValue = const Value.absent();
    if (resetUserEditedFields) {
      editedFieldsValue = const Value('');
    } else if (markUserEdited) {
      final existing = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.uuid.equals(mediaItemUuid)))
          .getSingleOrNull();
      final nextLocked = Set<String>.from(
        decodeUserEditedFields(existing?.userEditedFields),
      );
      if (title != null) nextLocked.add(UserEditableField.title);
      if (author != null || clearAuthor) {
        nextLocked.add(UserEditableField.author);
      }
      if (summary != null || clearSummary) {
        nextLocked.add(UserEditableField.summary);
      }
      editedFieldsValue = Value(encodeUserEditedFields(nextLocked));
    }

    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        title: title != null ? Value(title) : const Value.absent(),
        originalTitle:
            originalTitle != null ? Value(originalTitle) : const Value.absent(),
        author: clearAuthor
            ? const Value(null)
            : (author != null ? Value(author) : const Value.absent()),
        publisher: publisher != null ? Value(publisher) : const Value.absent(),
        year: year != null ? Value(year) : const Value.absent(),
        rating: rating != null ? Value(rating) : const Value.absent(),
        summary: clearSummary
            ? const Value(null)
            : (summary != null ? Value(summary) : const Value.absent()),
        coverCacheKey:
            coverCacheKey != null ? Value(coverCacheKey) : const Value.absent(),
        userEditedFields: editedFieldsValue,
        updatedAt: Value(ms),
      ),
    );
  }

  @override
  Future<void> excludeItemFromIndex(String mediaItemUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final item = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.uuid.equals(mediaItemUuid)))
          .getSingleOrNull();
      if (item == null) return;

      // 1. Soft-delete the work & detach it from any collections cleanly.
      await (_db.update(_db.mediaItemsTable)
            ..where((t) => t.uuid.equals(mediaItemUuid)))
          .write(
        MediaItemsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      await (_db.update(_db.bookCollectionItemsTable)
            ..where(
              (t) =>
                  t.mediaItemUuid.equals(mediaItemUuid) &
                  t.isDeleted.equals(false),
            ))
          .write(
        BookCollectionItemsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );

      // 2. Update parent source so subsequent rescans keep this work excluded
      //    without affecting any sibling files or subdirectories.
      final source = await (_db.select(_db.mediaSourcesTable)
            ..where((t) => t.uuid.equals(item.sourceUuid)))
          .getSingleOrNull();
      if (source == null || source.isDeleted) return;

      final normRel = normalizeExcludePattern(item.relativePath);
      if (normRel.isEmpty) return;

      if (source.providerType == MediaSource.providerLocalFiles) {
        final remaining = decodeExcludePatterns(source.includedFiles)
            .where((f) => f.toLowerCase() != normRel.toLowerCase())
            .toList();
        await (_db.update(_db.mediaSourcesTable)
              ..where((t) => t.uuid.equals(source.uuid)))
            .write(
          MediaSourcesTableCompanion(
            includedFiles: Value(encodeExcludePatterns(remaining)),
            isDeleted: remaining.isEmpty
                ? const Value(true)
                : const Value.absent(),
            updatedAt: Value(nowMs),
          ),
        );
      } else {
        final nextExcluded = normalizeExcludePatterns([
          ...decodeExcludePatterns(source.excludedItems),
          normRel,
        ]);
        await (_db.update(_db.mediaSourcesTable)
              ..where((t) => t.uuid.equals(source.uuid)))
            .write(
          MediaSourcesTableCompanion(
            excludedItems: Value(encodeExcludePatterns(nextExcluded)),
            updatedAt: Value(nowMs),
          ),
        );
      }
    });
  }

  @override
  Future<void> updateChapterMetadata({
    required String chapterUuid,
    String? title,
    String? summary,
    int? seasonNumber,
    int? episodeNumber,
    String? seasonName,
    String? coverCacheKey,
    bool clearSummary = false,
    bool clearCover = false,
    bool clearSeasonName = false,
    bool clearSeasonNumber = false,
  }) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaChaptersTable)
          ..where((t) => t.uuid.equals(chapterUuid)))
        .write(
      MediaChaptersTableCompanion(
        title: title != null ? Value(title) : const Value.absent(),
        summary: clearSummary
            ? const Value(null)
            : (summary != null ? Value(summary) : const Value.absent()),
        seasonNumber: clearSeasonNumber
            ? const Value(null)
            : (seasonNumber != null
                ? Value(seasonNumber)
                : const Value.absent()),
        episodeNumber:
            episodeNumber != null ? Value(episodeNumber) : const Value.absent(),
        seasonName: clearSeasonName
            ? const Value(null)
            : (seasonName != null ? Value(seasonName) : const Value.absent()),
        coverCacheKey: clearCover
            ? const Value(null)
            : (coverCacheKey != null
                ? Value(coverCacheKey)
                : const Value.absent()),
        updatedAt: Value(ms),
      ),
    );
  }

  @override
  Future<void> clearRecentHistory({String? mediaItemUuid}) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      if (mediaItemUuid != null) {
        await (_db.update(_db.mediaItemsTable)
              ..where((t) => t.uuid.equals(mediaItemUuid)))
            .write(
          MediaItemsTableCompanion(
            lastOpenedAt: const Value(null),
            updatedAt: Value(ms),
          ),
        );
        await (_db.update(_db.readingProgressTable)
              ..where((t) => t.mediaItemUuid.equals(mediaItemUuid)))
            .write(
          ReadingProgressTableCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(ms),
          ),
        );
        await (_db.update(_db.chapterReadingProgressTable)
              ..where((t) => t.mediaItemUuid.equals(mediaItemUuid)))
            .write(
          ChapterReadingProgressTableCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(ms),
          ),
        );
      } else {
        await _db.update(_db.mediaItemsTable).write(
              MediaItemsTableCompanion(
                lastOpenedAt: const Value(null),
                updatedAt: Value(ms),
              ),
            );
        await _db.update(_db.readingProgressTable).write(
              ReadingProgressTableCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(ms),
              ),
            );
        await _db.update(_db.chapterReadingProgressTable).write(
              ChapterReadingProgressTableCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(ms),
              ),
            );
      }
    });
  }

  @override
  Future<Set<String>> getAllReferencedCoverKeys() async {
    final keys = <String>{};
    final items = await (_db.select(_db.mediaItemsTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    for (final item in items) {
      if (item.coverCacheKey != null && item.coverCacheKey!.isNotEmpty) {
        keys.add(item.coverCacheKey!);
      }
      if (item.mediaType == MediaType.video.value) {
        keys.add('video_backdrop_${item.uuid}.jpg');
      }
    }

    final chapters = await (_db.select(_db.mediaChaptersTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    for (final ch in chapters) {
      if (ch.coverCacheKey != null && ch.coverCacheKey!.isNotEmpty) {
        keys.add(ch.coverCacheKey!);
      }
    }

    final collections = await (_db.select(_db.bookCollectionsTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    for (final col in collections) {
      if (col.coverCacheKey != null && col.coverCacheKey!.isNotEmpty) {
        keys.add(col.coverCacheKey!);
      }
    }
    return keys;
  }

  @override
  Future<void> updateItemShelfStatus(
    String mediaItemUuid,
    ShelfStatus status,
  ) => batchUpdateShelfStatus([mediaItemUuid], status);

  @override
  Future<void> batchUpdateShelfStatus(
    List<String> mediaItemUuids,
    ShelfStatus status,
  ) async {
    if (mediaItemUuids.isEmpty) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      for (final ids in mediaItemUuids.slices(500)) {
        await (_db.update(
          _db.mediaItemsTable,
        )..where((t) => t.uuid.isIn(ids))).write(
          MediaItemsTableCompanion(
            shelfStatus: Value(status.value),
            updatedAt: Value(now.millisecondsSinceEpoch),
          ),
        );
        await ContinueHistory(_db)
            .markCompleted(ids, status == ShelfStatus.completed, now);
      }
    });
  }

  @override
  Future<void> updateItemUserRating(String mediaItemUuid, int rating) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        userRating: Value(rating.clamp(0, 5)),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> updateItemAudioCategory(
    String mediaItemUuid,
    AudioCategory category,
  ) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        audioCategory: Value(category.value),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> updateItemTags(String mediaItemUuid, List<String> tags) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        tagsJson: Value(_encodeTagsJson(tags)),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> batchAddTag(List<String> mediaItemUuids, String tagName) async {
    final cleanTag = tagName.trim();
    if (mediaItemUuids.isEmpty || cleanTag.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final rows = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.uuid.isIn(mediaItemUuids)))
          .get();
      for (final row in rows) {
        final tags = _decodeTagsJson(row.tagsJson);
        if (tags.any((t) => t.toLowerCase() == cleanTag.toLowerCase())) {
          continue;
        }
        await (_db.update(_db.mediaItemsTable)
              ..where((t) => t.uuid.equals(row.uuid)))
            .write(
          MediaItemsTableCompanion(
            tagsJson: Value(_encodeTagsJson([...tags, cleanTag])),
            updatedAt: Value(nowMs),
          ),
        );
      }
    });
  }

  @override
  Future<List<MediaItemWithProgress>> getAllActiveItems({
    MediaType? type,
  }) async {
    final sources = await (_db.select(
      _db.mediaSourcesTable,
    )..where((t) => t.isDeleted.equals(false))).get();
    final sourceMap = {for (final s in sources) s.uuid: s.rootPath};
    final query = _db.select(_db.mediaItemsTable)
      ..where((t) => t.isDeleted.equals(false));
    if (type != null) query.where((t) => t.mediaType.equals(type.value));
    final items = await query.get();
    final progresses = await (_db.select(_db.readingProgressTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    final progressMap = {
      for (final p in progresses) p.mediaItemUuid: _mapProgress(p),
    };
    return [
      for (final row in items)
        if (sourceMap.containsKey(row.sourceUuid))
          MediaItemWithProgress(
            item: _mapItem(row),
            sourceRootPath: sourceMap[row.sourceUuid]!,
            progress: progressMap[row.uuid],
          ),
    ];
  }
}

class DriftReadingProgressRepository implements ReadingProgressRepository {
  DriftReadingProgressRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Future<ReadingProgress?> getProgress(String mediaItemUuid) async {
    final row = await (_db.select(_db.readingProgressTable)
          ..where(
            (t) =>
                t.mediaItemUuid.equals(mediaItemUuid) &
                t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    return row == null ? null : _mapProgress(row);
  }

  /// A player can still hold the original playlist while a scan splits it.
  Future<({String owner, int index, int count})?> _updatedVideoPlaylist(
    String owner,
    String? chapterUuid,
    int totalPages,
  ) async {
    if (chapterUuid == null) return null;
    final chapters = _db.mediaChaptersTable;
    final items = _db.mediaItemsTable;
    final query =
        _db.select(chapters).join([
          innerJoin(items, items.uuid.equalsExp(chapters.mediaItemUuid)),
        ])..where(
          chapters.uuid.equals(chapterUuid) &
              chapters.isDeleted.equals(false) &
              (items.videoSeriesPath.isNotNull() |
                  items.subType.equals(MediaSubType.videoCollection.value)),
        );
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final item = row.readTable(items);
    if (item.uuid == owner && item.unitCount == totalPages) return null;
    final playlist = await storedVideoPlaylist(_db, item.uuid);
    final index = playlist.indexWhere((chapter) => chapter.uuid == chapterUuid);
    return index < 0 ? null : (owner: item.uuid, index: index, count: playlist.length);
  }

  @override
  Future<void> saveProgress({
    required String mediaItemUuid,
    String? chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  }) => _db.transaction(() async {
    final current = await _updatedVideoPlaylist(mediaItemUuid, chapterUuid, totalPages);
    if (current != null && current.count > 0) {
      mediaItemUuid = current.owner;
      pageIndex = current.index;
      totalPages = current.count;
      progressRatio = (pageIndex + scrollFraction) / totalPages;
    }
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = await (_db.select(_db.readingProgressTable)
          ..where((t) => t.mediaItemUuid.equals(mediaItemUuid)))
        .getSingleOrNull();

    final clampedRatio = progressRatio.clamp(0.0, 1.0);
    final clampedScroll = scrollFraction.clamp(0.0, 1.0);

    if (existing == null) {
      await _db.into(_db.readingProgressTable).insert(
            ReadingProgressTableCompanion.insert(
              uuid: _uuid.v4(),
              mediaItemUuid: mediaItemUuid,
              chapterUuid: Value(chapterUuid),
              pageIndex: Value(pageIndex),
              totalPages: Value(totalPages),
              scrollFraction: Value(clampedScroll),
              progressRatio: Value(clampedRatio),
              locatorJson: Value(locatorJson),
              lastReadAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
    } else {
      await (_db.update(_db.readingProgressTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        ReadingProgressTableCompanion(
          chapterUuid: Value(chapterUuid),
          pageIndex: Value(pageIndex),
          totalPages: Value(totalPages),
          scrollFraction: Value(clampedScroll),
          progressRatio: Value(clampedRatio),
          locatorJson: Value(locatorJson),
          lastReadAt: Value(nowMs),
          updatedAt: Value(nowMs),
          isDeleted: const Value(false),
        ),
      );
    }

    final itemRow = await (_db.select(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .getSingleOrNull();
    Value<String> nextShelfStatus = const Value.absent();
    var becameCompleted = false;
    if (itemRow != null) {
      final currentStatus = ShelfStatus.fromValue(itemRow.shelfStatus);
      if (clampedRatio >= 0.98 &&
          currentStatus != ShelfStatus.onHold &&
          currentStatus != ShelfStatus.completed) {
        nextShelfStatus = Value(ShelfStatus.completed.value);
        becameCompleted = true;
      } else if ((clampedRatio > 0.005 || pageIndex > 0) &&
          currentStatus == ShelfStatus.unread) {
        nextShelfStatus = Value(ShelfStatus.reading.value);
      }
    }

    await (_db.update(_db.mediaItemsTable)
          ..where((t) => t.uuid.equals(mediaItemUuid)))
        .write(
      MediaItemsTableCompanion(
        lastOpenedAt: Value(nowMs),
        shelfStatus: nextShelfStatus,
        updatedAt: Value(nowMs),
      ),
    );

    if (itemRow != null) {
      final advancedPage = pageIndex != (existing?.pageIndex ?? pageIndex);
      if (advancedPage || becameCompleted) {
        try {
          // Real active reading/playback duration is recorded precisely by
          // `MediaActivityTracker` (foreground + 5-min idle guard for reading;
          // continuous playback tracking for video/audio/TTS). Here we only
          // record unit & completion milestones to prevent double-counting.
          await DriftLibraryOrganizationRepository(_db).recordActivity(
            dateKey: formatActivityDateKey(DateTime.now()),
            mediaType: MediaType.fromValue(itemRow.mediaType),
            durationSec: 0,
            unitsCompleted: advancedPage ? 1 : 0,
            worksCompleted: becameCompleted ? 1 : 0,
          );
        } catch (_) {}
      }
    }
  });

  @override
  Future<Map<String, double>> videoChapterFractions(
    String mediaItemUuid,
  ) async {
    final chapters = _db.chapterReadingProgressTable;
    final rows =
        await (_db.select(chapters)..where(
              (row) =>
                  row.mediaItemUuid.equals(mediaItemUuid) &
                  row.isDeleted.equals(false),
            ))
            .get();
    final work = await getProgress(mediaItemUuid);
    final result = {
      for (final row in rows) row.chapterUuid: row.scrollFraction,
    };
    if (work != null && work.chapterUuid != null) {
      final checkpoint = rows
          .where((r) => r.chapterUuid == work.chapterUuid)
          .firstOrNull;
      if (checkpoint == null ||
          checkpoint.updatedAt < work.updatedAt.millisecondsSinceEpoch) {
        result[work.chapterUuid!] = work.scrollFraction;
      }
    }
    return result;
  }

  @override
  Future<ReadingProgress?> getChapterProgress(
    String mediaItemUuid,
    String chapterUuid,
  ) async {
    if (chapterUuid.isEmpty) return null;
    final row = await (_db.select(_db.chapterReadingProgressTable)
          ..where(
            (t) =>
                t.mediaItemUuid.equals(mediaItemUuid) &
                t.chapterUuid.equals(chapterUuid) &
                t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    return row == null ? null : _mapChapterProgress(row);
  }

  @override
  Future<void> saveChapterProgress({
    required String mediaItemUuid,
    required String chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  }) => _db.transaction(() async {
    final current = await _updatedVideoPlaylist(mediaItemUuid, chapterUuid, totalPages);
    if (current != null && current.count > 0) {
      mediaItemUuid = current.owner;
      pageIndex = current.index;
      totalPages = current.count;
    }
    if (chapterUuid.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = await (_db.select(_db.chapterReadingProgressTable)
          ..where(
            (t) =>
                t.mediaItemUuid.equals(mediaItemUuid) &
                t.chapterUuid.equals(chapterUuid),
          ))
        .getSingleOrNull();

    final clampedRatio = progressRatio.clamp(0.0, 1.0);
    final clampedScroll = scrollFraction.clamp(0.0, 1.0);

    if (existing == null) {
      await _db.into(_db.chapterReadingProgressTable).insert(
            ChapterReadingProgressTableCompanion.insert(
              uuid: _uuid.v4(),
              mediaItemUuid: mediaItemUuid,
              chapterUuid: chapterUuid,
              pageIndex: Value(pageIndex),
              totalPages: Value(totalPages),
              scrollFraction: Value(clampedScroll),
              progressRatio: Value(clampedRatio),
              locatorJson: Value(locatorJson),
              lastReadAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
    } else {
      await (_db.update(_db.chapterReadingProgressTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        ChapterReadingProgressTableCompanion(
          pageIndex: Value(pageIndex),
          totalPages: Value(totalPages),
          scrollFraction: Value(clampedScroll),
          progressRatio: Value(clampedRatio),
          locatorJson: Value(locatorJson),
          lastReadAt: Value(nowMs),
          updatedAt: Value(nowMs),
          isDeleted: const Value(false),
        ),
      );
    }
  });
}

ReadingProgress _mapChapterProgress(ChapterReadingProgressTableData row) =>
    ReadingProgress(
      uuid: row.uuid,
      mediaItemUuid: row.mediaItemUuid,
      chapterUuid: row.chapterUuid,
      pageIndex: row.pageIndex,
      totalPages: row.totalPages,
      scrollFraction: row.scrollFraction,
      progressRatio: row.progressRatio,
      locatorJson: row.locatorJson,
      lastReadAt: DateTime.fromMillisecondsSinceEpoch(
        row.lastReadAt,
        isUtc: true,
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

class DriftBookmarkRepository implements BookmarkRepository {
  DriftBookmarkRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Future<List<BookmarkSearchHit>> searchBookmarks(String query) {
    return _db
        .customSelect(
          '''
      SELECT b.*, coalesce(m.title, nullif(h.work_title, ''), f.title, s.name) AS work_title
      FROM bookmarks b
      LEFT JOIN media_items m ON m.uuid = b.media_item_uuid AND m.is_deleted = 0
      LEFT JOIN media_sources ms ON ms.uuid = m.source_uuid AND ms.is_deleted = 0
      LEFT JOIN online_sources s ON substr(b.media_item_uuid, 1, 8) = 'online::'
        AND s.uuid = substr(substr(b.media_item_uuid, 9), 1, instr(substr(b.media_item_uuid, 9), '::') - 1)
        AND s.is_deleted = 0
      LEFT JOIN online_reading_progress h ON h.source_uuid = s.uuid AND h.is_deleted = 0
        AND h.work_key = substr(b.media_item_uuid, 11 + length(s.uuid))
      LEFT JOIN online_favorites f ON f.source_uuid = s.uuid AND f.is_deleted = 0
        AND f.work_key = substr(b.media_item_uuid, 11 + length(s.uuid))
      WHERE b.is_deleted = 0 AND (ms.uuid IS NOT NULL OR s.uuid IS NOT NULL)
        AND (instr(lower(b.title), lower(?1)) > 0 OR instr(lower(b.excerpt), lower(?1)) > 0)
      ORDER BY b.updated_at DESC, b.uuid
      LIMIT 80
    ''',
          variables: [Variable.withString(query.trim())],
        )
        .map(
          (row) => (
            bookmark: _mapBookmark(_db.bookmarksTable.map(row.data)),
            workTitle: row.read<String>('work_title'),
          ),
        )
        .get();
  }

  @override
  Stream<List<BookBookmark>> watchBookmarks(String mediaItemUuid) {
    final q = _db.select(_db.bookmarksTable)
      ..where(
        (t) => t.mediaItemUuid.equals(mediaItemUuid) & t.isDeleted.equals(false),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return q.watch().map((rows) => rows.map(_mapBookmark).toList());
  }

  @override
  Future<List<BookBookmark>> getBookmarks(String mediaItemUuid) async {
    final rows = await (_db.select(_db.bookmarksTable)
          ..where(
            (t) =>
                t.mediaItemUuid.equals(mediaItemUuid) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    return rows.map(_mapBookmark).toList();
  }

  @override
  Future<BookBookmark> addBookmark({
    required String mediaItemUuid,
    String? chapterUuid,
    required String title,
    String excerpt = '',
    required int pageIndex,
    String? locatorJson,
  }) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final uuid = _uuid.v4();
    await _db.into(_db.bookmarksTable).insert(
          BookmarksTableCompanion.insert(
            uuid: uuid,
            mediaItemUuid: mediaItemUuid,
            chapterUuid: Value(chapterUuid),
            title: title,
            excerpt: Value(excerpt),
            pageIndex: Value(pageIndex),
            locatorJson: Value(locatorJson),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
    return BookBookmark(
      uuid: uuid,
      mediaItemUuid: mediaItemUuid,
      chapterUuid: chapterUuid,
      title: title,
      excerpt: excerpt,
      pageIndex: pageIndex,
      locatorJson: locatorJson,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> softDeleteBookmark(String bookmarkUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.bookmarksTable)
          ..where((t) => t.uuid.equals(bookmarkUuid)))
        .write(
      BookmarksTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }
}

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._db);

  final AppDatabase _db;
  static const String _keyAppSettings = 'app_settings_v1';

  @override
  Future<AppSettings> loadSettings() async {
    final row = await (_db.select(_db.appPreferencesTable)
          ..where((t) => t.key.equals(_keyAppSettings)))
        .getSingleOrNull();
    if (row == null) return const AppSettings();
    try {
      final map = jsonDecode(row.valueJson) as Map<String, dynamic>;
      final rawScraper = map['videoScraperSettings'] is Map<String, dynamic>
          ? VideoScraperSettings.fromJson(
              map['videoScraperSettings'] as Map<String, dynamic>,
            )
          : const VideoScraperSettings();
      final decryptedKey = SecretCipher.unprotect(rawScraper.tmdbApiKey);
      final scraper = rawScraper.copyWith(tmdbApiKey: decryptedKey);

      final rawPlayer = map['videoPlayerSettings'] is Map<String, dynamic>
          ? VideoPlayerSettings.fromJson(
              map['videoPlayerSettings'] as Map<String, dynamic>,
            )
          : const VideoPlayerSettings();
      final decryptedSubKey =
          SecretCipher.unprotect(rawPlayer.openSubtitlesApiKey);
      final videoPlayer =
          rawPlayer.copyWith(openSubtitlesApiKey: decryptedSubKey);

      final rawWebDav = map['webDavSyncSettings'] is Map<String, dynamic>
          ? WebDavSyncSettings.fromJson(
              map['webDavSyncSettings'] as Map<String, dynamic>,
            )
          : const WebDavSyncSettings();
      final decryptedWebDavPwd = SecretCipher.unprotect(rawWebDav.password);
      final webDavSync = rawWebDav.copyWith(password: decryptedWebDavPwd);

      final rawAi = map['aiAssistantSettings'] is Map<String, dynamic>
          ? AiAssistantSettings.fromJson(
              map['aiAssistantSettings'] as Map<String, dynamic>,
            )
          : const AiAssistantSettings();
      final aiSettings = rawAi.copyWith(
        profiles: [
          for (final p in rawAi.profiles)
            p.copyWith(apiKey: SecretCipher.unprotect(p.apiKey)),
        ],
        asr: rawAi.asr.copyWith(
          apiKey: SecretCipher.unprotect(rawAi.asr.apiKey),
        ),
        voiceReply: rawAi.voiceReply.copyWith(
          overrideApiKey: SecretCipher.unprotect(
            rawAi.voiceReply.overrideApiKey,
          ),
        ),
      );

      final loaded = AppSettings(
        themePreference: AppThemePreference.fromValue(
          map['themePreference'] as String? ?? 'system',
        ),
        localePreference: AppLocalePreference.fromValue(
          map['localePreference'] as String? ?? 'zh',
        ),
        customVideoPlayerPath: map['customVideoPlayerPath'] as String? ?? '',
        windowCloseBehavior: WindowCloseBehavior.fromValue(
          map['windowCloseBehavior'] as String?,
        ),
        updateCheckSource:
            ((map['updateCheckSource'] as String?)?.trim().isNotEmpty == true)
                ? (map['updateCheckSource'] as String).trim()
                : kAppRepositorySlug,
        coverCacheMaxSizeMb:
            (map['coverCacheMaxSizeMb'] as num?)?.toInt() ?? 0,
        sidebarExpanded: map['sidebarExpanded'] as bool? ?? true,
        sidebarWidth:
            ((map['sidebarWidth'] as num?)?.toDouble() ?? 218.0)
                .clamp(176.0, 280.0),
        sidebarCollectionsExpanded:
            map['sidebarCollectionsExpanded'] as bool? ?? true,
        metadataSyncVersion:
            (map['metadataSyncVersion'] as num?)?.toInt() ?? 0,
        comicSettings: map['comicSettings'] is Map<String, dynamic>
            ? ComicReaderSettings.fromJson(
                map['comicSettings'] as Map<String, dynamic>,
              )
            : const ComicReaderSettings(),
        reflowSettings: map['reflowSettings'] is Map<String, dynamic>
            ? ReflowReaderSettings.fromJson(
                map['reflowSettings'] as Map<String, dynamic>,
              )
            : const ReflowReaderSettings(),
        pdfSettings: map['pdfSettings'] is Map<String, dynamic>
            ? PdfReaderSettings.fromJson(
                map['pdfSettings'] as Map<String, dynamic>,
              )
            : const PdfReaderSettings(),
        videoScraperSettings: scraper,
        videoPlayerSettings: videoPlayer,
        audioPlayerSettings: map['audioPlayerSettings'] is Map<String, dynamic>
            ? AudioPlayerSettings.fromJson(
                map['audioPlayerSettings'] as Map<String, dynamic>,
              )
            : const AudioPlayerSettings(),
        onlineSourceSettings:
            map['onlineSourceSettings'] is Map<String, dynamic>
                ? OnlineSourceSettings.fromJson(
                    map['onlineSourceSettings'] as Map<String, dynamic>,
                  )
                : const OnlineSourceSettings(),
        webDavSyncSettings: webDavSync,
        aiAssistantSettings: aiSettings,
      );

      // Opportunistically migrate legacy plaintext API keys/passwords to DPAPI at rest.
      final aiHasPlaintext = rawAi.profiles.any(
            (p) => p.apiKey.isNotEmpty && !SecretCipher.isProtected(p.apiKey),
          ) ||
          (rawAi.asr.apiKey.isNotEmpty &&
              !SecretCipher.isProtected(rawAi.asr.apiKey)) ||
          (rawAi.voiceReply.overrideApiKey.isNotEmpty &&
              !SecretCipher.isProtected(rawAi.voiceReply.overrideApiKey));
      final needsMigrate = (rawScraper.tmdbApiKey.isNotEmpty &&
              !SecretCipher.isProtected(rawScraper.tmdbApiKey)) ||
          (rawPlayer.openSubtitlesApiKey.isNotEmpty &&
              !SecretCipher.isProtected(rawPlayer.openSubtitlesApiKey)) ||
          (rawWebDav.password.isNotEmpty &&
              !SecretCipher.isProtected(rawWebDav.password)) ||
          aiHasPlaintext;
      if (needsMigrate) {
        try {
          await saveSettings(loaded);
        } catch (_) {}
      }
      return loaded;
    } catch (_) {
      return const AppSettings();
    }
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final scraperJson = settings.videoScraperSettings.toJson();
    scraperJson['tmdbApiKey'] =
        SecretCipher.protect(settings.videoScraperSettings.tmdbApiKey);
    final playerJson = settings.videoPlayerSettings.toJson();
    playerJson['openSubtitlesApiKey'] =
        SecretCipher.protect(settings.videoPlayerSettings.openSubtitlesApiKey);
    final webDavJson = settings.webDavSyncSettings.toJson();
    webDavJson['password'] =
        SecretCipher.protect(settings.webDavSyncSettings.password);
    final protectedAi = settings.aiAssistantSettings.copyWith(
      profiles: [
        for (final p in settings.aiAssistantSettings.profiles)
          p.copyWith(apiKey: SecretCipher.protect(p.apiKey)),
      ],
      asr: settings.aiAssistantSettings.asr.copyWith(
        apiKey: SecretCipher.protect(settings.aiAssistantSettings.asr.apiKey),
      ),
      voiceReply: settings.aiAssistantSettings.voiceReply.copyWith(
        overrideApiKey: SecretCipher.protect(
          settings.aiAssistantSettings.voiceReply.overrideApiKey,
        ),
      ),
    );
    final payload = jsonEncode({
      'themePreference': settings.themePreference.value,
      'localePreference': settings.localePreference.value,
      'customVideoPlayerPath': settings.customVideoPlayerPath,
      'windowCloseBehavior': settings.windowCloseBehavior.value,
      'updateCheckSource': settings.updateCheckSource.trim(),
      'coverCacheMaxSizeMb': settings.coverCacheMaxSizeMb,
      'sidebarExpanded': settings.sidebarExpanded,
      'sidebarWidth': settings.sidebarWidth.clamp(176.0, 280.0),
      'sidebarCollectionsExpanded': settings.sidebarCollectionsExpanded,
      'metadataSyncVersion': settings.metadataSyncVersion,
      'comicSettings': settings.comicSettings.toJson(),
      'reflowSettings': settings.reflowSettings.toJson(),
      'pdfSettings': settings.pdfSettings.toJson(),
      'videoScraperSettings': scraperJson,
      'videoPlayerSettings': playerJson,
      'audioPlayerSettings': settings.audioPlayerSettings.toJson(),
      'onlineSourceSettings': settings.onlineSourceSettings.toJson(),
      'webDavSyncSettings': webDavJson,
      'aiAssistantSettings': protectedAi.toJson(),
    });
    await _db.into(_db.appPreferencesTable).insertOnConflictUpdate(
          AppPreferencesTableCompanion.insert(
            key: _keyAppSettings,
            valueJson: payload,
            updatedAt: nowMs,
          ),
        );
  }
}

BookCollection _mapCollection(BookCollectionsTableData row) => BookCollection(
      uuid: row.uuid,
      title: row.title,
      mediaType: MediaType.fromValue(row.mediaType),
      coverCacheKey: row.coverCacheKey,
      sortOrder: row.sortOrder,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

class DriftBookCollectionRepository implements BookCollectionRepository {
  DriftBookCollectionRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Stream<List<BookCollectionWithItems>> watchCollections() {
    final query = _db.select(_db.bookCollectionsTable).join([
      leftOuterJoin(
        _db.bookCollectionItemsTable,
        _db.bookCollectionItemsTable.collectionUuid
                .equalsExp(_db.bookCollectionsTable.uuid) &
            _db.bookCollectionItemsTable.isDeleted.equals(false),
      ),
      leftOuterJoin(
        _db.mediaItemsTable,
        _db.mediaItemsTable.uuid
                .equalsExp(_db.bookCollectionItemsTable.mediaItemUuid) &
            _db.mediaItemsTable.isDeleted.equals(false),
      ),
      leftOuterJoin(
        _db.mediaSourcesTable,
        _db.mediaSourcesTable.uuid.equalsExp(_db.mediaItemsTable.sourceUuid) &
            _db.mediaSourcesTable.isDeleted.equals(false),
      ),
      leftOuterJoin(
        _db.readingProgressTable,
        _db.readingProgressTable.mediaItemUuid
                .equalsExp(_db.mediaItemsTable.uuid) &
            _db.readingProgressTable.isDeleted.equals(false),
      ),
    ])
      ..where(_db.bookCollectionsTable.isDeleted.equals(false));

    return query.watch().map((rows) {
      final collectionsById = <String, BookCollection>{};
      final itemsByCollection =
          <String, List<({int sortIndex, MediaItemWithProgress entry})>>{};

      for (final row in rows) {
        final colRow = row.readTable(_db.bookCollectionsTable);
        collectionsById.putIfAbsent(colRow.uuid, () => _mapCollection(colRow));

        final linkRow = row.readTableOrNull(_db.bookCollectionItemsTable);
        final itemRow = row.readTableOrNull(_db.mediaItemsTable);
        final sourceRow = row.readTableOrNull(_db.mediaSourcesTable);
        if (linkRow != null && itemRow != null && sourceRow != null) {
          final progRow = row.readTableOrNull(_db.readingProgressTable);
          itemsByCollection.putIfAbsent(colRow.uuid, () => []).add((
            sortIndex: linkRow.sortIndex,
            entry: MediaItemWithProgress(
              item: _mapItem(itemRow),
              sourceRootPath: sourceRow.rootPath,
              progress: progRow == null ? null : _mapProgress(progRow),
            ),
          ));
        }
      }

      final result = <BookCollectionWithItems>[];
      for (final col in collectionsById.values) {
        final members = itemsByCollection[col.uuid] ?? const [];
        final sorted = [...members]..sort((a, b) {
            final idxCmp = a.sortIndex.compareTo(b.sortIndex);
            if (idxCmp != 0) return idxCmp;
            return naturalCompare(a.entry.item.title, b.entry.item.title);
          });
        result.add(
          BookCollectionWithItems(
            collection: col,
            items: sorted.map((m) => m.entry).toList(),
          ),
        );
      }
      result.sort((a, b) {
        final sa = a.collection.sortOrder;
        final sb = b.collection.sortOrder;
        if (sa != sb) {
          if (sa > 0 && sb > 0) return sa.compareTo(sb);
          if (sa > 0) return -1;
          if (sb > 0) return 1;
        }
        return naturalCompare(a.collection.title, b.collection.title);
      });
      return result;
    });
  }

  @override
  Stream<BookCollectionWithItems?> watchCollectionByUuid(String collectionUuid) {
    return watchCollections().map(
      (list) => list
          .where((c) => c.collection.uuid == collectionUuid)
          .firstOrNull,
    );
  }

  @override
  Future<BookCollection> createCollection({
    required String title,
    required List<String> mediaItemUuids,
    MediaType? mediaType,
  }) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final colUuid = _uuid.v4();
    final trimmed = title.trim();

    // Resolve explicit mediaType or infer automatically from the first member item
    // so collections are always scoped to a single media type (book / comic / video).
    var resolvedType = mediaType;
    if (resolvedType == null && mediaItemUuids.isNotEmpty) {
      final firstItem = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.uuid.isIn(mediaItemUuids))
            ..limit(1))
          .getSingleOrNull();
      if (firstItem != null) {
        resolvedType = MediaType.fromValue(firstItem.mediaType);
      }
    }
    final effectiveType = resolvedType ?? MediaType.book;

    // If the user has already established a custom sidebar collection order,
    // append newly created collections at the bottom (`maxSortOrder + 1`).
    final existingActive = await (_db.select(_db.bookCollectionsTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    final maxSortOrder = existingActive.fold<int>(
      0,
      (m, r) => r.sortOrder > m ? r.sortOrder : m,
    );
    final assignedSortOrder = maxSortOrder > 0 ? maxSortOrder + 1 : 0;

    await _db.into(_db.bookCollectionsTable).insert(
          BookCollectionsTableCompanion.insert(
            uuid: colUuid,
            title: trimmed,
            mediaType: Value(effectiveType.value),
            sortOrder: Value(assignedSortOrder),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );

    if (mediaItemUuids.isNotEmpty) {
      await addBooksToCollection(
        collectionUuid: colUuid,
        mediaItemUuids: mediaItemUuids,
      );
    }

    return BookCollection(
      uuid: colUuid,
      title: trimmed,
      mediaType: effectiveType,
      sortOrder: assignedSortOrder,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> addBooksToCollection({
    required String collectionUuid,
    required List<String> mediaItemUuids,
  }) async {
    if (mediaItemUuids.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;

    await _db.transaction(() async {
      // Load titles of target items so newly added volumes sort naturally (Vol 1, 2, 10)
      final itemRows = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.uuid.isIn(mediaItemUuids)))
          .get();
      final itemById = {for (final r in itemRows) r.uuid: r};
      final orderedIds = mediaItemUuids.toSet().toList()
        ..sort((a, b) {
          final ta = itemById[a]?.title ?? a;
          final tb = itemById[b]?.title ?? b;
          return naturalCompare(ta, tb);
        });

      // Soft-delete any active membership of these books in OTHER collections
      // so a book belongs to at most one active collection on the shelf.
      await (_db.update(_db.bookCollectionItemsTable)
            ..where(
              (t) =>
                  t.mediaItemUuid.isIn(orderedIds) &
                  t.collectionUuid.isNotValue(collectionUuid) &
                  t.isDeleted.equals(false),
            ))
          .write(
        BookCollectionItemsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );

      final existingInTarget = await (_db.select(_db.bookCollectionItemsTable)
            ..where((t) => t.collectionUuid.equals(collectionUuid)))
          .get();
      final existingByMediaId = {
        for (final r in existingInTarget) r.mediaItemUuid: r,
      };
      var nextSortIndex = existingInTarget
              .where((r) => !r.isDeleted)
              .fold<int>(-1, (m, r) => r.sortIndex > m ? r.sortIndex : m) +
          1;

      for (final mediaId in orderedIds) {
        final existing = existingByMediaId[mediaId];
        if (existing != null) {
          if (existing.isDeleted) {
            await (_db.update(_db.bookCollectionItemsTable)
                  ..where((t) => t.uuid.equals(existing.uuid)))
                .write(
              BookCollectionItemsTableCompanion(
                sortIndex: Value(nextSortIndex++),
                isDeleted: const Value(false),
                updatedAt: Value(nowMs),
              ),
            );
          }
        } else {
          await _db.into(_db.bookCollectionItemsTable).insert(
                BookCollectionItemsTableCompanion.insert(
                  uuid: _uuid.v4(),
                  collectionUuid: collectionUuid,
                  mediaItemUuid: mediaId,
                  sortIndex: Value(nextSortIndex++),
                  createdAt: nowMs,
                  updatedAt: nowMs,
                ),
              );
        }
      }

      // Touch collection updatedAt
      await (_db.update(_db.bookCollectionsTable)
            ..where((t) => t.uuid.equals(collectionUuid)))
          .write(
        BookCollectionsTableCompanion(updatedAt: Value(nowMs)),
      );
    });
  }

  @override
  Future<void> removeBookFromCollection({
    required String collectionUuid,
    required String mediaItemUuid,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.bookCollectionItemsTable)
          ..where(
            (t) =>
                t.collectionUuid.equals(collectionUuid) &
                t.mediaItemUuid.equals(mediaItemUuid) &
                t.isDeleted.equals(false),
          ))
        .write(
      BookCollectionItemsTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> renameCollection({
    required String collectionUuid,
    required String newTitle,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.bookCollectionsTable)
          ..where((t) => t.uuid.equals(collectionUuid)))
        .write(
      BookCollectionsTableCompanion(
        title: Value(newTitle.trim()),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> reorderCollections(List<String> orderedCollectionUuids) async {
    if (orderedCollectionUuids.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final seen = <String>{};
      var order = 1;
      for (final id in orderedCollectionUuids) {
        if (!seen.add(id)) continue;
        await (_db.update(_db.bookCollectionsTable)
              ..where((t) => t.uuid.equals(id) & t.isDeleted.equals(false)))
            .write(
          BookCollectionsTableCompanion(
            sortOrder: Value(order++),
            updatedAt: Value(nowMs),
          ),
        );
      }
      // Preserve relative order of any active collections not in the sidebar list
      // (e.g. empty collections) after the explicitly ordered ones.
      final rest = await (_db.select(_db.bookCollectionsTable)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      final trailing = rest.where((r) => !seen.contains(r.uuid)).toList()
        ..sort((a, b) {
          if (a.sortOrder != b.sortOrder) {
            if (a.sortOrder > 0 && b.sortOrder > 0) {
              return a.sortOrder.compareTo(b.sortOrder);
            }
            if (a.sortOrder > 0) return -1;
            if (b.sortOrder > 0) return 1;
          }
          return naturalCompare(a.title, b.title);
        });
      for (final r in trailing) {
        await (_db.update(_db.bookCollectionsTable)
              ..where((t) => t.uuid.equals(r.uuid)))
            .write(
          BookCollectionsTableCompanion(
            sortOrder: Value(order++),
            updatedAt: Value(nowMs),
          ),
        );
      }
    });
  }

  @override
  Future<void> softDeleteCollection(String collectionUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.bookCollectionsTable)
            ..where((t) => t.uuid.equals(collectionUuid)))
          .write(
        BookCollectionsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      await (_db.update(_db.bookCollectionItemsTable)
            ..where((t) => t.collectionUuid.equals(collectionUuid)))
          .write(
        BookCollectionItemsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
    });
  }
}

OnlineRuleSource _mapOnlineSource(OnlineSourcesTableData row) {
  Map<String, dynamic> decoded = const {};
  try {
    final obj = jsonDecode(row.ruleJson);
    if (obj is Map) {
      decoded = OnlineRuleSecrets.unprotectRuleMap(
        Map<String, dynamic>.from(obj),
      );
    }
  } catch (_) {}
  return OnlineRuleSource.fromRuleJson(
    decoded,
    uuid: row.uuid,
    enabledOverride: row.enabled,
    sortOrder: row.sortOrder,
    lastError: row.lastError,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
  ).copyWith(
    name: row.name,
    groupName: row.groupName,
    mediaType: MediaType.fromValue(row.mediaType),
    baseUrl: row.baseUrl,
  );
}

class DriftOnlineSourceRepository implements OnlineSourceRepository {
  DriftOnlineSourceRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();
  Future<void>? _secretMigrateFuture;

  Future<void> _ensureSecretsProtected() {
    return _secretMigrateFuture ??= () async {
      try {
        final rows = await _db.select(_db.onlineSourcesTable).get();
        for (final row in rows) {
          if (!OnlineRuleSecrets.needsProtect(row.ruleJson)) continue;
          final mapped = _mapOnlineSource(row);
          final protectedJson = jsonEncode(
            OnlineRuleSecrets.protectRuleMap(mapped.toRuleJson()),
          );
          await (_db.update(_db.onlineSourcesTable)
                ..where((t) => t.uuid.equals(row.uuid)))
              .write(
            OnlineSourcesTableCompanion(
              ruleJson: Value(protectedJson),
              updatedAt: Value(DateTime.now().toUtc().millisecondsSinceEpoch),
            ),
          );
        }
      } catch (_) {
        // Fail-closed: leave existing rows readable; next upsert will protect.
      }
    }();
  }

  @override
  Stream<List<OnlineRuleSource>> watchSources({MediaType? mediaType}) {
    unawaited(_ensureSecretsProtected());
    final q = _db.select(_db.onlineSourcesTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ]);
    return q.watch().map((rows) => rows.map(_mapOnlineSource).toList());
  }

  @override
  Future<List<OnlineRuleSource>> getActiveSources({MediaType? mediaType}) async {
    await _ensureSecretsProtected();
    final q = _db.select(_db.onlineSourcesTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ]);
    final rows = await q.get();
    return rows.map(_mapOnlineSource).toList();
  }

  @override
  Future<OnlineRuleSource?> getByUuid(String uuid) async {
    await _ensureSecretsProtected();
    final row = await (_db.select(_db.onlineSourcesTable)
          ..where((t) => t.uuid.equals(uuid) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    return row == null ? null : _mapOnlineSource(row);
  }

  @override
  Future<OnlineRuleSource> upsertSource(OnlineRuleSource source) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final id = source.uuid.trim().isNotEmpty ? source.uuid.trim() : _uuid.v4();
    final existing = await (_db.select(_db.onlineSourcesTable)
          ..where((t) => t.uuid.equals(id)))
        .getSingleOrNull();

    final clean = source.copyWith(
      uuid: id,
      name: source.name.trim().isEmpty ? '未命名在线源' : source.name.trim(),
      baseUrl: source.baseUrl.trim(),
      groupName: source.groupName.trim(),
      createdAt: existing != null
          ? DateTime.fromMillisecondsSinceEpoch(existing.createdAt, isUtc: true)
          : now,
      updatedAt: now,
    );
    final payloadJson = jsonEncode(
      OnlineRuleSecrets.protectRuleMap(clean.toRuleJson()),
    );

    await _db.into(_db.onlineSourcesTable).insertOnConflictUpdate(
          OnlineSourcesTableCompanion.insert(
            uuid: id,
            name: clean.name,
            groupName: Value(clean.groupName),
            mediaType: clean.mediaType.value,
            baseUrl: clean.baseUrl,
            ruleJson: payloadJson,
            enabled: Value(clean.enabled),
            sortOrder: Value(clean.sortOrder),
            lastError: Value(clean.lastError),
            createdAt: existing?.createdAt ?? nowMs,
            updatedAt: nowMs,
            isDeleted: const Value(false),
          ),
        );
    return clean;
  }

  @override
  Future<int> importSources(List<OnlineRuleSource> sources) async {
    if (sources.isEmpty) return 0;
    final existing = await getActiveSources();
    final byIdentity = <String, OnlineRuleSource>{
      for (final s in existing)
        '${s.mediaType.value}::${s.normalizedBaseUrl.toLowerCase()}::${s.name.toLowerCase()}':
            s,
    };
    var count = 0;
    for (final s in sources) {
      if (s.baseUrl.trim().isEmpty) continue;
      final key =
          '${s.mediaType.value}::${s.normalizedBaseUrl.toLowerCase()}::${s.name.trim().toLowerCase()}';
      final match = byIdentity[key];
      final saved = await upsertSource(
        match != null ? s.copyWith(uuid: match.uuid) : s,
      );
      byIdentity[key] = saved;
      count++;
    }
    return count;
  }

  @override
  Future<void> setEnabled(String uuid, bool enabled) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineSourcesTable)..where((t) => t.uuid.equals(uuid)))
        .write(
      OnlineSourcesTableCompanion(
        enabled: Value(enabled),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> setSourcesEnabled(List<String> uuids, bool enabled) async {
    if (uuids.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (final chunk in uuids.slices(400)) {
      await (_db.update(_db.onlineSourcesTable)
            ..where((t) => t.uuid.isIn(chunk)))
          .write(
        OnlineSourcesTableCompanion(
          enabled: Value(enabled),
          updatedAt: Value(nowMs),
        ),
      );
    }
  }

  @override
  Future<void> updateLastError(String uuid, String? error) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineSourcesTable)..where((t) => t.uuid.equals(uuid)))
        .write(
      OnlineSourcesTableCompanion(
        lastError: Value(error),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> softDeleteSource(String uuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineSourcesTable)..where((t) => t.uuid.equals(uuid)))
        .write(
      OnlineSourcesTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> softDeleteSources(List<String> uuids) async {
    if (uuids.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (final chunk in uuids.slices(400)) {
      await (_db.update(_db.onlineSourcesTable)
            ..where((t) => t.uuid.isIn(chunk)))
          .write(
        OnlineSourcesTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
    }
  }
}

OnlineReadingProgress _mapOnlineProgress(OnlineReadingProgressTableData row) =>
    OnlineReadingProgress(
      uuid: row.uuid,
      sourceUuid: row.sourceUuid,
      workKey: row.workKey,
      mediaType: MediaType.fromValue(row.mediaType),
      workTitle: row.workTitle,
      coverUrl: row.coverUrl,
      author: row.author,
      chapterKey: row.chapterKey,
      chapterTitle: row.chapterTitle,
      chapterIndex: row.chapterIndex,
      pageIndex: row.pageIndex,
      totalPages: row.totalPages,
      scrollFraction: row.scrollFraction,
      progressRatio: row.progressRatio,
      positionMs: row.positionMs,
      durationMs: row.durationMs,
      locatorJson: row.locatorJson,
      lastReadAt:
          DateTime.fromMillisecondsSinceEpoch(row.lastReadAt, isUtc: true),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

class DriftOnlineReadingProgressRepository
    implements OnlineReadingProgressRepository {
  DriftOnlineReadingProgressRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Future<OnlineReadingProgress?> getProgress({
    required String sourceUuid,
    required String workKey,
  }) async {
    final row = await (_db.select(_db.onlineReadingProgressTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) &
                t.workKey.equals(workKey) &
                t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    return row == null ? null : _mapOnlineProgress(row);
  }

  @override
  Stream<List<OnlineReadingProgress>> watchRecent({
    MediaType? mediaType,
    int limit = 60,
  }) {
    final q = _db.select(_db.onlineReadingProgressTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.lastReadAt)])
      ..limit(limit);
    return q.watch().map((rows) => rows.map(_mapOnlineProgress).toList());
  }

  @override
  Future<List<OnlineReadingProgress>> getRecent({
    MediaType? mediaType,
    int limit = 5000,
  }) async {
    final q = _db.select(_db.onlineReadingProgressTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.lastReadAt)])
      ..limit(limit);
    final rows = await q.get();
    return rows.map(_mapOnlineProgress).toList();
  }

  @override
  Future<void> saveProgress({
    required String sourceUuid,
    required String workKey,
    required MediaType mediaType,
    String workTitle = '',
    String? coverUrl,
    String? author,
    String chapterKey = '',
    String chapterTitle = '',
    int chapterIndex = 0,
    int pageIndex = 0,
    int totalPages = 0,
    double scrollFraction = 0.0,
    double progressRatio = 0.0,
    int positionMs = 0,
    int durationMs = 0,
    String? locatorJson,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = await (_db.select(_db.onlineReadingProgressTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) & t.workKey.equals(workKey),
          ))
        .getSingleOrNull();

    final cleanTitle = workTitle.trim().isNotEmpty
        ? workTitle.trim()
        : (existing?.workTitle ?? '');
    final cleanCover = (coverUrl != null && coverUrl.trim().isNotEmpty)
        ? coverUrl.trim()
        : existing?.coverUrl;
    final cleanAuthor = (author != null && author.trim().isNotEmpty)
        ? author.trim()
        : existing?.author;

    final companion = OnlineReadingProgressTableCompanion(
      sourceUuid: Value(sourceUuid),
      workKey: Value(workKey),
      mediaType: Value(mediaType.value),
      workTitle: Value(cleanTitle),
      coverUrl: Value(cleanCover),
      author: Value(cleanAuthor),
      chapterKey: Value(chapterKey),
      chapterTitle: Value(chapterTitle),
      chapterIndex: Value(chapterIndex),
      pageIndex: Value(pageIndex),
      totalPages: Value(totalPages),
      scrollFraction: Value(scrollFraction.clamp(0.0, 1.0)),
      progressRatio: Value(progressRatio.clamp(0.0, 1.0)),
      positionMs: Value(positionMs < 0 ? 0 : positionMs),
      durationMs: Value(durationMs < 0 ? 0 : durationMs),
      locatorJson: Value(
        mediaType == MediaType.video
            ? VideoEpisodeFractions.merge(
                previous: existing?.isDeleted == false ? existing?.locatorJson : null,
                locator: locatorJson,
                chapter: chapterKey,
                positionMs: positionMs,
                durationMs: durationMs,
              )
            : locatorJson,
      ),
      lastReadAt: Value(nowMs),
      updatedAt: Value(nowMs),
      isDeleted: const Value(false),
    );

    if (existing == null) {
      await _db.into(_db.onlineReadingProgressTable).insert(
            companion.copyWith(
              uuid: Value(_uuid.v4()),
              createdAt: Value(nowMs),
            ),
          );
    } else {
      await (_db.update(_db.onlineReadingProgressTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(companion);
    }

    // Record online reading / watching / listening milestones into the unified
    // daily activity log (precise active duration is logged by
    // `MediaActivityTracker` so idle/background reading is never inflated).
    final clampedRatio = progressRatio.clamp(0.0, 1.0);
    final becameCompleted = clampedRatio >= 0.98 &&
        (existing == null || existing.progressRatio < 0.98);
    final advancedUnit = existing != null &&
        (chapterIndex != existing.chapterIndex ||
            pageIndex != existing.pageIndex);
    if (advancedUnit || becameCompleted) {
      try {
        await DriftLibraryOrganizationRepository(_db).recordActivity(
          dateKey: formatActivityDateKey(DateTime.now()),
          mediaType: mediaType,
          durationSec: 0,
          unitsCompleted: advancedUnit ? 1 : 0,
          worksCompleted: becameCompleted ? 1 : 0,
        );
      } catch (_) {}
    }
  }

  @override
  Future<void> backfillMetadata({
    required String sourceUuid,
    required String workKey,
    String? coverUrl,
    String? author,
  }) async {
    final cleanCover =
        (coverUrl != null && coverUrl.trim().isNotEmpty) ? coverUrl.trim() : null;
    final cleanAuthor =
        (author != null && author.trim().isNotEmpty) ? author.trim() : null;
    if (cleanCover == null && cleanAuthor == null) return;

    final existing = await (_db.select(_db.onlineReadingProgressTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) &
                t.workKey.equals(workKey) &
                t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    if (existing == null) return;

    final needsCover = cleanCover != null &&
        (existing.coverUrl == null || existing.coverUrl!.trim().isEmpty);
    final needsAuthor = cleanAuthor != null &&
        (existing.author == null || existing.author!.trim().isEmpty);
    if (!needsCover && !needsAuthor) return;

    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineReadingProgressTable)
          ..where((t) => t.uuid.equals(existing.uuid)))
        .write(
      OnlineReadingProgressTableCompanion(
        coverUrl: needsCover ? Value(cleanCover) : const Value.absent(),
        author: needsAuthor ? Value(cleanAuthor) : const Value.absent(),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> clearProgress({
    required String sourceUuid,
    required String workKey,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineReadingProgressTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) & t.workKey.equals(workKey),
          ))
        .write(
      OnlineReadingProgressTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<int> clearProgressBatch(
    List<({String sourceUuid, String workKey})> entries,
  ) async {
    if (entries.isEmpty) return 0;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      var affected = 0;
      for (final entry in entries) {
        final count = await (_db.update(_db.onlineReadingProgressTable)
              ..where(
                (t) =>
                    t.sourceUuid.equals(entry.sourceUuid) &
                    t.workKey.equals(entry.workKey) &
                    t.isDeleted.equals(false),
              ))
            .write(
          OnlineReadingProgressTableCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(nowMs),
          ),
        );
        affected += count;
      }
      return affected;
    });
  }

  @override
  Future<void> clearAllProgress({MediaType? mediaType}) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineReadingProgressTable)
          ..where(
            (t) => mediaType == null
                ? t.isDeleted.equals(false)
                : (t.isDeleted.equals(false) &
                    t.mediaType.equals(mediaType.value)),
          ))
        .write(
      OnlineReadingProgressTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }
}

OnlineFavorite _mapOnlineFavorite(OnlineFavoritesTableData row) =>
    OnlineFavorite(
      uuid: row.uuid,
      sourceUuid: row.sourceUuid,
      workKey: row.workKey,
      mediaType: MediaType.fromValue(row.mediaType),
      title: row.title,
      author: row.author,
      coverUrl: row.coverUrl,
      summary: row.summary,
      latestChapter: row.latestChapter,
      category: row.category,
      savedAt: DateTime.fromMillisecondsSinceEpoch(row.savedAt, isUtc: true),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      isDeleted: row.isDeleted,
    );

class DriftOnlineFavoriteRepository implements OnlineFavoriteRepository {
  DriftOnlineFavoriteRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  @override
  Stream<List<OnlineFavorite>> watchFavorites({MediaType? mediaType}) {
    final q = _db.select(_db.onlineFavoritesTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.savedAt)]);
    return q.watch().map((rows) => rows.map(_mapOnlineFavorite).toList());
  }

  @override
  Future<List<OnlineFavorite>> getFavorites({MediaType? mediaType}) async {
    final q = _db.select(_db.onlineFavoritesTable)
      ..where(
        (t) => mediaType == null
            ? t.isDeleted.equals(false)
            : (t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.savedAt)]);
    final rows = await q.get();
    return rows.map(_mapOnlineFavorite).toList();
  }

  @override
  Stream<bool> watchIsFavorite({
    required String sourceUuid,
    required String workKey,
  }) {
    final q = _db.select(_db.onlineFavoritesTable)
      ..where(
        (t) =>
            t.sourceUuid.equals(sourceUuid) &
            t.workKey.equals(workKey) &
            t.isDeleted.equals(false),
      );
    return q.watchSingleOrNull().map((row) => row != null);
  }

  @override
  Future<bool> isFavorite({
    required String sourceUuid,
    required String workKey,
  }) async {
    final row = await (_db.select(_db.onlineFavoritesTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) &
                t.workKey.equals(workKey) &
                t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<bool> toggleFavorite(OnlineFavorite favorite) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = await (_db.select(_db.onlineFavoritesTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(favorite.sourceUuid) &
                t.workKey.equals(favorite.workKey),
          ))
        .getSingleOrNull();

    if (existing != null && !existing.isDeleted) {
      await (_db.update(_db.onlineFavoritesTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        OnlineFavoritesTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      return false;
    }

    final companion = OnlineFavoritesTableCompanion(
      sourceUuid: Value(favorite.sourceUuid),
      workKey: Value(favorite.workKey),
      mediaType: Value(favorite.mediaType.value),
      title: Value(favorite.title.trim()),
      author: Value(favorite.author?.trim()),
      coverUrl: Value(favorite.coverUrl?.trim()),
      summary: Value(favorite.summary?.trim()),
      latestChapter: Value(favorite.latestChapter?.trim()),
      category: Value(favorite.category?.trim()),
      savedAt: Value(nowMs),
      updatedAt: Value(nowMs),
      isDeleted: const Value(false),
    );

    if (existing == null) {
      await _db.into(_db.onlineFavoritesTable).insert(
            companion.copyWith(
              uuid: Value(
                favorite.uuid.trim().isNotEmpty
                    ? favorite.uuid.trim()
                    : _uuid.v4(),
              ),
              createdAt: Value(nowMs),
            ),
          );
    } else {
      await (_db.update(_db.onlineFavoritesTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(companion);
    }
    return true;
  }

  @override
  Future<void> removeFavorite({
    required String sourceUuid,
    required String workKey,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.onlineFavoritesTable)
          ..where(
            (t) =>
                t.sourceUuid.equals(sourceUuid) & t.workKey.equals(workKey),
          ))
        .write(
      OnlineFavoritesTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }
}

class DriftLibraryOrganizationRepository
    implements LibraryOrganizationRepository {
  DriftLibraryOrganizationRepository(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  static MediaTag _mapTag(MediaTagsTableData r) => MediaTag(
        uuid: r.uuid,
        name: r.name,
        colorHex: r.colorHex,
        sortOrder: r.sortOrder,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
        isDeleted: r.isDeleted,
      );

  static SmartView _mapSmartView(SmartViewsTableData r) => SmartView(
        uuid: r.uuid,
        name: r.name,
        mediaType: (r.mediaType != null && r.mediaType!.isNotEmpty)
            ? MediaType.fromValue(r.mediaType!)
            : null,
        rule: SmartViewRule.decodeJson(r.ruleJson),
        colorHex: r.colorHex,
        sortOrder: r.sortOrder,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
        isDeleted: r.isDeleted,
      );

  static ReadingActivityEntry _mapActivity(ReadingActivityLogsTableData r) =>
      ReadingActivityEntry(
        uuid: r.uuid,
        dateKey: r.dateKey,
        mediaType: MediaType.fromValue(r.mediaType),
        durationSec: r.durationSec,
        unitsCompleted: r.unitsCompleted,
        charactersRead: r.charactersRead,
        worksCompleted: r.worksCompleted,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
      );

  static AiConversationRecord _mapConv(AiConversationsTableData r) =>
      AiConversationRecord(
        uuid: r.uuid,
        title: r.title,
        profileId: r.profileId,
        systemPrompt: r.systemPrompt,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
        isDeleted: r.isDeleted,
      );

  static AiMessageRecord _mapMsg(AiMessagesTableData r) => AiMessageRecord(
        uuid: r.uuid,
        conversationUuid: r.conversationUuid,
        role: r.role,
        content: r.content,
        toolCallsJson: r.toolCallsJson,
        toolCallId: r.toolCallId,
        toolName: r.toolName,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
        isDeleted: r.isDeleted,
      );

  @override
  Stream<List<MediaTag>> watchTags() {
    final q = _db.select(_db.mediaTagsTable)
      ..where((t) => t.isDeleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.sortOrder),
        (t) => OrderingTerm(expression: t.name),
      ]);
    return q.watch().map((rows) => rows.map(_mapTag).toList());
  }

  @override
  Future<List<MediaTag>> getTags() async {
    final rows = await (_db.select(_db.mediaTagsTable)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortOrder),
            (t) => OrderingTerm(expression: t.name),
          ]))
        .get();
    return rows.map(_mapTag).toList();
  }

  @override
  Future<MediaTag> upsertTag({
    required String name,
    String colorHex = '#3B82F6',
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Tag name must not be empty');
    }
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final all = await _db.select(_db.mediaTagsTable).get();
    final existing = all.firstWhereOrNull(
      (r) => r.name.trim().toLowerCase() == clean.toLowerCase(),
    );
    if (existing != null) {
      await (_db.update(_db.mediaTagsTable)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        MediaTagsTableCompanion(
          name: Value(clean),
          colorHex: Value(colorHex),
          isDeleted: const Value(false),
          updatedAt: Value(nowMs),
        ),
      );
      return MediaTag(
        uuid: existing.uuid,
        name: clean,
        colorHex: colorHex,
        sortOrder: existing.sortOrder,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          existing.createdAt,
          isUtc: true,
        ),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
    }
    final id = _uuid.v4();
    await _db.into(_db.mediaTagsTable).insert(
          MediaTagsTableCompanion.insert(
            uuid: id,
            name: clean,
            colorHex: Value(colorHex),
            sortOrder: Value(all.length),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
    return MediaTag(
      uuid: id,
      name: clean,
      colorHex: colorHex,
      sortOrder: all.length,
      createdAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
  }

  @override
  Future<void> renameTag(String tagUuid, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final oldRow = await (_db.select(_db.mediaTagsTable)
            ..where((t) => t.uuid.equals(tagUuid)))
          .getSingleOrNull();
      if (oldRow == null) return;
      final oldName = oldRow.name;
      await (_db.update(_db.mediaTagsTable)
            ..where((t) => t.uuid.equals(tagUuid)))
          .write(
        MediaTagsTableCompanion(
          name: Value(clean),
          updatedAt: Value(nowMs),
        ),
      );
      if (oldName.toLowerCase() == clean.toLowerCase()) return;
      final items = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      for (final item in items) {
        final tags = _decodeTagsJson(item.tagsJson);
        var changed = false;
        final updated = <String>[];
        for (final t in tags) {
          if (t.toLowerCase() == oldName.toLowerCase()) {
            updated.add(clean);
            changed = true;
          } else {
            updated.add(t);
          }
        }
        if (changed) {
          await (_db.update(_db.mediaItemsTable)
                ..where((t) => t.uuid.equals(item.uuid)))
              .write(
            MediaItemsTableCompanion(
              tagsJson: Value(_encodeTagsJson(updated)),
              updatedAt: Value(nowMs),
            ),
          );
        }
      }
    });
  }

  @override
  Future<void> deleteTag(String tagUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final oldRow = await (_db.select(_db.mediaTagsTable)
            ..where((t) => t.uuid.equals(tagUuid)))
          .getSingleOrNull();
      if (oldRow == null) return;
      await (_db.update(_db.mediaTagsTable)
            ..where((t) => t.uuid.equals(tagUuid)))
          .write(
        MediaTagsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      final items = await (_db.select(_db.mediaItemsTable)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      for (final item in items) {
        final tags = _decodeTagsJson(item.tagsJson);
        final filtered = tags
            .where((t) => t.toLowerCase() != oldRow.name.toLowerCase())
            .toList();
        if (filtered.length != tags.length) {
          await (_db.update(_db.mediaItemsTable)
                ..where((t) => t.uuid.equals(item.uuid)))
              .write(
            MediaItemsTableCompanion(
              tagsJson: Value(_encodeTagsJson(filtered)),
              updatedAt: Value(nowMs),
            ),
          );
        }
      }
    });
  }

  @override
  Stream<List<SmartView>> watchSmartViews() {
    final q = _db.select(_db.smartViewsTable)
      ..where((t) => t.isDeleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.sortOrder),
        (t) => OrderingTerm(expression: t.createdAt),
      ]);
    return q.watch().map((rows) => rows.map(_mapSmartView).toList());
  }

  @override
  Future<List<SmartView>> getSmartViews() async {
    final rows = await (_db.select(_db.smartViewsTable)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortOrder),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .get();
    return rows.map(_mapSmartView).toList();
  }

  @override
  Future<SmartView> upsertSmartView({
    String? uuid,
    required String name,
    required SmartViewRule rule,
    MediaType? mediaType,
    String colorHex = '#3B82F6',
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Smart view name cannot be empty');
    }
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = (uuid != null && uuid.trim().isNotEmpty) ? uuid.trim() : _uuid.v4();
    final existing = await (_db.select(_db.smartViewsTable)
          ..where((t) => t.uuid.equals(id)))
        .getSingleOrNull();
    final effectiveType = mediaType ?? rule.mediaType;
    if (existing == null) {
      final count = (await _db.select(_db.smartViewsTable).get()).length;
      await _db.into(_db.smartViewsTable).insert(
            SmartViewsTableCompanion.insert(
              uuid: id,
              name: cleanName,
              mediaType: Value(effectiveType?.value),
              ruleJson: Value(rule.encodeJson()),
              colorHex: Value(colorHex),
              sortOrder: Value(count),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      return SmartView(
        uuid: id,
        name: cleanName,
        mediaType: effectiveType,
        rule: rule,
        colorHex: colorHex,
        sortOrder: count,
        createdAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
    }
    await (_db.update(_db.smartViewsTable)..where((t) => t.uuid.equals(id)))
        .write(
      SmartViewsTableCompanion(
        name: Value(cleanName),
        mediaType: Value(effectiveType?.value),
        ruleJson: Value(rule.encodeJson()),
        colorHex: Value(colorHex),
        isDeleted: const Value(false),
        updatedAt: Value(nowMs),
      ),
    );
    return SmartView(
      uuid: id,
      name: cleanName,
      mediaType: effectiveType,
      rule: rule,
      colorHex: colorHex,
      sortOrder: existing.sortOrder,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(existing.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
  }

  @override
  Future<void> deleteSmartView(String smartViewUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.smartViewsTable)
          ..where((t) => t.uuid.equals(smartViewUuid)))
        .write(
      SmartViewsTableCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Stream<List<ReadingActivityEntry>> watchActivityLogs() {
    final q = _db.select(_db.readingActivityLogsTable)
      ..where((t) => t.isDeleted.equals(false))
      ..orderBy([(t) => OrderingTerm(expression: t.dateKey)]);
    return q.watch().map((rows) => rows.map(_mapActivity).toList());
  }

  @override
  Future<List<ReadingActivityEntry>> getActivityLogs({
    String? fromDateKey,
    String? toDateKey,
  }) async {
    final q = _db.select(_db.readingActivityLogsTable)
      ..where((t) {
        Expression<bool> pred = t.isDeleted.equals(false);
        if (fromDateKey != null && fromDateKey.isNotEmpty) {
          pred = pred & t.dateKey.isBiggerOrEqualValue(fromDateKey);
        }
        if (toDateKey != null && toDateKey.isNotEmpty) {
          pred = pred & t.dateKey.isSmallerOrEqualValue(toDateKey);
        }
        return pred;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.dateKey)]);
    final rows = await q.get();
    return rows.map(_mapActivity).toList();
  }

  @override
  Future<void> recordActivity({
    required String dateKey,
    required MediaType mediaType,
    int durationSec = 0,
    int unitsCompleted = 0,
    int charactersRead = 0,
    int worksCompleted = 0,
  }) async {
    if (dateKey.trim().isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final existing = await (_db.select(_db.readingActivityLogsTable)
            ..where(
              (t) =>
                  t.dateKey.equals(dateKey) &
                  t.mediaType.equals(mediaType.value),
            ))
          .getSingleOrNull();
      if (existing == null) {
        await _db.into(_db.readingActivityLogsTable).insert(
              ReadingActivityLogsTableCompanion.insert(
                uuid: _uuid.v4(),
                dateKey: dateKey,
                mediaType: mediaType.value,
                durationSec: Value(durationSec.clamp(0, 86400)),
                unitsCompleted: Value(unitsCompleted < 0 ? 0 : unitsCompleted),
                charactersRead: Value(charactersRead < 0 ? 0 : charactersRead),
                worksCompleted: Value(worksCompleted < 0 ? 0 : worksCompleted),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
      } else {
        await (_db.update(_db.readingActivityLogsTable)
              ..where((t) => t.uuid.equals(existing.uuid)))
            .write(
          ReadingActivityLogsTableCompanion(
            durationSec: Value(
              (existing.durationSec + durationSec).clamp(0, 86400),
            ),
            unitsCompleted: Value(
              existing.unitsCompleted + (unitsCompleted < 0 ? 0 : unitsCompleted),
            ),
            charactersRead: Value(
              existing.charactersRead + (charactersRead < 0 ? 0 : charactersRead),
            ),
            worksCompleted: Value(
              existing.worksCompleted + (worksCompleted < 0 ? 0 : worksCompleted),
            ),
            isDeleted: const Value(false),
            updatedAt: Value(nowMs),
          ),
        );
      }
    });
  }

  @override
  Stream<List<AiConversationRecord>> watchAiConversations() {
    final q = _db.select(_db.aiConversationsTable)
      ..where((t) => t.isDeleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch().map((rows) => rows.map(_mapConv).toList());
  }

  @override
  Future<List<AiMessageRecord>> getAiMessages(String conversationUuid) async {
    final rows = await (_db.select(_db.aiMessagesTable)
          ..where(
            (t) =>
                t.conversationUuid.equals(conversationUuid) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
        .get();
    return rows.map(_mapMsg).toList();
  }

  @override
  Future<AiConversationRecord> createAiConversation({
    required String title,
    String profileId = '',
    String systemPrompt = '',
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = _uuid.v4();
    final cleanTitle = title.trim().isEmpty ? 'New Chat' : title.trim();
    await _db.into(_db.aiConversationsTable).insert(
          AiConversationsTableCompanion.insert(
            uuid: id,
            title: cleanTitle,
            profileId: Value(profileId),
            systemPrompt: Value(systemPrompt),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
    return AiConversationRecord(
      uuid: id,
      title: cleanTitle,
      profileId: profileId,
      systemPrompt: systemPrompt,
      createdAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
  }

  @override
  Future<void> updateAiConversationTitle(
    String conversationUuid,
    String title,
  ) async {
    final clean = title.trim();
    if (clean.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.aiConversationsTable)
          ..where((t) => t.uuid.equals(conversationUuid)))
        .write(
      AiConversationsTableCompanion(
        title: Value(clean),
        updatedAt: Value(nowMs),
      ),
    );
  }

  @override
  Future<void> deleteAiConversation(String conversationUuid) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.aiConversationsTable)
            ..where((t) => t.uuid.equals(conversationUuid)))
          .write(
        AiConversationsTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
      await (_db.update(_db.aiMessagesTable)
            ..where((t) => t.conversationUuid.equals(conversationUuid)))
          .write(
        AiMessagesTableCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(nowMs),
        ),
      );
    });
  }

  @override
  Future<AiMessageRecord> appendAiMessage({
    required String conversationUuid,
    required String role,
    required String content,
    String? toolCallsJson,
    String? toolCallId,
    String? toolName,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = _uuid.v4();
    await _db.transaction(() async {
      await _db.into(_db.aiMessagesTable).insert(
            AiMessagesTableCompanion.insert(
              uuid: id,
              conversationUuid: conversationUuid,
              role: role,
              content: Value(content),
              toolCallsJson: Value(toolCallsJson),
              toolCallId: Value(toolCallId),
              toolName: Value(toolName),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await (_db.update(_db.aiConversationsTable)
            ..where((t) => t.uuid.equals(conversationUuid)))
          .write(AiConversationsTableCompanion(updatedAt: Value(nowMs)));
    });
    return AiMessageRecord(
      uuid: id,
      conversationUuid: conversationUuid,
      role: role,
      content: content,
      toolCallsJson: toolCallsJson,
      toolCallId: toolCallId,
      toolName: toolName,
      createdAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
  }
}
