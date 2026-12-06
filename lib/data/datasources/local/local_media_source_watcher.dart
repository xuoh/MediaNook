import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/utils/path_exclusion.dart';
import '../../../domain/datasources/media_source_watcher.dart';

/// Local OS directory watcher backed by [Directory.watch] (`recursive: true`
/// on Windows ReadDirectoryChangesW) with per-source debouncing and automatic
/// offline-drive / network-mount reconnection.
///
/// When a cloud drive, SMB share, or removable disk disconnects (either firing
/// `onError`/`onDone` or silently disappearing without an OS notification), the
/// watcher moves that source to an offline set and polls asynchronously every
/// [healthCheckInterval]. As soon as the directory becomes reachable again,
/// directory watching re-attaches automatically and emits a
/// [MediaSourceChangeEvent] so the library triggers an incremental rescan.
class LocalMediaSourceWatcher implements MediaSourceWatcher {
  LocalMediaSourceWatcher({
    this.debounceDuration = const Duration(seconds: 3),
    this.healthCheckInterval = const Duration(seconds: 10),
    Stream<FileSystemEvent> Function(String rootPath)? watchDirectory,
    Future<bool> Function(String rootPath)? checkDirectoryExists,
    bool Function(String rootPath)? checkDirectoryExistsSync,
  })  : _watchDirectory = watchDirectory ?? _defaultWatchDirectory,
        _checkDirectoryExists =
            checkDirectoryExists ?? _defaultCheckDirectoryExists,
        _checkDirectoryExistsSync =
            checkDirectoryExistsSync ?? _defaultCheckDirectoryExistsSync;

  final Duration debounceDuration;
  final Duration healthCheckInterval;
  final Stream<FileSystemEvent> Function(String rootPath) _watchDirectory;
  final Future<bool> Function(String rootPath) _checkDirectoryExists;
  final bool Function(String rootPath) _checkDirectoryExistsSync;

  static Stream<FileSystemEvent> _defaultWatchDirectory(String rootPath) =>
      Directory(rootPath).watch(recursive: true);

  static Future<bool> _defaultCheckDirectoryExists(String rootPath) async {
    final dir = Directory(rootPath);
    if (!await dir.exists()) return false;
    try {
      // Probe 1 directory entry to detect stale/disconnected SMB or WebDAV
      // mountpoints where `exists()` may still momentarily return `true`.
      await dir.list(followLinks: false).take(1).drain<void>();
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _defaultCheckDirectoryExistsSync(String rootPath) =>
      Directory(rootPath).existsSync();

  final StreamController<MediaSourceChangeEvent> _controller =
      StreamController<MediaSourceChangeEvent>.broadcast();

  final Map<String, String> _desiredSources = {};
  final Map<String, ({String rootPath, StreamSubscription<FileSystemEvent> sub})>
      _active = {};
  final Set<String> _offlineSources = <String>{};
  final Map<String, List<String>> _excludedBySource = {};
  final Map<String, Set<String>> _includedLowerBySource = {};
  final Map<String, Timer> _debouncers = {};

  Timer? _healthCheckTimer;
  bool _checkingHealth = false;
  bool _disposed = false;

  @override
  Stream<MediaSourceChangeEvent> get changes => _controller.stream;

  /// Currently attached source UUIDs with active OS directory watchers.
  Set<String> get activeSourceUuids => Set.unmodifiable(_active.keys);

  /// Desired source UUIDs currently offline / awaiting drive reconnection.
  Set<String> get offlineSourceUuids => Set.unmodifiable(_offlineSources);

  bool _shouldIgnorePath(
    String rawPath,
    String rootPath,
    List<String> excludes,
    Set<String> includedLower,
  ) {
    final name = p.basename(rawPath).toLowerCase();
    if (name.isEmpty || name.startsWith('.')) return true;
    // Ignore transient temp/download files and sidecars written by our own scraper.
    if (name.endsWith('.tmp') ||
        name.endsWith('.crdownload') ||
        name.endsWith('.part') ||
        name == 'thumbs.db' ||
        name == 'desktop.ini') {
      return true;
    }
    if (includedLower.isNotEmpty) {
      final rel = tryRelativeSubdirPath(rootPath, rawPath);
      if (rel == null || !includedLower.contains(rel.toLowerCase())) {
        return true;
      }
      return false;
    }
    if (excludes.isNotEmpty) {
      final rel = tryRelativeSubdirPath(rootPath, rawPath);
      if (rel != null && isExcludedRelativePath(rel, excludes)) {
        return true;
      }
    }
    return false;
  }

  void _scheduleChangeEvent(String uuid, String rootPath) {
    if (_disposed || _controller.isClosed) return;
    _debouncers[uuid]?.cancel();
    _debouncers[uuid] = Timer(debounceDuration, () {
      _debouncers.remove(uuid);
      if (!_disposed && !_controller.isClosed) {
        _controller.add(
          MediaSourceChangeEvent(
            sourceUuid: uuid,
            rootPath: rootPath,
          ),
        );
      }
    });
  }

  void _markOffline(String uuid) {
    _debouncers.remove(uuid)?.cancel();
    final removed = _active.remove(uuid);
    if (removed != null) {
      unawaited(removed.sub.cancel());
    }
    if (!_disposed && _desiredSources.containsKey(uuid)) {
      _offlineSources.add(uuid);
    }
  }

  bool _tryAttach(
    String uuid,
    String rootPath, {
    bool skipExistsSyncCheck = false,
  }) {
    if (_disposed || _desiredSources[uuid] != rootPath) return false;
    if (_active.containsKey(uuid)) return true;

    if (!skipExistsSyncCheck && !_checkDirectoryExistsSync(rootPath)) {
      _offlineSources.add(uuid);
      return false;
    }
    try {
      final sub = _watchDirectory(rootPath).listen(
        (event) {
          final excludes = _excludedBySource[uuid] ?? const <String>[];
          final includes = _includedLowerBySource[uuid] ?? const <String>{};
          if (_disposed ||
              _shouldIgnorePath(event.path, rootPath, excludes, includes)) {
            return;
          }
          _scheduleChangeEvent(uuid, rootPath);
        },
        onError: (_) {
          // Detach broken watcher and keep source in offline recovery set so
          // the periodic health check re-attaches when the drive returns.
          _markOffline(uuid);
        },
        onDone: () {
          if (!_disposed && _desiredSources[uuid] == rootPath) {
            _markOffline(uuid);
          }
        },
        cancelOnError: false,
      );
      _active[uuid] = (rootPath: rootPath, sub: sub);
      _offlineSources.remove(uuid);
      return true;
    } catch (_) {
      // Unreachable network mount, unsupported filesystem, or transient lock:
      // retain in offline set so subsequent health checks retry automatically.
      _offlineSources.add(uuid);
      return false;
    }
  }

  void _syncHealthCheckTimer() {
    if (_disposed || _desiredSources.isEmpty) {
      _healthCheckTimer?.cancel();
      _healthCheckTimer = null;
      return;
    }
    _healthCheckTimer ??= Timer.periodic(healthCheckInterval, (_) {
      unawaited(checkHealthNow());
    });
  }

  /// Probes all configured sources asynchronously to detect silently
  /// disconnected drives and automatically re-attach watchers once offline
  /// folders come back online.
  Future<void> checkHealthNow() async {
    if (_disposed || _checkingHealth || _desiredSources.isEmpty) return;
    _checkingHealth = true;
    try {
      final snapshot = Map<String, String>.from(_desiredSources);
      for (final entry in snapshot.entries) {
        if (_disposed) break;
        final uuid = entry.key;
        final rootPath = entry.value;
        if (_desiredSources[uuid] != rootPath) continue;

        bool reachable;
        try {
          reachable = await _checkDirectoryExists(rootPath);
        } catch (_) {
          reachable = false;
        }
        if (_disposed || _desiredSources[uuid] != rootPath) continue;

        final isActive = _active.containsKey(uuid);
        if (isActive && !reachable) {
          // Drive or cloud mount silently disconnected without firing onError.
          _markOffline(uuid);
        } else if (!isActive && reachable) {
          final wasOffline = _offlineSources.contains(uuid);
          final attached = _tryAttach(
            uuid,
            rootPath,
            skipExistsSyncCheck: true,
          );
          if (attached && wasOffline) {
            // Trigger an incremental scan to catch changes made while offline.
            _scheduleChangeEvent(uuid, rootPath);
          }
        }
      }
    } finally {
      _checkingHealth = false;
    }
  }

  @override
  void syncWatchedSources(
    Map<String, String> sources, {
    Map<String, List<String>> excludedBySource = const {},
    Map<String, List<String>> includedFilesBySource = const {},
  }) {
    if (_disposed) return;

    _desiredSources
      ..clear()
      ..addAll(sources);
    _excludedBySource
      ..clear()
      ..addAll(excludedBySource);
    _includedLowerBySource
      ..clear()
      ..addEntries(
        includedFilesBySource.entries.map(
          (e) => MapEntry(
            e.key,
            e.value
                .map((f) => normalizeExcludePattern(f).toLowerCase())
                .where((f) => f.isNotEmpty)
                .toSet(),
          ),
        ),
      );

    // Drop offline markers for removed sources.
    _offlineSources.removeWhere((uuid) => !sources.containsKey(uuid));

    // Remove watchers for deleted or path-changed sources.
    final toRemove = <String>[];
    _active.forEach((uuid, entry) {
      final desired = sources[uuid];
      if (desired == null || !p.equals(desired, entry.rootPath)) {
        toRemove.add(uuid);
      }
    });
    for (final uuid in toRemove) {
      _debouncers.remove(uuid)?.cancel();
      final removed = _active.remove(uuid);
      if (removed != null) {
        unawaited(removed.sub.cancel());
      }
    }

    // Start watchers for newly added or updated sources (or queue offline ones).
    sources.forEach((uuid, rootPath) {
      if (_active.containsKey(uuid)) return;
      _tryAttach(uuid, rootPath);
    });

    _syncHealthCheckTimer();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _healthCheckTimer?.cancel();
    _healthCheckTimer = null;
    for (final t in _debouncers.values) {
      t.cancel();
    }
    _debouncers.clear();
    _desiredSources.clear();
    _offlineSources.clear();
    final subs = _active.values.map((e) => e.sub).toList();
    _active.clear();
    for (final sub in subs) {
      await sub.cancel();
    }
    await _controller.close();
  }
}
