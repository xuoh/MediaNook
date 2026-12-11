import 'package:drift/drift.dart';

/// Sync-friendly Drift tables. Every domain table reserves `uuid`, `createdAt`,
/// `updatedAt`, and `isDeleted` to support future incremental multi-device sync.
class MediaSourcesTable extends Table {
  @override
  String get tableName => 'media_sources';

  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get rootPath => text()();
  TextColumn get mediaType => text()(); // comic | book | video
  TextColumn get providerType => text().withDefault(const Constant('local'))();
  IntColumn get lastScannedAt => integer().nullable()();
  TextColumn get lastScanError => text().nullable()();
  TextColumn get excludedSubdirs => text().withDefault(const Constant(''))();
  TextColumn get excludedItems => text().withDefault(const Constant(''))();
  TextColumn get includedFiles => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class MediaItemsTable extends Table {
  @override
  String get tableName => 'media_items';

  TextColumn get uuid => text()();
  TextColumn get sourceUuid => text()();
  TextColumn get mediaType => text()(); // comic | book | video
  TextColumn get subType => text()();
  TextColumn get title => text()();
  TextColumn get relativePath => text()();
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  IntColumn get fileModifiedAt => integer()();
  TextColumn get coverCacheKey => text().nullable()();
  IntColumn get unitCount => integer().withDefault(const Constant(0))();
  IntColumn get lastOpenedAt => integer().nullable()();
  IntColumn get year => integer().nullable()();
  RealColumn get rating => real().nullable()();
  TextColumn get summary => text().nullable()();
  TextColumn get originalTitle => text().nullable()();
  TextColumn get author => text().nullable()();
  TextColumn get publisher => text().nullable()();
  TextColumn get userEditedFields => text().withDefault(const Constant(''))();
  TextColumn get videoSeriesPath => text().nullable()();
  TextColumn get videoSeriesRole => text().nullable()();
  TextColumn get shelfStatus => text().withDefault(const Constant('unread'))();
  IntColumn get userRating => integer().withDefault(const Constant(0))();
  TextColumn get audioCategory => text().withDefault(const Constant('auto'))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class MediaChaptersTable extends Table {
  @override
  String get tableName => 'media_chapters';

  TextColumn get uuid => text()();
  TextColumn get mediaItemUuid => text()();
  TextColumn get title => text()();
  TextColumn get relativePath => text()();
  TextColumn get containerType => text()(); // folder | zip | cbz | video_file
  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  IntColumn get fileModifiedAt => integer()();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  TextColumn get coverCacheKey => text().nullable()();
  TextColumn get summary => text().nullable()();
  IntColumn get seasonNumber => integer().nullable()();
  IntColumn get episodeNumber => integer().nullable()();
  TextColumn get seasonName => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class ReadingProgressTable extends Table {
  @override
  String get tableName => 'reading_progress';

  TextColumn get uuid => text()();
  TextColumn get mediaItemUuid => text().unique()();
  TextColumn get chapterUuid => text().nullable()();
  IntColumn get pageIndex => integer().withDefault(const Constant(0))();
  IntColumn get totalPages => integer().withDefault(const Constant(0))();
  RealColumn get scrollFraction => real().withDefault(const Constant(0.0))();
  RealColumn get progressRatio => real().withDefault(const Constant(0.0))();
  TextColumn get locatorJson => text().nullable()();
  IntColumn get lastReadAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

/// Per-chapter / per-episode progress. Complements [ReadingProgressTable],
/// which remains one row per work (the last-opened position used by Home
/// Continue and the cinema hero). Unique on (mediaItemUuid, chapterUuid).
class ChapterReadingProgressTable extends Table {
  @override
  String get tableName => 'chapter_reading_progress';

  TextColumn get uuid => text()();
  TextColumn get mediaItemUuid => text()();
  TextColumn get chapterUuid => text()();
  IntColumn get pageIndex => integer().withDefault(const Constant(0))();
  IntColumn get totalPages => integer().withDefault(const Constant(0))();
  RealColumn get scrollFraction => real().withDefault(const Constant(0.0))();
  RealColumn get progressRatio => real().withDefault(const Constant(0.0))();
  TextColumn get locatorJson => text().nullable()();
  IntColumn get lastReadAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};

  @override
  List<Set<Column>> get uniqueKeys => [
        {mediaItemUuid, chapterUuid},
      ];
}

class BookmarksTable extends Table {
  @override
  String get tableName => 'bookmarks';

  TextColumn get uuid => text()();
  TextColumn get mediaItemUuid => text()();
  TextColumn get chapterUuid => text().nullable()();
  TextColumn get title => text()();
  TextColumn get excerpt => text().withDefault(const Constant(''))();
  IntColumn get pageIndex => integer().withDefault(const Constant(0))();
  TextColumn get locatorJson => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class AppPreferencesTable extends Table {
  @override
  String get tableName => 'app_preferences';

  TextColumn get key => text()();
  TextColumn get valueJson => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

class BookCollectionsTable extends Table {
  @override
  String get tableName => 'book_collections';

  TextColumn get uuid => text()();
  TextColumn get title => text()();
  TextColumn get mediaType => text().withDefault(const Constant('book'))();
  TextColumn get coverCacheKey => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class BookCollectionItemsTable extends Table {
  @override
  String get tableName => 'book_collection_items';

  TextColumn get uuid => text()();
  TextColumn get collectionUuid => text()();
  TextColumn get mediaItemUuid => text()();
  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class OnlineSourcesTable extends Table {
  @override
  String get tableName => 'online_sources';

  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get groupName => text().withDefault(const Constant(''))();
  TextColumn get mediaType => text()();
  TextColumn get baseUrl => text()();
  TextColumn get ruleJson => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class OnlineReadingProgressTable extends Table {
  @override
  String get tableName => 'online_reading_progress';

  TextColumn get uuid => text()();
  TextColumn get sourceUuid => text()();
  TextColumn get workKey => text()();
  TextColumn get mediaType => text()();
  TextColumn get workTitle => text().withDefault(const Constant(''))();
  TextColumn get coverUrl => text().nullable()();
  TextColumn get author => text().nullable()();
  TextColumn get chapterKey => text().withDefault(const Constant(''))();
  TextColumn get chapterTitle => text().withDefault(const Constant(''))();
  IntColumn get chapterIndex => integer().withDefault(const Constant(0))();
  IntColumn get pageIndex => integer().withDefault(const Constant(0))();
  IntColumn get totalPages => integer().withDefault(const Constant(0))();
  RealColumn get scrollFraction => real().withDefault(const Constant(0.0))();
  RealColumn get progressRatio => real().withDefault(const Constant(0.0))();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  TextColumn get locatorJson => text().nullable()();
  IntColumn get lastReadAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};

  @override
  List<Set<Column>> get uniqueKeys => [
        {sourceUuid, workKey},
      ];
}

class OnlineFavoritesTable extends Table {
  @override
  String get tableName => 'online_favorites';

  TextColumn get uuid => text()();
  TextColumn get sourceUuid => text()();
  TextColumn get workKey => text()();
  TextColumn get mediaType => text()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();
  TextColumn get coverUrl => text().nullable()();
  TextColumn get summary => text().nullable()();
  TextColumn get latestChapter => text().nullable()();
  TextColumn get category => text().nullable()();
  IntColumn get savedAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};

  @override
  List<Set<Column>> get uniqueKeys => [
        {sourceUuid, workKey},
      ];
}

class MediaTagsTable extends Table {
  @override
  String get tableName => 'media_tags';

  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get colorHex => text().withDefault(const Constant('#3B82F6'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class SmartViewsTable extends Table {
  @override
  String get tableName => 'smart_views';

  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get mediaType => text().nullable()();
  TextColumn get ruleJson => text().withDefault(const Constant('{}'))();
  TextColumn get colorHex => text().withDefault(const Constant('#3B82F6'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class ReadingActivityLogsTable extends Table {
  @override
  String get tableName => 'reading_activity_logs';

  TextColumn get uuid => text()();
  TextColumn get dateKey => text()(); // YYYY-MM-DD
  TextColumn get mediaType => text()();
  IntColumn get durationSec => integer().withDefault(const Constant(0))();
  IntColumn get unitsCompleted => integer().withDefault(const Constant(0))();
  IntColumn get charactersRead => integer().withDefault(const Constant(0))();
  IntColumn get worksCompleted => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};

  @override
  List<Set<Column>> get uniqueKeys => [
        {dateKey, mediaType},
      ];
}

class AiConversationsTable extends Table {
  @override
  String get tableName => 'ai_conversations';

  TextColumn get uuid => text()();
  TextColumn get title => text()();
  TextColumn get profileId => text().withDefault(const Constant(''))();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}

class AiMessagesTable extends Table {
  @override
  String get tableName => 'ai_messages';

  TextColumn get uuid => text()();
  TextColumn get conversationUuid => text()();
  TextColumn get role => text()(); // user | assistant | tool | system
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get toolCallsJson => text().nullable()();
  TextColumn get toolCallId => text().nullable()();
  TextColumn get toolName => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {uuid};
}