import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/online_offline_cache_service.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/online_reading_progress.dart';
import '../providers/app_providers.dart';

typedef DownloadRecord = ({DownloadTask task, Set<String> cached});

final downloadCenterProvider =
    NotifierProvider<DownloadCenter, Map<String, DownloadRecord>>(
      DownloadCenter.new,
    );

final workBytesProvider = FutureProvider.autoDispose.family<int, DownloadTask>(
  (ref, task) => ref.watch(onlineOfflineCacheServiceProvider).taskBytes(task),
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
  final _unrequested = <String, ({Set<String> urls, DownloadStatus status})>{};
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

  /// Build a local-only directory without retaining source credentials. Old
  /// downloads may have only a reading checkpoint and no selection journal.
  Future<OnlineWorkDetail?> offlineDetail({
    required String sourceUuid,
    required String detailUrl,
    required MediaType mediaType,
    OnlineReadingProgress? progress,
  }) async {
    final key = '$sourceUuid::$detailUrl';
    final saved = state[key]?.task ?? await cache.loadTask(key);
    if (!ref.mounted) return null;
    if (saved != null && saved.mediaType != mediaType) return null;
    final chapters = {
      for (final c in saved?.chapters ?? const <OnlineChapter>[]) c.url: c,
    };
    if (progress != null &&
        progress.chapterKey.isNotEmpty &&
        progress.workKey == detailUrl &&
        progress.sourceUuid == sourceUuid &&
        progress.mediaType == mediaType &&
        progress.chapterIndex >= 0) {
      chapters.putIfAbsent(
        progress.chapterKey,
        () => OnlineChapter(
          index: progress.chapterIndex,
          url: progress.chapterKey,
          title: progress.chapterTitle,
        ),
      );
    }
    if (chapters.isEmpty) return null;
    final task = DownloadTask(
      sourceUuid: sourceUuid,
      detailUrl: detailUrl,
      mediaType: mediaType,
      title: saved?.title ?? progress!.workTitle,
      chapters: chapters.values.toList(),
      status: DownloadStatus.completed,
    );
    final valid = await _cached(task);
    final available =
        task.chapters
            .where((c) => c.index >= 0 && valid.contains(c.url))
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (available.isEmpty) return null;
    // Comic totalPages is the number of images in one chapter.
    final previousCount = mediaType == MediaType.comic
        ? 0
        : progress?.totalPages ?? 0;
    final total = task.chapters.fold<int>(
      math.max(saved?.totalChapters ?? 0, previousCount),
      (n, c) => math.max(n, c.index + 1),
    );
    return OnlineWorkDetail(
      source: OnlineRuleSource(
        uuid: sourceUuid,
        name: sourceUuid,
        mediaType: mediaType,
        baseUrl: '',
        enabled: false,
      ),
      title: task.title,
      detailUrl: detailUrl,
      chapters: available,
      offlineTotalChapters: total,
    );
  }

  int _restoreGeneration = 0;

  Future<void> restore() async {
    final generation = ++_restoreGeneration;
    final records = await cache.loadTasks();
    for (final task in records) {
      if (!ref.mounted || generation != _restoreGeneration) return;
      if (_changed.contains(task.key)) continue;
      final valid = await _cached(task);
      if (!ref.mounted || generation != _restoreGeneration) return;
      if (_changed.contains(task.key)) continue;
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
    final failures = Map.of(task.failures)
      ..removeWhere((url, _) => valid.contains(url));
    if (status == DownloadStatus.failed) {
      for (final c in task.chapters) {
        if (!valid.contains(c.url)) {
          failures.putIfAbsent(c.url, () => 'invalid');
        }
      }
    }
    state = {
      ...state,
      task.key: (
        task: task.withStatus(status, errors: failures),
        cached: valid,
      ),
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
      final pending = old?.status;
      if (old != null &&
          (pending == DownloadStatus.paused ||
              pending == DownloadStatus.stopped ||
              pending == DownloadStatus.active)) {
        _unrequested[key] = (
          urls: old.chapters.map((c) => c.url).toSet()
            ..removeAll(requested.map((c) => c.url)),
          status: pending == DownloadStatus.stopped
              ? DownloadStatus.stopped
              : DownloadStatus.paused,
        );
      }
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
        failures: old?.failures ?? const {},
        totalChapters: selection.values.fold<int>(
          math.max(old?.totalChapters ?? 0, detail.totalChapters),
          (n, c) => math.max(n, c.index + 1),
        ),
        status: DownloadStatus.active,
      );
      state = {
        ...state,
        key: (task: task, cached: state[key]?.cached ?? <String>{}),
      };
      await cache.saveTask(task);
    });
  }

  Future<void> finish(String key, DownloadStatus status,{Map<String,String> errors=const {}}) =>
      _serialize(key, () async {
        if (!ref.mounted) return;
        final old = state[key];
        if (old == null) return;
        final valid = await _cached(old.task);
        if (!ref.mounted) return;
        final pending = _unrequested.remove(key);
        // A successful subset does not make the remaining paused chapters fail.
        final keepPending =
            status == DownloadStatus.completed &&
            pending != null &&
            old.task.chapters.every(
              (c) => valid.contains(c.url) || pending.urls.contains(c.url),
            );
        _publish(
          old.task.withStatus(keepPending ? pending.status : status,
            errors:{...old.task.failures,...errors}),
          valid,
        );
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

  Future<void> clearTypes(Set<MediaType> types) async {
    await Future.wait(_writes.values.toList());
    if (!ref.mounted) return;
    await cache.clearTypes(types);
    if (!ref.mounted) return;
    ++_restoreGeneration;
    final kept = Map.of(state);
    kept.removeWhere((key, record) {
      if (!types.contains(record.task.mediaType)) return false;
      _changed.add(key);
      _unrequested.remove(key);
      return true;
    });
    state = kept;
    ref.invalidate(downloadStorageProvider);
    ref.invalidate(restoreDownloadsProvider);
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
            failures: Map.of(current.failures)
              ..removeWhere((k, _) => only.contains(k)),
            totalChapters: current.totalChapters,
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
