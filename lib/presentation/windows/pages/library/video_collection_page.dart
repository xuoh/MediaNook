import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/library/episode_check.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/library/continue_history.dart';
import '../../../../application/library/home_dashboard_provider.dart';
import '../../../../application/library/video_scraper_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/episode_number_parser.dart';
import '../../../../core/utils/video_title_cleaner.dart';
import '../../../../domain/entities/media_chapter.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/reading_progress.dart';
import '../../../../domain/entities/video_player_entities.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/episode_check_dialog.dart';
import '../../widgets/video_episode_edit_dialog.dart';
import '../../widgets/video_grouping_dialog.dart';
import '../../widgets/video_scrape_dialog.dart';
import '../video_player/video_player_page.dart';

enum _EpisodeViewMode { cards, compact }

class _DisplayEpisode {
  const _DisplayEpisode({
    required this.chapter,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.isSpecial,
    this.seasonName,
  });

  final MediaChapter chapter;
  final int? seasonNumber;
  final int episodeNumber;
  final bool isSpecial;
  final String? seasonName;

  String get codeBadge {
    if (seasonName != null && seasonName!.trim().isNotEmpty) {
      if (seasonName == '剧场版') {
        return 'MOVIE';
      }
      return 'E${episodeNumber.toString().padLeft(2, '0')}';
    }
    if (seasonNumber == 0 || isSpecial) {
      return 'SP${episodeNumber.toString().padLeft(2, '0')}';
    }
    if (seasonNumber != null && seasonNumber! > 0) {
      return 'S${seasonNumber!.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}';
    }
    return 'E${episodeNumber.toString().padLeft(2, '0')}';
  }

  String get shortNumber => episodeNumber.toString().padLeft(2, '0');
}

class _SeasonGroup {
  const _SeasonGroup({
    required this.key,
    required this.label,
    required this.sortOrder,
    required this.episodes,
  });

  final String key;
  final String label;
  final int sortOrder;
  final List<_DisplayEpisode> episodes;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '-';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String _formatResumeClock(Duration d) {
  final secs = d.inSeconds.clamp(0, 86400 * 10);
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = secs % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Unified Full-Viewport Immersive Cinema Detail Page shared by ALL videos:
/// - Standalone movies
/// - Multi-season TV / Anime series
///
/// Features a full-bleed backdrop/blurred-poster canvas, grand poster + metadata
/// hero, season filter pills, dual-mode frosted episode layout (16:9 widescreen
/// story cards & compact episode matrix), media details card, and library shelf.
class VideoCollectionPage extends ConsumerStatefulWidget {
  const VideoCollectionPage({
    super.key,
    required this.entry,
  });

  final MediaItemWithProgress entry;

  /// Uses the same season ordering and legacy filename rules as the player.
  static String? episodeLabel(
    MediaItemWithProgress entry,
    List<MediaChapter> chapters,
    AppLocalizations l, {
    required bool next,
  }) {
    final saved = entry.progress;
    if (saved == null || chapters.isEmpty) return null;
    final playlist = [
      for (final group in _VideoCollectionPageState._buildSeasonGroups(
        entry.item,
        chapters,
        l,
      ))
        for (final episode in group.episodes) (group.label, episode),
    ];
    final byId = playlist.indexWhere(
      (e) => e.$2.chapter.uuid == saved.chapterUuid,
    );
    final index = (byId < 0 ? saved.pageIndex : byId) + (next ? 1 : 0);
    if (index < 0 || index >= playlist.length) return null;
    final (label, episode) = playlist[index];
    return '$label · ${l.continueEpisode(episode.episodeNumber)}';
  }

  static Future<void> resume(
    BuildContext context,
    WidgetRef ref,
    MediaItemWithProgress entry,
  ) async {
    final episodes = entry.item.subType == MediaSubType.videoCollection
        ? await ref.read(itemChaptersProvider(entry.item.uuid).future)
        : const <MediaChapter>[];
    if (!context.mounted) return;
    final groups = _VideoCollectionPageState._buildSeasonGroups(
      entry.item,
      episodes,
      AppLocalizations.of(context),
    );
    await _VideoCollectionPageState._playVideo(
      context: context,
      ref: ref,
      liveEntry: entry,
      orderedEpisodes: [for (final group in groups) ...group.episodes],
    );
  }

  @override
  ConsumerState<VideoCollectionPage> createState() =>
      _VideoCollectionPageState();
}

class _VideoCollectionPageState extends ConsumerState<VideoCollectionPage> {
  static const String _allSeasonsKey = '__all__';
  String? _selectedSeasonKey;
  MediaItemWithProgress? _seriesSelection;

  void _switchWork(MediaItemWithProgress work) {
    setState(() {
      _seriesSelection = work;
      _selectedSeasonKey = null;
    });
  }
  _EpisodeViewMode _episodeViewMode = _EpisodeViewMode.cards;

  static Future<void> _playExternalPath(
    BuildContext context,
    WidgetRef ref,
    String sourceRoot,
    String relativePath,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref
          .read(videoPlaybackActionsProvider)
          .playVideo(sourceRoot, relativePath);
    } catch (e) {
      if (!context.mounted) return;
      showModernToast(
        context,
        title: l10n.playExternal,
        message: l10n.errorOpenExternalPlayer('$e'),
        severity: ModernToastSeverity.error,
      );
    }
  }

  static Future<void> _playVideo({
    required BuildContext context,
    required WidgetRef ref,
    required MediaItemWithProgress liveEntry,
    required List<_DisplayEpisode> orderedEpisodes,
    String? targetRelativePath,
    bool forceExternal = false,
  }) async {
    final playerSettings =
        ref.read(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    final isCollection = liveEntry.item.subType == MediaSubType.videoCollection &&
        orderedEpisodes.isNotEmpty;
    // Carry a single file's chapter ID so a rescan can promote the work
    // to a collection even while this player still has a one-item playlist.
    final singleChapter = isCollection
        ? null
        : (await ref.read(itemChaptersProvider(liveEntry.item.uuid).future))
            .where((ch) => ch.relativePath == liveEntry.item.relativePath)
            .firstOrNull;
    if (!context.mounted) return;

    final playlist = isCollection
        ? [
            for (final ep in orderedEpisodes)
              VideoPlaylistItem(
                title: ep.chapter.title,
                relativePath: ep.chapter.relativePath,
                chapterUuid: ep.chapter.uuid,
                badge: ep.codeBadge,
                season: ep.isSpecial ? 0 : ep.seasonNumber,
                seasonName: ep.seasonName,
                episode: ep.episodeNumber,
                stillKey: ep.chapter.coverCacheKey,
              ),
          ]
        : [
            VideoPlaylistItem(
              title: liveEntry.item.title,
              relativePath: liveEntry.item.relativePath,
              chapterUuid: singleChapter?.uuid,
            ),
          ];

    if (playlist.isEmpty) return;

    final progressRepo = ref.read(readingProgressRepositoryProvider);
    final savedProgress = playerSettings.rememberPlaybackProgress
        ? await progressRepo.getProgress(liveEntry.item.uuid)
        : null;

    var startIndex = 0;
    if (targetRelativePath != null) {
      final idx =
          playlist.indexWhere((p) => p.relativePath == targetRelativePath);
      if (idx >= 0) startIndex = idx;
    } else if (savedProgress != null) {
      final byId = playlist.indexWhere((p) => p.chapterUuid == savedProgress.chapterUuid);
      final savedIdx = byId < 0 ? savedProgress.pageIndex : byId;
      if (savedIdx >= 0 && savedIdx < playlist.length) {
        final finished = PlaybackClock.fromLocator(savedProgress.locatorJson).finished;
        startIndex = finished && savedIdx + 1 < playlist.length ? savedIdx + 1 : savedIdx;
      }
    }

    if (forceExternal || !playerSettings.useBuiltInPlayer) {
      if (!context.mounted) return;
      await _playExternalPath(
        context,
        ref,
        liveEntry.sourceRootPath,
        playlist[startIndex].relativePath,
      );
      return;
    }

    ReadingProgress? chapterProgress;
    final startChapterUuid = playlist[startIndex].chapterUuid;
    if (playerSettings.rememberPlaybackProgress &&
        startChapterUuid != null &&
        startChapterUuid.isNotEmpty) {
      chapterProgress = await progressRepo.getChapterProgress(
        liveEntry.item.uuid,
        startChapterUuid,
      );
    }
    final resumePos = VideoPlayerPage.resolveEpisodeResume(
      workProgress: savedProgress,
      chapterProgress: chapterProgress,
      chapterUuid: startChapterUuid,
    );

    if (!context.mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => VideoPlayerPage(
          entry: liveEntry,
          playlist: playlist,
          initialIndex: startIndex,
          initialPosition: resumePos,
        ),
      ),
    );
  }

  /// Builds ordered Season groups using persisted custom `seasonName` first,
  /// then `resolveSeriesEpisodes` while self-healing legacy rows where:
  /// - `完结篇` was previously tagged `season = 0` (OVA), or
  /// - theatrical movies / distinct spin-off subfolders were previously lumped
  ///   into Season 1 / Season 2 before named groups existed.
  static List<_SeasonGroup> _buildSeasonGroups(
    MediaItem item,
    List<MediaChapter> chapters,
    AppLocalizations l10n,
  ) {
    if (chapters.isEmpty) return const [];

    final seriesHint = cleanVideoTitleForScrape(item.title).seasonHint;
    final resolved = resolveSeriesEpisodes(
      seriesRootRelPath: item.relativePath,
      chapters: [
        for (final ch in chapters)
          (relativePath: ch.relativePath, title: ch.title),
      ],
      seriesTitleSeasonHint: seriesHint,
    );

    final map = <String, ({String label, int order, List<_DisplayEpisode> eps})>{};
    var customOrderCursor = 500;

    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final slot = resolved[i];

      final persistedSeasonName =
          (ch.seasonName != null && ch.seasonName!.trim().isNotEmpty)
              ? ch.seasonName!.trim()
              : null;

      // Trust persisted DB season/episode UNLESS:
      // 1. DB stored `0` (OVA) for a non-special `完结篇` / `最终季` / movie file; OR
      // 2. An unedited legacy row has no custom seasonName yet, while the upgraded
      //    resolver detects a dedicated theatrical movie / spin-off folder group.
      final staleFalseSpecial = item.videoSeriesRole == null &&
          persistedSeasonName == null && ch.seasonNumber == 0 && !slot.isSpecial;
      final isUneditedLegacy = persistedSeasonName == null &&
          ch.summary == null &&
          !(ch.coverCacheKey?.startsWith('ep_still_') ?? false) &&
          !(ch.coverCacheKey?.startsWith('ep_custom_') ?? false);
      final staleMisgroupedNamed = item.videoSeriesRole == null && isUneditedLegacy &&
          slot.seasonName != null &&
          slot.seasonName!.trim().isNotEmpty;

      final String? effectiveSeasonName = persistedSeasonName ??
          ((staleFalseSpecial || staleMisgroupedNamed || ch.seasonNumber == null)
              ? slot.seasonName
              : null);

      final int? sNum = effectiveSeasonName != null
          ? null
          : (staleFalseSpecial
              ? slot.season
              : (ch.seasonNumber ?? slot.season));
      final int epNum = (staleFalseSpecial || staleMisgroupedNamed)
          ? slot.episode
          : (ch.episodeNumber ?? slot.episode);

      final displayEp = _DisplayEpisode(
        chapter: ch,
        seasonNumber: sNum,
        episodeNumber: epNum,
        isSpecial: effectiveSeasonName == null && sNum == 0,
        seasonName: effectiveSeasonName,
      );

      final String key;
      final String label;
      final int order;
      if (effectiveSeasonName != null && effectiveSeasonName.isNotEmpty) {
        key = 'custom:$effectiveSeasonName';
        label = effectiveSeasonName == '剧场版'
            ? l10n.videoMovieTab
            : effectiveSeasonName;
        order = map[key]?.order ?? (customOrderCursor++);
      } else if (sNum == 0) {
        key = 's:0';
        label = l10n.videoSpecialsTab;
        order = 9999;
      } else if (sNum != null && sNum > 0) {
        key = 's:$sNum';
        label = l10n.videoSeasonTab(sNum);
        order = sNum;
      } else {
        key = 's:1';
        label = l10n.videoSeasonTab(1);
        order = 1;
      }

      map
          .putIfAbsent(
            key,
            () => (label: label, order: order, eps: <_DisplayEpisode>[]),
          )
          .eps
          .add(displayEp);
    }

    final groups = [
      for (final e in map.entries)
        _SeasonGroup(
          key: e.key,
          label: e.value.label,
          sortOrder: e.value.order,
          episodes: e.value.eps,
        ),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return groups;
  }

  List<MediaItemWithProgress> _pickOtherVideos(
    List<MediaItemWithProgress>? all,
    String currentUuid,
    bool preferCollection,
  ) {
    if (all == null || all.isEmpty) return const [];
    final primary = <MediaItemWithProgress>[];
    final secondary = <MediaItemWithProgress>[];
    for (final v in all) {
      if (v.item.uuid == currentUuid) continue;
      final isCol = v.item.subType == MediaSubType.videoCollection;
      if (isCol == preferCollection) {
        primary.add(v);
      } else {
        secondary.add(v);
      }
    }
    return [...primary, ...secondary].take(12).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final liveVideos =
        ref.watch(allLibraryVideosProvider).asData?.value;
    final selected = _seriesSelection ?? widget.entry;
    final liveEntry = liveVideos
            ?.where((e) => e.item.uuid == selected.item.uuid)
            .firstOrNull ??
        selected;
    final item = liveEntry.item;
    final related =
        [
          for (final candidate in liveVideos ?? <MediaItemWithProgress>[])
            if (item.videoSeriesPath != null &&
                candidate.item.uuid != item.uuid &&
                candidate.item.sourceUuid == item.sourceUuid &&
                candidate.item.videoSeriesPath == item.videoSeriesPath)
              candidate,
        ]..sort((a, b) {
          final role = (a.item.videoSeriesRole?.index ?? 0).compareTo(
            b.item.videoSeriesRole?.index ?? 0,
          );
          return role != 0 ? role : a.item.title.compareTo(b.item.title);
        });
    final relatedIds = related.map((e) => e.item.uuid).toSet();
    final isCollection = item.subType == MediaSubType.videoCollection;
    final episodesAsync = isCollection
        ? ref.watch(itemChaptersProvider(item.uuid))
        : const AsyncData<List<MediaChapter>>([]);

    final posterBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;
    final backdropBytes = ref
        .watch(coverBytesProvider(videoBackdropCacheKey(item.uuid)))
        .asData
        ?.value;
    final hasBackdrop = backdropBytes != null && backdropBytes.isNotEmpty;
    final hasPoster = posterBytes != null && posterBytes.isNotEmpty;

    return ColoredBox(
      key: ValueKey(item.uuid),
      color: const Color(0xFF101522),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Full-window atmospheric backdrop extending seamlessly behind the top bar.
          if (hasBackdrop)
            Image.memory(
              backdropBytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            )
          else if (hasPoster)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 34, sigmaY: 34),
              child: Transform.scale(
                scale: 1.08,
                child: Image.memory(
                  posterBytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.42, 1.0],
                colors: [
                  Color(0xC8101624),
                  Color(0xEA111726),
                  Color(0xFB0E1320),
                ],
              ),
            ),
          ),
          Column(
            children: [
              CustomTitleBar(
                title: item.title,
                forceDark: true,
                backgroundColor: const Color(0x520B101C),
                leading: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: _CinemaTopIconButton(
                    icon: AppIcons.back,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                    child: _CinemaTopActionButton(
                      icon: AppIcons.list,
                      label: l10n.organizeSeries,
                      onPressed: () async {
                        final id = await showVideoGroupingDialog(
                          context, liveEntry, liveVideos ?? const [],
                        );
                        if (!mounted || id == null) return;
                        final result = await ref.read(mediaLibraryRepositoryProvider).getItemByUuid(id);
                        if (!mounted) return;
                        if (result == null) {
                          Navigator.of(this.context).pop();
                        } else {
                          _switchWork(result);
                        }
                      },
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                    child: _CinemaTopActionButton(
                      icon: AppIcons.cloudSync,
                      label: l10n.scrapeMatch,
                      onPressed: () => showVideoScrapeDialog(
                        context: context,
                        ref: ref,
                        entry: liveEntry,
                      ),
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                    child: _CinemaTopActionButton(
                      icon: AppIcons.folderOpen,
                      label: l10n.openFolder,
                      onPressed: () => ref
                          .read(videoPlaybackActionsProvider)
                          .openInExplorer(
                            liveEntry.sourceRootPath,
                            item.relativePath,
                          ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: episodesAsync.when(
                  loading: () => const Center(child: ProgressRing()),
                  error: (err, _) => Center(
                    child: Text(
                      l10n.errorLoadContent('$err'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  data: (episodes) => _buildUnifiedCinemaBody(
                    context: context,
                    liveEntry: liveEntry,
                    isCollection: isCollection,
                    chapters: episodes,
                    posterBytes: posterBytes,
                    related: related,
                    otherVideos: _pickOtherVideos(
                      liveVideos?.where((v) => !relatedIds.contains(v.item.uuid)).toList(),
                      item.uuid, isCollection,
                    ),
                    l10n: l10n,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editEpisode({
    required BuildContext context,
    required MediaItemWithProgress liveEntry,
    required _DisplayEpisode ep,
    required List<_DisplayEpisode> visibleSeasonEpisodes,
    required List<MediaChapter> allChapters,
    required List<String> existingCustomSeasons,
  }) async {
    await showVideoEpisodeEditDialog(
      context: context,
      seriesEntry: liveEntry,
      chapter: ep.chapter,
      initialSeason: ep.seasonNumber ?? 1,
      initialSeasonName: ep.seasonName,
      initialEpisode: ep.episodeNumber,
      sameSeasonChapters: [for (final e in visibleSeasonEpisodes) e.chapter],
      allSeriesChapters: allChapters,
      existingCustomSeasons: existingCustomSeasons,
    );
  }

  Widget _buildUnifiedCinemaBody({
    required BuildContext context,
    required MediaItemWithProgress liveEntry,
    required bool isCollection,
    required List<MediaChapter> chapters,
    required dynamic posterBytes,
    required List<MediaItemWithProgress> otherVideos,
    required List<MediaItemWithProgress> related,
    required AppLocalizations l10n,
  }) {
    final theme = FluentTheme.of(context);
    final item = liveEntry.item;

    final seasonGroups = isCollection
        ? _buildSeasonGroups(item, chapters, l10n)
        : const <_SeasonGroup>[];
    final existingCustomSeasons = <String>[
      for (final g in seasonGroups)
        if (g.key.startsWith('custom:')) g.key.substring('custom:'.length),
    ];
    final regularSeasonCount =
        seasonGroups.where((g) => g.key != 's:0').length;
    final hasMultipleSeasons = seasonGroups.length >= 2;

    String activeSeasonKey = _allSeasonsKey;
    if (hasMultipleSeasons) {
      final validKeys = {
        _allSeasonsKey,
        for (final g in seasonGroups) g.key,
      };
      if (_selectedSeasonKey != null && validKeys.contains(_selectedSeasonKey)) {
        activeSeasonKey = _selectedSeasonKey!;
      } else {
        activeSeasonKey = seasonGroups.first.key;
      }
    }

    final allDisplayEpisodes = [
      for (final g in seasonGroups) ...g.episodes,
    ];
    final visibleEpisodes = !isCollection
        ? const <_DisplayEpisode>[]
        : (!hasMultipleSeasons || activeSeasonKey == _allSeasonsKey
            ? allDisplayEpisodes
            : seasonGroups
                .firstWhere(
                  (g) => g.key == activeSeasonKey,
                  orElse: () => seasonGroups.first,
                )
                .episodes);

    final primaryPlayPath = !isCollection
        ? item.relativePath
        : (visibleEpisodes.isNotEmpty
            ? visibleEpisodes.first.chapter.relativePath
            : (chapters.isNotEmpty ? chapters.first.relativePath : null));

    final sampleTagSource = !isCollection || chapters.isEmpty
        ? item.relativePath
        : chapters.first.relativePath;
    final mediaTags = extractVideoMediaTags(sampleTagSource);
    final sizeText = _formatBytes(item.fileSize);
    final synopsis = (item.summary != null && item.summary!.trim().isNotEmpty)
        ? item.summary!.trim()
        : l10n.noSynopsisYetClickScrapeMatch;

    final playerSettings =
        ref.watch(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    String? resumeLabel;
    if (playerSettings.rememberPlaybackProgress && liveEntry.progress != null) {
      if (isCollection) {
        final savedChapterId = liveEntry.progress!.chapterUuid;
        final matchedEp = savedChapterId == null
            ? null
            : allDisplayEpisodes
                .where((e) => e.chapter.uuid == savedChapterId)
                .firstOrNull;
        final resumePos = matchedEp == null
            ? null
            : VideoPlayerPage.extractResumePosition(
                liveEntry.progress,
                chapterUuid: matchedEp.chapter.uuid,
              );
        final nextIndex = matchedEp == null ? -1 : allDisplayEpisodes.indexOf(matchedEp) + 1;
        if (nextIndex > 0 && nextIndex < allDisplayEpisodes.length &&
            PlaybackClock.fromLocator(liveEntry.progress!.locatorJson).finished) {
          resumeLabel = '${l10n.continueNext} · ${allDisplayEpisodes[nextIndex].codeBadge}';
        } else if (matchedEp != null && resumePos != null) {
          resumeLabel = l10n.videoResumeWithBadge(
            matchedEp.codeBadge,
            _formatResumeClock(resumePos),
          );
        }
      } else {
        final resumePos =
            VideoPlayerPage.extractResumePosition(liveEntry.progress);
        if (resumePos != null) {
          resumeLabel = l10n.videoResumeWithTime(_formatResumeClock(resumePos));
        }
      }
    }

    return LayoutBuilder(
          builder: (context, viewport) {
            final maxContentWidth = 1220.0;
            final horizontalPad = viewport.maxWidth > maxContentWidth + 72
                ? (viewport.maxWidth - maxContentWidth) / 2
                : 36.0;
            final contentWidth = viewport.maxWidth - horizontalPad * 2;
            final cardColumns = contentWidth >= 820 ? 2 : 1;

            return CustomScrollView(
              slivers: [
                // ---- Top Grand Cinema Hero ----
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    30,
                    horizontalPad,
                    24,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _CinemaHeroSection(
                      item: item,
                      isCollection: isCollection,
                      regularSeasonCount: regularSeasonCount,
                      totalEpisodes: chapters.length,
                      sizeText: sizeText,
                      mediaTags: mediaTags,
                      synopsis: synopsis,
                      posterBytes: posterBytes,
                      contentWidth: contentWidth,
                      resumeLabel: resumeLabel,
                      onPlayPrimary: primaryPlayPath == null
                          ? null
                          : () => _playVideo(
                                ref: ref,
                                context: context,
                                liveEntry: liveEntry,
                                orderedEpisodes: allDisplayEpisodes,
                              ),
                      onPlayExternal: primaryPlayPath == null ||
                              !playerSettings.useBuiltInPlayer
                          ? null
                          : () => _playVideo(
                                ref: ref,
                                context: context,
                                liveEntry: liveEntry,
                                orderedEpisodes: allDisplayEpisodes,
                                forceExternal: true,
                              ),
                      onScrape: () => showVideoScrapeDialog(
                        context: context,
                        ref: ref,
                        entry: liveEntry,
                      ),
                      onOpenFolder: () => ref
                          .read(videoPlaybackActionsProvider)
                          .openInExplorer(
                            liveEntry.sourceRootPath,
                            item.relativePath,
                          ),
                    ),
                  ),
                ),

            if (isCollection && item.videoSeriesRole != VideoSeriesRole.movie)
              SliverToBoxAdapter(
                child: Consumer(
                  builder: (context, ref, _) {
                    final reviewed =
                        ref.watch(episodeReviewProvider).asData?.value ??
                        const {};
                    final count = ref
                        .watch(episodeIssuesProvider(chapters))
                        .where(
                          (issue) =>
                              !reviewed.containsKey(issue.key(item.uuid)),
                        )
                        .length;
                    if (count == 0) return const SizedBox.shrink();
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        0,
                        horizontalPad,
                        12,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ModernPillButton(
                          icon: AppIcons.warning,
                          label: l10n.checkCount(count),
                          onPressed: () =>
                              showEpisodeCheck(context, id: item.uuid),
                        ),
                      ),
                    );
                  },
                ),
              ),
                if (related.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.videoRelatedWorks, style: const TextStyle(
                            color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600,
                          )),
                          const SizedBox(height: 12),
                          DesktopHorizontalScrollView.builder(
                            key: const Key('video_related_works'),
                            height: 242, darkSurface: true, minStep: 280,
                            itemCount: related.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 16),
                            itemBuilder: (context, i) {
                              final target = related[i];
                              return _CinemaMiniPosterCard(
                                entry: target,
                                roleLabel: switch (target.item.videoSeriesRole) {
                                  VideoSeriesRole.movie => l10n.videoMovieWork,
                                  VideoSeriesRole.spinoff => l10n.videoSpinoffWork,
                                  _ => l10n.videoMainWork,
                                },
                                onTap: () => _switchWork(target),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                // ---- Multi-Episode Season Bar & Episode List ----
                if (isCollection && chapters.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      4,
                      horizontalPad,
                      14,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _EpisodeSectionHeader(
                        l10n: l10n,
                        seasonGroups: seasonGroups,
                        totalEpisodes: chapters.length,
                        visibleCount: visibleEpisodes.length,
                        hasMultipleSeasons: hasMultipleSeasons,
                        activeSeasonKey: activeSeasonKey,
                        allSeasonsKey: _allSeasonsKey,
                        viewMode: _episodeViewMode,
                        onSelectSeason: (key) =>
                            setState(() => _selectedSeasonKey = key),
                        onChangeViewMode: (mode) =>
                            setState(() => _episodeViewMode = mode),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      0,
                      horizontalPad,
                      28,
                    ),
                    sliver: _episodeViewMode == _EpisodeViewMode.cards
                        ? SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cardColumns,
                              mainAxisExtent: 118,
                              crossAxisSpacing: 14,
                              mainAxisSpacing: 12,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final ep = visibleEpisodes[index];
                                return _CinemaEpisodeStoryCard(
                                  episode: ep,
                                  onPlay: () => _playVideo(
                                    ref: ref,
                                    context: context,
                                    liveEntry: liveEntry,
                                    orderedEpisodes: allDisplayEpisodes,
                                    targetRelativePath: ep.chapter.relativePath,
                                  ),
                                  onEdit: () => _editEpisode(
                                    context: context,
                                    liveEntry: liveEntry,
                                    ep: ep,
                                    visibleSeasonEpisodes: visibleEpisodes,
                                    allChapters: chapters,
                                    existingCustomSeasons: existingCustomSeasons,
                                  ),
                                );
                              },
                              childCount: visibleEpisodes.length,
                            ),
                          )
                        : SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 230,
                              mainAxisExtent: 54,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final ep = visibleEpisodes[index];
                                return _CinemaEpisodeCompactTile(
                                  episode: ep,
                                  onPlay: () => _playVideo(
                                    ref: ref,
                                    context: context,
                                    liveEntry: liveEntry,
                                    orderedEpisodes: allDisplayEpisodes,
                                    targetRelativePath: ep.chapter.relativePath,
                                  ),
                                  onEdit: () => _editEpisode(
                                    context: context,
                                    liveEntry: liveEntry,
                                    ep: ep,
                                    visibleSeasonEpisodes: visibleEpisodes,
                                    allChapters: chapters,
                                    existingCustomSeasons: existingCustomSeasons,
                                  ),
                                );
                              },
                              childCount: visibleEpisodes.length,
                            ),
                          ),
                  ),
                ],

                // ---- Frosted Glass Media Details & More Library Shelf ----
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    4,
                    horizontalPad,
                    40,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.055),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    AppIcons.info,
                                    size: 16,
                                    color: theme.accentColor.lightest,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    l10n.videoMediaInfoTitle,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 32,
                                runSpacing: 12,
                                children: [
                                  _CinemaInfoCell(
                                    label: l10n.videoFilePathLabel,
                                    value: item.relativePath,
                                    maxWidth: 560,
                                  ),
                                  _CinemaInfoCell(
                                    label: l10n.videoFileSizeLabel,
                                    value: sizeText,
                                  ),
                                  if (mediaTags.isNotEmpty)
                                    _CinemaInfoCell(
                                      label: l10n.videoFormatLabel,
                                      value: mediaTags.join(' · '),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (otherVideos.isNotEmpty) ...[
                          const SizedBox(height: 30),
                          Text(
                            l10n.videoMoreMoviesTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          DesktopHorizontalScrollView.builder(
                            height: 232,
                            darkSurface: true,
                            minStep: 280,
                            scrollKey: const Key('video_more_movies_list'),
                            leftArrowKey:
                                const Key('video_more_movies_scroll_left'),
                            rightArrowKey:
                                const Key('video_more_movies_scroll_right'),
                            itemCount: otherVideos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 16),
                            itemBuilder: (context, idx) =>
                                _CinemaMiniPosterCard(
                              entry: otherVideos[idx],
                              onTap: () {
                                Navigator.of(context).pushReplacement(
                                  FluentPageRoute<void>(
                                    builder: (_) => VideoCollectionPage(
                                      entry: otherVideos[idx],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
  }
}

class _CinemaTopIconButton extends StatelessWidget {
  const _CinemaTopIconButton({
    required this.icon,
    required this.onPressed,
  });

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) => Container(
        width: 30,
        height: 28,
        decoration: BoxDecoration(
          color: states.isHovered
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 13, color: Colors.white),
      ),
    );
  }
}

class _CinemaTopActionButton extends StatelessWidget {
  const _CinemaTopActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) => AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: states.isHovered ? 0.18 : 0.1),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: Colors.white.withValues(alpha: states.isHovered ? 0.24 : 0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: Colors.white.withValues(alpha: 0.92)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.94),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CinemaHeroSection extends StatefulWidget {
  const _CinemaHeroSection({
    required this.item,
    required this.isCollection,
    required this.regularSeasonCount,
    required this.totalEpisodes,
    required this.sizeText,
    required this.mediaTags,
    required this.synopsis,
    required this.posterBytes,
    required this.contentWidth,
    this.resumeLabel,
    required this.onPlayPrimary,
    this.onPlayExternal,
    required this.onScrape,
    required this.onOpenFolder,
  });

  final MediaItem item;
  final bool isCollection;
  final int regularSeasonCount;
  final int totalEpisodes;
  final String sizeText;
  final List<String> mediaTags;
  final String synopsis;
  final dynamic posterBytes;
  final double contentWidth;
  final String? resumeLabel;
  final VoidCallback? onPlayPrimary;
  final VoidCallback? onPlayExternal;
  final VoidCallback onScrape;
  final VoidCallback onOpenFolder;

  @override
  State<_CinemaHeroSection> createState() => _CinemaHeroSectionState();
}

class _CinemaHeroSectionState extends State<_CinemaHeroSection> {
  bool _synopsisExpanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final item = widget.item;
    final isCompact = widget.contentWidth < 720;
    final posterW = isCompact ? 168.0 : 214.0;
    final posterH = posterW * 1.48;
    final bytes = widget.posterBytes;
    final hasPoster = bytes != null && bytes.isNotEmpty;

    final posterCard = Container(
      width: posterW,
      height: posterH,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.52),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: hasPoster
          ? Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            )
          : Container(
              color: const Color(0xFF1F2A40),
              alignment: Alignment.center,
              child: Icon(
                AppIcons.videoFilled,
                size: 52,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
    );

    final metaColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.2,
          ),
        ),
        if (item.originalTitle != null &&
            item.originalTitle!.isNotEmpty &&
            item.originalTitle != item.title) ...[
          const SizedBox(height: 6),
          Text(
            item.originalTitle!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.64),
              fontSize: 15,
            ),
          ),
        ],
        const SizedBox(height: 15),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (item.rating != null && item.rating! > 0)
              _HeroMetaChip(
                icon: AppIcons.star,
                iconColor: const Color(0xFFF5B731),
                label: item.rating!.toStringAsFixed(1),
              ),
            if (item.year != null) _HeroMetaChip(label: '${item.year}'),
            if (widget.isCollection && widget.totalEpisodes > 0)
              _HeroMetaChip(
                label: widget.regularSeasonCount >= 2
                    ? l10n.videoSeasonsEpisodesChip(
                        widget.regularSeasonCount,
                        widget.totalEpisodes,
                      )
                    : l10n.videoEpisodeCountChip(widget.totalEpisodes),
              ),
            if (item.fileSize > 0) _HeroMetaChip(label: widget.sizeText),
            for (final tag in widget.mediaTags) _HeroMetaChip(label: tag),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ModernPillButton(
              icon: AppIcons.play,
              label: widget.resumeLabel ??
                  (widget.isCollection && widget.totalEpisodes > 1
                      ? l10n.playEp1
                      : l10n.playNow),
              variant: ModernButtonVariant.primary,
              onPressed: widget.onPlayPrimary,
            ),
            if (widget.onPlayExternal != null)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: widget.onPlayExternal,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: AppRadii.fullAll,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          AppIcons.openExternal,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          l10n.playExternal,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onScrape,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: AppRadii.fullAll,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.cloudSync,
                        size: 15,
                        color: theme.accentColor.lightest,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        l10n.scrapeMatch2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onOpenFolder,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: AppRadii.fullAll,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        AppIcons.folderOpen,
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        l10n.openFolder,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          l10n.videoSynopsisTitle,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.58),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 7),
        GestureDetector(
          onTap: widget.isCollection
              ? () => setState(() => _synopsisExpanded = !_synopsisExpanded)
              : null,
          child: Text(
            widget.synopsis,
            maxLines:
                widget.isCollection && !_synopsisExpanded ? 4 : null,
            overflow: widget.isCollection && !_synopsisExpanded
                ? TextOverflow.ellipsis
                : TextOverflow.visible,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 14,
              height: 1.68,
            ),
          ),
        ),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          posterCard,
          const SizedBox(height: 20),
          metaColumn,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        posterCard,
        const SizedBox(width: 30),
        Expanded(child: metaColumn),
      ],
    );
  }
}

class _EpisodeSectionHeader extends StatelessWidget {
  const _EpisodeSectionHeader({
    required this.l10n,
    required this.seasonGroups,
    required this.totalEpisodes,
    required this.visibleCount,
    required this.hasMultipleSeasons,
    required this.activeSeasonKey,
    required this.allSeasonsKey,
    required this.viewMode,
    required this.onSelectSeason,
    required this.onChangeViewMode,
  });

  final AppLocalizations l10n;
  final List<_SeasonGroup> seasonGroups;
  final int totalEpisodes;
  final int visibleCount;
  final bool hasMultipleSeasons;
  final String activeSeasonKey;
  final String allSeasonsKey;
  final _EpisodeViewMode viewMode;
  final ValueChanged<String> onSelectSeason;
  final ValueChanged<_EpisodeViewMode> onChangeViewMode;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: hasMultipleSeasons
                  ? DesktopHorizontalScrollView(
                      darkSurface: true,
                      arrowSize: 28,
                      arrowInset: 4,
                      fadeWidth: 36,
                      minStep: 220,
                      wheelWithoutShift: true,
                      scrollKey: const Key('video_season_bar_scroll'),
                      child: Row(
                        children: [
                          for (final group in seasonGroups) ...[
                            _CinemaSeasonPill(
                              label: group.label,
                              count: group.episodes.length,
                              selected: activeSeasonKey == group.key,
                              accentColor: theme.accentColor,
                              onTap: () => onSelectSeason(group.key),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _CinemaSeasonPill(
                            label: l10n.videoAllEpisodesTab,
                            count: totalEpisodes,
                            selected: activeSeasonKey == allSeasonsKey,
                            accentColor: theme.accentColor,
                            onTap: () => onSelectSeason(allSeasonsKey),
                          ),
                        ],
                      ),
                    )
                  : Text(
                      l10n.videoEpisodeListHeader(visibleCount),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            // Dual-mode episode layout switcher (Story Cards vs Compact Matrix)
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewModeIconBtn(
                    icon: AppIcons.list,
                    tooltip: l10n.videoLayoutCardsTooltip,
                    selected: viewMode == _EpisodeViewMode.cards,
                    onTap: () => onChangeViewMode(_EpisodeViewMode.cards),
                  ),
                  const SizedBox(width: 2),
                  _ViewModeIconBtn(
                    icon: AppIcons.grid,
                    tooltip: l10n.videoLayoutCompactTooltip,
                    selected: viewMode == _EpisodeViewMode.compact,
                    onTap: () => onChangeViewMode(_EpisodeViewMode.compact),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ViewModeIconBtn extends StatelessWidget {
  const _ViewModeIconBtn({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = FluentTheme.of(context).accentColor;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 30,
            height: 26,
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: 0.42)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 13,
              color: selected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.62),
            ),
          ),
        ),
      ),
    );
  }
}

class _CinemaSeasonPill extends StatelessWidget {
  const _CinemaSeasonPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final AccentColor accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? accentColor.withValues(alpha: 0.34)
                : Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? accentColor.lightest.withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.78),
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.62),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mode 1 (Default): Horizontal 16:9 Frosted Cinema Episode Card
/// (`170×98` widescreen still on the left + episode title, size & 2-line plot/filename on the right).
class _CinemaEpisodeStoryCard extends ConsumerStatefulWidget {
  const _CinemaEpisodeStoryCard({
    required this.episode,
    required this.onPlay,
    required this.onEdit,
  });

  final _DisplayEpisode episode;
  final VoidCallback onPlay;
  final VoidCallback onEdit;

  @override
  ConsumerState<_CinemaEpisodeStoryCard> createState() =>
      _CinemaEpisodeStoryCardState();
}

class _CinemaEpisodeStoryCardState
    extends ConsumerState<_CinemaEpisodeStoryCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final ep = widget.episode;
    final ch = ep.chapter;

    final key = ch.coverCacheKey;
    final thumbBytes = key != null
        ? ref.watch(coverBytesProvider(key)).asData?.value
        : null;
    final hasThumb = thumbBytes != null && thumbBytes.isNotEmpty;

    final hasSummary = ch.summary != null && ch.summary!.trim().isNotEmpty;
    final rawFileName = ch.relativePath.replaceAll('\\', '/').split('/').last;
    final subtitleText = hasSummary ? ch.summary!.trim() : rawFileName;
    final sizeLabel = ch.fileSize > 0 ? _formatBytes(ch.fileSize) : '';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay,
        onSecondaryTap: widget.onEdit,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: _hovered ? 0.11 : 0.06),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: _hovered
                  ? theme.accentColor.lightest.withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Row(
            children: [
              // 16:9 Widescreen Episode Still Thumbnail
              Container(
                width: 170,
                height: 96,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A2338),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasThumb)
                      Image.memory(
                        thumbBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    else
                      Center(
                        child: Icon(
                          AppIcons.videoFilled,
                          size: 28,
                          color: Colors.white.withValues(alpha: 0.36),
                        ),
                      ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD80F1422),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          ep.codeBadge,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 130),
                      opacity: _hovered ? 1.0 : 0.0,
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.36),
                        alignment: Alignment.center,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: theme.accentColor.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            AppIcons.play,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // Episode Title, File Size, Hover Edit Button & 2-Line Synopsis
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ch.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (sizeLabel.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            sizeLabel,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 11,
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Tooltip(
                          message: l10n.editEpisodeAction,
                          child: HoverButton(
                            onPressed: widget.onEdit,
                            builder: (context, states) => AnimatedOpacity(
                              duration: const Duration(milliseconds: 120),
                              opacity: _hovered || states.isHovered ? 1.0 : 0.35,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: states.isHovered
                                      ? Colors.white.withValues(alpha: 0.18)
                                      : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  AppIcons.edit,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitleText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white
                            .withValues(alpha: hasSummary ? 0.68 : 0.46),
                        fontSize: 12.2,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mode 2: Compact Multi-Column Episode Matrix Tile for rapid episode selection
/// in long-running anime / TV seasons.
class _CinemaEpisodeCompactTile extends StatefulWidget {
  const _CinemaEpisodeCompactTile({
    required this.episode,
    required this.onPlay,
    required this.onEdit,
  });

  final _DisplayEpisode episode;
  final VoidCallback onPlay;
  final VoidCallback onEdit;

  @override
  State<_CinemaEpisodeCompactTile> createState() =>
      _CinemaEpisodeCompactTileState();
}

class _CinemaEpisodeCompactTileState extends State<_CinemaEpisodeCompactTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final ep = widget.episode;
    return Tooltip(
      message: '${ep.codeBadge} · ${ep.chapter.title}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPlay,
          onSecondaryTap: widget.onEdit,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: _hovered ? 0.13 : 0.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _hovered
                    ? theme.accentColor.lightest.withValues(alpha: 0.68)
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _hovered
                        ? theme.accentColor.withValues(alpha: 0.45)
                        : Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    ep.isSpecial ? ep.codeBadge : ep.shortNumber,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    ep.chapter.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (_hovered) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: l10n.editEpisodeAction,
                    child: HoverButton(
                      onPressed: widget.onEdit,
                      builder: (context, states) => Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: states.isHovered
                              ? Colors.white.withValues(alpha: 0.2)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          AppIcons.edit,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CinemaInfoCell extends StatelessWidget {
  const _CinemaInfoCell({
    required this.label,
    required this.value,
    this.maxWidth = 260,
  });

  final String label;
  final String value;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.54),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _CinemaMiniPosterCard extends ConsumerStatefulWidget {
  const _CinemaMiniPosterCard({
    required this.entry,
    required this.onTap,
    this.roleLabel,
  });

  final MediaItemWithProgress entry;
  final VoidCallback onTap;
  final String? roleLabel;

  @override
  ConsumerState<_CinemaMiniPosterCard> createState() =>
      _CinemaMiniPosterCardState();
}

class _CinemaMiniPosterCardState extends ConsumerState<_CinemaMiniPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.entry.item;
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: 124,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 124,
                height: 178,
                transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _hovered
                        ? Colors.white.withValues(alpha: 0.5)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: _hovered ? 0.5 : 0.28),
                      blurRadius: _hovered ? 16 : 10,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (coverBytes != null && coverBytes.isNotEmpty)
                      Image.memory(
                        coverBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    else
                      Container(
                        color: const Color(0xFF1F2A40),
                        alignment: Alignment.center,
                        child: Icon(
                          AppIcons.videoFilled,
                          size: 28,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                    if (item.rating != null && item.rating! > 0)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xCC121622),
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                AppIcons.star,
                                size: 10.5,
                                color: Color(0xFFF5B731),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                item.rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (widget.roleLabel != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.roleLabel!,
                        style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .7)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (item.shelfStatus == ShelfStatus.completed ||
                        (widget.entry.progress?.progressRatio ?? 0) > 0)
                      Text(
                        AppLocalizations.of(context).bcProgressWatched(
                          item.shelfStatus == ShelfStatus.completed
                              ? 100
                              : (widget.entry.progress!.progressRatio * 100).round().clamp(0, 100),
                        ),
                        style: const TextStyle(fontSize: 11, color: Colors.white),
                      ),
                  ],
                ),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroMetaChip extends StatelessWidget {
  const _HeroMetaChip({
    required this.label,
    this.icon,
    this.iconColor,
  });

  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: iconColor ?? Colors.white),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
