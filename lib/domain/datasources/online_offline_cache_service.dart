import 'dart:typed_data';

import '../entities/download_task.dart';
import '../entities/media_enums.dart';
import '../entities/online_source_entities.dart';

/// Persistent local disk record for a cached online video episode or audio track.
class CachedMediaStreamRecord {
  const CachedMediaStreamRecord({
    required this.localPath,
    this.isHlsPlaylist = false,
    this.mimeType = '',
    this.lyrics,
    this.sizeBytes = 0,
  });

  /// Absolute local path to the cached media file (e.g. `.mp4`/`.mp3`) or
  /// rewritten offline HLS playlist (`index.m3u8`).
  final String localPath;
  final bool isHlsPlaylist;
  final String mimeType;
  final String? lyrics;
  final int sizeBytes;
}

/// Disk usage statistics for persistent online offline media cache across all
/// four media types (books, comics, videos, and audio).
class OnlineOfflineCacheStats {
  const OnlineOfflineCacheStats({
    this.cachedBookChapters = 0,
    this.cachedComicChapters = 0,
    this.cachedComicImages = 0,
    this.cachedVideoEpisodes = 0,
    this.cachedAudioTracks = 0,
    this.totalBytes = 0,
    this.bytesByType = const {},
  });

  final int cachedBookChapters;
  final int cachedComicChapters;
  final int cachedComicImages;
  final int cachedVideoEpisodes;
  final int cachedAudioTracks;
  final int totalBytes;
  final Map<MediaType, int> bytesByType;

  int get totalCachedUnits =>
      cachedBookChapters +
      cachedComicChapters +
      cachedVideoEpisodes +
      cachedAudioTracks;

  bool get isEmpty =>
      cachedBookChapters == 0 &&
      cachedComicChapters == 0 &&
      cachedComicImages == 0 &&
      cachedVideoEpisodes == 0 &&
      cachedAudioTracks == 0;
}

/// Abstracts persistent disk storage for downloaded online book chapters,
/// online comic chapters + images, online video episodes (MP4 / HLS), and
/// online audio tracks, keeping `dart:io` strictly isolated inside `lib/data/`.
abstract interface class OnlineOfflineCacheService {
  Future<OnlineBookChapterContent?> readBookChapter({
    required String sourceUuid,
    required String chapterUrl,
  });

  Future<void> writeBookChapter({
    required String sourceUuid,
    required String chapterUrl,
    required OnlineBookChapterContent content,
  });

  Future<Set<String>> listCachedBookChapterUrls({
    required String sourceUuid,
    required List<String> candidateUrls,
  });

  Future<OnlineComicChapterPages?> readComicChapter({
    required String sourceUuid,
    required String chapterUrl,
  });

  Future<void> writeComicChapter({
    required String sourceUuid,
    required String chapterUrl,
    required OnlineComicChapterPages pages,
  });

  Future<Uint8List?> readComicImage(String imageUrl);

  Future<void> writeComicImage(String imageUrl, Uint8List bytes);

  Future<Set<String>> listCachedComicChapterUrls({
    required String sourceUuid,
    required List<String> candidateUrls,
  });

  Future<CachedMediaStreamRecord?> readCachedMediaStream({
    required String sourceUuid,
    required String chapterUrl,
    required MediaType mediaType,
  });

  Future<CachedMediaStreamRecord> downloadAndCacheMediaStream({
    required String sourceUuid,
    required String chapterUrl,
    required MediaType mediaType,
    required String streamUrl,
    Map<String, String> headers = const {},
    String? lyrics,
    String? httpProxy,
    bool followSystemProxy = true,
    bool Function()? isCancelled,
    void Function(int bytes, int expected)? onBytes,
    void Function(int completed, int total)? onParts,
  });

  Future<Set<String>> listCachedMediaStreamUrls({
    required String sourceUuid,
    required MediaType mediaType,
    required List<String> candidateUrls,
  });

  /// Resolve persisted failures against the current table of contents.
  Future<List<OnlineChapter>> failedChapters(OnlineWorkDetail detail);

  Future<void> setChapterFailure(
    OnlineWorkDetail detail,
    OnlineChapter chapter, {
    required bool failed,
  });

  Future<void> clearFailures(OnlineWorkDetail detail);

  Future<DownloadTask?> loadTask(String key);
  Future<List<DownloadTask>> loadTasks();
  Future<void> saveTask(DownloadTask task);
  Future<void> removeTask(String key);
  Future<int> taskBytes(DownloadTask task);
  Future<int?> freeBytes();
  Future<OnlineOfflineCacheStats> getStats();

  Future<void> clearCachedChapters({
    required String sourceUuid,
    required MediaType mediaType,
    required List<String> chapterUrls,
  });

  Future<void> clearWorkCache({
    required String sourceUuid,
    required List<String> chapterUrls,
    required bool isComic,
  });

  Future<void> clearTypes(Set<MediaType> types);
  Future<void> clearAll();
}
