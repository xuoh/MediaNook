import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/library/continue_history.dart';
import '../../../../application/library/home_dashboard_provider.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/sources/sources_controller.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_reading_progress.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/media_item_context_menu.dart';
import '../../widgets/media_poster_card.dart';
import '../../widgets/modern_ui.dart';
import '../library/video_collection_page.dart';
import '../online/online_cover_image.dart';

/// Content-first v2.0 Home Dashboard:
/// - Editorial greeting + compact refresh & segmented grid/list switcher
/// - Compact tinted category stat pills (Books · Comics · Videos)
/// - Wide blurred-backdrop "Continue" shelf across all media types
/// - "Recently Added" borderless poster shelf
class HomePage extends ConsumerWidget {
  const HomePage({
    super.key,
    required this.onNavigateToBooks,
    required this.onNavigateToComics,
    required this.onNavigateToVideos,
    this.onNavigateToAudios,
    this.onNavigateToRecent,
    this.onNavigateToRecentAdded,
    required this.onNavigateToSources,
    required this.onOpenItem,
    this.onContinueItem,
    this.onContinueOnlineItem,
  });

  final VoidCallback onNavigateToBooks;
  final VoidCallback onNavigateToComics;
  final VoidCallback onNavigateToVideos;
  final VoidCallback? onNavigateToAudios;
  final VoidCallback? onNavigateToRecent;
  final VoidCallback? onNavigateToRecentAdded;
  final VoidCallback onNavigateToSources;
  final ValueChanged<MediaItemWithProgress> onOpenItem;
  final ValueChanged<MediaItemWithProgress>? onContinueItem;
  final ValueChanged<OnlineReadingProgress>? onContinueOnlineItem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final dashboardAsync = ref.watch(homeDashboardProvider);
    final viewMode = ref.watch(homeViewModeProvider);
    final scanState = ref.watch(scanControllerProvider);

    final data = dashboardAsync.asData?.value;
    final openLocal = onContinueItem ?? onOpenItem;
    final openOnline = onContinueOnlineItem;
    final onlineHistory = openOnline == null
        ? const <OnlineReadingProgress>[]
        : ref.watch(onlineRecentHistoryStreamProvider(null)).asData?.value ??
              const <OnlineReadingProgress>[];
    final enabledSourceIds = onlineHistory.isEmpty
        ? const <String>{}
        : ref
                  .watch(onlineSourcesStreamProvider(null))
                  .asData
                  ?.value
                  .where((source) => source.enabled)
                  .map((source) => source.uuid)
                  .toSet() ??
              const <String>{};
    final dismissed =
        ref.watch(dismissedContinueProvider).asData?.value ??
        const <String, int>{};
    void dismiss(String key, DateTime time) {
      ref.read(continueHistoryProvider).dismiss(key, time);
    }
    final recent = data?.recentlyRead ?? const <MediaItemWithProgress>[];
    final cards = [
      for (final entry in recent.where((e) => localContinueVisible(e, dismissed)).take(12))
        (
          date:
              entry.progress?.lastReadAt ??
              entry.item.lastOpenedAt ??
              entry.item.createdAt,
          card: _ContinueHeroCard(
            key: ValueKey('home_continue_local_${entry.item.uuid}'),
            title: entry.item.title,
            mediaType: entry.item.mediaType,
            progressRatio: entry.progress?.progressRatio ?? 0,
            coverCacheKey: entry.item.coverCacheKey,
            local: entry,
            onTap: () => openLocal(entry),
            onSecondaryTapUp: (details) => showMediaItemContextMenu(
              context: context,
              ref: ref,
              entry: entry,
              globalPosition: details.globalPosition,
              onOpen: () => openLocal(entry),
              extraAction: (
                icon: AppIcons.close,
                label: l10n.continueHide,
                onPressed: () => dismiss('local.${entry.item.uuid}',
                  entry.progress?.lastReadAt ?? entry.item.lastOpenedAt!),
              ),
            ),
          ),
        ),
      if (openOnline != null)
        for (final entry in onlineHistory.where((p) => onlineContinueVisible(p, dismissed)).take(12))
          (
            date: entry.lastReadAt,
            card: _ContinueHeroCard(
              key: ValueKey('home_continue_online_${entry.uuid}'),
              title: entry.workTitle.isEmpty ? entry.workKey : entry.workTitle,
              mediaType: entry.mediaType,
              progressRatio: entry.progressRatio,
              onlineCoverUrl: enabledSourceIds.contains(entry.sourceUuid)
                  ? entry.coverUrl
                  : null,
              online: entry,
              onTap: () => openOnline(entry),
              onSecondaryTapUp: (event) => showContinueMenu(
                context, event.globalPosition, () => openOnline(entry),
                () => dismiss('online.${entry.uuid}', entry.lastReadAt),
              ),
            ),
          ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    final continueCards = [for (final entry in cards.take(12)) entry.card];

    return CustomScrollView(
      slivers: [
        // ---- Editorial Greeting + Controls ----
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 10, 32, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.homeGreeting,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: pal.textPrimary,
                          letterSpacing: -0.55,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.homeSubtitle,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                ModernPillButton(
                  icon: AppIcons.refresh,
                  loading: scanState.isScanning,
                  tooltip:
                      scanState.isScanning ? l10n.scanning : l10n.refreshScan,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: scanState.isScanning
                      ? null
                      : () async {
                          final res = await ref
                              .read(scanControllerProvider.notifier)
                              .scanAll();
                          if (!context.mounted || res == null) return;
                          showModernToast(
                            context,
                            title: l10n.scanComplete,
                            message: l10n.scanSummary(
                              res.added,
                              res.updated,
                              res.removed,
                            ),
                            severity: ModernToastSeverity.success,
                          );
                        },
                ),
                const SizedBox(width: 10),
                ModernSegmentedControl<LibraryViewMode>(
                  value: viewMode,
                  compact: true,
                  iconOnly: true,
                  onChanged: (m) =>
                      ref.read(homeViewModeProvider.notifier).setMode(m),
                  options: [
                    ModernOption(
                      value: LibraryViewMode.grid,
                      label: l10n.viewGrid,
                      icon: AppIcons.grid,
                      tooltip: l10n.viewGrid,
                    ),
                    ModernOption(
                      value: LibraryViewMode.list,
                      label: l10n.viewList,
                      icon: AppIcons.list,
                      tooltip: l10n.viewList,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // ---- Compact Category Stat Pills ----
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 26),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                _CategoryStatPill(
                  icon: AppIcons.bookFilled,
                  title: l10n.navBooks,
                  subtitle: l10n.totalBooksCount(data?.bookCount ?? 0),
                  tint: const Color(0xFF3B82F6),
                  onTap: onNavigateToBooks,
                ),
                _CategoryStatPill(
                  icon: AppIcons.comicFilled,
                  title: l10n.navComics,
                  subtitle: l10n.totalComicsCount(data?.comicCount ?? 0),
                  tint: const Color(0xFF8B5CF6),
                  onTap: onNavigateToComics,
                ),
                _CategoryStatPill(
                  icon: AppIcons.videoFilled,
                  title: l10n.navVideos,
                  subtitle: l10n.totalVideosCount(data?.videoCount ?? 0),
                  tint: const Color(0xFFF59E0B),
                  onTap: onNavigateToVideos,
                ),
                if (onNavigateToAudios != null)
                  _CategoryStatPill(
                    icon: AppIcons.audioFilled,
                    title: l10n.navAudio,
                    subtitle: l10n.totalAudiosCount(data?.audioCount ?? 0),
                    tint: const Color(0xFF10B981),
                    onTap: onNavigateToAudios!,
                  ),
              ],
            ),
          ),
        ),

        // ---- Hero "Continue" Shelf (when recently read items exist) ----
        if (continueCards.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
              child: ModernSectionHeader(
                title: l10n.homeContinueSection,
                count: continueCards.length,
                trailing: onNavigateToRecent != null
                    ? ModernPillButton(
                        key: const Key('home_continue_view_more'),
                        label: l10n.viewMore,
                        trailing: Icon(
                          AppIcons.chevronRight,
                          size: 14,
                          color: pal.textSecondary,
                        ),
                        compact: true,
                        variant: ModernButtonVariant.ghost,
                        onPressed: onNavigateToRecent,
                      )
                    : null,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _ContinueCarouselStrip(items: continueCards),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],

        // ---- Recently Added Section Header ----
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
            child: ModernSectionHeader(
              title: l10n.recentlyAdded,
              count: data?.fullRecentlyAdded.length,
              trailing: (data != null && data.recentlyAdded.isNotEmpty)
                  ? ModernPillButton(
                      key: const Key('home_recent_added_view_more'),
                      label: l10n.viewMore,
                      trailing: Icon(
                        AppIcons.chevronRight,
                        size: 14,
                        color: pal.textSecondary,
                      ),
                      compact: true,
                      variant: ModernButtonVariant.ghost,
                      onPressed: () {
                        if (onNavigateToRecentAdded != null) {
                          onNavigateToRecentAdded!();
                          return;
                        }
                        switch (data.recentlyAdded.first.item.mediaType) {
                          case MediaType.book:
                            onNavigateToBooks();
                          case MediaType.comic:
                            onNavigateToComics();
                          case MediaType.video:
                            onNavigateToVideos();
                          case MediaType.audio:
                            (onNavigateToAudios ?? onNavigateToBooks)();
                        }
                      },
                    )
                  : null,
            ),
          ),
        ),

        // ---- Recently Added Content (Skeleton / Empty / Grid / List) ----
        if (dashboardAsync.hasError && data == null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              icon: AppIcons.sources,
              title: l10n.errorLoadContent(''),
              subtitle: dashboardAsync.error.toString(),
              actionLabel: l10n.refreshScan,
              onAction: () => retryHomeDashboard(ref),
            ),
          )
        else if (dashboardAsync.isLoading && data == null)
          const SliverToBoxAdapter(child: ModernPosterGridSkeleton(count: 10))
        else if (data == null || data.recentlyAdded.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              icon: AppIcons.sources,
              title: l10n.emptyLibraryTitle,
              subtitle: l10n.emptyLibrarySubtitle,
              actionLabel: l10n.goToSources,
              onAction: onNavigateToSources,
            ),
          )
        else if (viewMode == LibraryViewMode.list)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            sliver: SliverList.separated(
              itemCount: data.recentlyAdded.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = data.recentlyAdded[index];
                return MediaListTileCard(
                  entry: entry,
                  onTap: () => onOpenItem(entry),
                  onSecondaryTapUp: (details) => showMediaItemContextMenu(
                    context: context,
                    ref: ref,
                    entry: entry,
                    globalPosition: details.globalPosition,
                    onOpen: () => onOpenItem(entry),
                  ),
                );
              },
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 36),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final count = (constraints.crossAxisExtent / 176.0)
                    .floor()
                    .clamp(2, 8);
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: count,
                    crossAxisSpacing: 20,
                    mainAxisSpacing: 24,
                    childAspectRatio: 0.59,
                  ),
                  itemCount: data.recentlyAdded.length,
                  itemBuilder: (context, index) {
                    final entry = data.recentlyAdded[index];
                    return MediaPosterCard(
                      entry: entry,
                      onTap: () => onOpenItem(entry),
                      onSecondaryTapUp: (details) => showMediaItemContextMenu(
                        context: context,
                        ref: ref,
                        entry: entry,
                        globalPosition: details.globalPosition,
                        onOpen: () => onOpenItem(entry),
                      ),
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

class _CategoryStatPill extends StatefulWidget {
  const _CategoryStatPill({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final VoidCallback onTap;

  @override
  State<_CategoryStatPill> createState() => _CategoryStatPillState();
}

class _CategoryStatPillState extends State<_CategoryStatPill> {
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
          curve: AppDurations.curve,
          padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
          decoration: BoxDecoration(
            color: _hovered ? pal.surface3 : pal.surface1,
            borderRadius: AppRadii.mdAll,
            border: Border.all(
              color: _hovered
                  ? widget.tint.withValues(alpha: 0.40)
                  : pal.borderSubtle,
            ),
            boxShadow: _hovered ? pal.restingShadow(tint: widget.tint) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: widget.tint.withValues(alpha: pal.isDark ? 0.18 : 0.12),
                  borderRadius: AppRadii.smAll,
                ),
                child: Icon(widget.icon, size: 18, color: widget.tint),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: pal.textSecondary,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Icon(
                AppIcons.chevronRight,
                size: 14,
                color: _hovered ? widget.tint : pal.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContinueHeroCard extends ConsumerStatefulWidget {
  const _ContinueHeroCard({
    super.key,
    required this.title,
    required this.mediaType,
    required this.progressRatio,
    required this.onTap,
    this.coverCacheKey,
    this.onlineCoverUrl,
    this.local,
    this.online,
    this.onSecondaryTapUp,
  });

  final String title;
  final MediaType mediaType;
  final double progressRatio;
  final String? coverCacheKey;
  final String? onlineCoverUrl;
  final MediaItemWithProgress? local;
  final OnlineReadingProgress? online;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  ConsumerState<_ContinueHeroCard> createState() => _ContinueHeroCardState();
}

class _ContinueHeroCardState extends ConsumerState<_ContinueHeroCard> {
  static String _time(int ms) {
    final d = Duration(milliseconds: ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return [
      if (d.inHours > 0) d.inHours.toString(),
      two(d.inMinutes % 60),
      two(d.inSeconds % 60),
    ].join(':');
  }

  String _resumeDetail(AppLocalizations l) {
    final local = widget.local;
    final p = local?.progress;
    final online = widget.online;
    if (p == null && online == null) return '';
    final index = online?.chapterIndex ?? p?.pageIndex ?? 0;
    final page = (online?.pageIndex ?? p?.pageIndex ?? 0) + 1;
    final count = online?.totalPages ?? p?.totalPages ?? 0;
    final clock = online == null
        ? PlaybackClock.fromLocator(p?.locatorJson)
        : PlaybackClock(online.positionMs, online.durationMs);
    final parts = <String>[];
    final isVideo = widget.mediaType == MediaType.video;
    final episodes = local != null && (p?.chapterUuid != null || isVideo)
        ? ref.watch(itemChaptersProvider(local.item.uuid)).asData?.value
        : null;
    final ch = episodes?.where((c) => c.uuid == p?.chapterUuid).firstOrNull;
    final title = (online?.chapterTitle ?? ch?.title ?? '').trim();
    if (isVideo || widget.mediaType == MediaType.audio) {
      final series = local != null
          ? local.item.subType == MediaSubType.videoCollection
          : count > 1;
      if (isVideo && series) {
        final episode = local != null && episodes != null
            ? VideoCollectionPage.episodeLabel(
                local,
                episodes,
                l,
                next: clock.finished,
              )
            : null;
        if (clock.finished) {
          return '${l.continueNext} · ${episode ?? l.continueEpisode(index + 2)}';
        }
        parts.add(
          episode ??
              (online != null && title.isNotEmpty
                  ? title
                  : l.continueEpisode(index + 1)),
        );
      }
      if (!isVideo) {
        final artist = local?.item.author ?? online?.author;
        if (title.isNotEmpty && title != widget.title) {
          parts.add(title);
        }
        if (artist != null && artist.isNotEmpty && artist != title) {
          parts.add(artist);
        } else if (parts.isEmpty && count > 1) {
          parts.add(l.continueTrack(index + 1));
        }
      }
      if (clock.position > 0) parts.add(_time(clock.position));
      if (isVideo && !series && clock.duration > clock.position) {
        parts.add(l.continueLeft(_time(clock.duration - clock.position)));
      }
    } else if (widget.mediaType == MediaType.comic ||
        local?.item.subType == MediaSubType.pdf) {
      if (title.isNotEmpty && title != widget.title) parts.add(title);
      if (count > 0) parts.add(l.continuePage(page, count));
    } else {
      parts.add(title.isNotEmpty ? title : l.readerChapterNumber(index + 1));
      final fraction = online?.scrollFraction ?? p?.scrollFraction ?? 0;
      parts.add(l.continueChapter((fraction.clamp(0, 1) * 100).round()));
    }
    return parts.join(' · ');
  }

  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final l10n = AppLocalizations.of(context);
    final ratio = widget.progressRatio.clamp(0.0, 1.0);
    final pct = (ratio * 100).round();

    final coverBytes = widget.coverCacheKey != null
        ? ref.watch(coverBytesProvider(widget.coverCacheKey!)).asData?.value
        : null;

    final (IconData typeIcon, Color accentTint) = switch (widget.mediaType) {
      MediaType.book => (AppIcons.bookFilled, const Color(0xFF3B82F6)),
      MediaType.comic => (AppIcons.comicFilled, const Color(0xFF8B5CF6)),
      MediaType.video => (AppIcons.videoFilled, const Color(0xFFF59E0B)),
      MediaType.audio => (AppIcons.audioFilled, const Color(0xFF10B981)),
    };

    final detail = _resumeDetail(l10n);
    final resumeLabel = detail.isNotEmpty
        ? detail
        : [l10n.homeContinueResume, if (pct > 0) '$pct%'].join(' · ');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: AnimatedScale(
          scale: _hovered ? 1.018 : 1.0,
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppDurations.curve,
            width: 326,
            decoration: BoxDecoration(
              borderRadius: AppRadii.lgAll,
              boxShadow: _hovered
                  ? pal.hoverShadow(tint: accentTint)
                  : pal.restingShadow(),
            ),
            child: ClipRRect(
              borderRadius: AppRadii.lgAll,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Soft blurred cover color wash
                  if (coverBytes != null)
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: Image.memory(
                        coverBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        cacheWidth: 96,
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accentTint.withValues(alpha: pal.isDark ? 0.25 : 0.16),
                            pal.surface1,
                          ],
                        ),
                      ),
                    ),

                  // Readability veil
                  Container(
                    decoration: BoxDecoration(
                      color: pal.isDark
                          ? const Color(0xFF151822).withValues(alpha: 0.76)
                          : Colors.white.withValues(alpha: 0.78),
                      borderRadius: AppRadii.lgAll,
                      border: Border.all(
                        color: _hovered ? pal.borderHover : pal.borderSubtle,
                      ),
                    ),
                  ),

                  // Foreground layout
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        // Cover thumbnail
                        _ContinueThumb(
                          bytes: coverBytes,
                          onlineUrl: widget.onlineCoverUrl,
                          mediaType: widget.mediaType,
                          fallbackIcon: typeIcon,
                          tint: accentTint,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: pal.textPrimary,
                                  height: 1.25,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                resumeLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: pal.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: AppRadii.fullAll,
                                child: SizedBox(
                                  height: 4,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Container(
                                        color: pal.isDark
                                            ? Colors.white.withValues(alpha: 0.12)
                                            : Colors.black.withValues(alpha: 0.08),
                                      ),
                                      FractionallySizedBox(
                                        alignment: Alignment.centerLeft,
                                        widthFactor: ratio,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: pal.accent,
                                            borderRadius: AppRadii.fullAll,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        AnimatedContainer(
                          duration: AppDurations.fast,
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _hovered
                                ? pal.accent
                                : (pal.isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : Colors.black.withValues(alpha: 0.06)),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            AppIcons.play,
                            size: 16,
                            color: _hovered ? Colors.white : pal.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueThumb extends StatelessWidget {
  const _ContinueThumb({
    required this.bytes,
    required this.onlineUrl,
    required this.mediaType,
    required this.fallbackIcon,
    required this.tint,
  });

  final Uint8List? bytes;
  final String? onlineUrl;
  final MediaType mediaType;
  final IconData fallbackIcon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      width: 66,
      height: 96,
      decoration: BoxDecoration(
        borderRadius: AppRadii.smAll,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pal.isDark ? 0.35 : 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadii.smAll,
        child: bytes != null
            ? Image.memory(
                bytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: 160,
              )
            : onlineUrl?.isNotEmpty == true
            ? OnlineCoverImage(url: onlineUrl, mediaType: mediaType)
            : Container(
                color: tint.withValues(alpha: pal.isDark ? 0.22 : 0.14),
                alignment: Alignment.center,
                child: Icon(fallbackIcon, size: 24, color: tint),
              ),
      ),
    );
  }
}

class _ContinueCarouselStrip extends StatelessWidget {
  const _ContinueCarouselStrip({required this.items});

  final List<_ContinueHeroCard> items;

  @override
  Widget build(BuildContext context) {
    return DesktopHorizontalScrollView.builder(
      height: 144,
      minStep: 342,
      scrollKey: const Key('home_continue_list'),
      leftArrowKey: const Key('home_continue_scroll_left'),
      rightArrowKey: const Key('home_continue_scroll_right'),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 2),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 16),
      itemBuilder: (_, index) => items[index],
    );
  }
}
