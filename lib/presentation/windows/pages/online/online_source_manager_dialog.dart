import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/online/online_chapter_cache.dart';
import '../../../../application/online/online_source_validator.dart';
import '../../../../application/online/source_health.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/online_source_adapters.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/source_health_dialog.dart';
import '../../widgets/modern_ui.dart';

String onlineMediaTypeLabel(MediaType type, [AppLocalizations? l10n]) =>
    switch (type) {
      MediaType.book => l10n?.mediaTypeBook ?? 'Books',
      MediaType.comic => l10n?.mediaTypeComic ?? 'Comics',
      MediaType.video => l10n?.mediaTypeVideo ?? 'Videos',
      MediaType.audio => l10n?.mediaTypeAudio ?? 'Audio',
    };

IconData onlineMediaTypeIcon(MediaType type) => switch (type) {
      MediaType.book => AppIcons.book,
      MediaType.comic => AppIcons.comic,
      MediaType.video => AppIcons.video,
      MediaType.audio => AppIcons.audio,
    };

/// Opens the unified custom JSON rule Online Source Manager dialog.
Future<void> showOnlineSourceManagerDialog({
  required BuildContext context,
  required WidgetRef ref,
  MediaType? initialFilterType,
  bool autoStartValidation = false,
}) {
  return showModernModalDialog<void>(
    context: context,
    builder: (_) => _OnlineSourceManagerDialog(
      initialFilterType: initialFilterType,
      autoStartValidation: autoStartValidation,
    ),
  );
}

class _OnlineSourceManagerDialog extends ConsumerStatefulWidget {
  const _OnlineSourceManagerDialog({
    this.initialFilterType,
    this.autoStartValidation = false,
  });

  final MediaType? initialFilterType;
  final bool autoStartValidation;

  @override
  ConsumerState<_OnlineSourceManagerDialog> createState() =>
      _OnlineSourceManagerDialogState();
}

class _OnlineSourceManagerDialogState
    extends ConsumerState<_OnlineSourceManagerDialog> {
  MediaType? _filterType;
  String? _selectedUuid;
  bool _creatingNew = false;

  // Batch multi-selection state
  bool _batchSelecting = false;
  final Set<String> _batchSelectedUuids = <String>{};
  bool _batchBusy = false;

  // Batch source health-check state
  bool _validating = false;
  bool _pendingAutoValidate = false;
  int _validateRunId = 0;
  int _validateTotal = 0;
  final Map<String, OnlineSourceCheckResult> _checkResults =
      <String, OnlineSourceCheckResult>{};
  bool _cleanupBusy = false;

  final FlyoutController _importMenuFlyout = FlyoutController();
  final TextEditingController _sourceSearchCtrl = TextEditingController();
  final TextEditingController _jsonCtrl = TextEditingController();
  final TextEditingController _testKeywordCtrl = TextEditingController();
  bool _testKeywordInitialized = false;

  bool _saving = false;
  bool _testing = false;
  bool _spotChecking = false;
  String? _editorError;
  OnlineRuleTestReport? _testReport;
  OnlineVideoPlaybackProbeReport? _spotCheckReport;

  @override
  void initState() {
    super.initState();
    _filterType = widget.initialFilterType;
    _pendingAutoValidate = widget.autoStartValidation;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_testKeywordInitialized) {
      _testKeywordInitialized = true;
      _testKeywordCtrl.text = AppLocalizations.of(context).osmDefaultSampleQuery;
    }
  }

  @override
  void dispose() {
    _validateRunId++;
    _importMenuFlyout.dispose();
    _sourceSearchCtrl.dispose();
    _jsonCtrl.dispose();
    _testKeywordCtrl.dispose();
    super.dispose();
  }

  String? get _httpProxy => ref
      .read(appSettingsProvider)
      .asData
      ?.value
      .videoScraperSettings
      .httpProxy;

  WidgetStateProperty<BoxDecoration> _softBoxDecoration(
    AppPalette pal, {
    double radius = AppRadii.sm,
  }) {
    return WidgetStateProperty.resolveWith((states) {
      final focused = states.isFocused;
      final hovered = states.isHovered;
      return BoxDecoration(
        color: focused
            ? pal.surface1
            : (hovered ? pal.surface3 : pal.surface2),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: focused
              ? pal.accent.withValues(alpha: 0.55)
              : (hovered ? pal.borderHover : pal.borderSubtle),
          width: 1,
        ),
      );
    });
  }

  void _selectSource(OnlineRuleSource source) {
    setState(() {
      _creatingNew = false;
      _selectedUuid = source.uuid;
      _jsonCtrl.text = source.toPrettyJson();
      _editorError = null;
      _testReport = null;
      _spotCheckReport = null;
    });
  }

  void _loadNewTemplate(MediaType type) {
    final tpl = OnlineRuleSource.templateFor(type);
    setState(() {
      _creatingNew = true;
      _selectedUuid = null;
      _jsonCtrl.text = tpl.toPrettyJson();
      _editorError = null;
      _testReport = null;
      _spotCheckReport = null;
    });
  }

  void _toggleBatchMode() {
    setState(() {
      _batchSelecting = !_batchSelecting;
      if (!_batchSelecting) {
        _batchSelectedUuids.clear();
      }
    });
  }

  void _toggleBatchItem(String uuid) {
    setState(() {
      if (_batchSelectedUuids.contains(uuid)) {
        _batchSelectedUuids.remove(uuid);
      } else {
        _batchSelectedUuids.add(uuid);
      }
    });
  }

  void _selectAllFiltered(List<OnlineRuleSource> filtered) {
    final filteredIds = {for (final s in filtered) s.uuid};
    final allSelected = filteredIds.isNotEmpty &&
        filteredIds.every(_batchSelectedUuids.contains);
    setState(() {
      if (allSelected) {
        _batchSelectedUuids.removeAll(filteredIds);
      } else {
        _batchSelectedUuids.addAll(filteredIds);
      }
    });
  }

  void _invertFilteredSelection(List<OnlineRuleSource> filtered) {
    setState(() {
      for (final s in filtered) {
        if (_batchSelectedUuids.contains(s.uuid)) {
          _batchSelectedUuids.remove(s.uuid);
        } else {
          _batchSelectedUuids.add(s.uuid);
        }
      }
    });
  }

  Future<void> _batchSetEnabled(bool enabled) async {
    final targets = _batchSelectedUuids.toList(growable: false);
    if (targets.isEmpty || _batchBusy) return;
    setState(() => _batchBusy = true);
    try {
      await ref
          .read(onlineSourceRepositoryProvider)
          .setSourcesEnabled(targets, enabled);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: enabled ? l10n.osmBatchEnableDone : l10n.osmBatchDisableDone,
        message: enabled
            ? l10n.osmBatchEnableMsg(targets.length)
            : l10n.osmBatchDisableMsg(targets.length),
        severity: ModernToastSeverity.success,
      );
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  Future<void> _confirmAndBatchDelete() async {
    final targets = _batchSelectedUuids.toList(growable: false);
    if (targets.isEmpty || _batchBusy) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l10n.osmBatchDeleteTitle,
        icon: AppIcons.delete,
        maxWidth: 420,
        content: Text(
          l10n.osmBatchDeleteBody(targets.length),
          style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ModernPillButton(
            key: const Key('online_batch_delete_confirm_btn'),
            label: l10n.osmConfirmDeleteCount(targets.length),
            icon: AppIcons.delete,
            variant: ModernButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _batchBusy = true);
    try {
      await ref
          .read(onlineSourceRepositoryProvider)
          .softDeleteSources(targets);
      final chapterCache = ref.read(onlineChapterCacheProvider);
      for (final id in targets) {
        chapterCache.invalidateSource(id);
      }
      if (!mounted) return;
      setState(() {
        if (_selectedUuid != null && _batchSelectedUuids.contains(_selectedUuid)) {
          _selectedUuid = null;
          _jsonCtrl.clear();
          _testReport = null;
        }
        _batchSelectedUuids.clear();
        _batchSelecting = false;
      });
      showModernToast(
        context,
        title: l10n.osmBatchDeleteDone,
        message: l10n.osmBatchDeleteMsg(targets.length),
        severity: ModernToastSeverity.success,
      );
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  OnlineRuleSource? _parseEditorSource() {
    final l10n = AppLocalizations.of(context);
    try {
      final raw = _jsonCtrl.text.trim();
      if (raw.isEmpty) {
        setState(() => _editorError = l10n.osmErrJsonEmpty);
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        setState(() => _editorError = l10n.osmErrSingleObject);
        return null;
      }
      final parsed = OnlineRuleSource.fromRuleJson(
        Map<String, dynamic>.from(decoded),
        uuid: _creatingNew ? '' : (_selectedUuid ?? ''),
      );
      if (parsed.baseUrl.trim().isEmpty) {
        setState(() => _editorError = l10n.osmErrMissingBaseUrl);
        return null;
      }
      setState(() => _editorError = null);
      return parsed;
    } catch (e) {
      setState(() => _editorError = l10n.osmErrJsonSyntax('$e'));
      return null;
    }
  }

  Future<void> _saveCurrentEditor() async {
    final parsed = _parseEditorSource();
    if (parsed == null) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      final saved =
          await ref.read(onlineSourceRepositoryProvider).upsertSource(parsed);
      ref.read(onlineChapterCacheProvider).invalidateSource(saved.uuid);
      if (!mounted) return;
      setState(() {
        _creatingNew = false;
        _selectedUuid = saved.uuid;
        _jsonCtrl.text = saved.toPrettyJson();
        _editorError = null;
        _checkResults.remove(saved.uuid);
      });
      showModernToast(
        context,
        title: l10n.osmSavedTitle,
        message: l10n.osmSavedMsg(saved.name),
        severity: ModernToastSeverity.success,
      );
    } catch (e) {
      if (mounted) setState(() => _editorError = l10n.osmSaveFailed('$e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _runLiveRuleTest() async {
    final parsed = _parseEditorSource();
    if (parsed == null) return;
    setState(() {
      _testing = true;
      _testReport = null;
      _spotCheckReport = null;
    });
    try {
      final report = await ref.read(onlineSourceServiceProvider).testSource(
            source: parsed,
            keyword: _testKeywordCtrl.text.trim(),
            httpProxy: _httpProxy,
          );
      if (!mounted) return;
      setState(() => _testReport = report);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _runVideoSpotCheck() async {
    final parsed = _parseEditorSource();
    if (parsed == null) return;
    setState(() {
      _spotChecking = true;
      _testReport = null;
      _spotCheckReport = null;
    });
    try {
      // On-demand spot-check NEVER marks the source invalid in persistence or
      // invalid-cleanup lists — a single dead route must not invalidate the source.
      final report =
          await ref.read(onlineSourceServiceProvider).probeVideoPlayback(
                source: parsed,
                httpProxy: _httpProxy,
              );
      if (!mounted) return;
      ref
          .read(healthRecorderProvider)
          .record(parsed.uuid, HealthEvent.probe, report.ok, report.latencyMs);
      setState(() => _spotCheckReport = report);
    } finally {
      if (mounted) setState(() => _spotChecking = false);
    }
  }

  String _spotCheckStageLabel(
    OnlineVideoProbeStage stage,
    AppLocalizations l10n,
  ) =>
      switch (stage) {
        OnlineVideoProbeStage.list => l10n.osmSpotCheckStageList,
        OnlineVideoProbeStage.detail => l10n.osmSpotCheckStageDetail,
        OnlineVideoProbeStage.resolve => l10n.osmSpotCheckStageResolve,
        OnlineVideoProbeStage.manifest => l10n.osmSpotCheckStageManifest,
        OnlineVideoProbeStage.segment => l10n.osmSpotCheckStageSegment,
        OnlineVideoProbeStage.directBytes => l10n.osmSpotCheckStageDirect,
        OnlineVideoProbeStage.ok => l10n.osmSpotCheckPlaybackBtn,
      };

  bool _isEditorVideoSource(List<OnlineRuleSource> allSources) {
    if (!_creatingNew && _selectedUuid != null) {
      for (final s in allSources) {
        if (s.uuid == _selectedUuid) return s.mediaType == MediaType.video;
      }
    }
    final raw = _jsonCtrl.text.trim();
    if (raw.isEmpty) return false;
    return RegExp(
      r'"mediaType"\s*:\s*"video"',
      caseSensitive: false,
    ).hasMatch(raw);
  }

  String _engineBadgeLabel(OnlineSourceEngineType engine) => switch (engine) {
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

  String _sourceIdentityKey(OnlineRuleSource s) =>
      '${s.mediaType.value}::${s.normalizedBaseUrl.toLowerCase()}::${s.name.trim().toLowerCase()}';

  void _showImportMenu() {
    final l10n = AppLocalizations.of(context);
    _importMenuFlyout.showFlyout(
      autoModeConfiguration: FlyoutAutoConfiguration(
        preferredMode: FlyoutPlacementMode.bottomLeft,
      ),
      barrierColor: Colors.transparent,
      builder: (ctx) {
        final pal = ctx.palette;
        return Container(
          key: const Key('online_import_dropdown_menu'),
          width: 286,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: pal.elevatedSurface,
            borderRadius: AppRadii.mdAll,
            border: Border.all(color: pal.borderHover),
            boxShadow: pal.overlayShadow(),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ImportMenuOptionRow(
                key: const Key('online_import_paste_btn'),
                icon: AppIcons.code,
                title: l10n.osmPasteJsonBtn,
                subtitle: l10n.osmImportMenuPasteDesc,
                onTap: () {
                  Navigator.of(ctx).pop();
                  unawaited(_showPasteImportDialog());
                },
              ),
              _ImportMenuOptionRow(
                key: const Key('online_import_file_btn'),
                icon: AppIcons.folderOpen,
                title: l10n.osmImportFileBtn,
                subtitle: l10n.osmImportMenuFileDesc,
                onTap: () {
                  Navigator.of(ctx).pop();
                  unawaited(_importFromJsonFile());
                },
              ),
              _ImportMenuOptionRow(
                key: const Key('online_import_url_btn'),
                icon: AppIcons.link,
                title: l10n.osmImportUrlBtn,
                subtitle: l10n.osmImportMenuUrlDesc,
                onTap: () {
                  Navigator.of(ctx).pop();
                  unawaited(_showUrlImportDialog());
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: Container(height: 1, color: pal.borderSubtle),
              ),
              _ImportMenuOptionRow(
                key: const Key('online_connect_server_btn'),
                icon: AppIcons.cloudSync,
                title: l10n.osmConnectServerBtn,
                subtitle: l10n.osmImportMenuServerDesc,
                onTap: () {
                  Navigator.of(ctx).pop();
                  unawaited(_showConnectServerDialog());
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<List<OnlineRuleSource>?> _showSelectiveImportDialog(
    OnlineSourceImportResult importRes,
  ) async {
    final l10n = AppLocalizations.of(context);
    final candidates = importRes.sources;
    final existingSources =
        ref.read(onlineSourcesStreamProvider(null)).asData?.value ??
            const <OnlineRuleSource>[];
    final existingKeys = {for (final s in existingSources) _sourceIdentityKey(s)};
    final existingFlags = [
      for (final c in candidates) existingKeys.contains(_sourceIdentityKey(c)),
    ];
    final hasAnyExisting = existingFlags.any((e) => e);
    final distinctTypes = <MediaType>[];
    for (final t in MediaType.values) {
      if (candidates.any((c) => c.mediaType == t)) {
        distinctTypes.add(t);
      }
    }

    final selectedIndices = <int>{
      for (var i = 0; i < candidates.length; i++) i,
    };
    MediaType? typeFilter;
    final searchCtrl = TextEditingController();

    final picked = await showModernModalDialog<List<OnlineRuleSource>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          final query = searchCtrl.text.trim().toLowerCase();
          final visibleIndices = <int>[];
          for (var i = 0; i < candidates.length; i++) {
            final c = candidates[i];
            if (typeFilter != null && c.mediaType != typeFilter) continue;
            if (query.isNotEmpty) {
              final engineTag = _engineBadgeLabel(c.engineType).toLowerCase();
              final hay =
                  '${c.name} ${c.normalizedBaseUrl} ${c.groupName} $engineTag'
                      .toLowerCase();
              if (!hay.contains(query)) continue;
            }
            visibleIndices.add(i);
          }
          final allVisibleSelected = visibleIndices.isNotEmpty &&
              visibleIndices.every(selectedIndices.contains);
          final isFiltered = typeFilter != null || query.isNotEmpty;

          return ModernModalDialog(
            key: const Key('online_selective_import_dialog'),
            title: l10n.osmSelectiveImportTitle,
            subtitle: importRes.skippedIncompatibleCount > 0
                ? l10n.osmSelectiveImportSubtitleSkipped(
                    candidates.length,
                    importRes.skippedIncompatibleCount,
                  )
                : l10n.osmSelectiveImportSubtitle(candidates.length),
            icon: AppIcons.download,
            maxWidth: 680,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (distinctTypes.length > 1) ...[
                  DesktopHorizontalScrollView(
                    arrowSize: 24,
                    arrowInset: 2,
                    fadeWidth: 24,
                    fadeColor: pal.elevatedSurface,
                    minStep: 140,
                    wheelWithoutShift: true,
                    child: ModernSegmentedControl<MediaType?>(
                      value: typeFilter,
                      compact: true,
                      onChanged: (next) => setDlgState(() => typeFilter = next),
                      options: [
                        ModernOption<MediaType?>(
                          value: null,
                          label: '${l10n.all} (${candidates.length})',
                        ),
                        for (final t in distinctTypes)
                          ModernOption<MediaType?>(
                            value: t,
                            icon: onlineMediaTypeIcon(t),
                            label:
                                '${onlineMediaTypeLabel(t, l10n)} (${candidates.where((c) => c.mediaType == t).length})',
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextBox(
                  key: const Key('online_selective_import_search'),
                  controller: searchCtrl,
                  maxLines: 1,
                  placeholder: l10n.osmSelectiveImportSearchPlaceholder,
                  prefix: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Icon(
                      AppIcons.search,
                      size: 13.5,
                      color: pal.textTertiary,
                    ),
                  ),
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: _softBoxDecoration(pal),
                  onChanged: (_) => setDlgState(() {}),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isFiltered
                            ? l10n.osmSelectiveImportFilteredCount(
                                visibleIndices.length,
                                selectedIndices.length,
                                candidates.length,
                              )
                            : l10n.osmSelectiveImportCount(
                                selectedIndices.length,
                                candidates.length,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ModernPillButton(
                      key: const Key('online_selective_select_all_btn'),
                      label: allVisibleSelected
                          ? l10n.osmSelectiveImportClearAll
                          : l10n.osmSelectiveImportSelectAll,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: visibleIndices.isEmpty
                          ? null
                          : () => setDlgState(() {
                                if (allVisibleSelected) {
                                  selectedIndices.removeAll(visibleIndices);
                                } else {
                                  selectedIndices.addAll(visibleIndices);
                                }
                              }),
                    ),
                    const SizedBox(width: 6),
                    ModernPillButton(
                      key: const Key('online_selective_invert_btn'),
                      label: l10n.osmSelectiveImportInvert,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: visibleIndices.isEmpty
                          ? null
                          : () => setDlgState(() {
                                for (final idx in visibleIndices) {
                                  if (selectedIndices.contains(idx)) {
                                    selectedIndices.remove(idx);
                                  } else {
                                    selectedIndices.add(idx);
                                  }
                                }
                              }),
                    ),
                    if (hasAnyExisting) ...[
                      const SizedBox(width: 6),
                      ModernPillButton(
                        key: const Key('online_selective_only_new_btn'),
                        label: l10n.osmSelectiveImportOnlyNew,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: () => setDlgState(() {
                          selectedIndices.removeWhere(
                            (idx) => visibleIndices.contains(idx),
                          );
                          for (final idx in visibleIndices) {
                            if (!existingFlags[idx]) {
                              selectedIndices.add(idx);
                            }
                          }
                        }),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 320,
                  decoration: BoxDecoration(
                    color: pal.surface2.withValues(alpha: 0.55),
                    borderRadius: AppRadii.mdAll,
                    border: Border.all(color: pal.borderSubtle),
                  ),
                  child: visibleIndices.isEmpty
                      ? Center(
                          child: Text(
                            l10n.osmSelectiveImportNoMatch,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: pal.textTertiary,
                            ),
                          ),
                        )
                      : ListView.separated(
                          primary: false,
                          padding: const EdgeInsets.all(6),
                          itemCount: visibleIndices.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (_, pos) {
                            final idx = visibleIndices[pos];
                            final src = candidates[idx];
                            final checked = selectedIndices.contains(idx);
                            final isExisting = existingFlags[idx];
                            final engineTag = _engineBadgeLabel(src.engineType);
                            final groupText = src.groupName.trim();
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                key: Key('online_selective_item_$idx'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setDlgState(() {
                                  if (checked) {
                                    selectedIndices.remove(idx);
                                  } else {
                                    selectedIndices.add(idx);
                                  }
                                }),
                                child: AnimatedContainer(
                                  duration: AppDurations.fast,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: checked
                                        ? pal.accent.withValues(
                                            alpha: pal.isDark ? 0.17 : 0.08,
                                          )
                                        : Colors.transparent,
                                    borderRadius: AppRadii.smAll,
                                    border: Border.all(
                                      color: checked
                                          ? pal.accent.withValues(
                                              alpha: pal.isDark ? 0.48 : 0.34,
                                            )
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Checkbox(
                                        checked: checked,
                                        onChanged: (v) => setDlgState(() {
                                          if (v == true) {
                                            selectedIndices.add(idx);
                                          } else {
                                            selectedIndices.remove(idx);
                                          }
                                        }),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        onlineMediaTypeIcon(src.mediaType),
                                        size: 14,
                                        color: checked
                                            ? pal.accentText
                                            : pal.textSecondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    src.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: pal.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                if (engineTag.isNotEmpty) ...[
                                                  const SizedBox(width: 6),
                                                  _SelectiveImportTag(
                                                    label: engineTag,
                                                    color: pal.accentText,
                                                  ),
                                                ] else if (src
                                                    .usesJsScript) ...[
                                                  const SizedBox(width: 6),
                                                  _SelectiveImportTag(
                                                    label: 'JS',
                                                    color: src
                                                            .usesIncompatibleNativeApi
                                                        ? pal.danger
                                                        : pal.accentText,
                                                  ),
                                                ],
                                                if (groupText.isNotEmpty &&
                                                    groupText.toLowerCase() !=
                                                        engineTag
                                                            .toLowerCase()) ...[
                                                  const SizedBox(width: 6),
                                                  _SelectiveImportTag(
                                                    label: groupText,
                                                    color: pal.textSecondary,
                                                  ),
                                                ],
                                                if (isExisting) ...[
                                                  const SizedBox(width: 6),
                                                  _SelectiveImportTag(
                                                    label: l10n
                                                        .osmSelectiveImportExistingBadge,
                                                    color: pal.warning,
                                                  ),
                                                ],
                                                if (src.isBrowseOnly) ...[
                                                  const SizedBox(width: 6),
                                                  _SelectiveImportTag(
                                                    label: l10n
                                                        .osmBrowseOnlyBadge,
                                                    color: pal.warning,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              src.normalizedBaseUrl,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: checked
                                                    ? pal.textSecondary
                                                    : pal.textTertiary,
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
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(null),
              ),
              ModernPillButton(
                key: const Key('online_selective_import_confirm_btn'),
                label: l10n.osmSelectiveImportConfirmBtn(
                  selectedIndices.length,
                ),
                icon: AppIcons.download,
                variant: ModernButtonVariant.primary,
                onPressed: selectedIndices.isEmpty
                    ? null
                    : () {
                        final sorted = selectedIndices.toList()..sort();
                        Navigator.of(ctx).pop([
                          for (final idx in sorted) candidates[idx],
                        ]);
                      },
              ),
            ],
          );
        },
      ),
    );
    searchCtrl.dispose();
    return picked;
  }

  Future<void> _commitParsedImport(
    OnlineSourceImportResult importRes, {
    String? fileName,
    bool fromUrl = false,
  }) async {
    if (importRes.sources.isEmpty || !mounted) return;
    final List<OnlineRuleSource> toImport;
    if (importRes.sources.length > 1) {
      final picked = await _showSelectiveImportDialog(importRes);
      if (picked == null || picked.isEmpty || !mounted) return;
      toImport = picked;
    } else {
      toImport = importRes.sources;
    }

    final count = await ref
        .read(onlineSourceRepositoryProvider)
        .importSources(toImport);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final String title;
    final String msg;
    if (fileName != null) {
      title = l10n.osmFileImportOkTitle;
      msg = importRes.skippedIncompatibleCount > 0
          ? l10n.osmImportSkippedMsg(
              count,
              importRes.skippedIncompatibleCount,
            )
          : l10n.osmFileImportOkMsg(fileName, count);
    } else if (fromUrl) {
      title = l10n.osmUrlImportDoneTitle;
      msg = importRes.skippedIncompatibleCount > 0
          ? l10n.osmImportSkippedMsg(
              count,
              importRes.skippedIncompatibleCount,
            )
          : l10n.osmUrlImportDoneMsg(count);
    } else {
      title = l10n.osmImportDoneTitle;
      msg = importRes.skippedIncompatibleCount > 0
          ? l10n.osmImportSkippedMsg(
              count,
              importRes.skippedIncompatibleCount,
            )
          : l10n.osmImportDoneMsg(count);
    }
    showModernToast(
      context,
      title: title,
      message: msg,
      severity: ModernToastSeverity.success,
    );
  }

  Future<void> _showPasteImportDialog() async {
    final l10n = AppLocalizations.of(context);
    final pasteCtrl = TextEditingController();
    String? parseErr;
    OnlineSourceImportResult? parsedResult;
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          return ModernModalDialog(
            title: l10n.osmPasteTitle,
            subtitle: l10n.osmMultiFormatHint,
            icon: AppIcons.code,
            maxWidth: 620,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 260,
                  child: TextBox(
                    key: const Key('online_paste_import_input'),
                    controller: pasteCtrl,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    placeholder: l10n.osmPastePlaceholder,
                    unfocusedColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    decoration: _softBoxDecoration(pal),
                    style: TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 12.5,
                      color: pal.textPrimary,
                    ),
                  ),
                ),
                if (parseErr != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    parseErr!,
                    style: TextStyle(fontSize: 12, color: pal.danger),
                  ),
                ],
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                key: const Key('online_paste_import_submit_btn'),
                label: l10n.osmImportRulesBtn,
                icon: AppIcons.download,
                variant: ModernButtonVariant.primary,
                onPressed: () {
                  try {
                    final importRes = OnlineSourceAdapters.parseAny(
                      pasteCtrl.text,
                    );
                    if (importRes.sources.isEmpty) {
                      setDlgState(() => parseErr = l10n.osmErrNoValidBaseUrl);
                      return;
                    }
                    parsedResult = importRes;
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } catch (e) {
                    setDlgState(() => parseErr = l10n.osmJsonParseFailed('$e'));
                  }
                },
              ),
            ],
          );
        },
      ),
    );
    pasteCtrl.dispose();
    if (parsedResult != null && mounted) {
      await _commitParsedImport(parsedResult!);
    }
  }

  Future<void> _importFromJsonFile() async {
    final l10n = AppLocalizations.of(context);
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Online Source Files',
          extensions: ['json', 'js', 'opml', 'xml', 'txt', 'm3u', 'm3u8'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    try {
      final bytes = await file.readAsBytes();
      final raw = utf8.decode(bytes, allowMalformed: true);
      final importRes = OnlineSourceAdapters.parseAny(
        raw,
        fileNameHint: file.name,
      );
      if (importRes.sources.isEmpty) {
        if (!mounted) return;
        showModernToast(
          context,
          title: l10n.osmImportFailedTitle,
          message: l10n.osmFileNoValidSources,
          severity: ModernToastSeverity.warning,
        );
        return;
      }
      await _commitParsedImport(importRes, fileName: file.name);
    } catch (e) {
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.osmFileImportFailedTitle,
        message: '$e',
        severity: ModernToastSeverity.error,
      );
    }
  }

  Future<void> _showConnectServerDialog() async {
    final l10n = AppLocalizations.of(context);
    final built = await showModernModalDialog<OnlineRuleSource>(
      context: context,
      builder: (_) => _ConnectServerModal(
        softBoxDecoration: _softBoxDecoration,
      ),
    );
    if (built == null || !mounted) return;
    final saved =
        await ref.read(onlineSourceRepositoryProvider).upsertSource(built);
    if (!mounted) return;
    _selectSource(saved);
    showModernToast(
      context,
      title: l10n.osmServerSavedTitle,
      message: l10n.osmServerSavedMsg(saved.name),
      severity: ModernToastSeverity.success,
    );
  }

  Future<void> _showUrlImportDialog() async {
    final l10n = AppLocalizations.of(context);
    final urlCtrl = TextEditingController();
    var busy = false;
    String? err;
    List<OnlineRuleSource>? fetchedSources;
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          return ModernModalDialog(
            title: l10n.osmUrlTitle,
            subtitle: l10n.osmUrlSubtitle,
            icon: AppIcons.link,
            maxWidth: 500,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextBox(
                  key: const Key('online_url_import_input'),
                  controller: urlCtrl,
                  maxLines: 1,
                  placeholder: 'https://example.invalid/rules.json',
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: _softBoxDecoration(pal),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: TextStyle(fontSize: 12, color: pal.danger)),
                ],
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                key: const Key('online_url_import_submit_btn'),
                label: l10n.osmFetchAndImportBtn,
                icon: AppIcons.cloudSync,
                loading: busy,
                variant: ModernButtonVariant.primary,
                onPressed: busy
                    ? null
                    : () async {
                        final url = urlCtrl.text.trim();
                        if (url.isEmpty) {
                          setDlgState(() => err = l10n.osmErrInvalidUrl);
                          return;
                        }
                        setDlgState(() {
                          busy = true;
                          err = null;
                        });
                        try {
                          final fetched = await ref
                              .read(onlineSourceServiceProvider)
                              .fetchSourcesFromUrl(
                                url: url,
                                httpProxy: _httpProxy,
                              );
                          if (fetched.isEmpty) {
                            setDlgState(() {
                              busy = false;
                              err = l10n.osmErrUrlNoValidList;
                            });
                            return;
                          }
                          fetchedSources = fetched;
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          setDlgState(() {
                            busy = false;
                            err = l10n.osmUrlFetchFailed('$e');
                          });
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
    urlCtrl.dispose();
    if (fetchedSources != null && fetchedSources!.isNotEmpty && mounted) {
      await _commitParsedImport(
        OnlineSourceImportResult(sources: fetchedSources!),
        fromUrl: true,
      );
    }
  }

  String _formatCheckFailureReason(
    OnlineSourceCheckResult result,
    AppLocalizations l10n,
  ) {
    return switch (result.failureKind) {
      OnlineSourceCheckFailureKind.unconfiguredRule =>
        l10n.osmValidateErrUnconfigured,
      OnlineSourceCheckFailureKind.incompatibleNativeApi =>
        l10n.osmValidateErrAndroidOnly(result.errorDetail ?? ''),
      OnlineSourceCheckFailureKind.jsSandboxDisabled =>
        l10n.osmValidateErrJsDisabled,
      OnlineSourceCheckFailureKind.timeout => l10n.osmValidateErrTimeout,
      OnlineSourceCheckFailureKind.noResults => l10n.osmValidateErrNoResults,
      OnlineSourceCheckFailureKind.networkOrRuleError =>
        (result.errorDetail?.isNotEmpty ?? false)
            ? result.errorDetail!
            : l10n.osmValidateStatusInvalid,
      null => result.errorDetail ?? l10n.osmValidateStatusInvalid,
    };
  }

  Future<void> _startBatchValidation(List<OnlineRuleSource> targets) async {
    if (targets.isEmpty) return;
    final runId = ++_validateRunId;
    final jsSandboxEnabled = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .onlineSourceSettings
            .enableJsSandbox ??
        true;
    final validator = OnlineSourceValidator(
      service: ref.read(onlineSourceServiceProvider),
      enableJsSandbox: jsSandboxEnabled,
      httpProxy: _httpProxy,
    );
    final repo = ref.read(onlineSourceRepositoryProvider);

    setState(() {
      _validating = true;
      _validateTotal = targets.length;
      for (final src in targets) {
        _checkResults.remove(src.uuid);
      }
    });

    try {
      await validator.checkBatch(
        targets,
        isCancelled: () => !mounted || _validateRunId != runId,
        onSourceStarted: (uuid) {
          if (!mounted || _validateRunId != runId) return;
          setState(() {
            _checkResults[uuid] = OnlineSourceCheckResult(
              sourceUuid: uuid,
              status: OnlineSourceCheckStatus.checking,
            );
          });
        },
        onSourceCompleted: (result) {
          if (!mounted || _validateRunId != runId) return;
          final l10n = AppLocalizations.of(context);
          setState(() {
            _checkResults[result.sourceUuid] = result;
          });
          if (result.latencyMs != null &&
              result.failureKind !=
                  OnlineSourceCheckFailureKind.unconfiguredRule &&
              result.failureKind !=
                  OnlineSourceCheckFailureKind.jsSandboxDisabled &&
              result.failureKind !=
                  OnlineSourceCheckFailureKind.incompatibleNativeApi) {
            ref
                .read(healthRecorderProvider)
                .record(
                  result.sourceUuid,
                  HealthEvent.request,
                  result.isValid ||
                      result.failureKind ==
                          OnlineSourceCheckFailureKind.noResults,
                  result.latencyMs,
                );
          }
          final errText =
              result.isValid ? null : _formatCheckFailureReason(result, l10n);
          unawaited(
            repo.updateLastError(result.sourceUuid, errText).catchError((_) {}),
          );
        },
      );
    } finally {
      if (mounted && _validateRunId == runId) {
        setState(() {
          _validating = false;
          _checkResults.removeWhere((_, r) => r.isChecking);
        });
      }
    }
  }

  void _stopBatchValidation() {
    if (!_validating) return;
    _validateRunId++;
    setState(() {
      _validating = false;
      _checkResults.removeWhere((_, r) => r.isChecking);
    });
  }

  Future<void> _disableInvalidSources(
    List<OnlineRuleSource> invalidSources,
  ) async {
    if (invalidSources.isEmpty || _cleanupBusy || _validating) return;
    final uuids = [for (final s in invalidSources) s.uuid];
    setState(() => _cleanupBusy = true);
    try {
      await ref
          .read(onlineSourceRepositoryProvider)
          .setSourcesEnabled(uuids, false);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: l10n.osmDisableInvalidDoneTitle,
        message: l10n.osmDisableInvalidDoneMsg(uuids.length),
        severity: ModernToastSeverity.success,
      );
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Future<void> _confirmAndRemoveInvalidSources(
    List<OnlineRuleSource> invalidSources,
  ) async {
    if (invalidSources.isEmpty || _cleanupBusy || _validating) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) {
        final pal = ctx.palette;
        return ModernModalDialog(
          key: const Key('online_remove_invalid_confirm_dialog'),
          title: l10n.osmRemoveInvalidTitle,
          icon: AppIcons.delete,
          maxWidth: 480,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.osmRemoveInvalidBody(invalidSources.length),
                style: TextStyle(fontSize: 13.5, color: pal.textSecondary),
              ),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(
                  color: pal.surface2.withValues(alpha: 0.7),
                  borderRadius: AppRadii.smAll,
                  border: Border.all(color: pal.borderSubtle),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(8),
                  itemCount: invalidSources.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, index) {
                    final src = invalidSources[index];
                    final res = _checkResults[src.uuid];
                    final reason = res != null
                        ? _formatCheckFailureReason(res, l10n)
                        : l10n.osmValidateStatusInvalid;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            onlineMediaTypeIcon(src.mediaType),
                            size: 14,
                            color: pal.danger,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                src.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: pal.textPrimary,
                                ),
                              ),
                              Text(
                                reason,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: pal.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          actions: [
            ModernPillButton(
              label: l10n.cancel,
              variant: ModernButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            ModernPillButton(
              key: const Key('online_remove_invalid_confirm_btn'),
              label: l10n.osmConfirmRemoveInvalidBtn(invalidSources.length),
              icon: AppIcons.delete,
              variant: ModernButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final uuids = [for (final s in invalidSources) s.uuid];
    final uuidSet = uuids.toSet();
    setState(() => _cleanupBusy = true);
    try {
      await ref
          .read(onlineSourceRepositoryProvider)
          .softDeleteSources(uuids);
      final chapterCache = ref.read(onlineChapterCacheProvider);
      for (final id in uuids) {
        chapterCache.invalidateSource(id);
      }
      if (!mounted) return;
      setState(() {
        for (final id in uuids) {
          _checkResults.remove(id);
          _batchSelectedUuids.remove(id);
        }
        if (_selectedUuid != null && uuidSet.contains(_selectedUuid)) {
          _selectedUuid = null;
          _jsonCtrl.clear();
          _testReport = null;
        }
      });
      showModernToast(
        context,
        title: l10n.osmRemoveInvalidDoneTitle,
        message: l10n.osmRemoveInvalidDoneMsg(uuids.length),
        severity: ModernToastSeverity.success,
      );
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Future<void> _exportSources(List<OnlineRuleSource> sources) async {
    final l10n = AppLocalizations.of(context);
    if (sources.isEmpty) {
      showModernToast(
        context,
        title: l10n.osmExportEmptyTitle,
        message: l10n.osmExportEmptyMsg,
        severity: ModernToastSeverity.warning,
      );
      return;
    }
    // Share export is intentionally desensitized (Cookie / Authorization /
    // token headers stripped, including Legado inline option blocks).
    final payload = const JsonEncoder.withIndent('  ')
        .convert([for (final s in sources) s.toShareableRuleJson()]);
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.osmExportCopiedTitle,
      message: l10n.osmExportCopiedMsg(sources.length),
      severity: ModernToastSeverity.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final allSources =
        ref.watch(onlineSourcesStreamProvider(null)).asData?.value ??
            const <OnlineRuleSource>[];
    final typeFiltered = _filterType == null
        ? allSources
        : allSources.where((s) => s.mediaType == _filterType).toList();
    final sourceSearchQuery = _sourceSearchCtrl.text.trim().toLowerCase();
    final filtered = sourceSearchQuery.isEmpty
        ? typeFiltered
        : typeFiltered.where((s) {
            final engineLabel = _engineBadgeLabel(s.engineType).toLowerCase();
            return s.name.toLowerCase().contains(sourceSearchQuery) ||
                s.normalizedBaseUrl.toLowerCase().contains(sourceSearchQuery) ||
                s.groupName.toLowerCase().contains(sourceSearchQuery) ||
                s.comment.toLowerCase().contains(sourceSearchQuery) ||
                engineLabel.contains(sourceSearchQuery);
          }).toList();

    // Prune any batch selections or validation results that no longer exist.
    final activeIds = {for (final s in allSources) s.uuid};
    _batchSelectedUuids.removeWhere((id) => !activeIds.contains(id));
    _checkResults.removeWhere((id, _) => !activeIds.contains(id));

    final filteredIds = {for (final s in filtered) s.uuid};
    final allFilteredSelected = filteredIds.isNotEmpty &&
        filteredIds.every(_batchSelectedUuids.contains);

    final invalidFiltered = filtered
        .where((s) => _checkResults[s.uuid]?.isInvalid == true)
        .toList(growable: false);
    final validFilteredCount = filtered
        .where((s) => _checkResults[s.uuid]?.isValid == true)
        .length;
    final completedFilteredCount = validFilteredCount + invalidFiltered.length;
    final showValidateBanner = _validating || completedFilteredCount > 0;

    if (_pendingAutoValidate && filtered.isNotEmpty && !_validating) {
      _pendingAutoValidate = false;
      final targets = List<OnlineRuleSource>.of(filtered);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_validating) {
          unawaited(_startBatchValidation(targets));
        }
      });
    }

    if (!_creatingNew &&
        _selectedUuid == null &&
        filtered.isNotEmpty &&
        _jsonCtrl.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !_creatingNew &&
            _selectedUuid == null &&
            filtered.isNotEmpty) {
          _selectSource(filtered.first);
        }
      });
    }

    return ModernModalDialog(
      title: l10n.osmDialogTitle,
      subtitle: l10n.osmDialogSubtitle,
      icon: AppIcons.globe,
      maxWidth: 920,
      content: SizedBox(
        height: 552,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---- Top Filter Segmented Bar ----
            DesktopHorizontalScrollView(
              arrowSize: 26,
              arrowInset: 2,
              fadeWidth: 32,
              fadeColor: pal.elevatedSurface,
              minStep: 180,
              wheelWithoutShift: true,
              child: ModernSegmentedControl<MediaType?>(
                value: _filterType,
                compact: true,
                onChanged: (t) => setState(() => _filterType = t),
                options: [
                  ModernOption<MediaType?>(
                    value: null,
                    label: '${l10n.all} (${allSources.length})',
                  ),
                  for (final t in MediaType.values)
                    ModernOption<MediaType?>(
                      value: t,
                      icon: onlineMediaTypeIcon(t),
                      label:
                          '${onlineMediaTypeLabel(t, l10n)} (${allSources.where((s) => s.mediaType == t).length})',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // ---- Primary Import / Export / Batch Actions ----
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FlyoutTarget(
                  controller: _importMenuFlyout,
                  child: ModernPillButton(
                    key: const Key('online_import_menu_btn'),
                    icon: AppIcons.download,
                    label: l10n.osmImportMenuBtn,
                    trailing: const Icon(AppIcons.chevronDown, size: 11),
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: _showImportMenu,
                  ),
                ),
                ModernPillButton(
                  key: const Key('online_new_template_btn'),
                  icon: AppIcons.add,
                  label: l10n.osmNewTemplateBtn,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: () =>
                      _loadNewTemplate(_filterType ?? MediaType.book),
                ),
                ModernPillButton(
                  key: const Key('online_export_copy_btn'),
                  icon: AppIcons.copy,
                  label: l10n.osmExportCopyBtn,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: () => _exportSources(filtered),
                ),
                if (filtered.isNotEmpty)
                  ModernPillButton(
                    key: const Key('source_health'),
                    icon: AppIcons.history,
                    label: l10n.healthTitle,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () async {
                      final chosen = await showSourceHealth(context, filtered);
                      if (mounted && chosen != null) _selectSource(chosen);
                    },
                  ),
                if (filtered.isNotEmpty || _validating)
                  ModernPillButton(
                    key: const Key('online_validate_sources_btn'),
                    icon: _validating ? AppIcons.close : AppIcons.flash,
                    label: _validating
                        ? l10n.osmStopValidateBtn
                        : l10n.osmValidateSourcesBtn,
                    compact: true,
                    variant: _validating
                        ? ModernButtonVariant.danger
                        : ModernButtonVariant.subtle,
                    onPressed: _validating
                        ? _stopBatchValidation
                        : () => unawaited(_startBatchValidation(filtered)),
                  ),
                if (allSources.isNotEmpty)
                  ModernPillButton(
                    key: const Key('online_batch_mode_btn'),
                    icon: _batchSelecting
                        ? AppIcons.check
                        : AppIcons.checkboxMultiple,
                    label: _batchSelecting
                        ? l10n.osmBatchFinishBtn
                        : l10n.osmBatchManageBtn,
                    compact: true,
                    variant: _batchSelecting
                        ? ModernButtonVariant.primary
                        : ModernButtonVariant.subtle,
                    onPressed: _toggleBatchMode,
                  ),
              ],
            ),

            // ---- Source Health-Check Banner & One-Click Invalid Cleanup ----
            if (showValidateBanner) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (_) {
                  final hasInvalid = invalidFiltered.isNotEmpty;
                  final allOk = !_validating &&
                      !hasInvalid &&
                      completedFilteredCount > 0;
                  final Color bg;
                  final Color border;
                  final Color fg;
                  if (_validating) {
                    bg = pal.accentSoft;
                    border = pal.accent.withValues(alpha: 0.25);
                    fg = pal.accentText;
                  } else if (hasInvalid) {
                    bg = pal.danger.withValues(alpha: 0.09);
                    border = pal.danger.withValues(alpha: 0.30);
                    fg = pal.danger;
                  } else {
                    bg = pal.success.withValues(alpha: 0.11);
                    border = pal.success.withValues(alpha: 0.32);
                    fg = pal.success;
                  }
                  final totalForProgress = _validateTotal > 0
                      ? _validateTotal
                      : filtered.length;
                  final ratio = totalForProgress > 0
                      ? (completedFilteredCount / totalForProgress)
                          .clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    key: const Key('online_validate_banner'),
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (_validating)
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: ProgressRing(
                                  strokeWidth: 2,
                                  activeColor: pal.accent,
                                ),
                              )
                            else
                              Icon(
                                allOk ? AppIcons.checkCircle : AppIcons.warning,
                                size: 15,
                                color: fg,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _validating
                                    ? l10n.osmValidateProgress(
                                        completedFilteredCount,
                                        totalForProgress,
                                        validFilteredCount,
                                        invalidFiltered.length,
                                      )
                                    : (allOk
                                        ? l10n.osmValidateAllHealthy(
                                            validFilteredCount,
                                          )
                                        : l10n.osmValidateSummary(
                                            validFilteredCount,
                                            invalidFiltered.length,
                                          )),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ),
                            if (hasInvalid) ...[
                              const SizedBox(width: 8),
                              ModernPillButton(
                                key: const Key(
                                  'online_disable_invalid_sources_btn',
                                ),
                                icon: AppIcons.prohibited,
                                label: l10n.osmDisableInvalidBtn,
                                compact: true,
                                variant: ModernButtonVariant.subtle,
                                onPressed: (_validating || _cleanupBusy)
                                    ? null
                                    : () => _disableInvalidSources(
                                          invalidFiltered,
                                        ),
                              ),
                              const SizedBox(width: 6),
                              ModernPillButton(
                                key: const Key(
                                  'online_remove_invalid_sources_btn',
                                ),
                                icon: AppIcons.delete,
                                label: l10n.osmRemoveInvalidBtn(
                                  invalidFiltered.length,
                                ),
                                compact: true,
                                loading: _cleanupBusy,
                                variant: ModernButtonVariant.danger,
                                onPressed: (_validating || _cleanupBusy)
                                    ? null
                                    : () => _confirmAndRemoveInvalidSources(
                                          invalidFiltered,
                                        ),
                              ),
                            ],
                            if (!_validating) ...[
                              const SizedBox(width: 4),
                              ModernIconButton(
                                key: const Key('online_validate_dismiss_btn'),
                                icon: AppIcons.close,
                                tooltip: l10n.osmValidateClearTooltip,
                                size: 26,
                                iconSize: 13,
                                onPressed: () =>
                                    setState(() => _checkResults.clear()),
                              ),
                            ],
                          ],
                        ),
                        if (_validating) ...[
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
                                    widthFactor: ratio > 0 ? ratio : 0.08,
                                    child: Container(color: pal.accent),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],

            // ---- Batch Selection Bar (visible in batch mode) ----
            if (_batchSelecting) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: pal.surface2,
                  borderRadius: AppRadii.mdAll,
                  border: Border.all(color: pal.borderHover),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pal.accentSoft,
                        borderRadius: AppRadii.fullAll,
                      ),
                      child: Text(
                        l10n.osmBatchSelectedCount(
                          _batchSelectedUuids.length,
                          filtered.length,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pal.accentText,
                        ),
                      ),
                    ),
                    ModernPillButton(
                      key: const Key('online_batch_select_all_btn'),
                      label: allFilteredSelected
                          ? l10n.osmDeselectAll
                          : l10n.osmSelectAllVisible(filtered.length),
                      compact: true,
                      onPressed: filtered.isEmpty
                          ? null
                          : () => _selectAllFiltered(filtered),
                    ),
                    ModernPillButton(
                      label: l10n.osmInvertSelection,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: filtered.isEmpty
                          ? null
                          : () => _invertFilteredSelection(filtered),
                    ),
                    ModernPillButton(
                      label: l10n.osmBatchEnableBtn,
                      compact: true,
                      onPressed: _batchSelectedUuids.isEmpty || _batchBusy
                          ? null
                          : () => _batchSetEnabled(true),
                    ),
                    ModernPillButton(
                      label: l10n.osmBatchDisableBtn,
                      compact: true,
                      onPressed: _batchSelectedUuids.isEmpty || _batchBusy
                          ? null
                          : () => _batchSetEnabled(false),
                    ),
                    ModernPillButton(
                      key: const Key('online_batch_delete_btn'),
                      icon: AppIcons.delete,
                      label:
                          l10n.osmDeleteSelectedBtn(_batchSelectedUuids.length),
                      compact: true,
                      loading: _batchBusy,
                      variant: ModernButtonVariant.danger,
                      onPressed: _batchSelectedUuids.isEmpty || _batchBusy
                          ? null
                          : _confirmAndBatchDelete,
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // ---- Split Body: Source List (left) + JSON Editor & Live Tester (right) ----
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left List (with integrated live search box)
                  Container(
                    width: 288,
                    decoration: BoxDecoration(
                      color: pal.surface2.withValues(alpha: 0.65),
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(color: pal.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (allSources.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                            child: SizedBox(
                              height: 32,
                              child: TextBox(
                                key: const Key(
                                  'online_manager_source_search_input',
                                ),
                                controller: _sourceSearchCtrl,
                                maxLines: 1,
                                placeholder: l10n.osmSearchSourcesPlaceholder,
                                placeholderStyle: TextStyle(
                                  fontSize: 12,
                                  color: pal.textTertiary,
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: pal.textPrimary,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                unfocusedColor: Colors.transparent,
                                highlightColor: Colors.transparent,
                                decoration: _softBoxDecoration(pal),
                                prefix: Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Icon(
                                    AppIcons.search,
                                    size: 13,
                                    color: pal.textTertiary,
                                  ),
                                ),
                                suffix: sourceSearchQuery.isNotEmpty
                                    ? Padding(
                                        padding: const EdgeInsets.only(right: 2),
                                        child: ModernIconButton(
                                          key: const Key(
                                            'online_manager_source_search_clear',
                                          ),
                                          icon: AppIcons.close,
                                          size: 22,
                                          iconSize: 11,
                                          onPressed: () {
                                            _sourceSearchCtrl.clear();
                                            setState(() {});
                                          },
                                        ),
                                      )
                                    : null,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ),
                        Expanded(
                          child: filtered.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          sourceSearchQuery.isNotEmpty
                                              ? AppIcons.search
                                              : AppIcons.globe,
                                          size: 30,
                                          color: pal.textTertiary,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          sourceSearchQuery.isNotEmpty
                                              ? l10n.osmSearchNoMatchTitle
                                              : l10n.osmEmptyTitle,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: pal.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          sourceSearchQuery.isNotEmpty
                                              ? l10n.osmSearchNoMatchSubtitle
                                              : l10n.osmEmptySubtitle,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: pal.textTertiary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(8),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 4),
                                  itemBuilder: (context, index) {
                                    final src = filtered[index];
                                    final selected = !_creatingNew &&
                                        src.uuid == _selectedUuid;
                                    final checked =
                                        _batchSelectedUuids.contains(src.uuid);
                                    final jsSandboxEnabled = ref
                                            .watch(appSettingsProvider)
                                            .asData
                                            ?.value
                                            .onlineSourceSettings
                                            .enableJsSandbox ??
                                        true;
                                    final checkResult = _checkResults[src.uuid];
                                    final checkFailureReason =
                                        checkResult != null &&
                                                checkResult.isInvalid
                                            ? _formatCheckFailureReason(
                                                checkResult,
                                                l10n,
                                              )
                                            : null;
                                    return _SourceListTile(
                                      source: src,
                                      selected: selected,
                                      batchSelecting: _batchSelecting,
                                      batchChecked: checked,
                                      jsSandboxEnabled: jsSandboxEnabled,
                                      checkResult: checkResult,
                                      checkFailureReason: checkFailureReason,
                                      onTap: () {
                                        if (_batchSelecting) {
                                          _toggleBatchItem(src.uuid);
                                        } else {
                                          _selectSource(src);
                                        }
                                      },
                                      onToggleBatch: (_) =>
                                          _toggleBatchItem(src.uuid),
                                      onToggleEnabled: (enabled) => ref
                                          .read(onlineSourceRepositoryProvider)
                                          .setEnabled(src.uuid, enabled),
                                      onDelete: () async {
                                        await ref
                                            .read(
                                              onlineSourceRepositoryProvider,
                                            )
                                            .softDeleteSource(src.uuid);
                                        ref
                                            .read(onlineChapterCacheProvider)
                                            .invalidateSource(src.uuid);
                                        if (mounted) {
                                          setState(() {
                                            _checkResults.remove(src.uuid);
                                            if (_selectedUuid == src.uuid) {
                                              _selectedUuid = null;
                                              _jsonCtrl.clear();
                                              _testReport = null;
                                              _spotCheckReport = null;
                                            }
                                          });
                                        }
                                      },
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Right JSON Rule Editor + Live Tester
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _creatingNew
                                  ? l10n.osmEditorNewTitle
                                  : l10n.osmEditorTitle,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: pal.textPrimary,
                              ),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in MediaType.values)
                                  _MiniTemplateLink(
                                    label: l10n.osmTemplateSuffix(
                                      onlineMediaTypeLabel(t, l10n),
                                    ),
                                    onTap: () => _loadNewTemplate(t),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: TextBox(
                            key: const Key('online_rule_json_editor'),
                            controller: _jsonCtrl,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            placeholder: l10n.osmEditorPlaceholder,
                            unfocusedColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            decoration: _softBoxDecoration(pal),
                            style: TextStyle(
                              fontFamily: 'Consolas',
                              fontSize: 12,
                              height: 1.45,
                              color: pal.textPrimary,
                            ),
                          ),
                        ),
                        if (_editorError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _editorError!,
                            style: TextStyle(fontSize: 12, color: pal.danger),
                          ),
                        ],
                        const SizedBox(height: 10),
                        // Live Tester & Save Bar
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 34,
                                child: TextBox(
                                  controller: _testKeywordCtrl,
                                  maxLines: 1,
                                  placeholder: l10n.osmTestQueryPlaceholder,
                                  unfocusedColor: Colors.transparent,
                                  highlightColor: Colors.transparent,
                                  decoration: _softBoxDecoration(
                                    pal,
                                    radius: AppRadii.full,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ModernPillButton(
                              key: const Key('online_test_rule_btn'),
                              icon: AppIcons.sparkles,
                              label: l10n.osmTestRuleBtn,
                              compact: true,
                              loading: _testing,
                              onPressed: _testing ? null : _runLiveRuleTest,
                            ),
                            if (_isEditorVideoSource(allSources)) ...[
                              const SizedBox(width: 8),
                              Tooltip(
                                message: l10n.osmSpotCheckPlaybackTooltip,
                                child: ModernPillButton(
                                  key: const Key(
                                    'online_spot_check_playback_btn',
                                  ),
                                  icon: AppIcons.play,
                                  label: l10n.osmSpotCheckPlaybackBtn,
                                  compact: true,
                                  loading: _spotChecking,
                                  variant: ModernButtonVariant.subtle,
                                  onPressed: _spotChecking
                                      ? null
                                      : _runVideoSpotCheck,
                                ),
                              ),
                            ],
                            const SizedBox(width: 8),
                            ModernPillButton(
                              key: const Key('online_save_rule_btn'),
                              icon: AppIcons.check,
                              label: l10n.osmSaveRuleBtn,
                              compact: true,
                              loading: _saving,
                              variant: ModernButtonVariant.primary,
                              onPressed: _saving ? null : _saveCurrentEditor,
                            ),
                          ],
                        ),
                        if (_spotCheckReport != null) ...[
                          const SizedBox(height: 8),
                          Builder(
                            builder: (_) {
                              final rep = _spotCheckReport!;
                              final tone = rep.ok ? pal.success : pal.danger;
                              final metaParts = <String>[
                                if (!rep.ok)
                                  _spotCheckStageLabel(rep.stage, l10n),
                                if (rep.host != null &&
                                    rep.host!.trim().isNotEmpty)
                                  rep.host!.trim(),
                                if (rep.httpStatus != null)
                                  'HTTP ${rep.httpStatus}',
                                if (rep.testedRoute != null &&
                                    rep.testedRoute!.trim().isNotEmpty)
                                  rep.testedRoute!.trim(),
                                if (rep.ok && rep.bytesRead > 0)
                                  '${(rep.bytesRead / 1024).toStringAsFixed(1)} KB',
                                if (rep.latencyMs != null)
                                  '${rep.latencyMs} ms',
                              ];
                              return Container(
                                key: const Key('online_spot_check_report_card'),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: tone.withValues(alpha: 0.12),
                                  borderRadius: AppRadii.smAll,
                                  border: Border.all(
                                    color: tone.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rep.summary,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: tone,
                                      ),
                                    ),
                                    if (metaParts.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          metaParts.join(' · '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: pal.textSecondary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        if (_testReport != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color:
                                  (_testReport!.ok ? pal.success : pal.danger)
                                      .withValues(alpha: 0.12),
                              borderRadius: AppRadii.smAll,
                              border: Border.all(
                                color:
                                    (_testReport!.ok ? pal.success : pal.danger)
                                        .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _testReport!.summary,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _testReport!.ok
                                        ? pal.success
                                        : pal.danger,
                                  ),
                                ),
                                if (_testReport!.firstResultTitle != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      '${l10n.osmTestFirstHit(_testReport!.firstResultTitle!)}'
                                      '${_testReport!.firstChapterTitle != null ? l10n.osmTestFirstChapter(_testReport!.firstChapterTitle!) : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: pal.textSecondary,
                                      ),
                                    ),
                                  ),
                                if (_testReport!.contentPreview != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      l10n.osmTestPreview(
                                        _testReport!.contentPreview!,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: pal.textSecondary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        ModernPillButton(
          label: l10n.close,
          variant: ModernButtonVariant.subtle,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _MiniTemplateLink extends StatelessWidget {
  const _MiniTemplateLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: pal.surface2,
            borderRadius: AppRadii.fullAll,
            border: Border.all(color: pal.borderSubtle),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: pal.accentText),
          ),
        ),
      ),
    );
  }
}

class _SourceListTile extends StatelessWidget {
  const _SourceListTile({
    required this.source,
    required this.selected,
    required this.batchSelecting,
    required this.batchChecked,
    required this.jsSandboxEnabled,
    this.checkResult,
    this.checkFailureReason,
    required this.onTap,
    required this.onToggleBatch,
    required this.onToggleEnabled,
    required this.onDelete,
  });

  final OnlineRuleSource source;
  final bool selected;
  final bool batchSelecting;
  final bool batchChecked;
  final bool jsSandboxEnabled;
  final OnlineSourceCheckResult? checkResult;
  final String? checkFailureReason;
  final VoidCallback onTap;
  final ValueChanged<bool?> onToggleBatch;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final highlighted = batchSelecting ? batchChecked : selected;
    final isInvalid = checkResult?.isInvalid == true;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: highlighted
                ? pal.accent.withValues(alpha: pal.isDark ? 0.18 : 0.09)
                : (isInvalid
                    ? pal.danger.withValues(alpha: 0.05)
                    : pal.surface1),
            borderRadius: AppRadii.smAll,
            border: Border.all(
              color: highlighted
                  ? pal.accent.withValues(alpha: pal.isDark ? 0.50 : 0.36)
                  : (isInvalid
                      ? pal.danger.withValues(alpha: 0.38)
                      : pal.borderSubtle),
            ),
          ),
          child: Row(
            children: [
              if (batchSelecting) ...[
                Checkbox(
                  checked: batchChecked,
                  onChanged: onToggleBatch,
                ),
                const SizedBox(width: 8),
              ],
              Icon(
                onlineMediaTypeIcon(source.mediaType),
                size: 16,
                color: isInvalid
                    ? pal.danger
                    : (source.enabled ? pal.accent : pal.textTertiary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            source.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: source.enabled
                                  ? pal.textPrimary
                                  : pal.textTertiary,
                            ),
                          ),
                        ),
                        if (checkResult != null) ...[
                          const SizedBox(width: 4),
                          _SourceCheckBadge(
                            sourceUuid: source.uuid,
                            result: checkResult!,
                            failureReason: checkFailureReason,
                          ),
                        ] else if (source.lastError != null &&
                            source.lastError!.trim().isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: l10n.osmValidatePrevErrorTooltip(
                              source.lastError!,
                            ),
                            child: Icon(
                              AppIcons.warning,
                              size: 13,
                              color: pal.warning,
                            ),
                          ),
                        ],
                        if (source.isBrowseOnly) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: l10n.osmBrowseOnlyTooltip,
                            child: Container(
                              key: Key(
                                'online_source_browse_only_badge_${source.uuid}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: pal.warning.withValues(alpha: 0.16),
                                borderRadius: AppRadii.xsAll,
                              ),
                              child: Text(
                                l10n.osmBrowseOnlyBadge,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: pal.warning,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (source.engineType != OnlineSourceEngineType.rule) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: pal.accent.withValues(alpha: 0.14),
                              borderRadius: AppRadii.xsAll,
                            ),
                            child: Text(
                              switch (source.engineType) {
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
                              },
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: pal.accent,
                              ),
                            ),
                          ),
                        ] else if (source.usesJsScript) ...[
                          const SizedBox(width: 4),
                          Builder(
                            builder: (_) {
                              final incompatible =
                                  source.usesIncompatibleNativeApi;
                              final fields = source.unsupportedScriptFields
                                  .take(3)
                                  .join(', ');
                              final Color badgeColor;
                              final String tip;
                              if (incompatible) {
                                badgeColor = pal.danger;
                                tip = l10n.osmJsTooltipAndroidOnly(fields);
                              } else if (jsSandboxEnabled) {
                                badgeColor = pal.accent;
                                tip = l10n.osmJsTooltipSandboxEnabled(fields);
                              } else {
                                badgeColor = pal.warning;
                                tip = l10n.osmJsTooltipSandboxDisabled(fields);
                              }
                              return Tooltip(
                                message: tip,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.16),
                                    borderRadius: AppRadii.xsAll,
                                  ),
                                  child: Text(
                                    'JS',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    Text(
                      source.normalizedBaseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: highlighted ? pal.textSecondary : pal.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!batchSelecting) ...[
                Transform.scale(
                  scale: 0.78,
                  child: ToggleSwitch(
                    checked: source.enabled,
                    onChanged: onToggleEnabled,
                  ),
                ),
                ModernIconButton(
                  icon: AppIcons.delete,
                  tooltip: l10n.osmDeleteSourceTooltip,
                  size: 26,
                  iconSize: 14,
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceCheckBadge extends StatelessWidget {
  const _SourceCheckBadge({
    required this.sourceUuid,
    required this.result,
    this.failureReason,
  });

  final String sourceUuid;
  final OnlineSourceCheckResult result;
  final String? failureReason;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    if (result.isChecking) {
      return SizedBox(
        key: Key('online_source_badge_checking_$sourceUuid'),
        width: 12,
        height: 12,
        child: ProgressRing(
          strokeWidth: 1.8,
          activeColor: pal.accent,
        ),
      );
    }

    if (result.isValid) {
      final ms = result.latencyMs ?? 0;
      final (String label, String tip) = switch (result.probeMode) {
        'explore' => (
            l10n.osmValidateStatusExploreOk,
            l10n.osmValidateExploreOkTooltip(result.hitCount, ms),
          ),
        'search' => (
            l10n.osmValidateStatusSearchOk,
            l10n.osmValidateSearchOkTooltip(result.hitCount, ms),
          ),
        'lx_init' => (
            l10n.osmValidateStatusLxOk,
            l10n.osmValidateLxOkTooltip(result.hitCount, ms),
          ),
        _ => (
            l10n.osmValidateStatusValid,
            l10n.osmValidateValidTooltip(result.hitCount, ms),
          ),
      };
      return Tooltip(
        message: tip,
        child: Container(
          key: Key('online_source_badge_valid_$sourceUuid'),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          decoration: BoxDecoration(
            color: pal.success.withValues(alpha: 0.16),
            borderRadius: AppRadii.xsAll,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: pal.success,
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: failureReason ?? l10n.osmValidateStatusInvalid,
      child: Container(
        key: Key('online_source_badge_invalid_$sourceUuid'),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: pal.danger.withValues(alpha: 0.16),
          borderRadius: AppRadii.xsAll,
        ),
        child: Text(
          l10n.osmValidateStatusInvalid,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: pal.danger,
          ),
        ),
      ),
    );
  }
}

class _ImportMenuOptionRow extends StatefulWidget {
  const _ImportMenuOptionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  State<_ImportMenuOptionRow> createState() => _ImportMenuOptionRowState();
}

class _ImportMenuOptionRowState extends State<_ImportMenuOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? pal.surface3 : Colors.transparent,
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  widget.icon,
                  size: 14,
                  color: _hovered ? pal.accent : pal.textSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: pal.textTertiary,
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

class _SelectiveImportTag extends StatelessWidget {
  const _SelectiveImportTag({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: pal.surface1.withValues(alpha: pal.isDark ? 0.72 : 0.92),
        borderRadius: AppRadii.xsAll,
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ConnectServerModal extends StatefulWidget {
  const _ConnectServerModal({required this.softBoxDecoration});

  final WidgetStateProperty<BoxDecoration> Function(AppPalette pal)
      softBoxDecoration;

  @override
  State<_ConnectServerModal> createState() => _ConnectServerModalState();
}

class _ConnectServerModalState extends State<_ConnectServerModal> {
  OnlineSourceEngineType _engine = OnlineSourceEngineType.jellyfin;
  MediaType _mediaType = MediaType.video;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();
  final TextEditingController _userIdCtrl = TextEditingController();
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _userIdCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final isJfOrEmby = _engine == OnlineSourceEngineType.jellyfin ||
        _engine == OnlineSourceEngineType.emby;
    final isSubsonic = _engine == OnlineSourceEngineType.subsonic;
    final isOpds = _engine == OnlineSourceEngineType.opds;
    final isPodcast = _engine == OnlineSourceEngineType.podcastRss;

    final urlHint = switch (_engine) {
      OnlineSourceEngineType.jellyfin => 'http://192.168.1.10:8096',
      OnlineSourceEngineType.emby => 'http://192.168.1.10:8096',
      OnlineSourceEngineType.subsonic => 'http://192.168.1.10:4533',
      OnlineSourceEngineType.opds => 'http://192.168.1.10:8080/opds',
      OnlineSourceEngineType.podcastRss => 'https://example.invalid/feed.xml',
      _ => 'https://example.invalid',
    };

    return ModernModalDialog(
      key: const Key('online_connect_server_dialog'),
      title: l10n.osmConnectServerTitle,
      subtitle: l10n.osmConnectServerSubtitle,
      icon: AppIcons.cloudSync,
      maxWidth: 620,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesktopHorizontalScrollView(
              arrowSize: 24,
              arrowInset: 2,
              fadeWidth: 24,
              fadeColor: pal.elevatedSurface,
              minStep: 140,
              wheelWithoutShift: true,
              child: ModernSegmentedControl<OnlineSourceEngineType>(
                key: const Key('online_server_type_selector'),
                value: _engine,
                compact: true,
                onChanged: (next) {
                  setState(() {
                    _engine = next;
                    _err = null;
                    _mediaType = switch (next) {
                      OnlineSourceEngineType.jellyfin ||
                      OnlineSourceEngineType.emby =>
                        MediaType.video,
                      OnlineSourceEngineType.opds => MediaType.book,
                      OnlineSourceEngineType.subsonic ||
                      OnlineSourceEngineType.podcastRss =>
                        MediaType.audio,
                      _ => MediaType.book,
                    };
                  });
                },
                options: [
                  ModernOption(
                    value: OnlineSourceEngineType.jellyfin,
                    label: l10n.osmServerTypeJellyfin,
                    icon: AppIcons.video,
                  ),
                  ModernOption(
                    value: OnlineSourceEngineType.emby,
                    label: l10n.osmServerTypeEmby,
                    icon: AppIcons.video,
                  ),
                  ModernOption(
                    value: OnlineSourceEngineType.subsonic,
                    label: l10n.osmServerTypeSubsonic,
                    icon: AppIcons.audio,
                  ),
                  ModernOption(
                    value: OnlineSourceEngineType.opds,
                    label: l10n.osmServerTypeOpds,
                    icon: AppIcons.book,
                  ),
                  ModernOption(
                    value: OnlineSourceEngineType.podcastRss,
                    label: l10n.osmServerTypePodcast,
                    icon: AppIcons.audio,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            InfoLabel(
              label: l10n.osmServerNameLabel,
              child: TextBox(
                key: const Key('online_server_name_input'),
                controller: _nameCtrl,
                maxLines: 1,
                unfocusedColor: Colors.transparent,
                highlightColor: Colors.transparent,
                decoration: widget.softBoxDecoration(pal),
              ),
            ),
            const SizedBox(height: 10),
            InfoLabel(
              label: l10n.osmServerUrlLabel,
              child: TextBox(
                key: const Key('online_server_url_input'),
                controller: _urlCtrl,
                maxLines: 1,
                placeholder: urlHint,
                unfocusedColor: Colors.transparent,
                highlightColor: Colors.transparent,
                decoration: widget.softBoxDecoration(pal),
              ),
            ),
            if (isJfOrEmby) ...[
              const SizedBox(height: 10),
              InfoLabel(
                label: l10n.osmServerApiKeyLabel,
                child: PasswordBox(
                  key: const Key('online_server_apikey_input'),
                  controller: _apiKeyCtrl,
                  revealMode: PasswordRevealMode.peekAlways,
                ),
              ),
              const SizedBox(height: 10),
              InfoLabel(
                label: l10n.osmServerUserIdLabel,
                child: TextBox(
                  controller: _userIdCtrl,
                  maxLines: 1,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: widget.softBoxDecoration(pal),
                ),
              ),
            ],
            if (isOpds || isSubsonic) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: InfoLabel(
                      label: l10n.osmServerUsernameLabel,
                      child: TextBox(
                        key: const Key('online_server_username_input'),
                        controller: _userCtrl,
                        maxLines: 1,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: widget.softBoxDecoration(pal),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InfoLabel(
                      label: l10n.osmServerPasswordLabel,
                      child: PasswordBox(
                        key: const Key('online_server_password_input'),
                        controller: _passCtrl,
                        revealMode: PasswordRevealMode.peekAlways,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (!isPodcast && !isSubsonic) ...[
              const SizedBox(height: 10),
              InfoLabel(
                label: l10n.osmServerMediaTypeLabel,
                child: ModernSegmentedControl<MediaType>(
                  value: _mediaType,
                  compact: true,
                  onChanged: (t) => setState(() => _mediaType = t),
                  options: [
                    for (final t in isOpds
                        ? const [MediaType.book, MediaType.comic]
                        : const [
                            MediaType.video,
                            MediaType.audio,
                            MediaType.book,
                          ])
                      ModernOption(
                        value: t,
                        label: onlineMediaTypeLabel(t, l10n),
                        icon: onlineMediaTypeIcon(t),
                      ),
                  ],
                ),
              ),
            ],
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(_err!, style: TextStyle(fontSize: 12, color: pal.danger)),
            ],
          ],
        ),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(null),
        ),
        ModernPillButton(
          key: const Key('online_server_save_btn'),
          label: l10n.osmServerConnectSaveBtn,
          icon: AppIcons.check,
          variant: ModernButtonVariant.primary,
          onPressed: () {
            final url = _urlCtrl.text.trim();
            if (!url.startsWith('http://') && !url.startsWith('https://')) {
              setState(() => _err = l10n.osmErrInvalidUrl);
              return;
            }
            final OnlineRuleSource built;
            if (isJfOrEmby) {
              built = OnlineSourceAdapters.buildJellyfinOrEmbySource(
                engine: _engine,
                name: _nameCtrl.text,
                serverUrl: url,
                apiKey: _apiKeyCtrl.text,
                userId: _userIdCtrl.text,
                mediaType: _mediaType,
              );
            } else if (isSubsonic) {
              built = OnlineSourceAdapters.buildSubsonicSource(
                name: _nameCtrl.text,
                serverUrl: url,
                username: _userCtrl.text,
                password: _passCtrl.text,
              );
            } else if (isOpds) {
              built = OnlineSourceAdapters.buildOpdsSource(
                name: _nameCtrl.text,
                opdsUrl: url,
                username: _userCtrl.text,
                password: _passCtrl.text,
                mediaType: _mediaType,
              );
            } else {
              built = OnlineSourceAdapters.buildPodcastRssSource(
                name: _nameCtrl.text,
                feedUrl: url,
              );
            }
            Navigator.of(context).pop(built);
          },
        ),
      ],
    );
  }
}
