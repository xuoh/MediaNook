import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_enums.dart';
import '../providers/app_providers.dart';
import 'annual_report_provider.dart';

typedef ActivityClock = DateTime Function();

/// Unified, focus-aware and idle-aware media consumption duration tracker.
///
/// Enforces two distinct rules across BOTH local and online media:
/// 1. **Reading (Books, PDFs, Comics)**: counts ONLY while the desktop window
///    is focused in the foreground AND the user has interacted (pointer move,
///    wheel scroll, click, or keyboard press) within [idleTimeout] (default 5
///    minutes). Minimizing, switching to another app, or leaving the reader
///    untouched for 5+ minutes pauses counting immediately.
/// 2. **Playback (Videos, Audio, and Book Read-Aloud TTS)**: counts continuously
///    whenever media is actively playing, regardless of window focus, PiP,
///    system tray minimization, or user keyboard/mouse inactivity.
class MediaActivityTracker {
  MediaActivityTracker({
    required this.onRecordSeconds,
    this.onFlushed,
    ActivityClock? clock,
    this.idleTimeout = const Duration(minutes: 5),
    this.flushThresholdSeconds = 30,
    this.autoStartTicker = true,
  }) : _clock = clock ?? DateTime.now {
    _lastInteractionAt = _clock();
  }

  final Future<void> Function(
    String dateKey,
    MediaType mediaType,
    int durationSec,
  ) onRecordSeconds;
  final void Function()? onFlushed;
  final ActivityClock _clock;
  final Duration idleTimeout;
  final int flushThresholdSeconds;
  final bool autoStartTicker;

  Timer? _ticker;
  int _nextToken = 1;
  bool _disposed = false;
  bool _windowFocused = true;
  late DateTime _lastInteractionAt;
  Future<void> _flushTail = Future<void>.value();

  void _syncTickerState() {
    if (_disposed || !autoStartTicker) return;
    final hasAny = _readingSessions.isNotEmpty || _playbackSessions.isNotEmpty;
    if (hasAny && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    } else if (!hasAny && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  /// Active foreground reading sessions (Book / PDF / Comic).
  final Map<int, MediaType> _readingSessions = <int, MediaType>{};

  /// Active continuous playback sessions (Video / Audio / Book TTS).
  final Map<int, MediaType> _playbackSessions = <int, MediaType>{};

  /// Pending unflushed seconds bucketed by `(dateKey, mediaType)`.
  final Map<({String dateKey, MediaType type}), int> _pendingSeconds =
      <({String dateKey, MediaType type}), int>{};

  bool get isWindowFocused => _windowFocused;
  DateTime get lastInteractionAt => _lastInteractionAt;
  bool get isIdle => _clock().difference(_lastInteractionAt) >= idleTimeout;
  bool get hasActiveReadingSession => _readingSessions.isNotEmpty;
  bool get hasActivePlaybackSession => _playbackSessions.isNotEmpty;

  int pendingSecondsFor(MediaType type) {
    var sum = 0;
    _pendingSeconds.forEach((k, v) {
      if (k.type == type) sum += v;
    });
    return sum;
  }

  /// Registers a foreground reading session (book, PDF, or comic) and returns a
  /// cancellation token to pass to [endSession] on tab switch or dispose.
  int startReadingSession(MediaType mediaType) {
    if (_disposed) return 0;
    final token = _nextToken++;
    _readingSessions[token] = mediaType;
    _lastInteractionAt = _clock();
    _syncTickerState();
    return token;
  }

  /// Registers an active playback session (video, audio, or book TTS). Counts
  /// even when the window is unfocused, minimized to tray, or idle.
  int startPlaybackSession(MediaType mediaType) {
    if (_disposed) return 0;
    final token = _nextToken++;
    _playbackSessions[token] = mediaType;
    _syncTickerState();
    return token;
  }

  /// Ends a reading or playback session and immediately flushes any buffered
  /// seconds so short sessions are never lost on close or pause.
  void endSession(int token) {
    if (token <= 0) return;
    final removedReading = _readingSessions.remove(token);
    final removedPlayback = _playbackSessions.remove(token);
    _syncTickerState();
    if (removedReading != null || removedPlayback != null) {
      unawaited(flush());
    }
  }

  /// Updates whether the MediaNook desktop window is currently focused in the
  /// OS foreground. Losing focus immediately flushes buffered reading time.
  void setWindowFocused(bool focused) {
    if (_windowFocused == focused) return;
    _windowFocused = focused;
    if (focused) {
      _lastInteractionAt = _clock();
    } else {
      unawaited(flush());
    }
  }

  /// Records a pointer, scroll, or keyboard interaction to keep the 5-minute
  /// reading idle guard awake. Throttled to once per second for zero overhead.
  void markUserInteraction() {
    if (_disposed) return;
    final now = _clock();
    if (now.difference(_lastInteractionAt).inMilliseconds >= 1000) {
      _lastInteractionAt = now;
    }
  }

  /// Advances the tracker by [seconds] (default 1s per wall-clock tick).
  /// Exposed publicly so unit tests can verify focus, idle, and playback rules
  /// deterministically without sleeping.
  void tick({int seconds = 1}) {
    if (_disposed || seconds <= 0) return;
    final now = _clock();
    final dateKey = formatActivityDateKey(now);

    final activeTypes = <MediaType>{};

    // 1. Playback sessions (Video / Audio / Book TTS) always count, foreground or background.
    activeTypes.addAll(_playbackSessions.values);

    // 2. Reading sessions (Book / PDF / Comic) count ONLY when focused & not idle.
    final canCountReading =
        _windowFocused && now.difference(_lastInteractionAt) < idleTimeout;
    if (canCountReading) {
      activeTypes.addAll(_readingSessions.values);
    }

    if (activeTypes.isEmpty) return;

    var shouldFlush = false;
    for (final type in activeTypes) {
      final key = (dateKey: dateKey, type: type);
      final next = (_pendingSeconds[key] ?? 0) + seconds;
      _pendingSeconds[key] = next;
      if (next >= flushThresholdSeconds) {
        shouldFlush = true;
      }
    }

    if (shouldFlush) {
      unawaited(flush());
    }
  }

  /// Persists all buffered active seconds into `ReadingActivityLogs`.
  /// Chains onto any in-flight flush so callers awaiting [flush] observe all
  /// previously queued writes completed in order.
  Future<void> flush() {
    final batch = _pendingSeconds.isEmpty
        ? null
        : Map<({String dateKey, MediaType type}), int>.from(_pendingSeconds);
    if (batch != null) {
      _pendingSeconds.clear();
    }
    final next = _flushTail.catchError((_) {}).then((_) async {
      if (batch == null || batch.isEmpty) return;
      var wroteAny = false;
      for (final entry in batch.entries) {
        if (entry.value <= 0) continue;
        try {
          await onRecordSeconds(entry.key.dateKey, entry.key.type, entry.value);
          wroteAny = true;
        } catch (_) {
          // Restore failed bucket if still alive so data is not silently lost.
          if (!_disposed) {
            _pendingSeconds[entry.key] =
                (_pendingSeconds[entry.key] ?? 0) + entry.value;
          }
        }
      }
      if (wroteAny && !_disposed) {
        onFlushed?.call();
      }
    });
    _flushTail = next;
    return next;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    unawaited(flush());
    _readingSessions.clear();
    _playbackSessions.clear();
  }
}

/// Global singleton tracker recording accurate foreground/idle-guarded reading
/// time and continuous foreground/background playback time across local & online
/// media into `ReadingActivityLogs`.
final mediaActivityTrackerProvider = Provider<MediaActivityTracker>((ref) {
  var isWidgetTest = false;
  try {
    isWidgetTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {}
  final tracker = MediaActivityTracker(
    onRecordSeconds: (dateKey, mediaType, durationSec) async {
      if (!ref.mounted) return;
      try {
        await ref.read(libraryOrganizationRepositoryProvider).recordActivity(
              dateKey: dateKey,
              mediaType: mediaType,
              durationSec: durationSec,
            );
      } catch (_) {}
    },
    onFlushed: () {
      if (ref.mounted) {
        ref.invalidate(annualReportProvider);
      }
    },
    autoStartTicker: !isWidgetTest,
  );
  ref.onDispose(tracker.dispose);
  return tracker;
});
