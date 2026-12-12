import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/path_exclusion.dart';
import '../../data/repositories/source_relocation.dart';
import '../../domain/entities/video_grouping_change.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_source.dart';
import '../../domain/repositories/repositories.dart';
import '../providers/app_providers.dart';
import '../library/library_controller.dart';

final sourceRelocationProvider = Provider(
  (ref) => SourceRelocation(
    ref.watch(appDatabaseProvider),
    ref.watch(mediaFileSourceProvider),
  ),
);
final rootReachableProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  path,
) {
  ref.watch(scanControllerProvider.select((s) => s.isScanning));
  return ref.watch(sourceRelocationProvider).reachable(path);
});

final mediaSourcesProvider = StreamProvider<List<MediaSource>>((ref) {
  return ref.watch(mediaSourceRepositoryProvider).watchActiveSources();
});

class ScanUiState {
  const ScanUiState({
    this.isScanning = false,
    this.scanningSourceUuid,
    this.phase = ScanPhase.idle,
    this.currentSourceName = '',
    this.coverProcessed = 0,
    this.coverTotal = 0,
    this.lastResult,
    this.errorMessage,
  });

  final bool isScanning;
  final String? scanningSourceUuid;
  final ScanPhase phase;
  final String currentSourceName;
  final int coverProcessed;
  final int coverTotal;
  final ScanResult? lastResult;
  final String? errorMessage;

  double? get coverFraction =>
      coverTotal > 0 ? (coverProcessed / coverTotal).clamp(0.0, 1.0) : null;
}

class ScanController extends Notifier<ScanUiState> {
  @override
  ScanUiState build() {
    ref.onDispose(() {
      for (final request in _pending.values) {
        request.complete(null);
      }
      _pending.clear();
    });
    return const ScanUiState();
  }

  // Changes during a rescan should enqueue another pass for that source.
  final _pending = <String, Completer<ScanResult?>>{};

  void _startNextScan() {
    if (!ref.mounted || _pending.isEmpty || state.isScanning) return;
    final uuid = _pending.keys.first;
    final request = _pending.remove(uuid)!;
    request.complete(scanSource(uuid));
  }

  Future<void> _enforceCoverCacheLimitIfConfigured() async {
    final maxMb =
        ref.read(appSettingsProvider).asData?.value.coverCacheMaxSizeMb ?? 0;
    if (maxMb > 0) {
      await ref
          .read(coverStorageProvider)
          .enforceCacheSizeLimit(maxMb * 1024 * 1024);
    }
  }

  void _onProgress(ScanProgressUpdate p, {String? singleSourceUuid}) {
    state = ScanUiState(
      isScanning: true,
      scanningSourceUuid: singleSourceUuid ?? p.sourceUuid,
      phase: p.phase,
      currentSourceName: p.sourceName,
      coverProcessed: p.phase == ScanPhase.covers ? p.processed : 0,
      coverTotal: p.phase == ScanPhase.covers ? p.total : 0,
      lastResult: state.lastResult,
    );
  }

  Future<void> relocate(
    RootPreview plan, {
    required bool acceptDifferences,
  }) async {
    if (state.isScanning) throw StateError('scan active');
    state = ScanUiState(isScanning: true, scanningSourceUuid: plan.source.uuid);
    try {
      await ref
          .read(sourceRelocationProvider)
          .apply(plan, acceptDifferences: acceptDifferences);
      if (ref.mounted) {
        ref.invalidate(itemChaptersProvider);
        ref.invalidate(rootReachableProvider);
      }
    } finally {
      if (ref.mounted) {
        state = const ScanUiState();
        _startNextScan();
      }
    }
  }

  Future<ScanResult?> scanAll({MediaType? filterType}) async {
    if (state.isScanning) return null;
    state = const ScanUiState(isScanning: true, phase: ScanPhase.walking);
    try {
      final result = await ref
          .read(libraryScanServiceProvider)
          .scanAllSources(
            filterType: filterType,
            onProgress: (p) => _onProgress(p),
          );
      ref.invalidate(itemChaptersProvider);
      ref.invalidate(videoGroupingProvider);
      await _enforceCoverCacheLimitIfConfigured();
      ref.read(coverCacheVersionProvider.notifier).bump();
      state = ScanUiState(
        isScanning: false,
        phase: ScanPhase.idle,
        lastResult: result,
        errorMessage: result.rootError ??
            (result.sourceErrors.isNotEmpty
                ? result.sourceErrors.join('\n')
                : null),
      );
      return result;
    } catch (e) {
      state = ScanUiState(
        isScanning: false,
        phase: ScanPhase.idle,
        errorMessage: e.toString(),
      );
      return null;
    } finally {
      _startNextScan();
    }
  }

  Future<ScanResult?> scanSource(String sourceUuid, {VideoGroupingChange? edit}) async {
    if (state.isScanning) {
      if (edit != null) return null;
      return (_pending[sourceUuid] ??= Completer<ScanResult?>()).future;
    }
    state = ScanUiState(
      isScanning: true,
      scanningSourceUuid: sourceUuid,
      phase: ScanPhase.walking,
    );
    try {
      final scanner = edit == null ? ref.read(libraryScanServiceProvider)
          : ref.read(videoScanProvider(edit));
      final result = await scanner.scanSource(
            sourceUuid,
            onProgress: (p) => _onProgress(p, singleSourceUuid: sourceUuid),
          );
      ref.invalidate(itemChaptersProvider);
      ref.invalidate(videoGroupingProvider);
      await _enforceCoverCacheLimitIfConfigured();
      ref.read(coverCacheVersionProvider.notifier).bump();
      state = ScanUiState(
        isScanning: false,
        phase: ScanPhase.idle,
        lastResult: result,
        errorMessage: result.rootError,
      );
      return result;
    } catch (e) {
      state = ScanUiState(
        isScanning: false,
        phase: ScanPhase.idle,
        errorMessage: e.toString(),
      );
      return null;
    } finally {
      _startNextScan();
    }
  }

  Future<MediaSource> addAndScanSource({
    required String name,
    required String rootPath,
    required MediaType mediaType,
    List<String> excludedSubdirs = const [],
  }) async {
    final source = await ref.read(mediaSourceRepositoryProvider).addSource(
          name: name,
          rootPath: rootPath,
          mediaType: mediaType,
          excludedSubdirs: excludedSubdirs,
        );
    // Immediately run initial scan asynchronously
    scanSource(source.uuid).ignore();
    return source;
  }

  Future<void> updateSourceConfig({
    required String uuid,
    String? name,
    List<String>? excludedSubdirs,
    List<String>? excludedItems,
    List<String>? includedFiles,
    bool triggerRescan = true,
  }) async {
    await ref.read(mediaSourceRepositoryProvider).updateSourceConfig(
          uuid: uuid,
          name: name,
          excludedSubdirs: excludedSubdirs,
          excludedItems: excludedItems,
          includedFiles: includedFiles,
        );
    if (triggerRescan && !state.isScanning) {
      scanSource(uuid).ignore();
    }
  }

  /// Imports one or more standalone local media files:
  /// - If a file already lives inside an active folder source of the target
  ///   [MediaType], clears any prior per-item exclusion for that path and
  ///   rescans that source instead of creating a duplicate source.
  /// - Otherwise groups files by `(parentDir, mediaType)` into a single-file
  ///   [MediaSource] (`providerType == 'local_files'`, appending to an existing
  ///   single-file source for the same folder & media type when present).
  Future<({int importedCount, int skippedCount, List<String> touchedSourceUuids})>
      importSingleFiles({
    required List<String> filePaths,
    MediaType? mediaTypeOverride,
    MediaType pdfFallbackType = MediaType.book,
    bool triggerScan = true,
  }) async {
    final repo = ref.read(mediaSourceRepositoryProvider);
    final activeSources = List<MediaSource>.of(await repo.getActiveSources());

    final seenPaths = <String>{};
    final touchedUuids = <String>[];
    var imported = 0;
    var skipped = 0;

    void markTouched(String uuid) {
      if (!touchedUuids.contains(uuid)) touchedUuids.add(uuid);
    }

    for (final raw in filePaths) {
      final normPath = p.normalize(raw.trim());
      if (normPath.isEmpty || !seenPaths.add(normPath.toLowerCase())) continue;

      final ext = p.extension(normPath);
      MediaType? targetType;
      if (mediaTypeOverride != null &&
          isExtensionValidForMediaType(ext, mediaTypeOverride)) {
        targetType = mediaTypeOverride;
      } else {
        targetType = inferMediaTypeForExtension(
          ext,
          pdfPreferredType: pdfFallbackType,
        );
      }
      if (targetType == null) {
        skipped++;
        continue;
      }

      // 1. Check if already covered by an active folder source of the same type.
      MediaSource? coveringFolder;
      String? relInsideFolder;
      for (final s in activeSources) {
        if (s.isSingleFileSource || s.mediaType != targetType) continue;
        final rel = tryRelativeSubdirPath(s.rootPath, normPath);
        if (rel != null) {
          coveringFolder = s;
          relInsideFolder = rel;
          break;
        }
      }

      if (coveringFolder != null && relInsideFolder != null) {
        if (isExactExcludedItemPath(
          relInsideFolder,
          coveringFolder.excludedItems,
        )) {
          final normRelLower =
              normalizeExcludePattern(relInsideFolder).toLowerCase();
          final updatedExcluded = coveringFolder.excludedItems
              .where((e) => normalizeExcludePattern(e).toLowerCase() != normRelLower)
              .toList();
          await repo.updateSourceConfig(
            uuid: coveringFolder.uuid,
            excludedItems: updatedExcluded,
          );
          final idx = activeSources.indexWhere((s) => s.uuid == coveringFolder!.uuid);
          if (idx >= 0) {
            activeSources[idx] =
                coveringFolder.copyWith(excludedItems: updatedExcluded);
          }
        }
        markTouched(coveringFolder.uuid);
        imported++;
        continue;
      }

      // 2. Group into an existing or brand-new single-file source for (parentDir, targetType).
      final parentDir = p.normalize(p.dirname(normPath));
      final fileName = p.basename(normPath);
      final existingIdx = activeSources.indexWhere(
        (s) =>
            s.isSingleFileSource &&
            s.mediaType == targetType &&
            p.equals(p.normalize(s.rootPath), parentDir),
      );

      if (existingIdx >= 0) {
        final existing = activeSources[existingIdx];
        final nextFiles = normalizeExcludePatterns([
          ...existing.includedFiles,
          fileName,
        ]);
        final nextExcluded = existing.excludedItems
            .where((e) => e.toLowerCase() != fileName.toLowerCase())
            .toList();
        await repo.updateSourceConfig(
          uuid: existing.uuid,
          includedFiles: nextFiles,
          excludedItems: nextExcluded,
        );
        activeSources[existingIdx] = existing.copyWith(
          includedFiles: nextFiles,
          excludedItems: nextExcluded,
        );
        markTouched(existing.uuid);
      } else {
        final displayName = p.basenameWithoutExtension(fileName).trim().isNotEmpty
            ? p.basenameWithoutExtension(fileName).trim()
            : fileName;
        final created = await repo.addSource(
          name: displayName,
          rootPath: parentDir,
          mediaType: targetType,
          providerType: MediaSource.providerLocalFiles,
          includedFiles: [fileName],
        );
        activeSources.add(created);
        markTouched(created.uuid);
      }
      imported++;
    }

    if (triggerScan && touchedUuids.isNotEmpty) {
      for (final uuid in touchedUuids) {
        await scanSource(uuid);
      }
    }

    return (
      importedCount: imported,
      skippedCount: skipped,
      touchedSourceUuids: touchedUuids,
    );
  }

  Future<void> removeSource(String sourceUuid) async {
    _pending.remove(sourceUuid)?.complete(null);
    await ref.read(mediaSourceRepositoryProvider).softDeleteSource(sourceUuid);
  }
}

final scanControllerProvider = NotifierProvider<ScanController, ScanUiState>(
  ScanController.new,
);

/// Watches active media sources on disk and automatically triggers debounced
/// incremental scans when files are added, renamed, or removed.
final sourceAutoWatchLifecycleProvider = Provider<void>((ref) {
  final watcher = ref.watch(mediaSourceWatcherProvider);
  final sources =
      ref.watch(mediaSourcesProvider).asData?.value ?? const <MediaSource>[];

  watcher.syncWatchedSources(
    {for (final s in sources) s.uuid: s.rootPath},
    excludedBySource: {
      for (final s in sources)
        s.uuid: [...s.excludedSubdirs, ...s.excludedItems],
    },
    includedFilesBySource: {
      for (final s in sources)
        if (s.isSingleFileSource) s.uuid: s.includedFiles,
    },
  );

  final sub = watcher.changes.listen((event) {
    unawaited(
      ref.read(scanControllerProvider.notifier).scanSource(event.sourceUuid),
    );
  });
  ref.onDispose(sub.cancel);
});
