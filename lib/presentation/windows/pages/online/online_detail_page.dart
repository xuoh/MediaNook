import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/online/download_center.dart';
import '../../../../application/online/download_metrics.dart';
import '../../../../application/online/online_download_controller.dart';
import '../../../../application/online/online_work_aggregator.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/audio_player_entities.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_reading_progress.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/sky_glass_background.dart';
import '../audio_player/audio_mini_player_bar.dart';
import '../video_player/video_player_page.dart';
import 'online_book_reader_page.dart';
import 'online_comic_reader_page.dart';
import 'online_cover_image.dart';
import 'online_source_manager_dialog.dart';

int? onlineResumeChapterIndex(
  OnlineWorkDetail detail,
  OnlineReadingProgress? p, {
  bool allowStaleIndex = true,
}) {
  if (p == null) return null;
  if (p.chapterKey.isNotEmpty) {
    final idx = detail.chapters.indexWhere((c) => c.url == p.chapterKey);
    if (idx >= 0) return idx;
    if (!allowStaleIndex || detail.isOffline) return null;
  }
  if (detail.isOffline) {
    final idx = detail.chapters.indexWhere((c) => c.index == p.chapterIndex);
    return idx < 0 ? null : idx;
  }
  if (p.chapterIndex >= 0 && p.chapterIndex < detail.chapters.length) {
    return p.chapterIndex;
  }
  return null;
}

Future<void> _recordInitialOnlineVisit(
  WidgetRef ref,
  OnlineWorkDetail detail,
  OnlineSearchResult item,
  int safeIdx,
  OnlineReadingProgress? prev,
) async {
  final ch = detail.chapters[safeIdx];
  try {
    await ref
        .read(onlineReadingProgressRepositoryProvider)
        .saveProgress(
          sourceUuid: detail.source.uuid,
          workKey: detail.detailUrl,
          mediaType: detail.source.mediaType,
          workTitle: detail.title,
          coverUrl: detail.isOffline ? null : detail.coverUrl ?? item.coverUrl,
          author: detail.author ?? item.author,
          chapterKey: ch.url,
          chapterTitle: ch.title,
          chapterIndex: detail.originalIndex(safeIdx),
          pageIndex: prev?.pageIndex ?? 0,
          totalPages: detail.totalChapters,
          scrollFraction: prev?.scrollFraction ?? 0.0,
          progressRatio:
              prev?.progressRatio ??
              (detail.originalIndex(safeIdx) / detail.totalChapters).clamp(
                0.0,
                1.0,
              ),
          positionMs: prev?.positionMs ?? 0,
          durationMs: prev?.durationMs ?? 0,
          locatorJson: prev?.locatorJson,
        );
  } catch (_) {}
}

Future<void> openOnlineChapter({
  required BuildContext context,
  required WidgetRef ref,
  required OnlineWorkDetail detail,
  required OnlineSearchResult item,
  required int index,
  OnlineReadingProgress? progress,
  List<OnlineResultPair> alternativeSources = const [],
}) async {
  if (detail.chapters.isEmpty) return;
  final safeIdx = index.clamp(0, detail.chapters.length - 1);
  final chapter = detail.chapters[safeIdx];
  if (!detail.isOffline && safeIdx + 1 < detail.chapters.length) {
    unawaited(
      ref
          .read(onlineOfflineDownloadProvider.notifier)
          .cacheAhead(detail, safeIdx),
    );
  }
  final saved =
      progress != null &&
          (progress.chapterKey.isEmpty
              ? progress.chapterIndex == detail.originalIndex(safeIdx)
              : progress.chapterKey == chapter.url)
      ? progress
      : null;

  switch (detail.source.mediaType) {
    case MediaType.book:
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => OnlineBookReaderPage(
            detail: detail,
            initialChapterIndex: safeIdx,
            initialScrollFraction: saved?.scrollFraction ?? 0,
            initialLocatorJson: saved?.locatorJson,
          ),
        ),
      );

    case MediaType.comic:
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => OnlineComicReaderPage(
            detail: detail,
            initialChapterIndex: safeIdx,
            initialPageIndex: saved?.pageIndex ?? 0,
            initialScrollFraction: saved?.scrollFraction ?? 0,
          ),
        ),
      );

    case MediaType.video:
      await _recordInitialOnlineVisit(ref, detail, item, safeIdx, saved);
      if (!context.mounted) return;
      final now = DateTime.now();
      final virtualEntry = MediaItemWithProgress(
        item: MediaItem(
          uuid:
              'online-video::${detail.source.uuid}::${detail.detailUrl.hashCode}',
          sourceUuid: detail.source.uuid,
          mediaType: MediaType.video,
          subType: detail.chapters.length > 1
              ? MediaSubType.videoCollection
              : MediaSubType.videoSingle,
          title: detail.title,
          relativePath: detail.detailUrl,
          author: detail.author,
          summary: detail.summary,
          fileSize: 0,
          fileModifiedAt: now,
          unitCount: detail.chapters.length,
          createdAt: now,
          updatedAt: now,
        ),
        sourceRootPath: '',
      );
      final playlist = [
        for (final ch in detail.chapters)
          VideoPlaylistItem(
            title: ch.title,
            relativePath: '',
            badge: '${ch.index + 1}',
            onlineSource: detail.source,
            onlineChapter: ch,
            offlineTotalChapters: detail.offlineTotalChapters,
            onlineCoverUrl: detail.isOffline
                ? null
                : detail.coverUrl ?? item.coverUrl,
          ),
      ];
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => VideoPlayerPage(
            entry: virtualEntry,
            playlist: playlist,
            initialIndex: safeIdx,
            onlineAlternativeSources: alternativeSources,
            activeOnlineSource: (source: detail.source, item: item),
          ),
        ),
      );

    case MediaType.audio:
      await _recordInitialOnlineVisit(ref, detail, item, safeIdx, saved);
      if (!context.mounted) return;
      final virtualItemUuid =
          'online-audio::${detail.source.uuid}::${detail.detailUrl.hashCode}';
      final tracks = [
        for (final ch in detail.chapters)
          AudioQueueTrack(
            mediaItemUuid: virtualItemUuid,
            sourceRootPath: '',
            relativePath: '',
            title: ch.title,
            artist:
                detail.author ??
                (detail.isOffline ? item.author ?? '' : detail.source.name),
            albumTitle: detail.title,
            coverUrl: detail.isOffline
                ? null
                : detail.coverUrl ?? item.coverUrl,
            trackNumber: ch.index + 1,
            isLongAudio: true,
            httpHeaders: {
              'Referer': detail.source.normalizedBaseUrl,
              ...detail.source.headers,
              ...detail.source.contentRule.mediaHeaders,
            },
            onlineSourceUuid: detail.source.uuid,
            onlineChapterUrl: ch.url,
            onlineWorkKey: detail.detailUrl,
            offlineTotalChapters: detail.offlineTotalChapters,
          ),
      ];
      await ref
          .read(audioPlaybackProvider.notifier)
          .playTrackList(
            tracks,
            initialIndex: safeIdx,
            autoResume: true,
          );
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);
      final playbackErr = ref.read(audioPlaybackProvider).errorMessage;
      if (playbackErr != null && playbackErr.trim().isNotEmpty) {
        showModernToast(
          context,
          title: l10n.odAudioPlayToastTitle,
          message: playbackErr,
          severity: ModernToastSeverity.error,
        );
      } else {
        showModernToast(
          context,
          title: l10n.odAudioPlayToastTitle,
          message: '${detail.title} · ${detail.chapters[safeIdx].title}',
          severity: ModernToastSeverity.success,
        );
      }
  }
}

/// Unified detail & TOC page for any online work (Book, Comic, Video, Audio),
/// directly launching the appropriate built-in online reader or stream player
/// and supporting instant cross-source switching.
class OnlineDetailPage extends ConsumerStatefulWidget {
  const OnlineDetailPage({
    super.key,
    required this.source,
    required this.item,
    this.alternativeSources = const [],
  });

  final OnlineRuleSource source;
  final OnlineSearchResult item;

  /// Optional pre-aggregated source matches discovered for this work during
  /// cross-source search, enabling 1-click source switching inside the detail page.
  final List<OnlineResultPair> alternativeSources;

  @override
  ConsumerState<OnlineDetailPage> createState() => _OnlineDetailPageState();
}

class _OnlineDetailPageState extends ConsumerState<OnlineDetailPage> {
  late OnlineRuleSource _activeSource;
  late OnlineSearchResult _activeItem;
  late List<OnlineResultPair> _availableSources;
  int _loadGen = 0;
  bool _searchingMoreSources = false;
  bool _searchedMoreOnce = false;

  bool _loading = true;
  String? _error;
  OnlineWorkDetail? _detail;
  Uint8List? _coverBytes;
  bool _reverseChapters = false;
  OnlineReadingProgress? _resumeProgress;
  Set<String> _cachedChapterUrls = const {};
  final TextEditingController _filterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _activeSource = widget.source;
    _activeItem = widget.item;
    _availableSources = _buildInitialSources();
    unawaited(_loadDetail());
  }

  List<OnlineResultPair> _buildInitialSources() {
    final out = <OnlineResultPair>[];
    final seen = <String>{};
    void add(OnlineResultPair p) {
      final key = '${p.source.uuid}::${p.item.detailUrl}';
      if (p.source.enabled && seen.add(key)) out.add(p);
    }

    add((source: widget.source, item: widget.item));
    for (final alt in widget.alternativeSources) {
      add(alt);
    }
    return out;
  }

  bool _isSamePair(OnlineResultPair a, OnlineResultPair b) =>
      a.source.uuid == b.source.uuid && a.item.detailUrl == b.item.detailUrl;

  bool _isActivePair(OnlineResultPair p) =>
      p.source.uuid == _activeSource.uuid &&
      p.item.detailUrl == _activeItem.detailUrl;

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    final gen = ++_loadGen;
    final src = _activeSource;
    final item = _activeItem;
    setState(() {
      _loading = true;
      _error = null;
    });
    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    try {
      OnlineWorkDetail? remote;
      Object? failure;
      if (src.enabled) {
        try {
          remote = await ref
              .read(onlineSourceServiceProvider)
              .fetchDetailAndToc(source: src, item: item, httpProxy: proxy);
        } catch (error) {
          failure = error;
        }
      }
      if (gen != _loadGen || !mounted) return;
      final workKey = remote?.detailUrl ?? item.detailUrl;
      OnlineReadingProgress? resume;
      try {
        final repo = ref.read(onlineReadingProgressRepositoryProvider);
        resume = await repo.getProgress(sourceUuid: src.uuid, workKey: workKey);
        if (gen != _loadGen || !mounted) return;
        if (resume != null && remote != null) {
          final missingCover = resume.coverUrl?.trim().isEmpty ?? true;
          final missingAuthor = resume.author?.trim().isEmpty ?? true;
          if ((missingCover && (remote.coverUrl?.trim().isNotEmpty ?? false)) ||
              (missingAuthor && (remote.author?.trim().isNotEmpty ?? false))) {
            unawaited(
              repo.backfillMetadata(
                sourceUuid: src.uuid,
                workKey: workKey,
                coverUrl: remote.coverUrl,
                author: remote.author,
              ),
            );
          }
        }
      } catch (_) {
        // A missing checkpoint should not block an otherwise readable work.
      }
      if (gen != _loadGen || !mounted) return;
      OnlineWorkDetail? local;
      if (remote == null || remote.chapters.isEmpty) {
        try {
          local = await ref
              .read(downloadCenterProvider.notifier)
              .offlineDetail(
                sourceUuid: src.uuid,
                detailUrl: workKey,
                mediaType: src.mediaType,
                progress: resume,
              );
        } catch (_) {
          // No readable local directory. Retain the original source error.
        }
      }
      if (gen != _loadGen || !mounted) return;
      final fetched = local ?? remote;
      if (fetched == null) {
        throw failure ?? AppLocalizations.of(context).dlUnavailable;
      }
      setState(() {
        _detail = fetched;
        _cachedChapterUrls = fetched.isOffline
            ? fetched.chapters.map((c) => c.url).toSet()
            : const {};
        _resumeProgress = resume;
        _loading = false;
      });
      if (fetched.isOffline) return;
      unawaited(_refreshCachedChapterSet(fetched));
      unawaited(
        ref.read(onlineOfflineDownloadProvider.notifier).restoreFailures(fetched),
      );
      if (fetched.source.mediaType == MediaType.video) {
        unawaited(_probeAvailableVideoResolutions());
      }
    } catch (e) {
      if (gen != _loadGen || !mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _error = l10n.odDetailLoadFailed('$e');
        _loading = false;
      });
    }
  }

  Future<void> _refreshCachedChapterSet(OnlineWorkDetail detail) async {
    if (detail.chapters.isEmpty) {
      if (mounted && _cachedChapterUrls.isNotEmpty) {
        setState(() => _cachedChapterUrls = const {});
      }
      return;
    }
    try {
      final cache = ref.read(onlineOfflineCacheServiceProvider);
      final urls = [for (final c in detail.chapters) c.url];
      final cached = switch (detail.source.mediaType) {
        MediaType.comic => await cache.listCachedComicChapterUrls(
            sourceUuid: detail.source.uuid,
            candidateUrls: urls,
          ),
        MediaType.book => await cache.listCachedBookChapterUrls(
            sourceUuid: detail.source.uuid,
            candidateUrls: urls,
          ),
        MediaType.video || MediaType.audio =>
          await cache.listCachedMediaStreamUrls(
            sourceUuid: detail.source.uuid,
            mediaType: detail.source.mediaType,
            candidateUrls: urls,
          ),
      };
      if (mounted && identical(_detail, detail)) {
        setState(() => _cachedChapterUrls = cached);
      }
    } catch (_) {}
  }

  Future<void> _startOfflineDownload({
    required OnlineWorkDetail detail,
    required List<OnlineChapter> targets,
  }) async {
    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    final res = await ref
        .read(onlineOfflineDownloadProvider.notifier)
        .downloadChapters(
          detail: detail,
          chapters: targets,
          httpProxy: proxy,
        );
    if (!mounted) return;
    await _refreshCachedChapterSet(detail);
    if (!mounted || res.isCancelled || !identical(_detail, detail)) return;
    final l10n = AppLocalizations.of(context);
    showModernToast(
      context,
      title: l10n.odOfflineCacheDialogTitle,
      message: res.failedCount > 0
          ? l10n.odOfflineCachePartialResult(
              res.completedCount,
              res.failedCount,
            )
          : l10n.odOfflineCacheDoneToast(res.completedCount, ''),
      severity: res.failedCount > 0
          ? ModernToastSeverity.warning
          : ModernToastSeverity.success,
    );
  }

  void _showFailedDownloads(
    OnlineWorkDetail detail,
    List<OnlineChapter> failures,
  ) {
    final l10n = AppLocalizations.of(context);
    showModernModalDialog<void>(
      context: context,
      builder: (dialogContext) => ModernModalDialog(
        title: l10n.odOfflineCacheFailedCount(failures.length),
        icon: AppIcons.download,
        maxWidth: 480,
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: failures.length,
            separatorBuilder: (_, _) => const SizedBox(height: 4),
            itemBuilder: (_, index) {
              final chapter = failures[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  chapter.title.isEmpty
                      ? l10n.readerChapterNumber(chapter.index + 1)
                      : chapter.title,
                ),
              );
            },
          ),
        ),
        actions: [
          ModernPillButton(
            label: l10n.close,
            variant: ModernButtonVariant.subtle,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          ModernPillButton(
            label: l10n.odOfflineCacheRetryFailed,
            icon: AppIcons.refresh,
            variant: ModernButtonVariant.primary,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(
                _startOfflineDownload(detail: detail, targets: failures),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showOfflineCacheDialog(
    OnlineWorkDetail detail,
    int startIndex,
  ) async {
    final l10n = AppLocalizations.of(context);
    final total = detail.chapters.length;
    final cachedCount = _cachedChapterUrls.length;
    final safeStart = startIndex.clamp(0, total > 0 ? total - 1 : 0);
    final next50End = (safeStart + 50).clamp(0, total);
    final next50Slice = detail.chapters.sublist(safeStart, next50End);
    // Key selection by unique chapter index so sources with duplicate URLs in
    // TOC ("Latest Chapters" + full list) never count 1 picked chapter as 2.
    final selectedIndices = <int>{};
    final searchCtrl = TextEditingController();

    try {
      await showModernModalDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlgState) {
            final pal = ctx.palette;
            final q = searchCtrl.text.trim().toLowerCase();
            final visibleChapters = q.isEmpty
                ? detail.chapters
                : detail.chapters
                    .where(
                      (c) =>
                          c.title.toLowerCase().contains(q) ||
                          '${c.index + 1}'.contains(q),
                    )
                    .toList();
            final selectedToDownload = <OnlineChapter>[];
            final seenToDownloadUrls = <String>{};
            final selectedCached = <OnlineChapter>[];
            final seenCachedUrls = <String>{};
            for (final c in detail.chapters) {
              if (!selectedIndices.contains(c.index)) continue;
              if (_cachedChapterUrls.contains(c.url)) {
                if (seenCachedUrls.add(c.url)) selectedCached.add(c);
              } else {
                if (seenToDownloadUrls.add(c.url)) selectedToDownload.add(c);
              }
            }

            return ModernModalDialog(
              title: l10n.odOfflineCacheDialogTitle,
              subtitle: l10n.odOfflineCacheDialogSubtitle(cachedCount, total),
              icon: AppIcons.download,
              maxWidth: 560,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Consumer(
                        builder: (context, ref, _) {
                          final key = cacheAheadKey(detail);
                          final count =
                              ref
                                  .watch(cacheAheadProvider(key))
                                  .asData
                                  ?.value ??
                              0;
                          return Tooltip(
                            message: l10n.downloadNextHint,
                            child: ModernDropdownPill<int>(
                              key: const Key('download_cache_ahead'),
                              value: count,
                              compact: true,
                              options: [
                                ModernOption(
                                  value: 0,
                                  label: l10n.downloadNextOff,
                                ),
                                for (final n in [1, 3, 5])
                                  ModernOption(
                                    value: n,
                                    label: l10n.downloadNextCount(n),
                                  ),
                              ],
                              onChanged: (n) => ref
                                  .read(mediaPreferencesProvider)
                                  .put(key, n == 0 ? null : n),
                            ),
                          );
                        },
                      ),
                      ModernPillButton(
                        key: const Key('online_cache_next_50_btn'),
                        icon: AppIcons.download,
                        label: l10n.odOfflineCacheNext50,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: next50Slice.isEmpty
                            ? null
                            : () {
                                Navigator.of(ctx).pop();
                                unawaited(
                                  _startOfflineDownload(
                                    detail: detail,
                                    targets: next50Slice,
                                  ),
                                );
                              },
                      ),
                      ModernPillButton(
                        key: const Key('online_cache_all_btn'),
                        icon: AppIcons.cloudSync,
                        label: l10n.odOfflineCacheAll(total),
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: detail.chapters.isEmpty
                            ? null
                            : () {
                                Navigator.of(ctx).pop();
                                unawaited(
                                  _startOfflineDownload(
                                    detail: detail,
                                    targets: detail.chapters,
                                  ),
                                );
                              },
                      ),
                      ModernPillButton(
                        key: const Key('online_cache_select_uncached_btn'),
                        icon: AppIcons.checkboxMultiple,
                        label: l10n.odOfflineSelectUncachedBtn,
                        compact: true,
                        variant: ModernButtonVariant.ghost,
                        onPressed: () {
                          setDlgState(() {
                            final seenUrls = <String>{};
                            for (final c in visibleChapters) {
                              if (!_cachedChapterUrls.contains(c.url) &&
                                  seenUrls.add(c.url)) {
                                selectedIndices.add(c.index);
                              }
                            }
                          });
                        },
                      ),
                      if (selectedIndices.isNotEmpty)
                        ModernPillButton(
                          icon: AppIcons.close,
                          label: l10n.odOfflineClearSelectionBtn,
                          compact: true,
                          variant: ModernButtonVariant.ghost,
                          onPressed: () =>
                              setDlgState(() => selectedIndices.clear()),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.odOfflineSelectChaptersHint,
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                  if (detail.chapters.length > 10) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
                      child: TextBox(
                        controller: searchCtrl,
                        placeholder: l10n.odFilterChaptersPlaceholder,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: modernInputDecoration(pal),
                        onChanged: (_) => setDlgState(() {}),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: Container(
                      decoration: BoxDecoration(
                        color: pal.surface1,
                        borderRadius: AppRadii.smAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: visibleChapters.length,
                        separatorBuilder: (_, _) =>
                            Container(height: 1, color: pal.borderSubtle),
                        itemBuilder: (_, idx) {
                          final ch = visibleChapters[idx];
                          final isCached = _cachedChapterUrls.contains(ch.url);
                          final isChecked = selectedIndices.contains(ch.index);
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              key: Key('offline_chapter_pick_${ch.index}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                setDlgState(() {
                                  if (isChecked) {
                                    selectedIndices.remove(ch.index);
                                  } else {
                                    selectedIndices.add(ch.index);
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isChecked
                                          ? AppIcons.checkCircle
                                          : AppIcons.checkboxMultiple,
                                      size: 16,
                                      color: isChecked
                                          ? pal.accent
                                          : pal.textTertiary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${ch.index + 1}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: pal.textTertiary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        ch.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (isCached)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: pal.success
                                              .withValues(alpha: 0.16),
                                          borderRadius: AppRadii.fullAll,
                                        ),
                                        child: Text(
                                          l10n.odOfflineCachedBadge,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: pal.success,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (cachedCount > 0)
                  ModernPillButton(
                    key: const Key('online_cache_clear_work_btn'),
                    icon: AppIcons.delete,
                    label: l10n.odOfflineCacheClearWork,
                    compact: true,
                    variant: ModernButtonVariant.subtleDanger,
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await ref
                          .read(onlineOfflineDownloadProvider.notifier)
                          .clearWorkCache(detail);
                      if (!mounted) return;
                      await _refreshCachedChapterSet(detail);
                      if (!mounted) return;
                      showModernToast(
                        context,
                        title: l10n.odOfflineCacheDialogTitle,
                        message: l10n.odOfflineCacheClearedToast,
                        severity: ModernToastSeverity.info,
                      );
                    },
                  ),
                if (selectedCached.isNotEmpty)
                  ModernPillButton(
                    key: const Key('online_cache_remove_selected_btn'),
                    icon: AppIcons.delete,
                    label: l10n.odOfflineRemoveSelectedBtn(
                      selectedCached.length,
                    ),
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await ref
                          .read(onlineOfflineDownloadProvider.notifier)
                          .clearSelectedChapters(
                            detail: detail,
                            chapters: selectedCached,
                          );
                      if (!mounted) return;
                      await _refreshCachedChapterSet(detail);
                    },
                  ),
                ModernPillButton(
                  key: const Key('online_cache_selected_btn'),
                  icon: AppIcons.download,
                  label: l10n.odOfflineDownloadSelectedBtn(
                    selectedToDownload.length,
                  ),
                  compact: true,
                  variant: ModernButtonVariant.primary,
                  onPressed: selectedToDownload.isEmpty
                      ? null
                      : () {
                          Navigator.of(ctx).pop();
                          unawaited(
                            _startOfflineDownload(
                              detail: detail,
                              targets: selectedToDownload,
                            ),
                          );
                        },
                ),
              ],
            );
          },
        ),
      );
    } finally {
      searchCtrl.dispose();
    }
  }

  void _switchToSource(OnlineResultPair target, {bool showToast = true}) {
    if (_isActivePair(target)) return;
    final nextHasDistinctCover = (target.item.coverUrl?.trim().isNotEmpty ?? false) &&
        target.item.coverUrl?.trim() != _activeItem.coverUrl?.trim();
    setState(() {
      _activeSource = target.source;
      _activeItem = target.item;
      if (!_availableSources.any((p) => _isSamePair(p, target))) {
        _availableSources = [..._availableSources, target];
      }
      _detail = null;
      _resumeProgress = null;
      _filterCtrl.clear();
      if (nextHasDistinctCover) {
        _coverBytes = null;
      }
    });
    if (showToast && mounted) {
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: l10n.odSwitchSourceModalTitle,
        message: l10n.odSwitchSourceSwitchedToast(target.source.name),
        severity: ModernToastSeverity.info,
      );
    }
    unawaited(_loadDetail());
  }

  /// Searches all other enabled searchable sources of the same [MediaType] for
  /// matching entries of the current work and streams newly found matches into
  /// [_availableSources].
  Future<int> _searchMoreMatchingSources({VoidCallback? onUpdated}) async {
    if (_searchingMoreSources) return 0;
    final allSources = await ref
        .read(onlineSourceRepositoryProvider)
        .getActiveSources(mediaType: _activeSource.mediaType);
    if (!mounted) return 0;
    final knownSourceUuids = {for (final p in _availableSources) p.source.uuid};
    final targets = allSources
        .where(
          (s) =>
              s.enabled &&
              s.mediaType == _activeSource.mediaType &&
              s.hasSearch &&
              !knownSourceUuids.contains(s.uuid),
        )
        .toList(growable: false);

    final targetTitle = (_detail?.title ?? _activeItem.title).trim();
    final targetAuthor = _detail?.author ?? _activeItem.author;
    if (targets.isEmpty || targetTitle.isEmpty) {
      if (mounted) {
        setState(() => _searchedMoreOnce = true);
      }
      onUpdated?.call();
      return 0;
    }

    if (mounted) {
      setState(() {
        _searchingMoreSources = true;
        _searchedMoreOnce = true;
      });
    }
    onUpdated?.call();

    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    final svc = ref.read(onlineSourceServiceProvider);

    var addedCount = 0;
    var nextIdx = 0;
    const concurrency = 4;

    Future<void> worker() async {
      while (true) {
        if (!mounted) return;
        final i = nextIdx;
        if (i >= targets.length) return;
        nextIdx++;
        final src = targets[i];
        try {
          final list = await svc
              .search(
                source: src,
                query: targetTitle,
                page: 1,
                httpProxy: proxy,
              )
              .timeout(const Duration(seconds: 10));
          if (!mounted) return;
          final matched = <OnlineResultPair>[];
          for (final cand in list) {
            if (OnlineWorkAggregator.matchesWork(
              mediaType: _activeSource.mediaType,
              targetTitle: targetTitle,
              targetAuthor: targetAuthor,
              candidate: cand,
            )) {
              matched.add((source: src, item: cand));
            }
          }
          if (matched.isNotEmpty) {
            setState(() {
              final next = List<OnlineResultPair>.from(_availableSources);
              for (final m in matched) {
                if (!next.any((p) => _isSamePair(p, m))) {
                  next.add(m);
                  addedCount++;
                }
              }
              _availableSources = next;
            });
            onUpdated?.call();
          }
        } catch (_) {}
      }
    }

    try {
      await Future.wait([
        for (var w = 0;
            w < (targets.length < concurrency ? targets.length : concurrency);
            w++)
          worker(),
      ]);
    } finally {
      if (mounted) {
        setState(() => _searchingMoreSources = false);
      }
      onUpdated?.call();
      if (_activeItem.mediaType == MediaType.video) {
        unawaited(_probeAvailableVideoResolutions());
      }
    }
    return addedCount;
  }

  final Set<String> _probedSourceKeys = <String>{};

  Future<void> _probeAvailableVideoResolutions() async {
    if (!mounted) return;
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) return;
    if (_activeItem.mediaType != MediaType.video) return;

    final cache = ref.read(onlineProbedQualityCacheProvider);
    final candidates = <OnlineResultPair>[];
    for (final pair in _availableSources) {
      if (candidates.length >= 8) break;
      if (pair.source.engineType == OnlineSourceEngineType.iptvLive) continue;
      final k = OnlineProbedQualityNotifier.cacheKey(
        pair.source.uuid,
        pair.item.detailUrl,
      );
      if (cache.containsKey(k) || !_probedSourceKeys.add(k)) continue;
      candidates.add(pair);
    }
    if (candidates.isEmpty) return;

    final service = ref.read(onlineSourceServiceProvider);
    final hlsProxy = ref.read(hlsStreamProxyServiceProvider);
    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;

    Future<void> probeOne(OnlineResultPair pair) async {
      try {
        OnlineChapter? firstEp;
        if (_isActivePair(pair) && (_detail?.chapters.isNotEmpty ?? false)) {
          firstEp = _detail!.chapters.first;
        } else {
          final d = await service
              .fetchDetailAndToc(
                source: pair.source,
                item: pair.item,
                httpProxy: proxy,
              )
              .timeout(const Duration(seconds: 6));
          if (d.chapters.isNotEmpty) firstEp = d.chapters.first;
        }
        if (firstEp == null || !mounted) return;
        final stream = await service
            .resolveStream(
              source: pair.source,
              chapter: firstEp,
              httpProxy: proxy,
            )
            .timeout(const Duration(seconds: 6));
        if (!mounted) return;
        final url = stream.streamUrl.trim();
        if (url.isEmpty) return;

        OnlineQualityBadge? badge =
            OnlineMediaQualityExtractor.extractFromStreamUrl(url);
        if (badge == null && (stream.isHlsStream || hlsProxy.isHlsUrl(url))) {
          final manifest = await service
              .fetchText(url: url, headers: stream.headers, httpProxy: proxy)
              .timeout(const Duration(seconds: 5));
          if (manifest != null && manifest.isNotEmpty) {
            badge = OnlineMediaQualityExtractor.parseM3u8BestResolution(
              manifest,
            );
          }
        }
        if (badge != null && mounted) {
          ref.read(onlineProbedQualityCacheProvider.notifier).record(
                sourceUuid: pair.source.uuid,
                detailUrl: pair.item.detailUrl,
                badge: badge,
              );
        }
      } catch (_) {}
    }

    const maxConcurrency = 2;
    var cursor = 0;
    Future<void> worker() async {
      while (mounted && cursor < candidates.length) {
        final target = candidates[cursor++];
        await probeOne(target);
      }
    }

    await Future.wait([
      for (var i = 0; i < maxConcurrency && i < candidates.length; i++)
        worker(),
    ]);
  }

  String _localizedQualityLabel(
    OnlineQualityBadge badge,
    AppLocalizations l10n,
  ) =>
      switch (badge.code) {
        'blueray' => l10n.qualityTagBlueRay,
        'hd' => l10n.qualityTagHd,
        'sd' => l10n.qualityTagSd,
        'cam' => l10n.qualityTagCam,
        'lossless' => l10n.qualityTagLossless,
        'live' => l10n.qualityTagLive,
        _ => badge.code,
      };

  OnlineQualityBadge? _qualityBadgeFor(
    OnlineResultPair pair, {
    Map<String, OnlineQualityBadge>? probedCache,
  }) {
    final Map<String, OnlineQualityBadge> cache =
        probedCache ?? ref.read(onlineProbedQualityCacheProvider);
    final hit = cache[OnlineProbedQualityNotifier.cacheKey(
      pair.source.uuid,
      pair.item.detailUrl,
    )];
    if (hit != null) return hit;

    final settings = ref.read(appSettingsProvider).asData?.value;
    final prefQuality =
        settings?.onlineSourceSettings.preferredAudioQuality ??
            OnlineAudioQuality.auto;
    final hasLx = (ref.read(onlineSourcesStreamProvider(null)).asData?.value ??
            const <OnlineRuleSource>[])
        .any((s) => s.enabled && s.engineType == OnlineSourceEngineType.lxMusic);
    return OnlineMediaQualityExtractor.extract(
      pair,
      preferredAudioQuality: prefQuality,
      hasEnabledLxResolver: hasLx,
    );
  }

  String _engineShortBadge(OnlineSourceEngineType engine) => switch (engine) {
        OnlineSourceEngineType.venera => 'Venera',
        OnlineSourceEngineType.musicFree => 'MusicFree',
        OnlineSourceEngineType.lxMusic => 'LX',
        OnlineSourceEngineType.maccms => 'CMS',
        OnlineSourceEngineType.tvBoxRemote => 'TVBox4',
        OnlineSourceEngineType.drpyJs => 'DRPY',
        OnlineSourceEngineType.iptvLive => 'IPTV',
        OnlineSourceEngineType.podcastRss => 'RSS',
        OnlineSourceEngineType.subsonic => 'Subsonic',
        OnlineSourceEngineType.jellyfin => 'Jellyfin',
        OnlineSourceEngineType.emby => 'Emby',
        OnlineSourceEngineType.opds => 'OPDS',
        OnlineSourceEngineType.rule => '',
      };

  Future<void> _showSwitchSourceDialog() async {
    final l10n = AppLocalizations.of(context);
    final workTitle = _detail?.title ?? _activeItem.title;
    var autoTriggered = false;
    var noMoreHint = false;

    final picked = await showModernModalDialog<OnlineResultPair>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          void refreshDialog() {
            if (ctx.mounted) setDlgState(() {});
          }

          if (!autoTriggered && _availableSources.length <= 1 && !_searchedMoreOnce) {
            autoTriggered = true;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              final added = await _searchMoreMatchingSources(
                onUpdated: refreshDialog,
              );
              if (added == 0 && ctx.mounted) {
                setDlgState(() => noMoreHint = true);
              }
            });
          }

          final pal = ctx.palette;
          return ModernModalDialog(
            title: l10n.odSwitchSourceModalTitle,
            subtitle: l10n.odSwitchSourceModalSubtitle(workTitle),
            icon: AppIcons.swap,
            maxWidth: 540,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_searchingMoreSources) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: pal.accentSoft,
                      borderRadius: AppRadii.smAll,
                      border: Border.all(
                        color: pal.accent.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: ProgressRing(
                            strokeWidth: 2,
                            activeColor: pal.accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.odSwitchSourceSearchingMore,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pal.accentText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _availableSources.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final pair = _availableSources[idx];
                      final isCurrent = _isActivePair(pair);
                      final engineBadge = _engineShortBadge(pair.source.engineType);
                      final qualityBadge = _qualityBadgeFor(pair);
                      final metaParts = <String>[
                        if (pair.item.latestChapter != null &&
                            pair.item.latestChapter!.trim().isNotEmpty)
                          pair.item.latestChapter!.trim(),
                        if (pair.item.author != null &&
                            pair.item.author!.trim().isNotEmpty)
                          pair.item.author!.trim(),
                        if (pair.item.category != null &&
                            pair.item.category!.trim().isNotEmpty)
                          pair.item.category!.trim(),
                      ];
                      final metaLine = metaParts.isNotEmpty
                          ? metaParts.join(' · ')
                          : pair.item.title;
                      return GestureDetector(
                        key: Key('switch_source_option_$idx'),
                        onTap: () => Navigator.of(ctx).pop(pair),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? (pal.isDark
                                      ? pal.accent.withValues(alpha: 0.22)
                                      : pal.accentSoft)
                                  : pal.surface2,
                              borderRadius: AppRadii.smAll,
                              border: Border.all(
                                color: isCurrent
                                    ? pal.accent.withValues(alpha: 0.65)
                                    : pal.borderSubtle,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isCurrent ? AppIcons.checkCircle : AppIcons.globe,
                                  size: 16,
                                  color: isCurrent ? pal.accent : pal.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              pair.source.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: pal.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (qualityBadge != null) ...[
                                            const SizedBox(width: 6),
                                            _DetailQualityTag(
                                              label: _localizedQualityLabel(
                                                qualityBadge,
                                                l10n,
                                              ),
                                              tier: qualityBadge.tier,
                                            ),
                                          ],
                                          if (engineBadge.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 5.5,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: pal.surface1,
                                                borderRadius: AppRadii.xsAll,
                                                border: Border.all(
                                                  color: pal.borderSubtle,
                                                ),
                                              ),
                                              child: Text(
                                                engineBadge,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: pal.accentText,
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (isCurrent) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: pal.accent,
                                                borderRadius: AppRadii.fullAll,
                                              ),
                                              child: Text(
                                                l10n.odSwitchSourceCurrentBadge,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        metaLine,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: pal.textSecondary,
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
                    },
                  ),
                ),
                if (noMoreHint && !_searchingMoreSources) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.odSwitchSourceNoMoreFound,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: pal.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              ModernPillButton(
                key: const Key('switch_source_search_more_btn'),
                icon: AppIcons.search,
                label: l10n.odSwitchSourceSearchMoreBtn,
                variant: ModernButtonVariant.subtle,
                onPressed: _searchingMoreSources
                    ? null
                    : () async {
                        setDlgState(() => noMoreHint = false);
                        final added = await _searchMoreMatchingSources(
                          onUpdated: refreshDialog,
                        );
                        if (added == 0 && ctx.mounted) {
                          setDlgState(() => noMoreHint = true);
                        }
                      },
              ),
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(null),
              ),
            ],
          );
        },
      ),
    );

    if (picked != null && mounted) {
      _switchToSource(picked);
    }
  }


  Future<void> _reloadResume(String workKey) async {
    try {
      final resume = await ref
          .read(onlineReadingProgressRepositoryProvider)
          .getProgress(sourceUuid: _activeSource.uuid, workKey: workKey);
      if (!mounted) return;
      setState(() => _resumeProgress = resume);
    } catch (_) {}
  }

  Future<void> _toggleFavorite({
    required String workKey,
    required String title,
    String? author,
    String? coverUrl,
    String? summary,
    String? latestChapter,
    String? category,
  }) async {
    final l10n = AppLocalizations.of(context);
    final saved = await ref.read(onlineFavoriteRepositoryProvider).toggleFavorite(
          OnlineFavorite(
            sourceUuid: _activeSource.uuid,
            workKey: workKey,
            mediaType: _activeSource.mediaType,
            title: title,
            author: author,
            coverUrl: coverUrl,
            summary: summary,
            latestChapter: latestChapter,
            category: category,
          ),
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: saved ? l10n.onlineFavoriteAdded : l10n.onlineFavoriteAdd,
      message: saved
          ? l10n.onlineFavoriteAddedToast
          : l10n.onlineFavoriteRemovedToast,
      severity: saved ? ModernToastSeverity.success : ModernToastSeverity.info,
    );
  }

  Future<void> _openChapterAt(int index) async {
    final detail = _detail;
    if (detail == null || detail.chapters.isEmpty) return;
    await openOnlineChapter(
      context: context,
      ref: ref,
      detail: detail,
      item: _activeItem,
      index: index,
      progress: _resumeProgress,
      alternativeSources: detail.isOffline ? const [] : _availableSources,
    );
    if (mounted && identical(_detail, detail)) {
      await _reloadResume(detail.detailUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final detail = _detail;
    final workKey = detail?.detailUrl ?? _activeItem.detailUrl;
    final downloadKey = OnlineOfflineDownloadController.workKeyFor(
      _activeSource.uuid,
      workKey,
    );
    final download = ref.watch(
      onlineOfflineDownloadProvider.select((jobs) => jobs[downloadKey]),
    );
    final failedChapters = download?.failedChapters ?? const <OnlineChapter>[];
    final title = detail?.title ?? _activeItem.title;
    final author = detail?.author ?? _activeItem.author;
    final directCoverUrl = detail?.coverUrl?.trim().isNotEmpty == true
        ? detail!.coverUrl!.trim()
        : (_activeItem.coverUrl?.trim().isNotEmpty == true
              ? _activeItem.coverUrl!.trim()
              : null);
    OnlineRuleSource coverHeaderSource = _activeSource;
    final offline = detail?.isOffline == true || !_activeSource.enabled;
    String? coverUrl = offline ? null : directCoverUrl;
    if (!offline && coverUrl == null) {
      for (final alt in _availableSources) {
        final altCover = alt.item.coverUrl?.trim();
        if (altCover != null && altCover.isNotEmpty) {
          coverUrl = altCover;
          coverHeaderSource = alt.source;
          break;
        }
      }
    }
    final summary = detail?.summary ?? _activeItem.summary;
    final category = detail?.category ?? _activeItem.category;
    final isFavorite = ref
            .watch(
              onlineIsFavoriteStreamProvider(
                (sourceUuid: _activeSource.uuid, workKey: workKey),
              ),
            )
            .asData
            ?.value ??
        false;

    final resumeIdx = detail == null
        ? null
        : onlineResumeChapterIndex(detail, _resumeProgress);
    final hasResume = resumeIdx != null;
    final primaryActionLabel = hasResume
        ? switch (_activeSource.mediaType) {
            MediaType.book || MediaType.comic =>
              l10n.odResumeRead(detail!.chapters[resumeIdx].title),
            MediaType.video =>
              l10n.odResumeWatch(detail!.chapters[resumeIdx].title),
            MediaType.audio =>
              l10n.odResumePlay(detail!.chapters[resumeIdx].title),
          }
        : switch (_activeSource.mediaType) {
            MediaType.book || MediaType.comic => l10n.odActionStartRead,
            MediaType.video => l10n.odActionWatchNow,
            MediaType.audio => l10n.odActionPlayAll,
          };
    final chapterUnitLabel = switch (_activeSource.mediaType) {
      MediaType.book => l10n.odUnitBook,
      MediaType.comic => l10n.odUnitComic,
      MediaType.video => l10n.odUnitVideo,
      MediaType.audio => l10n.odUnitAudio,
    };

    final allChapters = detail?.chapters ?? const <OnlineChapter>[];
    final filterText = _filterCtrl.text.trim().toLowerCase();
    final displayedChapters = [
      for (final ch
          in _reverseChapters ? allChapters.reversed : allChapters)
        if (filterText.isEmpty || ch.title.toLowerCase().contains(filterText))
          ch,
    ];

    return SkyGlassBackground(
      child: Column(
        children: [
          CustomTitleBar(
            title: title,
            leading: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: IconButton(
                icon: Icon(AppIcons.back, size: 17, color: pal.textPrimary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(32, 10, 32, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ---- Hero Banner ----
                  Container(
                    decoration: BoxDecoration(
                      color: pal.surface1,
                      borderRadius: AppRadii.lgAll,
                      border: Border.all(color: pal.borderSubtle),
                      boxShadow: pal.restingShadow(),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        if (_coverBytes != null)
                          Positioned.fill(
                            child: Opacity(
                              opacity: pal.isDark ? 0.22 : 0.14,
                              child: ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 28,
                                  sigmaY: 28,
                                ),
                                child: Image.memory(
                                  _coverBytes!,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 148,
                                height: _activeSource.mediaType ==
                                        MediaType.audio
                                    ? 148
                                    : 204,
                                decoration: BoxDecoration(
                                  borderRadius: AppRadii.mdAll,
                                  border: Border.all(color: pal.borderSubtle),
                                  boxShadow: pal.restingShadow(),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: OnlineCoverImage(
                                  key: ValueKey(
                                    '${coverHeaderSource.uuid}::${coverUrl ?? ''}',
                                  ),
                                  url: coverUrl,
                                  headers: {
                                    'Referer': coverHeaderSource.normalizedBaseUrl,
                                    ...coverHeaderSource.headers,
                                  },
                                  mediaType: _activeSource.mediaType,
                                  iconSize: 40,
                                  onLoadedBytes: (b) {
                                    if (mounted) {
                                      setState(() => _coverBytes = b);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        _InfoBadge(
                                          icon: onlineMediaTypeIcon(
                                            _activeSource.mediaType,
                                          ),
                                          label: onlineMediaTypeLabel(
                                            _activeSource.mediaType,
                                            l10n,
                                          ),
                                          accent: true,
                                        ),
                                        _InfoBadge(
                                          icon: AppIcons.globe,
                                          label: _activeSource.name,
                                        ),
                                        if (category != null &&
                                            category.isNotEmpty)
                                          _InfoBadge(label: category),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      title,
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                        color: pal.textPrimary,
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                    if (author != null && author.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          author,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            color: pal.textSecondary,
                                          ),
                                        ),
                                      ),
                                    if (summary != null && summary.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Text(
                                          summary,
                                          maxLines: 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            height: 1.55,
                                            color: pal.textSecondary,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 18),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 8,
                                      children: [
                                        ModernPillButton(
                                          key: const Key(
                                            'online_detail_primary_cta',
                                          ),
                                          icon: AppIcons.play,
                                          label: primaryActionLabel,
                                          variant: ModernButtonVariant.primary,
                                          onPressed: allChapters.isNotEmpty
                                              ? () => _openChapterAt(
                                                    resumeIdx ?? 0,
                                                  )
                                              : null,
                                        ),
                                        ModernPillButton(
                                          key: const Key(
                                            'online_detail_favorite_btn',
                                          ),
                                          icon: isFavorite
                                              ? AppIcons.bookmarkFilled
                                              : AppIcons.bookmark,
                                          label: isFavorite
                                              ? l10n.onlineFavoriteAdded
                                              : l10n.onlineFavoriteAdd,
                                          variant: ModernButtonVariant.subtle,
                                          onPressed: () => _toggleFavorite(
                                            workKey: workKey,
                                            title: title,
                                            author: author,
                                            coverUrl: coverUrl,
                                            summary: summary,
                                            latestChapter: allChapters
                                                    .isNotEmpty
                                                ? allChapters.last.title
                                                : _activeItem.latestChapter,
                                            category: category,
                                          ),
                                        ),
                                        if (!offline &&
                                            _detail != null &&
                                            allChapters.isNotEmpty) ...[
                                          if (download != null &&
                                              download.isRunning) ...[
                                            Text(
                                              [
                                                l10n.odOfflineCacheProgress(
                                                  download.processedCount,
                                                  download.totalCount,
                                                ),
                                                if (download.totalPages > 0)
                                                  l10n.pdfPageOfTotal(
                                                    download.cachedPages,
                                                    download.totalPages,
                                                  ),
                                              ].join(' · '),
                                            ),
                                            ModernPillButton(
                                              key: const Key(
                                                'online_detail_offline_cancel_btn',
                                              ),
                                              icon: AppIcons.close,
                                              label:
                                                  l10n.odOfflineCacheCancelBtn,
                                              variant:
                                                  ModernButtonVariant.subtle,
                                              onPressed: () {
                                                ref
                                                    .read(
                                                      onlineOfflineDownloadProvider
                                                          .notifier,
                                                    )
                                                    .cancel(downloadKey);
                                                unawaited(
                                                  _refreshCachedChapterSet(
                                                    detail!,
                                                  ),
                                                );
                                              },
                                            ),
                                          ] else
                                            ModernPillButton(
                                              key: const Key(
                                                'online_detail_offline_cache_btn',
                                              ),
                                              icon: AppIcons.download,
                                              label:
                                                  _cachedChapterUrls.isNotEmpty
                                                  ? l10n.odOfflineCachedCount(
                                                      _cachedChapterUrls.length,
                                                      allChapters.length,
                                                    )
                                                  : l10n.odOfflineCacheBtn,
                                              variant:
                                                  ModernButtonVariant.subtle,
                                              onPressed: () =>
                                                  _showOfflineCacheDialog(
                                                    detail!,
                                                    resumeIdx ?? 0,
                                                  ),
                                            ),
                                        ],
                                        if (!offline) ModernPillButton(
                                          key: const Key(
                                            'online_detail_switch_source_btn',
                                          ),
                                          icon: AppIcons.swap,
                                          label: _availableSources.length > 1
                                              ? l10n.odSwitchSourceCountBtn(
                                                  _availableSources.length,
                                                )
                                              : l10n.odSwitchSourceBtn,
                                          variant: ModernButtonVariant.subtle,
                                          onPressed: _showSwitchSourceDialog,
                                        ),
                                        ModernPillButton(
                                          icon: AppIcons.refresh,
                                          label: l10n.odRefreshToc,
                                          onPressed: _loadDetail,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ---- Quick Inline Multi-Source Switcher Strip ----
                  if (!offline && _availableSources.length > 1) ...[
                    const SizedBox(height: 16),
                    Container(
                      key: const Key('online_detail_source_strip'),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(
                        color: pal.surface1,
                        borderRadius: AppRadii.mdAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                AppIcons.swap,
                                size: 14,
                                color: pal.accentText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.odAvailableSourcesTitle(
                                  _availableSources.length,
                                ),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: pal.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              if (_searchingMoreSources)
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: ProgressRing(
                                    strokeWidth: 2,
                                    activeColor: pal.accent,
                                  ),
                                )
                              else
                                ModernPillButton(
                                  key: const Key('online_detail_strip_search_more_btn'),
                                  icon: AppIcons.search,
                                  label: l10n.odSwitchSourceSearchMoreBtn,
                                  compact: true,
                                  variant: ModernButtonVariant.ghost,
                                  onPressed: () =>
                                      unawaited(_searchMoreMatchingSources()),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          DesktopHorizontalScrollView(
                            child: Row(
                              children: [
                                for (var i = 0;
                                    i < _availableSources.length;
                                    i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Builder(
                                    builder: (_) {
                                      final probedCache = ref.watch(
                                        onlineProbedQualityCacheProvider,
                                      );
                                      final pair = _availableSources[i];
                                      final qBadge = _qualityBadgeFor(
                                        pair,
                                        probedCache: probedCache,
                                      );
                                      return _SourceSwitchChip(
                                        key: Key('online_detail_source_chip_$i'),
                                        label: pair.source.name,
                                        qualityBadge: qBadge == null
                                            ? null
                                            : _localizedQualityLabel(
                                                qBadge,
                                                l10n,
                                              ),
                                        qualityTier: qBadge?.tier,
                                        subLabel: pair.item.latestChapter,
                                        selected: _isActivePair(pair),
                                        onTap: () => _switchToSource(pair),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  if (detail?.isOffline == true)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        l10n.dlOfflineOnly,
                        style: TextStyle(color: pal.textSecondary),
                      ),
                    ),
                  if (!offline &&
                      detail != null &&
                      failedChapters.isNotEmpty &&
                      download?.isRunning != true) ...[
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.odOfflineCacheFailedCount(failedChapters.length),
                        ),
                        ModernPillButton(
                          key: const Key('online_detail_offline_failed_btn'),
                          label: l10n.odOfflineCacheShowFailures,
                          variant: ModernButtonVariant.subtle,
                          onPressed: () =>
                              _showFailedDownloads(detail, failedChapters),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ---- Chapters / Episodes / Tracks Header ----
                  Row(
                    children: [
                      Text(
                        l10n.odTocHeaderCount(
                          allChapters.length,
                          chapterUnitLabel,
                        ),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: pal.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (allChapters.length > 10)
                        SizedBox(
                          width: 220,
                          height: 34,
                          child: TextBox(
                            controller: _filterCtrl,
                            maxLines: 1,
                            placeholder: l10n.odFilterChaptersPlaceholder,
                            unfocusedColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            decoration:
                                WidgetStateProperty.resolveWith((states) {
                              final focused = states.isFocused;
                              final hovered = states.isHovered;
                              return BoxDecoration(
                                color: focused
                                    ? pal.surface1
                                    : (hovered ? pal.surface3 : pal.surface2),
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(
                                  color: focused
                                      ? pal.accent.withValues(alpha: 0.55)
                                      : (hovered
                                          ? pal.borderHover
                                          : pal.borderSubtle),
                                  width: 1,
                                ),
                              );
                            }),
                            prefix: Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: Icon(
                                AppIcons.search,
                                size: 13.5,
                                color: pal.textTertiary,
                              ),
                            ),
                            suffix: _filterCtrl.text.isNotEmpty
                                ? ModernIconButton(
                                    icon: AppIcons.close,
                                    size: 24,
                                    iconSize: 12,
                                    onPressed: () {
                                      _filterCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      const SizedBox(width: 10),
                      ModernPillButton(
                        icon: AppIcons.sort,
                        label: _reverseChapters
                            ? l10n.odSortDesc
                            : l10n.odSortAsc,
                        compact: true,
                        onPressed: () => setState(
                          () => _reverseChapters = !_reverseChapters,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: ProgressRing()),
                    )
                  else if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: pal.surface1,
                        borderRadius: AppRadii.mdAll,
                        border: Border.all(
                          color: pal.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(AppIcons.warning, color: pal.danger),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                fontSize: 13,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                          ModernPillButton(
                            icon: AppIcons.swap,
                            label: l10n.odSwitchSourceTryAnotherBtn,
                            compact: true,
                            variant: ModernButtonVariant.subtle,
                            onPressed: _showSwitchSourceDialog,
                          ),
                          const SizedBox(width: 8),
                          ModernPillButton(
                            icon: AppIcons.refresh,
                            label: l10n.retry,
                            compact: true,
                            onPressed: _loadDetail,
                          ),
                        ],
                      ),
                    )
                  else if (displayedChapters.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(28),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: pal.surface1,
                        borderRadius: AppRadii.mdAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            allChapters.isEmpty
                                ? l10n.odTocEmptyRuleHint
                                : l10n.odTocEmptyFilterHint,
                            style: TextStyle(color: pal.textSecondary),
                          ),
                          if (allChapters.isEmpty) ...[
                            const SizedBox(height: 12),
                            ModernPillButton(
                              icon: AppIcons.swap,
                              label: l10n.odSwitchSourceTryAnotherBtn,
                              compact: true,
                              variant: ModernButtonVariant.subtle,
                              onPressed: _showSwitchSourceDialog,
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 280,
                        mainAxisExtent: 46,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: displayedChapters.length,
                      itemBuilder: (context, idx) {
                        final ch = displayedChapters[idx];
                        final isCached = _cachedChapterUrls.contains(ch.url);
                        return _ChapterChipTile(
                          chapter: ch,
                          isCached: isCached,
                          cacheTooltip: l10n.odOfflineCacheThisTooltip,
                          onTap: () => _openChapterAt(allChapters.indexOf(ch)),
                          onCacheOne: offline || _detail == null
                              ? null
                              : () => unawaited(
                                    _startOfflineDownload(
                                      detail: _detail!,
                                      targets: [ch],
                                    ),
                                  ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const AudioMiniPlayerBar(),
        ],
      ),
    );
  }
}

class _DetailQualityTag extends StatelessWidget {
  const _DetailQualityTag({
    required this.label,
    required this.tier,
  });

  final String label;
  final OnlineQualityTier tier;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final (Color bg, Color fg) = switch (tier) {
      OnlineQualityTier.premium => (
          pal.isDark ? const Color(0x36F59E0B) : const Color(0x24D97706),
          pal.isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
        ),
      OnlineQualityTier.high => (
          pal.isDark ? pal.accent.withValues(alpha: 0.24) : pal.accentSoft,
          pal.accentText,
        ),
      OnlineQualityTier.standard => (
          pal.surface1,
          pal.textSecondary,
        ),
      OnlineQualityTier.low => (
          pal.danger.withValues(alpha: 0.14),
          pal.danger,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.xsAll,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _SourceSwitchChip extends StatefulWidget {
  const _SourceSwitchChip({
    super.key,
    required this.label,
    this.qualityBadge,
    this.qualityTier,
    this.subLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? qualityBadge;
  final OnlineQualityTier? qualityTier;
  final String? subLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SourceSwitchChip> createState() => _SourceSwitchChipState();
}

class _SourceSwitchChipState extends State<_SourceSwitchChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final cleanSub = widget.subLabel?.trim() ?? '';
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? (pal.isDark
                    ? pal.accent.withValues(alpha: 0.24)
                    : pal.accentSoft)
                : (_hovered ? pal.surface3 : pal.surface2),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: widget.selected
                  ? pal.accent.withValues(alpha: 0.65)
                  : (_hovered ? pal.borderHover : pal.borderSubtle),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.selected) ...[
                Icon(
                  AppIcons.check,
                  size: 13,
                  color: pal.accentText,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w500,
                  color: widget.selected ? pal.accentText : pal.textPrimary,
                ),
              ),
              if (widget.qualityBadge != null &&
                  widget.qualityBadge!.isNotEmpty) ...[
                const SizedBox(width: 6),
                _DetailQualityTag(
                  label: widget.qualityBadge!,
                  tier: widget.qualityTier ?? OnlineQualityTier.high,
                ),
              ],
              if (cleanSub.isNotEmpty) ...[
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    cleanSub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color:
                          widget.selected ? pal.accentText : pal.textTertiary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({
    required this.label,
    this.icon,
    this.accent = false,
  });

  final String label;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent ? pal.accentSoft : pal.surface2,
        borderRadius: AppRadii.fullAll,
        border: Border.all(
          color: accent ? pal.accent.withValues(alpha: 0.38) : pal.borderSubtle,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 12.5,
              color: accent ? pal.accentText : pal.textSecondary,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: accent ? pal.accentText : pal.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterChipTile extends StatefulWidget {
  const _ChapterChipTile({
    required this.chapter,
    required this.onTap,
    this.isCached = false,
    this.cacheTooltip,
    this.onCacheOne,
  });

  final OnlineChapter chapter;
  final VoidCallback onTap;
  final bool isCached;
  final String? cacheTooltip;
  final VoidCallback? onCacheOne;

  @override
  State<_ChapterChipTile> createState() => _ChapterChipTileState();
}

class _ChapterChipTileState extends State<_ChapterChipTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.only(left: 12, right: 8),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: _hovered ? pal.surface2 : pal.surface1,
            borderRadius: AppRadii.smAll,
            border: Border.all(
              color: _hovered
                  ? pal.accent.withValues(alpha: 0.45)
                  : pal.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              Text(
                '${widget.chapter.index + 1}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _hovered ? pal.accent : pal.textTertiary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: _hovered ? pal.accentText : pal.textPrimary,
                  ),
                ),
              ),
              if (widget.isCached)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    AppIcons.checkCircle,
                    size: 14,
                    color: pal.success,
                  ),
                )
              else if (_hovered && widget.onCacheOne != null)
                Tooltip(
                  message: widget.cacheTooltip ?? '',
                  child: GestureDetector(
                    key: Key('chapter_quick_cache_${widget.chapter.index}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onCacheOne,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        AppIcons.download,
                        size: 14,
                        color: pal.accent,
                      ),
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
