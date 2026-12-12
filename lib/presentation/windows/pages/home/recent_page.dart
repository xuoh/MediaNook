import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/library/home_dashboard_provider.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_reading_progress.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/media_item_context_menu.dart';
import '../../widgets/media_poster_card.dart';
import '../../widgets/modern_ui.dart';
import '../online/online_cover_image.dart';
import '../online/online_detail_page.dart';
import '../online/online_history_batch_bar.dart';
import '../online/online_source_manager_dialog.dart';

enum RecentPageScope { localRead, recentlyAdded, online }

/// Dedicated "Recent" hub accessible from the left navigation bar and Home
/// "View More" actions, supporting local recently read history, full cross-media
/// recently added additions, and online history across all four media types.
class RecentPage extends ConsumerStatefulWidget {
  const RecentPage({
    super.key,
    required this.onOpenItem,
    this.onContinueItem,
    this.onContinueOnlineItem,
    required this.onGoToHome,
    this.initialScope = RecentPageScope.localRead,
  });

  final ValueChanged<MediaItemWithProgress> onOpenItem;
  final ValueChanged<MediaItemWithProgress>? onContinueItem;
  final ValueChanged<OnlineReadingProgress>? onContinueOnlineItem;
  final VoidCallback onGoToHome;
  final RecentPageScope initialScope;

  @override
  ConsumerState<RecentPage> createState() => _RecentPageState();
}

class _RecentPageState extends ConsumerState<RecentPage> {
  late RecentPageScope _scope = widget.initialScope;
  MediaType? _addedTypeFilter;
  bool _onlineSelectionMode = false;
  final Set<String> _selectedOnlineKeys = <String>{};

  @override
  void didUpdateWidget(covariant RecentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialScope != widget.initialScope) {
      _scope = widget.initialScope;
      _onlineSelectionMode = false;
      _selectedOnlineKeys.clear();
    }
  }

  void _toggleOnlineSelectionMode() {
    setState(() {
      _onlineSelectionMode = !_onlineSelectionMode;
      if (!_onlineSelectionMode) {
        _selectedOnlineKeys.clear();
      }
    });
  }

  void _toggleOnlineItemSelected(String key) {
    setState(() {
      if (_selectedOnlineKeys.contains(key)) {
        _selectedOnlineKeys.remove(key);
      } else {
        _selectedOnlineKeys.add(key);
      }
    });
  }

  Future<void> _confirmDeleteSelectedOnline(
    BuildContext context,
    List<OnlineReadingProgress> visibleItems,
  ) async {
    final targets = visibleItems
        .where((e) => _selectedOnlineKeys.contains(onlineHistoryCompositeKey(e)))
        .toList();
    if (targets.isEmpty) return;
    final confirmed =
        await confirmDeleteSelectedOnlineHistory(context, targets.length);
    if (!confirmed || !context.mounted) return;
    final deleted = await ref
        .read(onlineReadingProgressRepositoryProvider)
        .clearProgressBatch([
      for (final item in targets)
        (sourceUuid: item.sourceUuid, workKey: item.workKey),
    ]);
    if (!mounted || !context.mounted) return;
    setState(() {
      _selectedOnlineKeys.clear();
      _onlineSelectionMode = false;
    });
    final l10n = AppLocalizations.of(context);
    showModernToast(
      context,
      title: l10n.onlineSectionHistory,
      message: l10n.onlineHistoryDeletedSelectedToast(
        deleted > 0 ? deleted : targets.length,
      ),
      severity: ModernToastSeverity.success,
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final isOnline = _scope == RecentPageScope.online;
    final confirmed = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: isOnline
            ? l10n.onlineHistoryClearConfirmTitle
            : l10n.clearRecentlyRead,
        icon: AppIcons.delete,
        maxWidth: 410,
        content: Text(
          isOnline
              ? l10n.onlineHistoryClearConfirmBody
              : l10n.thisClearsTheRecentlyReadList,
          style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.subtle,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ModernPillButton(
            label: l10n.clear,
            variant: ModernButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (isOnline) {
      await ref.read(onlineReadingProgressRepositoryProvider).clearAllProgress();
      if (mounted) {
        setState(() {
          _onlineSelectionMode = false;
          _selectedOnlineKeys.clear();
        });
      }
      if (!context.mounted) return;
      showModernToast(
        context,
        title: l10n.onlineHistoryClearAll,
        message: l10n.onlineHistoryClearedToast,
        severity: ModernToastSeverity.success,
      );
    } else {
      await ref.read(mediaLibraryRepositoryProvider).clearRecentHistory();
    }
  }

  Future<void> _openOnlineEntry(
    OnlineReadingProgress progress,
    Map<String, OnlineRuleSource> sourceMap,
  ) async {
    final continueOnline = widget.onContinueOnlineItem;
    if (continueOnline != null) {
      continueOnline(progress);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final src = sourceMap[progress.sourceUuid];
    if (src == null) {
      showModernToast(
        context,
        title: l10n.recentSourceOnline,
        message: l10n.onlineSourceMissingToast,
        severity: ModernToastSeverity.warning,
      );
      return;
    }
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OnlineDetailPage(
          source: src,
          item: progress.toSearchResult(sourceName: src.name),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final dashboardAsync = ref.watch(homeDashboardProvider);
    final onlineHistoryAsync =
        ref.watch(onlineRecentHistoryStreamProvider(null));
    final allSources =
        ref.watch(onlineSourcesStreamProvider(null)).asData?.value ??
            const <OnlineRuleSource>[];
    final sourceMap = {for (final s in allSources) s.uuid: s};

    final localCount = dashboardAsync.asData?.value.recentlyRead.length ?? 0;
    final addedAll = dashboardAsync.asData?.value.fullRecentlyAdded ??
        const <MediaItemWithProgress>[];
    final onlineItems =
        onlineHistoryAsync.asData?.value ?? const <OnlineReadingProgress>[];
    final visibleOnlineKeys = {
      for (final item in onlineItems) onlineHistoryCompositeKey(item),
    };
    final activeSelectedOnlineKeys =
        _selectedOnlineKeys.intersection(visibleOnlineKeys);
    final canClear = (_scope == RecentPageScope.localRead && localCount > 0) ||
        (_scope == RecentPageScope.online && onlineItems.isNotEmpty);
    final headerTitle = switch (_scope) {
      RecentPageScope.localRead => l10n.recentlyRead,
      RecentPageScope.recentlyAdded => l10n.recentlyAdded,
      RecentPageScope.online => l10n.recentSourceOnline,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 14),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    headerTitle,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: pal.textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                  ModernSegmentedControl<RecentPageScope>(
                    key: const Key('recent_scope_segmented'),
                    value: _scope,
                    compact: true,
                    onChanged: (s) => setState(() {
                      _scope = s;
                      if (s != RecentPageScope.online) {
                        _onlineSelectionMode = false;
                        _selectedOnlineKeys.clear();
                      }
                    }),
                    options: [
                      ModernOption(
                        value: RecentPageScope.localRead,
                        label: localCount > 0
                            ? '${l10n.recentSourceLocal} ($localCount)'
                            : l10n.recentSourceLocal,
                        icon: AppIcons.history,
                      ),
                      ModernOption(
                        value: RecentPageScope.recentlyAdded,
                        label: addedAll.isNotEmpty
                            ? '${l10n.recentlyAdded} (${addedAll.length})'
                            : l10n.recentlyAdded,
                        icon: AppIcons.sparkles,
                      ),
                      ModernOption(
                        value: RecentPageScope.online,
                        label: onlineItems.isNotEmpty
                            ? '${l10n.recentSourceOnline} (${onlineItems.length})'
                            : l10n.recentSourceOnline,
                        icon: AppIcons.globe,
                      ),
                    ],
                  ),
                ],
              ),
              if (canClear)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_scope == RecentPageScope.online)
                      ModernPillButton(
                        key: const Key('recent_online_select_delete_btn'),
                        icon: _onlineSelectionMode
                            ? AppIcons.close
                            : AppIcons.checkboxMultiple,
                        label: _onlineSelectionMode
                            ? l10n.cancel
                            : l10n.onlineHistorySelectDeleteBtn,
                        compact: true,
                        variant: _onlineSelectionMode
                            ? ModernButtonVariant.primary
                            : ModernButtonVariant.subtle,
                        onPressed: _toggleOnlineSelectionMode,
                      ),
                    ModernPillButton(
                      key: const Key('recent_online_clear_all_btn'),
                      icon: AppIcons.delete,
                      label: _scope == RecentPageScope.online
                          ? l10n.onlineHistoryClearAll
                          : l10n.clearHistory,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () => _confirmClearAll(context),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (_scope == RecentPageScope.online &&
            _onlineSelectionMode &&
            onlineItems.isNotEmpty)
          OnlineHistoryBatchBar(
            selectedCount: activeSelectedOnlineKeys.length,
            totalCount: onlineItems.length,
            onSelectAll: () => setState(() {
              _selectedOnlineKeys
                ..clear()
                ..addAll(visibleOnlineKeys);
            }),
            onClearSelection: () => setState(() => _selectedOnlineKeys.clear()),
            onDeleteSelected: () =>
                _confirmDeleteSelectedOnline(context, onlineItems),
            onExit: _toggleOnlineSelectionMode,
          ),
        if (_scope == RecentPageScope.recentlyAdded)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
            child: DesktopHorizontalScrollView(
              arrowSize: 28,
              arrowInset: 2,
              fadeWidth: 32,
              minStep: 200,
              wheelWithoutShift: true,
              child: ModernSegmentedControl<MediaType?>(
                key: const Key('recent_added_type_filter'),
                value: _addedTypeFilter,
                compact: true,
                onChanged: (t) => setState(() => _addedTypeFilter = t),
                options: [
                  ModernOption<MediaType?>(
                    value: null,
                    label: '${l10n.all} (${addedAll.length})',
                  ),
                  ModernOption<MediaType?>(
                    value: MediaType.book,
                    icon: AppIcons.book,
                    label:
                        '${l10n.mediaTypeBook} (${addedAll.where((e) => e.item.mediaType == MediaType.book).length})',
                  ),
                  ModernOption<MediaType?>(
                    value: MediaType.comic,
                    icon: AppIcons.comic,
                    label:
                        '${l10n.mediaTypeComic} (${addedAll.where((e) => e.item.mediaType == MediaType.comic).length})',
                  ),
                  ModernOption<MediaType?>(
                    value: MediaType.video,
                    icon: AppIcons.video,
                    label:
                        '${l10n.mediaTypeVideo} (${addedAll.where((e) => e.item.mediaType == MediaType.video).length})',
                  ),
                  ModernOption<MediaType?>(
                    value: MediaType.audio,
                    icon: AppIcons.audio,
                    label:
                        '${l10n.mediaTypeAudio} (${addedAll.where((e) => e.item.mediaType == MediaType.audio).length})',
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: switch (_scope) {
            RecentPageScope.online => _buildOnlineHistoryBody(
                context,
                pal,
                l10n,
                onlineItems,
                sourceMap,
                activeSelectedOnlineKeys,
              ),
            RecentPageScope.recentlyAdded => dashboardAsync.when(
                loading: () => const ModernPosterGridSkeleton(count: 10),
                error: (e, _) =>
                    Center(child: Text(l10n.errorLoadContent('$e'))),
                data: (data) {
                  final items = _addedTypeFilter == null
                      ? data.fullRecentlyAdded
                      : data.fullRecentlyAdded
                          .where((e) => e.item.mediaType == _addedTypeFilter)
                          .toList();
                  if (items.isEmpty) {
                    return EmptyStateView(
                      icon: AppIcons.sparkles,
                      title: l10n.recentlyAdded,
                      subtitle: l10n.noRecentItems,
                      actionLabel: l10n.navHome,
                      onAction: widget.onGoToHome,
                    );
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final count =
                          (constraints.maxWidth / 176.0).floor().clamp(2, 8);
                      return GridView.builder(
                        key: const Key('recent_added_grid'),
                        padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: count,
                          crossAxisSpacing: 20,
                          mainAxisSpacing: 24,
                          childAspectRatio: 0.59,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final entry = items[index];
                          return MediaPosterCard(
                            entry: entry,
                            onTap: () => widget.onOpenItem(entry),
                            onSecondaryTapUp: (details) {
                              showMediaItemContextMenu(
                                context: context,
                                ref: ref,
                                entry: entry,
                                globalPosition: details.globalPosition,
                                onOpen: () => widget.onOpenItem(entry),
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
            RecentPageScope.localRead => dashboardAsync.when(
                loading: () => const ModernPosterGridSkeleton(count: 10),
                error: (e, _) =>
                    Center(child: Text(l10n.errorLoadContent('$e'))),
                data: (data) {
                  if (data.recentlyRead.isEmpty) {
                    return EmptyStateView(
                      icon: AppIcons.history,
                      title: l10n.recentlyRead,
                      subtitle: l10n.noRecentItems,
                      actionLabel: l10n.navHome,
                      onAction: widget.onGoToHome,
                    );
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final count =
                          (constraints.maxWidth / 176.0).floor().clamp(2, 8);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: count,
                          crossAxisSpacing: 20,
                          mainAxisSpacing: 24,
                          childAspectRatio: 0.59,
                        ),
                        itemCount: data.recentlyRead.length,
                        itemBuilder: (context, index) {
                          final entry = data.recentlyRead[index];
                          return MediaPosterCard(
                            entry: entry,
                            onTap: () => (widget.onContinueItem ?? widget.onOpenItem)(entry),
                            onSecondaryTapUp: (details) {
                              showMediaItemContextMenu(
                                context: context,
                                ref: ref,
                                entry: entry,
                                globalPosition: details.globalPosition,
                                onOpen: () => (widget.onContinueItem ?? widget.onOpenItem)(entry),
                                extraAction: (
                                  icon: AppIcons.delete,
                                  label: l10n.removeFromRecent,
                                  onPressed: () {
                                    ref
                                        .read(mediaLibraryRepositoryProvider)
                                        .clearRecentHistory(
                                          mediaItemUuid: entry.item.uuid,
                                        );
                                  },
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
          },
        ),
      ],
    );
  }

  Widget _buildOnlineHistoryBody(
    BuildContext context,
    AppPalette pal,
    AppLocalizations l10n,
    List<OnlineReadingProgress> items,
    Map<String, OnlineRuleSource> sourceMap,
    Set<String> selectedKeys,
  ) {
    if (items.isEmpty) {
      return EmptyStateView(
        icon: AppIcons.globe,
        title: l10n.onlineHistoryEmptyTitle,
        subtitle: l10n.onlineHistoryEmptySubtitle,
      );
    }

    return GridView.builder(
      key: const Key('recent_online_history_grid'),
      padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 224,
        childAspectRatio: 0.65,
        crossAxisSpacing: 18,
        mainAxisSpacing: 20,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final src = sourceMap[item.sourceUuid];
        final key = onlineHistoryCompositeKey(item);
        return _RecentOnlineCard(
          key: Key('recent_online_card_$index'),
          progress: item,
          source: src,
          selectionMode: _onlineSelectionMode,
          selected: selectedKeys.contains(key),
          onTap: _onlineSelectionMode
              ? () => _toggleOnlineItemSelected(key)
              : () => _openOnlineEntry(item, sourceMap),
          onRemove: () async {
            await ref
                .read(onlineReadingProgressRepositoryProvider)
                .clearProgress(
                  sourceUuid: item.sourceUuid,
                  workKey: item.workKey,
                );
          },
        );
      },
    );
  }
}

class _RecentOnlineCard extends StatefulWidget {
  const _RecentOnlineCard({
    super.key,
    required this.progress,
    required this.source,
    required this.onTap,
    required this.onRemove,
    this.selectionMode = false,
    this.selected = false,
  });

  final OnlineReadingProgress progress;
  final OnlineRuleSource? source;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final bool selectionMode;
  final bool selected;

  @override
  State<_RecentOnlineCard> createState() => _RecentOnlineCardState();
}

class _RecentOnlineCardState extends State<_RecentOnlineCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final p = widget.progress;
    final src = widget.source;
    final ratio = p.progressRatio.clamp(0.0, 1.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: AnimatedContainer(
                duration: AppDurations.fast,
                curve: AppDurations.curve,
                transform: _hovered
                    ? Matrix4.translationValues(0, -3, 0)
                    : Matrix4.identity(),
                decoration: BoxDecoration(
                  color: pal.surface2,
                  borderRadius: AppRadii.mdAll,
                  border: Border.all(
                    color: widget.selected
                        ? pal.accent
                        : (_hovered
                            ? pal.accent.withValues(alpha: 0.45)
                            : pal.borderSubtle),
                    width: widget.selected ? 2.0 : 1.0,
                  ),
                  boxShadow: widget.selected
                      ? pal.restingShadow(tint: pal.accent)
                      : (_hovered ? pal.hoverShadow() : pal.restingShadow()),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OnlineCoverImage(
                      url: src?.enabled == true ? p.coverUrl : null,
                      headers: src == null
                          ? const {}
                          : {
                              'Referer': src.normalizedBaseUrl,
                              ...src.headers,
                            },
                      mediaType: p.mediaType,
                      iconSize: 34,
                    ),
                    if (widget.selected)
                      Positioned.fill(
                        child: ColoredBox(
                          color: pal.accent.withValues(alpha: 0.14),
                        ),
                      ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.64),
                          borderRadius: AppRadii.fullAll,
                        ),
                        child: Text(
                          onlineMediaTypeLabel(p.mediaType, l10n),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (widget.selectionMode)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: OnlineHistorySelectionBadge(
                          selected: widget.selected,
                        ),
                      )
                    else if (_hovered)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Tooltip(
                          message: l10n.onlineRemoveHistoryTooltip,
                          child: GestureDetector(
                            onTap: widget.onRemove,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.68),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                AppIcons.close,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 3.5,
                        color: Colors.black.withValues(alpha: 0.35),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: ratio > 0 ? ratio : 0.05,
                          child: Container(color: pal.accent),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              p.workTitle.isNotEmpty ? p.workTitle : p.workKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _hovered ? pal.accentText : pal.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              p.chapterTitle.isNotEmpty
                  ? p.chapterTitle
                  : (src?.name ?? onlineMediaTypeLabel(p.mediaType, l10n)),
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
    );
  }
}
