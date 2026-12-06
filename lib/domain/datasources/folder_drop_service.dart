/// Event emitted when the user drops files and/or folders onto the application
/// window.
class DroppedPathsEvent {
  const DroppedPathsEvent({
    this.folders = const [],
    this.files = const [],
    this.unsupportedPaths = const [],
    bool? hadNonFolderPaths,
  }) : _explicitHadNonFolder = hadNonFolderPaths;

  final List<String> folders;
  final List<String> files;
  final List<String> unsupportedPaths;
  final bool? _explicitHadNonFolder;

  bool get hadNonFolderPaths =>
      _explicitHadNonFolder ?? (files.isNotEmpty || unsupportedPaths.isNotEmpty);

  bool get hasImportablePaths => folders.isNotEmpty || files.isNotEmpty;
}

/// Abstracts native OS folder/file drag-and-drop events so `dart:io` stays
/// strictly inside `lib/data/`.
abstract interface class FolderDropService {
  Stream<DroppedPathsEvent> get onDropped;
  Future<void> dispose();
}
