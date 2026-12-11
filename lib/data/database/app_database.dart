import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    MediaSourcesTable,
    MediaItemsTable,
    MediaChaptersTable,
    ReadingProgressTable,
    ChapterReadingProgressTable,
    BookmarksTable,
    AppPreferencesTable,
    BookCollectionsTable,
    BookCollectionItemsTable,
    OnlineSourcesTable,
    OnlineReadingProgressTable,
    OnlineFavoritesTable,
    MediaTagsTable,
    SmartViewsTable,
    ReadingActivityLogsTable,
    AiConversationsTable,
    AiMessagesTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  factory AppDatabase.openFile(String filePath) {
    return AppDatabase(
      LazyDatabase(() async {
        final file = File(filePath);
        await file.parent.create(recursive: true);
        return NativeDatabase.createInBackground(file);
      }),
    );
  }

  factory AppDatabase.inMemory() {
    return AppDatabase(NativeDatabase.memory());
  }

  @override
  int get schemaVersion => 15;

  Future<bool> _tableExists(String tableName) async {
    final row = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable<String>(tableName)],
    ).getSingleOrNull();
    return row != null;
  }

  Future<bool> _columnExists(String tableName, String columnName) async {
    if (!await _tableExists(tableName)) return false;
    final rows = await customSelect('PRAGMA table_info("$tableName")').get();
    return rows.any((row) => row.data['name'] == columnName);
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_items_source ON media_items(source_uuid, is_deleted)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_items_type ON media_items(media_type, is_deleted)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_chapters_item ON media_chapters(media_item_uuid, is_deleted, sort_index)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_bookmarks_item ON bookmarks(media_item_uuid, is_deleted)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_col_items_col ON book_collection_items(collection_uuid, is_deleted, sort_index)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_col_items_media ON book_collection_items(media_item_uuid, is_deleted)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_chapter_progress_item_chapter ON chapter_reading_progress(media_item_uuid, chapter_uuid)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_chapter_progress_item ON chapter_reading_progress(media_item_uuid, is_deleted)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_online_sources_type ON online_sources(media_type, is_deleted, sort_order)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_online_progress_source_work ON online_reading_progress(source_uuid, work_key)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_online_progress_source ON online_reading_progress(source_uuid, is_deleted, last_read_at)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_online_favorites_source_work ON online_favorites(source_uuid, work_key)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_online_favorites_type_saved ON online_favorites(media_type, is_deleted, saved_at)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_media_tags_name ON media_tags(is_deleted, sort_order, name)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_smart_views_order ON smart_views(is_deleted, sort_order)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_activity_date_type ON reading_activity_logs(date_key, media_type)',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_conv ON ai_messages(conversation_uuid, is_deleted, created_at)',
      );
    },
    onUpgrade: (m, from, to) async {
      Future<void> addColumnIfMissing<T extends Table, D, C extends Object>(
        TableInfo<T, D> table,
        GeneratedColumn<C> column,
      ) async {
        if (!await _columnExists(table.actualTableName, column.$name)) {
          await m.addColumn(table, column);
        }
      }

      Future<void> createTableIfMissing<T extends Table, D>(
        TableInfo<T, D> table,
      ) async {
        if (!await _tableExists(table.actualTableName)) {
          await m.createTable(table);
        }
      }

      if (from < 2) {
        await createTableIfMissing(bookCollectionsTable);
        await createTableIfMissing(bookCollectionItemsTable);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_col_items_col ON book_collection_items(collection_uuid, is_deleted, sort_index)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_col_items_media ON book_collection_items(media_item_uuid, is_deleted)',
        );
      }
      if (from < 3) {
        await addColumnIfMissing(
          mediaSourcesTable,
          mediaSourcesTable.lastScanError,
        );
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.year);
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.rating);
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.summary);
        await addColumnIfMissing(
          mediaItemsTable,
          mediaItemsTable.originalTitle,
        );
      }
      if (from < 4) {
        await addColumnIfMissing(
          mediaChaptersTable,
          mediaChaptersTable.summary,
        );
        await addColumnIfMissing(
          mediaChaptersTable,
          mediaChaptersTable.seasonNumber,
        );
        await addColumnIfMissing(
          mediaChaptersTable,
          mediaChaptersTable.episodeNumber,
        );
      }
      if (from < 5) {
        await addColumnIfMissing(
          mediaChaptersTable,
          mediaChaptersTable.seasonName,
        );
      }
      if (from < 6) {
        await addColumnIfMissing(
          bookCollectionsTable,
          bookCollectionsTable.mediaType,
        );
        // Backfill existing collections' media_type from their member items
        // so pre-existing comic and video collections preserve their type.
        await customStatement('''
              UPDATE book_collections
              SET media_type = COALESCE(
                (SELECT mi.media_type
                 FROM book_collection_items bci
                 INNER JOIN media_items mi ON mi.uuid = bci.media_item_uuid
                 WHERE bci.collection_uuid = book_collections.uuid
                   AND bci.is_deleted = 0
                   AND mi.is_deleted = 0
                 ORDER BY bci.sort_index ASC
                 LIMIT 1),
                'book'
              )
            ''');
      }
      if (from < 7) {
        await addColumnIfMissing(
          mediaSourcesTable,
          mediaSourcesTable.excludedSubdirs,
        );
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.author);
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.publisher);
      }
      if (from < 8) {
        await addColumnIfMissing(
          mediaSourcesTable,
          mediaSourcesTable.excludedItems,
        );
        await addColumnIfMissing(
          mediaSourcesTable,
          mediaSourcesTable.includedFiles,
        );
        await addColumnIfMissing(
          mediaItemsTable,
          mediaItemsTable.userEditedFields,
        );
      }
      if (from < 9) {
        await createTableIfMissing(chapterReadingProgressTable);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_chapter_progress_item_chapter ON chapter_reading_progress(media_item_uuid, chapter_uuid)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_chapter_progress_item ON chapter_reading_progress(media_item_uuid, is_deleted)',
        );
        // Backfill one chapter-level row from each existing work-level
        // record that already points at a specific chapter / episode,
        // so pre-2.6.1 series progress is not lost after upgrade.
        await customStatement('''
              INSERT INTO chapter_reading_progress (
                uuid, media_item_uuid, chapter_uuid, page_index, total_pages,
                scroll_fraction, progress_ratio, locator_json, last_read_at,
                created_at, updated_at, is_deleted
              )
              SELECT
                uuid || '-ep',
                media_item_uuid,
                chapter_uuid,
                page_index,
                total_pages,
                scroll_fraction,
                progress_ratio,
                locator_json,
                last_read_at,
                created_at,
                updated_at,
                is_deleted
              FROM reading_progress
              WHERE chapter_uuid IS NOT NULL
                AND TRIM(chapter_uuid) != ''
                AND NOT EXISTS (
                  SELECT 1 FROM chapter_reading_progress c
                  WHERE c.media_item_uuid = reading_progress.media_item_uuid
                    AND c.chapter_uuid = reading_progress.chapter_uuid
                )
            ''');
      }
      if (from < 10) {
        await createTableIfMissing(onlineSourcesTable);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_online_sources_type ON online_sources(media_type, is_deleted, sort_order)',
        );
      }
      if (from < 11) {
        await createTableIfMissing(onlineReadingProgressTable);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_online_progress_source_work ON online_reading_progress(source_uuid, work_key)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_online_progress_source ON online_reading_progress(source_uuid, is_deleted, last_read_at)',
        );
      }
      if (from < 12) {
        await addColumnIfMissing(
          onlineReadingProgressTable,
          onlineReadingProgressTable.coverUrl,
        );
        await addColumnIfMissing(
          onlineReadingProgressTable,
          onlineReadingProgressTable.author,
        );
        await createTableIfMissing(onlineFavoritesTable);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_online_favorites_source_work ON online_favorites(source_uuid, work_key)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_online_favorites_type_saved ON online_favorites(media_type, is_deleted, saved_at)',
        );
      }
      if (from < 13) {
        await addColumnIfMissing(
          bookCollectionsTable,
          bookCollectionsTable.sortOrder,
        );
      }
      if (from < 14) {
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.shelfStatus);
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.userRating);
        await addColumnIfMissing(
          mediaItemsTable,
          mediaItemsTable.audioCategory,
        );
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.tagsJson);
        await createTableIfMissing(mediaTagsTable);
        await createTableIfMissing(smartViewsTable);
        await createTableIfMissing(readingActivityLogsTable);
        await createTableIfMissing(aiConversationsTable);
        await createTableIfMissing(aiMessagesTable);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_media_tags_name ON media_tags(is_deleted, sort_order, name)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_smart_views_order ON smart_views(is_deleted, sort_order)',
        );
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_activity_date_type ON reading_activity_logs(date_key, media_type)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_ai_messages_conv ON ai_messages(conversation_uuid, is_deleted, created_at)',
        );
        // Backfill shelf_status from existing reading_progress without losing user data.
        await customStatement('''
          UPDATE media_items
          SET shelf_status = CASE
            WHEN EXISTS (
              SELECT 1 FROM reading_progress rp
              WHERE rp.media_item_uuid = media_items.uuid
                AND rp.is_deleted = 0
                AND rp.progress_ratio >= 0.98
            ) THEN 'completed'
            WHEN EXISTS (
              SELECT 1 FROM reading_progress rp
              WHERE rp.media_item_uuid = media_items.uuid
                AND rp.is_deleted = 0
                AND (rp.progress_ratio > 0.005 OR rp.page_index > 0)
            ) THEN 'reading'
            ELSE 'unread'
          END
          WHERE shelf_status = 'unread'
        ''');
      }
      if (from < 15) {
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.videoSeriesPath);
        await addColumnIfMissing(mediaItemsTable, mediaItemsTable.videoSeriesRole);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Flushes all pending SQLite WAL frames into the main database file so
  /// copying `medianook.sqlite` during storage migration never loses recent writes.
  Future<void> checkpointWal() async {
    try {
      await customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}
  }
}
