import 'dart:typed_data';

import '../entities/reader_settings.dart';
import '../entities/video_scrape_result.dart';

/// Abstracts online video metadata scraping (TMDB + Bangumi) and optional
/// Kodi/Jellyfin `.nfo` + `poster.jpg` export so `dart:io` stays strictly
/// inside `lib/data/`.
abstract interface class VideoScraperService {
  /// Searches TMDB and/or Bangumi according to [settings] (or [sourceOverride])
  /// and returns ranked metadata candidates.
  Future<List<VideoScrapeCandidate>> search({
    required String query,
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
    VideoScraperSource? sourceOverride,
  });

  /// Downloads poster or backdrop image bytes from [url].
  Future<Uint8List?> downloadImage(
    String url, {
    required VideoScraperSettings settings,
  });

  /// Verifies TMDB API key / mirror / proxy connectivity and throws a
  /// descriptive error message on failure.
  Future<void> testTmdbConnection(VideoScraperSettings settings);

  /// Fetches per-episode titles, summaries, and optional still images for a
  /// matched TV series (TMDB) or anime subject (Bangumi).
  Future<List<VideoEpisodeMetadata>> fetchEpisodes({
    required VideoScrapeCandidate series,
    required int seasonNumber,
    required VideoScraperSettings settings,
  });

  /// Optionally exports Kodi/Emby/Jellyfin-compatible `.nfo`, `poster.jpg`,
  /// and `fanart.jpg` alongside the video item on disk.
  Future<void> exportNfoAndPoster({
    required String sourceRootPath,
    required String relativePath,
    required bool isCollection,
    required VideoScrapeCandidate metadata,
    Uint8List? posterBytes,
    Uint8List? backdropBytes,
  });
}
