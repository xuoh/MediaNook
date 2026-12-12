import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/online/download_center.dart';
import '../../../../application/online/download_metrics.dart';
import '../../../../application/online/online_download_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/download_task.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import 'online_detail_page.dart';
import 'online_source_manager_dialog.dart';

class DownloadCenterPage extends ConsumerStatefulWidget {
  const DownloadCenterPage({super.key});

  @override
  ConsumerState<DownloadCenterPage> createState() => _DownloadsState();
}

class _DownloadsState extends ConsumerState<DownloadCenterPage> {
  MediaType? type;
  String query = '';
  DownloadStatus? filter;
  final busy = <String>{};

  String _label(DownloadStatus? s, AppLocalizations l) => switch (s) {
    DownloadStatus.active => l.dlActive,
    DownloadStatus.paused => l.dlPaused,
    DownloadStatus.failed => l.dlFailed,
    DownloadStatus.completed => l.dlCompleted,
    DownloadStatus.stopped => l.dlStopped,
    null => l.all,
  };

  Future<void> _run(DownloadRecord record) async {
    final task = record.task;
    if (!busy.add(task.key)) return;
    setState(() {});
    final l = AppLocalizations.of(context);
    try {
      final source = await ref
          .read(downloadCenterProvider.notifier)
          .sourceFor(task);
      if (!mounted) return;
      if (source == null) {
        showModernToast(
          context,
          title: task.title,
          message: l.dlMissing,
          severity: ModernToastSeverity.warning,
        );
        return;
      }
      final proxy = ref
          .read(appSettingsProvider)
          .asData
          ?.value
          .videoScraperSettings
          .httpProxy;
      final current = ref.read(downloadCenterProvider)[task.key];
      if (current == null || !identical(current.task, task)) return;
      final job = ref
          .read(onlineOfflineDownloadProvider.notifier)
          .downloadChapters(
            detail: task.detail(source),
            chapters: task.chapters,
            httpProxy: proxy,
          );
      // Once started the controller owns the job. Pausing must make the
      // resume action available even if a cancelled request is still draining.
      busy.remove(task.key);
      await job;
    } catch (_) {
      if (mounted) {
        showModernToast(
          context,
          title: task.title,
          message: l.dlOffline,
          severity: ModernToastSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy.remove(task.key));
    }
  }

  String _reason(AppLocalizations l, String? code) => switch (code) {
    'timeout' => l.downloadTimeout,
    'network' => l.downloadNetwork,
    'disk' => l.downloadDisk,
    'invalid' => l.downloadInvalid,
    _ =>
      code != null && RegExp(r'^[45]\d\d$').hasMatch(code)
          ? l.downloadStatusCode(code)
          : l.downloadUnknown,
  };

  Future<void> _clearFinished(List<DownloadRecord> records) async {
    final l = AppLocalizations.of(context);
    try {
      final repo = ref.read(onlineReadingProgressRepositoryProvider);
      final finished = <DownloadTask>[];
      for (final record in records) {
        final task = record.task;
        if (task.status != DownloadStatus.completed) continue;
        final progress = await repo.getProgress(
          sourceUuid: task.sourceUuid,
          workKey: task.detailUrl,
        );
        if (finishedDownload(task, progress)) finished.add(task);
      }
      if (!mounted) return;
      if (finished.isEmpty) {
        showModernToast(
          context,
          title: l.downloadFinished,
          message: l.downloadNoFinished,
          severity: ModernToastSeverity.info,
        );
        return;
      }
      final yes = await showModernModalDialog<bool>(
        context: context,
        builder: (ctx) => ModernModalDialog(
          title: l.downloadFinished,
          subtitle: l.downloadFinishedHint(finished.length),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final task in finished) Text(task.title)],
          ),
          actions: [
            ModernPillButton(
              label: l.cancel,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            ModernPillButton(
              label: l.delete,
              variant: ModernButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      var cleared = 0;
      for (final task in finished) {
        final current = await repo.getProgress(
          sourceUuid: task.sourceUuid,
          workKey: task.detailUrl,
        );
        if (!mounted) return;
        if (!finishedDownload(task, current) ||
            !identical(
              ref.read(downloadCenterProvider)[task.key]?.task,
              task,
            ) ||
            ref.read(onlineOfflineDownloadProvider)[task.key]?.isRunning ==
                true) {
          continue;
        }
        await ref
            .read(onlineOfflineDownloadProvider.notifier)
            .clearWorkCache(
              task.detail(
                OnlineRuleSource(
                  uuid: task.sourceUuid,
                  name: '',
                  baseUrl: '',
                  mediaType: task.mediaType,
                  enabled: false,
                ),
              ),
            );
        cleared++;
      }
      if (mounted) {
        showModernToast(
          context,
          title: l.downloadFinished,
          message: l.downloadCleared(cleared),
          severity: ModernToastSeverity.success,
        );
      }
    } catch (_) {
      if (mounted) {
        showModernToast(
          context,
          title: l.downloadFinished,
          message: l.cacheClearError,
          severity: ModernToastSeverity.error,
        );
      }
    }
  }

  Future<void> _remove(DownloadTask task) async {
    final l = AppLocalizations.of(context);
    final confirm = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l.dlClear,
        subtitle: task.title,
        content: Text(l.dlClearHint),
        actions: [
          ModernPillButton(
            label: l.cancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ModernPillButton(
            label: l.delete,
            variant: ModernButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    final local = OnlineRuleSource(
      uuid: task.sourceUuid,
      name: '',
      baseUrl: '',
      mediaType: task.mediaType,
    );
    try {
      await ref
          .read(onlineOfflineDownloadProvider.notifier)
          .clearWorkCache(task.detail(local));
    } catch (_) {
      if (mounted) {
        showModernToast(
          context,
          title: task.title,
          message: l.dlOffline,
          severity: ModernToastSeverity.error,
        );
      }
    }
  }

  Future<void> _open(DownloadTask task, {String? chapterUrl}) async {
    if (!busy.add(task.key)) return;
    final l = AppLocalizations.of(context);
    try {
      final center = ref.read(downloadCenterProvider.notifier);
      final progress = await ref
          .read(onlineReadingProgressRepositoryProvider)
          .getProgress(sourceUuid: task.sourceUuid, workKey: task.detailUrl);
      if (!mounted) return;
      final detail = await center.offlineDetail(
        sourceUuid: task.sourceUuid,
        detailUrl: task.detailUrl,
        mediaType: task.mediaType,
        progress: progress,
      );
      if (!mounted) return;
      if (detail == null) throw StateError(l.dlUnavailable);
      final index = chapterUrl == null
          ? onlineResumeChapterIndex(detail, progress) ?? 0
          : detail.chapters.indexWhere((c) => c.url == chapterUrl);
      if (index < 0) throw StateError(l.dlUnavailable);
      await openOnlineChapter(
        context: context,
        ref: ref,
        detail: detail,
        item: OnlineSearchResult(
          sourceUuid: task.sourceUuid,
          sourceName: '',
          mediaType: task.mediaType,
          title: task.title,
          detailUrl: task.detailUrl,
          author: progress?.author,
        ),
        index: index,
        progress: progress,
      );
    } catch (_) {
      if (mounted) {
        showModernToast(
          context,
          title: task.title,
          message: l.dlUnavailable,
          severity: ModernToastSeverity.warning,
        );
      }
    } finally {
      busy.remove(task.key);
    }
  }

  void _details(DownloadRecord record) {
    final l = AppLocalizations.of(context);
    final task = record.task;
    showModernModalDialog<void>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: task.title,
        subtitle: l.dlDetails,
        maxWidth: 510,
        content: Consumer(
          builder: (_, ref, child) {
            final live = ref.watch(
              onlineOfflineDownloadProvider.select((map) => map[task.key]),
            );
            final current =
                ref.watch(downloadCenterProvider)[task.key] ?? record;
            final controller = ref.read(onlineOfflineDownloadProvider.notifier);
            final failures =
                live?.failedChapters.map((c) => c.url).toSet() ?? {};
            return SizedBox(
              height: 320,
              child: ListView.builder(
                itemCount: task.chapters.length,
                itemBuilder: (_, i) {
                  final c = task.chapters[i];
                  final code = live?.isRunning == true
                      ? live?.failures[c.url]
                      : current.task.failures[c.url];
                  final status =
                      current.cached.contains(c.url) ||
                          controller.isCached(task.key, c.url)
                      ? l.dlCompleted
                      : live?.isRunning == true &&
                            live?.currentChapterTitle == c.title &&
                            code == null
                      ? l.dlActive
                      : failures.contains(c.url) || code != null
                      ? l.dlFailed
                      : current.task.status == DownloadStatus.active
                      ? l.dlWaiting
                      : _label(current.task.status, l);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.title.isEmpty
                                ? l.readerChapterNumber(c.index + 1)
                                : c.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (status == l.dlCompleted)
                          ModernIconButton(
                            icon: AppIcons.play,
                            tooltip: l.dlOpen,
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              unawaited(_open(task, chapterUrl: c.url));
                            },
                          ),
                        Flexible(
                          child: Text(
                            status == l.dlFailed ? _reason(l, code) : status,
                            style: TextStyle(
                              color: status == l.dlFailed
                                  ? ctx.palette.danger
                                  : ctx.palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  String _bytes(int bytes) {
    var v = bytes.toDouble();
    var unit = 0;
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    while (v >= 1024 && unit < units.length - 1) {
      v /= 1024;
      unit++;
    }
    return '${v.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final restored = ref.watch(restoreDownloadsProvider);
    final storage = ref.watch(downloadStorageProvider).asData?.value;
    ref.watch(
      onlineOfflineDownloadProvider.select(
        (jobs) =>
            jobs.values.where((job) => job.queued && job.isRunning).length,
      ),
    );
    final queue = ref.watch(
      onlineOfflineDownloadProvider.select(
        (jobs) => jobs.values
            .where((job) => job.isRunning && job.priority && job.queued)
            .firstOrNull
            ?.workKey,
      ),
    );
    final records =
        ref.watch(downloadCenterProvider).values.where((r) {
          final t = r.task;
          return (type == null || type == t.mediaType) &&
              (query.isEmpty ||
                  t.title.toLowerCase().contains(query) ||
                  t.chapters.any((c) => c.title.toLowerCase().contains(query)));
        }).toList()..sort((a, b) {
          if (a.task.key == b.task.key) return 0;
          if (queue == a.task.key) return -1;
          if (queue == b.task.key) return 1;
          return a.task.status.index.compareTo(b.task.status.index);
        });
    final filtered = records
        .where((e) => filter == null || e.task.status == filter)
        .toList();
    final controller = ref.read(onlineOfflineDownloadProvider.notifier);
    final active = records.where((e) => e.task.status == DownloadStatus.active);
    final paused = records.where((e) => e.task.status == DownloadStatus.paused);
    final failed = records.where((e) => e.task.status == DownloadStatus.failed);

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                l.navDownloads,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (active.isNotEmpty)
                    ModernPillButton(
                      icon: AppIcons.pause,
                      label: l.dlPauseAll,
                      onPressed: () {
                        for (final r in active) {
                          controller.pause(r.task.key);
                        }
                      },
                    ),
                  if (paused.isNotEmpty)
                    ModernPillButton(
                      icon: AppIcons.play,
                      label: l.dlResumeAll,
                      onPressed: () {
                        for (final r in paused) {
                          unawaited(_run(r));
                        }
                      },
                    ),
                  if (failed.isNotEmpty)
                    ModernPillButton(
                      icon: AppIcons.refresh,
                      label: l.dlRetryAll,
                      onPressed: () {
                        for (final r in failed) {
                          unawaited(_run(r));
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextBox(
                  key: const Key('download_search'),
                  placeholder: l.downloadFind,
                  onChanged: (value) =>
                      setState(() => query = value.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              ModernDropdownPill<MediaType?>(
                value: type,
                compact: true,
                options: [
                  ModernOption<MediaType?>(value: null, label: l.all),
                  for (final t in MediaType.values)
                    ModernOption<MediaType?>(
                      value: t,
                      label: onlineMediaTypeLabel(t, l),
                    ),
                ],
                onChanged: (t) => setState(() => type = t),
              ),
              if (records.any((r) => r.task.status == DownloadStatus.completed))
                ModernIconButton(
                  icon: AppIcons.broom,
                  tooltip: l.downloadFinished,
                  onPressed: () => _clearFinished(records),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final status in <DownloadStatus?>[
                null,
                ...DownloadStatus.values,
              ])
                if (status != DownloadStatus.stopped ||
                    records.any((e) => e.task.status == status) ||
                    filter == status)
                  ModernPillButton(
                    label:
                        '${_label(status, l)}  ${records.where((e) => status == null || e.task.status == status).length}',
                    compact: true,
                    variant: filter == status
                        ? ModernButtonVariant.primary
                        : ModernButtonVariant.subtle,
                    onPressed: () => setState(() => filter = status),
                  ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: restored.isLoading
                        ? const ProgressRing()
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.download,
                                size: 38,
                                color: p.accentText,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                restored.hasError
                                    ? l.dlOffline
                                    : records.isEmpty &&
                                          type == null &&
                                          query.isEmpty
                                    ? l.dlEmpty
                                    : l.dlNoMatches,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: p.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (restored.hasError)
                                ModernPillButton(
                                  label: l.retry,
                                  onPressed: () =>
                                      ref.invalidate(restoreDownloadsProvider),
                                )
                              else if (records.isEmpty)
                                Text(
                                  l.dlEmptyDetail,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: p.textSecondary),
                                ),
                            ],
                          ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _row(filtered[i], l),
                  ),
          ),
          if (storage != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                [
                  l.dlUsage(_bytes(storage.used)),
                  if (storage.free != null)
                    l.dlRemaining(_bytes(storage.free!)),
                ].join('    ·    '),
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(DownloadRecord row, AppLocalizations l) {
    final t = row.task;
    final p = context.palette;
    final running = t.status == DownloadStatus.active;
    final isFailed = t.status == DownloadStatus.failed;
    final icon = switch (t.mediaType) {
      MediaType.video => AppIcons.videoFilled,
      MediaType.comic => AppIcons.comicFilled,
      MediaType.book => AppIcons.bookFilled,
      MediaType.audio => AppIcons.audioFilled,
    };
    final waiting =
        ref.read(onlineOfflineDownloadProvider)[t.key]?.queued == true;
    final controls = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (row.cached.isNotEmpty)
          ModernPillButton(
            key: ValueKey('download_open_${t.key}'),
            icon: AppIcons.play,
            label: l.dlOpen,
            compact: true,
            onPressed: () => _open(t),
          ),
        ModernIconButton(
          icon: AppIcons.list,
          tooltip: l.dlDetails,
          onPressed: () => _details(row),
        ),
        if (running) ...[
          if (waiting)
            ModernIconButton(
              icon: AppIcons.arrowUp,
              tooltip: l.downloadPromote,
              onPressed: () => ref
                  .read(onlineOfflineDownloadProvider.notifier)
                  .promote(t.key),
            ),
          ModernPillButton(
            icon: AppIcons.pause,
            label: l.dlPause,
            compact: true,
            onPressed: () =>
                ref.read(onlineOfflineDownloadProvider.notifier).pause(t.key),
          ),
          ModernIconButton(
            icon: AppIcons.close,
            tooltip: l.dlStop,
            onPressed: () =>
                ref.read(onlineOfflineDownloadProvider.notifier).cancel(t.key),
          ),
        ] else ...[
          if (t.status != DownloadStatus.completed)
            ModernPillButton(
              icon: isFailed ? AppIcons.refresh : AppIcons.play,
              label: isFailed ? l.retry : l.dlResume,
              compact: true,
              onPressed: busy.contains(t.key) ? null : () => _run(row),
            ),
          ModernIconButton(
            icon: AppIcons.delete,
            tooltip: l.dlClear,
            onPressed: () => _remove(t),
          ),
        ],
      ],
    );
    final detail = Consumer(
      builder: (_, ref, child) {
        final live = ref.watch(
          onlineOfflineDownloadProvider.select((jobs) => jobs[t.key]),
        );
        final total = running
            ? live?.totalCount ?? t.chapters.length
            : t.chapters.length;
        final done = running ? live?.completedCount ?? 0 : row.cached.length;
        final stored = running
            ? null
            : ref.watch(workBytesProvider(t)).asData?.value;
        final time = live?.secondsLeft;
        final label = [
          if (running && waiting) l.downloadWait else _label(t.status, l),
          if (stored != null) l.downloadUsed(_bytes(stored)),
          '$done / $total',
          if (running && !waiting && live != null)
            live.currentChapterTitle.isEmpty
                ? l.dlWaiting
                : live.currentChapterTitle,
          if (running && live != null && live.totalPages > 0)
            '${live.cachedPages}/${live.totalPages}',
        ].join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            if (running && live != null && live.bytes > 0)
              Text(
                [
                  l.downloadBytes(_bytes(live.bytes)),
                  if (live.rate > 0) '${_bytes(live.rate)}/s',
                  if (time != null && time > 0)
                    l.downloadTime(
                      '${time ~/ 60}:${(time % 60).toString().padLeft(2, "0")}',
                    ),
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: p.accentText),
              ),
            if (isFailed && t.failures.isNotEmpty)
              Text(
                _reason(l, t.failures.values.first),
                style: TextStyle(fontSize: 12, color: p.danger),
              ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isFailed ? p.danger : p.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: ColoredBox(
                color: p.surface3,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: total <= 0 ? 0 : (done / total).clamp(0, 1),
                    child: Container(height: 4, color: p.accent),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    return Container(
      key: ValueKey(t.key),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface1,
        borderRadius: AppRadii.mdAll,
        border: Border.all(color: p.borderSubtle),
      ),
      child: LayoutBuilder(
        builder: (_, c) {
          final narrow = c.maxWidth < 640;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: AppRadii.smAll,
                    ),
                    child: Icon(icon, color: p.accentText, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: detail),
                  if (!narrow) ...[const SizedBox(width: 16), controls],
                ],
              ),
              if (narrow)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: controls,
                ),
            ],
          );
        },
      ),
    );
  }
}
