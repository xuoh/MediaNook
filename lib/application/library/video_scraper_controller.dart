import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/episode_number_parser.dart';
import '../../core/utils/video_title_cleaner.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/reader_settings.dart';
import '../../domain/entities/video_scrape_result.dart';
import '../providers/app_providers.dart';
import 'library_controller.dart';

/// Deterministic cover-cache key for a scraped video's wide backdrop / fanart.
String videoBackdropCacheKey(String mediaItemUuid) =>
    'video_backdrop_$mediaItemUuid.jpg';

class VideoScrapeProgressState {
  const VideoScrapeProgressState({
    this.isScraping = false,
    this.currentTitle = '',
    this.processed = 0,
    this.total = 0,
    this.succeeded = 0,
    this.failed = 0,
    this.lastError,
  });

  final bool isScraping;
  final String currentTitle;
  final int processed;
  final int total;
  final int succeeded;
  final int failed;
  final String? lastError;

  double get fraction => total <= 0 ? 0.0 : (processed / total).clamp(0.0, 1.0);

  VideoScrapeProgressState copyWith({
    bool? isScraping,
    String? currentTitle,
    int? processed,
    int? total,
    int? succeeded,
    int? failed,
    String? lastError,
  }) {
    return VideoScrapeProgressState(
      isScraping: isScraping ?? this.isScraping,
      currentTitle: currentTitle ?? this.currentTitle,
      processed: processed ?? this.processed,
      total: total ?? this.total,
      succeeded: succeeded ?? this.succeeded,
      failed: failed ?? this.failed,
      lastError: lastError,
    );
  }
}

class VideoScrapeBatchSummary {
  const VideoScrapeBatchSummary({
    required this.total,
    required this.succeeded,
    required this.failed,
    this.cancelled = false,
  });

  final int total;
  final int succeeded;
  final int failed;
  final bool cancelled;
}

class VideoScraperController extends Notifier<VideoScrapeProgressState> {
  bool _cancelRequested = false;

  @override
  VideoScrapeProgressState build() => const VideoScrapeProgressState();

  /// Requests graceful cancellation of the currently running batch scrape.
  void cancelBatch() {
    if (state.isScraping) {
      _cancelRequested = true;
    }
  }

  VideoScraperSettings _currentSettings() {
    return ref.read(appSettingsProvider).asData?.value.videoScraperSettings ??
        const VideoScraperSettings();
  }

  /// Searches TMDB and/or Bangumi for candidate metadata matches.
  ///
  /// Automatically passes `preferredMediaKind` (`'tv'` for multi-episode
  /// collections, `'movie'` for standalone videos) and retries with cleaned
  /// fallback queries (e.g. stripping glued director prefixes or subtitles)
  /// when the primary query yields zero hits.
  Future<List<VideoScrapeCandidate>> searchCandidates(
    MediaItemWithProgress entry, {
    String? customQuery,
    int? customYear,
    VideoScraperSource? sourceOverride,
  }) async {
    final cleaned = cleanVideoTitleForScrape(entry.item.title);
    final query = (customQuery ?? cleaned.query).trim();
    final year = customYear ?? cleaned.year ?? entry.item.year;
    if (query.isEmpty) return const [];

    final preferredKind =
        entry.item.subType == MediaSubType.videoCollection ? 'tv' : 'movie';
    final scraper = ref.read(videoScraperServiceProvider);
    final settings = _currentSettings();

    final primaryResults = await scraper.search(
      query: query,
      year: year,
      preferredMediaKind: preferredKind,
      settings: settings,
      sourceOverride: sourceOverride,
    );
    if (primaryResults.isNotEmpty || customQuery != null) {
      return primaryResults;
    }

    // Retry automatically with cleaned fallback queries (e.g. stripped director
    // prefix or title before colon).
    for (final fallback in cleaned.fallbackQueries) {
      final hits = await scraper.search(
        query: fallback,
        year: year,
        preferredMediaKind: preferredKind,
        settings: settings,
        sourceOverride: sourceOverride,
      );
      if (hits.isNotEmpty) return hits;
    }

    // Final retry dropping strict year filter in case filename year differed.
    if (year != null) {
      final relaxed = await scraper.search(
        query: query,
        preferredMediaKind: preferredKind,
        settings: settings,
        sourceOverride: sourceOverride,
      );
      if (relaxed.isNotEmpty) return relaxed;
    }

    return const [];
  }

  /// Downloads poster/backdrop for [candidate], persists metadata to Drift,
  /// optionally exports `.nfo` + `poster.jpg` + `fanart.jpg`, and refreshes
  /// the cover cache.
  Future<void> applyCandidate(
    MediaItemWithProgress entry,
    VideoScrapeCandidate candidate,
  ) async {
    final settings = _currentSettings();
    final scraper = ref.read(videoScraperServiceProvider);
    final coverStorage = ref.read(coverStorageProvider);
    final repo = ref.read(mediaLibraryRepositoryProvider);

    Uint8List? posterBytes;
    if (candidate.posterUrl != null && candidate.posterUrl!.isNotEmpty) {
      posterBytes = await scraper.downloadImage(
        candidate.posterUrl!,
        settings: settings,
      );
    }

    Uint8List? backdropBytes;
    if (candidate.backdropUrl != null && candidate.backdropUrl!.isNotEmpty) {
      backdropBytes = await scraper.downloadImage(
        candidate.backdropUrl!,
        settings: settings,
      );
    }

    String? posterCacheKey;
    if (posterBytes != null && posterBytes.isNotEmpty) {
      posterCacheKey = 'video_poster_${entry.item.uuid}.jpg';
      await coverStorage.writeCoverBytes(posterCacheKey, posterBytes);
    }

    if (backdropBytes != null && backdropBytes.isNotEmpty) {
      await coverStorage.writeCoverBytes(
        videoBackdropCacheKey(entry.item.uuid),
        backdropBytes,
      );
    }

    await repo.updateItemMetadata(
      mediaItemUuid: entry.item.uuid,
      title: candidate.title,
      originalTitle: candidate.originalTitle,
      year: candidate.year,
      rating: candidate.rating,
      summary: candidate.summary,
      coverCacheKey: posterCacheKey,
    );

    if (entry.item.subType == MediaSubType.videoCollection &&
        candidate.mediaKind != 'movie') {
      await _scrapeCollectionEpisodes(
        entry: entry,
        series: candidate,
        settings: settings,
      );
      ref.invalidate(itemChaptersProvider(entry.item.uuid));
    }

    if (settings.exportNfoAndPoster) {
      try {
        await scraper.exportNfoAndPoster(
          sourceRootPath: entry.sourceRootPath,
          relativePath: entry.item.relativePath,
          isCollection: entry.item.subType == MediaSubType.videoCollection,
          metadata: candidate,
          posterBytes: posterBytes,
          backdropBytes: backdropBytes,
        );
      } catch (_) {
        // Sidecar export failure should not roll back successful DB caching.
      }
    }

    ref.read(coverCacheVersionProvider.notifier).bump();
  }

  Future<void> _scrapeCollectionEpisodes({
    required MediaItemWithProgress entry,
    required VideoScrapeCandidate series,
    required VideoScraperSettings settings,
  }) async {
    final repo = ref.read(mediaLibraryRepositoryProvider);
    final scraper = ref.read(videoScraperServiceProvider);
    final coverStorage = ref.read(coverStorageProvider);

    final chapters = await repo.getChaptersForItem(entry.item.uuid);
    if (chapters.isEmpty) return;

    final seriesTitleSeasonHint =
        cleanVideoTitleForScrape(entry.item.title).seasonHint;

    final resolvedSlots = resolveSeriesEpisodes(
      seriesRootRelPath: entry.item.relativePath,
      chapters: [
        for (final ch in chapters)
          (relativePath: ch.relativePath, title: ch.title),
      ],
      seriesTitleSeasonHint: seriesTitleSeasonHint,
    );

    final distinctRegularSeasons = {
      for (final slot in resolvedSlots)
        if (slot.season != null && slot.season! > 0) slot.season!,
    };
    final seasonsNeeded = <int>{
      for (final slot in resolvedSlots)
        if (slot.season != null) slot.season!,
    };

    // Fetch episode metadata per unique season (Bangumi subjects represent a
    // single season only, so fetch once for Season 1 / single-season series).
    final episodeIndex = <(int, int), VideoEpisodeMetadata>{};
    final seasonsToQuery = series.provider == 'bangumi'
        ? <int>{1}
        : seasonsNeeded;

    for (final sNum in seasonsToQuery) {
      try {
        final eps = await scraper.fetchEpisodes(
          series: series,
          seasonNumber: sNum,
          settings: settings,
        );
        for (final ep in eps) {
          episodeIndex[(ep.seasonNumber, ep.episodeNumber)] = ep;
        }
      } catch (_) {}
    }

    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final slot = resolvedSlots[i];
      final customName = (ch.seasonName != null && ch.seasonName!.trim().isNotEmpty)
          ? ch.seasonName!.trim()
          : slot.seasonName;
      final isNamedGroup = customName != null && customName.isNotEmpty;
      final sNum = isNamedGroup ? null : slot.season;
      final lookupEp = slot.episode;
      final hadOldStill = ch.coverCacheKey?.startsWith('ep_still_') ?? false;
      final fileStem = p.basenameWithoutExtension(ch.relativePath);

      // Bangumi subjects are single-season: never stamp Season 1 episodes onto
      // Season 2+ of a multi-season show! Also never stamp mainline episodes
      // onto named theatrical movie / spin-off groups.
      final bangumiOutOfSeason = series.provider == 'bangumi' &&
          distinctRegularSeasons.length > 1 &&
          sNum != 1;
      final lookupSeason = series.provider == 'bangumi' ? 1 : (sNum ?? 1);
      final meta = (isNamedGroup || sNum == null || bangumiOutOfSeason)
          ? null
          : episodeIndex[(lookupSeason, lookupEp)];

      if (meta == null) {
        // Reset stale scraped title/summary/still so re-matching a series never
        // leaves behind wrong episode info from a previous bad match.
        await repo.updateChapterMetadata(
          chapterUuid: ch.uuid,
          title: fileStem.isNotEmpty ? fileStem : ch.title,
          seasonNumber: sNum,
          episodeNumber: lookupEp,
          seasonName: customName,
          clearSeasonNumber: isNamedGroup,
          clearSeasonName: !isNamedGroup,
          clearSummary: true,
          clearCover: hadOldStill,
        );
        continue;
      }

      String? stillKey;
      if (meta.stillUrl != null && meta.stillUrl!.isNotEmpty) {
        final bytes = await scraper.downloadImage(
          meta.stillUrl!,
          settings: settings,
        );
        if (bytes != null && bytes.isNotEmpty) {
          stillKey = 'ep_still_${ch.uuid}.jpg';
          await coverStorage.writeCoverBytes(stillKey, bytes);
        }
      }

      await repo.updateChapterMetadata(
        chapterUuid: ch.uuid,
        title: meta.title,
        summary: meta.summary,
        seasonNumber: sNum,
        episodeNumber: meta.episodeNumber,
        clearSeasonName: true,
        coverCacheKey: stillKey,
        clearSummary: meta.summary == null || meta.summary!.trim().isEmpty,
        clearCover: stillKey == null && hadOldStill,
      );
    }
  }

  /// Fetches official episode list for a chosen [series] & [seasonNumber] so
  /// the user can manually pick/apply a single episode or an entire season.
  Future<List<VideoEpisodeMetadata>> fetchSeasonEpisodesForDialog({
    required VideoScrapeCandidate series,
    required int seasonNumber,
  }) {
    return ref.read(videoScraperServiceProvider).fetchEpisodes(
          series: series,
          seasonNumber: seasonNumber,
          settings: _currentSettings(),
        );
  }

  /// Manually updates a single chapter's metadata (season / custom season name,
  /// episode number, title, summary) and optionally moves sibling chapters in
  /// the same folder to the same season group.
  Future<void> updateEpisodeManual({
    required String mediaItemUuid,
    required String chapterUuid,
    required String title,
    String? summary,
    int? seasonNumber,
    String? seasonName,
    int? episodeNumber,
    List<String> extraChapterUuidsForSeason = const [],
  }) async {
    final repo = ref.read(mediaLibraryRepositoryProvider);
    final cleanSummary = summary?.trim();
    final cleanSeasonName = seasonName?.trim();
    final useCustomSeason =
        cleanSeasonName != null && cleanSeasonName.isNotEmpty;

    await repo.updateChapterMetadata(
      chapterUuid: chapterUuid,
      title: title.trim(),
      summary: cleanSummary,
      seasonNumber: useCustomSeason ? null : seasonNumber,
      seasonName: useCustomSeason ? cleanSeasonName : null,
      episodeNumber: episodeNumber,
      clearSummary: cleanSummary == null || cleanSummary.isEmpty,
      clearSeasonNumber: useCustomSeason,
      clearSeasonName: !useCustomSeason,
    );

    for (final siblingUuid in extraChapterUuidsForSeason) {
      if (siblingUuid == chapterUuid) continue;
      await repo.updateChapterMetadata(
        chapterUuid: siblingUuid,
        seasonNumber: useCustomSeason ? null : seasonNumber,
        seasonName: useCustomSeason ? cleanSeasonName : null,
        clearSeasonNumber: useCustomSeason,
        clearSeasonName: !useCustomSeason,
      );
    }

    ref.invalidate(itemChaptersProvider(mediaItemUuid));
  }

  /// Persists a user-picked local thumbnail image for an episode chapter.
  Future<String> updateEpisodeCustomCover({
    required String mediaItemUuid,
    required String chapterUuid,
    required Uint8List imageBytes,
  }) async {
    final coverStorage = ref.read(coverStorageProvider);
    final key = 'ep_custom_$chapterUuid.jpg';
    await coverStorage.writeCoverBytes(key, imageBytes);
    await ref.read(mediaLibraryRepositoryProvider).updateChapterMetadata(
          chapterUuid: chapterUuid,
          coverCacheKey: key,
        );
    ref.invalidate(itemChaptersProvider(mediaItemUuid));
    ref.read(coverCacheVersionProvider.notifier).bump();
    return key;
  }

  /// Applies a chosen remote [VideoEpisodeMetadata] (including downloading its
  /// still image with fallback to series backdrop/poster or local video frame
  /// extraction so episodes never end up with blank thumbnails) to [chapter].
  Future<void> applySingleEpisodeMetadata({
    required String mediaItemUuid,
    required MediaChapter chapter,
    required VideoEpisodeMetadata meta,
    int? overrideSeasonNumber,
    String? overrideSeasonName,
    String? fallbackImageUrl,
    String? secondaryFallbackImageUrl,
    String? sourceRootPath,
  }) async {
    final settings = _currentSettings();
    final scraper = ref.read(videoScraperServiceProvider);
    final coverStorage = ref.read(coverStorageProvider);
    final existingKey = chapter.coverCacheKey;
    final hadOldStill = existingKey?.startsWith('ep_still_') ?? false;

    final imageUrls = <String>[
      if (meta.stillUrl != null && meta.stillUrl!.trim().isNotEmpty)
        meta.stillUrl!.trim(),
      if (fallbackImageUrl != null && fallbackImageUrl.trim().isNotEmpty)
        fallbackImageUrl.trim(),
      if (secondaryFallbackImageUrl != null &&
          secondaryFallbackImageUrl.trim().isNotEmpty)
        secondaryFallbackImageUrl.trim(),
    ];

    String? resolvedCoverKey;
    for (final url in imageUrls) {
      final bytes = await scraper.downloadImage(url, settings: settings);
      if (bytes != null && bytes.isNotEmpty) {
        resolvedCoverKey = 'ep_still_${chapter.uuid}.jpg';
        await coverStorage.writeCoverBytes(resolvedCoverKey, bytes);
        break;
      }
    }

    // If online artwork is unavailable or failed to download, preserve any
    // existing valid local thumbnail or extract a fresh local video frame so
    // the episode card never becomes blank.
    if (resolvedCoverKey == null) {
      final hasReusableLocalCover = existingKey != null &&
          !hadOldStill &&
          await coverStorage.hasCover(existingKey);
      if (!hasReusableLocalCover &&
          sourceRootPath != null &&
          sourceRootPath.trim().isNotEmpty) {
        try {
          final nativePath = ref
              .read(mediaFileSourceProvider)
              .resolveNativePath(sourceRootPath, chapter.relativePath);
          final thumb = await ref
              .read(videoThumbnailExtractorProvider)
              .extractVideoThumbnail(
                nativePath,
                maxWidth: 360,
                maxHeight: 240,
              );
          if (thumb != null && thumb.isNotEmpty) {
            resolvedCoverKey = 'ep_${chapter.uuid}.jpg';
            await coverStorage.writeCoverBytes(resolvedCoverKey, thumb);
          }
        } catch (_) {}
      }
    }

    final cleanSeasonName = overrideSeasonName?.trim();
    final useCustomSeason =
        cleanSeasonName != null && cleanSeasonName.isNotEmpty;

    await ref.read(mediaLibraryRepositoryProvider).updateChapterMetadata(
          chapterUuid: chapter.uuid,
          title: meta.title,
          summary: meta.summary,
          seasonNumber:
              useCustomSeason ? null : (overrideSeasonNumber ?? meta.seasonNumber),
          seasonName: useCustomSeason ? cleanSeasonName : null,
          episodeNumber: meta.episodeNumber,
          coverCacheKey: resolvedCoverKey,
          clearSummary: meta.summary == null || meta.summary!.trim().isEmpty,
          clearCover: resolvedCoverKey == null && hadOldStill,
          clearSeasonNumber: useCustomSeason,
          clearSeasonName: !useCustomSeason,
        );
    ref.invalidate(itemChaptersProvider(mediaItemUuid));
    ref.read(coverCacheVersionProvider.notifier).bump();
  }

  /// Applies a fetched season episode list to a list of local chapters in
  /// order (matching by episode number first, then positional fallback).
  Future<int> applySeasonEpisodesBatch({
    required String mediaItemUuid,
    required List<MediaChapter> targetChapters,
    required List<VideoEpisodeMetadata> remoteEpisodes,
    int? targetSeasonNumber,
    String? targetSeasonName,
    String? fallbackImageUrl,
    String? secondaryFallbackImageUrl,
    String? sourceRootPath,
  }) async {
    if (targetChapters.isEmpty || remoteEpisodes.isEmpty) return 0;
    final byEpNum = {
      for (final ep in remoteEpisodes) ep.episodeNumber: ep,
    };
    var updated = 0;
    for (var i = 0; i < targetChapters.length; i++) {
      final ch = targetChapters[i];
      final meta = (ch.episodeNumber != null ? byEpNum[ch.episodeNumber!] : null) ??
          (i < remoteEpisodes.length ? remoteEpisodes[i] : null);
      if (meta == null) continue;
      await applySingleEpisodeMetadata(
        mediaItemUuid: mediaItemUuid,
        chapter: ch,
        meta: meta,
        overrideSeasonNumber: targetSeasonNumber,
        overrideSeasonName: targetSeasonName,
        fallbackImageUrl: fallbackImageUrl,
        secondaryFallbackImageUrl: secondaryFallbackImageUrl,
        sourceRootPath: sourceRootPath,
      );
      updated++;
    }
    return updated;
  }

  /// Automatically searches and applies the best match for a single video.
  Future<bool> scrapeSingleAuto(MediaItemWithProgress entry) async {
    final candidates = await searchCandidates(entry);
    if (candidates.isEmpty) return false;
    await applyCandidate(entry, candidates.first);
    return true;
  }

  /// Batch-scrapes a list of video entries with live progress reporting.
  Future<VideoScrapeBatchSummary?> scrapeBatch(
    List<MediaItemWithProgress> entries, {
    bool onlyUnscraped = true,
  }) async {
    if (state.isScraping) return null;

    final targets = onlyUnscraped
        ? entries
            .where(
              (e) =>
                  e.item.summary == null ||
                  e.item.summary!.trim().isEmpty ||
                  e.item.rating == null,
            )
            .toList()
        : List<MediaItemWithProgress>.from(entries);

    if (targets.isEmpty) {
      return const VideoScrapeBatchSummary(total: 0, succeeded: 0, failed: 0);
    }

    _cancelRequested = false;
    state = VideoScrapeProgressState(
      isScraping: true,
      currentTitle: targets.first.item.title,
      processed: 0,
      total: targets.length,
      succeeded: 0,
      failed: 0,
    );

    var succeeded = 0;
    var failed = 0;
    var processed = 0;
    String? lastError;

    try {
      for (var i = 0; i < targets.length; i++) {
        if (_cancelRequested) break;
        final entry = targets[i];
        state = state.copyWith(
          currentTitle: entry.item.title,
          processed: i,
          succeeded: succeeded,
          failed: failed,
        );
        try {
          final ok = await scrapeSingleAuto(entry);
          if (ok) {
            succeeded++;
          } else {
            failed++;
          }
        } catch (e) {
          failed++;
          lastError = e.toString();
        }
        processed = i + 1;
        // Polite delay between remote API calls.
        if (i + 1 < targets.length && !_cancelRequested) {
          await Future<void>.delayed(const Duration(milliseconds: 220));
        }
      }
    } finally {
      final wasCancelled = _cancelRequested;
      _cancelRequested = false;
      state = VideoScrapeProgressState(
        isScraping: false,
        currentTitle: '',
        processed: processed,
        total: targets.length,
        succeeded: succeeded,
        failed: failed,
        lastError: wasCancelled ? null : lastError,
      );
    }

    return VideoScrapeBatchSummary(
      total: processed,
      succeeded: succeeded,
      failed: failed,
      cancelled: processed < targets.length,
    );
  }
}

final videoScraperControllerProvider =
    NotifierProvider<VideoScraperController, VideoScrapeProgressState>(
  VideoScraperController.new,
);
