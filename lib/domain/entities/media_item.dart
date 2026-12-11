import 'media_enums.dart';
import 'reading_progress.dart';

class MediaItem {
  const MediaItem({
    required this.uuid,
    required this.sourceUuid,
    required this.mediaType,
    required this.subType,
    required this.title,
    required this.relativePath,
    required this.fileSize,
    required this.fileModifiedAt,
    this.coverCacheKey,
    this.unitCount = 0,
    this.lastOpenedAt,
    this.year,
    this.rating,
    this.summary,
    this.originalTitle,
    this.author,
    this.publisher,
    this.userEditedFields = const <String>{},
    this.videoSeriesPath,
    this.videoSeriesRole,
    this.shelfStatus = ShelfStatus.unread,
    this.userRating = 0,
    this.audioCategory = AudioCategory.auto,
    this.tags = const <String>[],
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String sourceUuid;
  final MediaType mediaType;
  final MediaSubType subType;
  final String title;

  /// Path normalized with `/` relative to the parent [MediaSource.rootPath].
  final String relativePath;
  final int fileSize;
  final DateTime fileModifiedAt;
  final String? coverCacheKey;

  /// Chapters count (comic series), episodes count (video collection), or pages count.
  final int unitCount;
  final DateTime? lastOpenedAt;

  /// Optional metadata parsed from `.nfo`, `ComicInfo.xml`, EPUB OPF, or MOBI EXTH.
  final int? year;
  final double? rating;
  final String? summary;
  final String? originalTitle;
  final String? author;
  final String? publisher;

  /// Metadata field names explicitly edited by the user (e.g. `title`,
  /// `author`, `summary`) that must be preserved across rescans.
  final Set<String> userEditedFields;

  /// User shelf status (`unread`, `reading`, `completed`, `on_hold`).
  final ShelfStatus shelfStatus;

  final String? videoSeriesPath;
  final VideoSeriesRole? videoSeriesRole;

  /// Personal 1–5 star rating (`0` means unrated). Separate from scraped [rating].
  final int userRating;

  /// Audio sub-classification (`auto`, `music`, `audiobook`).
  final AudioCategory audioCategory;

  /// User-assigned custom tag names attached to this work.
  final List<String> tags;

  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

class MediaItemWithProgress {
  const MediaItemWithProgress({
    required this.item,
    required this.sourceRootPath,
    this.progress,
  });

  final MediaItem item;
  final String sourceRootPath;
  final ReadingProgress? progress;
}

final RegExp _audiobookKeywordPattern = RegExp(
  r'(有声书|有声小说|广播剧|评书|相声|播客|演播|播讲|朗读|全本|合集\s*\d+|audiobook|podcast|spoken\s*word|drama\s*cd|第\s*\d+\s*[集回话章讲部]|\b\d{1,4}\s*[-~_]\s*\d{2,4}\b)',
  caseSensitive: false,
);

/// Resolves whether an audio [MediaItem] is [AudioCategory.audiobook] or
/// [AudioCategory.music], respecting explicit user overrides first.
AudioCategory resolveEffectiveAudioCategory(
  MediaItem item, {
  int? trackDurationSec,
}) {
  if (item.audioCategory != AudioCategory.auto) {
    return item.audioCategory;
  }
  final lowerPath = item.relativePath.toLowerCase();
  if (lowerPath.endsWith('.m4b') || lowerPath.contains('.m4b')) {
    return AudioCategory.audiobook;
  }
  final haystack = [
    item.title,
    item.relativePath,
    item.publisher ?? '',
    item.summary ?? '',
    ...item.tags,
  ].join(' ');
  if (_audiobookKeywordPattern.hasMatch(haystack)) {
    return AudioCategory.audiobook;
  }
  if (item.subType == MediaSubType.audioAlbum && item.unitCount >= 25) {
    return AudioCategory.audiobook;
  }
  if (trackDurationSec != null && trackDurationSec >= 1200) {
    return AudioCategory.audiobook;
  }
  if (item.subType == MediaSubType.audioSingle &&
      item.fileSize >= 25 * 1024 * 1024 &&
      !lowerPath.endsWith('.flac') &&
      !lowerPath.endsWith('.wav') &&
      !lowerPath.endsWith('.ape') &&
      !lowerPath.endsWith('.aiff') &&
      !lowerPath.endsWith('.alac')) {
    return AudioCategory.audiobook;
  }
  return AudioCategory.music;
}

/// Computes the effective shelf status shown on cards & filters: preserves
/// explicit user status (`reading`/`completed`/`onHold`) and derives progress
/// status automatically when [MediaItem.shelfStatus] is still `unread`.
ShelfStatus resolveEffectiveShelfStatus(MediaItemWithProgress entry) {
  if (entry.item.shelfStatus != ShelfStatus.unread) {
    return entry.item.shelfStatus;
  }
  final prog = entry.progress;
  if (prog == null) return ShelfStatus.unread;
  if (prog.progressRatio >= 0.98) return ShelfStatus.completed;
  if (prog.progressRatio > 0.005 || prog.pageIndex > 0) {
    return ShelfStatus.reading;
  }
  return ShelfStatus.unread;
}
