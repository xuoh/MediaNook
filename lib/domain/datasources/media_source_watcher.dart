/// Event emitted when a watched media source directory has settled after
/// filesystem additions, deletions, or renames.
class MediaSourceChangeEvent {
  const MediaSourceChangeEvent({
    required this.sourceUuid,
    required this.rootPath,
  });

  final String sourceUuid;
  final String rootPath;
}

/// Abstracts OS filesystem directory watching so `dart:io` stays strictly
/// inside `lib/data/`.
abstract interface class MediaSourceWatcher {
  /// Synchronizes active OS watchers to match [sources] (`uuid -> rootPath`),
  /// skipping filesystem events inside [excludedBySource] rules.
  /// Passing an empty map stops all active watchers.
  void syncWatchedSources(
    Map<String, String> sources, {
    Map<String, List<String>> excludedBySource = const {},
    Map<String, List<String>> includedFilesBySource = const {},
  });

  /// Stream of debounced source-change signals ready to trigger incremental scan.
  Stream<MediaSourceChangeEvent> get changes;

  /// Releases all OS watchers and timers.
  Future<void> dispose();
}
