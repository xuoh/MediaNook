import 'dart:async';

/// Cooperative cancellation token for queued online source requests.
///
/// Once cancelled, registered listeners run immediately and no further queued
/// tasks will be dispatched by [BoundedHostTaskQueue].
class OnlineRequestCancellationToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final cb in snapshot) {
      cb();
    }
  }
}

/// Bounded, host-aware, cancellation-safe async task queue.
///
/// Enforces both a global concurrency cap ([defaultMaxGlobalConcurrency] = 6)
/// and a per-host concurrency cap ([defaultMaxPerHostConcurrency] = 2) so
/// aggregated cross-source searches never flood the desktop network stack or a
/// single origin host, and stopping/changing a query immediately drops all
/// unstarted queued tasks.
class BoundedHostTaskQueue {
  const BoundedHostTaskQueue._();

  static const int defaultMaxGlobalConcurrency = 6;
  static const int defaultMaxPerHostConcurrency = 2;

  /// Extracts a normalized lowercase host key from [url], falling back to
  /// [fallbackKey] when [url] does not contain a valid host.
  static String hostKeyForUrl(String url, {required String fallbackKey}) {
    final host = Uri.tryParse(url.trim())?.host.trim().toLowerCase() ?? '';
    return host.isNotEmpty ? host : fallbackKey;
  }

  /// Runs [task] for each item in [items] respecting [maxGlobalConcurrency] and
  /// [maxPerHostConcurrency].
  ///
  /// When [cancelToken] is cancelled (or [isCancelled] returns `true`), all
  /// remaining unstarted items are discarded immediately without starting.
  static Future<void> run<T>({
    required List<T> items,
    required String Function(T item) hostOf,
    required Future<void> Function(T item) task,
    OnlineRequestCancellationToken? cancelToken,
    bool Function()? isCancelled,
    int maxGlobalConcurrency = defaultMaxGlobalConcurrency,
    int maxPerHostConcurrency = defaultMaxPerHostConcurrency,
  }) {
    if (items.isEmpty) return Future<void>.value();
    final globalCap = maxGlobalConcurrency < 1 ? 1 : maxGlobalConcurrency;
    final hostCap = maxPerHostConcurrency < 1 ? 1 : maxPerHostConcurrency;

    bool stopped() =>
        (cancelToken?.isCancelled ?? false) || (isCancelled?.call() ?? false);

    if (stopped()) return Future<void>.value();

    final pending = List<T>.from(items);
    final activeByHost = <String, int>{};
    var activeGlobal = 0;
    final done = Completer<void>();

    void finishIfDone() {
      if (done.isCompleted) return;
      if (stopped()) {
        pending.clear();
        done.complete();
        return;
      }
      if (pending.isEmpty && activeGlobal == 0) {
        done.complete();
      }
    }

    void pump() {
      if (done.isCompleted) return;
      if (stopped()) {
        pending.clear();
        done.complete();
        return;
      }

      while (activeGlobal < globalCap && pending.isNotEmpty) {
        if (stopped()) {
          pending.clear();
          if (!done.isCompleted) done.complete();
          return;
        }
        var pickIndex = -1;
        var pickHost = '';
        for (var i = 0; i < pending.length; i++) {
          final h = hostOf(pending[i]);
          if ((activeByHost[h] ?? 0) < hostCap) {
            pickIndex = i;
            pickHost = h;
            break;
          }
        }
        if (pickIndex < 0) break;

        final item = pending.removeAt(pickIndex);
        activeGlobal++;
        activeByHost[pickHost] = (activeByHost[pickHost] ?? 0) + 1;

        Future<void>.sync(() => task(item)).catchError((_) {}).whenComplete(() {
          activeGlobal--;
          final nextHostCount = (activeByHost[pickHost] ?? 1) - 1;
          if (nextHostCount <= 0) {
            activeByHost.remove(pickHost);
          } else {
            activeByHost[pickHost] = nextHostCount;
          }
          pump();
        });
      }

      finishIfDone();
    }

    cancelToken?.addListener(() {
      pending.clear();
      if (!done.isCompleted) {
        done.complete();
      }
    });

    pump();
    return done.future;
  }
}
