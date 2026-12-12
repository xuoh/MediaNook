import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/library/episode_check.dart';
import '../../../application/library/library_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../application/sources/sources_controller.dart';
import '../../../core/l10n/app_localizations.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';
import 'video_episode_edit_dialog.dart';

Future<void> showEpisodeCheck(BuildContext context, {String? id}) async {
  await showModernModalDialog<void>(
    context: context,
    builder: (_) => _CheckDialog(id: id),
  );
}

class _CheckDialog extends ConsumerStatefulWidget {
  const _CheckDialog({this.id});
  final String? id;
  @override
  ConsumerState<_CheckDialog> createState() => _CheckState();
}

class _CheckState extends ConsumerState<_CheckDialog> {
  bool includeReviewed = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final provider = episodeReportProvider(widget.id);
    final reports = ref.watch(provider);
    final reviewed = ref.watch(episodeReviewProvider).asData?.value ?? const {};
    final busy = ref.watch(scanControllerProvider).isScanning;
    final items = [
      for (final report in reports.asData?.value ?? const <EpisodeReport>[])
        for (final issue in report.issues)
          if (includeReviewed ||
              !reviewed.containsKey(issue.key(report.entry.item.uuid)))
            (report, issue),
    ];
    return ModernModalDialog(
      title: l.checkLibrary,
      subtitle: l.checkHint,
      icon: AppIcons.search,
      maxWidth: 740,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            checked: includeReviewed,
            content: Text(l.checkShowReviewed),
            onChanged: (v) => setState(() => includeReviewed = v == true),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 340,
            child: reports.isLoading
                ? const Center(child: ProgressRing())
                : reports.hasError
                ? Center(
                    child: ModernPillButton(
                      label: l.retry,
                      onPressed: () => ref.invalidate(provider),
                    ),
                  )
                : items.isEmpty
                ? Center(child: Text(l.checkClear))
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (_, index) {
                      final (report, issue) = items[index];
                      final entry = report.entry;
                      final key = issue.key(entry.item.uuid);
                      final status = reviewed[key];
                      Future<void> review(String? value) async {
                        await ref
                            .read(mediaPreferencesProvider)
                            .put('episode.review.$key', value);
                      }

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: context.palette.borderSubtle,
                          ),
                          borderRadius: AppRadii.mdAll,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${issue.code} · ${status == "version"
                                  ? l.checkVersioned
                                  : status != null
                                  ? l.checkIgnored
                                  : issue.duplicate
                                  ? l.checkDuplicate
                                  : l.checkGap}',
                              style: TextStyle(
                                color: context.palette.accentText,
                              ),
                            ),
                            if (!issue.duplicate) Text(l.checkAdjacent),
                            for (final ch in issue.files)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ch.relativePath,
                                      style: TextStyle(
                                        color: context.palette.textSecondary,
                                      ),
                                    ),
                                  ),
                                  ModernIconButton(
                                    icon: AppIcons.folderOpen,
                                    tooltip: l.openFolder,
                                    onPressed: () => ref
                                        .read(videoPlaybackActionsProvider)
                                        .openInExplorer(
                                          entry.sourceRootPath,
                                          ch.relativePath,
                                        ),
                                  ),
                                  ModernIconButton(
                                    icon: AppIcons.edit,
                                    tooltip: l.editEpisodeAction,
                                    onPressed: () async {
                                      final changed =
                                          await showVideoEpisodeEditDialog(
                                            context: context,
                                            seriesEntry: entry,
                                            chapter: ch,
                                            initialSeason: issue.season,
                                            initialEpisode:
                                                ch.episodeNumber ?? 1,
                                            sameSeasonChapters: report.chapters
                                                .where(
                                                  (c) =>
                                                      (c.seasonNumber ?? 1) ==
                                                          issue.season &&
                                                      (c.seasonName ?? '')
                                                          .isEmpty,
                                                )
                                                .toList(),
                                            allSeriesChapters: report.chapters,
                                            existingCustomSeasons: report
                                                .chapters
                                                .map((c) => c.seasonName)
                                                .whereType<String>()
                                                .toSet()
                                                .toList(),
                                          );
                                      if (changed && mounted) {
                                        ref.invalidate(provider);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (status == null && issue.duplicate)
                                  ModernPillButton(
                                    label: l.checkVersions,
                                    compact: true,
                                    onPressed: () => review('version'),
                                  ),
                                ModernPillButton(
                                  label: status == null
                                      ? l.checkIgnore
                                      : l.checkRestore,
                                  compact: true,
                                  onPressed: () =>
                                      review(status == null ? 'ignore' : null),
                                ),
                                ModernPillButton(
                                  icon: AppIcons.refresh,
                                  compact: true,
                                  label: l.refreshScan,
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          final result = await ref
                                              .read(
                                                scanControllerProvider.notifier,
                                              )
                                              .scanSource(
                                                entry.item.sourceUuid,
                                              );
                                          if (!mounted) return;
                                          ref.invalidate(provider);
                                          if (!context.mounted) return;
                                          if (result == null ||
                                              !result.ok ||
                                              result.failedDirs.isNotEmpty) {
                                            showModernToast(
                                              context,
                                              title: l.checkLibrary,
                                              message: l.organizeScanError,
                                              severity:
                                                  ModernToastSeverity.warning,
                                            );
                                          }
                                        },
                                ),
                              ],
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
          label: l.close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
