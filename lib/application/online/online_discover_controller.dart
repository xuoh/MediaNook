import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import '../providers/app_providers.dart';
import 'bounded_host_task_queue.dart';
import 'source_health.dart';
import 'online_work_aggregator.dart';

export 'bounded_host_task_queue.dart';
export 'online_work_aggregator.dart';

/// Active view section inside Online Discover.
enum OnlineDiscoverSection { discover, favorites, history }

/// Session-persistent state for Online Discover so switching sidebar tabs
/// preserves the active search query, filters, streaming results, explore
/// categories, and section selection.
class OnlineDiscoverState {
  const OnlineDiscoverState({
    this.section = OnlineDiscoverSection.discover,
    this.selectedType,
    this.selectedSourceUuid,
    this.query = '',
    this.searching = false,
    this.hasExecutedQuery = false,
    this.isExploreMode = false,
    this.page = 1,
    this.selectedExploreIndex = 0,
    this.exploreEntries = const [],
    this.results = const [],
    this.aggregatedResults = const [],
    this.errors = const [],
    this.totalSourcesInFlight = 0,
    this.completedSourcesInFlight = 0,
  });

  final OnlineDiscoverSection section;
  final MediaType? selectedType;
  final String? selectedSourceUuid;
  final String query;
  final bool searching;
  final bool hasExecutedQuery;
  final bool isExploreMode;
  final int page;
  final int selectedExploreIndex;
  final List<OnlineExploreEntry> exploreEntries;
  final List<OnlineResultPair> results;

  /// Cross-source aggregated logical works so duplicate matches across multiple
  /// sources display as a single unified card with in-detail source switching.
  final List<OnlineAggregatedWork> aggregatedResults;
  final List<String> errors;
  final int totalSourcesInFlight;
  final int completedSourcesInFlight;

  static const maxPage = 9999;
  bool get canGoBack => hasExecutedQuery && !searching && page > 1;
  bool get canGoForward =>
      hasExecutedQuery && !searching && results.isNotEmpty && page < maxPage;

  double get progressRatio => totalSourcesInFlight <= 0
      ? 0.0
      : (completedSourcesInFlight / totalSourcesInFlight).clamp(0.0, 1.0);

  static const _sentinel = Object();

  OnlineDiscoverState copyWith({
    OnlineDiscoverSection? section,
    Object? selectedType = _sentinel,
    Object? selectedSourceUuid = _sentinel,
    String? query,
    bool? searching,
    bool? hasExecutedQuery,
    bool? isExploreMode,
    int? page,
    int? selectedExploreIndex,
    List<OnlineExploreEntry>? exploreEntries,
    List<OnlineResultPair>? results,
    List<OnlineAggregatedWork>? aggregatedResults,
    List<String>? errors,
    int? totalSourcesInFlight,
    int? completedSourcesInFlight,
  }) {
    return OnlineDiscoverState(
      section: section ?? this.section,
      selectedType: identical(selectedType, _sentinel)
          ? this.selectedType
          : selectedType as MediaType?,
      selectedSourceUuid: identical(selectedSourceUuid, _sentinel)
          ? this.selectedSourceUuid
          : selectedSourceUuid as String?,
      query: query ?? this.query,
      searching: searching ?? this.searching,
      hasExecutedQuery: hasExecutedQuery ?? this.hasExecutedQuery,
      isExploreMode: isExploreMode ?? this.isExploreMode,
      page: page ?? this.page,
      selectedExploreIndex: selectedExploreIndex ?? this.selectedExploreIndex,
      exploreEntries: exploreEntries ?? this.exploreEntries,
      results: results ?? this.results,
      aggregatedResults: aggregatedResults ?? this.aggregatedResults,
      errors: errors ?? this.errors,
      totalSourcesInFlight: totalSourcesInFlight ?? this.totalSourcesInFlight,
      completedSourcesInFlight:
          completedSourcesInFlight ?? this.completedSourcesInFlight,
    );
  }
}

/// Manages session-persistent online discovery, bounded host-aware concurrent
/// search/explore updates, true queue cancellation, and category pagination.
class OnlineDiscoverController extends Notifier<OnlineDiscoverState> {
  static const int maxGlobalConcurrency =
      BoundedHostTaskQueue.defaultMaxGlobalConcurrency;
  static const int maxPerHostConcurrency =
      BoundedHostTaskQueue.defaultMaxPerHostConcurrency;
  static const Duration perSourceTimeout = Duration(seconds: 10);

  int _requestGen = 0;
  OnlineRequestCancellationToken? _activeToken;

  /// Session-level memoized covers resolved lazily from detail pages for
  /// text-only search sources whose list page omits `coverUrl` while
  /// `detailRule.cover` is configured.
  final Map<String, String> _detailCoverCache = <String, String>{};
  static const int _maxDetailCoverHydrate = 16;

  @override
  OnlineDiscoverState build() {
    ref.onDispose(_invalidateRequests);
    return const OnlineDiscoverState();
  }

  List<OnlineResultPair> _applyCachedDetailCovers(
    List<OnlineResultPair> batch,
  ) {
    if (batch.isEmpty) return batch;
    return [
      for (final pair in batch)
        if ((pair.item.coverUrl == null || pair.item.coverUrl!.trim().isEmpty) &&
            (_detailCoverCache['${pair.source.uuid}::${pair.item.detailUrl}']
                    ?.isNotEmpty ??
                false))
          (
            source: pair.source,
            item: OnlineSearchResult(
              sourceUuid: pair.item.sourceUuid,
              sourceName: pair.item.sourceName,
              mediaType: pair.item.mediaType,
              title: pair.item.title,
              detailUrl: pair.item.detailUrl,
              author: pair.item.author,
              coverUrl:
                  _detailCoverCache['${pair.source.uuid}::${pair.item.detailUrl}'],
              summary: pair.item.summary,
              latestChapter: pair.item.latestChapter,
              category: pair.item.category,
            ),
          )
        else
          pair,
    ];
  }

  /// Lazily resolves missing covers in the background (max 3 concurrent) for
  /// aggregated works that lack a cover across all matched sources while at
  /// least one matched rule source configures `detailRule.cover`.
  void _scheduleMissingCoverHydration(int gen, String? proxy) {
    final candidates = <OnlineResultPair>[];
    for (final work in state.aggregatedResults) {
      if (work.displayCoverUrl != null &&
          work.displayCoverUrl!.trim().isNotEmpty) {
        continue;
      }
      for (final pair in work.alternatives) {
        if (pair.source.engineType == OnlineSourceEngineType.rule &&
            pair.source.detailRule.cover.isNotEmpty &&
            !_detailCoverCache.containsKey(
              '${pair.source.uuid}::${pair.item.detailUrl}',
            )) {
          candidates.add(pair);
          break;
        }
      }
      if (candidates.length >= _maxDetailCoverHydrate) break;
    }
    if (candidates.isEmpty) return;

    final svc = ref.read(onlineSourceServiceProvider);
    var nextIdx = 0;
    const concurrency = 3;

    Future<void> worker() async {
      while (true) {
        if (gen != _requestGen || !ref.mounted) return;
        final idx = nextIdx;
        if (idx >= candidates.length) return;
        nextIdx++;
        final pair = candidates[idx];
        final cacheKey = '${pair.source.uuid}::${pair.item.detailUrl}';
        if (_detailCoverCache.containsKey(cacheKey)) continue;
        // Reserve slot immediately so duplicate cards don't double-fetch.
        _detailCoverCache[cacheKey] = '';
        if (_detailCoverCache.length > 300) {
          _detailCoverCache.remove(_detailCoverCache.keys.first);
        }
        try {
          final detail = await svc
              .fetchDetailAndToc(
                source: pair.source,
                item: pair.item,
                httpProxy: proxy,
              )
              .timeout(const Duration(seconds: 8));
          final resolved = detail.coverUrl?.trim() ?? '';
          if (resolved.isEmpty) continue;
          _detailCoverCache[cacheKey] = resolved;
          if (gen != _requestGen || !ref.mounted) return;
          final updated = [
            for (final cur in state.results)
              if (cur.source.uuid == pair.source.uuid &&
                  cur.item.detailUrl == pair.item.detailUrl &&
                  (cur.item.coverUrl == null ||
                      cur.item.coverUrl!.trim().isEmpty))
                (
                  source: cur.source,
                  item: OnlineSearchResult(
                    sourceUuid: cur.item.sourceUuid,
                    sourceName: cur.item.sourceName,
                    mediaType: cur.item.mediaType,
                    title: cur.item.title,
                    detailUrl: cur.item.detailUrl,
                    author: cur.item.author ?? detail.author,
                    coverUrl: resolved,
                    summary: cur.item.summary ?? detail.summary,
                    latestChapter: cur.item.latestChapter,
                    category: cur.item.category ?? detail.category,
                  ),
                )
              else
                cur,
          ];
          state = state.copyWith(
            results: updated,
            aggregatedResults: OnlineWorkAggregator.aggregate(
              updated,
              query: state.isExploreMode ? '' : state.query,
            ),
          );
        } catch (_) {}
      }
    }

    final workerCount =
        candidates.length < concurrency ? candidates.length : concurrency;
    for (var i = 0; i < workerCount; i++) {
      unawaited(worker());
    }
  }

  void setSection(OnlineDiscoverSection section) {
    if (state.section == section) return;
    state = state.copyWith(section: section);
  }

  void setMediaType(MediaType? type) {
    if (state.selectedType == type) return;
    _resetListing(
      selectedType: type,
      selectedSourceUuid: null,
      query: state.query,
    );
  }

  void setSourceUuid(String? uuid) {
    final normalized = (uuid == null || uuid.isEmpty) ? null : uuid;
    if (state.selectedSourceUuid == normalized) return;
    _resetListing(
      selectedType: state.selectedType,
      selectedSourceUuid: normalized,
      query: state.query,
    );
  }

  void setQuery(String query) {
    if (state.query == query) return;
    if (state.query.trim() == query.trim()) {
      state = state.copyWith(query: query);
      return;
    }
    _resetListing(
      selectedType: state.selectedType,
      selectedSourceUuid: state.selectedSourceUuid,
      query: query,
    );
  }

  void clearQuery() => _resetListing(
        selectedType: state.selectedType,
        selectedSourceUuid: state.selectedSourceUuid,
        query: '',
      );

  /// Cancels any in-flight request and clears all search/explore results,
  /// errors, pagination, and explore categories back to the initial landing view.
  void clearResults({bool clearQueryText = true}) => _resetListing(
        selectedType: state.selectedType,
        selectedSourceUuid: state.selectedSourceUuid,
        query: clearQueryText ? '' : state.query,
      );

  void _resetListing({
    required MediaType? selectedType,
    required String? selectedSourceUuid,
    required String query,
  }) {
    _invalidateRequests();
    state = OnlineDiscoverState(
      section: state.section,
      selectedType: selectedType,
      selectedSourceUuid: selectedSourceUuid,
      query: query,
    );
  }

  void _invalidateRequests() {
    _requestGen++;
    _activeToken?.cancel();
    _activeToken = null;
  }

  void cancelInFlight() {
    _invalidateRequests();
    if (!state.searching) return;
    state = state.copyWith(searching: false);
  }

  List<OnlineRuleSource> matchingEnabledSources(List<OnlineRuleSource> all) {
    return all
        .where(
          (s) =>
              s.enabled &&
              (state.selectedType == null ||
                  s.mediaType == state.selectedType) &&
              (state.selectedSourceUuid == null ||
                  s.uuid == state.selectedSourceUuid),
        )
        .toList();
  }

  /// Runs bounded concurrent search (max 6 global / max 2 per host) across all
  /// matching enabled searchable sources, streaming each source's results into
  /// UI state as soon as it resolves.
  ///
  /// Stopping or starting a new query cancels the previous queue immediately so
  /// unstarted sources are never requested and stale responses/errors never
  /// overwrite newer state.
  ///
  /// Returns `false` when no matching searchable sources are enabled.
  Future<bool> runSearch(
    List<OnlineRuleSource> allSources, {
    int? pageOverride,
  }) async {
    final q = state.query.trim();
    if (q.isEmpty) {
      return runExplore(allSources, pageOverride: pageOverride);
    }

    final targets =
        matchingEnabledSources(allSources).where((s) => s.hasSearch).toList();
    final page = pageOverride ?? state.page;
    _activeToken?.cancel();
    final token = OnlineRequestCancellationToken();
    _activeToken = token;
    final gen = ++_requestGen;
    state = state.copyWith(
      section: OnlineDiscoverSection.discover,
      searching: targets.isNotEmpty,
      hasExecutedQuery: true,
      isExploreMode: false,
      page: page,
      results: const [],
      aggregatedResults: const [],
      errors: const [],
      totalSourcesInFlight: targets.length,
      completedSourcesInFlight: 0,
    );
    if (targets.isEmpty) return false;

    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    final svc = ref.read(onlineSourceServiceProvider);
    final repo = ref.read(onlineSourceRepositoryProvider);

    await BoundedHostTaskQueue.run<OnlineRuleSource>(
      items: targets,
      hostOf: (src) => BoundedHostTaskQueue.hostKeyForUrl(
        src.normalizedBaseUrl,
        fallbackKey: src.uuid,
      ),
      cancelToken: token,
      isCancelled: () => gen != _requestGen || !ref.mounted,
      maxGlobalConcurrency: maxGlobalConcurrency,
      maxPerHostConcurrency: maxPerHostConcurrency,
      task: (src) async {
        if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
        List<OnlineResultPair> batch = const [];
        String? errMsg;
        final timer = Stopwatch()..start();
        try {
          final list = await svc
              .search(
                source: src,
                query: q,
                page: page,
                httpProxy: proxy,
              )
              .timeout(perSourceTimeout);
          if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
          batch = _applyCachedDetailCovers([
            for (final item in list) (source: src, item: item),
          ]);
          if (src.lastError != null) {
            unawaited(repo.updateLastError(src.uuid, null));
          }
        } catch (e) {
          if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
          errMsg = '${src.name}: $e';
          unawaited(repo.updateLastError(src.uuid, '$e'));
        }

        if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
        ref
            .read(healthRecorderProvider)
            .record(
              src.uuid,
              HealthEvent.request,
              errMsg == null,
              timer.elapsedMilliseconds,
            );
        final nextResults = batch.isEmpty
            ? state.results
            : [...state.results, ...batch];
        state = state.copyWith(
          results: nextResults,
          aggregatedResults: batch.isEmpty
              ? state.aggregatedResults
              : OnlineWorkAggregator.aggregate(nextResults, query: q),
          errors: errMsg == null ? state.errors : [...state.errors, errMsg],
          completedSourcesInFlight: state.completedSourcesInFlight + 1,
        );
      },
    );

    if (gen != _requestGen || token.isCancelled || !ref.mounted) return true;
    state = state.copyWith(searching: false);
    _scheduleMissingCoverHydration(gen, proxy);
    return true;
  }

  /// Runs bounded concurrent explore (max 6 global / max 2 per host) across
  /// matching enabled sources, streaming results incrementally as each responds.
  Future<bool> runExplore(
    List<OnlineRuleSource> allSources, {
    int? pageOverride,
    int? exploreIndexOverride,
  }) async {
    final targets =
        matchingEnabledSources(allSources).where((s) => s.hasExplore).toList();
    List<OnlineExploreEntry> entries = const [];
    var exploreIdx = exploreIndexOverride ?? state.selectedExploreIndex;
    if (targets.length == 1) {
      entries = targets.first.exploreEntries;
      if (exploreIdx < 0 || exploreIdx >= entries.length) {
        exploreIdx = 0;
      }
    } else {
      exploreIdx = 0;
    }

    final page = pageOverride ?? state.page;
    _activeToken?.cancel();
    final token = OnlineRequestCancellationToken();
    _activeToken = token;
    final gen = ++_requestGen;
    state = state.copyWith(
      section: OnlineDiscoverSection.discover,
      searching: targets.isNotEmpty,
      hasExecutedQuery: true,
      isExploreMode: true,
      page: page,
      selectedExploreIndex: exploreIdx,
      exploreEntries: entries,
      results: const [],
      aggregatedResults: const [],
      errors: const [],
      totalSourcesInFlight: targets.length,
      completedSourcesInFlight: 0,
    );
    if (targets.isEmpty) return false;

    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    final svc = ref.read(onlineSourceServiceProvider);
    final repo = ref.read(onlineSourceRepositoryProvider);

    await BoundedHostTaskQueue.run<OnlineRuleSource>(
      items: targets,
      hostOf: (src) => BoundedHostTaskQueue.hostKeyForUrl(
        src.normalizedBaseUrl,
        fallbackKey: src.uuid,
      ),
      cancelToken: token,
      isCancelled: () => gen != _requestGen || !ref.mounted,
      maxGlobalConcurrency: maxGlobalConcurrency,
      maxPerHostConcurrency: maxPerHostConcurrency,
      task: (src) async {
        if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
        List<OnlineResultPair> batch = const [];
        String? errMsg;
        final timer = Stopwatch()..start();
        try {
          String? exploreUrl;
          final srcEntries = src.exploreEntries;
          if (targets.length == 1 &&
              exploreIdx >= 0 &&
              exploreIdx < srcEntries.length) {
            exploreUrl = srcEntries[exploreIdx].urlTemplate;
          }
          final list = await svc
              .explore(
                source: src,
                page: page,
                httpProxy: proxy,
                exploreUrl: exploreUrl,
              )
              .timeout(perSourceTimeout);
          if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
          batch = _applyCachedDetailCovers([
            for (final item in list) (source: src, item: item),
          ]);
          if (src.lastError != null) {
            unawaited(repo.updateLastError(src.uuid, null));
          }
        } catch (e) {
          if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
          errMsg = '${src.name}: $e';
          unawaited(repo.updateLastError(src.uuid, '$e'));
        }

        if (gen != _requestGen || token.isCancelled || !ref.mounted) return;
        ref
            .read(healthRecorderProvider)
            .record(
              src.uuid,
              HealthEvent.request,
              errMsg == null,
              timer.elapsedMilliseconds,
            );
        final nextResults = batch.isEmpty
            ? state.results
            : [...state.results, ...batch];
        state = state.copyWith(
          results: nextResults,
          aggregatedResults: batch.isEmpty
              ? state.aggregatedResults
              : OnlineWorkAggregator.aggregate(nextResults),
          errors: errMsg == null ? state.errors : [...state.errors, errMsg],
          completedSourcesInFlight: state.completedSourcesInFlight + 1,
        );
      },
    );

    if (gen != _requestGen || token.isCancelled || !ref.mounted) return true;
    state = state.copyWith(searching: false);
    _scheduleMissingCoverHydration(gen, proxy);
    return true;
  }

  Future<bool> changePage(List<OnlineRuleSource> allSources, int delta) async {
    if (delta > 0 && !state.canGoForward || delta < 0 && !state.canGoBack) {
      return false;
    }
    final next = (state.page + delta).clamp(1, OnlineDiscoverState.maxPage);
    if (next == state.page) return true;
    if (state.isExploreMode || state.query.trim().isEmpty) {
      return runExplore(allSources, pageOverride: next);
    }
    return runSearch(allSources, pageOverride: next);
  }

  Future<bool> selectExploreCategory(
    List<OnlineRuleSource> allSources,
    int index,
  ) async {
    if (index == state.selectedExploreIndex) return true;
    return runExplore(
      allSources,
      pageOverride: 1,
      exploreIndexOverride: index,
    );
  }
}

final onlineDiscoverProvider =
    NotifierProvider<OnlineDiscoverController, OnlineDiscoverState>(
  OnlineDiscoverController.new,
);
