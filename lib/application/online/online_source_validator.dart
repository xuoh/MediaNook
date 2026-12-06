import 'dart:async';
import 'dart:math' as math;

import '../../domain/datasources/online_source_service.dart';
import '../../domain/entities/online_source_entities.dart';

/// Live health status for a single online rule source during batch validation.
enum OnlineSourceCheckStatus {
  idle,
  checking,
  valid,
  invalid,
}

/// Categorized failure reason returned by [OnlineSourceValidator] so the UI can
/// localize common cases cleanly while preserving raw HTTP/rule diagnostics.
enum OnlineSourceCheckFailureKind {
  unconfiguredRule,
  incompatibleNativeApi,
  jsSandboxDisabled,
  timeout,
  noResults,
  networkOrRuleError,
}

/// Immutable validation snapshot for one [OnlineRuleSource].
class OnlineSourceCheckResult {
  const OnlineSourceCheckResult({
    required this.sourceUuid,
    required this.status,
    this.latencyMs,
    this.hitCount = 0,
    this.probeMode,
    this.failureKind,
    this.errorDetail,
  });

  final String sourceUuid;
  final OnlineSourceCheckStatus status;
  final int? latencyMs;
  final int hitCount;

  /// `'explore'` or `'search'` when a live probe succeeded.
  final String? probeMode;
  final OnlineSourceCheckFailureKind? failureKind;
  final String? errorDetail;

  bool get isChecking => status == OnlineSourceCheckStatus.checking;
  bool get isValid => status == OnlineSourceCheckStatus.valid;
  bool get isInvalid => status == OnlineSourceCheckStatus.invalid;
}

/// Concurrent, cancelable batch health checker for user-configured
/// [OnlineRuleSource] rules across Books, Comics, Videos, and Audio.
///
/// Strategy designed to minimize false positives across Chinese & English
/// sources while failing fast on dead hosts:
/// 1. Static rule sanity checks (baseUrl, search/explore presence, Android-only
///    native APIs, QuickJS sandbox setting).
/// 2. Prefer language-neutral `exploreUrl` probe first when configured.
/// 3. For search-only sources (or when explore returns empty), probe bilingual
///    common keywords (`['我的', '世界', 'the']` by default), stopping on the
///    first non-empty hit and failing immediately on HTTP/network/timeout errors.
class OnlineSourceValidator {
  const OnlineSourceValidator({
    required this.service,
    this.enableJsSandbox = true,
    this.httpProxy,
    this.perSourceTimeout = const Duration(seconds: 12),
    this.defaultProbeKeywords = const <String>['我的', '世界', 'the'],
  });

  final OnlineSourceService service;
  final bool enableJsSandbox;
  final String? httpProxy;
  final Duration perSourceTimeout;
  final List<String> defaultProbeKeywords;

  /// Checks a single [source] and returns its [OnlineSourceCheckResult].
  Future<OnlineSourceCheckResult> checkSource(
    OnlineRuleSource source, {
    List<String>? probeKeywords,
    bool Function()? isCancelled,
  }) async {
    // 1. Static rule checks (zero network calls).
    if (source.engineType == OnlineSourceEngineType.lxMusic) {
      if (source.scriptCode.trim().isEmpty) {
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.invalid,
          failureKind: OnlineSourceCheckFailureKind.unconfiguredRule,
        );
      }
      if (!enableJsSandbox) {
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.invalid,
          failureKind: OnlineSourceCheckFailureKind.jsSandboxDisabled,
          errorDetail: 'lx_music.js',
        );
      }
      final swLx = Stopwatch()..start();
      try {
        final info = await service
            .inspectLxMusicSource(source: source, httpProxy: httpProxy)
            .timeout(perSourceTimeout);
        swLx.stop();
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.valid,
          latencyMs: swLx.elapsedMilliseconds,
          hitCount: info.sources.length,
          probeMode: 'lx_init',
        );
      } on TimeoutException {
        swLx.stop();
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.invalid,
          latencyMs: swLx.elapsedMilliseconds,
          failureKind: OnlineSourceCheckFailureKind.timeout,
        );
      } catch (e) {
        swLx.stop();
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.invalid,
          latencyMs: swLx.elapsedMilliseconds,
          failureKind: OnlineSourceCheckFailureKind.networkOrRuleError,
          errorDetail: _cleanError(e),
        );
      }
    }

    if (source.normalizedBaseUrl.isEmpty ||
        (!source.hasSearch && !source.hasExplore)) {
      return OnlineSourceCheckResult(
        sourceUuid: source.uuid,
        status: OnlineSourceCheckStatus.invalid,
        failureKind: OnlineSourceCheckFailureKind.unconfiguredRule,
      );
    }

    if (source.usesIncompatibleNativeApi) {
      return OnlineSourceCheckResult(
        sourceUuid: source.uuid,
        status: OnlineSourceCheckStatus.invalid,
        failureKind: OnlineSourceCheckFailureKind.incompatibleNativeApi,
        errorDetail: source.unsupportedScriptFields.take(3).join(', '),
      );
    }

    if (!enableJsSandbox && source.usesUnsupportedScript) {
      return OnlineSourceCheckResult(
        sourceUuid: source.uuid,
        status: OnlineSourceCheckStatus.invalid,
        failureKind: OnlineSourceCheckFailureKind.jsSandboxDisabled,
        errorDetail: source.unsupportedScriptFields.take(3).join(', '),
      );
    }

    final sw = Stopwatch()..start();
    final customKeywords = probeKeywords
        ?.map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList(growable: false);
    final hasCustomKeywords =
        customKeywords != null && customKeywords.isNotEmpty;

    String? exploreError;

    // 2. Language-neutral explore probe first when available (and either no
    // custom keyword list was forced or the source is browse-only).
    if (source.hasExplore && (!hasCustomKeywords || !source.hasSearch)) {
      if (isCancelled?.call() == true) {
        sw.stop();
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.idle,
        );
      }
      try {
        final items = await service
            .explore(
              source: source,
              page: 1,
              httpProxy: httpProxy,
            )
            .timeout(perSourceTimeout);
        if (items.isNotEmpty) {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.valid,
            latencyMs: sw.elapsedMilliseconds,
            hitCount: items.length,
            probeMode: 'explore',
          );
        }
        if (!source.hasSearch) {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.invalid,
            latencyMs: sw.elapsedMilliseconds,
            failureKind: OnlineSourceCheckFailureKind.noResults,
          );
        }
      } on TimeoutException {
        sw.stop();
        return OnlineSourceCheckResult(
          sourceUuid: source.uuid,
          status: OnlineSourceCheckStatus.invalid,
          latencyMs: sw.elapsedMilliseconds,
          failureKind: OnlineSourceCheckFailureKind.timeout,
        );
      } catch (e) {
        final msg = _cleanError(e);
        if (!source.hasSearch || _isFatalHostError(msg)) {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.invalid,
            latencyMs: sw.elapsedMilliseconds,
            failureKind: OnlineSourceCheckFailureKind.networkOrRuleError,
            errorDetail: msg,
          );
        }
        exploreError = msg;
      }
    }

    // 3. Search probe with bilingual fallback keywords.
    if (source.hasSearch) {
      final keywords = hasCustomKeywords
          ? customKeywords
          : (defaultProbeKeywords.isNotEmpty
              ? defaultProbeKeywords
              : const <String>['我的', 'the']);
      for (final kw in keywords) {
        if (isCancelled?.call() == true) {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.idle,
          );
        }
        try {
          final items = await service
              .search(
                source: source,
                query: kw,
                page: 1,
                httpProxy: httpProxy,
              )
              .timeout(perSourceTimeout);
          if (items.isNotEmpty) {
            sw.stop();
            return OnlineSourceCheckResult(
              sourceUuid: source.uuid,
              status: OnlineSourceCheckStatus.valid,
              latencyMs: sw.elapsedMilliseconds,
              hitCount: items.length,
              probeMode: 'search',
            );
          }
        } on TimeoutException {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.invalid,
            latencyMs: sw.elapsedMilliseconds,
            failureKind: OnlineSourceCheckFailureKind.timeout,
          );
        } catch (e) {
          sw.stop();
          return OnlineSourceCheckResult(
            sourceUuid: source.uuid,
            status: OnlineSourceCheckStatus.invalid,
            latencyMs: sw.elapsedMilliseconds,
            failureKind: OnlineSourceCheckFailureKind.networkOrRuleError,
            errorDetail: _cleanError(e),
          );
        }
      }
    }

    sw.stop();
    if (exploreError != null) {
      return OnlineSourceCheckResult(
        sourceUuid: source.uuid,
        status: OnlineSourceCheckStatus.invalid,
        latencyMs: sw.elapsedMilliseconds,
        failureKind: OnlineSourceCheckFailureKind.networkOrRuleError,
        errorDetail: exploreError,
      );
    }
    return OnlineSourceCheckResult(
      sourceUuid: source.uuid,
      status: OnlineSourceCheckStatus.invalid,
      latencyMs: sw.elapsedMilliseconds,
      failureKind: OnlineSourceCheckFailureKind.noResults,
    );
  }

  /// Validates [sources] concurrently with at most [maxConcurrency] probes in
  /// flight, streaming per-source start and completion callbacks.
  Future<List<OnlineSourceCheckResult>> checkBatch(
    List<OnlineRuleSource> sources, {
    int maxConcurrency = 4,
    List<String>? probeKeywords,
    bool Function()? isCancelled,
    void Function(String sourceUuid)? onSourceStarted,
    void Function(OnlineSourceCheckResult result)? onSourceCompleted,
  }) async {
    if (sources.isEmpty) return const <OnlineSourceCheckResult>[];
    final workerCount = math.min(math.max(1, maxConcurrency), sources.length);
    final results = <OnlineSourceCheckResult>[];
    var nextIndex = 0;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() == true) return;
        final idx = nextIndex;
        if (idx >= sources.length) return;
        nextIndex++;

        final src = sources[idx];
        onSourceStarted?.call(src.uuid);
        final res = await checkSource(
          src,
          probeKeywords: probeKeywords,
          isCancelled: isCancelled,
        );
        if (isCancelled?.call() == true ||
            res.status == OnlineSourceCheckStatus.idle) {
          return;
        }
        results.add(res);
        onSourceCompleted?.call(res);
      }
    }

    await Future.wait([
      for (var i = 0; i < workerCount; i++) worker(),
    ]);
    return results;
  }

  static bool _isFatalHostError(String msg) {
    final low = msg.toLowerCase();
    return low.contains('socketexception') ||
        low.contains('failed host lookup') ||
        low.contains('connection refused') ||
        low.contains('connection timed out') ||
        low.contains('handshakeexception') ||
        low.contains('certificate_verify_failed') ||
        low.contains('network is unreachable');
  }

  static String _cleanError(Object error) {
    var msg = '$error'.trim();
    for (final prefix in const <String>[
      'Bad state: ',
      'Exception: ',
      'FormatException: ',
    ]) {
      if (msg.startsWith(prefix)) {
        msg = msg.substring(prefix.length).trim();
      }
    }
    msg = msg.replaceAll(RegExp(r'\s+'), ' ');
    if (msg.length > 160) {
      msg = '${msg.substring(0, 157)}…';
    }
    return msg;
  }
}
