class ReadingProgress {
  const ReadingProgress({
    required this.uuid,
    required this.mediaItemUuid,
    this.chapterUuid,
    this.pageIndex = 0,
    this.totalPages = 0,
    this.scrollFraction = 0.0,
    this.progressRatio = 0.0,
    this.locatorJson,
    required this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String mediaItemUuid;
  final String? chapterUuid;
  final int pageIndex;
  final int totalPages;
  final double scrollFraction;
  final double progressRatio;
  final String? locatorJson;
  final DateTime lastReadAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

class BookBookmark {
  const BookBookmark({
    required this.uuid,
    required this.mediaItemUuid,
    this.chapterUuid,
    required this.title,
    this.excerpt = '',
    this.pageIndex = 0,
    this.locatorJson,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String mediaItemUuid;
  final String? chapterUuid;
  final String title;
  final String excerpt;
  final int pageIndex;
  final String? locatorJson;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

typedef BookmarkSearchHit = ({BookBookmark bookmark, String workTitle});
