import 'dart:typed_data';

/// Abstract storage for generated cover & thumbnail images, keeping `dart:io`
/// out of UI and application layers.
abstract interface class CoverStorageService {
  Future<Uint8List?> readCoverBytes(String cacheKey);

  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes);

  Future<bool> hasCover(String cacheKey);

  Future<void> deleteCover(String cacheKey);

  Future<void> clearAllCovers();

  /// Returns total disk size (in bytes) currently occupied by cached covers.
  Future<int> getCoverCacheSizeBytes();

  /// Deletes cached cover files not present in [activeCacheKeys].
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  );

  /// Evicts oldest cached cover files until total disk usage is `<= maxBytes`.
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  );
}

/// Extracts thumbnails for video files (e.g., via Windows Shell IShellItemImageFactory).
abstract interface class VideoThumbnailExtractor {
  /// Returns PNG-encoded thumbnail bytes, or `null` if unavailable.
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  });
}

/// Launches videos in the system default player or a user-specified external executable,
/// and opens folders in the OS file explorer.
abstract interface class ExternalPlayerLauncher {
  Future<void> launchVideo(
    String nativeFilePath, {
    String? customPlayerExecutable,
  });

  Future<void> openFolderInExplorer(String nativePath);
}

/// Persisted desktop window dimensions & maximized state.
class SavedWindowBounds {
  const SavedWindowBounds({
    required this.width,
    required this.height,
    required this.isMaximized,
  });

  final double width;
  final double height;
  final bool isMaximized;
}

/// Abstracts storage directory inspection, custom data location migration,
/// and window geometry persistence.
abstract interface class StorageModeService {
  String get currentDataDirectoryPath;
  String get defaultDataDirectoryPath;
  String get databaseFilePath;
  String get coverCacheDirectoryPath;
  bool get isCustomDataDirectory;

  /// Migrates database & cover cache into [targetDirectoryPath] and persists
  /// the custom path pointer so the next launch uses it.
  Future<void> setCustomDataDirectory(String targetDirectoryPath);

  /// Resets the data storage pointer back to [defaultDataDirectoryPath] and
  /// migrates current data back.
  Future<void> resetToDefaultDataDirectory();

  Future<SavedWindowBounds?> loadWindowBounds({String? windowKey});

  Future<void> saveWindowBounds({
    required double width,
    required double height,
    required bool isMaximized,
    String? windowKey,
  });

  /// Exports a ZIP backup of the SQLite database (after WAL checkpoint) and
  /// window state to [destZipPath].
  Future<void> exportBackupZip(String destZipPath);

  /// Validates a ZIP backup at [srcZipPath] and stages it for atomic restore
  /// on next application launch.
  Future<void> stageRestoreBackupZip(String srcZipPath);
}

/// Abstracts local file writes for user-initiated exports (video screenshots,
/// Markdown/JSON reading notes) so presentation & application layers stay 100%
/// free of `dart:io`.
abstract interface class DesktopFileExportService {
  /// Default directory where video screenshots are stored when the user has not
  /// picked a custom directory.
  String get defaultScreenshotDirectory;

  /// Saves a PNG video frame screenshot and returns the saved native file path.
  Future<String> saveVideoScreenshot({
    required Uint8List pngBytes,
    required String suggestedBaseName,
    String? customDirectory,
  });

  /// Writes UTF-8 text content (e.g. Markdown or JSON reading notes) to
  /// [nativeFilePath], creating parent directories as needed.
  Future<void> writeUtf8File(String nativeFilePath, String content);

  /// Writes raw binary bytes (e.g. an exported shareable PNG report) to an
  /// exact user-chosen [nativeFilePath], creating parent directories as needed.
  Future<void> saveBinaryFile(String nativeFilePath, Uint8List bytes);
}
