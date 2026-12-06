import 'media_enums.dart';

class MediaSource {
  static const String providerLocal = 'local';
  static const String providerLocalFiles = 'local_files';

  const MediaSource({
    required this.uuid,
    required this.name,
    required this.rootPath,
    required this.mediaType,
    this.providerType = providerLocal,
    this.lastScannedAt,
    this.lastScanError,
    this.excludedSubdirs = const [],
    this.excludedItems = const [],
    this.includedFiles = const [],
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String name;
  final String rootPath;
  final MediaType mediaType;
  final String providerType;
  final DateTime? lastScannedAt;
  final String? lastScanError;

  /// Normalized relative subdirectory paths or folder-name patterns excluded
  /// from indexing during library scans (e.g. `['花絮', 'Sample', 'Series/Extras']`).
  final List<String> excludedSubdirs;

  /// Normalized relative paths of individual works removed from index via
  /// right-click without excluding their containing subdirectory.
  final List<String> excludedItems;

  /// When [isSingleFileSource] is `true`, lists the specific file names inside
  /// [rootPath] tracked by this source instead of scanning the entire folder.
  final List<String> includedFiles;

  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  bool get isSingleFileSource => providerType == providerLocalFiles;

  MediaSource copyWith({
    String? name,
    String? rootPath,
    MediaType? mediaType,
    String? providerType,
    DateTime? lastScannedAt,
    String? lastScanError,
    List<String>? excludedSubdirs,
    List<String>? excludedItems,
    List<String>? includedFiles,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return MediaSource(
      uuid: uuid,
      name: name ?? this.name,
      rootPath: rootPath ?? this.rootPath,
      mediaType: mediaType ?? this.mediaType,
      providerType: providerType ?? this.providerType,
      lastScannedAt: lastScannedAt ?? this.lastScannedAt,
      lastScanError: lastScanError ?? this.lastScanError,
      excludedSubdirs: excludedSubdirs ?? this.excludedSubdirs,
      excludedItems: excludedItems ?? this.excludedItems,
      includedFiles: includedFiles ?? this.includedFiles,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}
