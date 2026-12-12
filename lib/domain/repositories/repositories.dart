import '../entities/book_collection.dart';
import '../entities/library_organization.dart';
import '../entities/media_chapter.dart';
import '../entities/media_enums.dart';
import '../entities/media_item.dart';
import '../entities/media_source.dart';
import '../entities/online_reading_progress.dart';
import '../entities/online_source_entities.dart';
import '../entities/reader_settings.dart';
import '../entities/reading_progress.dart';

enum ScanPhase { idle, walking, indexing, covers }

class ScanProgressUpdate {
  const ScanProgressUpdate({
    required this.phase,
    this.sourceUuid,
    this.sourceName = '',
    this.processed = 0,
    this.total = 0,
  });

  final ScanPhase phase;
  final String? sourceUuid;
  final String sourceName;
  final int processed;
  final int total;

  double? get fraction =>
      total > 0 ? (processed / total).clamp(0.0, 1.0) : null;
}

class ScanResult {
  const ScanResult({
    this.added = 0,
    this.updated = 0,
    this.removed = 0,
    this.moved = 0,
    this.skippedDuplicates = 0,
    this.failedDirs = const [],
    this.rootError,
    this.sourceErrors = const [],
  });

  final int added;
  final int updated;
  final int removed;
  final int moved;
  final int skippedDuplicates;
  final List<String> failedDirs;
  final String? rootError;
  final List<String> sourceErrors;

  bool get ok => rootError == null && sourceErrors.isEmpty;
  bool get hasWarnings =>
      rootError != null || failedDirs.isNotEmpty || sourceErrors.isNotEmpty;

  ScanResult operator +(ScanResult other) => ScanResult(
        added: added + other.added,
        updated: updated + other.updated,
        removed: removed + other.removed,
        moved: moved + other.moved,
        skippedDuplicates: skippedDuplicates + other.skippedDuplicates,
        failedDirs: [...failedDirs, ...other.failedDirs],
        rootError: rootError ?? other.rootError,
        sourceErrors: [...sourceErrors, ...other.sourceErrors],
      );
}

abstract interface class MediaSourceRepository {
  Stream<List<MediaSource>> watchActiveSources();
  Future<List<MediaSource>> getActiveSources();
  Future<MediaSource?> getByUuid(String uuid);
  Future<MediaSource> addSource({
    required String name,
    required String rootPath,
    required MediaType mediaType,
    String providerType = MediaSource.providerLocal,
    List<String> excludedSubdirs = const [],
    List<String> includedFiles = const [],
  });
  Future<void> updateSourceConfig({
    required String uuid,
    String? name,
    List<String>? excludedSubdirs,
    List<String>? excludedItems,
    List<String>? includedFiles,
  });
  Future<void> softDeleteSource(String uuid);
  Future<void> updateLastScanned(
    String uuid,
    DateTime timestamp, {
    String? error,
  });
}

abstract interface class MediaLibraryRepository {
  Stream<List<MediaItemWithProgress>> watchItemsByType(
    MediaType type, {
    String searchQuery = '',
    LibrarySortBy sortBy = LibrarySortBy.titleAsc,
  });

  Future<MediaItemWithProgress?> getItemByUuid(String uuid);
  Future<List<MediaChapter>> getChaptersForItem(String mediaItemUuid);
  Future<List<MediaChapter>> getChaptersForItems(List<String> itemUuids);
  Future<void> touchLastOpened(String mediaItemUuid, DateTime when);
  Future<void> updateCoverCacheKey(String mediaItemUuid, String? coverCacheKey);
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
  });

  /// Removes a single work from MediaNook's index without deleting the local
  /// file or excluding its containing folder: soft-deletes the item (and its
  /// collection links) and records its relative path in the parent source's
  /// exclusion list (or removes it from a single-file source's file list).
  Future<void> excludeItemFromIndex(String mediaItemUuid);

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
  });

  /// Removes a single item (when [mediaItemUuid] is provided) or all items
  /// from Recently Read history.
  Future<void> clearRecentHistory({String? mediaItemUuid});

  /// Returns all cover cache keys currently referenced by active media items,
  /// chapters, video backdrops, and user collections.
  Future<Set<String>> getAllReferencedCoverKeys();

  Future<void> updateItemShelfStatus(String mediaItemUuid, ShelfStatus status);
  Future<void> batchUpdateShelfStatus(
    List<String> mediaItemUuids,
    ShelfStatus status,
  );
  Future<void> updateItemUserRating(String mediaItemUuid, int rating);
  Future<void> updateItemAudioCategory(
    String mediaItemUuid,
    AudioCategory category,
  );
  Future<void> updateItemTags(String mediaItemUuid, List<String> tags);
  Future<void> batchAddTag(List<String> mediaItemUuids, String tagName);
  Future<List<MediaItemWithProgress>> getAllActiveItems({MediaType? type});
}

abstract interface class ReadingProgressRepository {
  Future<Map<String, double>> videoChapterFractions(String mediaItemUuid);

  Future<ReadingProgress?> getProgress(String mediaItemUuid);
  Future<void> saveProgress({
    required String mediaItemUuid,
    String? chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  });

  /// Per-chapter / per-episode progress used by the video player so that
  /// switching episodes restores that episode's own position. Returns null
  /// when [chapterUuid] is empty or no row exists.
  Future<ReadingProgress?> getChapterProgress(
    String mediaItemUuid,
    String chapterUuid,
  );

  /// Upserts per-chapter progress without overwriting the work-level
  /// [reading_progress] row or [media_items.lastOpenedAt].
  Future<void> saveChapterProgress({
    required String mediaItemUuid,
    required String chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  });
}

abstract interface class BookmarkRepository {
  Future<List<BookmarkSearchHit>> searchBookmarks(String query);
  Stream<List<BookBookmark>> watchBookmarks(String mediaItemUuid);
  Future<List<BookBookmark>> getBookmarks(String mediaItemUuid);
  Future<BookBookmark> addBookmark({
    required String mediaItemUuid,
    String? chapterUuid,
    required String title,
    String excerpt = '',
    required int pageIndex,
    String? locatorJson,
  });
  Future<void> softDeleteBookmark(String bookmarkUuid);
}

abstract interface class SettingsRepository {
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
}

abstract interface class LibraryScanService {
  Future<ScanResult> scanSource(
    String sourceUuid, {
    void Function(ScanProgressUpdate progress)? onProgress,
  });
  Future<ScanResult> scanAllSources({
    MediaType? filterType,
    void Function(ScanProgressUpdate progress)? onProgress,
  });
}

abstract interface class BookCollectionRepository {
  Stream<List<BookCollectionWithItems>> watchCollections();
  Stream<BookCollectionWithItems?> watchCollectionByUuid(String collectionUuid);
  Future<BookCollection> createCollection({
    required String title,
    required List<String> mediaItemUuids,
    MediaType? mediaType,
  });
  Future<void> addBooksToCollection({
    required String collectionUuid,
    required List<String> mediaItemUuids,
  });
  Future<void> removeBookFromCollection({
    required String collectionUuid,
    required String mediaItemUuid,
  });
  Future<void> renameCollection({
    required String collectionUuid,
    required String newTitle,
  });
  Future<void> reorderCollections(List<String> orderedCollectionUuids);
  Future<void> softDeleteCollection(String collectionUuid);
}

abstract interface class OnlineSourceRepository {
  Stream<List<OnlineRuleSource>> watchSources({MediaType? mediaType});
  Future<List<OnlineRuleSource>> getActiveSources({MediaType? mediaType});
  Future<OnlineRuleSource?> getByUuid(String uuid);
  Future<OnlineRuleSource> upsertSource(OnlineRuleSource source);
  Future<int> importSources(List<OnlineRuleSource> sources);
  Future<void> setEnabled(String uuid, bool enabled);
  Future<void> setSourcesEnabled(List<String> uuids, bool enabled);
  Future<void> updateLastError(String uuid, String? error);
  Future<void> softDeleteSource(String uuid);
  Future<void> softDeleteSources(List<String> uuids);
}

abstract interface class OnlineReadingProgressRepository {
  Future<OnlineReadingProgress?> getProgress({
    required String sourceUuid,
    required String workKey,
  });

  Stream<List<OnlineReadingProgress>> watchRecent({
    MediaType? mediaType,
    int limit = 60,
  });

  Future<List<OnlineReadingProgress>> getRecent({
    MediaType? mediaType,
    int limit = 5000,
  });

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
  });

  Future<void> backfillMetadata({
    required String sourceUuid,
    required String workKey,
    String? coverUrl,
    String? author,
  });

  Future<void> clearProgress({
    required String sourceUuid,
    required String workKey,
  });

  /// Soft-deletes multiple online history records atomically in a single
  /// transaction and returns the number of rows affected.
  Future<int> clearProgressBatch(
    List<({String sourceUuid, String workKey})> entries,
  );

  Future<void> clearAllProgress({MediaType? mediaType});
}

abstract interface class OnlineFavoriteRepository {
  Stream<List<OnlineFavorite>> watchFavorites({MediaType? mediaType});

  Future<List<OnlineFavorite>> getFavorites({MediaType? mediaType});

  Stream<bool> watchIsFavorite({
    required String sourceUuid,
    required String workKey,
  });

  Future<bool> isFavorite({
    required String sourceUuid,
    required String workKey,
  });

  /// Toggles favorite status for [favorite] and returns `true` if now saved,
  /// or `false` if removed.
  Future<bool> toggleFavorite(OnlineFavorite favorite);

  Future<void> removeFavorite({
    required String sourceUuid,
    required String workKey,
  });
}

/// Unified repository for V5.0 cross-library tags, dynamic smart views,
/// daily consumption activity logs (annual report), and persistent AI chats.
abstract interface class LibraryOrganizationRepository {
  // --- Tags ---
  Stream<List<MediaTag>> watchTags();
  Future<List<MediaTag>> getTags();
  Future<MediaTag> upsertTag({
    required String name,
    String colorHex = '#3B82F6',
  });
  Future<void> renameTag(String tagUuid, String newName);
  Future<void> deleteTag(String tagUuid);

  // --- Smart Views ---
  Stream<List<SmartView>> watchSmartViews();
  Future<List<SmartView>> getSmartViews();
  Future<SmartView> upsertSmartView({
    String? uuid,
    required String name,
    required SmartViewRule rule,
    MediaType? mediaType,
    String colorHex = '#3B82F6',
  });
  Future<void> deleteSmartView(String smartViewUuid);

  // --- Daily Reading/Consumption Activity Logs ---
  Stream<List<ReadingActivityEntry>> watchActivityLogs();
  Future<List<ReadingActivityEntry>> getActivityLogs({
    String? fromDateKey,
    String? toDateKey,
  });
  Future<void> recordActivity({
    required String dateKey,
    required MediaType mediaType,
    int durationSec = 0,
    int unitsCompleted = 0,
    int charactersRead = 0,
    int worksCompleted = 0,
  });

  // --- Persistent AI Conversations & Messages ---
  Stream<List<AiConversationRecord>> watchAiConversations();
  Future<List<AiMessageRecord>> getAiMessages(String conversationUuid);
  Future<AiConversationRecord> createAiConversation({
    required String title,
    String profileId = '',
    String systemPrompt = '',
  });
  Future<void> updateAiConversationTitle(String conversationUuid, String title);
  Future<void> deleteAiConversation(String conversationUuid);
  Future<AiMessageRecord> appendAiMessage({
    required String conversationUuid,
    required String role,
    required String content,
    String? toolCallsJson,
    String? toolCallId,
    String? toolName,
  });
}
