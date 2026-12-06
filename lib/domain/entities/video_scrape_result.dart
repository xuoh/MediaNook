/// Normalized metadata candidate returned by an online video scraper
/// (TMDB or Bangumi) ready to be previewed in manual-match UI or applied to
/// a local video item.
class VideoScrapeCandidate {
  const VideoScrapeCandidate({
    required this.provider,
    required this.providerId,
    required this.mediaKind,
    required this.title,
    this.originalTitle,
    this.year,
    this.rating,
    this.summary,
    this.posterUrl,
    this.backdropUrl,
    this.genres = const [],
  });

  /// `'tmdb'` or `'bangumi'`.
  final String provider;

  /// Provider-specific unique ID (e.g. TMDB ID or Bangumi subject ID).
  final String providerId;

  /// `'movie'`, `'tv'`, or `'anime'`.
  final String mediaKind;

  final String title;
  final String? originalTitle;
  final int? year;

  /// Normalized `0..10` score.
  final double? rating;
  final String? summary;
  final String? posterUrl;
  final String? backdropUrl;
  final List<String> genres;

  String get providerLabel => provider == 'bangumi' ? 'Bangumi' : 'TMDB';
}

/// Normalized per-episode metadata returned by TMDB season API or Bangumi
/// episodes API for multi-episode TV / Anime collections.
class VideoEpisodeMetadata {
  const VideoEpisodeMetadata({
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    this.summary,
    this.stillUrl,
  });

  final int seasonNumber;
  final int episodeNumber;
  final String title;
  final String? summary;
  final String? stillUrl;
}
