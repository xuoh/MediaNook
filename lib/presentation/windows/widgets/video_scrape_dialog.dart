import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_localizations.dart';

import '../../../application/library/video_scraper_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/utils/video_title_cleaner.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/reader_settings.dart';
import '../../../domain/entities/video_scrape_result.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Opens an interactive TMDB + Bangumi manual-match dialog for a single video
/// item or collection. Returns `true` if metadata was applied.
Future<bool> showVideoScrapeDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  final applied = await showModernModalDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _VideoScrapeDialog(entry: entry),
  );
  return applied ?? false;
}

class _VideoScrapeDialog extends ConsumerStatefulWidget {
  const _VideoScrapeDialog({required this.entry});

  final MediaItemWithProgress entry;

  @override
  ConsumerState<_VideoScrapeDialog> createState() => _VideoScrapeDialogState();
}

class _VideoScrapeDialogState extends ConsumerState<_VideoScrapeDialog> {
  late final TextEditingController _queryController;
  late final TextEditingController _yearController;
  late VideoScraperSource _source;

  bool _searching = false;
  bool _applying = false;
  String? _error;
  List<VideoScrapeCandidate> _results = const [];
  final Map<String, Future<Uint8List?>> _thumbFutures = {};

  Future<Uint8List?> _loadThumbBytes(
    String url,
    VideoScraperSettings settings,
  ) {
    return _thumbFutures.putIfAbsent(
      url,
      () => ref
          .read(videoScraperServiceProvider)
          .downloadImage(url, settings: settings),
    );
  }

  @override
  void initState() {
    super.initState();
    final cleaned = cleanVideoTitleForScrape(widget.entry.item.title);
    _queryController = TextEditingController(text: cleaned.query);
    final initYear = cleaned.year ?? widget.entry.item.year;
    _yearController = TextEditingController(
      text: initYear != null ? '$initYear' : '',
    );
    _source = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings
            .preferredSource ??
        VideoScraperSource.auto;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _queryController.text.trim().isNotEmpty) {
        _runSearch();
      }
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) return;
    final year = int.tryParse(_yearController.text.trim());

    setState(() {
      _searching = true;
      _error = null;
    });

    try {
      final list = await ref
          .read(videoScraperControllerProvider.notifier)
          .searchCandidates(
            widget.entry,
            customQuery: query,
            customYear: year,
            sourceOverride: _source,
          );
      if (!mounted) return;
      setState(() {
        _results = list;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Bad state: ', '');
        _results = const [];
        _searching = false;
      });
    }
  }

  Future<void> _apply(VideoScrapeCandidate candidate) async {
    if (_applying) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      await ref
          .read(videoScraperControllerProvider.notifier)
          .applyCandidate(widget.entry, candidate);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';
    final scraperSettings = ref
            .watch(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings ??
        const VideoScraperSettings();

    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    return ModernModalDialog(
      title: l10n.scrapeMatchVideoMetadata,
      subtitle: scraperSettings.exportNfoAndPoster ? l10n.exportNfoPoster : null,
      icon: AppIcons.cloudSync,
      maxWidth: 580,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: _queryController,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    decoration: modernInputDecoration(pal),
                    placeholder: l10n.movieAnimeTitle,
                    onSubmitted: (_) => _runSearch(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 82,
                height: 36,
                child: TextBox(
                  controller: _yearController,
                  maxLines: 1,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                  placeholder: l10n.year,
                  onSubmitted: (_) => _runSearch(),
                ),
              ),
              const SizedBox(width: 8),
              ModernDropdownPill<VideoScraperSource>(
                value: _source,
                compact: true,
                onChanged: (v) {
                  setState(() => _source = v);
                  _runSearch();
                },
                options: [
                  ModernOption(
                    value: VideoScraperSource.auto,
                    label: l10n.autoDual,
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
                label: l10n.search2,
                icon: AppIcons.search,
                loading: _searching,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: _searching || _applying ? null : _runSearch,
              ),
            ],
          ),
          if (!scraperSettings.hasTmdbKey &&
              _source != VideoScraperSource.bangumi) ...[
            const SizedBox(height: 8),
            Text(
              l10n.tipTmdbApiKeyNotSet,
              style: TextStyle(fontSize: 12, color: pal.textSecondary),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 370,
            child: _applying
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProgressRing(activeColor: pal.accent),
                        const SizedBox(height: 12),
                        Text(
                          l10n.downloadingPosterSavingMetadata,
                          style: TextStyle(color: pal.textSecondary),
                        ),
                      ],
                    ),
                  )
                : _searching
                    ? ListView.separated(
                        itemCount: 4,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, _) => const ModernSkeletonBox(
                          height: 84,
                          radius: AppRadii.md,
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: pal.danger,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          )
                        : _results.isEmpty
                            ? Center(
                                child: Text(
                                  l10n.noMatchesFoundTryAShorter,
                                  style: TextStyle(color: pal.textSecondary),
                                ),
                              )
                            : ListView.separated(
                                itemCount: _results.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final c = _results[idx];
                                  return _CandidateTile(
                                    candidate: c,
                                    isDark: isDark,
                                    isZh: isZh,
                                    thumbFuture: c.posterUrl != null &&
                                            c.posterUrl!.isNotEmpty
                                        ? _loadThumbBytes(
                                            c.posterUrl!,
                                            scraperSettings,
                                          )
                                        : null,
                                    onSelect: () => _apply(c),
                                  );
                                },
                              ),
          ),
        ],
      ),
      actions: [
        ModernPillButton(
          label: l10n.close,
          variant: ModernButtonVariant.subtle,
          onPressed: _applying ? null : () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}

class _CandidateTile extends StatefulWidget {
  const _CandidateTile({
    required this.candidate,
    required this.isDark,
    required this.isZh,
    required this.onSelect,
    this.thumbFuture,
  });

  final VideoScrapeCandidate candidate;
  final bool isDark;
  final bool isZh;
  final VoidCallback onSelect;
  final Future<Uint8List?>? thumbFuture;

  @override
  State<_CandidateTile> createState() => _CandidateTileState();
}

class _CandidateTileState extends State<_CandidateTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final c = widget.candidate;
    final cardBg = widget.isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.09 : 0.04)
        : (_hovered
            ? theme.accentColor.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.72));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hovered
                  ? theme.accentColor.withValues(alpha: 0.65)
                  : theme.resources.cardStrokeColorDefault,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 56,
                  height: 82,
                  child: widget.thumbFuture != null
                      ? FutureBuilder<Uint8List?>(
                          future: widget.thumbFuture,
                          builder: (context, snap) {
                            final bytes = snap.data;
                            if (bytes != null && bytes.isNotEmpty) {
                              return Image.memory(
                                bytes,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              );
                            }
                            return _posterFallback(theme);
                          },
                        )
                      : _posterFallback(theme),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.typography.bodyStrong?.copyWith(
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.provider == 'bangumi'
                                ? const Color(0x26F09199)
                                : const Color(0x2601B4E4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            c.providerLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: c.provider == 'bangumi'
                                  ? const Color(0xFFE56B7A)
                                  : const Color(0xFF01B4E4),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (c.originalTitle != null)
                          Text(
                            c.originalTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.typography.caption?.copyWith(
                              color: theme.inactiveColor,
                            ),
                          ),
                        if (c.year != null)
                          Text(
                            '${c.year}',
                            style: theme.typography.caption?.copyWith(
                              color: theme.inactiveColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (c.rating != null && c.rating! > 0)
                          Text(
                            '★ ${c.rating!.toStringAsFixed(1)}',
                            style: theme.typography.caption?.copyWith(
                              color: const Color(0xFFE5A922),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    if (c.summary != null && c.summary!.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        c.summary!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.caption?.copyWith(
                          height: 1.4,
                          color: widget.isDark
                              ? Colors.white.withValues(alpha: 0.72)
                              : const Color(0xFF4B5568),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: ModernPillButton(
                  label: AppLocalizations.of(context).apply,
                  compact: true,
                  variant: ModernButtonVariant.primary,
                  onPressed: widget.onSelect,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _posterFallback(FluentThemeData theme) {
    return Container(
      color: theme.accentColor.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(AppIcons.videoFilled, size: 20, color: theme.accentColor),
    );
  }
}
