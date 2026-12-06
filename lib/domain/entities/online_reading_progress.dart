import 'media_enums.dart';
import 'online_source_entities.dart';

/// Independent reading/playback progress for online rule-sourced works
/// across all four media types (book, comic, video, audio).
///
/// Kept separate from local-library `reading_progress` so online detail URLs
/// never collide with local media-item UUIDs / relative-path semantics.
class OnlineReadingProgress {
  const OnlineReadingProgress({
    required this.uuid,
    required this.sourceUuid,
    required this.workKey,
    required this.mediaType,
    this.workTitle = '',
    this.coverUrl,
    this.author,
    this.chapterKey = '',
    this.chapterTitle = '',
    this.chapterIndex = 0,
    this.pageIndex = 0,
    this.totalPages = 0,
    this.scrollFraction = 0.0,
    this.progressRatio = 0.0,
    this.positionMs = 0,
    this.durationMs = 0,
    this.locatorJson,
    required this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String sourceUuid;

  /// Stable work identity — typically the detail URL.
  final String workKey;
  final MediaType mediaType;
  final String workTitle;
  final String? coverUrl;
  final String? author;

  /// Stable chapter/episode/track identity — typically the chapter URL.
  final String chapterKey;
  final String chapterTitle;
  final int chapterIndex;
  final int pageIndex;
  final int totalPages;
  final double scrollFraction;
  final double progressRatio;
  final int positionMs;
  final int durationMs;
  final String? locatorJson;
  final DateTime lastReadAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  /// Converts this history entry back into an [OnlineSearchResult] so the user
  /// can reopen its detail page directly without re-searching.
  OnlineSearchResult toSearchResult({required String sourceName}) {
    return OnlineSearchResult(
      sourceUuid: sourceUuid,
      sourceName: sourceName,
      mediaType: mediaType,
      title: workTitle.isNotEmpty ? workTitle : workKey,
      detailUrl: workKey,
      author: author,
      coverUrl: coverUrl,
      latestChapter: chapterTitle.isNotEmpty ? chapterTitle : null,
    );
  }
}
