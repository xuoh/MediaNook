import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../providers/app_providers.dart';
import 'download_metrics.dart';
import 'download_center.dart';
import 'online_chapter_cache.dart';

/// Immutable progress snapshot for an online offline caching job across books,
/// comics, videos, and audio.
class OnlineOfflineDownloadProgress {
  const OnlineOfflineDownloadProgress({
    required this.workKey,
    required this.workTitle,
    required this.isComic,
    this.mediaType = MediaType.book,
    this.completedCount = 0,
    this.skippedAlreadyCached = 0,
    this.failedCount = 0,
    this.failedChapters = const [],
    this.totalCount = 0,
    this.isRunning = false,
    this.isCancelled = false,
    this.currentChapterTitle = '',
    this.cachedPages = 0,
    this.totalPages = 0,
    this.bytes = 0,
    this.rate = 0,
    this.secondsLeft,
    this.failures = const {},
    this.queued = false,
    this.priority = false,
  });

  final String workKey;
  final String workTitle;
  final bool isComic;
  final MediaType mediaType;
  final int completedCount;
  final int skippedAlreadyCached;
  final int failedCount;
  final List<OnlineChapter> failedChapters;
  final int totalCount;
  final bool isRunning;
  final bool isCancelled;
  final String currentChapterTitle;
  final int cachedPages;
  final int totalPages;
  final int bytes, rate;
  final int? secondsLeft;
  final Map<String, String> failures;
  final bool queued, priority;

  int get processedCount => completedCount + failedCount;
  double get fraction =>
      totalCount > 0 ? (processedCount / totalCount).clamp(0.0, 1.0) : 0.0;

  OnlineOfflineDownloadProgress copyWith({
    int? completedCount,
    int? skippedAlreadyCached,
    int? failedCount,
    List<OnlineChapter>? failedChapters,
    int? totalCount,
    bool? isRunning,
    bool? isCancelled,
    String? currentChapterTitle,
    int? cachedPages,
    int? totalPages,
    DownloadMeter? meter,
    Map<String, String>? failures,
    bool? queued,
    bool? priority,
  }) => OnlineOfflineDownloadProgress(
    workKey: workKey,
    workTitle: workTitle,
    isComic: isComic,
    mediaType: mediaType,
    completedCount: completedCount ?? this.completedCount,
    skippedAlreadyCached: skippedAlreadyCached ?? this.skippedAlreadyCached,
    failedCount: failedCount ?? this.failedCount,
    failedChapters: failedChapters ?? this.failedChapters,
    totalCount: totalCount ?? this.totalCount,
    isRunning: isRunning ?? this.isRunning,
    isCancelled: isCancelled ?? this.isCancelled,
    currentChapterTitle: currentChapterTitle ?? this.currentChapterTitle,
    cachedPages: cachedPages ?? this.cachedPages,
    totalPages: totalPages ?? this.totalPages,
    bytes: meter?.bytes ?? bytes,
    rate: meter?.bytesPerSecond ?? rate,
    secondsLeft: meter == null ? secondsLeft : meter.secondsLeft,
    failures: failures ?? this.failures,
    queued: queued ?? this.queued,
    priority: priority ?? this.priority,
  );
}

class _CancelFlag {
  bool cancelled = false;
  final cached = <String>{};
  final ready = Completer<void>();
}

/// Manages bounded-concurrency, cancellable offline downloads for ALL four
/// online media types (book chapters, comic episodes + images, video episodes
/// [MP4 / HLS], and audio tracks), supporting arbitrary custom chapter/episode
/// selection.
class OnlineOfflineDownloadController
    extends Notifier<Map<String, OnlineOfflineDownloadProgress>> {
  final Map<String, _CancelFlag> _cancelFlags = {};
  final _transferring = <_CancelFlag>{};
  final _clearing = <MediaType>{};
  final _removing = <String>{};

  // "Resume all" must not start an unbounded number of requests. Each
  // admitted work also limits its own chapter and image workers.
  void _admitWaiting() {
    for (final flag in _cancelFlags.values) {
      if (_transferring.length >= 3) break;
      if (flag.ready.isCompleted) continue;
      _transferring.add(flag);
      flag.ready.complete();
    }
  }

  void promote(String key) {
    final flag = _cancelFlags[key];
    if (flag == null || flag.ready.isCompleted) return;
    final all = {key: flag, ..._cancelFlags};
    _cancelFlags
      ..clear()
      ..addAll(all);
    state = {
      for (final e in state.entries)
        e.key: e.value.copyWith(priority: e.key == key),
    };
  }

  void _release(_CancelFlag flag) {
    if (!flag.ready.isCompleted) flag.ready.complete();
    _transferring.remove(flag);
    _admitWaiting();
  }

  static String workKeyFor(String sourceUuid, String detailUrl) =>
      '$sourceUuid::$detailUrl';

  @override
  Map<String, OnlineOfflineDownloadProgress> build() {
    ref.onDispose(() {
      for (final flag in _cancelFlags.values) {
        flag.cancelled = true;
        if (!flag.ready.isCompleted) flag.ready.complete();
      }
      _cancelFlags.clear();
      _transferring.clear();
    });
    return const {};
  }

  void _putState(String key, OnlineOfflineDownloadProgress progress) {
    if (!ref.mounted) return;
    state = {...state, key: progress};
  }

  Future<void> restoreFailures(OnlineWorkDetail detail) async {
    final key = workKeyFor(detail.source.uuid, detail.detailUrl);
    final before = state[key];
    if (before?.isRunning == true) return;
    try {
      final failures = await ref
          .read(onlineOfflineCacheServiceProvider)
          .failedChapters(detail);
      if (!ref.mounted || !identical(state[key], before)) return;
      if (failures.isEmpty && before == null) return;
      final job = before ?? OnlineOfflineDownloadProgress(
        workKey: key,
        workTitle: detail.title,
        isComic: detail.source.mediaType == MediaType.comic,
        mediaType: detail.source.mediaType,
      );
      _putState(key, job.copyWith(
        failedChapters: List.unmodifiable(failures),
        failedCount: failures.length,
      ));
    } catch (_) {
      // An unavailable cache must not block opening the online detail page.
    }
  }

  bool isCached(String key, String url) =>
      _cancelFlags[key]?.cached.contains(url) ?? false;

  Future<void> pause(String workKey) => cancel(workKey, paused: true);

  Future<void> cancel(String workKey, {bool paused = false}) async {
    final flag = _cancelFlags.remove(workKey);
    if (flag != null) {
      flag.cancelled = true;
      _release(flag);
    }
    final cur = state[workKey];
    if (cur != null && cur.isRunning) {
      _putState(workKey, cur.copyWith(isRunning: false, isCancelled: true));
      await ref.read(downloadCenterProvider.notifier)
          .finish(workKey, paused ? DownloadStatus.paused : DownloadStatus.stopped)
          .catchError((Object _) {});
    }
  }

  Future<void> cacheAhead(OnlineWorkDetail detail, int index) async {
    if (detail.isOffline || !detail.source.enabled) return;
    try {
      final count = await ref
          .read(mediaPreferencesProvider)
          .get(cacheAheadKey(detail));
      if (!ref.mounted || count is! int || count <= 0) return;
      final targets = cacheAheadSelection(detail, index, count);
      if (targets.isEmpty) return;
      final key = workKeyFor(detail.source.uuid, detail.detailUrl);
      final source = await ref
          .read(onlineSourceRepositoryProvider)
          .getByUuid(detail.source.uuid);
      if (!ref.mounted ||
          source == null ||
          !source.enabled ||
          source.mediaType != detail.source.mediaType) {
        return;
      }
      final previous =
          ref.read(downloadCenterProvider)[key]?.task ??
          await ref.read(onlineOfflineCacheServiceProvider).loadTask(key);
      if (!ref.mounted ||
          state[key]?.isRunning == true ||
          previous != null && previous.status != DownloadStatus.completed) {
        return;
      }
      await downloadChapters(
        detail: OnlineWorkDetail(
          source: source,
          title: detail.title,
          detailUrl: detail.detailUrl,
          chapters: detail.chapters,
        ),
        chapters: targets,
        httpProxy: ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings
            .httpProxy,
      );
    } catch (_) {
      // Optional background work should never block the requested chapter.
    }
  }

  /// Downloads arbitrary user-selected [chapters] (chapters, comic episodes,
  /// video episodes, or audio tracks) of [detail] to persistent offline cache.
  Future<OnlineOfflineDownloadProgress> downloadChapters({
    required OnlineWorkDetail detail,
    required List<OnlineChapter> chapters,
    String? httpProxy,
  }) async {
    final key = workKeyFor(detail.source.uuid, detail.detailUrl);
    final existing = state[key];
    if (existing != null && existing.isRunning) {
      return existing;
    }

    // Deduplicate chapters by URL so sources that repeat "Latest Chapters" at
    // the top of the TOC never double-count or double-download a single chapter.
    final uniqueChapters = <OnlineChapter>[];
    final seenChapterUrls = <String>{};
    for (final c in chapters) {
      if (seenChapterUrls.add(c.url)) {
        uniqueChapters.add(c);
      }
    }

    final mediaType = detail.source.mediaType;
    final isComic = mediaType == MediaType.comic;
    if (_clearing.contains(mediaType) || _removing.contains(key)) {
      return OnlineOfflineDownloadProgress(
        workKey: key,
        workTitle: detail.title,
        mediaType: mediaType,
        isComic: isComic,
        isCancelled: true,
      );
    }
    final flag = _CancelFlag();
    final diskCache = ref.read(onlineOfflineCacheServiceProvider);
    final memCache = ref.read(onlineChapterCacheProvider);
    final service = ref.read(onlineSourceServiceProvider);
    final settings = ref.read(appSettingsProvider).asData?.value;
    final followProxy = settings?.onlineSourceSettings.followSystemProxy ?? true;
    final preferredAudioQuality =
        settings?.onlineSourceSettings.preferredAudioQuality ??
            OnlineAudioQuality.auto;

    final remainingFailures = {
      for (final chapter in existing?.failedChapters ?? const <OnlineChapter>[])
        chapter.url: chapter,
    };
    var progress = OnlineOfflineDownloadProgress(
      workKey: key,
      workTitle: detail.title,
      isComic: isComic,
      mediaType: mediaType,
      totalCount: uniqueChapters.length,
      failedChapters: List.unmodifiable(remainingFailures.values),
      isRunning: true,
    );
    _cancelFlags[key] = flag;
    _admitWaiting();
    progress = progress.copyWith(queued: !flag.ready.isCompleted);
    _putState(key, progress);

    final center = ref.read(downloadCenterProvider.notifier);
    if (uniqueChapters.isNotEmpty) {
      try {
        await center.begin(detail, uniqueChapters);
      } catch (_) {
        // Keep the active transfer available even if the journal is read-only.
      }
    }

    await flag.ready.future;
    if (flag.cancelled || !ref.mounted) {
      return progress.copyWith(isRunning: false, isCancelled: true);
    }
    final meter = DownloadMeter();
    final errors = <String, String>{};
    progress = progress.copyWith(queued: false);
    _putState(key, progress);
    void transferred(String url, int bytes, [int total = 0]) {
      if (flag.cancelled || !ref.mounted) return;
      meter.add(url, bytes, total);
      if (meter.shouldPublish()) {
        progress = progress.copyWith(meter: meter);
        _putState(key, progress);
      }
    }
    if (existing == null) {
      try {
        for (final chapter in await diskCache.failedChapters(detail)) {
          remainingFailures[chapter.url] = chapter;
        }
      } catch (_) {
        // Still allow downloads if failure markers cannot be read.
      }
    }
    final urls = [for (final c in uniqueChapters) c.url];
    Set<String> alreadyCached;
    try {
      alreadyCached = switch (mediaType) {
        MediaType.book => await diskCache.listCachedBookChapterUrls(
            sourceUuid: detail.source.uuid,
            candidateUrls: urls,
          ),
        MediaType.comic => await diskCache.listCachedComicChapterUrls(
            sourceUuid: detail.source.uuid,
            candidateUrls: urls,
          ),
        MediaType.video || MediaType.audio =>
          await diskCache.listCachedMediaStreamUrls(
            sourceUuid: detail.source.uuid,
            mediaType: mediaType,
            candidateUrls: urls,
          ),
      };
    } catch (_) {
      // Still try each chapter when reading the cache index fails.
      alreadyCached = const {};
    }

    flag.cached.addAll(alreadyCached);
    var completed = 0;
    var skipped = 0;
    var failed = 0;

    Future<void> recordFailure(OnlineChapter chapter, bool failed) async {
      if (!failed && !remainingFailures.containsKey(chapter.url)) return;
      try {
        await diskCache.setChapterFailure(detail, chapter, failed: failed);
      } catch (_) {
        // Keep retries available in memory even when storage is full.
      }
      if (failed) {
        remainingFailures[chapter.url] = chapter;
      } else {
        remainingFailures.remove(chapter.url);
      }
    }

    final pending = <OnlineChapter>[];
    for (final ch in uniqueChapters) {
      if (flag.cancelled || !ref.mounted) break;
      if (alreadyCached.contains(ch.url)) {
        completed++;
        skipped++;
        await recordFailure(ch, false);
      } else {
        pending.add(ch);
      }
    }

    if (!flag.cancelled) {
      progress = progress.copyWith(
        completedCount: completed,
        skippedAlreadyCached: skipped,
        failedChapters: List.unmodifiable(remainingFailures.values),
      );
      _putState(key, progress);
    }

    meter.planned = pending.length;
    meter.start();
    final concurrency = switch (mediaType) {
      MediaType.book => 3,
      MediaType.audio => 2,
      MediaType.comic || MediaType.video => 1,
    };
    var nextIdx = 0;

    Future<void> worker() async {
      while (!flag.cancelled && ref.mounted) {
        if (nextIdx >= pending.length) break;
        final ch = pending[nextIdx++];
        progress = progress.copyWith(
          meter: (meter
            ..completed = completed + failed - skipped
            ..parts(0, 0)),
          failures: Map.unmodifiable(errors),
          completedCount: completed,
          skippedAlreadyCached: skipped,
          failedCount: failed,
          currentChapterTitle: ch.title,
          cachedPages: 0,
          totalPages: 0,
        );
        _putState(key, progress);

        var success = false;
        String? errorCode;
        try {
          switch (mediaType) {
            case MediaType.book:
              final content = await service.fetchBookChapter(
                source: detail.source,
                chapter: ch,
                httpProxy: httpProxy,
              );
              if (flag.cancelled) break;
              if (content.paragraphs.isNotEmpty) {
                await diskCache.writeBookChapter(
                  sourceUuid: detail.source.uuid,
                  chapterUrl: ch.url,
                  content: content,
                );
                transferred(
                  ch.url,
                  utf8.encode(content.paragraphs.join()).length,
                );
                memCache.seedBookChapter(detail.source.uuid, ch.url, content);
                success = true;
              }

            case MediaType.comic:
              final pages = await service.fetchComicPages(
                source: detail.source,
                chapter: ch,
                httpProxy: httpProxy,
              );
              if (flag.cancelled) break;
              if (pages.imageUrls.isNotEmpty) {
                await diskCache.writeComicChapter(
                  sourceUuid: detail.source.uuid,
                  chapterUrl: ch.url,
                  pages: pages,
                );
                if (flag.cancelled || !ref.mounted) break;
                var imgIdx = 0;
                var imgOk = 0;
                void recordPage() {
                  imgOk++;
                  meter.parts(imgOk, pages.imageUrls.length);
                  if (flag.cancelled || !ref.mounted) return;
                  progress = progress.copyWith(
                    meter: meter,
                    cachedPages: imgOk,
                    totalPages: pages.imageUrls.length,
                  );
                  _putState(key, progress);
                }

                progress = progress.copyWith(
                  totalPages: pages.imageUrls.length,
                );
                _putState(key, progress);
                Future<void> imgWorker() async {
                  while (!flag.cancelled && ref.mounted) {
                    if (imgIdx >= pages.imageUrls.length) break;
                    final imgUrl = pages.imageUrls[imgIdx++];
                    try {
                      final existingBytes =
                          await diskCache.readComicImage(imgUrl);
                      if (existingBytes != null && existingBytes.isNotEmpty) {
                        recordPage();
                        continue;
                      }
                      final bytes = await service.fetchImageBytes(
                        url: imgUrl,
                        headers: pages.headers,
                        httpProxy: httpProxy,
                      );
                      if (flag.cancelled || !ref.mounted) break;
                      if (bytes != null && bytes.isNotEmpty) {
                        transferred(ch.url, bytes.length);
                        await diskCache.writeComicImage(imgUrl, bytes);
                        recordPage();
                      }
                    } catch (e) {
                      errorCode ??= downloadFailure(e);
                    }
                  }
                }

                await Future.wait([for (var i = 0; i < 3; i++) imgWorker()]);
                if (flag.cancelled) break;
                if (imgOk == pages.imageUrls.length) {
                  memCache.seedComicChapter(detail.source.uuid, ch.url, pages);
                  success = true;
                }
              }

            case MediaType.video:
            case MediaType.audio:
              final stream = await service.resolveStream(
                source: detail.source,
                chapter: ch,
                preferredAudioQuality: preferredAudioQuality,
                httpProxy: httpProxy,
              );
              if (flag.cancelled) break;
              if (stream.streamUrl.trim().isNotEmpty) {
                await diskCache.downloadAndCacheMediaStream(
                  sourceUuid: detail.source.uuid,
                  chapterUrl: ch.url,
                  mediaType: mediaType,
                  streamUrl: stream.streamUrl,
                  headers: stream.headers,
                  lyrics: stream.lyricsTextOrUrl,
                  httpProxy: httpProxy,
                  followSystemProxy: followProxy,
                  isCancelled: () => flag.cancelled || !ref.mounted,
                  onBytes: (bytes, total) => transferred(ch.url, bytes, total),
                  onParts: meter.parts,
                );
                success = true;
              }
          }
        } catch (e) {
          errorCode = downloadFailure(e);
        }

        if (flag.cancelled || !ref.mounted) break;
        if (success) {
          flag.cached.add(ch.url);
          completed++;
          await recordFailure(ch, false);
        } else {
          failed++;
          errors[ch.url] = errorCode ?? 'invalid';
          await recordFailure(ch, true);
        }
        if (flag.cancelled || !ref.mounted) break;
        progress = progress.copyWith(
          meter: (meter
            ..completed = completed + failed - skipped
            ..parts(0, 0)),
          failures: Map.unmodifiable(errors),
          completedCount: completed,
          skippedAlreadyCached: skipped,
          failedCount: failed,
          failedChapters: List.unmodifiable(remainingFailures.values),
        );
        _putState(key, progress);
      }
    }

    await Future.wait([
      for (var i = 0; i < concurrency; i++) worker(),
    ]);

    final finished = progress.copyWith(
      meter: meter,
      failures: Map.unmodifiable(errors),
      completedCount: completed,
      skippedAlreadyCached: skipped,
      failedCount: failed,
      failedChapters: List.unmodifiable(remainingFailures.values),
      isRunning: false,
      isCancelled: flag.cancelled,
    );
    if (identical(_cancelFlags[key], flag)) {
      _cancelFlags.remove(key);
      _release(flag);
      _putState(key, finished);
      try {
        await center.finish(
          key,
          remainingFailures.isEmpty
              ? DownloadStatus.completed
              : DownloadStatus.failed,
          errors: errors,
        );
      } catch (_) {
        // Network results remain accessible even if persistence failed.
      }
    }
    return finished;
  }

  Future<bool> clearTypes(Set<MediaType> types) async {
    if (_clearing.isNotEmpty ||
        state.values.any(
          (job) => job.isRunning && types.contains(job.mediaType),
        )) {
      return false;
    }
    _clearing.addAll(types);
    try {
      await ref.read(downloadCenterProvider.notifier).clearTypes(types);
      if (ref.mounted) {
        state = Map.of(state)
          ..removeWhere((_, j) => types.contains(j.mediaType));
        ref.invalidate(onlineChapterCacheProvider);
      }
      return true;
    } finally {
      _clearing.clear();
    }
  }

  Future<void> clearSelectedChapters({
    required OnlineWorkDetail detail,
    required List<OnlineChapter> chapters,
  }) async {
    if (chapters.isEmpty) return;
    final key = workKeyFor(detail.source.uuid, detail.detailUrl);
    final removed = chapters.map((c) => c.url).toSet();
    final disk = ref.read(onlineOfflineCacheServiceProvider);
    for (final chapter in chapters) {
      await disk.setChapterFailure(detail, chapter, failed: false);
    }
    if (!ref.mounted) return;
    await ref
        .read(onlineOfflineCacheServiceProvider)
        .clearCachedChapters(
          sourceUuid: detail.source.uuid,
          mediaType: detail.source.mediaType,
          chapterUrls: [for (final c in chapters) c.url],
        );
    if (!ref.mounted) return;
    await ref.read(downloadCenterProvider.notifier).remove(key, only: removed);
    if (ref.mounted) await restoreFailures(detail);
  }

  Future<void> clearWorkCache(OnlineWorkDetail detail) async {
    final key = workKeyFor(detail.source.uuid, detail.detailUrl);
    if (!_removing.add(key)) throw StateError('Already clearing cache');
    try {
      await cancel(key);
      if (!ref.mounted) return;
      await ref
          .read(onlineOfflineCacheServiceProvider)
          .clearCachedChapters(
            sourceUuid: detail.source.uuid,
            mediaType: detail.source.mediaType,
            chapterUrls: [for (final c in detail.chapters) c.url],
          );
      if (!ref.mounted) return;
      await ref.read(onlineOfflineCacheServiceProvider).clearFailures(detail);
      if (!ref.mounted) return;
      await ref.read(downloadCenterProvider.notifier).remove(key);
      if (!ref.mounted) return;
      state = Map<String, OnlineOfflineDownloadProgress>.of(state)..remove(key);
    } catch (_) {
      if (ref.mounted) {
        await ref
            .read(downloadCenterProvider.notifier)
            .finish(key, DownloadStatus.failed);
      }
      rethrow;
    } finally {
      _removing.remove(key);
    }
  }
}

final onlineOfflineDownloadProvider =
    NotifierProvider<
      OnlineOfflineDownloadController,
      Map<String, OnlineOfflineDownloadProgress>
    >(OnlineOfflineDownloadController.new);
