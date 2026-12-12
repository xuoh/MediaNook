import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/online/online_discover_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/online_reading_progress.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import 'online_cover_image.dart';
import 'online_detail_page.dart';
import 'online_history_batch_bar.dart';
import 'online_source_manager_dialog.dart';

/// Unified Online Discover, Multi-Source Streaming Search, All-Media Favorites,
/// and Online History page supporting Books, Comics, Videos, and Audio.
class OnlineDiscoverPage extends ConsumerStatefulWidget {
  const OnlineDiscoverPage({
    super.key,
    this.initialMediaType,
  });

  final MediaType? initialMediaType;

  @override
  ConsumerState<OnlineDiscoverPage> createState() => _OnlineDiscoverPageState();
}

class _OnlineDiscoverPageState extends ConsumerState<OnlineDiscoverPage> {
  static final Set<String> _attemptedCoverBackfills = <String>{};

  late final TextEditingController _queryCtrl;
  bool _historySelectionMode = false;
  final Set<String> _selectedHistoryKeys = <String>{};

  void _toggleHistorySelectionMode() {
    setState(() {
      _historySelectionMode = !_historySelectionMode;
      if (!_historySelectionMode) {
        _selectedHistoryKeys.clear();
      }
    });
  }

  void _toggleHistoryItemSelected(String key) {
    setState(() {
      if (_selectedHistoryKeys.contains(key)) {
        _selectedHistoryKeys.remove(key);
      } else {
        _selectedHistoryKeys.add(key);
      }
    });
  }

  Future<void> _confirmDeleteSelectedHistory(
    List<OnlineReadingProgress> visibleHistory,
  ) async {
    final targets = visibleHistory
        .where((e) => _selectedHistoryKeys.contains(onlineHistoryCompositeKey(e)))
        .toList();
    if (targets.isEmpty) return;
    final confirmed =
        await confirmDeleteSelectedOnlineHistory(context, targets.length);
    if (!confirmed || !mounted) return;
    final deleted = await ref
        .read(onlineReadingProgressRepositoryProvider)
        .clearProgressBatch([
      for (final item in targets)
        (sourceUuid: item.sourceUuid, workKey: item.workKey),
    ]);
    if (!mounted) return;
    setState(() {
      _selectedHistoryKeys.clear();
      _historySelectionMode = false;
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

  void _scheduleMissingCoverBackfill({
    required List<OnlineReadingProgress> historyItems,
    required List<OnlineFavorite> favorites,
    required Map<String, OnlineRuleSource> sourceMap,
  }) {
    if (historyItems.isEmpty) return;
    final favByKey = {
      for (final f in favorites) '${f.sourceUuid}::${f.workKey}': f,
    };
    final pending = <OnlineReadingProgress>[];
    for (final p in historyItems) {
      if (p.coverUrl != null && p.coverUrl!.trim().isNotEmpty) continue;
      final key = '${p.sourceUuid}::${p.workKey}';
      if (_attemptedCoverBackfills.contains(key)) continue;
      final fav = favByKey[key];
      if (fav != null &&
          fav.coverUrl != null &&
          fav.coverUrl!.trim().isNotEmpty) {
        _attemptedCoverBackfills.add(key);
        unawaited(
          ref.read(onlineReadingProgressRepositoryProvider).backfillMetadata(
                sourceUuid: p.sourceUuid,
                workKey: p.workKey,
                coverUrl: fav.coverUrl,
                author: fav.author,
              ),
        );
        continue;
      }
      if (sourceMap[p.sourceUuid]?.enabled == true) {
        _attemptedCoverBackfills.add(key);
        pending.add(p);
        if (pending.length >= 4) break;
      }
    }
    if (pending.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final svc = ref.read(onlineSourceServiceProvider);
      final progRepo = ref.read(onlineReadingProgressRepositoryProvider);
      final proxy = ref
          .read(appSettingsProvider)
          .asData
          ?.value
          .videoScraperSettings
          .httpProxy;
      for (final entry in pending) {
        final src = ref
            .read(onlineSourcesStreamProvider(null))
            .asData
            ?.value
            .where((s) => s.uuid == entry.sourceUuid && s.enabled)
            .firstOrNull;
        if (src == null) continue;
        unawaited(() async {
          try {
            final detail = await svc.fetchDetailAndToc(
              source: src,
              item: entry.toSearchResult(sourceName: src.name),
              httpProxy: proxy,
            );
            var resolvedCover = detail.coverUrl?.trim();
            if ((resolvedCover == null || resolvedCover.isEmpty) &&
                entry.mediaType == MediaType.comic &&
                detail.chapters.isNotEmpty) {
              try {
                final firstPages = await svc.fetchComicPages(
                  source: src,
                  chapter: detail.chapters.first,
                  httpProxy: proxy,
                );
                if (firstPages.imageUrls.isNotEmpty) {
                  resolvedCover = firstPages.imageUrls.first;
                }
              } catch (_) {}
            }
            if ((resolvedCover != null && resolvedCover.isNotEmpty) ||
                (detail.author != null && detail.author!.trim().isNotEmpty)) {
              await progRepo.backfillMetadata(
                sourceUuid: entry.sourceUuid,
                workKey: entry.workKey,
                coverUrl: resolvedCover,
                author: detail.author,
              );
            }
          } catch (_) {}
        }());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final initialState = ref.read(onlineDiscoverProvider);
    _queryCtrl = TextEditingController(text: initialState.query);
    if (widget.initialMediaType != null &&
        widget.initialMediaType != initialState.selectedType) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(onlineDiscoverProvider.notifier)
            .setMediaType(widget.initialMediaType);
      });
    }
  }

  @override
  void didUpdateWidget(covariant OnlineDiscoverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMediaType != widget.initialMediaType &&
        widget.initialMediaType != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(onlineDiscoverProvider.notifier)
            .setMediaType(widget.initialMediaType);
      });
    }
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  WidgetStateProperty<BoxDecoration> _pillInputDecoration(AppPalette pal) {
    return WidgetStateProperty.resolveWith((states) {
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
              : (hovered ? pal.borderHover : pal.borderSubtle),
          width: 1,
        ),
      );
    });
  }

  Future<void> _triggerSearch(List<OnlineRuleSource> allSources) async {
    final ctrl = ref.read(onlineDiscoverProvider.notifier);
    ctrl.setQuery(_queryCtrl.text);
    final started = await ctrl.runSearch(allSources, pageOverride: 1);
    if (!started && mounted) {
      final l10n = AppLocalizations.of(context);
      final isEmpty = _queryCtrl.text.trim().isEmpty;
      final matchedEnabled = ctrl.matchingEnabledSources(allSources);
      final hasOnlyLxResolvers = !isEmpty &&
          matchedEnabled.isNotEmpty &&
          matchedEnabled.every((s) => s.isStreamResolverOnly);
      final hasOnlyBrowseSources = !isEmpty &&
          matchedEnabled.isNotEmpty &&
          matchedEnabled.every((s) => s.isBrowseOnly);
      showModernToast(
        context,
        title: isEmpty ? l10n.odNoExploreTitle : l10n.odNoSearchTitle,
        message: isEmpty
            ? l10n.odNoExploreMessage
            : (hasOnlyLxResolvers
                ? l10n.odNoSearchLxOnlyMessage
                : (hasOnlyBrowseSources
                    ? l10n.odNoSearchBrowseOnlyMessage
                    : l10n.odNoSearchMessage)),
        severity: ModernToastSeverity.warning,
      );
    }
  }

  Future<void> _triggerExplore(List<OnlineRuleSource> allSources) async {
    final ctrl = ref.read(onlineDiscoverProvider.notifier);
    final started = await ctrl.runExplore(allSources, pageOverride: 1);
    if (!started && mounted) {
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: l10n.odNoExploreTitle,
        message: l10n.odNoExploreMessage,
        severity: ModernToastSeverity.info,
      );
    }
  }

  Future<void> _openDetail(
    OnlineRuleSource source,
    OnlineSearchResult item, {
    List<OnlineResultPair> alternativeSources = const [],
  }) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OnlineDetailPage(
          source: source,
          item: item,
          alternativeSources: alternativeSources,
        ),
      ),
    );
  }

  Future<void> _openBySourceUuid({
    required String sourceUuid,
    required OnlineSearchResult Function(OnlineRuleSource src) buildItem,
    required Map<String, OnlineRuleSource> sourceMap,
  }) async {
    final l10n = AppLocalizations.of(context);
    final src = sourceMap[sourceUuid];
    if (src == null) {
      showModernToast(
        context,
        title: l10n.navOnline,
        message: l10n.onlineSourceMissingToast,
        severity: ModernToastSeverity.warning,
      );
      return;
    }
    await _openDetail(src, buildItem(src));
  }

  Future<void> _toggleCardFavorite(
    OnlineRuleSource source,
    OnlineSearchResult item,
  ) async {
    final l10n = AppLocalizations.of(context);
    final saved = await ref.read(onlineFavoriteRepositoryProvider).toggleFavorite(
          OnlineFavorite(
            sourceUuid: source.uuid,
            workKey: item.detailUrl,
            mediaType: item.mediaType,
            title: item.title,
            author: item.author,
            coverUrl: item.coverUrl,
            summary: item.summary,
            latestChapter: item.latestChapter,
            category: item.category,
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

  Future<void> _confirmClearOnlineHistory(MediaType? filterType) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l10n.onlineHistoryClearConfirmTitle,
        icon: AppIcons.delete,
        maxWidth: 420,
        content: Text(
          l10n.onlineHistoryClearConfirmBody,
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
    await ref
        .read(onlineReadingProgressRepositoryProvider)
        .clearAllProgress(mediaType: filterType);
    if (!mounted) return;
    setState(() {
      _historySelectionMode = false;
      _selectedHistoryKeys.clear();
    });
    showModernToast(
      context,
      title: l10n.onlineHistoryClearAll,
      message: l10n.onlineHistoryClearedToast,
      severity: ModernToastSeverity.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final state = ref.watch(onlineDiscoverProvider);
    final ctrl = ref.read(onlineDiscoverProvider.notifier);

    if (_queryCtrl.text != state.query && !_queryCtrl.selection.isValid) {
      _queryCtrl.text = state.query;
    }

    final sourceList = ref.watch(onlineSourcesStreamProvider(null));
    final allSources = sourceList.asData?.value ?? const <OnlineRuleSource>[];
    final sourceMap = {for (final s in allSources) s.uuid: s};
    final enabledSources = allSources.where((s) => s.enabled).toList();
    final typeFilteredSources = state.selectedType == null
        ? enabledSources
        : enabledSources
            .where((s) => s.mediaType == state.selectedType)
            .toList();
    // LX Music custom sources are stream-resolver-only (`hasSearch == false`);
    // keep them out of the search-source dropdown and surface a clear status pill.
    final searchableTypeSources = typeFilteredSources
        .where((s) => !s.isStreamResolverOnly)
        .toList();
    final lxResolverSources = typeFilteredSources
        .where((s) => s.isStreamResolverOnly)
        .toList();

    final selectedUuid = state.selectedSourceUuid;
    final effectiveSourceUuid = searchableTypeSources.any((s) => s.uuid == selectedUuid)
        ? selectedUuid
        : null;
    if (sourceList.asData != null && selectedUuid != effectiveSourceUuid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(onlineDiscoverProvider).selectedSourceUuid != selectedUuid) {
          return;
        }
        final latest = ref.read(onlineSourcesStreamProvider(null)).asData?.value;
        if (latest != null &&
            !ctrl.matchingEnabledSources(latest).any((s) => !s.isStreamResolverOnly)) {
          ctrl.setSourceUuid(null);
        }
      });
    }

    final favorites = ref
            .watch(onlineFavoritesStreamProvider(state.selectedType))
            .asData
            ?.value ??
        const <OnlineFavorite>[];
    final favoriteKeys = {
      for (final f in favorites) '${f.sourceUuid}::${f.workKey}',
    };
    final historyItems = ref
            .watch(onlineRecentHistoryStreamProvider(state.selectedType))
            .asData
            ?.value ??
        const <OnlineReadingProgress>[];
    final visibleHistoryKeys = {
      for (final item in historyItems) onlineHistoryCompositeKey(item),
    };
    final activeSelectedHistoryKeys =
        _selectedHistoryKeys.intersection(visibleHistoryKeys);
    _scheduleMissingCoverBackfill(
      historyItems: historyItems,
      favorites: favorites,
      sourceMap: sourceMap,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---- Editorial Header (Unified with MediaLibraryPage) ----
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 12),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.navOnline,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: pal.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: pal.accentSoft,
                        borderRadius: AppRadii.fullAll,
                      ),
                      child: Text(
                        l10n.odEnabledSourcesBadge(enabledSources.length),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pal.accentText,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ModernSegmentedControl<MediaType?>(
                      value: state.selectedType,
                      compact: true,
                      onChanged: ctrl.setMediaType,
                      options: [
                        ModernOption<MediaType?>(
                          value: null,
                          label: l10n.all,
                        ),
                        for (final t in MediaType.values)
                          ModernOption<MediaType?>(
                            value: t,
                            label: onlineMediaTypeLabel(t, l10n),
                            icon: onlineMediaTypeIcon(t),
                          ),
                      ],
                    ),
                    ModernPillButton(
                      key: const Key('online_manage_sources_btn'),
                      icon: AppIcons.code,
                      label: l10n.odManageSourcesBtn,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () => showOnlineSourceManagerDialog(
                        context: context,
                        ref: ref,
                        initialFilterType: state.selectedType,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // ---- Section Switcher: Discover / All-Media Favorites / All-Media History ----
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
          child: Row(
            children: [
              ModernSegmentedControl<OnlineDiscoverSection>(
                key: const Key('online_discover_section_tabs'),
                value: state.section,
                compact: true,
                onChanged: (section) {
                  if (section != OnlineDiscoverSection.history &&
                      _historySelectionMode) {
                    setState(() {
                      _historySelectionMode = false;
                      _selectedHistoryKeys.clear();
                    });
                  }
                  ctrl.setSection(section);
                },
                options: [
                  ModernOption(
                    value: OnlineDiscoverSection.discover,
                    label: l10n.onlineSectionDiscover,
                    icon: AppIcons.sparkles,
                  ),
                  ModernOption(
                    value: OnlineDiscoverSection.favorites,
                    label: favorites.isNotEmpty
                        ? '${l10n.onlineSectionFavorites} (${favorites.length})'
                        : l10n.onlineSectionFavorites,
                    icon: AppIcons.bookmarkFilled,
                  ),
                  ModernOption(
                    value: OnlineDiscoverSection.history,
                    label: historyItems.isNotEmpty
                        ? '${l10n.onlineSectionHistory} (${historyItems.length})'
                        : l10n.onlineSectionHistory,
                    icon: AppIcons.history,
                  ),
                ],
              ),
              const Spacer(),
              if (state.section == OnlineDiscoverSection.history &&
                  historyItems.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ModernPillButton(
                      key: const Key('online_history_select_delete_btn'),
                      icon: _historySelectionMode
                          ? AppIcons.close
                          : AppIcons.checkboxMultiple,
                      label: _historySelectionMode
                          ? l10n.cancel
                          : l10n.onlineHistorySelectDeleteBtn,
                      compact: true,
                      variant: _historySelectionMode
                          ? ModernButtonVariant.primary
                          : ModernButtonVariant.subtle,
                      onPressed: _toggleHistorySelectionMode,
                    ),
                    ModernPillButton(
                      key: const Key('online_history_clear_btn'),
                      icon: AppIcons.delete,
                      label: l10n.onlineHistoryClearAll,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () =>
                          _confirmClearOnlineHistory(state.selectedType),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (state.section == OnlineDiscoverSection.history &&
            _historySelectionMode &&
            historyItems.isNotEmpty)
          OnlineHistoryBatchBar(
            selectedCount: activeSelectedHistoryKeys.length,
            totalCount: historyItems.length,
            onSelectAll: () => setState(() {
              _selectedHistoryKeys
                ..clear()
                ..addAll(visibleHistoryKeys);
            }),
            onClearSelection: () =>
                setState(() => _selectedHistoryKeys.clear()),
            onDeleteSelected: () =>
                _confirmDeleteSelectedHistory(historyItems),
            onExit: _toggleHistorySelectionMode,
          ),

        // ---- Unified Capsule Search & Source Picker Bar (Discover Section) ----
        if (state.section == OnlineDiscoverSection.discover)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (searchableTypeSources.isNotEmpty) ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: ModernDropdownPill<String>(
                          key: const Key('online_source_selector_dropdown'),
                          value: effectiveSourceUuid ?? '',
                          leadingIcon: AppIcons.globe,
                          compact: true,
                          maxWidth: 340,
                          searchable: true,
                          searchPlaceholder:
                              l10n.odSearchSourceDropdownPlaceholder,
                          emptySearchLabel: l10n.odDropdownNoMatch,
                          onChanged: (v) => ctrl.setSourceUuid(v),
                          options: [
                            ModernOption(
                              value: '',
                              label: l10n.odAllEnabledSourcesOption,
                              icon: AppIcons.globe,
                            ),
                            for (final s in searchableTypeSources)
                              ModernOption(
                                value: s.uuid,
                                label: s.isBrowseOnly
                                    ? '${s.name} · ${l10n.osmBrowseOnlyBadge}'
                                    : s.name,
                                icon: onlineMediaTypeIcon(s.mediaType),
                                iconColor: s.isBrowseOnly
                                    ? pal.warning
                                    : pal.accent,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (lxResolverSources.isNotEmpty) ...[
                      Tooltip(
                        message: l10n.odLxResolverReadyTooltip,
                        child: Container(
                          key: const Key('online_lx_resolver_ready_pill'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pal.accent.withValues(
                              alpha: pal.isDark ? 0.16 : 0.09,
                            ),
                            borderRadius: AppRadii.fullAll,
                            border: Border.all(
                              color: pal.accent.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.audio,
                                size: 13,
                                color: pal.accentText,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                l10n.odLxResolverReadyPill(
                                  lxResolverSources.length,
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: pal.accentText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: TextBox(
                          key: const Key('online_search_input'),
                          controller: _queryCtrl,
                          maxLines: 1,
                          placeholder: l10n.odSearchPlaceholder,
                          placeholderStyle: TextStyle(
                            fontSize: 13,
                            color: pal.textTertiary,
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            color: pal.textPrimary,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          unfocusedColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          decoration: _pillInputDecoration(pal),
                          prefix: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Icon(
                              AppIcons.search,
                              size: 14.5,
                              color: pal.textTertiary,
                            ),
                          ),
                          suffix: _queryCtrl.text.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: ModernIconButton(
                                    icon: AppIcons.close,
                                    tooltip: l10n.clear,
                                    size: 26,
                                    iconSize: 13,
                                    onPressed: () {
                                      _queryCtrl.clear();
                                      ctrl.clearQuery();
                                    },
                                  ),
                                )
                              : null,
                          onChanged: ctrl.setQuery,
                          onSubmitted: (_) => unawaited(
                            _triggerSearch(allSources),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ModernPillButton(
                      key: const Key('online_search_submit_btn'),
                      icon: AppIcons.search,
                      label: l10n.odSearchBtn,
                      compact: true,
                      loading: state.searching && !state.isExploreMode,
                      variant: ModernButtonVariant.primary,
                      onPressed: () => unawaited(_triggerSearch(allSources)),
                    ),
                    const SizedBox(width: 8),
                    ModernPillButton(
                      icon: AppIcons.sparkles,
                      label: l10n.odExploreBtn,
                      compact: true,
                      loading: state.searching && state.isExploreMode,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () => unawaited(_triggerExplore(allSources)),
                    ),
                  ],
                ),

                // Streaming progress banner when multi-source request is in flight
                if (state.searching && state.totalSourcesInFlight > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('online_streaming_progress_bar'),
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: pal.accentSoft,
                      borderRadius: AppRadii.smAll,
                      border: Border.all(
                        color: pal.accent.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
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
                                l10n.onlineSearchingProgress(
                                  state.completedSourcesInFlight,
                                  state.totalSourcesInFlight,
                                  state.aggregatedResults.length,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: pal.accentText,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ModernPillButton(
                              key: const Key('online_stop_search_btn'),
                              icon: AppIcons.close,
                              label: l10n.onlineStopSearch,
                              compact: true,
                              variant: ModernButtonVariant.subtle,
                              onPressed: ctrl.cancelInFlight,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: AppRadii.fullAll,
                          child: SizedBox(
                            height: 3,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  color: pal.accent.withValues(alpha: 0.16),
                                ),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: state.progressRatio > 0
                                      ? state.progressRatio
                                      : 0.08,
                                  child: Container(color: pal.accent),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (state.isExploreMode &&
                    state.exploreEntries.length > 1 &&
                    effectiveSourceUuid != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < state.exploreEntries.length; i++)
                        ModernPillButton(
                          key: Key('online_explore_cat_$i'),
                          label: state.exploreEntries[i].title,
                          compact: true,
                          variant: i == state.selectedExploreIndex
                              ? ModernButtonVariant.primary
                              : ModernButtonVariant.subtle,
                          onPressed: state.searching
                              ? null
                              : () => unawaited(
                                    ctrl.selectExploreCategory(allSources, i),
                                  ),
                        ),
                    ],
                  ),
                ],
                if (state.hasExecutedQuery) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        state.isExploreMode
                            ? l10n.odExploreResultsTitle
                            : l10n.odSearchResultsTitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: pal.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        state.results.length > state.aggregatedResults.length
                            ? l10n.odAggregatedPageResultSummary(
                                state.page,
                                state.aggregatedResults.length,
                                state.results.length,
                              )
                            : l10n.odPageResultSummary(
                                state.page,
                                state.aggregatedResults.length,
                              ),
                        style: TextStyle(fontSize: 12, color: pal.textTertiary),
                      ),
                      const Spacer(),
                      Tooltip(
                        message: l10n.odClearResultsTooltip,
                        child: ModernPillButton(
                          key: const Key('online_clear_results_btn'),
                          icon: AppIcons.close,
                          label: l10n.odClearResultsBtn,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          onPressed: () {
                            _queryCtrl.clear();
                            ctrl.clearResults();
                            setState(() {});
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ModernPillButton(
                        key: const Key('online_page_prev_btn'),
                        icon: AppIcons.chevronLeft,
                        label: l10n.odPrevPage,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: state.canGoBack
                            ? () => unawaited(ctrl.changePage(allSources, -1))
                            : null,
                      ),
                      const SizedBox(width: 8),
                      ModernPillButton(
                        key: const Key('online_page_next_btn'),
                        icon: AppIcons.chevronRight,
                        label: l10n.odNextPage,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: state.canGoForward
                            ? () => unawaited(ctrl.changePage(allSources, 1))
                            : null,
                      ),
                    ],
                  ),
                ],
                if (state.errors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                    decoration: BoxDecoration(
                      color: pal.warning.withValues(alpha: 0.12),
                      borderRadius: AppRadii.smAll,
                      border: Border.all(
                        color: pal.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.odPartialSourceError(
                              state.errors.join(' | '),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: pal.warning),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ModernPillButton(
                          key: const Key('online_error_quick_validate_btn'),
                          icon: AppIcons.flash,
                          label: l10n.osmValidateSourcesBtn,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          onPressed: () => showOnlineSourceManagerDialog(
                            context: context,
                            ref: ref,
                            initialFilterType: state.selectedType,
                            autoStartValidation: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

        // ---- Body ----
        Expanded(
          child: switch (state.section) {
            OnlineDiscoverSection.favorites => _buildFavoritesBody(
                pal: pal,
                l10n: l10n,
                favorites: favorites,
                sourceMap: sourceMap,
              ),
            OnlineDiscoverSection.history => _buildHistoryBody(
                pal: pal,
                l10n: l10n,
                history: historyItems,
                sourceMap: sourceMap,
                selectedKeys: activeSelectedHistoryKeys,
              ),
            OnlineDiscoverSection.discover => _buildDiscoverBody(
                pal: pal,
                l10n: l10n,
                state: state,
                allSources: allSources,
                enabledCount: enabledSources.length,
                favorites: favorites,
                favoriteKeys: favoriteKeys,
                history: historyItems,
                sourceMap: sourceMap,
                onSwitchSection: ctrl.setSection,
              ),
          },
        ),
      ],
    );
  }

  Widget _buildDiscoverBody({
    required AppPalette pal,
    required AppLocalizations l10n,
    required OnlineDiscoverState state,
    required List<OnlineRuleSource> allSources,
    required int enabledCount,
    required List<OnlineFavorite> favorites,
    required Set<String> favoriteKeys,
    required List<OnlineReadingProgress> history,
    required Map<String, OnlineRuleSource> sourceMap,
    required ValueChanged<OnlineDiscoverSection> onSwitchSection,
  }) {
    if (allSources.isEmpty && favorites.isEmpty && history.isEmpty) {
      return _buildNoSourcesEmptyState(pal, state.selectedType);
    }

    // Stream aggregated works onto screen immediately even while slower sources are still searching!
    if (state.aggregatedResults.isNotEmpty) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(32, 4, 32, 32),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 224,
          childAspectRatio: 0.66,
          crossAxisSpacing: 18,
          mainAxisSpacing: 20,
        ),
        itemCount: state.aggregatedResults.length,
        itemBuilder: (context, index) {
          final work = state.aggregatedResults[index];
          OnlineResultPair? favPair;
          for (final alt in work.alternatives) {
            if (favoriteKeys.contains('${alt.source.uuid}::${alt.item.detailUrl}')) {
              favPair = alt;
              break;
            }
          }
          final targetFav = favPair ?? work.primary;
          return _OnlineResultCard(
            work: work,
            isFavorite: favPair != null,
            onToggleFavorite: () => _toggleCardFavorite(
              targetFav.source,
              targetFav.item,
            ),
            onTap: () => _openDetail(
              work.primary.source,
              work.primary.item,
              alternativeSources: work.alternatives,
            ),
          );
        },
      );
    }

    if (state.searching) {
      return const Center(child: ProgressRing());
    }

    // Landing quick-resume hub before searching: show online history + favorites across all 4 media types.
    if (!state.hasExecutedQuery &&
        (history.isNotEmpty || favorites.isNotEmpty)) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 4, 32, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (history.isNotEmpty) ...[
              ModernSectionHeader(
                title: l10n.onlineSectionHistory,
                count: history.length,
                trailing: ModernPillButton(
                  label: l10n.viewMore,
                  trailing: Icon(
                    AppIcons.chevronRight,
                    size: 14,
                    color: pal.textSecondary,
                  ),
                  compact: true,
                  variant: ModernButtonVariant.ghost,
                  onPressed: () =>
                      onSwitchSection(OnlineDiscoverSection.history),
                ),
              ),
              const SizedBox(height: 12),
              _buildResponsiveShelfGrid(
                itemCount: history.take(6).length,
                itemBuilder: (index) {
                  final entry = history[index];
                  return _OnlineHistoryCard(
                    progress: entry,
                    source: sourceMap[entry.sourceUuid],
                    onTap: () => _openBySourceUuid(
                      sourceUuid: entry.sourceUuid,
                      sourceMap: sourceMap,
                      buildItem: (src) =>
                          entry.toSearchResult(sourceName: src.name),
                    ),
                    onRemove: () => _removeHistoryItem(entry),
                  );
                },
              ),
              const SizedBox(height: 26),
            ],
            if (favorites.isNotEmpty) ...[
              ModernSectionHeader(
                title: l10n.onlineSectionFavorites,
                count: favorites.length,
                trailing: ModernPillButton(
                  label: l10n.viewMore,
                  trailing: Icon(
                    AppIcons.chevronRight,
                    size: 14,
                    color: pal.textSecondary,
                  ),
                  compact: true,
                  variant: ModernButtonVariant.ghost,
                  onPressed: () =>
                      onSwitchSection(OnlineDiscoverSection.favorites),
                ),
              ),
              const SizedBox(height: 12),
              _buildResponsiveShelfGrid(
                itemCount: favorites.take(6).length,
                itemBuilder: (index) {
                  final fav = favorites[index];
                  return _OnlineFavoriteCard(
                    favorite: fav,
                    source: sourceMap[fav.sourceUuid],
                    onTap: () => _openBySourceUuid(
                      sourceUuid: fav.sourceUuid,
                      sourceMap: sourceMap,
                      buildItem: (src) =>
                          fav.toSearchResult(sourceName: src.name),
                    ),
                    onRemove: () => _removeFavoriteItem(fav),
                  );
                },
              ),
            ],
          ],
        ),
      );
    }

    if (allSources.isEmpty) {
      return _buildNoSourcesEmptyState(pal, state.selectedType);
    }
    return _buildNoResultsState(pal, state.hasExecutedQuery, enabledCount);
  }

  Widget _buildResponsiveShelfGrid({
    required int itemCount,
    required Widget Function(int index) itemBuilder,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 224,
        childAspectRatio: 0.65,
        crossAxisSpacing: 18,
        mainAxisSpacing: 20,
      ),
      itemCount: itemCount,
      itemBuilder: (_, index) => itemBuilder(index),
    );
  }

  Widget _buildFavoritesBody({
    required AppPalette pal,
    required AppLocalizations l10n,
    required List<OnlineFavorite> favorites,
    required Map<String, OnlineRuleSource> sourceMap,
  }) {
    if (favorites.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadii.mdAll,
                ),
                alignment: Alignment.center,
                child: Icon(
                  AppIcons.bookmarkFilled,
                  size: 26,
                  color: pal.accent,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.onlineFavoritesEmptyTitle,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.onlineFavoritesEmptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: pal.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      key: const Key('online_favorites_grid'),
      padding: const EdgeInsets.fromLTRB(32, 4, 32, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 224,
        childAspectRatio: 0.65,
        crossAxisSpacing: 18,
        mainAxisSpacing: 20,
      ),
      itemCount: favorites.length,
      itemBuilder: (context, index) {
        final fav = favorites[index];
        return _OnlineFavoriteCard(
          favorite: fav,
          source: sourceMap[fav.sourceUuid],
          onTap: () => _openBySourceUuid(
            sourceUuid: fav.sourceUuid,
            sourceMap: sourceMap,
            buildItem: (src) => fav.toSearchResult(sourceName: src.name),
          ),
          onRemove: () => _removeFavoriteItem(fav),
        );
      },
    );
  }

  Widget _buildHistoryBody({
    required AppPalette pal,
    required AppLocalizations l10n,
    required List<OnlineReadingProgress> history,
    required Map<String, OnlineRuleSource> sourceMap,
    required Set<String> selectedKeys,
  }) {
    if (history.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: pal.surface2,
                  borderRadius: AppRadii.mdAll,
                ),
                alignment: Alignment.center,
                child: Icon(
                  AppIcons.history,
                  size: 26,
                  color: pal.textTertiary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.onlineHistoryEmptyTitle,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.onlineHistoryEmptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: pal.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      key: const Key('online_history_grid'),
      padding: const EdgeInsets.fromLTRB(32, 4, 32, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 224,
        childAspectRatio: 0.65,
        crossAxisSpacing: 18,
        mainAxisSpacing: 20,
      ),
      itemCount: history.length,
      itemBuilder: (context, index) {
        final item = history[index];
        final key = onlineHistoryCompositeKey(item);
        return _OnlineHistoryCard(
          key: Key('online_history_card_$index'),
          progress: item,
          source: sourceMap[item.sourceUuid],
          selectionMode: _historySelectionMode,
          selected: selectedKeys.contains(key),
          onTap: _historySelectionMode
              ? () => _toggleHistoryItemSelected(key)
              : () => _openBySourceUuid(
                    sourceUuid: item.sourceUuid,
                    sourceMap: sourceMap,
                    buildItem: (src) => item.toSearchResult(sourceName: src.name),
                  ),
          onRemove: () => _removeHistoryItem(item),
        );
      },
    );
  }

  Future<void> _removeFavoriteItem(OnlineFavorite fav) async {
    final l10n = AppLocalizations.of(context);
    await ref.read(onlineFavoriteRepositoryProvider).removeFavorite(
          sourceUuid: fav.sourceUuid,
          workKey: fav.workKey,
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.onlineSectionFavorites,
      message: l10n.onlineFavoriteRemovedToast,
      severity: ModernToastSeverity.info,
    );
  }

  Future<void> _removeHistoryItem(OnlineReadingProgress item) async {
    final l10n = AppLocalizations.of(context);
    await ref.read(onlineReadingProgressRepositoryProvider).clearProgress(
          sourceUuid: item.sourceUuid,
          workKey: item.workKey,
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.onlineSectionHistory,
      message: l10n.onlineHistoryRemovedToast,
      severity: ModernToastSeverity.info,
    );
  }

  Widget _buildNoSourcesEmptyState(AppPalette pal, MediaType? selectedType) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: pal.surface1,
            borderRadius: AppRadii.lgAll,
            border: Border.all(color: pal.borderSubtle),
            boxShadow: pal.restingShadow(),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadii.mdAll,
                ),
                alignment: Alignment.center,
                child: Icon(AppIcons.globe, size: 28, color: pal.accent),
              ),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context).odEmptyFirstSourceTitle,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: pal.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context).odEmptyFirstSourceSubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              ModernPillButton(
                icon: AppIcons.add,
                label: AppLocalizations.of(context).odEmptyManageBtn,
                variant: ModernButtonVariant.primary,
                onPressed: () => showOnlineSourceManagerDialog(
                  context: context,
                  ref: ref,
                  initialFilterType: selectedType,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoResultsState(
    AppPalette pal,
    bool hasExecutedQuery,
    int enabledCount,
  ) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: pal.surface2,
              borderRadius: AppRadii.mdAll,
            ),
            alignment: Alignment.center,
            child: Icon(
              hasExecutedQuery ? AppIcons.search : AppIcons.globe,
              size: 26,
              color: pal.textTertiary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hasExecutedQuery ? l10n.odEmptyNoMatches : l10n.odEmptyPrompt,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: pal.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            enabledCount == 0
                ? l10n.odAllDisabledHint
                : l10n.odEnabledReadyHint(enabledCount),
            style: TextStyle(fontSize: 12.5, color: pal.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _OnlineResultCard extends StatefulWidget {
  const _OnlineResultCard({
    required this.work,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onTap,
  });

  final OnlineAggregatedWork work;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;

  @override
  State<_OnlineResultCard> createState() => _OnlineResultCardState();
}

class _OnlineResultCardState extends State<_OnlineResultCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final work = widget.work;
    final primaryItem = work.primary.item;
    final coverSource = work.displayCoverSource;
    final multiSource = work.hasMultipleSources;
    final sourceNamesTooltip = work.distinctSourceNames.join(' · ');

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
                    color: _hovered
                        ? pal.accent.withValues(alpha: 0.45)
                        : pal.borderSubtle,
                  ),
                  boxShadow:
                      _hovered ? pal.hoverShadow() : pal.restingShadow(),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OnlineCoverImage(
                      url: work.displayCoverUrl,
                      headers: {
                        'Referer': coverSource.normalizedBaseUrl,
                        ...coverSource.headers,
                      },
                      mediaType: work.mediaType,
                      iconSize: 34,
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
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: AppRadii.fullAll,
                        ),
                        child: Text(
                          onlineMediaTypeLabel(work.mediaType, l10n),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (_hovered || widget.isFavorite)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Tooltip(
                          message: widget.isFavorite
                              ? l10n.onlineRemoveFavoriteTooltip
                              : l10n.onlineFavoriteAdd,
                          child: GestureDetector(
                            onTap: widget.onToggleFavorite,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: widget.isFavorite
                                    ? pal.accent.withValues(alpha: 0.92)
                                    : Colors.black.withValues(alpha: 0.60),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                widget.isFavorite
                                    ? AppIcons.bookmarkFilled
                                    : AppIcons.bookmark,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Tooltip(
                        message: sourceNamesTooltip,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 148),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: multiSource
                                ? pal.accent.withValues(alpha: 0.88)
                                : Colors.black.withValues(alpha: 0.62),
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (multiSource) ...[
                                const Icon(
                                  AppIcons.globe,
                                  size: 11,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  multiSource
                                      ? l10n.odMultiSourceBadge(work.sourceCount)
                                      : primaryItem.sourceName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              work.displayTitle,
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
              work.bestAuthor ??
                  work.bestLatestChapter ??
                  work.bestCategory ??
                  work.primary.source.name,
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

class _OnlineFavoriteCard extends StatefulWidget {
  const _OnlineFavoriteCard({
    required this.favorite,
    required this.source,
    required this.onTap,
    required this.onRemove,
  });

  final OnlineFavorite favorite;
  final OnlineRuleSource? source;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  State<_OnlineFavoriteCard> createState() => _OnlineFavoriteCardState();
}

class _OnlineFavoriteCardState extends State<_OnlineFavoriteCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final fav = widget.favorite;
    final src = widget.source;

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
                    color: _hovered
                        ? pal.accent.withValues(alpha: 0.45)
                        : pal.borderSubtle,
                  ),
                  boxShadow:
                      _hovered ? pal.hoverShadow() : pal.restingShadow(),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OnlineCoverImage(
                      url: src?.enabled == true ? fav.coverUrl : null,
                      headers: src == null
                          ? const {}
                          : {
                              'Referer': src.normalizedBaseUrl,
                              ...src.headers,
                            },
                      mediaType: fav.mediaType,
                      iconSize: 34,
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
                          onlineMediaTypeLabel(fav.mediaType, l10n),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Tooltip(
                        message: l10n.onlineRemoveFavoriteTooltip,
                        child: GestureDetector(
                          onTap: widget.onRemove,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: _hovered
                                  ? pal.danger.withValues(alpha: 0.88)
                                  : pal.accent.withValues(alpha: 0.88),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _hovered
                                  ? AppIcons.close
                                  : AppIcons.bookmarkFilled,
                              size: 13.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (src != null)
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Text(
                            src.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xEEFFFFFF),
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              fav.title,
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
              fav.author ??
                  fav.latestChapter ??
                  fav.category ??
                  (src?.name ?? onlineMediaTypeLabel(fav.mediaType, l10n)),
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

class _OnlineHistoryCard extends StatefulWidget {
  const _OnlineHistoryCard({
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
  State<_OnlineHistoryCard> createState() => _OnlineHistoryCardState();
}

class _OnlineHistoryCardState extends State<_OnlineHistoryCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final p = widget.progress;
    final src = widget.source;
    final ratio = p.progressRatio.clamp(0.0, 1.0);
    final pct = (ratio * 100).round();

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
                          '${onlineMediaTypeLabel(p.mediaType, l10n)}${pct > 0 ? ' · $pct%' : ''}',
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
                    if (src != null)
                      Positioned(
                        bottom: 10,
                        right: 8,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Text(
                            src.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xEEFFFFFF),
                              fontSize: 10.5,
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
                  : (p.author ??
                      src?.name ??
                      onlineMediaTypeLabel(p.mediaType, l10n)),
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
