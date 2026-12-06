import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/library/library_controller.dart';
import '../../../application/library/video_scraper_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/utils/video_title_cleaner.dart';
import '../../../domain/entities/media_chapter.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/reader_settings.dart';
import '../../../domain/entities/video_scrape_result.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Opens a dialog allowing the user to manually edit a single episode's season
/// (numbered season, Specials/OVA, or any user-defined custom season name),
/// episode number, title, overview, and thumbnail, OR search TMDB / Bangumi
/// to fetch and apply an official episode/movie (or batch-apply an entire season).
Future<bool> showVideoEpisodeEditDialog({
  required BuildContext context,
  required MediaItemWithProgress seriesEntry,
  required MediaChapter chapter,
  required int initialSeason,
  String? initialSeasonName,
  required int initialEpisode,
  required List<MediaChapter> sameSeasonChapters,
  List<MediaChapter> allSeriesChapters = const [],
  List<String> existingCustomSeasons = const [],
}) async {
  final changed = await showModernModalDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _VideoEpisodeEditDialog(
      seriesEntry: seriesEntry,
      chapter: chapter,
      initialSeason: initialSeason,
      initialSeasonName: initialSeasonName,
      initialEpisode: initialEpisode,
      sameSeasonChapters: sameSeasonChapters,
      allSeriesChapters: allSeriesChapters,
      existingCustomSeasons: existingCustomSeasons,
    ),
  );
  return changed ?? false;
}

class _VideoEpisodeEditDialog extends ConsumerStatefulWidget {
  const _VideoEpisodeEditDialog({
    required this.seriesEntry,
    required this.chapter,
    required this.initialSeason,
    this.initialSeasonName,
    required this.initialEpisode,
    required this.sameSeasonChapters,
    required this.allSeriesChapters,
    required this.existingCustomSeasons,
  });

  final MediaItemWithProgress seriesEntry;
  final MediaChapter chapter;
  final int initialSeason;
  final String? initialSeasonName;
  final int initialEpisode;
  final List<MediaChapter> sameSeasonChapters;
  final List<MediaChapter> allSeriesChapters;
  final List<String> existingCustomSeasons;

  @override
  ConsumerState<_VideoEpisodeEditDialog> createState() =>
      _VideoEpisodeEditDialogState();
}

class _VideoEpisodeEditDialogState
    extends ConsumerState<_VideoEpisodeEditDialog> {
  static const String _newCustomChoice = '__new_custom__';
  static const List<String> _customSeasonPresets = [
    '最终季',
    '完结篇',
    '剧场版',
    '外传',
  ];

  late final TextEditingController _titleController;
  late final TextEditingController _summaryController;
  late final TextEditingController _episodeNumController;
  late final TextEditingController _customSeasonController;
  late final TextEditingController _searchSeriesController;
  late final TextEditingController _remoteSeasonController;

  late String _seasonChoice;
  late VideoScraperSource _source;
  late List<MediaChapter> _sameFolderSiblings;

  bool _applySeasonToFolder = false;
  bool _saving = false;
  bool _loadingRemote = false;
  String? _remoteError;
  bool _hasSearchedRemote = false;
  String? _activeCoverKey;

  List<VideoScrapeCandidate> _seriesCandidates = const [];
  VideoScrapeCandidate? _selectedSeries;
  List<VideoEpisodeMetadata> _remoteEpisodes = const [];

  bool get _isCustomSeasonSelected =>
      _seasonChoice == _newCustomChoice || _seasonChoice.startsWith('custom:');

  int get _resolvedNumericSeason {
    if (_seasonChoice.startsWith('s:')) {
      return int.tryParse(_seasonChoice.substring(2)) ?? 1;
    }
    return 1;
  }

  String? get _resolvedCustomSeasonName {
    if (!_isCustomSeasonSelected) return null;
    final typed = _customSeasonController.text.trim();
    if (typed.isNotEmpty) return typed;
    if (_seasonChoice.startsWith('custom:')) {
      return _seasonChoice.substring('custom:'.length).trim();
    }
    return null;
  }

  String _parentDir(String relPath) {
    final norm = relPath.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final idx = norm.lastIndexOf('/');
    return idx <= 0 ? '' : norm.substring(0, idx);
  }

  @override
  void initState() {
    super.initState();
    _activeCoverKey = widget.chapter.coverCacheKey;

    final initCustom = widget.initialSeasonName?.trim() ?? '';
    if (initCustom.isNotEmpty) {
      _seasonChoice = widget.existingCustomSeasons.contains(initCustom)
          ? 'custom:$initCustom'
          : _newCustomChoice;
      _customSeasonController = TextEditingController(text: initCustom);
    } else {
      final safeS =
          (widget.initialSeason >= 0 && widget.initialSeason <= 12)
              ? widget.initialSeason
              : 1;
      _seasonChoice = 's:$safeS';
      _customSeasonController = TextEditingController();
    }

    _titleController = TextEditingController(text: widget.chapter.title);
    _summaryController =
        TextEditingController(text: widget.chapter.summary ?? '');
    _episodeNumController =
        TextEditingController(text: '${widget.initialEpisode}');

    // Suggest custom season name as initial query if this episode lives in a
    // named spin-off / theatrical subfolder; otherwise use cleaned series title.
    final cleanedSeries = cleanVideoTitleForScrape(widget.seriesEntry.item.title);
    final initialQuery = (initCustom.isNotEmpty && initCustom != '剧场版')
        ? initCustom
        : cleanedSeries.query;
    _searchSeriesController = TextEditingController(text: initialQuery);
    _remoteSeasonController = TextEditingController(
      text: '${widget.initialSeason > 0 ? widget.initialSeason : 1}',
    );

    _source = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings
            .preferredSource ??
        VideoScraperSource.auto;

    // Identify sibling chapters sitting inside the exact same subfolder
    // (excluding flat series root so we don't accidentally move unrelated seasons).
    final seriesRootNorm = widget.seriesEntry.item.relativePath
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
    final chParent = _parentDir(widget.chapter.relativePath);
    if (chParent.isNotEmpty && chParent.toLowerCase() != seriesRootNorm) {
      _sameFolderSiblings = widget.allSeriesChapters
          .where(
            (c) =>
                _parentDir(c.relativePath).toLowerCase() ==
                chParent.toLowerCase(),
          )
          .toList();
    } else {
      _sameFolderSiblings = const [];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _episodeNumController.dispose();
    _customSeasonController.dispose();
    _searchSeriesController.dispose();
    _remoteSeasonController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomEpisodeCover() async {
    const typeGroup = XTypeGroup(
      label: 'Images',
      extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || !mounted) return;
    setState(() => _saving = true);
    try {
      final newKey = await ref
          .read(videoScraperControllerProvider.notifier)
          .updateEpisodeCustomCover(
            mediaItemUuid: widget.seriesEntry.item.uuid,
            chapterUuid: widget.chapter.uuid,
            imageBytes: bytes,
          );
      if (mounted) {
        setState(() => _activeCoverKey = newKey);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveManual() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final epNum = int.tryParse(_episodeNumController.text.trim()) ??
        widget.initialEpisode;
    final customName = _resolvedCustomSeasonName;
    final numericSeason = customName == null ? _resolvedNumericSeason : null;

    setState(() => _saving = true);
    try {
      await ref
          .read(videoScraperControllerProvider.notifier)
          .updateEpisodeManual(
            mediaItemUuid: widget.seriesEntry.item.uuid,
            chapterUuid: widget.chapter.uuid,
            title: title,
            summary: _summaryController.text.trim(),
            seasonNumber: numericSeason,
            seasonName: customName,
            episodeNumber: epNum,
            extraChapterUuidsForSeason: _applySeasonToFolder
                ? [for (final s in _sameFolderSiblings) s.uuid]
                : const [],
          );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _searchSeriesAndEpisodes() async {
    final query = _searchSeriesController.text.trim();
    if (query.isEmpty) return;
    final remoteSeason =
        int.tryParse(_remoteSeasonController.text.trim()) ?? 1;

    setState(() {
      _loadingRemote = true;
      _remoteError = null;
      _hasSearchedRemote = true;
      _remoteEpisodes = const [];
    });

    try {
      final ctrl = ref.read(videoScraperControllerProvider.notifier);
      final candidates = await ctrl.searchCandidates(
        widget.seriesEntry,
        customQuery: query,
        sourceOverride: _source,
      );
      if (!mounted) return;

      if (candidates.isEmpty) {
        setState(() {
          _seriesCandidates = const [];
          _selectedSeries = null;
          _remoteEpisodes = const [];
          _loadingRemote = false;
        });
        return;
      }

      // Preserve ALL candidate types (TV, Anime, AND Movie) so theatrical
      // films and finale specials inside a series folder can be matched too.
      final preferMovie = query.contains('剧场版') ||
          query.toLowerCase().contains('movie') ||
          (_resolvedCustomSeasonName?.contains('剧场版') ?? false);
      final ordered = [...candidates]..sort((a, b) {
          final aRank =
              preferMovie ? (a.mediaKind == 'movie' ? 0 : 1) : (a.mediaKind != 'movie' ? 0 : 1);
          final bRank =
              preferMovie ? (b.mediaKind == 'movie' ? 0 : 1) : (b.mediaKind != 'movie' ? 0 : 1);
          return aRank.compareTo(bRank);
        });

      final chosen = ordered.first;
      setState(() {
        _seriesCandidates = ordered.take(8).toList();
        _selectedSeries = chosen;
      });
      await _fetchEpisodesForSeries(chosen, remoteSeason);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRemote = false;
        _remoteError = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _fetchEpisodesForSeries(
    VideoScrapeCandidate series,
    int remoteSeason,
  ) async {
    setState(() {
      _selectedSeries = series;
      _loadingRemote = true;
      _remoteError = null;
    });
    try {
      final eps = await ref
          .read(videoScraperControllerProvider.notifier)
          .fetchSeasonEpisodesForDialog(
            series: series,
            seasonNumber: remoteSeason,
          );
      if (!mounted) return;
      setState(() {
        _remoteEpisodes = eps;
        _loadingRemote = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _remoteEpisodes = const [];
        _loadingRemote = false;
        _remoteError = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _applyRemoteSingle(VideoEpisodeMetadata meta) async {
    final customName = _resolvedCustomSeasonName;
    final numericSeason = customName == null ? _resolvedNumericSeason : null;

    setState(() => _saving = true);
    try {
      final ctrl = ref.read(videoScraperControllerProvider.notifier);
      await ctrl.applySingleEpisodeMetadata(
        mediaItemUuid: widget.seriesEntry.item.uuid,
        chapter: widget.chapter,
        meta: meta,
        overrideSeasonNumber: numericSeason,
        overrideSeasonName: customName,
        fallbackImageUrl: _selectedSeries?.backdropUrl,
        secondaryFallbackImageUrl: _selectedSeries?.posterUrl,
        sourceRootPath: widget.seriesEntry.sourceRootPath,
      );
      if (_applySeasonToFolder && _sameFolderSiblings.length > 1) {
        final repo = ref.read(mediaLibraryRepositoryProvider);
        for (final sibling in _sameFolderSiblings) {
          if (sibling.uuid == widget.chapter.uuid) continue;
          await repo.updateChapterMetadata(
            chapterUuid: sibling.uuid,
            seasonNumber: numericSeason,
            seasonName: customName,
            clearSeasonNumber: customName != null,
            clearSeasonName: customName == null,
          );
        }
        ref.invalidate(itemChaptersProvider(widget.seriesEntry.item.uuid));
      }
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _applyRemoteWholeSeason() async {
    final targetList = (_applySeasonToFolder && _sameFolderSiblings.length > 1)
        ? _sameFolderSiblings
        : widget.sameSeasonChapters;
    if (_remoteEpisodes.isEmpty || targetList.isEmpty) return;

    final customName = _resolvedCustomSeasonName;
    final numericSeason = customName == null ? _resolvedNumericSeason : null;

    setState(() => _saving = true);
    try {
      await ref
          .read(videoScraperControllerProvider.notifier)
          .applySeasonEpisodesBatch(
            mediaItemUuid: widget.seriesEntry.item.uuid,
            targetChapters: targetList,
            remoteEpisodes: _remoteEpisodes,
            targetSeasonNumber: numericSeason,
            targetSeasonName: customName,
            fallbackImageUrl: _selectedSeries?.backdropUrl,
            secondaryFallbackImageUrl: _selectedSeries?.posterUrl,
            sourceRootPath: widget.seriesEntry.sourceRootPath,
          );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final pal = context.palette;
    final isDark = theme.brightness == Brightness.dark;
    final rawFileName =
        widget.chapter.relativePath.replaceAll('\\', '/').split('/').last;
    final coverBytes = _activeCoverKey != null
        ? ref.watch(coverBytesProvider(_activeCoverKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;

    final seasonOptions = <ModernOption<String>>[
      for (final custom in widget.existingCustomSeasons)
        ModernOption(
          value: 'custom:$custom',
          label: custom == '剧场版' ? l10n.videoMovieTab : custom,
          icon: AppIcons.tag,
        ),
      for (var s = 1; s <= 12; s++)
        ModernOption(
          value: 's:$s',
          label: l10n.videoSeasonTab(s),
        ),
      ModernOption(
        value: 's:0',
        label: l10n.videoSpecialsTab,
      ),
      ModernOption(
        value: _newCustomChoice,
        label: l10n.episodeCustomSeasonOption,
        icon: AppIcons.add,
      ),
    ];

    final batchTargets =
        (_applySeasonToFolder && _sameFolderSiblings.length > 1)
            ? _sameFolderSiblings
            : widget.sameSeasonChapters;

    return ModernModalDialog(
      title: l10n.editEpisodeDialogTitle,
      subtitle: rawFileName,
      icon: AppIcons.edit,
      maxWidth: 620,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Section 0: Compact Episode Thumbnail Preview + Change Cover ----
          Row(
            children: [
              Container(
                width: 112,
                height: 63,
                decoration: BoxDecoration(
                  color: pal.surface2,
                  borderRadius: AppRadii.smAll,
                  border: Border.all(color: pal.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: hasCover
                    ? Image.memory(
                        coverBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : Center(
                        child: Icon(
                          AppIcons.videoFilled,
                          size: 22,
                          color: pal.textTertiary,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 168,
                          child: InfoLabel(
                            label: l10n.episodeSeasonLabel,
                            child: ModernDropdownPill<String>(
                              value: seasonOptions.any((o) => o.value == _seasonChoice)
                                  ? _seasonChoice
                                  : _newCustomChoice,
                              compact: true,
                              onChanged: (v) {
                                setState(() {
                                  _seasonChoice = v;
                                  if (v.startsWith('custom:')) {
                                    _customSeasonController.text =
                                        v.substring('custom:'.length);
                                  } else if (v.startsWith('s:')) {
                                    final parsed =
                                        int.tryParse(v.substring(2)) ?? 1;
                                    if (parsed > 0) {
                                      _remoteSeasonController.text = '$parsed';
                                    }
                                  }
                                });
                              },
                              options: seasonOptions,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 78,
                          child: InfoLabel(
                            label: l10n.episodeNumberLabel,
                            child: TextBox(
                              controller: _episodeNumController,
                              maxLines: 1,
                              unfocusedColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              decoration: modernInputDecoration(pal),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: ModernPillButton(
                            icon: AppIcons.image,
                            label: l10n.episodeChangeCoverBtn,
                            compact: true,
                            variant: ModernButtonVariant.subtle,
                            onPressed: _saving ? null : _pickCustomEpisodeCover,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Custom Season Name input + 1-click presets
          if (_isCustomSeasonSelected) ...[
            const SizedBox(height: 10),
            InfoLabel(
              label: l10n.episodeCustomSeasonLabel,
              child: TextBox(
                controller: _customSeasonController,
                maxLines: 1,
                unfocusedColor: Colors.transparent,
                highlightColor: Colors.transparent,
                decoration: modernInputDecoration(pal),
                placeholder: l10n.episodeCustomSeasonPlaceholder,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in _customSeasonPresets)
                  ModernPillButton(
                    label: preset,
                    compact: true,
                    variant: _customSeasonController.text.trim() == preset
                        ? ModernButtonVariant.primary
                        : ModernButtonVariant.subtle,
                    onPressed: () {
                      setState(() {
                        _customSeasonController.text = preset;
                      });
                    },
                  ),
              ],
            ),
          ],

          if (_sameFolderSiblings.length > 1) ...[
            const SizedBox(height: 8),
            Checkbox(
              checked: _applySeasonToFolder,
              onChanged: (v) =>
                  setState(() => _applySeasonToFolder = v ?? false),
              content: Text(
                l10n.episodeApplySeasonToFolder(_sameFolderSiblings.length),
                style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
              ),
            ),
          ],

          const SizedBox(height: 10),
          InfoLabel(
            label: l10n.episodeTitleLabel,
            child: TextBox(
              controller: _titleController,
              maxLines: 1,
              unfocusedColor: Colors.transparent,
              highlightColor: Colors.transparent,
              decoration: modernInputDecoration(pal),
            ),
          ),
          const SizedBox(height: 8),
          InfoLabel(
            label: l10n.episodeSummaryLabel,
            child: TextBox(
              controller: _summaryController,
              maxLines: 3,
              minLines: 2,
              unfocusedColor: Colors.transparent,
              highlightColor: Colors.transparent,
              decoration: modernInputDecoration(pal),
            ),
          ),
          const SizedBox(height: 14),
          Divider(
            style: DividerThemeData(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.08),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ---- Section 2: Online Match from TMDB / Bangumi ----
          Text(
            l10n.episodeOnlineMatchHeader,
            style: theme.typography.bodyStrong,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextBox(
                  controller: _searchSeriesController,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                  placeholder: l10n.episodeSearchSeriesPlaceholder,
                  onSubmitted: (_) => _searchSeriesAndEpisodes(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 64,
                child: TextBox(
                  controller: _remoteSeasonController,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                  placeholder: 'S',
                  prefix: const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Text('S', style: TextStyle(fontSize: 12)),
                  ),
                  onSubmitted: (_) => _searchSeriesAndEpisodes(),
                ),
              ),
              const SizedBox(width: 8),
              ModernDropdownPill<VideoScraperSource>(
                value: _source,
                compact: true,
                onChanged: (v) => setState(() => _source = v),
                options: [
                  ModernOption(
                    value: VideoScraperSource.auto,
                    label: l10n.readerAutoLabel,
                  ),
                  const ModernOption(
                    value: VideoScraperSource.tmdb,
                    label: 'TMDB',
                  ),
                  const ModernOption(
                    value: VideoScraperSource.bangumi,
                    label: 'Bangumi',
                  ),
                ],
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                label: l10n.episodeFetchListBtn,
                icon: AppIcons.search,
                loading: _loadingRemote,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: _loadingRemote ? null : _searchSeriesAndEpisodes,
              ),
            ],
          ),

          if (_seriesCandidates.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in _seriesCandidates)
                  ModernPillButton(
                    label:
                        '${c.title}${c.year != null ? ' (${c.year})' : ''} · ${c.mediaKind == 'movie' ? l10n.videoMovieTab : c.provider.toUpperCase()}',
                    compact: true,
                    variant: _selectedSeries?.providerId == c.providerId &&
                            _selectedSeries?.provider == c.provider
                        ? ModernButtonVariant.primary
                        : ModernButtonVariant.subtle,
                    onPressed: _loadingRemote
                        ? null
                        : () => _fetchEpisodesForSeries(
                              c,
                              int.tryParse(
                                    _remoteSeasonController.text.trim(),
                                  ) ??
                                  1,
                            ),
                  ),
              ],
            ),
          ],

          if (_loadingRemote)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: ProgressRing()),
            )
          else if (_remoteError != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _remoteError!,
                style: TextStyle(color: Colors.red.normal, fontSize: 12.5),
              ),
            )
          else if (_remoteEpisodes.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (batchTargets.length > 1 && _remoteEpisodes.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Spacer(),
                    ModernPillButton(
                      icon: AppIcons.check,
                      label: l10n.episodeApplyWholeSeasonBtn(
                        batchTargets.length,
                      ),
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: _saving ? null : _applyRemoteWholeSeason,
                    ),
                  ],
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 210),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _remoteEpisodes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, idx) {
                  final ep = _remoteEpisodes[idx];
                  final hasArtwork = (ep.stillUrl != null &&
                          ep.stillUrl!.trim().isNotEmpty) ||
                      (_selectedSeries?.backdropUrl != null &&
                          _selectedSeries!.backdropUrl!.isNotEmpty) ||
                      (_selectedSeries?.posterUrl != null &&
                          _selectedSeries!.posterUrl!.isNotEmpty);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.03),
                      borderRadius: AppRadii.smAll,
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: theme.accentColor.withValues(alpha: 0.2),
                            borderRadius: AppRadii.xsAll,
                          ),
                          child: Text(
                            _selectedSeries?.mediaKind == 'movie'
                                ? 'MOVIE'
                                : 'S${ep.seasonNumber.toString().padLeft(2, '0')}E${ep.episodeNumber.toString().padLeft(2, '0')}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? theme.accentColor.lightest
                                  : theme.accentColor,
                            ),
                          ),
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
                                      ep.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.typography.bodyStrong
                                          ?.copyWith(fontSize: 13),
                                    ),
                                  ),
                                  if (hasArtwork) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      AppIcons.image,
                                      size: 13,
                                      color: pal.accentText,
                                    ),
                                  ],
                                ],
                              ),
                              if (ep.summary != null &&
                                  ep.summary!.isNotEmpty)
                                Text(
                                  ep.summary!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.typography.caption?.copyWith(
                                    color: theme.inactiveColor,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ModernPillButton(
                          label: l10n.episodeApplySingleBtn,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          onPressed: _saving
                              ? null
                              : () => _applyRemoteSingle(ep),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ] else if (_hasSearchedRemote)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                l10n.episodeNoRemoteList,
                style: theme.typography.caption?.copyWith(
                  color: theme.inactiveColor,
                ),
              ),
            ),
        ],
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        ModernPillButton(
          label: l10n.save,
          loading: _saving,
          variant: ModernButtonVariant.primary,
          onPressed: _saving ? null : _saveManual,
        ),
      ],
    );
  }
}
