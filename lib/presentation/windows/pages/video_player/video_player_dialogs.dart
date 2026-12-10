import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/video_title_cleaner.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';

WidgetStateProperty<BoxDecoration> _dialogInputDecoration(AppPalette pal) =>
    WidgetStateProperty.resolveWith<BoxDecoration>(
      (states) => BoxDecoration(
        color: states.isFocused ? pal.surface1 : pal.surface2,
        borderRadius: AppRadii.smAll,
        border: Border.all(
          color: states.isFocused
              ? pal.accent.withValues(alpha: 0.6)
              : pal.borderSubtle,
          width: 1,
        ),
      ),
    );

/// Dialog for managing user-configured custom danmaku API sources (shared
/// between SettingsPage and the built-in VideoPlayerPage).
Future<void> showDanmakuSourcesManagerDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModernModalDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => const _DanmakuSourcesManagerDialog(),
  );
}

class _DanmakuSourcesManagerDialog extends ConsumerStatefulWidget {
  const _DanmakuSourcesManagerDialog();

  @override
  ConsumerState<_DanmakuSourcesManagerDialog> createState() =>
      _DanmakuSourcesManagerDialogState();
}

class _DanmakuSourcesManagerDialogState
    extends ConsumerState<_DanmakuSourcesManagerDialog> {
  String? _testingSourceId;
  final Map<String, ({bool ok, String message})> _testResults = {};

  Future<void> _testSource(DanmakuSourceConfig src) async {
    if (_testingSourceId != null) return;
    final proxy =
        ref.read(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy;
    setState(() {
      _testingSourceId = src.id;
      _testResults.remove(src.id);
    });
    final sw = Stopwatch()..start();
    try {
      int count;
      if (src.apiType == DanmakuApiType.directUrl) {
        final probeUrl = src.baseUrl
            .trim()
            .replaceAll('{title}', 'test')
            .replaceAll('{query}', 'test')
            .replaceAll('{episode}', '1');
        final comments = await ref.read(danmakuServiceProvider).fetchDirectUrl(
              url: probeUrl,
              headers: src.customHeaders,
              httpProxy: proxy,
            );
        count = comments.length;
      } else {
        final candidates = await ref.read(danmakuServiceProvider).searchEpisodes(
              query: '动画',
              sources: [src.copyWith(enabled: true)],
              httpProxy: proxy,
            );
        count = candidates.length;
      }
      sw.stop();
      if (!mounted) return;
      final sec = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
      setState(() {
        _testingSourceId = null;
        _testResults[src.id] = (
          ok: true,
          message: AppLocalizations.of(context).vpDlgTestDanmakuOk(sec, count),
        );
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _testingSourceId = null;
        _testResults[src.id] = (
          ok: false,
          message: AppLocalizations.of(context).vpDlgTestDanmakuFail('$e'),
        );
      });
    }
  }

  Future<void> _openSourceEditor({DanmakuSourceConfig? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final urlCtrl = TextEditingController(text: existing?.baseUrl ?? '');
    final searchPathCtrl =
        TextEditingController(text: existing?.searchPath ?? '');
    final commentPathCtrl =
        TextEditingController(text: existing?.commentPath ?? '');
    final headerKeyCtrl = TextEditingController(
      text: existing != null && existing.customHeaders.isNotEmpty
          ? existing.customHeaders.keys.first
          : '',
    );
    final headerValCtrl = TextEditingController(
      text: existing != null && existing.customHeaders.isNotEmpty
          ? existing.customHeaders.values.first
          : '',
    );
    var apiType = existing?.apiType ?? DanmakuApiType.dandanplay;

    final saved = await showModernModalDialog<DanmakuSourceConfig>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final l10n = AppLocalizations.of(ctx);
          final pal = ctx.palette;
          final soft = _dialogInputDecoration(pal);
          final urlHint = switch (apiType) {
            DanmakuApiType.dandanplay => 'https://your-danmaku-server.example',
            DanmakuApiType.genericApi =>
              'https://api.example.com/search?query={query}',
            DanmakuApiType.directUrl =>
              'https://danmaku.example.com/{title}.xml',
          };

          void submit() {
            final url = urlCtrl.text.trim();
            if (url.isEmpty) return;
            final name = nameCtrl.text.trim().isEmpty
                ? (Uri.tryParse(url)?.host ??
                    l10n.vpDlgCustomDanmakuDefaultName)
                : nameCtrl.text.trim();
            final headers = <String, String>{};
            final hk = headerKeyCtrl.text.trim();
            final hv = headerValCtrl.text.trim();
            if (hk.isNotEmpty && hv.isNotEmpty) {
              headers[hk] = hv;
            }
            Navigator.of(ctx).pop(
              DanmakuSourceConfig(
                id: existing?.id ?? const Uuid().v4(),
                name: name,
                baseUrl: url,
                apiType: apiType,
                enabled: existing?.enabled ?? true,
                searchPath: searchPathCtrl.text.trim(),
                commentPath: commentPathCtrl.text.trim(),
                customHeaders: headers,
              ),
            );
          }

          return ModernModalDialog(
            title: existing == null
                ? l10n.vpDlgAddDanmakuTitle
                : l10n.vpDlgEditDanmakuTitle,
            subtitle: l10n.vpDlgDanmakuEditorSubtitle,
            icon: AppIcons.danmaku,
            maxWidth: 490,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.vpDlgProtocolType,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                ModernSegmentedControl<DanmakuApiType>(
                  value: apiType,
                  compact: true,
                  onChanged: (v) => setDlgState(() => apiType = v),
                  options: [
                    ModernOption(
                      value: DanmakuApiType.dandanplay,
                      label: l10n.vpDlgProtoDandan,
                    ),
                    ModernOption(
                      value: DanmakuApiType.genericApi,
                      label: l10n.vpDlgProtoGeneric,
                    ),
                    ModernOption(
                      value: DanmakuApiType.directUrl,
                      label: l10n.vpDlgProtoDirect,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.vpDlgDanmakuName,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: nameCtrl,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                    decoration: soft,
                    placeholder: l10n.vpDlgDanmakuNamePlaceholder,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.vpDlgDanmakuUrl,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: urlCtrl,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                    decoration: soft,
                    placeholder: urlHint,
                    onSubmitted: (_) => submit(),
                  ),
                ),
                if (apiType == DanmakuApiType.genericApi) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.vpDlgSearchPathOpt,
                              style: TextStyle(
                                fontSize: 12,
                                color: pal.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 34,
                              child: TextBox(
                                controller: searchPathCtrl,
                                maxLines: 1,
                                unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                                decoration: soft,
                                placeholder: '/search?q={query}',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.vpDlgCommentPathOpt,
                              style: TextStyle(
                                fontSize: 12,
                                color: pal.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 34,
                              child: TextBox(
                                controller: commentPathCtrl,
                                maxLines: 1,
                                unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                                decoration: soft,
                                placeholder: '/comment/{id}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  l10n.vpDlgCustomHeadersOpt,
                  style: TextStyle(fontSize: 12, color: pal.textSecondary),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 34,
                        child: TextBox(
                          controller: headerKeyCtrl,
                          maxLines: 1,
                          unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                          decoration: soft,
                          placeholder: l10n.vpDlgHeaderNamePlaceholder,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 34,
                        child: TextBox(
                          controller: headerValCtrl,
                          maxLines: 1,
                          unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                          decoration: soft,
                          placeholder: l10n.vpDlgHeaderValuePlaceholder,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                label: l10n.save,
                variant: ModernButtonVariant.primary,
                onPressed: submit,
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    urlCtrl.dispose();
    searchPathCtrl.dispose();
    commentPathCtrl.dispose();
    headerKeyCtrl.dispose();
    headerValCtrl.dispose();

    if (saved == null || !mounted) return;
    final current = ref.read(appSettingsProvider).asData?.value.videoPlayerSettings ??
        const VideoPlayerSettings();
    final list = List<DanmakuSourceConfig>.of(current.danmakuSources);
    final idx = list.indexWhere((s) => s.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await ref
        .read(appSettingsProvider.notifier)
        .updateVideoPlayerSettings(current.copyWith(danmakuSources: list));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final playerSettings =
        ref.watch(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    final sources = playerSettings.danmakuSources;

    return ModernModalDialog(
      title: l10n.stDanmakuSourcesTitle,
      subtitle: l10n.vpDlgDanmakuManagerSubtitle,
      icon: AppIcons.danmaku,
      maxWidth: 540,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sources.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: pal.surface2,
                borderRadius: AppRadii.mdAll,
                border: Border.all(color: pal.borderSubtle),
              ),
              child: Column(
                children: [
                  Icon(AppIcons.danmaku, size: 28, color: pal.textTertiary),
                  const SizedBox(height: 8),
                  Text(
                    l10n.vpDlgNoDanmakuSourcesTitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.vpDlgNoDanmakuSourcesHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sources.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final src = sources[idx];
                  final protoLabel = switch (src.apiType) {
                    DanmakuApiType.dandanplay => l10n.vpDlgProtoDandanShort,
                    DanmakuApiType.genericApi => l10n.vpDlgProtoGenericShort,
                    DanmakuApiType.directUrl => l10n.vpDlgProtoDirect,
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: pal.surface2,
                      borderRadius: AppRadii.smAll,
                      border: Border.all(color: pal.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      src.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: pal.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pal.accentSoft,
                                      borderRadius: AppRadii.fullAll,
                                    ),
                                    child: Text(
                                      protoLabel,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: pal.accentText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                src.baseUrl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: pal.textSecondary,
                                ),
                              ),
                              if (_testResults[src.id] case final result?) ...[
                                const SizedBox(height: 3),
                                Text(
                                  result.message,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color:
                                        result.ok ? pal.success : pal.danger,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        ModernPillButton(
                          label: l10n.vpDlgTestDanmakuBtn,
                          compact: true,
                          loading: _testingSourceId == src.id,
                          variant: ModernButtonVariant.subtle,
                          onPressed: _testingSourceId != null
                              ? null
                              : () => _testSource(src),
                        ),
                        const SizedBox(width: 6),
                        ToggleSwitch(
                          checked: src.enabled,
                          onChanged: (v) async {
                            final next = [
                              for (final s in sources)
                                if (s.id == src.id) s.copyWith(enabled: v) else s,
                            ];
                            await ref
                                .read(appSettingsProvider.notifier)
                                .updateVideoPlayerSettings(
                                  playerSettings.copyWith(danmakuSources: next),
                                );
                          },
                        ),
                        const SizedBox(width: 4),
                        ModernIconButton(
                          icon: AppIcons.edit,
                          tooltip: l10n.edit,
                          onPressed: () => _openSourceEditor(existing: src),
                        ),
                        ModernIconButton(
                          icon: AppIcons.delete,
                          tooltip: l10n.delete,
                          color: pal.danger,
                          onPressed: () async {
                            final next =
                                sources.where((s) => s.id != src.id).toList();
                            await ref
                                .read(appSettingsProvider.notifier)
                                .updateVideoPlayerSettings(
                                  playerSettings.copyWith(danmakuSources: next),
                                );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
      actions: [
        ModernPillButton(
          icon: AppIcons.add,
          label: l10n.vpDlgAddDanmakuBtn,
          variant: ModernButtonVariant.subtle,
          onPressed: () => _openSourceEditor(),
        ),
        ModernPillButton(
          label: l10n.done,
          variant: ModernButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Interactive dialog for loading local danmaku, direct URL danmaku, or
/// matching/searching online danmaku from user-configured custom sources.
Future<({String label, List<DanmakuComment> comments})?>
    showDanmakuLoaderDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String nativeVideoPath,
  required String videoTitle,
}) async {
  return showModernModalDialog<({String label, List<DanmakuComment> comments})>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _DanmakuLoaderDialog(
      nativeVideoPath: nativeVideoPath,
      videoTitle: videoTitle,
    ),
  );
}

class _DanmakuLoaderDialog extends ConsumerStatefulWidget {
  const _DanmakuLoaderDialog({
    required this.nativeVideoPath,
    required this.videoTitle,
  });

  final String nativeVideoPath;
  final String videoTitle;

  @override
  ConsumerState<_DanmakuLoaderDialog> createState() =>
      _DanmakuLoaderDialogState();
}

class _DanmakuLoaderDialogState extends ConsumerState<_DanmakuLoaderDialog> {
  late final TextEditingController _queryCtrl;
  final TextEditingController _directUrlCtrl = TextEditingController();

  bool _loading = false;
  bool _fetchingComments = false;
  String? _error;
  List<DanmakuMatchCandidate> _candidates = const [];

  @override
  void initState() {
    super.initState();
    _queryCtrl = TextEditingController(
      text: cleanVideoTitleForScrape(widget.videoTitle).query,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings =
          ref.read(appSettingsProvider).asData?.value.videoPlayerSettings;
      if (settings != null && settings.enabledDanmakuSources.isNotEmpty) {
        _autoMatch();
      }
    });
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _directUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _autoMatch() async {
    final appSettings = ref.read(appSettingsProvider).asData?.value;
    final sources = appSettings?.videoPlayerSettings.enabledDanmakuSources ?? const [];
    if (sources.isEmpty) {
      setState(
        () => _error = AppLocalizations.of(context).vpDlgErrNoEnabledDanmaku,
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(danmakuServiceProvider).matchVideoFile(
            nativeVideoPath: widget.nativeVideoPath,
            fallbackTitle: widget.videoTitle,
            sources: sources,
            httpProxy: appSettings?.videoScraperSettings.httpProxy,
          );
      if (!mounted) return;
      setState(() {
        _candidates = rankDanmakuCandidatesForTitle(list, widget.videoTitle);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _search() async {
    final q = _queryCtrl.text.trim();
    if (q.isEmpty) return;
    final appSettings = ref.read(appSettingsProvider).asData?.value;
    final sources = appSettings?.videoPlayerSettings.enabledDanmakuSources ?? const [];
    if (sources.isEmpty) {
      setState(
        () => _error = AppLocalizations.of(context).vpDlgErrNoEnabledDanmaku,
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(danmakuServiceProvider).searchEpisodes(
            query: q,
            sources: sources,
            httpProxy: appSettings?.videoScraperSettings.httpProxy,
          );
      if (!mounted) return;
      setState(() {
        _candidates = rankDanmakuCandidatesForTitle(list, widget.videoTitle);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _applyCandidate(DanmakuMatchCandidate cand) async {
    final appSettings = ref.read(appSettingsProvider).asData?.value;
    final sources = appSettings?.videoPlayerSettings.danmakuSources ?? const [];
    final src = sources.where((s) => s.id == cand.sourceId).firstOrNull;
    if (src == null) return;
    setState(() {
      _fetchingComments = true;
      _error = null;
    });
    try {
      final comments = await ref.read(danmakuServiceProvider).fetchComments(
            candidate: cand,
            source: src,
            httpProxy: appSettings?.videoScraperSettings.httpProxy,
          );
      if (!mounted) return;
      Navigator.of(context).pop((
        label: '${cand.animeTitle} · ${cand.episodeTitle}',
        comments: comments,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context).vpDlgErrFetchDanmaku('$e');
        _fetchingComments = false;
      });
    }
  }

  Future<void> _pickLocalFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Danmaku Files',
          extensions: ['xml', 'ass', 'json'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    setState(() => _fetchingComments = true);
    try {
      final comments =
          await ref.read(danmakuServiceProvider).loadLocalDanmakuFile(file.path);
      if (!mounted) return;
      Navigator.of(context).pop((label: file.name, comments: comments));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context).vpDlgErrParseLocalDanmaku('$e');
        _fetchingComments = false;
      });
    }
  }

  Future<void> _loadDirectUrl() async {
    final url = _directUrlCtrl.text.trim();
    if (url.isEmpty) return;
    final proxy =
        ref.read(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy;
    setState(() {
      _fetchingComments = true;
      _error = null;
    });
    try {
      final comments = await ref.read(danmakuServiceProvider).fetchDirectUrl(
            url: url,
            httpProxy: proxy,
          );
      if (!mounted) return;
      Navigator.of(context).pop((label: url, comments: comments));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context).vpDlgErrDirectDanmaku('$e');
        _fetchingComments = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final soft = _dialogInputDecoration(pal);
    final playerSettings =
        ref.watch(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    final enabledCount = playerSettings.enabledDanmakuSources.length;

    return ModernModalDialog(
      title: l10n.vpDlgDanmakuPickerTitle,
      subtitle: enabledCount > 0
          ? l10n.vpDlgDanmakuPickerSubEnabled(enabledCount)
          : l10n.vpDlgDanmakuPickerSubNone,
      icon: AppIcons.danmaku,
      maxWidth: 580,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ModernPillButton(
                icon: AppIcons.folderOpen,
                label: l10n.vpDlgLoadLocalDanmakuBtn,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _fetchingComments ? null : _pickLocalFile,
              ),
              ModernPillButton(
                icon: AppIcons.settings,
                label: l10n.vpDlgManageDanmakuCountBtn(enabledCount),
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: () async {
                  await showDanmakuSourcesManagerDialog(context, ref);
                  if (mounted) setState(() {});
                },
              ),
              if (enabledCount > 0)
                ModernPillButton(
                  icon: AppIcons.sparkles,
                  label: l10n.vpDlgAutoMatchFileBtn,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: _loading || _fetchingComments ? null : _autoMatch,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: _queryCtrl,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                    decoration: soft,
                    placeholder: l10n.vpDlgDanmakuSearchPlaceholder,
                    onSubmitted: (_) => _search(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.search,
                label: l10n.vpDlgSearchDanmakuBtn,
                loading: _loading,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: _loading || _fetchingComments ? null : _search,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: TextBox(
                    controller: _directUrlCtrl,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                    decoration: soft,
                    placeholder: l10n.vpDlgDirectUrlPlaceholder,
                    onSubmitted: (_) => _loadDirectUrl(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                label: l10n.vpDlgLoadDirectBtn,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _fetchingComments ? null : _loadDirectUrl,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: pal.danger),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 240,
            child: _fetchingComments
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProgressRing(activeColor: pal.accent),
                        const SizedBox(height: 10),
                        Text(
                          l10n.vpDlgParsingDanmaku,
                          style: TextStyle(color: pal.textSecondary),
                        ),
                      ],
                    ),
                  )
                : _loading
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ProgressRing(activeColor: pal.accent),
                            const SizedBox(height: 10),
                            Text(
                              l10n.vpDlgSearchingDanmaku,
                              style: TextStyle(color: pal.textSecondary),
                            ),
                          ],
                        ),
                      )
                    : _candidates.isEmpty
                    ? Center(
                        child: Text(
                          enabledCount == 0
                              ? l10n.vpDlgDanmakuEmptyNoSource
                              : l10n.vpDlgDanmakuEmptyNoMatch,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: pal.textTertiary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _candidates.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, idx) {
                          final cand = _candidates[idx];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: pal.surface2,
                              borderRadius: AppRadii.smAll,
                              border: Border.all(color: pal.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cand.animeTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${cand.episodeTitle} · ${cand.sourceName}',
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
                                const SizedBox(width: 8),
                                ModernPillButton(
                                  label: l10n.vpDlgLoadBtn,
                                  compact: true,
                                  variant: ModernButtonVariant.primary,
                                  onPressed: () => _applyCandidate(cand),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      actions: [
        ModernPillButton(
          label: l10n.close,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Interactive dialog for searching & downloading online subtitles
/// (OpenSubtitles REST API v1 and/or user-configured custom subtitle API).
Future<({String label, String content, String? savedPath})?>
    showOnlineSubtitleSearchDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String nativeVideoPath,
  required String videoTitle,
}) async {
  return showModernModalDialog<
      ({String label, String content, String? savedPath})>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _OnlineSubtitleSearchDialog(
      nativeVideoPath: nativeVideoPath,
      videoTitle: videoTitle,
    ),
  );
}

class _OnlineSubtitleSearchDialog extends ConsumerStatefulWidget {
  const _OnlineSubtitleSearchDialog({
    required this.nativeVideoPath,
    required this.videoTitle,
  });

  final String nativeVideoPath;
  final String videoTitle;

  @override
  ConsumerState<_OnlineSubtitleSearchDialog> createState() =>
      _OnlineSubtitleSearchDialogState();
}

class _OnlineSubtitleSearchDialogState
    extends ConsumerState<_OnlineSubtitleSearchDialog> {
  late final TextEditingController _queryCtrl;
  final TextEditingController _osKeyCtrl = TextEditingController();
  final TextEditingController _customApiCtrl = TextEditingController();

  String _language = 'zh-cn';
  bool _searching = false;
  bool _downloading = false;
  bool _showConfig = false;
  String? _error;
  List<OnlineSubtitleCandidate> _results = const [];

  @override
  void initState() {
    super.initState();
    final cleaned = cleanVideoTitleForScrape(widget.videoTitle).query;
    _queryCtrl = TextEditingController(
      text: cleaned.isNotEmpty ? cleaned : widget.videoTitle,
    );
    final ps =
        ref.read(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    _osKeyCtrl.text = ps.openSubtitlesApiKey;
    _customApiCtrl.text = ps.customSubtitleApiUrl;
    _showConfig = !ps.hasOpenSubtitlesKey && !ps.hasCustomSubtitleApi;

    if (!_showConfig) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search();
      });
    }
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _osKeyCtrl.dispose();
    _customApiCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProviderConfig() async {
    final current =
        ref.read(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
          current.copyWith(
            openSubtitlesApiKey: _osKeyCtrl.text.trim(),
            customSubtitleApiUrl: _customApiCtrl.text.trim(),
          ),
        );
    if (!mounted) return;
    setState(() {
      _showConfig = false;
      _error = null;
    });
    await _search();
  }

  Future<void> _search() async {
    final q = _queryCtrl.text.trim();
    if (q.isEmpty) return;
    final appSettings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final list = await ref.read(subtitleServiceProvider).searchOnlineSubtitles(
            query: q,
            language: _language,
            playerSettings: appSettings.videoPlayerSettings,
            httpProxy: appSettings.videoScraperSettings.httpProxy,
          );
      if (!mounted) return;
      setState(() {
        _results = list;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = '$e';
      setState(() {
        if (msg.contains('NO_SUBTITLE_PROVIDER')) {
          _showConfig = true;
          _error = AppLocalizations.of(context).vpDlgSubErrNoConfig;
        } else {
          _error = msg.replaceFirst('Bad state: ', '');
        }
        _searching = false;
      });
    }
  }

  Future<void> _downloadAndApply(
    OnlineSubtitleCandidate cand, {
    required bool saveToDisk,
  }) async {
    final l10n = AppLocalizations.of(context);
    final appSettings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    setState(() {
      _downloading = true;
      _error = null;
    });
    try {
      final payload =
          await ref.read(subtitleServiceProvider).downloadOnlineSubtitle(
                candidate: cand,
                playerSettings: appSettings.videoPlayerSettings,
                httpProxy: appSettings.videoScraperSettings.httpProxy,
              );
      if (payload == null || payload.content.trim().isEmpty) {
        throw StateError(l10n.vpDlgSubErrEmptyContent);
      }
      String? savedPath;
      if (saveToDisk) {
        savedPath =
            await ref.read(subtitleServiceProvider).saveSubtitleBesideVideo(
                  nativeVideoPath: widget.nativeVideoPath,
                  fileName: payload.suggestedFileName,
                  content: payload.content,
                );
      }
      if (!mounted) return;
      Navigator.of(context).pop((
        label: '${cand.language.toUpperCase()} · ${cand.title}',
        content: payload.content,
        savedPath: savedPath,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = l10n.vpDlgSubErrDownload('$e');
        _downloading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final soft = _dialogInputDecoration(pal);

    return ModernModalDialog(
      title: l10n.vpSearchOnlineSubBtn,
      subtitle: l10n.vpDlgSubSearchSubtitle,
      icon: AppIcons.subtitles,
      maxWidth: 600,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: _queryCtrl,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                    decoration: soft,
                    placeholder: l10n.vpDlgSubQueryPlaceholder,
                    onSubmitted: (_) => _search(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ModernDropdownPill<String>(
                value: _language,
                compact: true,
                onChanged: (v) {
                  setState(() => _language = v);
                  if (!_showConfig) _search();
                },
                options: [
                  ModernOption(value: 'zh-cn', label: l10n.vpDlgLangZhCn),
                  ModernOption(value: 'zh-tw', label: l10n.vpDlgLangZhTw),
                  const ModernOption(value: 'en', label: 'English'),
                  ModernOption(value: 'ja', label: l10n.vpDlgLangJa),
                  ModernOption(value: 'all', label: l10n.vpDlgLangAll),
                ],
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.search,
                label: l10n.odSearchBtn,
                loading: _searching,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: _searching || _downloading ? null : _search,
              ),
              const SizedBox(width: 6),
              ModernIconButton(
                icon: AppIcons.settings,
                tooltip: l10n.vpDlgSubConfigTooltip,
                onPressed: () => setState(() => _showConfig = !_showConfig),
              ),
            ],
          ),
          if (_showConfig) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pal.surface2,
                borderRadius: AppRadii.mdAll,
                border: Border.all(color: pal.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.vpDlgOpenSubKeyLabel,
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 34,
                    child: TextBox(
                      controller: _osKeyCtrl,
                      maxLines: 1,
                      obscureText: true,
                      unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                      decoration: soft,
                      placeholder: l10n.vpDlgOpenSubKeyPlaceholder,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.vpDlgCustomSubApiLabel('{lang}', '{query}'),
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 34,
                    child: TextBox(
                      controller: _customApiCtrl,
                      maxLines: 1,
                      unfocusedColor: Colors.transparent,
        highlightColor: Colors.transparent,
                      decoration: soft,
                      placeholder:
                          'https://sub.example.com/search?query={query}&lang={lang}',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ModernPillButton(
                      label: l10n.vpDlgSaveConfigAndSearch,
                      compact: true,
                      variant: ModernButtonVariant.primary,
                      onPressed: _saveProviderConfig,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: pal.danger),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 250,
            child: _downloading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProgressRing(activeColor: pal.accent),
                        const SizedBox(height: 10),
                        Text(
                          l10n.vpDlgDownloadingSub,
                          style: TextStyle(color: pal.textSecondary),
                        ),
                      ],
                    ),
                  )
                : _results.isEmpty
                    ? Center(
                        child: Text(
                          l10n.vpDlgSubIdleHint,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: pal.textTertiary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, idx) {
                          final cand = _results[idx];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: pal.surface2,
                              borderRadius: AppRadii.smAll,
                              border: Border.all(color: pal.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cand.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${cand.language.toUpperCase()} · ${cand.format.toUpperCase()}'
                                        '${cand.downloadCount != null ? l10n.vpDlgSubDownloadsCount(cand.downloadCount!) : ''}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: pal.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ModernPillButton(
                                  label: l10n.vpDlgLoadBtn,
                                  compact: true,
                                  variant: ModernButtonVariant.subtle,
                                  onPressed: () => _downloadAndApply(
                                    cand,
                                    saveToDisk: false,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                ModernPillButton(
                                  label: l10n.vpDlgSaveAndLoadBtn,
                                  compact: true,
                                  variant: ModernButtonVariant.primary,
                                  onPressed: () => _downloadAndApply(
                                    cand,
                                    saveToDisk: true,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      actions: [
        ModernPillButton(
          label: l10n.close,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
