import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/providers/app_providers.dart';
import '../../../../application/stats/annual_report_provider.dart';
import '../../../../application/stats/media_activity_tracker.dart';
import '../../../../core/constants/app_info.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/library_organization.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/sky_glass_background.dart';

/// Annual & Global Reading / Media Report dashboard featuring KPI cards,
/// media breakdown chart, GitHub-style daily activity heatmap, top authors/tags,
/// optional AI annual commentary, and one-click shareable PNG long-image export.
class AnnualReportPage extends ConsumerStatefulWidget {
  const AnnualReportPage({
    super.key,
    this.onOpenItem,
  });

  final ValueChanged<MediaItemWithProgress>? onOpenItem;

  @override
  ConsumerState<AnnualReportPage> createState() => _AnnualReportPageState();
}

class _AnnualReportPageState extends ConsumerState<AnnualReportPage> {
  final GlobalKey _posterBoundaryKey = GlobalKey();
  AnnualReportRangeKind _rangeKind = AnnualReportRangeKind.year;
  int _selectedYear = DateTime.now().year;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(mediaActivityTrackerProvider).flush().whenComplete(() {
          if (mounted) ref.invalidate(annualReportProvider);
        }),
      );
    });
  }

  Future<void> _exportShareablePoster(
    AppLocalizations l10n,
    AnnualReportSummary summary,
  ) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final boundary = _posterBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('Report canvas not ready');
      }
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        throw StateError('Failed to encode PNG bytes');
      }
      final pngBytes = byteData.buffer.asUint8List();
      final suffix = _rangeKind == AnnualReportRangeKind.year
          ? '$_selectedYear'
          : _rangeKind.name;
      final suggestedName = 'MediaNook_Report_$suffix.png';
      final exporter = ref.read(desktopFileExportServiceProvider);
      final isWidgetTest =
          WidgetsBinding.instance.runtimeType.toString().contains('Test');

      String savedPath;
      if (!isWidgetTest) {
        final location = await getSaveLocation(
          suggestedName: suggestedName,
          confirmButtonText: l10n.save,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'PNG Image', extensions: ['png']),
          ],
        );
        if (!mounted) return;
        if (location == null || location.path.trim().isEmpty) {
          return;
        }
        var targetPath = location.path.trim();
        if (!targetPath.toLowerCase().endsWith('.png')) {
          targetPath = '$targetPath.png';
        }
        await exporter.saveBinaryFile(targetPath, pngBytes);
        savedPath = targetPath;
      } else {
        savedPath = await exporter.saveVideoScreenshot(
          pngBytes: pngBytes,
          suggestedBaseName: 'MediaNook_Report_$suffix',
        );
      }
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.statsExportPosterBtn,
        message: l10n.statsExportPosterSuccess(savedPath),
        severity: ModernToastSeverity.success,
        duration: const Duration(seconds: 5),
      );
    } catch (e) {
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.statsExportPosterBtn,
        message: l10n.statsExportPosterFailed('$e'),
        severity: ModernToastSeverity.error,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final query = AnnualReportQuery(kind: _rangeKind, year: _selectedYear);
    final reportAsync = ref.watch(annualReportProvider(query));
    final aiCommentary = ref.watch(aiAnnualCommentaryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.stats, size: 22, color: pal.accent),
                  const SizedBox(width: 10),
                  Text(
                    l10n.statsTitle,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: pal.textPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ModernSegmentedControl<AnnualReportRangeKind>(
                    key: const Key('stats_range_segment'),
                    value: _rangeKind,
                    compact: true,
                    onChanged: (k) => setState(() => _rangeKind = k),
                    options: [
                      ModernOption(
                        value: AnnualReportRangeKind.year,
                        label: l10n.statsRangeYear,
                      ),
                      ModernOption(
                        value: AnnualReportRangeKind.last30Days,
                        label: l10n.statsRange30Days,
                      ),
                      ModernOption(
                        value: AnnualReportRangeKind.allTime,
                        label: l10n.statsRangeAllTime,
                      ),
                    ],
                  ),
                  if (_rangeKind == AnnualReportRangeKind.year)
                    ModernDropdownPill<int>(
                      key: const Key('stats_year_dropdown'),
                      value: _selectedYear,
                      compact: true,
                      minWidth: 96,
                      maxWidth: 128,
                      onChanged: (y) => setState(() => _selectedYear = y),
                      options: [
                        for (final y
                            in reportAsync.asData?.value.availableYears ??
                                [_selectedYear])
                          ModernOption(value: y, label: '$y'),
                      ],
                    ),
                  ModernPillButton(
                    key: const Key('stats_export_poster_btn'),
                    icon: AppIcons.share,
                    loading: _exporting,
                    label: _exporting
                        ? l10n.statsExportingPoster
                        : l10n.statsExportPosterBtn,
                    compact: true,
                    variant: ModernButtonVariant.primary,
                    onPressed: (_exporting || reportAsync.asData == null)
                        ? null
                        : () => _exportShareablePoster(
                              l10n,
                              reportAsync.asData!.value,
                            ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: reportAsync.when(
            loading: () => const Center(child: ProgressRing()),
            error: (err, _) =>
                Center(child: Text(l10n.errorLoadContent('$err'))),
            data: (summary) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(32, 6, 32, 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: RepaintBoundary(
                    key: _posterBoundaryKey,
                    child: Container(
                      key: const Key('annual_report_poster_canvas'),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: pal.isDark
                            ? const Color(0xFF121622)
                            : const Color(0xFFF6F8FC),
                        borderRadius: AppRadii.lgAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHeroBanner(l10n, pal, summary),
                          if (aiCommentary != null &&
                              aiCommentary.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildAiCommentaryCard(l10n, pal, aiCommentary),
                          ],
                          const SizedBox(height: 18),
                          _buildMetricRow(l10n, pal, summary),
                          const SizedBox(height: 18),
                          _buildMediaDistributionCard(l10n, pal, summary),
                          const SizedBox(height: 18),
                          _buildHeatmapCard(l10n, pal, summary),
                          if (summary.topAuthors.isNotEmpty ||
                              summary.topTags.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            _buildAuthorsAndTagsRow(l10n, pal, summary),
                          ],
                          if (summary.recentlyCompleted.isNotEmpty ||
                              summary.onlineRecentlyCompleted.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            _buildCompletedWall(l10n, pal, summary),
                          ],
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'MediaNook v$kAppVersion',
                              style: TextStyle(
                                fontSize: 11,
                                color: pal.textTertiary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroBanner(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    final rangeLabel = switch (_rangeKind) {
      AnnualReportRangeKind.year => '$_selectedYear',
      AnnualReportRangeKind.last30Days => l10n.statsRange30Days,
      AnnualReportRangeKind.allTime => l10n.statsRangeAllTime,
    };
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            pal.accent.withValues(alpha: pal.isDark ? 0.30 : 0.16),
            pal.accent.withValues(alpha: pal.isDark ? 0.10 : 0.05),
          ],
        ),
        borderRadius: AppRadii.lgAll,
        border: Border.all(color: pal.accent.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const AppBrandIcon(size: 52, withShadow: true),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$rangeLabel · ${l10n.statsTitle}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l10n.statsHeroSubtitle(
                        summary.totalWorks,
                        summary.activeDaysCount,
                        summary.longestStreakDays,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        color: pal.textSecondary,
                      ),
                    ),
                    if (summary.onlineWorksCount > 0)
                      Container(
                        key: const Key('stats_online_works_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: pal.accent.withValues(alpha: 0.14),
                          borderRadius: AppRadii.fullAll,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              AppIcons.globe,
                              size: 11.5,
                              color: pal.accentText,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              Localizations.localeOf(context).languageCode ==
                                      'zh'
                                  ? '含 ${summary.onlineWorksCount} 部在线'
                                  : '${summary.onlineWorksCount} online',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: pal.accentText,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiCommentaryCard(
    AppLocalizations l10n,
    AppPalette pal,
    String commentary,
  ) {
    return Container(
      key: const Key('stats_ai_commentary_card'),
      padding: const EdgeInsets.all(16),
      decoration: skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcons.sparkles, size: 18, color: pal.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.statsAiCommentaryTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: pal.accentText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  commentary,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: pal.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    final hoursStr = summary.totalHours.toStringAsFixed(1);
    final ratingStr = summary.ratedWorksCount > 0
        ? '${summary.averageUserRating.toStringAsFixed(1)} ★'
        : '—';

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 680;
        final cards = [
          _KpiTile(
            icon: AppIcons.clock,
            label: l10n.statsMetricHours,
            value: l10n.statsMetricHoursValue(hoursStr),
            accent: pal.accent,
          ),
          _KpiTile(
            icon: AppIcons.checkCircle,
            label: l10n.statsMetricCompleted,
            value: '${summary.completedWorks}',
            accent: pal.success,
          ),
          _KpiTile(
            icon: AppIcons.flash,
            label: l10n.statsMetricStreak,
            value: l10n.statsMetricStreakValue(summary.currentStreakDays),
            accent: const Color(0xFFF59E0B),
          ),
          _KpiTile(
            icon: AppIcons.star,
            label: l10n.statsMetricAvgRating,
            value: ratingStr,
            accent: const Color(0xFFEC4899),
          ),
        ];
        if (wide) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in cards) SizedBox(width: 210, child: c),
          ],
        );
      },
    );
  }

  Widget _buildMediaDistributionCard(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    final segments = [
      (
        type: MediaType.book,
        label: l10n.navBooks,
        color: const Color(0xFF3B82F6),
      ),
      (
        type: MediaType.comic,
        label: l10n.navComics,
        color: const Color(0xFF8B5CF6),
      ),
      (
        type: MediaType.video,
        label: l10n.navVideos,
        color: const Color(0xFFEC4899),
      ),
      (
        type: MediaType.audio,
        label: l10n.navAudio,
        color: const Color(0xFF10B981),
      ),
    ];
    final total = summary.totalWorks > 0 ? summary.totalWorks : 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.statsDistributionTitle,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: AppRadii.fullAll,
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (final seg in segments)
                    if ((summary.countByType[seg.type] ?? 0) > 0)
                      Expanded(
                        flex: summary.countByType[seg.type]!,
                        child: Container(color: seg.color),
                      ),
                  if (summary.totalWorks == 0)
                    Expanded(child: Container(color: pal.surface3)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              for (final seg in segments)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: seg.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${seg.label}: ${summary.countByType[seg.type] ?? 0} '
                      '(${(((summary.countByType[seg.type] ?? 0) / total) * 100).round()}%) · '
                      '${((summary.durationSecByType[seg.type] ?? 0) / 3600.0).toStringAsFixed(1)}h',
                      style: TextStyle(
                        fontSize: 12,
                        color: pal.textSecondary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeatmapCard(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    final now = DateTime.now();
    final endDay = _rangeKind == AnnualReportRangeKind.year &&
            _selectedYear < now.year
        ? DateTime(_selectedYear, 12, 31)
        : DateTime(now.year, now.month, now.day);
    final totalDays =
        _rangeKind == AnnualReportRangeKind.last30Days ? 35 : 182; // 26 weeks
    final startDay = endDay.subtract(Duration(days: totalDays - 1));
    final weeks = (totalDays / 7).ceil();
    var maxSec = 1;
    for (final v in summary.dailyHeatmapSec.values) {
      if (v > maxSec) maxSec = v;
    }

    Color cellColor(int sec) {
      if (sec <= 0) return pal.surface3;
      final ratio = (sec / maxSec).clamp(0.15, 1.0);
      return pal.accent.withValues(alpha: 0.22 + ratio * 0.78);
    }

    return Container(
      key: const Key('stats_activity_heatmap'),
      padding: const EdgeInsets.all(18),
      decoration: skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                l10n.statsHeatmapTitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: pal.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                l10n.statsHeatmapLess,
                style: TextStyle(fontSize: 11, color: pal.textTertiary),
              ),
              const SizedBox(width: 6),
              for (final alpha in const [0.0, 0.30, 0.55, 0.78, 1.0])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: alpha == 0.0
                          ? pal.surface3
                          : pal.accent.withValues(alpha: alpha),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              Text(
                l10n.statsHeatmapMore,
                style: TextStyle(fontSize: 11, color: pal.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var w = 0; w < weeks; w++)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Column(
                      children: [
                        for (var d = 0; d < 7; d++)
                          Builder(
                            builder: (_) {
                              final dayOffset = w * 7 + d;
                              final dt = startDay.add(Duration(days: dayOffset));
                              final key = formatActivityDateKey(dt);
                              final sec = summary.dailyHeatmapSec[key] ?? 0;
                              final mins = (sec / 60).round();
                              return Tooltip(
                                message: '$key · ${mins}m',
                                child: Container(
                                  width: 13,
                                  height: 13,
                                  margin: const EdgeInsets.only(bottom: 4),
                                  decoration: BoxDecoration(
                                    color: cellColor(sec),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthorsAndTagsRow(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        if (summary.topAuthors.isNotEmpty)
          SizedBox(
            width: 440,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration:
                  skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.statsTopAuthorsTitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in summary.topAuthors)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: pal.surface2,
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Text(
                            '${a.name} (${a.count})',
                            style: TextStyle(
                              fontSize: 12,
                              color: pal.textPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (summary.topTags.isNotEmpty)
          SizedBox(
            width: 440,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration:
                  skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.statsTopTagsTitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in summary.topTags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: pal.accentSoft,
                            borderRadius: AppRadii.fullAll,
                          ),
                          child: Text(
                            '#${t.name} (${t.count})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pal.accentText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCompletedWall(
    AppLocalizations l10n,
    AppPalette pal,
    AnnualReportSummary summary,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.statsRecentlyCompletedTitle,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final entry in summary.recentlyCompleted)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => widget.onOpenItem?.call(entry),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: pal.surface2,
                        borderRadius: AppRadii.smAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            AppIcons.checkCircle,
                            size: 14,
                            color: pal.success,
                          ),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: Text(
                              entry.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                          if (entry.item.userRating > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              '★${entry.item.userRating}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF5B731),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              for (final op in summary.onlineRecentlyCompleted)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: pal.surface2,
                    borderRadius: AppRadii.smAll,
                    border: Border.all(color: pal.borderSubtle),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.globe,
                        size: 13.5,
                        color: pal.accent,
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          op.workTitle.isNotEmpty ? op.workTitle : op.workKey,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: skyGlassCardDecoration(isDark: pal.isDark, radius: AppRadii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: pal.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}
