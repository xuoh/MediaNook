import 'dart:typed_data';

/// Abstract directory entry returned by [MediaFileSource].
class MediaFsEntry {
  const MediaFsEntry({
    required this.name,
    required this.relativePath,
    required this.isDirectory,
    required this.size,
    required this.modifiedAt,
  });

  final String name;

  /// Normalized `/` path relative to the source root.
  final String relativePath;
  final bool isDirectory;
  final int size;
  final DateTime modifiedAt;
}

class MediaFsStat {
  const MediaFsStat({
    required this.exists,
    required this.isDirectory,
    required this.size,
    required this.modifiedAt,
  });

  final bool exists;
  final bool isDirectory;
  final int size;
  final DateTime modifiedAt;
}

/// Abstract random-access byte reader. Local filesystem uses `RandomAccessFile`,
/// while future V2.0 WebDAV/HTTP sources can implement HTTP Range requests.
abstract interface class RandomAccessByteSource {
  int get length;

  /// Reads up to [length] bytes starting from [offset].
  Future<Uint8List> readRange(int offset, int length);

  Future<void> close();
}

/// Abstract file-system / remote-storage datasource isolating all `dart:io`
/// calls from domain, application, and presentation layers.
abstract interface class MediaFileSource {
  Future<bool> exists(String sourceRoot, String relativePath);

  Future<MediaFsStat> stat(String sourceRoot, String relativePath);

  Future<List<MediaFsEntry>> listDirectory(
    String sourceRoot,
    String relativePath, {
    bool recursive = false,
  });

  /// Reads the entire file into memory (use only for small/medium files like
  /// individual comic images or TXT books).
  Future<Uint8List> readAllBytes(String sourceRoot, String relativePath);

  /// Opens a random-access reader for large archives (ZIP/CBZ/EPUB) or PDFs.
  Future<RandomAccessByteSource> openRandomAccess(
    String sourceRoot,
    String relativePath,
  );

  /// Resolves a platform-native path string ONLY for OS-level interop
  /// (e.g., passing a file path to an external video player or Windows Shell API).
  String resolveNativePath(String sourceRoot, String relativePath);
}
