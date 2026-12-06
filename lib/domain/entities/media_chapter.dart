import 'media_enums.dart';

class MediaChapter {
  const MediaChapter({
    required this.uuid,
    required this.mediaItemUuid,
    required this.title,
    required this.relativePath,
    required this.containerType,
    required this.sortIndex,
    required this.fileSize,
    required this.fileModifiedAt,
    this.pageCount = 0,
    this.coverCacheKey,
    this.summary,
    this.seasonNumber,
    this.episodeNumber,
    this.seasonName,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String mediaItemUuid;
  final String title;

  /// Path normalized with `/` relative to the parent [MediaSource.rootPath].
  final String relativePath;
  final ChapterContainerType containerType;
  final int sortIndex;
  final int fileSize;
  final DateTime fileModifiedAt;
  final int pageCount;
  final String? coverCacheKey;
  final String? summary;
  final int? seasonNumber;
  final int? episodeNumber;

  /// Optional custom or auto-detected named season label (e.g. `剧场版`, `最终季`,
  /// or a spinoff sub-series name). When non-empty, groups episodes under this
  /// named tab instead of generic `Season N`.
  final String? seasonName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}
