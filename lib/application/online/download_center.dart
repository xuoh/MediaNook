import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/online_offline_cache_service.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../providers/app_providers.dart';

typedef DownloadRecord = ({DownloadTask task, Set<String> cached});

final downloadCenterProvider =
    NotifierProvider<DownloadCenter, Map<String, DownloadRecord>>(
      DownloadCenter.new,
    );

final downloadStorageProvider = FutureProvider.autoDispose((ref) async {
  final cache = ref.watch(onlineOfflineCacheServiceProvider);
  final stats = await cache.getStats();
  return (used: stats.totalBytes, free: await cache.freeBytes());
});

/// The journal records selections. Disk validation is authoritative for
/// completion, including after termination between two chapter downloads.
class DownloadCenter extends Notifier<Map<String, DownloadRecord>> {
  final _writes = <String, Future<void>>{};
  final _changed = <String>{};
  late OnlineOfflineCacheService cache;

  @override
  Map<String, DownloadRecord> build() {
    cache = ref.watch(onlineOfflineCacheServiceProvider);
    return const {};
  }

  Future<Set<String>> _cached(DownloadTask task) async {
    final urls = task.chapters.map((c) => c.url).toList();
    try {
      return await switch (task.mediaType) {
        MediaType.book => cache.listCachedBookChapterUrls(
          sourceUuid: task.sourceUuid,
          candidateUrls: urls,
        ),
        MediaType.comic => cache.listCachedComicChapterUrls(
          sourceUuid: task.sourceUuid,
          candidateUrls: urls,
        ),
        _ => cache.listCachedMediaStreamUrls(
          sourceUuid: task.sourceUuid,
          mediaType: task.mediaType,
          candidateUrls: urls,
        ),
      };
    } catch (_) {
      // Unverified files remain retryable. Keep restoring other works.
      return const {};
    }
  }

  Future<void> restore() async {
    final records = await cache.loadTasks();
    for (final task in records) {
      if (!ref.mounted || _changed.contains(task.key)) continue;
      final valid = await _cached(task);
      if (!ref.mounted || _changed.contains(task.key)) continue;
      _publish(task, valid);
    }
  }

  void _publish(DownloadTask task, Set<String> valid) {
    final status = valid.length == task.chapters.length
        ? DownloadStatus.completed
        : switch (task.status) {
            DownloadStatus.active => DownloadStatus.paused,
            DownloadStatus.completed => DownloadStatus.failed,
            _ => task.status,
          };
    state = {
      ...state,
      task.key: (task: task.withStatus(status), cached: valid),
    };
  }

  // Order writes per work, so validating a large comic cannot stall another job.
  Future<void> _serialize(String key, Future<void> Function() operation) async {
    final next = (_writes[key] ?? Future<void>.value()).then(
      (_) => operation(),
    );
    final pending = next.catchError((Object _) {});
    _writes[key] = pending;
    try {
      await next;
    } finally {
      if (identical(_writes[key], pending)) _writes.remove(key);
    }
  }

  Future<void> begin(
    OnlineWorkDetail detail,
    List<OnlineChapter> requested,
  ) async {
    final key = '${detail.source.uuid}::${detail.detailUrl}';
    _changed.add(key);
    await _serialize(key, () async {
      final old = state[key]?.task ?? await cache.loadTask(key);
      if (!ref.mounted) return;
      final selection = {
        for (final c in old?.chapters ?? const <OnlineChapter>[]) c.url: c,
        for (final c in requested) c.url: c,
      };
      final task = DownloadTask(
        sourceUuid: detail.source.uuid,
        detailUrl: detail.detailUrl,
        title: detail.title,
        mediaType: detail.source.mediaType,
        chapters: selection.values.toList(),
        status: DownloadStatus.active,
      );
      state = {
        ...state,
        key: (task: task, cached: state[key]?.cached ?? <String>{}),
      };
      await cache.saveTask(task);
    });
  }

  Future<void> finish(String key, DownloadStatus status) =>
      _serialize(key, () async {
        if (!ref.mounted) return;
        final old = state[key];
        if (old == null) return;
        final task = old.task.withStatus(status);
        final valid = await _cached(task);
        if (!ref.mounted) return;
        _publish(task, valid);
        ref.invalidate(downloadStorageProvider);
        await cache.saveTask(state[key]!.task);
      });

  Future<OnlineRuleSource?> sourceFor(DownloadTask task) async {
    final source = await ref
        .read(onlineSourceRepositoryProvider)
        .getByUuid(task.sourceUuid);
    if (source == null ||
        !source.enabled ||
        source.mediaType != task.mediaType) {
      return null;
    }
    return source;
  }

  Future<void> remove(String key, {Set<String>? only}) {
    _changed.add(key);
    return _serialize(key, () async {
      if (!ref.mounted) return;
      final current = state[key]?.task ?? await cache.loadTask(key);
      if (!ref.mounted) return;
      if (only != null && current != null) {
        final remaining = current.chapters
            .where((c) => !only.contains(c.url))
            .toList();
        if (remaining.isNotEmpty) {
          final next = DownloadTask(
            sourceUuid: current.sourceUuid,
            detailUrl: current.detailUrl,
            title: current.title,
            mediaType: current.mediaType,
            chapters: remaining,
            status: current.status,
          );
          final valid = await _cached(next);
          if (!ref.mounted) return;
          _publish(next, valid);
          await cache.saveTask(state[key]!.task);
          if (ref.mounted) ref.invalidate(downloadStorageProvider);
          return;
        }
      }
      await cache.removeTask(key);
      if (!ref.mounted) return;
      state = Map.of(state)..remove(key);
      ref.invalidate(downloadStorageProvider);
    });
  }
}

final restoreDownloadsProvider = FutureProvider((ref) async {
  final center = ref.watch(downloadCenterProvider.notifier);
  await center.restore();
});
