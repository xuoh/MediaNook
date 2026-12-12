import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/constants/media_constants.dart';
import '../../core/utils/episode_number_parser.dart';
import '../../core/utils/natural_sort.dart';
import '../../core/utils/path_exclusion.dart';
import '../../core/utils/video_title_cleaner.dart';
import '../../domain/datasources/media_file_source.dart';
import '../../domain/datasources/platform_services.dart';
import '../../domain/entities/audio_player_entities.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/video_grouping_change.dart';
import '../../domain/entities/media_source.dart';
import '../../domain/repositories/repositories.dart';
import '../database/app_database.dart';
import '../datasources/local/local_media_file_source.dart';
import '../parsers/audio_tag_parser.dart';
import '../parsers/comic_content_provider.dart';
import '../parsers/comic_info_parser.dart';
import '../parsers/epub_parser.dart';
import '../parsers/external_archive_reader.dart';
import '../parsers/mobi_parser.dart';
import '../parsers/nfo_parser.dart';
import '../parsers/pdf_cover_extractor.dart';
import '../parsers/zip_random_access_reader.dart';
import 'scan_plan.dart';
import 'video_grouping.dart';
import 'video_series_migration.dart';

const int _maxNfoBytes = 512 * 1024;
const int _maxWalkDepth = 32;

const List<String> _folderCoverBaseNames = [
  'poster',
  'cover',
  'folder',
  'default',
  'thumb',
];

const Set<String> _comicExcludedArtworkNames = {
  'poster',
  'cover',
  'folder',
  'default',
  'thumb',
  'banner',
  'fanart',
  'landscape',
};

bool _isHiddenOrSystemEntry(String name) {
  if (name.isEmpty || name.startsWith('.')) return true;
  final lower = name.toLowerCase();
  return lower == 'thumbs.db' ||
      lower == 'desktop.ini' ||
      lower == '@eadir' ||
      lower == '__macosx' ||
      lower == r'$recycle.bin' ||
      lower == 'system volume information';
}

Uint8List? _resizeCoverBytesSync(Uint8List raw, int maxWidth) {
  try {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    final resized = decoded.width > maxWidth
        ? img.copyResize(decoded, width: maxWidth)
        : decoded;
    return Uint8List.fromList(img.encodeJpg(resized, quality: 84));
  } catch (_) {
    return null;
  }
}

class _RootUnreadableException implements Exception {
  const _RootUnreadableException(this.message);
  final String message;
}

class _ArchiveChapterDir {
  const _ArchiveChapterDir({
    required this.innerDir,
    required this.title,
    required this.pageCount,
    required this.totalBytes,
  });

  final String innerDir;
  final String title;
  final int pageCount;
  final int totalBytes;
}

class _ArchiveComicInspection {
  const _ArchiveComicInspection({
    this.comicInfoBytes,
    this.chapters = const [],
    this.totalImageCount = 0,
  });

  final Uint8List? comicInfoBytes;

  /// Populated when the archive contains `>= 2` distinct chapter directories.
  final List<_ArchiveChapterDir> chapters;
  final int totalImageCount;
}

abstract interface class _WalkIoAdapter {
  String get rootDisplayName;

  Future<List<MediaFsEntry>?> listDir(
    String relativePath,
    List<String> failedDirs,
  );

  Future<Uint8List?> readSmallFile(String relativePath, int maxBytes);

  Future<Uint8List?> readArchiveComicInfo(String relativePath);

  Future<_ArchiveComicInspection> inspectArchiveComic(String relativePath);

  Future<NfoData?> readBookMetadata(String relativePath, MediaSubType subType);

  Future<AudioTagMetadata?> readAudioTags(String relativePath);
}

final _bookYearPattern = RegExp(r'(1[89]|20|21)\d\d');

int? _parseBookPublishYear(String? rawDate) {
  if (rawDate == null || rawDate.trim().isEmpty) return null;
  final m = _bookYearPattern.firstMatch(rawDate);
  if (m == null) return null;
  final y = int.tryParse(m.group(0)!);
  return (y != null && y >= 1800 && y <= 2100) ? y : null;
}

String? _cleanBookMetaTitle(String? rawTitle) {
  if (rawTitle == null) return null;
  final trimmed = rawTitle.trim();
  if (trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  if (lower == 'unknown' ||
      lower == 'untitled' ||
      lower == 'calibre' ||
      lower == 'no title') {
    return null;
  }
  return trimmed;
}

NfoData? _ebookMetaToNfo({
  required String rootTag,
  String? title,
  List<String> authors = const [],
  String? publisher,
  String? description,
  String? publishDate,
}) {
  final cleanTitle = _cleanBookMetaTitle(title);
  final cleanAuthor = authors
      .map((a) => a.trim())
      .where((a) => a.isNotEmpty)
      .toSet()
      .join(' / ');
  final cleanPublisher = publisher?.trim();
  final cleanPlot = description?.trim();
  final year = _parseBookPublishYear(publishDate);
  if (cleanTitle == null &&
      cleanAuthor.isEmpty &&
      (cleanPublisher == null || cleanPublisher.isEmpty) &&
      (cleanPlot == null || cleanPlot.isEmpty) &&
      year == null) {
    return null;
  }
  return NfoData(
    root: rootTag,
    title: cleanTitle,
    author: cleanAuthor.isEmpty ? null : cleanAuthor,
    publisher:
        (cleanPublisher == null || cleanPublisher.isEmpty) ? null : cleanPublisher,
    year: year,
    plot: (cleanPlot == null || cleanPlot.isEmpty) ? null : cleanPlot,
  );
}

bool _matchesSingleFileScope(
  String fileName,
  Set<String> includedLower,
  Set<String> includedStemsLower,
) {
  final lower = fileName.toLowerCase();
  if (includedLower.contains(lower)) return true;
  final ext = p.extension(lower);
  if (ext != '.nfo' && !MediaConstants.isImageExtension(ext)) return false;
  final stem = p.basenameWithoutExtension(lower);
  if (includedStemsLower.contains(stem)) return true;
  for (final suffix in const ['-poster', '-cover', '-thumb', '-fanart']) {
    if (stem.endsWith(suffix)) {
      final base = stem.substring(0, stem.length - suffix.length);
      if (includedStemsLower.contains(base)) return true;
    }
  }
  return false;
}

/// Synchronous `dart:io` adapter executed inside a background [Isolate].
class _LocalDiskWalkAdapter implements _WalkIoAdapter {
  _LocalDiskWalkAdapter(
    this.rootPath,
    this.excludedSubdirs, {
    this.excludedItems = const [],
    this.isSingleFileSource = false,
    this.includedFiles = const [],
  })  : _includedLower = {
          for (final f in includedFiles) f.trim().toLowerCase(),
        },
        _includedStemsLower = {
          for (final f in includedFiles)
            p.basenameWithoutExtension(f.trim()).toLowerCase(),
        };

  final String rootPath;
  final List<String> excludedSubdirs;
  final List<String> excludedItems;
  final bool isSingleFileSource;
  final List<String> includedFiles;
  final Set<String> _includedLower;
  final Set<String> _includedStemsLower;

  @override
  String get rootDisplayName {
    final trimmed = p.normalize(rootPath).replaceAll(RegExp(r'[/\\]+$'), '');
    final base = p.basename(trimmed);
    return base.isNotEmpty ? base : trimmed;
  }

  String _resolve(String rel) {
    if (rel.isEmpty) return p.normalize(rootPath);
    return p.normalize(p.joinAll([rootPath, ...rel.split('/')]));
  }

  @override
  Future<List<MediaFsEntry>?> listDir(
    String relativePath,
    List<String> failedDirs,
  ) async {
    if (isSingleFileSource && relativePath.isNotEmpty) {
      return const [];
    }
    final dirPath = _resolve(relativePath);
    final dir = Directory(dirPath);
    try {
      if (!dir.existsSync()) {
        if (relativePath.isEmpty) {
          throw _RootUnreadableException('媒体源文件夹不存在或当前无法访问: $rootPath');
        }
        failedDirs.add(relativePath);
        return null;
      }
      if (isSingleFileSource && _includedLower.isEmpty) {
        return const [];
      }
      final entities = dir.listSync(recursive: false, followLinks: false);
      final out = <MediaFsEntry>[];
      for (final entity in entities) {
        final name = p.basename(entity.path);
        if (_isHiddenOrSystemEntry(name)) continue;
        try {
          final st = entity.statSync();
          final isDir = st.type == FileSystemEntityType.directory;
          if (!isDir && st.type != FileSystemEntityType.file) continue;
          final childRel =
              relativePath.isEmpty ? name : '$relativePath/$name';
          if (isSingleFileSource) {
            if (isDir) continue;
            if (!_matchesSingleFileScope(
              name,
              _includedLower,
              _includedStemsLower,
            )) {
              continue;
            }
          } else {
            if (isDir && isExcludedRelativePath(childRel, excludedSubdirs)) {
              continue;
            }
          }
          if (isExactExcludedItemPath(childRel, excludedItems)) {
            continue;
          }
          out.add(
            MediaFsEntry(
              name: name,
              relativePath: childRel,
              isDirectory: isDir,
              size: isDir ? 0 : st.size,
              modifiedAt: st.modified.toUtc(),
            ),
          );
        } catch (_) {
          // Skip individual unreadable entries gracefully.
        }
      }
      return out;
    } on _RootUnreadableException {
      rethrow;
    } on FileSystemException catch (e) {
      if (relativePath.isEmpty) {
        throw _RootUnreadableException(
          e.osError?.message ?? e.message,
        );
      }
      failedDirs.add(relativePath);
      return null;
    }
  }

  @override
  Future<Uint8List?> readSmallFile(String relativePath, int maxBytes) async {
    try {
      final file = File(_resolve(relativePath));
      final raf = file.openSync(mode: FileMode.read);
      try {
        final len = raf.lengthSync();
        if (len <= 0) return null;
        return raf.readSync(math.min(len, maxBytes));
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> readArchiveComicInfo(String relativePath) async {
    const localFs = LocalMediaFileSource();
    final nativePath = localFs.resolveNativePath(rootPath, relativePath);
    RandomAccessByteSource? src;
    try {
      src = await localFs.openRandomAccess(rootPath, relativePath);
      final magic = detectComicArchiveMagic(await src.readRange(0, 8));
      if (magic == ComicArchiveMagic.zip ||
          (magic == ComicArchiveMagic.unknown &&
              MediaConstants.zipComicArchiveExtensions
                  .contains(p.extension(relativePath).toLowerCase()))) {
        return await _extractComicInfoFromZip(src);
      }
      await src.close();
      src = null;
      return await _extractComicInfoFromExternalArchive(nativePath);
    } catch (_) {
      return null;
    } finally {
      await src?.close();
    }
  }

  @override
  Future<_ArchiveComicInspection> inspectArchiveComic(
    String relativePath,
  ) async {
    const localFs = LocalMediaFileSource();
    final nativePath = localFs.resolveNativePath(rootPath, relativePath);
    RandomAccessByteSource? src;
    try {
      src = await localFs.openRandomAccess(rootPath, relativePath);
      final magic = detectComicArchiveMagic(await src.readRange(0, 8));
      if (magic == ComicArchiveMagic.zip ||
          (magic == ComicArchiveMagic.unknown &&
              MediaConstants.zipComicArchiveExtensions
                  .contains(p.extension(relativePath).toLowerCase()))) {
        return await _inspectComicZip(src);
      }
      await src.close();
      src = null;
      return await _inspectExternalComicArchive(nativePath);
    } catch (_) {
      return const _ArchiveComicInspection();
    } finally {
      await src?.close();
    }
  }

  @override
  Future<NfoData?> readBookMetadata(
    String relativePath,
    MediaSubType subType,
  ) async {
    if (subType != MediaSubType.epub &&
        subType != MediaSubType.mobi &&
        subType != MediaSubType.azw3) {
      return null;
    }
    try {
      final src = await const LocalMediaFileSource()
          .openRandomAccess(rootPath, relativePath);
      if (subType == MediaSubType.epub) {
        final meta = await EpubBookHandle.readMetadata(src);
        if (meta == null) return null;
        return _ebookMetaToNfo(
          rootTag: 'epub',
          title: meta.title,
          authors: meta.authors,
          publisher: meta.publisher,
          description: meta.description,
          publishDate: meta.publishDate,
        );
      } else {
        final meta = await MobiBookHandle.readMetadata(src);
        if (meta == null) return null;
        return _ebookMetaToNfo(
          rootTag: subType.value,
          title: meta.title,
          authors: meta.authors,
          publisher: meta.publisher,
          description: meta.description,
          publishDate: meta.publishDate,
        );
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AudioTagMetadata?> readAudioTags(String relativePath) {
    return AudioTagParser.parseFile(
      _resolve(relativePath),
      includeCover: false,
    );
  }
}

/// Abstract [MediaFileSource] adapter for test mocks and future WebDAV sources.
class _FileSourceWalkAdapter implements _WalkIoAdapter {
  _FileSourceWalkAdapter(
    this.fileSource,
    this.rootPath,
    this.excludedSubdirs, {
    this.excludedItems = const [],
    this.isSingleFileSource = false,
    this.includedFiles = const [],
  })  : _includedLower = {
          for (final f in includedFiles) f.trim().toLowerCase(),
        },
        _includedStemsLower = {
          for (final f in includedFiles)
            p.basenameWithoutExtension(f.trim()).toLowerCase(),
        };

  final MediaFileSource fileSource;
  final String rootPath;
  final List<String> excludedSubdirs;
  final List<String> excludedItems;
  final bool isSingleFileSource;
  final List<String> includedFiles;
  final Set<String> _includedLower;
  final Set<String> _includedStemsLower;

  @override
  String get rootDisplayName {
    final trimmed = p.normalize(rootPath).replaceAll(RegExp(r'[/\\]+$'), '');
    final base = p.basename(trimmed);
    return base.isNotEmpty ? base : trimmed;
  }

  @override
  Future<List<MediaFsEntry>?> listDir(
    String relativePath,
    List<String> failedDirs,
  ) async {
    if (isSingleFileSource && relativePath.isNotEmpty) {
      return const [];
    }
    try {
      final raw = await fileSource.listDirectory(
        rootPath,
        relativePath,
        recursive: false,
      );
      if (isSingleFileSource && _includedLower.isEmpty) {
        return const [];
      }
      return [
        for (final entry in raw)
          if (!_isHiddenOrSystemEntry(entry.name) &&
              !isExactExcludedItemPath(entry.relativePath, excludedItems) &&
              (isSingleFileSource
                  ? (!entry.isDirectory &&
                      _matchesSingleFileScope(
                        entry.name,
                        _includedLower,
                        _includedStemsLower,
                      ))
                  : !(entry.isDirectory &&
                      isExcludedRelativePath(
                        entry.relativePath,
                        excludedSubdirs,
                      ))))
            entry,
      ];
    } catch (e) {
      if (relativePath.isEmpty) {
        throw _RootUnreadableException('$e');
      }
      failedDirs.add(relativePath);
      return null;
    }
  }

  @override
  Future<Uint8List?> readSmallFile(String relativePath, int maxBytes) async {
    try {
      final bytes = await fileSource.readAllBytes(rootPath, relativePath);
      if (bytes.isEmpty) return null;
      return bytes.length > maxBytes
          ? Uint8List.sublistView(bytes, 0, maxBytes)
          : bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> readArchiveComicInfo(String relativePath) async {
    RandomAccessByteSource? src;
    try {
      src = await fileSource.openRandomAccess(rootPath, relativePath);
      final magic = detectComicArchiveMagic(await src.readRange(0, 8));
      if (magic == ComicArchiveMagic.zip ||
          (magic == ComicArchiveMagic.unknown &&
              MediaConstants.zipComicArchiveExtensions
                  .contains(p.extension(relativePath).toLowerCase()))) {
        return await _extractComicInfoFromZip(src);
      }
      await src.close();
      src = null;
      return await _extractComicInfoFromExternalArchive(
        fileSource.resolveNativePath(rootPath, relativePath),
      );
    } catch (_) {
      return null;
    } finally {
      await src?.close();
    }
  }

  @override
  Future<_ArchiveComicInspection> inspectArchiveComic(
    String relativePath,
  ) async {
    RandomAccessByteSource? src;
    try {
      src = await fileSource.openRandomAccess(rootPath, relativePath);
      final magic = detectComicArchiveMagic(await src.readRange(0, 8));
      if (magic == ComicArchiveMagic.zip ||
          (magic == ComicArchiveMagic.unknown &&
              MediaConstants.zipComicArchiveExtensions
                  .contains(p.extension(relativePath).toLowerCase()))) {
        return await _inspectComicZip(src);
      }
      await src.close();
      src = null;
      return await _inspectExternalComicArchive(
        fileSource.resolveNativePath(rootPath, relativePath),
      );
    } catch (_) {
      return const _ArchiveComicInspection();
    } finally {
      await src?.close();
    }
  }

  @override
  Future<NfoData?> readBookMetadata(
    String relativePath,
    MediaSubType subType,
  ) async {
    if (subType != MediaSubType.epub &&
        subType != MediaSubType.mobi &&
        subType != MediaSubType.azw3) {
      return null;
    }
    try {
      final src = await fileSource.openRandomAccess(rootPath, relativePath);
      if (subType == MediaSubType.epub) {
        final meta = await EpubBookHandle.readMetadata(src);
        if (meta == null) return null;
        return _ebookMetaToNfo(
          rootTag: 'epub',
          title: meta.title,
          authors: meta.authors,
          publisher: meta.publisher,
          description: meta.description,
          publishDate: meta.publishDate,
        );
      } else {
        final meta = await MobiBookHandle.readMetadata(src);
        if (meta == null) return null;
        return _ebookMetaToNfo(
          rootTag: subType.value,
          title: meta.title,
          authors: meta.authors,
          publisher: meta.publisher,
          description: meta.description,
          publishDate: meta.publishDate,
        );
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AudioTagMetadata?> readAudioTags(String relativePath) async {
    try {
      if (fileSource is LocalMediaFileSource) {
        return await AudioTagParser.parseFile(
          fileSource.resolveNativePath(rootPath, relativePath),
          includeCover: false,
        );
      }
      final bytes = await fileSource.readAllBytes(rootPath, relativePath);
      if (bytes.isEmpty) return null;
      return AudioTagParser.parseBytes(
        bytes,
        fileName: relativePath,
        includeCover: false,
      );
    } catch (_) {
      return null;
    }
  }
}

Future<Uint8List?> _extractComicInfoFromExternalArchive(
  String archiveNativePath,
) async {
  final entries = await ExternalArchiveReader.listEntries(archiveNativePath);
  for (final entry in entries) {
    if (entry.isDirectory) continue;
    final base = p.posix.basename(entry.name).toLowerCase();
    if (base == 'comicinfo.xml' &&
        (entry.size == 0 || entry.size <= _maxNfoBytes)) {
      return ExternalArchiveReader.readSingleEntryBytes(
        archiveNativePath,
        entry,
        maxBytes: _maxNfoBytes,
      );
    }
  }
  return null;
}

Future<_ArchiveComicInspection> _inspectExternalComicArchive(
  String archiveNativePath,
) async {
  final entries = await ExternalArchiveReader.listEntries(archiveNativePath);
  Uint8List? comicInfoBytes;
  final dirImageCounts = <String, int>{};
  final dirImageBytes = <String, int>{};
  final dirNonArtworkCounts = <String, int>{};
  var totalImages = 0;

  for (final entry in entries) {
    if (entry.isDirectory) continue;
    final norm = entry.name;
    final lower = norm.toLowerCase();
    if (lower.startsWith('__macosx/') ||
        p.posix.basename(lower).startsWith('._')) {
      continue;
    }
    final baseName = p.posix.basename(norm);
    if (comicInfoBytes == null &&
        baseName.toLowerCase() == 'comicinfo.xml' &&
        (entry.size == 0 || entry.size <= _maxNfoBytes)) {
      try {
        comicInfoBytes = await ExternalArchiveReader.readSingleEntryBytes(
          archiveNativePath,
          entry,
          maxBytes: _maxNfoBytes,
        );
      } catch (_) {}
      continue;
    }
    if (!MediaConstants.isImageExtension(p.posix.extension(norm))) continue;
    totalImages++;
    final dir = normalizeZipEntryParentDir(norm);
    dirImageCounts[dir] = (dirImageCounts[dir] ?? 0) + 1;
    dirImageBytes[dir] = (dirImageBytes[dir] ?? 0) + entry.size;
    final stem = p.posix.basenameWithoutExtension(baseName).toLowerCase();
    if (!_comicExcludedArtworkNames.contains(stem)) {
      dirNonArtworkCounts[dir] = (dirNonArtworkCounts[dir] ?? 0) + 1;
    }
  }

  return _buildArchiveComicInspection(
    comicInfoBytes: comicInfoBytes,
    dirImageCounts: dirImageCounts,
    dirImageBytes: dirImageBytes,
    dirNonArtworkCounts: dirNonArtworkCounts,
    totalImages: totalImages,
  );
}

Future<Uint8List?> _extractComicInfoFromZip(RandomAccessByteSource src) async {
  final zip = await ZipRandomAccessReader.open(src);
  for (final entry in zip.entries) {
    final base =
        p.posix.basename(entry.name.replaceAll('\\', '/')).toLowerCase();
    if (base == 'comicinfo.xml' && entry.uncompressedSize <= _maxNfoBytes) {
      return zip.readEntryBytes(entry);
    }
  }
  return null;
}

/// Inspects a comic `.zip` / `.cbz` Central Directory in a single pass to
/// extract optional `ComicInfo.xml` AND detect multi-chapter internal folder
/// trees (e.g. `Series/Ch01/001.jpg`, `Series/Ch02/001.jpg`, ...).
Future<_ArchiveComicInspection> _inspectComicZip(
  RandomAccessByteSource src,
) async {
  final zip = await ZipRandomAccessReader.open(src);
  Uint8List? comicInfoBytes;
  final dirImageCounts = <String, int>{};
  final dirImageBytes = <String, int>{};
  final dirNonArtworkCounts = <String, int>{};
  var totalImages = 0;

  for (final entry in zip.entries) {
    if (entry.isDirectory) continue;
    final norm = entry.name.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    final lower = norm.toLowerCase();
    if (lower.startsWith('__macosx/') ||
        p.posix.basename(lower).startsWith('._')) {
      continue;
    }
    final baseName = p.posix.basename(norm);
    if (comicInfoBytes == null &&
        baseName.toLowerCase() == 'comicinfo.xml' &&
        entry.uncompressedSize <= _maxNfoBytes) {
      try {
        comicInfoBytes = await zip.readEntryBytes(entry);
      } catch (_) {}
      continue;
    }
    if (!MediaConstants.isImageExtension(p.posix.extension(norm))) continue;
    totalImages++;
    final dir = normalizeZipEntryParentDir(norm);
    dirImageCounts[dir] = (dirImageCounts[dir] ?? 0) + 1;
    dirImageBytes[dir] = (dirImageBytes[dir] ?? 0) + entry.uncompressedSize;
    final stem = p.posix.basenameWithoutExtension(baseName).toLowerCase();
    if (!_comicExcludedArtworkNames.contains(stem)) {
      dirNonArtworkCounts[dir] = (dirNonArtworkCounts[dir] ?? 0) + 1;
    }
  }

  return _buildArchiveComicInspection(
    comicInfoBytes: comicInfoBytes,
    dirImageCounts: dirImageCounts,
    dirImageBytes: dirImageBytes,
    dirNonArtworkCounts: dirNonArtworkCounts,
    totalImages: totalImages,
  );
}

_ArchiveComicInspection _buildArchiveComicInspection({
  required Uint8List? comicInfoBytes,
  required Map<String, int> dirImageCounts,
  required Map<String, int> dirImageBytes,
  required Map<String, int> dirNonArtworkCounts,
  required int totalImages,
}) {

  // Filter out root-level standalone cover/poster artwork directories when
  // actual multi-chapter subdirectories exist.
  final candidateDirs = <String>[];
  final nonEmptyDirs = dirImageCounts.keys.where((d) => d.isNotEmpty).toList();
  for (final dir in dirImageCounts.keys) {
    if (dir.isEmpty &&
        nonEmptyDirs.length >= 2 &&
        (dirNonArtworkCounts[dir] ?? 0) == 0) {
      continue;
    }
    candidateDirs.add(dir);
  }

  if (candidateDirs.length < 2) {
    return _ArchiveComicInspection(
      comicInfoBytes: comicInfoBytes,
      totalImageCount: totalImages,
    );
  }

  // Strip any shared leading folder prefix (e.g. `SeriesName/`) so chapter
  // titles inside the TOC are concise (`第1话`, `Vol.01 / Ch.01`, etc.).
  final nonRootSegments = [
    for (final d in candidateDirs)
      if (d.isNotEmpty) d.split('/'),
  ];
  var commonPrefixLen = 0;
  if (nonRootSegments.length >= 2) {
    final minLen = nonRootSegments.fold<int>(
      nonRootSegments.first.length,
      (prev, segs) => math.min(prev, segs.length),
    );
    for (var depth = 0; depth < minLen - 1; depth++) {
      final ref = nonRootSegments.first[depth];
      if (nonRootSegments.every((segs) => segs[depth] == ref)) {
        commonPrefixLen = depth + 1;
      } else {
        break;
      }
    }
  }

  final sortedDirs = sortedNaturally(candidateDirs, (d) {
    if (d.isEmpty) return '';
    final segs = d.split('/');
    return commonPrefixLen > 0 && segs.length > commonPrefixLen
        ? segs.sublist(commonPrefixLen).join('/')
        : d;
  });

  final chapters = <_ArchiveChapterDir>[];
  for (final dir in sortedDirs) {
    String chTitle;
    if (dir.isEmpty) {
      chTitle = '00';
    } else {
      final segs = dir.split('/');
      final trimmedSegs = commonPrefixLen > 0 && segs.length > commonPrefixLen
          ? segs.sublist(commonPrefixLen)
          : segs;
      chTitle = trimmedSegs.join(' / ');
    }
    chapters.add(
      _ArchiveChapterDir(
        innerDir: dir,
        title: chTitle,
        pageCount: dirImageCounts[dir] ?? 0,
        totalBytes: dirImageBytes[dir] ?? 0,
      ),
    );
  }

  return _ArchiveComicInspection(
    comicInfoBytes: comicInfoBytes,
    chapters: chapters,
    totalImageCount: totalImages,
  );
}

final _bareComicIssueTitlePattern = RegExp(
  r'^(?:[#vVcC]|ch\.?|chap\.?|chapter|ep\.?|episode|vol\.?|volume|part|no\.?|第)?\s*\d+(?:\.\d+)?\s*[话話回章卷册部期]?$',
  caseSensitive: false,
);

/// Returns true when a `ComicInfo.xml` `<Title>` is merely a bare issue or
/// chapter number (e.g. `"70"`, `"#12"`, `"Ch.05"`, `"第70话"`) rather than a
/// self-contained work title.
bool _isBareComicIssueTitle(String? title, String? number) {
  if (title == null) return false;
  final trimmed = title.trim();
  if (trimmed.isEmpty) return false;
  if (number != null &&
      number.trim().isNotEmpty &&
      trimmed.toLowerCase() == number.trim().toLowerCase()) {
    return true;
  }
  return _bareComicIssueTitlePattern.hasMatch(trimmed);
}

NfoData? _comicInfoToNfo(
  ComicInfoData? info, {
  String? fallbackFileName,
  bool preferSeriesTitle = false,
}) {
  if (info == null) return null;
  final rawTitle = info.title?.trim();
  final rawSeries = info.series?.trim();
  final rawFile = fallbackFileName?.trim();

  String? displayTitle;
  if (preferSeriesTitle) {
    displayTitle = (rawSeries != null && rawSeries.isNotEmpty)
        ? rawSeries
        : ((rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : rawFile);
  } else if (rawTitle != null && rawTitle.isNotEmpty) {
    if (_isBareComicIssueTitle(rawTitle, info.number)) {
      // Bare chapter/issue numbers like `<Title>70</Title>` should never hide
      // the comic's real series name or overwrite user file renames!
      if (rawFile != null &&
          rawFile.isNotEmpty &&
          !_isBareComicIssueTitle(rawFile, info.number)) {
        displayTitle = rawFile;
      } else if (rawSeries != null && rawSeries.isNotEmpty) {
        displayTitle = '$rawSeries $rawTitle';
      } else {
        displayTitle = rawTitle;
      }
    } else {
      displayTitle = rawTitle;
    }
  } else if (rawSeries != null && rawSeries.isNotEmpty) {
    if (rawFile != null &&
        rawFile.isNotEmpty &&
        rawFile.toLowerCase().contains(rawSeries.toLowerCase())) {
      displayTitle = rawFile;
    } else {
      displayTitle = rawSeries;
    }
  } else {
    displayTitle = rawFile;
  }

  final seriesOriginal = (rawSeries != null &&
          rawSeries.isNotEmpty &&
          rawSeries != displayTitle)
      ? rawSeries
      : null;
  return NfoData(
    root: 'comicinfo',
    title: displayTitle,
    originalTitle: seriesOriginal,
    author: info.writer,
    publisher: info.publisher,
    year: info.year,
    rating: info.rating,
    plot: info.summary,
  );
}

Future<NfoData?> _readComicInfoFromDir(
  _WalkIoAdapter io,
  _DirSnapshot dirSnap, {
  String? fallbackFileName,
  bool preferSeriesTitle = false,
}) async {
  final xmlEntry = dirSnap.filesByLower['comicinfo.xml'];
  if (xmlEntry == null) return null;
  final raw = await io.readSmallFile(xmlEntry.relativePath, _maxNfoBytes);
  if (raw == null || raw.isEmpty) return null;
  return _comicInfoToNfo(
    parseComicInfo(raw),
    fallbackFileName: fallbackFileName,
    preferSeriesTitle: preferSeriesTitle,
  );
}

class _DirSnapshot {
  _DirSnapshot(this.relPath, this.entries)
      : filesByLower = {
          for (final e in entries)
            if (!e.isDirectory) e.name.toLowerCase(): e,
        };

  final String relPath;
  final List<MediaFsEntry> entries;
  final Map<String, MediaFsEntry> filesByLower;

  /// Finds the first image file matching one of [baseNames] (case-insensitive).
  MediaFsEntry? findImage(Iterable<String> baseNames) {
    for (final base in baseNames) {
      final lowerBase = base.toLowerCase();
      for (final ext in MediaConstants.imageExtensions) {
        final hit = filesByLower['$lowerBase$ext'];
        if (hit != null) return hit;
      }
    }
    return null;
  }
}

Future<SourceWalkResult> _walkWithAdapter(
  _WalkIoAdapter io,
  MediaType mediaType,
) async {
  final failedDirs = <String>[];
  try {
    final items = switch (mediaType) {
      MediaType.comic => await _walkComics(io, failedDirs),
      MediaType.book => await _walkBooks(io, failedDirs),
      MediaType.video => await _walkVideos(io, failedDirs),
      MediaType.audio => await _walkAudios(io, failedDirs),
    };
    return SourceWalkResult(items: items, failedDirs: failedDirs);
  } on _RootUnreadableException catch (e) {
    return SourceWalkResult.rootFailed(e.message);
  }
}

Future<SourceWalkResult> _walkLocalDiskOnIsolate(
  String rootPath,
  MediaType mediaType,
  List<String> excludedSubdirs,
  List<String> excludedItems,
  bool isSingleFileSource,
  List<String> includedFiles,
) {
  return _walkWithAdapter(
    _LocalDiskWalkAdapter(
      rootPath,
      excludedSubdirs,
      excludedItems: excludedItems,
      isSingleFileSource: isSingleFileSource,
      includedFiles: includedFiles,
    ),
    mediaType,
  );
}

Future<NfoData?> _readFirstNfo(
  _WalkIoAdapter io,
  _DirSnapshot dir,
  List<String> candidateFileNames,
) async {
  for (final name in candidateFileNames) {
    final entry = dir.filesByLower[name.toLowerCase()];
    if (entry == null) continue;
    final bytes = await io.readSmallFile(entry.relativePath, _maxNfoBytes);
    if (bytes == null) continue;
    final parsed = parseNfo(bytes);
    if (parsed != null) return parsed;
  }
  return null;
}

Future<List<ScannedItemNode>> _walkComics(
  _WalkIoAdapter io,
  List<String> failedDirs,
) async {
  final rootList = await io.listDir('', failedDirs);
  if (rootList == null) return const [];

  final rootDir = _DirSnapshot('', rootList);
  final topEntries = sortedNaturally(rootList, (e) => e.name);
  final items = <ScannedItemNode>[];

  for (final entry in topEntries) {
    if (!entry.isDirectory) {
      final ext = p.extension(entry.name);
      if (!MediaConstants.isComicFileExtension(ext)) continue;
      final lowerExt = ext.toLowerCase();
      final containerType = switch (lowerExt) {
        '.cbz' => ChapterContainerType.cbz,
        '.cbr' => ChapterContainerType.cbr,
        '.rar' => ChapterContainerType.rar,
        '.cb7' => ChapterContainerType.cb7,
        '.7z' => ChapterContainerType.sevenZ,
        '.pdf' => ChapterContainerType.pdf,
        _ => ChapterContainerType.zip,
      };
      final title = p.basenameWithoutExtension(entry.name);
      final sidecarArt = rootDir.findImage(['$title-poster', '$title-cover', title]);
      NfoData? comicMeta;
      List<ScannedChapterNode> chapters;
      MediaSubType subType = MediaSubType.comicSingle;

      if (containerType.isComicArchive) {
        final inspected = await io.inspectArchiveComic(entry.relativePath);
        final isMultiChapterZip = inspected.chapters.length >= 2;
        if (inspected.comicInfoBytes != null &&
            inspected.comicInfoBytes!.isNotEmpty) {
          comicMeta = _comicInfoToNfo(
            parseComicInfo(inspected.comicInfoBytes!),
            fallbackFileName: title,
            preferSeriesTitle: isMultiChapterZip,
          );
        }
        if (isMultiChapterZip) {
          subType = MediaSubType.comicSeries;
          chapters = [
            for (var i = 0; i < inspected.chapters.length; i++)
              ScannedChapterNode(
                title: inspected.chapters[i].innerDir.isEmpty
                    ? title
                    : inspected.chapters[i].title,
                relativePath:
                    '${entry.relativePath}$kArchiveChapterSeparator${inspected.chapters[i].innerDir}',
                containerType: containerType,
                sortIndex: i,
                fileSize: inspected.chapters[i].totalBytes,
                fileModifiedAt: entry.modifiedAt,
                pageCount: inspected.chapters[i].pageCount,
              ),
          ];
        } else {
          chapters = [
            ScannedChapterNode(
              title: title,
              relativePath: entry.relativePath,
              containerType: containerType,
              sortIndex: 0,
              fileSize: entry.size,
              fileModifiedAt: entry.modifiedAt,
              pageCount: inspected.totalImageCount,
            ),
          ];
        }
      } else {
        chapters = [
          ScannedChapterNode(
            title: title,
            relativePath: entry.relativePath,
            containerType: containerType,
            sortIndex: 0,
            fileSize: entry.size,
            fileModifiedAt: entry.modifiedAt,
          ),
        ];
      }

      items.add(
        ScannedItemNode(
          mediaType: MediaType.comic,
          subType: subType,
          title: comicMeta?.title ?? title,
          relativePath: entry.relativePath,
          fileSize: entry.size,
          fileModifiedAt: entry.modifiedAt,
          unitCount: chapters.length,
          localArtworkPath: sidecarArt?.relativePath,
          localArtworkModifiedMs:
              sidecarArt?.modifiedAt.millisecondsSinceEpoch,
          nfo: comicMeta,
          chapters: chapters,
        ),
      );
    } else {
      final childList = await io.listDir(entry.relativePath, failedDirs);
      if (childList == null) continue;
      final dirSnap = _DirSnapshot(entry.relativePath, childList);
      final children = sortedNaturally(childList, (c) => c.name);
      final folderArt = dirSnap.findImage(_folderCoverBaseNames);

      final directImages = children
          .where(
            (c) =>
                !c.isDirectory &&
                MediaConstants.isImageExtension(p.extension(c.name)),
          )
          .toList();

      final subChapters = <ScannedChapterNode>[];
      var totalSize = 0;
      var latestMod = entry.modifiedAt;

      for (final child in children) {
        if (child.isDirectory) {
          final grandChildren = await io.listDir(child.relativePath, failedDirs);
          if (grandChildren == null) continue;
          final imgs = grandChildren
              .where(
                (g) =>
                    !g.isDirectory &&
                    MediaConstants.isImageExtension(p.extension(g.name)),
              )
              .toList();
          if (imgs.isNotEmpty) {
            final folderSize = imgs.fold<int>(0, (sum, g) => sum + g.size);
            totalSize += folderSize;
            if (child.modifiedAt.isAfter(latestMod)) {
              latestMod = child.modifiedAt;
            }
            subChapters.add(
              ScannedChapterNode(
                title: child.name,
                relativePath: child.relativePath,
                containerType: ChapterContainerType.folder,
                sortIndex: subChapters.length,
                fileSize: folderSize,
                fileModifiedAt: child.modifiedAt,
                pageCount: imgs.length,
              ),
            );
          }
        } else {
          final ext = p.extension(child.name);
          if (MediaConstants.isComicFileExtension(ext)) {
            final lowerExt = ext.toLowerCase();
            final chType = switch (lowerExt) {
              '.cbz' => ChapterContainerType.cbz,
              '.cbr' => ChapterContainerType.cbr,
              '.rar' => ChapterContainerType.rar,
              '.cb7' => ChapterContainerType.cb7,
              '.7z' => ChapterContainerType.sevenZ,
              '.pdf' => ChapterContainerType.pdf,
              _ => ChapterContainerType.zip,
            };
            totalSize += child.size;
            if (child.modifiedAt.isAfter(latestMod)) {
              latestMod = child.modifiedAt;
            }
            subChapters.add(
              ScannedChapterNode(
                title: p.basenameWithoutExtension(child.name),
                relativePath: child.relativePath,
                containerType: chType,
                sortIndex: subChapters.length,
                fileSize: child.size,
                fileModifiedAt: child.modifiedAt,
              ),
            );
          }
        }
      }

      if (subChapters.isNotEmpty) {
        final chapters = <ScannedChapterNode>[];
        // Exclude folder cover artwork (`cover.jpg`, `poster.png`, etc.) from
        // being mistaken for a loose chapter page inside a multi-volume folder.
        final loosePages = directImages
            .where(
              (imgEntry) => !_comicExcludedArtworkNames.contains(
                p.basenameWithoutExtension(imgEntry.name).toLowerCase(),
              ),
            )
            .toList();
        if (loosePages.isNotEmpty) {
          final looseSize = loosePages.fold<int>(0, (sum, g) => sum + g.size);
          totalSize += looseSize;
          chapters.add(
            ScannedChapterNode(
              title: entry.name,
              relativePath: entry.relativePath,
              containerType: ChapterContainerType.folder,
              sortIndex: 0,
              fileSize: looseSize,
              fileModifiedAt: entry.modifiedAt,
              pageCount: loosePages.length,
            ),
          );
        }
        for (final ch in subChapters) {
          chapters.add(
            ScannedChapterNode(
              title: ch.title,
              relativePath: ch.relativePath,
              containerType: ch.containerType,
              sortIndex: chapters.length,
              fileSize: ch.fileSize,
              fileModifiedAt: ch.fileModifiedAt,
              pageCount: ch.pageCount,
            ),
          );
        }
        // If a comic folder holds a single multi-chapter comic archive, expand
        // its internal chapter subdirectories so the TOC shows all chapters.
        if (chapters.length == 1 && chapters.first.containerType.isComicArchive) {
          final onlyZip = chapters.first;
          final inspected = await io.inspectArchiveComic(onlyZip.relativePath);
          if (inspected.chapters.length >= 2) {
            chapters
              ..clear()
              ..addAll([
                for (var i = 0; i < inspected.chapters.length; i++)
                  ScannedChapterNode(
                    title: inspected.chapters[i].innerDir.isEmpty
                        ? onlyZip.title
                        : inspected.chapters[i].title,
                    relativePath:
                        '${onlyZip.relativePath}$kArchiveChapterSeparator${inspected.chapters[i].innerDir}',
                    containerType: onlyZip.containerType,
                    sortIndex: i,
                    fileSize: inspected.chapters[i].totalBytes,
                    fileModifiedAt: onlyZip.fileModifiedAt,
                    pageCount: inspected.chapters[i].pageCount,
                  ),
              ]);
          }
        }
        var comicMeta = await _readComicInfoFromDir(
          io,
          dirSnap,
          fallbackFileName: entry.name,
          preferSeriesTitle: chapters.length > 1,
        );
        if (comicMeta == null) {
          final firstZip = chapters.firstWhereOrNull(
            (c) => c.containerType.isComicArchive,
          );
          if (firstZip != null) {
            final archivePath =
                splitArchiveChapterPath(firstZip.relativePath).archivePath;
            final rawXml = await io.readArchiveComicInfo(archivePath);
            if (rawXml != null && rawXml.isNotEmpty) {
              comicMeta = _comicInfoToNfo(
                parseComicInfo(rawXml),
                fallbackFileName: entry.name,
                preferSeriesTitle: true,
              );
            }
          }
        }
        items.add(
          ScannedItemNode(
            mediaType: MediaType.comic,
            subType: chapters.length > 1
                ? MediaSubType.comicSeries
                : MediaSubType.comicSingle,
            title: comicMeta?.title ?? entry.name,
            relativePath: entry.relativePath,
            fileSize: totalSize,
            fileModifiedAt: latestMod,
            unitCount: chapters.length,
            localArtworkPath: folderArt?.relativePath,
            localArtworkModifiedMs:
                folderArt?.modifiedAt.millisecondsSinceEpoch,
            nfo: comicMeta,
            chapters: chapters,
          ),
        );
      } else if (directImages.isNotEmpty) {
        final folderSize = directImages.fold<int>(0, (sum, g) => sum + g.size);
        final comicMeta = await _readComicInfoFromDir(io, dirSnap);
        items.add(
          ScannedItemNode(
            mediaType: MediaType.comic,
            subType: MediaSubType.comicSingle,
            title: comicMeta?.title ?? entry.name,
            relativePath: entry.relativePath,
            fileSize: folderSize,
            fileModifiedAt: entry.modifiedAt,
            unitCount: 1,
            localArtworkPath: folderArt?.relativePath,
            localArtworkModifiedMs:
                folderArt?.modifiedAt.millisecondsSinceEpoch,
            nfo: comicMeta,
            chapters: [
              ScannedChapterNode(
                title: entry.name,
                relativePath: entry.relativePath,
                containerType: ChapterContainerType.folder,
                sortIndex: 0,
                fileSize: folderSize,
                fileModifiedAt: entry.modifiedAt,
                pageCount: directImages.length,
              ),
            ],
          ),
        );
      }
    }
  }
  return items;
}

final _opaqueFileStemPattern = RegExp(
  r'^(?:\d+|[0-9a-f]{16,})$',
  caseSensitive: false,
);

Future<List<ScannedItemNode>> _walkBooks(
  _WalkIoAdapter io,
  List<String> failedDirs,
) async {
  final items = <ScannedItemNode>[];

  Future<void> visitDir(String rel, int depth) async {
    if (depth > _maxWalkDepth) return;
    final list = await io.listDir(rel, failedDirs);
    if (list == null) return;
    final dirSnap = _DirSnapshot(rel, list);
    final ordered = sortedNaturally(list, (e) => e.name);

    final booksInDir = ordered
        .where(
          (e) =>
              !e.isDirectory &&
              MediaConstants.isBookExtension(p.extension(e.name)),
        )
        .toList();
    final singleBookShareFolderCover = rel.isNotEmpty && booksInDir.length == 1;

    for (final book in booksInDir) {
      final ext = p.extension(book.name).toLowerCase();
      final subType = switch (ext) {
        '.pdf' => MediaSubType.pdf,
        '.epub' => MediaSubType.epub,
        '.mobi' => MediaSubType.mobi,
        '.azw3' => MediaSubType.azw3,
        _ => MediaSubType.txt,
      };
      final base = p.basenameWithoutExtension(book.name);
      final sidecarArt = dirSnap.findImage([
        base,
        '$base-cover',
        '$base-poster',
        if (singleBookShareFolderCover) ..._folderCoverBaseNames,
      ]);

      final rawMeta = await io.readBookMetadata(book.relativePath, subType);
      final embeddedTitle = rawMeta?.title?.trim();
      // Preserve the user's local filename as the primary display title so
      // messy converter/packager strings inside EPUB/MOBI `<dc:title>` never
      // hijack organized filenames or block disk renames. Only fall back to
      // embedded title when the filename is an opaque numeric/hex ID; always
      // persist the alternate title in `originalTitle` for full-field search.
      final useEmbeddedTitle = embeddedTitle != null &&
          embeddedTitle.isNotEmpty &&
          _opaqueFileStemPattern.hasMatch(base.trim());
      final effectiveTitle = useEmbeddedTitle ? embeddedTitle : base;
      final altOriginalTitle = useEmbeddedTitle
          ? base
          : (embeddedTitle != null &&
                  embeddedTitle.isNotEmpty &&
                  embeddedTitle != base
              ? embeddedTitle
              : null);
      final bookMeta = rawMeta == null
          ? null
          : NfoData(
              root: rawMeta.root,
              title: effectiveTitle,
              originalTitle: altOriginalTitle,
              author: rawMeta.author,
              publisher: rawMeta.publisher,
              year: rawMeta.year,
              rating: rawMeta.rating,
              plot: rawMeta.plot,
            );

      items.add(
        ScannedItemNode(
          mediaType: MediaType.book,
          subType: subType,
          title: effectiveTitle,
          relativePath: book.relativePath,
          fileSize: book.size,
          fileModifiedAt: book.modifiedAt,
          unitCount: 0,
          localArtworkPath: sidecarArt?.relativePath,
          localArtworkModifiedMs:
              sidecarArt?.modifiedAt.millisecondsSinceEpoch,
          nfo: bookMeta,
        ),
      );
    }

    for (final sub in ordered) {
      if (sub.isDirectory) {
        await visitDir(sub.relativePath, depth + 1);
      }
    }
  }

  await visitDir('', 0);
  return items;
}

final _explicitEpisodeMarkerPattern = RegExp(
  r'(?:S\d{1,2}\s*[.\-_ ]?E\d{1,3}|\b\d{1,2}x\d{1,3}\b|第\s*\d{1,3}\s*[话話集回]|(?:^|[\s._\-\[\(【（])(?:EP|E)\d{1,3}(?:$|[\s._\-\]\)】）])|[\[\(【（]\s*\d{1,3}(?:v\d)?\s*[\]\)】）]|\s+-\s+\d{1,3}(?:\s|\[|\())',
  caseSensitive: false,
);

/// Returns `true` when a flat folder of `>= 2` video files looks like a
/// **Movie Series / Anthology** (e.g. a folder with multiple distinct films dated across years)
/// rather than a TV series:
/// - No file contains explicit TV/anime episode numbering (`S01E01`, `第01话`, `[01]`, etc.);
/// - At least 60% of files contain a 4-digit release year AND there are `>= 2` distinct years.
bool isMovieSeriesFolder(List<String> videoFileNames) {
  if (videoFileNames.length < 2) return false;
  final distinctYears = <int>{};
  var filesWithYear = 0;

  for (final name in videoFileNames) {
    final stem = p.basenameWithoutExtension(name);
    if (_explicitEpisodeMarkerPattern.hasMatch(stem)) {
      return false;
    }
    final cleaned = cleanVideoTitleForScrape(name);
    if (cleaned.year != null && cleaned.year! >= 1920 && cleaned.year! <= 2099) {
      filesWithYear++;
      distinctYears.add(cleaned.year!);
    }
  }

  return distinctYears.length >= 2 &&
      filesWithYear * 5 >= videoFileNames.length * 3;
}

typedef _VideoFile = ({MediaFsEntry file, _DirSnapshot dir});

Future<List<ScannedItemNode>> _walkVideos(
  _WalkIoAdapter io,
  List<String> failedDirs,
) async {
  final rootList = await io.listDir('', failedDirs);
  if (rootList == null) return const [];
  final rootDir = _DirSnapshot('', rootList);
  final topEntries = sortedNaturally(rootList, (e) => e.name);
  final items = <ScannedItemNode>[];

  for (final entry in topEntries) {
    if (!entry.isDirectory) {
      if (!MediaConstants.isVideoExtension(p.extension(entry.name))) continue;
      final base = p.basenameWithoutExtension(entry.name);
      final nfo = await _readFirstNfo(io, rootDir, ['$base.nfo']);
      final art = rootDir.findImage(['$base-poster', '$base-thumb', base]);
      final displayTitle =
          (nfo != null && nfo.root == 'movie' && nfo.title != null)
              ? nfo.title!
              : base;

      items.add(
        ScannedItemNode(
          mediaType: MediaType.video,
          subType: MediaSubType.videoSingle,
          title: displayTitle,
          relativePath: entry.relativePath,
          fileSize: entry.size,
          fileModifiedAt: entry.modifiedAt,
          unitCount: 1,
          localArtworkPath: art?.relativePath,
          localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
          nfo: nfo,
          chapters: [
            ScannedChapterNode(
              title: displayTitle,
              relativePath: entry.relativePath,
              containerType: ChapterContainerType.videoFile,
              sortIndex: 0,
              fileSize: entry.size,
              fileModifiedAt: entry.modifiedAt,
              localArtworkPath: art?.relativePath,
            ),
          ],
        ),
      );
    } else {
      final topFolderList = await io.listDir(entry.relativePath, failedDirs);
      if (topFolderList == null) continue;
      final topFolderSnap = _DirSnapshot(entry.relativePath, topFolderList);

      // Collect all nested video files together with their parent directory snapshots
      // so episode-level sidecar thumbs (`S01E01-thumb.jpg`) can be resolved.
      final collected = <_VideoFile>[];
      final snapshots = <String, _DirSnapshot>{};
      var hasSubVideoDirs = false;

      Future<void> collectNested(_DirSnapshot dirSnap, int depth) async {
        if (depth > _maxWalkDepth) return;
        snapshots[dirSnap.relPath] = dirSnap;
        for (final child in dirSnap.entries) {
          if (!child.isDirectory &&
              MediaConstants.isVideoExtension(p.extension(child.name))) {
            collected.add((file: child, dir: dirSnap));
          }
        }
        for (final child in dirSnap.entries) {
          if (child.isDirectory) {
            final subList = await io.listDir(child.relativePath, failedDirs);
            if (subList == null) continue;
            final before = collected.length;
            await collectNested(
              _DirSnapshot(child.relativePath, subList),
              depth + 1,
            );
            if (collected.length > before) {
              hasSubVideoDirs = true;
            }
          }
        }
      }

      await collectNested(topFolderSnap, 1);
      if (collected.isEmpty) continue;

      final sortedVideos =
          sortedNaturally(collected, (v) => v.file.relativePath);

      // Movie-folder rule: a folder holding a single video and no nested video
      // subdirectories merges into a direct-playable `videoSingle` card, reading
      // `<video>.nfo` / `movie.nfo` and `poster.*` / `cover.*` / `folder.*`.
      if (sortedVideos.length == 1 && !hasSubVideoDirs) {
        final single = sortedVideos.single.file;
        final base = p.basenameWithoutExtension(single.name);
        final nfo = await _readFirstNfo(
          io,
          topFolderSnap,
          ['$base.nfo', 'movie.nfo'],
        );
        final art = topFolderSnap.findImage([
          ..._folderCoverBaseNames,
          'movie',
          '$base-poster',
          '$base-thumb',
          base,
        ]);
        final displayTitle =
            (nfo != null && nfo.root == 'movie' && nfo.title != null)
                ? nfo.title!
                : entry.name;

        items.add(
          ScannedItemNode(
            mediaType: MediaType.video,
            subType: MediaSubType.videoSingle,
            title: displayTitle,
            relativePath: single.relativePath,
            fileSize: single.size,
            fileModifiedAt: single.modifiedAt,
            unitCount: 1,
            localArtworkPath: art?.relativePath,
            localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
            nfo: nfo,
            chapters: [
              ScannedChapterNode(
                title: displayTitle,
                relativePath: single.relativePath,
                containerType: ChapterContainerType.videoFile,
                sortIndex: 0,
                fileSize: single.size,
                fileModifiedAt: single.modifiedAt,
                localArtworkPath: art?.relativePath,
              ),
            ],
          ),
        );
        continue;
      }

      // Movie-series / anthology folder rule (e.g. a folder holding multiple distinct
      // movies dated across different years): split into individual `videoSingle` movies so
      // every film scrapes its own poster, rating, year & synopsis, and tag
      // `autoCollectionTitle` so the scanner groups them into a neat box-set.
      if (!hasSubVideoDirs &&
          isMovieSeriesFolder(
            sortedVideos.map((v) => v.file.name).toList(),
          )) {
        for (final vWrap in sortedVideos) {
          final v = vWrap.file;
          final base = p.basenameWithoutExtension(v.name);
          final nfo = await _readFirstNfo(io, topFolderSnap, ['$base.nfo']);
          final art = topFolderSnap.findImage([
            '$base-poster',
            '$base-thumb',
            base,
          ]);
          final displayTitle =
              (nfo != null && nfo.root == 'movie' && nfo.title != null)
                  ? nfo.title!
                  : base;
          items.add(
            ScannedItemNode(
              mediaType: MediaType.video,
              subType: MediaSubType.videoSingle,
              title: displayTitle,
              relativePath: v.relativePath,
              fileSize: v.size,
              fileModifiedAt: v.modifiedAt,
              unitCount: 1,
              localArtworkPath: art?.relativePath,
              localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
              nfo: nfo,
              autoCollectionTitle: entry.name,
              videoSeriesPath: entry.relativePath,
              videoSeriesRole: VideoSeriesRole.movie,
              chapters: [
                ScannedChapterNode(
                  title: displayTitle,
                  relativePath: v.relativePath,
                  containerType: ChapterContainerType.videoFile,
                  sortIndex: 0,
                  fileSize: v.size,
                  fileModifiedAt: v.modifiedAt,
                  localArtworkPath: art?.relativePath,
                ),
              ],
            ),
          );
        }
        continue;
      }

      items.addAll(await _buildSeriesWorks(io, entry, sortedVideos, snapshots));
    }
  }
  return items;
}

List<ResolvedEpisodeSlot> _videoSlots(String root, List<_VideoFile> files) {
  return resolveSeriesEpisodes(
    seriesRootRelPath: root,
    seriesTitleSeasonHint: cleanVideoTitleForScrape(p.posix.basename(root))
        .seasonHint,
    chapters: [
      for (final v in files)
        (
          relativePath: v.file.relativePath,
          title: p.posix.basenameWithoutExtension(v.file.name),
        ),
    ],
  );
}

final _genericSpinoff = RegExp(
  r'^(?:外[传傳]|前[传傳]|spin[ -]?offs?|side stor(?:y|ies)|gaiden)$',
  caseSensitive: false,
);
final _genericMovieFilename = RegExp(
  r'^(?:movie|film|feature|video|剧场版|劇場版|\d+)$',
  caseSensitive: false,
);

String? _spinoffDirectory(
  String root,
  _VideoFile video,
  ResolvedEpisodeSlot slot,
) {
  if (video.dir.relPath == root) return null;
  final segments = p.posix.relative(video.dir.relPath, from: root).split('/');
  for (var i = 0; i < segments.length; i++) {
    if (!parseSeasonAndEpisode('${segments[i]}/file').isSpinoff) continue;
    var end = i + 1;
    if (_genericSpinoff.hasMatch(segments[i]) && end < segments.length) {
      final next = parseSeasonAndEpisode('${segments[end]}/file');
      if (next.season == null && next.part == null && !next.isSpecial) end++;
    }
    return p.posix.joinAll([root, ...segments.take(end)]);
  }
  return slot.seasonName == null ? null : p.posix.join(root, segments.first);
}

Future<List<ScannedItemNode>> _buildSeriesWorks(
  _WalkIoAdapter io,
  MediaFsEntry root,
  List<_VideoFile> videos,
  Map<String, _DirSnapshot> snapshots,
) async {
  final slots = _videoSlots(root.relativePath, videos);
  final groups = <({String path, VideoSeriesRole role}), List<_VideoFile>>{};
  final directoryNfos = <String, NfoData?>{};
  final movieNfos = <String, NfoData>{};
  for (var i = 0; i < videos.length; i++) {
    final v = videos[i];
    final stem = p.posix.basenameWithoutExtension(v.file.name);
    final fileNfo = await _readFirstNfo(io, v.dir, ['$stem.nfo']);
    if (fileNfo?.root == 'movie') movieNfos[v.file.relativePath] = fileNfo!;
    final spin = _spinoffDirectory(root.relativePath, v, slots[i]);
    var movie = slots[i].isMovie || fileNfo?.root == 'movie';
    if (v.dir.relPath != root.relativePath) {
      if (!directoryNfos.containsKey(v.dir.relPath)) {
        directoryNfos[v.dir.relPath] = await _readFirstNfo(io, v.dir, [
          'tvshow.nfo',
          'movie.nfo',
        ]);
      }
      final nfo = directoryNfos[v.dir.relPath];
      movie |= nfo?.root == 'movie';
    }
    final key = movie
        ? (path: v.file.relativePath, role: VideoSeriesRole.movie)
        : spin != null
        ? (path: spin, role: VideoSeriesRole.spinoff)
        : (path: root.relativePath, role: VideoSeriesRole.main);
    groups.putIfAbsent(key, () => []).add(v);
  }
  final items = <ScannedItemNode>[];
  for (final group in groups.entries) {
    final files = group.value;
    final work = group.key;
    final movie = work.role == VideoSeriesRole.movie;
    final dir = movie ? files.single.dir : snapshots[work.path]!;
    final base = p.posix.basenameWithoutExtension(files.first.file.name);
    final ownMovieDir =
        movie &&
        dir.relPath != root.relativePath &&
        dir.entries
                .where(
                  (e) =>
                      !e.isDirectory &&
                      MediaConstants.isVideoExtension(p.extension(e.name)),
                )
                .length ==
            1;
    final nfo =
        movieNfos[work.path] ??
        await _readFirstNfo(io, dir, [
          if (movie) '$base.nfo' else 'tvshow.nfo',
          if (!movie || ownMovieDir) 'movie.nfo',
        ]);
    final art = dir.findImage([
      if (movie) ...['$base-poster', '$base-thumb', base],
      if (!movie || ownMovieDir) ...[
        ..._folderCoverBaseNames,
        'tvshow',
        'season-all-poster',
      ],
    ]);
    final folderTitle = cleanSubfolderSeasonLabel(
      p.posix.basename(dir.relPath),
    );
    final cleanedFileTitle = cleanVideoTitleForScrape(base).query;
    final title = movie && !_genericMovieFilename.hasMatch(cleanedFileTitle)
        ? cleanedFileTitle
        : _genericSpinoff.hasMatch(folderTitle) &&
              !_explicitEpisodeMarkerPattern.hasMatch(cleanedFileTitle) &&
              !_genericMovieFilename.hasMatch(cleanedFileTitle)
        ? cleanedFileTitle
        : folderTitle;
    final chapters = <ScannedChapterNode>[];
    final workSlots = groups.length == 1 && work.role == VideoSeriesRole.main
        ? slots
        : _videoSlots(work.path, files);
    var size = 0;
    var modified = work.role == VideoSeriesRole.main
        ? root.modifiedAt
        : files.first.file.modifiedAt;
    for (var i = 0; i < files.length; i++) {
      final v = files[i];
      final stem = p.posix.basenameWithoutExtension(v.file.name);
      final slot = workSlots[i];
      chapters.add(
        ScannedChapterNode(
          title: stem,
          relativePath: v.file.relativePath,
          containerType: ChapterContainerType.videoFile,
          sortIndex: i,
          fileSize: v.file.size,
          fileModifiedAt: v.file.modifiedAt,
          localArtworkPath: v.dir.findImage([
            '$stem-thumb',
            '$stem-poster',
            stem,
          ])?.relativePath,
          seasonNumber: movie ? null : slot.season,
          episodeNumber: movie ? null : slot.episode,
          seasonName: movie ? null : slot.seasonName,
        ),
      );
      size += v.file.size;
      if (modified.isBefore(v.file.modifiedAt)) modified = v.file.modifiedAt;
    }
    final related = groups.length > 1 || work.role != VideoSeriesRole.main;
    items.add(
      ScannedItemNode(
        mediaType: MediaType.video,
        subType: movie
            ? MediaSubType.videoSingle
            : MediaSubType.videoCollection,
        title:
            nfo?.title ??
            (work.role == VideoSeriesRole.main ? root.name : title),
        relativePath: work.path,
        fileSize: size,
        fileModifiedAt: modified,
        unitCount: chapters.length,
        chapters: chapters,
        nfo: nfo,
        localArtworkPath: art?.relativePath,
        localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
        videoSeriesPath: related ? root.relativePath : null,
        videoSeriesRole: related ? work.role : null,
      ),
    );
  }
  return items;
}

const List<String> _audioCoverBaseNames = [
  'cover',
  'front',
  'folder',
  'album',
  'poster',
  'default',
  'thumb',
];

NfoData? _audioTagToNfo(
  AudioTagMetadata? tag, {
  String? fallbackTitle,
  String? fallbackAlbum,
}) {
  if (tag == null) return null;
  final title = (tag.title != null && tag.title!.trim().isNotEmpty)
      ? tag.title!.trim()
      : fallbackTitle;
  final artist = (tag.artist != null && tag.artist!.trim().isNotEmpty)
      ? tag.artist!.trim()
      : ((tag.albumArtist != null && tag.albumArtist!.trim().isNotEmpty)
          ? tag.albumArtist!.trim()
          : null);
  final album = (tag.album != null && tag.album!.trim().isNotEmpty)
      ? tag.album!.trim()
      : fallbackAlbum;
  final orig = (album != null && album.isNotEmpty && album != title)
      ? album
      : null;
  final pub = (tag.genre != null && tag.genre!.trim().isNotEmpty)
      ? tag.genre!.trim()
      : ((tag.albumArtist != null &&
              tag.albumArtist!.trim().isNotEmpty &&
              tag.albumArtist!.trim() != artist)
          ? tag.albumArtist!.trim()
          : null);
  final plot = (tag.comment != null && tag.comment!.trim().isNotEmpty)
      ? tag.comment!.trim()
      : null;
  if (title == null &&
      orig == null &&
      artist == null &&
      pub == null &&
      tag.year == null &&
      plot == null) {
    return null;
  }
  return NfoData(
    root: 'audio',
    title: title,
    originalTitle: orig,
    author: artist,
    publisher: pub,
    year: tag.year,
    plot: plot,
  );
}

/// Returns `true` when [name] looks like a sequential partition/volume/disc/range
/// subfolder (e.g. `1-100`, `101-200`, `CD1`, `Disc 2`, `Part 1`, `Vol.2`,
/// `第1卷`, `第1-100集`, `上`, `下`, `番外`, `01`) rather than a standalone album
/// or work title.
bool isAudioPartitionFolderName(String name) {
  final t = name.trim();
  if (t.isEmpty) return false;

  // Numeric range: `1-100`, `001-100`, `101~200`, `1_100`, `1到100`, `1至100`
  if (RegExp(r'^\d{1,5}\s*[-~～_—–到至]\s*\d{1,5}(?:[集回章话期节话])?$')
      .hasMatch(t)) {
    return true;
  }
  // Pure sequence number: `01`, `02`, `1`, `2`
  if (RegExp(r'^\d{1,4}$').hasMatch(t)) {
    return true;
  }
  // English disc / part / volume / season / book / episode labels
  if (RegExp(
    r'^(?:cd|disc|disk|part|pt|vol(?:ume)?|book|season|s|ep|ch|chapter|side|bonus|extra|extras|sp|ova)[\s._-]*\d*(?:\s*[-~_]\s*\d+)?$',
    caseSensitive: false,
  ).hasMatch(t)) {
    return true;
  }
  // Chinese sequential volume / part / episode range labels:
  // `第一部`, `第2卷`, `第1-100集`, `第101-200回`, `卷一`, `部2`, `上`, `下`, `前篇`, `番外`
  if (RegExp(
    r'^(?:第\s*[0-9零一二三四五六七八九十百千万两]+(?:\s*[-~～到至]\s*[0-9零一二三四五六七八九十百千万两]+)?\s*[部卷季辑碟盘集回章话篇册期节]|'
    r'[卷部季辑碟盘]\s*[0-9零一二三四五六七八九十百千万两]+|'
    r'(?:上|中|下|前|后|正|外|番外|序|终|完结)(?:部|卷|篇|集|册)?)$',
  ).hasMatch(t)) {
    return true;
  }
  return false;
}

Future<ScannedItemNode> _buildAudioAlbumNode({
  required _WalkIoAdapter io,
  required List<({MediaFsEntry file, _DirSnapshot dir})> collected,
  required String albumRelativePath,
  required String fallbackTitle,
  required DateTime fallbackModifiedAt,
  required _DirSnapshot rootAlbumSnap,
  required String? subGroupPrefix,
}) async {
  final folderArt = rootAlbumSnap.findImage(_audioCoverBaseNames);
  final folderNfo = await _readFirstNfo(
    io,
    rootAlbumSnap,
    ['album.nfo', 'audiobook.nfo', '$fallbackTitle.nfo'],
  );

  final tagged = <({
    MediaFsEntry file,
    _DirSnapshot dir,
    AudioTagMetadata? tag,
    String? subGroup,
  })>[];
  var totalSize = 0;
  DateTime latestMod = fallbackModifiedAt;
  final artists = <String>[];
  final albumArtists = <String>[];
  final albumNames = <String>[];
  String? genre;
  int? year;
  String? comment;

  for (final itemRec in collected) {
    final f = itemRec.file;
    totalSize += f.size;
    if (f.modifiedAt.isAfter(latestMod)) latestMod = f.modifiedAt;
    final tag = await io.readAudioTags(f.relativePath);
    final relParent = itemRec.dir.relPath;
    String? subGroup;
    if (subGroupPrefix == null || subGroupPrefix.isEmpty) {
      subGroup = relParent.isNotEmpty ? relParent : '附赠 / 根目录';
    } else if (relParent.length > subGroupPrefix.length + 1 &&
        relParent.startsWith('$subGroupPrefix/')) {
      subGroup = relParent.substring(subGroupPrefix.length + 1);
    }
    tagged.add((file: f, dir: itemRec.dir, tag: tag, subGroup: subGroup));
    if (tag != null) {
      if (tag.artist != null && tag.artist!.trim().isNotEmpty) {
        artists.add(tag.artist!.trim());
      }
      if (tag.albumArtist != null && tag.albumArtist!.trim().isNotEmpty) {
        albumArtists.add(tag.albumArtist!.trim());
      }
      if (tag.album != null && tag.album!.trim().isNotEmpty) {
        albumNames.add(tag.album!.trim());
      }
      genre ??= (tag.genre != null && tag.genre!.trim().isNotEmpty)
          ? tag.genre!.trim()
          : null;
      year ??= tag.year;
      comment ??= (tag.comment != null && tag.comment!.trim().isNotEmpty)
          ? tag.comment!.trim()
          : null;
    }
  }

  tagged.sort((a, b) {
    final subCmp = naturalCompare(a.subGroup ?? '', b.subGroup ?? '');
    if (subCmp != 0) return subCmp;
    final discA = a.tag?.discNumber ?? 1;
    final discB = b.tag?.discNumber ?? 1;
    if (discA != discB) return discA.compareTo(discB);
    final trA = a.tag?.trackNumber;
    final trB = b.tag?.trackNumber;
    if (trA != null && trB != null && trA != trB) {
      return trA.compareTo(trB);
    }
    return naturalCompare(a.file.name, b.file.name);
  });

  final chapters = <ScannedChapterNode>[];
  for (var i = 0; i < tagged.length; i++) {
    final rec = tagged[i];
    final base = p.basenameWithoutExtension(rec.file.name);
    final chTitle =
        (rec.tag?.title != null && rec.tag!.title!.trim().isNotEmpty)
            ? rec.tag!.title!.trim()
            : base;
    final chArt = rec.dir.findImage(['$base-cover', '$base-thumb', base]);
    chapters.add(
      ScannedChapterNode(
        title: chTitle,
        relativePath: rec.file.relativePath,
        containerType: ChapterContainerType.audioFile,
        sortIndex: i,
        fileSize: rec.file.size,
        fileModifiedAt: rec.file.modifiedAt,
        pageCount: rec.tag?.durationSec ?? 0,
        localArtworkPath: chArt?.relativePath,
        seasonNumber: rec.tag?.discNumber,
        episodeNumber: rec.tag?.trackNumber ?? (i + 1),
        seasonName: rec.subGroup,
        summary: rec.tag?.artist,
      ),
    );
  }

  final uniqueAlbumArtists = albumArtists.toSet().toList();
  final uniqueArtists = artists.toSet().toList();
  String? resolvedAuthor;
  if (uniqueAlbumArtists.isNotEmpty) {
    resolvedAuthor = uniqueAlbumArtists.take(3).join(' / ');
  } else if (uniqueArtists.isNotEmpty) {
    resolvedAuthor = uniqueArtists.length <= 3
        ? uniqueArtists.join(' / ')
        : '${uniqueArtists.take(2).join(' / ')} 等';
  }

  final sharedAlbumTag = albumNames.isNotEmpty ? albumNames.first : null;
  final displayTitle =
      (folderNfo?.title != null && folderNfo!.title!.trim().isNotEmpty)
          ? folderNfo.title!.trim()
          : fallbackTitle;
  final albumMeta = folderNfo ??
      NfoData(
        root: 'audio_album',
        title: displayTitle,
        originalTitle:
            (sharedAlbumTag != null && sharedAlbumTag != displayTitle)
                ? sharedAlbumTag
                : null,
        author: resolvedAuthor,
        publisher: genre,
        year: year,
        plot: comment,
      );

  final resolvedArt = folderArt ??
      tagged
          .map((t) => t.dir.findImage(_audioCoverBaseNames))
          .whereType<MediaFsEntry>()
          .firstOrNull ??
      rootAlbumSnap.entries
          .where(
            (e) =>
                !e.isDirectory &&
                MediaConstants.isImageExtension(p.extension(e.name)),
          )
          .firstOrNull;

  return ScannedItemNode(
    mediaType: MediaType.audio,
    subType: MediaSubType.audioAlbum,
    title: displayTitle,
    relativePath: albumRelativePath,
    fileSize: totalSize,
    fileModifiedAt: latestMod,
    unitCount: chapters.length,
    localArtworkPath: resolvedArt?.relativePath,
    localArtworkModifiedMs: resolvedArt?.modifiedAt.millisecondsSinceEpoch,
    nfo: albumMeta,
    chapters: chapters,
  );
}

Future<List<ScannedItemNode>> _walkAudios(
  _WalkIoAdapter io,
  List<String> failedDirs,
) async {
  final rootList = await io.listDir('', failedDirs);
  if (rootList == null) return const [];
  final rootDir = _DirSnapshot('', rootList);
  final topEntries = sortedNaturally(rootList, (e) => e.name);
  final items = <ScannedItemNode>[];

  Future<void> collectNested(
    _DirSnapshot dirSnap,
    int depth,
    List<({MediaFsEntry file, _DirSnapshot dir})> out,
  ) async {
    if (depth > _maxWalkDepth) return;
    for (final child in dirSnap.entries) {
      if (!child.isDirectory &&
          MediaConstants.isAudioExtension(p.extension(child.name))) {
        out.add((file: child, dir: dirSnap));
      }
    }
    final subDirs = sortedNaturally(
      dirSnap.entries.where((e) => e.isDirectory),
      (e) => e.name,
    );
    for (final sub in subDirs) {
      final subList = await io.listDir(sub.relativePath, failedDirs);
      if (subList == null) continue;
      await collectNested(_DirSnapshot(sub.relativePath, subList), depth + 1, out);
    }
  }

  final rootAudioFiles = <MediaFsEntry>[];
  final folderBuckets = <({
    MediaFsEntry entry,
    _DirSnapshot snap,
    List<({MediaFsEntry file, _DirSnapshot dir})> files,
  })>[];

  for (final entry in topEntries) {
    if (!entry.isDirectory) {
      if (MediaConstants.isAudioExtension(p.extension(entry.name))) {
        rootAudioFiles.add(entry);
      }
    } else {
      final topFolderList = await io.listDir(entry.relativePath, failedDirs);
      if (topFolderList == null) continue;
      final topFolderSnap = _DirSnapshot(entry.relativePath, topFolderList);
      final collected = <({MediaFsEntry file, _DirSnapshot dir})>[];
      await collectNested(topFolderSnap, 1, collected);
      if (collected.isNotEmpty) {
        folderBuckets.add((entry: entry, snap: topFolderSnap, files: collected));
      }
    }
  }

  // Detect when the mounted audio source root itself is a single multi-part
  // audiobook / multi-disc album:
  // (A) Partition-named subfolders (e.g. `1-100`, `101-200`, ..., `2001-2059`,
  //     `CD1`/`CD2`, `第一部`/`第二部`): merge even when the root directory also
  //     contains bonus/OST/special audio tracks (placed into `附赠 / 根目录`),
  //     provided the subfolders hold the majority of tracks.
  // (B) Non-partition subfolder names: only merge when root has no unrelated
  //     loose audio singles AND every subfolder's tracks share the exact same
  //     embedded Album tag.
  if (folderBuckets.length >= 2) {
    final partitionHits = folderBuckets
        .where((b) => isAudioPartitionFolderName(b.entry.name))
        .length;
    final totalSubfolderTracks =
        folderBuckets.fold<int>(0, (sum, b) => sum + b.files.length);
    var shouldMergeRoot = partitionHits >= 2 &&
        (partitionHits / folderBuckets.length) >= 0.75 &&
        rootAudioFiles.length <= totalSubfolderTracks;

    if (!shouldMergeRoot && rootAudioFiles.isEmpty) {
      // Secondary signal: check whether the first track in every subfolder
      // shares the exact same non-empty embedded Album tag.
      final sampleAlbums = <String>{};
      var allHaveAlbumTag = true;
      for (final b in folderBuckets) {
        final firstTag = await io.readAudioTags(b.files.first.file.relativePath);
        final alb = firstTag?.album?.trim() ?? '';
        if (alb.isEmpty) {
          allHaveAlbumTag = false;
          break;
        }
        sampleAlbums.add(alb.toLowerCase());
        if (sampleAlbums.length > 1) {
          allHaveAlbumTag = false;
          break;
        }
      }
      if (allHaveAlbumTag && sampleAlbums.length == 1) {
        shouldMergeRoot = true;
      }
    }

    if (shouldMergeRoot) {
      final allCollected = <({MediaFsEntry file, _DirSnapshot dir})>[
        for (final b in folderBuckets) ...b.files,
        for (final rf in rootAudioFiles) (file: rf, dir: rootDir),
      ];
      DateTime latestRootMod = folderBuckets
          .map((b) => b.entry.modifiedAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      for (final rf in rootAudioFiles) {
        if (rf.modifiedAt.isAfter(latestRootMod)) {
          latestRootMod = rf.modifiedAt;
        }
      }
      items.add(
        await _buildAudioAlbumNode(
          io: io,
          collected: allCollected,
          albumRelativePath: '.',
          fallbackTitle: io.rootDisplayName,
          fallbackModifiedAt: latestRootMod,
          rootAlbumSnap: rootDir,
          subGroupPrefix: null,
        ),
      );
      return items;
    }
  }

  // Standard library layout: root loose tracks are singles, each top-level
  // subfolder is its own standalone single or multi-track album/audiobook.
  for (final entry in rootAudioFiles) {
    final base = p.basenameWithoutExtension(entry.name);
    final tag = await io.readAudioTags(entry.relativePath);
    final art =
        rootDir.findImage(['$base-cover', '$base-poster', '$base-thumb', base]);
    final displayTitle =
        (tag?.title != null && tag!.title!.trim().isNotEmpty)
            ? tag.title!.trim()
            : base;
    final nfo = _audioTagToNfo(tag, fallbackTitle: displayTitle);

    items.add(
      ScannedItemNode(
        mediaType: MediaType.audio,
        subType: MediaSubType.audioSingle,
        title: displayTitle,
        relativePath: entry.relativePath,
        fileSize: entry.size,
        fileModifiedAt: entry.modifiedAt,
        unitCount: tag?.durationSec ?? 0,
        localArtworkPath: art?.relativePath,
        localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
        nfo: nfo,
        chapters: [
          ScannedChapterNode(
            title: displayTitle,
            relativePath: entry.relativePath,
            containerType: ChapterContainerType.audioFile,
            sortIndex: 0,
            fileSize: entry.size,
            fileModifiedAt: entry.modifiedAt,
            pageCount: tag?.durationSec ?? 0,
            localArtworkPath: art?.relativePath,
            seasonNumber: tag?.discNumber,
            episodeNumber: tag?.trackNumber,
            summary: tag?.artist,
          ),
        ],
      ),
    );
  }

  for (final bucket in folderBuckets) {
    final entry = bucket.entry;
    final topFolderSnap = bucket.snap;
    final collected = bucket.files;

    if (collected.length == 1) {
      final folderArt = topFolderSnap.findImage(_audioCoverBaseNames);
      final folderNfo = await _readFirstNfo(
        io,
        topFolderSnap,
        ['album.nfo', 'audiobook.nfo', '${entry.name}.nfo'],
      );
      final single = collected.first;
      final base = p.basenameWithoutExtension(single.file.name);
      final tag = await io.readAudioTags(single.file.relativePath);
      final art = folderArt ??
          single.dir.findImage(
            ['$base-cover', '$base-poster', base, ..._audioCoverBaseNames],
          );
      final displayTitle =
          (folderNfo?.title != null && folderNfo!.title!.trim().isNotEmpty)
              ? folderNfo.title!.trim()
              : ((tag?.title != null && tag!.title!.trim().isNotEmpty)
                  ? tag.title!.trim()
                  : base);
      final nfo = folderNfo ?? _audioTagToNfo(tag, fallbackTitle: displayTitle);

      items.add(
        ScannedItemNode(
          mediaType: MediaType.audio,
          subType: MediaSubType.audioSingle,
          title: displayTitle,
          relativePath: single.file.relativePath,
          fileSize: single.file.size,
          fileModifiedAt: single.file.modifiedAt,
          unitCount: tag?.durationSec ?? 0,
          localArtworkPath: art?.relativePath,
          localArtworkModifiedMs: art?.modifiedAt.millisecondsSinceEpoch,
          nfo: nfo,
          chapters: [
            ScannedChapterNode(
              title: displayTitle,
              relativePath: single.file.relativePath,
              containerType: ChapterContainerType.audioFile,
              sortIndex: 0,
              fileSize: single.file.size,
              fileModifiedAt: single.file.modifiedAt,
              pageCount: tag?.durationSec ?? 0,
              localArtworkPath: art?.relativePath,
              seasonNumber: tag?.discNumber,
              episodeNumber: tag?.trackNumber,
              summary: tag?.artist,
            ),
          ],
        ),
      );
      continue;
    }

    items.add(
      await _buildAudioAlbumNode(
        io: io,
        collected: collected,
        albumRelativePath: entry.relativePath,
        fallbackTitle: entry.name,
        fallbackModifiedAt: entry.modifiedAt,
        rootAlbumSnap: topFolderSnap,
        subGroupPrefix: entry.relativePath,
      ),
    );
  }
  return items;
}

class _CoverWorkItem {
  const _CoverWorkItem({
    required this.itemUuid,
    required this.node,
    required this.existingCoverKey,
    required this.fileChanged,
  });

  final String itemUuid;
  final ScannedItemNode node;
  final String? existingCoverKey;
  final bool fileChanged;
}

class _EpisodeCoverWorkItem {
  const _EpisodeCoverWorkItem({
    required this.chapterUuid,
    required this.node,
    required this.existingCoverKey,
  });

  final String chapterUuid;
  final ScannedChapterNode node;
  final String? existingCoverKey;
}

/// Incremental library scanner featuring:
/// - Background [Isolate] filesystem walking & `.nfo` parsing for local disks
/// - Root-unreadable abort & unreadable-subfolder index protection
/// - Signature-based move/rename matching (`planSourceScan`) preserving UUIDs,
///   reading progress, bookmarks, and book collections
/// - Single Drift transaction + `batch` index commits
/// - Sidecar poster/artwork priority (`poster`, `cover`, `folder`, `<name>-thumb`)
///   and background-isolate JPEG thumbnail resizing
class MediaLibraryScanner implements LibraryScanService {
  MediaLibraryScanner({
    required this._db,
    required this._fileSource,
    required this._coverStorage,
    required this._videoThumbnailExtractor,
    required this._sourceRepository,
    this.groupingChange,
    int coverConcurrency = 4,
  }) : _coverConcurrency = coverConcurrency.clamp(1, 8);

  final AppDatabase _db;
  final MediaFileSource _fileSource;
  final CoverStorageService _coverStorage;
  final VideoThumbnailExtractor _videoThumbnailExtractor;
  final MediaSourceRepository _sourceRepository;
  final VideoGroupingChange? groupingChange;
  final int _coverConcurrency;
  final Uuid _uuid = const Uuid();
  Future<void> _pdfExtractSerial = Future<void>.value();

  static const int _coverBatchFlushThreshold = 24;

  /// Serializes native PDFium page renders so parallel cover workers never
  /// contend inside PDFium while images/ZIP/EPUB/MOBI/Win32 thumbnails run in parallel.
  Future<T> _runPdfSerialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _pdfExtractSerial = _pdfExtractSerial.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  @override
  Future<ScanResult> scanAllSources({
    MediaType? filterType,
    void Function(ScanProgressUpdate progress)? onProgress,
  }) async {
    final sources = await _sourceRepository.getActiveSources();
    final filtered = [
      for (final s in sources)
        if (filterType == null || s.mediaType == filterType) s,
    ];
    final multiSource = filtered.length > 1;
    var total = const ScanResult();
    for (final s in filtered) {
      final res = await scanSource(s.uuid, onProgress: onProgress);
      final prefixedFailed = multiSource
          ? [for (final d in res.failedDirs) '${s.name}/$d']
          : res.failedDirs;
      final sourceErrs = <String>[
        ...res.sourceErrors,
        if (res.rootError != null) '${s.name}: ${res.rootError}',
      ];
      total = total +
          ScanResult(
            added: res.added,
            updated: res.updated,
            removed: res.removed,
            moved: res.moved,
            skippedDuplicates: res.skippedDuplicates,
            failedDirs: prefixedFailed,
            rootError: res.rootError,
            sourceErrors: sourceErrs,
          );
    }
    return total;
  }

  @override
  Future<ScanResult> scanSource(
    String sourceUuid, {
    void Function(ScanProgressUpdate progress)? onProgress,
  }) async {
    final source = await _sourceRepository.getByUuid(sourceUuid);
    if (source == null || source.isDeleted) return const ScanResult();

    onProgress?.call(
      ScanProgressUpdate(
        phase: ScanPhase.walking,
        sourceUuid: source.uuid,
        sourceName: source.name,
      ),
    );

    final now = DateTime.now().toUtc();
    final SourceWalkResult walkResult;
    try {
      walkResult = _fileSource is LocalMediaFileSource
          ? await Isolate.run(
              () => _walkLocalDiskOnIsolate(
                source.rootPath,
                source.mediaType,
                source.excludedSubdirs,
                source.mediaType == MediaType.video ? const [] : source.excludedItems,
                source.isSingleFileSource,
                source.includedFiles,
              ),
            )
          : await _walkWithAdapter(
              _FileSourceWalkAdapter(
                _fileSource,
                source.rootPath,
                source.excludedSubdirs,
                excludedItems: source.mediaType == MediaType.video ? const [] : source.excludedItems,
                isSingleFileSource: source.isSingleFileSource,
                includedFiles: source.includedFiles,
              ),
              source.mediaType,
            );
    } catch (e) {
      final errText = '$e';
      await _sourceRepository.updateLastScanned(
        source.uuid,
        now,
        error: errText,
      );
      return ScanResult(rootError: errText);
    }

    if (walkResult.rootError != null) {
      // Never wipe indexed items or reading progress when the root is offline!
      await _sourceRepository.updateLastScanned(
        source.uuid,
        now,
        error: walkResult.rootError,
      );
      return ScanResult(rootError: walkResult.rootError);
    }

    onProgress?.call(
      ScanProgressUpdate(
        phase: ScanPhase.indexing,
        sourceUuid: source.uuid,
        sourceName: source.name,
        total: walkResult.items.length,
      ),
    );

    final result = await _reconcileSource(
      source,
      walkResult,
      now,
      onProgress: onProgress,
    );
    final skippedWarning = walkResult.failedDirs.isEmpty
        ? null
        : '已跳过 ${walkResult.failedDirs.length} 个无法读取的子目录：\n'
            '${walkResult.failedDirs.take(20).join('\n')}'
            '${walkResult.failedDirs.length > 20 ? '\n…等共 ${walkResult.failedDirs.length} 个目录' : ''}';
    await _sourceRepository.updateLastScanned(
      source.uuid,
      now,
      error: skippedWarning,
    );
    return result;
  }

  String _canonicalNativePath(String rootPath, String relativePath) {
    final resolved = _fileSource.resolveNativePath(rootPath, relativePath);
    return p.normalize(resolved).replaceAll('\\', '/').toLowerCase();
  }

  Future<bool> _nativeTargetExists(String rootPath, String relativePath) async {
    if (_fileSource is! LocalMediaFileSource) return true;
    final nativePath = _fileSource.resolveNativePath(rootPath, relativePath);
    return File(nativePath).existsSync() || Directory(nativePath).existsSync();
  }

  Future<bool> _sameFastFileFingerprint({
    required String rootA,
    required String relA,
    required String rootB,
    required String relB,
    required int size,
  }) async {
    if (size < 1024) return false;
    RandomAccessByteSource? srcA;
    RandomAccessByteSource? srcB;
    try {
      srcA = await _fileSource.openRandomAccess(rootA, relA);
      srcB = await _fileSource.openRandomAccess(rootB, relB);
      if (srcA.length != srcB.length || srcA.length <= 0) return false;
      final sampleLen = math.min(16384, srcA.length);
      final headA = await srcA.readRange(0, sampleLen);
      final headB = await srcB.readRange(0, sampleLen);
      const eq = ListEquality<int>();
      if (!eq.equals(headA, headB)) return false;
      if (srcA.length > sampleLen) {
        final tailOffset = math.max(0, srcA.length - sampleLen);
        final tailA = await srcA.readRange(tailOffset, sampleLen);
        final tailB = await srcB.readRange(tailOffset, sampleLen);
        if (!eq.equals(tailA, tailB)) return false;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      await srcA?.close();
      await srcB?.close();
    }
  }

  /// Cross-source duplicate prevention & cross-source move re-homing:
  /// - Filters out discovered nodes that already exist in another active source
  ///   of the same [MediaType] (same canonical path, same content signature, or
  ///   identical head+tail byte fingerprint for copied files with changed mtime).
  /// - If a file was MOVED from another source to [source] (its old path in the
  ///   other source no longer exists on disk, or was soft-deleted), seamlessly
  ///   re-homes the existing item row into [source] so `uuid`, reading progress,
  ///   bookmarks, and collections are preserved!
  Future<
      ({
        List<ScannedItemNode> filteredItems,
        int skippedDuplicates,
        List<MediaItemsTableData> rehomedRows,
      })> _deduplicateAndRehomeAcrossSources({
    required MediaSource source,
    required List<MediaItemsTableData> currentExisting,
    required List<ScannedItemNode> discovered,
    required int nowMs,
  }) async {
    if (discovered.isEmpty) {
      return (
        filteredItems: discovered,
        skippedDuplicates: 0,
        rehomedRows: const <MediaItemsTableData>[],
      );
    }

    final allSources = await _sourceRepository.getActiveSources();
    final otherSources = {
      for (final s in allSources)
        if (s.uuid != source.uuid && s.mediaType == source.mediaType) s.uuid: s,
    };
    if (otherSources.isEmpty) {
      return (
        filteredItems: discovered,
        skippedDuplicates: 0,
        rehomedRows: const <MediaItemsTableData>[],
      );
    }

    final otherSourceIds = otherSources.keys.toList();
    final otherRows = await (_db.select(_db.mediaItemsTable)
          ..where(
            (t) =>
                t.sourceUuid.isIn(otherSourceIds) &
                t.mediaType.equals(source.mediaType.value),
          ))
        .get();
    if (otherRows.isEmpty) {
      return (
        filteredItems: discovered,
        skippedDuplicates: 0,
        rehomedRows: const <MediaItemsTableData>[],
      );
    }

    final activeOtherByCanonical = <String, MediaItemsTableData>{};
    final activeOtherBySig = <String, List<MediaItemsTableData>>{};
    final activeOtherBySizeName = <String, List<MediaItemsTableData>>{};
    final deletedOtherBySig = <String, List<MediaItemsTableData>>{};

    for (final row in otherRows) {
      final otherSrc = otherSources[row.sourceUuid];
      if (otherSrc == null) continue;
      final sig = computeItemSignature(
        row.subType,
        row.fileSize,
        row.fileModifiedAt,
        row.unitCount,
      );
      if (row.isDeleted) {
        if (sig != null) {
          deletedOtherBySig.putIfAbsent(sig, () => []).add(row);
        }
        continue;
      }
      final canon = _canonicalNativePath(otherSrc.rootPath, row.relativePath);
      activeOtherByCanonical.putIfAbsent(canon, () => row);
      if (sig != null) {
        activeOtherBySig.putIfAbsent(sig, () => []).add(row);
      }
      if (row.fileSize >= 1024 &&
          row.subType != MediaSubType.comicSeries.value &&
          row.subType != MediaSubType.videoCollection.value) {
        final leaf =
            p.posix.basename(row.relativePath.replaceAll('\\', '/')).toLowerCase();
        final szKey = '${row.subType}:${row.fileSize}:$leaf';
        activeOtherBySizeName.putIfAbsent(szKey, () => []).add(row);
      }
    }

    final currentActiveByPath = <String, MediaItemsTableData>{
      for (final r in currentExisting)
        if (!r.isDeleted)
          r.relativePath.replaceAll('\\', '/').toLowerCase(): r,
    };

    // Load reading progress existence for deterministic tie-breaking if both
    // sources already indexed the same file prior to v2.3.0.
    Set<String>? progressItemUuids;
    Future<bool> otherWinsTieBreak(
      MediaItemsTableData currentRow,
      MediaItemsTableData otherRow,
    ) async {
      progressItemUuids ??= {
        for (final pRow in await (_db.select(_db.readingProgressTable)
              ..where((t) => t.isDeleted.equals(false)))
            .get())
          pRow.mediaItemUuid,
      };
      final curHasProg = progressItemUuids!.contains(currentRow.uuid);
      final othHasProg = progressItemUuids!.contains(otherRow.uuid);
      if (curHasProg != othHasProg) return othHasProg;
      if (otherRow.createdAt != currentRow.createdAt) {
        return otherRow.createdAt < currentRow.createdAt;
      }
      return otherRow.uuid.compareTo(currentRow.uuid) < 0;
    }

    final filtered = <ScannedItemNode>[];
    final rehomedRows = <MediaItemsTableData>[];
    final claimedRehomeUuids = <String>{};
    var skippedDuplicates = 0;

    for (final node in discovered) {
      final normRel = node.relativePath.replaceAll('\\', '/').toLowerCase();
      final existingInCurrent = currentActiveByPath[normRel];
      final nodeCanon = _canonicalNativePath(source.rootPath, node.relativePath);
      final nodeSig = computeItemSignature(
        node.subType.value,
        node.fileSize,
        node.fileModifiedAt.millisecondsSinceEpoch,
        node.unitCount,
      );

      // 1. Check exact canonical native path overlap across sources.
      MediaItemsTableData? duplicateOther = activeOtherByCanonical[nodeCanon];
      var otherStillExists = duplicateOther != null;

      // 2. Check exact content signature across other active sources.
      if (duplicateOther == null && nodeSig != null) {
        final candidates = activeOtherBySig[nodeSig];
        if (candidates != null && candidates.isNotEmpty) {
          for (final cand in candidates) {
            if (claimedRehomeUuids.contains(cand.uuid)) continue;
            final candSrc = otherSources[cand.sourceUuid];
            if (candSrc == null) continue;
            final exists =
                await _nativeTargetExists(candSrc.rootPath, cand.relativePath);
            if (exists) {
              duplicateOther = cand;
              otherStillExists = true;
              break;
            } else if (existingInCurrent == null) {
              // Original in the other source vanished -> file moved across sources!
              duplicateOther = cand;
              otherStillExists = false;
              break;
            }
          }
        }
      }

      // 3. Check copied file with altered mtime via fast head+tail byte comparison.
      if (duplicateOther == null &&
          node.fileSize >= 1024 &&
          node.subType != MediaSubType.comicSeries &&
          node.subType != MediaSubType.videoCollection) {
        final leaf = p.posix
            .basename(node.relativePath.replaceAll('\\', '/'))
            .toLowerCase();
        final szKey = '${node.subType.value}:${node.fileSize}:$leaf';
        final candidates = activeOtherBySizeName[szKey];
        if (candidates != null && candidates.isNotEmpty) {
          for (final cand in candidates) {
            final candSrc = otherSources[cand.sourceUuid];
            if (candSrc == null) continue;
            final exists =
                await _nativeTargetExists(candSrc.rootPath, cand.relativePath);
            if (!exists) continue;
            final sameBytes = await _sameFastFileFingerprint(
              rootA: source.rootPath,
              relA: node.relativePath,
              rootB: candSrc.rootPath,
              relB: cand.relativePath,
              size: node.fileSize,
            );
            if (sameBytes) {
              duplicateOther = cand;
              otherStillExists = true;
              break;
            }
          }
        }
      }

      if (duplicateOther != null) {
        if (otherStillExists) {
          if (existingInCurrent == null) {
            // Brand-new duplicate in this source -> skip cleanly.
            skippedDuplicates++;
            continue;
          }
          // Already existed in both sources -> deterministic tie-break so
          // exactly one copy survives across both sources.
          if (await otherWinsTieBreak(existingInCurrent, duplicateOther)) {
            skippedDuplicates++;
            continue;
          }
        } else if (existingInCurrent == null) {
          // Cross-source move detected! Re-home the vanished row into `source`.
          claimedRehomeUuids.add(duplicateOther.uuid);
          await (_db.update(_db.mediaItemsTable)
                ..where((t) => t.uuid.equals(duplicateOther!.uuid)))
              .write(
            MediaItemsTableCompanion(
              sourceUuid: Value(source.uuid),
              relativePath: Value(node.relativePath),
              updatedAt: Value(nowMs),
              isDeleted: const Value(false),
            ),
          );
          rehomedRows.add(
            duplicateOther.copyWith(
              sourceUuid: source.uuid,
              relativePath: node.relativePath,
              isDeleted: false,
            ),
          );
          filtered.add(node);
          continue;
        }
      }

      // 4. Cross-source move when the old source was ALREADY scanned & soft-deleted.
      if (existingInCurrent == null && nodeSig != null) {
        final delCands = deletedOtherBySig[nodeSig]
            ?.where((r) => !claimedRehomeUuids.contains(r.uuid))
            .toList();
        if (delCands != null && delCands.length == 1) {
          final movedRow = delCands.single;
          claimedRehomeUuids.add(movedRow.uuid);
          await (_db.update(_db.mediaItemsTable)
                ..where((t) => t.uuid.equals(movedRow.uuid)))
              .write(
            MediaItemsTableCompanion(
              sourceUuid: Value(source.uuid),
              relativePath: Value(node.relativePath),
              updatedAt: Value(nowMs),
              isDeleted: const Value(false),
            ),
          );
          rehomedRows.add(
            movedRow.copyWith(
              sourceUuid: source.uuid,
              relativePath: node.relativePath,
              isDeleted: false,
            ),
          );
        }
      }

      filtered.add(node);
    }

    return (
      filteredItems: filtered,
      skippedDuplicates: skippedDuplicates,
      rehomedRows: rehomedRows,
    );
  }

  Future<ScanResult> _reconcileSource(
    MediaSource source,
    SourceWalkResult walk,
    DateTime now, {
    void Function(ScanProgressUpdate progress)? onProgress,
  }) async {
    final nowMs = now.millisecondsSinceEpoch;
    final initialExisting = await (_db.select(_db.mediaItemsTable)
          ..where((t) => t.sourceUuid.equals(source.uuid)))
        .get();

    // A partial tree can make a surviving spin-off look like the main series.
    // Reconcile these families only after their full directory can be read.
    final incompleteSeries = source.mediaType == MediaType.video
        ? walk.failedDirs
              .map((dir) => dir.split('/').first.toLowerCase())
              .toSet()
        : const <String>{};
    final excludedLegacySeries = [
      for (final item in initialExisting)
        if (item.subType == MediaSubType.videoCollection.value &&
            item.videoSeriesRole == null &&
            isExactExcludedItemPath(item.relativePath, source.excludedItems))
          item.relativePath,
    ];
    final change = groupingChange;
    final grouping = source.mediaType == MediaType.video
        ? await VideoGrouping.load(_db, source.uuid)
        : null;
    // A locked work may span multiple top-level folders. Defer its scan
    // when any of those folders is unreadable to avoid a partial merge.
    if (walk.failedDirs.isNotEmpty && (change != null ||
        grouping?.files.keys.any((file) => incompleteSeries.contains(file.split('/').first)) == true)) {
      return ScanResult(failedDirs: walk.failedDirs);
    }
    final resetFiles = <String>{
      if (change != null && change.reset)
        for (final entry in grouping!.files.entries)
          if (entry.value.series == change.series) entry.key,
    };
    // Preload all chapters belonging to existing items of this source in one query.

    final chaptersByItem = <String, List<MediaChaptersTableData>>{};
    Future<void> loadChapters(List<String> existingItemIds) async {
      for (final slice in existingItemIds.slices(500)) {
        final chRows = await (_db.select(
          _db.mediaChaptersTable,
        )..where((t) => t.mediaItemUuid.isIn(slice))).get();
        for (final ch in chRows) {
          chaptersByItem.putIfAbsent(ch.mediaItemUuid, () => []).add(ch);
        }
      }
    }

    await loadChapters([for (final r in initialExisting) r.uuid]);
    if (change != null) grouping!.edit(change, walk.items);
    if (grouping != null && walk.failedDirs.isEmpty && change?.lock != false) {
      await grouping.reconcilePaths(
        _fileSource,
        source.rootPath,
        walk.items,
        chaptersByItem.values.expand((v) => v),
      );
    }
    final grouped = grouping?.apply(walk.items) ?? walk.items;
    final nonExcludedDiscovered = [
      for (final node in grouped)
        if (!incompleteSeries.contains(
              node.relativePath.split('/').first.toLowerCase(),
            ) &&
            !isExactExcludedItemPath(node.relativePath, source.excludedItems) &&
            (node.videoSeriesPath == null ||
                !isExactExcludedItemPath(
                  node.videoSeriesPath!,
                  excludedLegacySeries,
                )))
          node,
    ];

    final dedup = await _deduplicateAndRehomeAcrossSources(
      source: source,
      currentExisting: initialExisting,
      discovered: nonExcludedDiscovered,
      nowMs: nowMs,
    );
    final existingItems = [...initialExisting, ...dedup.rehomedRows];

    final isFirstScan = source.lastScannedAt == null && existingItems.isEmpty;
    final plan = planSourceScan(
      existing: existingItems,
      discovered: dedup.filteredItems,
      failedDirs: [...walk.failedDirs, ...incompleteSeries],
      renamed: grouping?.renamed ?? const {},
    );

    await loadChapters([for (final r in dedup.rehomedRows) r.uuid]);

    var updatedCount = 0;
    final coverQueue = <_CoverWorkItem>[];
    final episodeCoverQueue = <_EpisodeCoverWorkItem>[];

    final itemsToInsert = <MediaItemsTableCompanion>[];
    final itemsToUpdate = <(String, MediaItemsTableCompanion)>[];
    final chaptersToInsert = <MediaChaptersTableCompanion>[];
    final chaptersToUpdate = <(String, MediaChaptersTableCompanion)>[];
    final chaptersToSoftDelete = <String>[];
    final autoCollectionGroups = <String, List<String>>{};

    final itemIds = {
      for (final item in plan.items)
        item.node: item.existing?.uuid ?? _uuid.v4(),
    };
    final split = planVideoSeriesMigration(
      plan.items,
      itemIds,
      existingItems,
      chaptersByItem,
    );

    for (final planned in plan.items) {
      final node = planned.node;
      final existing = planned.existing;
      final itemUuid = itemIds[node]!;
      final modMs = node.fileModifiedAt.millisecondsSinceEpoch;
      final nfo = node.nfo;

      if (node.autoCollectionTitle != null &&
          node.autoCollectionTitle!.trim().isNotEmpty) {
        autoCollectionGroups
            .putIfAbsent(node.autoCollectionTitle!.trim(), () => [])
            .add(itemUuid);
      }

      final fileChanged = existing == null ||
          existing.isDeleted ||
          existing.fileSize != node.fileSize ||
          existing.fileModifiedAt != modMs ||
          existing.unitCount != node.unitCount;

      if (existing == null) {
        final addedMs = isFirstScan && modMs > 0 ? math.min(nowMs, modMs) : nowMs;
        itemsToInsert.add(
          MediaItemsTableCompanion.insert(
            uuid: itemUuid,
            sourceUuid: source.uuid,
            mediaType: node.mediaType.value,
            subType: node.subType.value,
            title: node.title,
            relativePath: node.relativePath,
            fileSize: Value(node.fileSize),
            fileModifiedAt: modMs,
            unitCount: Value(node.unitCount),
            videoSeriesPath: Value(node.videoSeriesPath),
            videoSeriesRole: Value(node.videoSeriesRole?.name),
            shelfStatus: Value(split.inheritedStatus[itemUuid] ?? 'unread'),
            year: Value(nfo?.year),
            rating: Value(nfo?.rating),
            summary: Value(nfo?.plot),
            originalTitle: Value(nfo?.originalTitle),
            author: Value(nfo?.author),
            publisher: Value(nfo?.publisher),
            createdAt: addedMs,
            updatedAt: nowMs,
          ),
        );
      } else {
        // Preserve previously extracted PDF pageCount if the PDF file did not change.
        final preservedUnitCount = (node.subType == MediaSubType.pdf &&
                !fileChanged &&
                existing.unitCount > 0)
            ? existing.unitCount
            : node.unitCount;

        // Preserve online-scraped video metadata (TMDB / Bangumi) when no
        // local `.nfo` file exists, so incremental rescans never wipe scraped
        // titles, years, ratings, or synopses.
        final hasScrapedVideoMeta = node.mediaType == MediaType.video &&
            nfo == null &&
            (existing.summary != null ||
                existing.rating != null ||
                existing.year != null ||
                existing.originalTitle != null ||
                (existing.coverCacheKey?.startsWith('video_poster_') ?? false));

        // Respect per-field manual edits locked by the user (title, author,
        // summary) so subsequent rescans NEVER overwrite user overrides, even
        // when embedded EPUB/MOBI/ComicInfo or sidecar `.nfo` data exists.
        final userLocked = decodeUserEditedFields(existing.userEditedFields);
        final effectiveTitle = userLocked.contains(UserEditableField.title)
            ? existing.title
            : (hasScrapedVideoMeta ? existing.title : node.title);
        final effectiveYear = nfo != null ? nfo.year : existing.year;
        final effectiveRating = nfo != null ? nfo.rating : existing.rating;
        final effectiveSummary = userLocked.contains(UserEditableField.summary)
            ? existing.summary
            : (nfo != null ? nfo.plot : existing.summary);
        final effectiveOriginalTitle =
            nfo != null ? nfo.originalTitle : existing.originalTitle;
        final effectiveAuthor = userLocked.contains(UserEditableField.author)
            ? existing.author
            : (nfo != null ? nfo.author : existing.author);
        final effectivePublisher =
            nfo != null ? nfo.publisher : existing.publisher;

        final unchanged = !existing.isDeleted &&
            existing.subType == node.subType.value &&
            existing.videoSeriesPath == node.videoSeriesPath &&
            existing.videoSeriesRole == node.videoSeriesRole?.name &&
            existing.title == effectiveTitle &&
            existing.relativePath == node.relativePath &&
            existing.fileSize == node.fileSize &&
            existing.fileModifiedAt == modMs &&
            existing.unitCount == preservedUnitCount &&
            existing.year == effectiveYear &&
            existing.rating == effectiveRating &&
            existing.summary == effectiveSummary &&
            existing.originalTitle == effectiveOriginalTitle &&
            existing.author == effectiveAuthor &&
            existing.publisher == effectivePublisher;

        if (!unchanged) {
          if (!existing.isDeleted) updatedCount++;
          itemsToUpdate.add((
            itemUuid,
            MediaItemsTableCompanion(
              subType: Value(node.subType.value),
              title: Value(effectiveTitle),
              relativePath: Value(node.relativePath),
              fileSize: Value(node.fileSize),
              fileModifiedAt: Value(modMs),
              unitCount: Value(preservedUnitCount),
              videoSeriesPath: Value(node.videoSeriesPath),
              videoSeriesRole: Value(node.videoSeriesRole?.name),
              year: Value(effectiveYear),
              rating: Value(effectiveRating),
              summary: Value(effectiveSummary),
              originalTitle: Value(effectiveOriginalTitle),
              author: Value(effectiveAuthor),
              publisher: Value(effectivePublisher),
              updatedAt: Value(nowMs),
              isDeleted: const Value(false),
            ),
          ));
        }
      }

      coverQueue.add(
        _CoverWorkItem(
          itemUuid: itemUuid,
          node: node,
          existingCoverKey: existing?.coverCacheKey,
          fileChanged: fileChanged,
        ),
      );

      if (node.chapters.isNotEmpty ||
          (chaptersByItem[itemUuid]?.isNotEmpty ?? false)) {
        final chPlan = planChapterScan(
          existing: chaptersByItem[itemUuid] ?? const [],
          discovered: node.chapters,
          renamed: grouping?.renamed ?? const {},
          failedDirs: walk.failedDirs,
        );
        chaptersToSoftDelete.addAll(chPlan.softDeleteChapterUuids);

        for (final pCh in chPlan.chapters) {
          final chNode = pCh.node;
          final exCh = pCh.existing;
          final chUuid = exCh?.uuid ?? _uuid.v4();
          final chModMs = chNode.fileModifiedAt.millisecondsSinceEpoch;

          if (exCh == null) {
            chaptersToInsert.add(
              MediaChaptersTableCompanion.insert(
                uuid: chUuid,
                mediaItemUuid: itemUuid,
                title: chNode.title,
                relativePath: chNode.relativePath,
                containerType: chNode.containerType.value,
                sortIndex: Value(chNode.sortIndex),
                fileSize: Value(chNode.fileSize),
                fileModifiedAt: chModMs,
                pageCount: Value(chNode.pageCount),
                seasonNumber: Value(chNode.seasonNumber),
                episodeNumber: Value(chNode.episodeNumber),
                seasonName: Value(chNode.seasonName),
                summary: Value(chNode.summary),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
          } else {
            final targetPageCount =
                chNode.pageCount > 0 ? chNode.pageCount : exCh.pageCount;
            final reparented = exCh.mediaItemUuid != itemUuid;
            final film = node.videoSeriesRole == VideoSeriesRole.movie;
            final keepSeason = !reparented && !film &&
                !chNode.manualNumbering && !resetFiles.contains(chNode.relativePath.toLowerCase());
            final hasCustomSeasonName =
                keepSeason &&
                exCh.seasonName != null &&
                exCh.seasonName!.trim().isNotEmpty;
            final hasScrapedEpisodeMeta =
                chNode.containerType == ChapterContainerType.videoFile &&
                (exCh.summary != null ||
                    hasCustomSeasonName ||
                    (exCh.coverCacheKey?.startsWith('ep_still_') ?? false) ||
                    (exCh.coverCacheKey?.startsWith('ep_custom_') ?? false) ||
                    (exCh.title != chNode.title &&
                        (exCh.seasonNumber != null ||
                            exCh.episodeNumber != null)));
            final effectiveChTitle = !film && hasScrapedEpisodeMeta
                ? exCh.title
                : chNode.title;
            final effectiveSeasonName = hasCustomSeasonName
                ? exCh.seasonName
                : chNode.seasonName;
            final effectiveSeason = !keepSeason
                ? chNode.seasonNumber
                : hasCustomSeasonName
                ? exCh.seasonNumber
                : (effectiveSeasonName != null
                      ? null
                      : (hasScrapedEpisodeMeta
                            ? (exCh.seasonNumber ?? chNode.seasonNumber)
                            : (chNode.seasonNumber ?? exCh.seasonNumber)));
            final effectiveEpisode = !keepSeason
                ? chNode.episodeNumber
                : hasScrapedEpisodeMeta
                ? (exCh.episodeNumber ?? chNode.episodeNumber)
                : (chNode.episodeNumber ?? exCh.episodeNumber);
            final effectiveChSummary = film
                ? null
                : chNode.containerType == ChapterContainerType.audioFile
                ? (chNode.summary ?? exCh.summary)
                : exCh.summary;
            final effectiveChCoverKey =
                film && (exCh.coverCacheKey?.startsWith('ep_still_') ?? false)
                ? null
                : exCh.coverCacheKey;
            if (node.mediaType == MediaType.video && !reparented &&
                (exCh.sortIndex != chNode.sortIndex ||
                 exCh.seasonNumber != effectiveSeason ||
                 exCh.seasonName != effectiveSeasonName)) {
              split.originalOwners.add(itemUuid);
            }
            final chUnchanged = !reparented && !exCh.isDeleted &&
                exCh.title == effectiveChTitle &&
                exCh.relativePath == chNode.relativePath &&
                exCh.containerType == chNode.containerType.value &&
                exCh.sortIndex == chNode.sortIndex &&
                exCh.fileSize == chNode.fileSize &&
                exCh.fileModifiedAt == chModMs &&
                exCh.pageCount == targetPageCount &&
                exCh.seasonNumber == effectiveSeason &&
                exCh.episodeNumber == effectiveEpisode &&
                exCh.seasonName == effectiveSeasonName &&
                exCh.summary == effectiveChSummary &&
                exCh.coverCacheKey == effectiveChCoverKey;

            if (!chUnchanged) {
              chaptersToUpdate.add((
                chUuid,
                MediaChaptersTableCompanion(
                  mediaItemUuid: Value(itemUuid),
                  title: Value(effectiveChTitle),
                  relativePath: Value(chNode.relativePath),
                  containerType: Value(chNode.containerType.value),
                  sortIndex: Value(chNode.sortIndex),
                  fileSize: Value(chNode.fileSize),
                  fileModifiedAt: Value(chModMs),
                  pageCount: Value(targetPageCount),
                  seasonNumber: Value(effectiveSeason),
                  episodeNumber: Value(effectiveEpisode),
                  seasonName: Value(effectiveSeasonName),
                  summary: Value(effectiveChSummary),
                  coverCacheKey: exCh.coverCacheKey == effectiveChCoverKey
                      ? const Value.absent()
                      : Value(effectiveChCoverKey),
                  updatedAt: Value(nowMs),
                  isDeleted: const Value(false),
                ),
              ));
            }
          }

          if (chNode.containerType == ChapterContainerType.videoFile &&
              node.subType == MediaSubType.videoCollection) {
            episodeCoverQueue.add(
              _EpisodeCoverWorkItem(
                chapterUuid: chUuid,
                node: chNode,
                existingCoverKey: exCh?.coverCacheKey,
              ),
            );
          }
        }
      }
    }

    // 1. Commit all index mutations atomically in a single Drift batch transaction!
    final hasDbWrites =
        change != null ||
        grouping?.dirty == true ||
        itemsToInsert.isNotEmpty ||
        itemsToUpdate.isNotEmpty ||
        plan.softDeleteItemUuids.isNotEmpty ||
        chaptersToInsert.isNotEmpty ||
        chaptersToUpdate.isNotEmpty ||
        chaptersToSoftDelete.isNotEmpty;

    if (hasDbWrites) {
      await _db.transaction(() async {
        if (grouping?.dirty == true ||
            (change != null && (change.lock || change.reset))) {
          await grouping!.save(_db, nowMs);
        }
        await split.captureWorkProgress(_db);
        await _db.batch((batch) {
          if (itemsToInsert.isNotEmpty) {
            batch.insertAll(_db.mediaItemsTable, itemsToInsert);
          }
          for (final (uuid, companion) in itemsToUpdate) {
            batch.update(
              _db.mediaItemsTable,
              companion,
              where: (t) => t.uuid.equals(uuid),
            );
          }
          if (chaptersToInsert.isNotEmpty) {
            batch.insertAll(_db.mediaChaptersTable, chaptersToInsert);
          }
          for (final (chUuid, companion) in chaptersToUpdate) {
            batch.update(
              _db.mediaChaptersTable,
              companion,
              where: (t) => t.uuid.equals(chUuid),
            );
          }
        });

        for (final ids in plan.softDeleteItemUuids.slices(500)) {
          await (_db.update(_db.mediaItemsTable)
                ..where((t) => t.uuid.isIn(ids)))
              .write(
            MediaItemsTableCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(nowMs),
            ),
          );
        }

        for (final ids in chaptersToSoftDelete.slices(500)) {
          await (_db.update(_db.mediaChaptersTable)
                ..where((t) => t.uuid.isIn(ids)))
              .write(
            MediaChaptersTableCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(nowMs),
            ),
          );
        }
        await split.moveProgress(_db, nowMs);
      });
    }

    // 2. Auto-group split movie-series folders into mediaType-scoped box-set collections.
    if (autoCollectionGroups.isNotEmpty) {
      await _syncAutoCollections(
        autoCollectionGroups,
        source.mediaType,
        nowMs,
      );
    }

    // 3. Decoupled Parallel Cover & Episode Thumbnail Extraction (outside the index lock).
    await _processCovers(
      source: source,
      coverQueue: coverQueue,
      episodeCoverQueue: episodeCoverQueue,
      nowMs: nowMs,
      onProgress: onProgress,
    );

    return ScanResult(
      added: plan.added,
      updated: updatedCount,
      removed: plan.softDeleteItemUuids.length,
      moved: plan.moved + dedup.rehomedRows.length,
      skippedDuplicates: dedup.skippedDuplicates,
      failedDirs: walk.failedDirs,
    );
  }

  Future<void> _syncAutoCollections(
    Map<String, List<String>> groups,
    MediaType mediaType,
    int nowMs,
  ) async {
    final activeCollections = await (_db.select(_db.bookCollectionsTable)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.mediaType.equals(mediaType.value),
          ))
        .get();
    final activeColIds = {for (final c in activeCollections) c.uuid};

    final existingLinks = await (_db.select(_db.bookCollectionItemsTable)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    final itemsInActiveCollection = <String>{};
    final countByCollection = <String, int>{};
    for (final link in existingLinks) {
      if (activeColIds.contains(link.collectionUuid)) {
        itemsInActiveCollection.add(link.mediaItemUuid);
        countByCollection[link.collectionUuid] =
            (countByCollection[link.collectionUuid] ?? 0) + 1;
      }
    }

    for (final entry in groups.entries) {
      final groupTitle = entry.key;
      final memberUuids = entry.value;
      if (memberUuids.length < 2) continue;

      final existingByTitle = activeCollections.firstWhereOrNull(
        (c) =>
            c.mediaType == mediaType.value &&
            c.title.toLowerCase() == groupTitle.toLowerCase(),
      );

      if (existingByTitle != null) {
        var nextSort = countByCollection[existingByTitle.uuid] ?? 0;
        final toAdd = memberUuids
            .where((id) => !itemsInActiveCollection.contains(id))
            .toList();
        if (toAdd.isEmpty) continue;
        await _db.batch((batch) {
          for (final id in toAdd) {
            batch.insert(
              _db.bookCollectionItemsTable,
              BookCollectionItemsTableCompanion.insert(
                uuid: _uuid.v4(),
                collectionUuid: existingByTitle.uuid,
                mediaItemUuid: id,
                sortIndex: Value(nextSort++),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
              mode: InsertMode.insertOrIgnore,
            );
            itemsInActiveCollection.add(id);
          }
        });
      } else {
        // Only auto-create if none of these items are already grouped elsewhere.
        final anyAlreadyGrouped =
            memberUuids.any(itemsInActiveCollection.contains);
        if (anyAlreadyGrouped) continue;
        final colUuid = _uuid.v4();
        await _db.transaction(() async {
          await _db.into(_db.bookCollectionsTable).insert(
                BookCollectionsTableCompanion.insert(
                  uuid: colUuid,
                  title: groupTitle,
                  mediaType: Value(mediaType.value),
                  createdAt: nowMs,
                  updatedAt: nowMs,
                ),
              );
          await _db.batch((batch) {
            for (var i = 0; i < memberUuids.length; i++) {
              batch.insert(
                _db.bookCollectionItemsTable,
                BookCollectionItemsTableCompanion.insert(
                  uuid: _uuid.v4(),
                  collectionUuid: colUuid,
                  mediaItemUuid: memberUuids[i],
                  sortIndex: Value(i),
                  createdAt: nowMs,
                  updatedAt: nowMs,
                ),
                mode: InsertMode.insertOrIgnore,
              );
              itemsInActiveCollection.add(memberUuids[i]);
            }
          });
        });
      }
    }
  }

  /// Executes [worker] across [items] using a bounded pool of at most
  /// [_coverConcurrency] concurrent workers.
  Future<void> _runBoundedPool<T>(
    List<T> items,
    Future<void> Function(T item) worker,
  ) async {
    if (items.isEmpty) return;
    final workerCount = math.min(_coverConcurrency, items.length);
    var nextIndex = 0;

    Future<void> runWorker() async {
      while (true) {
        final idx = nextIndex++;
        if (idx >= items.length) return;
        await worker(items[idx]);
      }
    }

    await Future.wait([
      for (var w = 0; w < workerCount; w++) runWorker(),
    ]);
  }

  Future<void> _processCovers({
    required MediaSource source,
    required List<_CoverWorkItem> coverQueue,
    required List<_EpisodeCoverWorkItem> episodeCoverQueue,
    required int nowMs,
    void Function(ScanProgressUpdate progress)? onProgress,
  }) async {
    // Pre-filter items that actually require cover/thumbnail extraction so
    // live progress counters reflect real work accurately.
    final pendingCoverJobs = <({
      _CoverWorkItem work,
      String? expectedArtKey,
    })>[];
    for (final work in coverQueue) {
      final node = work.node;
      final expectedArtKey = node.localArtworkPath != null
          ? 'art_${work.itemUuid}_${node.localArtworkModifiedMs ?? 0}.jpg'
          : null;
      final currentKey = work.existingCoverKey;
      // Preserve user-customized and online-scraped cover images across rescans.
      if (currentKey != null &&
          (currentKey.startsWith('custom_') ||
              currentKey.startsWith('video_poster_')) &&
          await _coverStorage.hasCover(currentKey)) {
        continue;
      }
      final artworkChanged = expectedArtKey != null
          ? currentKey != expectedArtKey
          : (currentKey != null && currentKey.startsWith('art_'));
      final hasCached =
          currentKey != null && await _coverStorage.hasCover(currentKey);
      if (!work.fileChanged && !artworkChanged && hasCached) {
        continue;
      }
      pendingCoverJobs.add((work: work, expectedArtKey: expectedArtKey));
    }

    final pendingEpisodeJobs = <({
      _EpisodeCoverWorkItem epWork,
      String expectedEpKey,
    })>[];
    for (final epWork in episodeCoverQueue) {
      final ch = epWork.node;
      final expectedEpKey = ch.localArtworkPath != null
          ? 'ep_art_${epWork.chapterUuid}.jpg'
          : 'ep_${epWork.chapterUuid}.jpg';
      final currentKey = epWork.existingCoverKey;
      // Preserve online-scraped & user-customized episode stills across rescans.
      if (currentKey != null &&
          (currentKey.startsWith('ep_still_') ||
              currentKey.startsWith('ep_custom_')) &&
          await _coverStorage.hasCover(currentKey)) {
        continue;
      }
      if (currentKey == expectedEpKey &&
          await _coverStorage.hasCover(currentKey!)) {
        continue;
      }
      pendingEpisodeJobs.add((epWork: epWork, expectedEpKey: expectedEpKey));
    }

    final totalCoverJobs = pendingCoverJobs.length + pendingEpisodeJobs.length;
    if (totalCoverJobs == 0) return;

    var processedCovers = 0;
    void emitCoverProgress() {
      onProgress?.call(
        ScanProgressUpdate(
          phase: ScanPhase.covers,
          sourceUuid: source.uuid,
          sourceName: source.name,
          processed: processedCovers,
          total: totalCoverJobs,
        ),
      );
    }

    emitCoverProgress();

    final pendingItemUpdates = <(String, MediaItemsTableCompanion)>[];
    final pendingChapterUpdates = <(String, MediaChaptersTableCompanion)>[];
    Future<void> flushChain = Future<void>.value();

    Future<void> flushPending({bool force = false}) {
      final totalPending =
          pendingItemUpdates.length + pendingChapterUpdates.length;
      if (totalPending == 0) return flushChain;
      if (!force && totalPending < _coverBatchFlushThreshold) {
        return flushChain;
      }
      final itemBatch = List<(String, MediaItemsTableCompanion)>.of(
        pendingItemUpdates,
      );
      final chapterBatch = List<(String, MediaChaptersTableCompanion)>.of(
        pendingChapterUpdates,
      );
      pendingItemUpdates.clear();
      pendingChapterUpdates.clear();

      flushChain = flushChain.then((_) async {
        await _db.batch((batch) {
          for (final (uuid, comp) in itemBatch) {
            batch.update(
              _db.mediaItemsTable,
              comp,
              where: (t) => t.uuid.equals(uuid),
            );
          }
          for (final (chUuid, comp) in chapterBatch) {
            batch.update(
              _db.mediaChaptersTable,
              comp,
              where: (t) => t.uuid.equals(chUuid),
            );
          }
        });
      });
      return flushChain;
    }

    await _runBoundedPool(pendingCoverJobs, (job) async {
      final work = job.work;
      final node = work.node;
      final expectedArtKey = job.expectedArtKey;
      final currentKey = work.existingCoverKey;

      final extracted = await _generateCoverForItem(
        source: source,
        itemUuid: work.itemUuid,
        item: node,
        expectedArtKey: expectedArtKey,
      );

      if (extracted.coverKey != null || extracted.overrideUnitCount != null) {
        if (currentKey != null &&
            extracted.coverKey != null &&
            currentKey != extracted.coverKey) {
          await _coverStorage.deleteCover(currentKey);
        }
        pendingItemUpdates.add((
          work.itemUuid,
          MediaItemsTableCompanion(
            coverCacheKey: extracted.coverKey != null
                ? Value(extracted.coverKey)
                : const Value.absent(),
            unitCount: (extracted.overrideUnitCount != null &&
                    extracted.overrideUnitCount! > 0)
                ? Value(extracted.overrideUnitCount!)
                : const Value.absent(),
            updatedAt: Value(nowMs),
          ),
        ));
        await flushPending();
      }
      processedCovers++;
      emitCoverProgress();
    });

    await _runBoundedPool(pendingEpisodeJobs, (job) async {
      final epWork = job.epWork;
      final ch = epWork.node;
      final expectedEpKey = job.expectedEpKey;
      final currentKey = epWork.existingCoverKey;

      String? newKey;
      if (ch.localArtworkPath != null) {
        try {
          final raw = await _fileSource.readAllBytes(
            source.rootPath,
            ch.localArtworkPath!,
          );
          if (raw.isNotEmpty) {
            final resized = await _resizeCoverToJpg(raw, maxWidth: 360);
            newKey = expectedEpKey;
            await _coverStorage.writeCoverBytes(newKey, resized ?? raw);
          }
        } catch (_) {}
      }

      if (newKey == null) {
        final nativePath =
            _fileSource.resolveNativePath(source.rootPath, ch.relativePath);
        final thumb = await _videoThumbnailExtractor.extractVideoThumbnail(
          nativePath,
          maxWidth: 360,
          maxHeight: 240,
        );
        if (thumb != null && thumb.isNotEmpty) {
          newKey = 'ep_${epWork.chapterUuid}.jpg';
          await _coverStorage.writeCoverBytes(newKey, thumb);
        }
      }

      if (newKey != null && newKey != currentKey) {
        pendingChapterUpdates.add((
          epWork.chapterUuid,
          MediaChaptersTableCompanion(
            coverCacheKey: Value(newKey),
            updatedAt: Value(nowMs),
          ),
        ));
        await flushPending();
      }
      processedCovers++;
      emitCoverProgress();
    });

    await flushPending(force: true);
  }

  Future<({String? coverKey, int? overrideUnitCount})> _generateCoverForItem({
    required MediaSource source,
    required String itemUuid,
    required ScannedItemNode item,
    required String? expectedArtKey,
  }) async {
    try {
      // Priority 1: Local sidecar poster / cover image (`poster.jpg`, `cover.png`, etc.)
      if (item.localArtworkPath != null && expectedArtKey != null) {
        try {
          final artBytes = await _fileSource.readAllBytes(
            source.rootPath,
            item.localArtworkPath!,
          );
          if (artBytes.isNotEmpty) {
            final resized = await _resizeCoverToJpg(artBytes, maxWidth: 380);
            await _coverStorage.writeCoverBytes(
              expectedArtKey,
              resized ?? artBytes,
            );
            // Still extract PDF page count if this is a PDF with a sidecar cover.
            int? pdfPages;
            if (item.subType == MediaSubType.pdf) {
              final res = await _runPdfSerialized(
                () => PdfCoverExtractor.extractMetadataAndCover(
                  fileSource: _fileSource,
                  sourceRoot: source.rootPath,
                  relativePath: item.relativePath,
                  maxWidth: 360,
                ),
              );
              if (res.pageCount > 0) pdfPages = res.pageCount;
            }
            return (coverKey: expectedArtKey, overrideUnitCount: pdfPages);
          }
        } catch (_) {
          // Fall through to embedded / Shell thumbnail extraction.
        }
      }

      // Priority 2: Embedded media content or OS Shell video frame
      switch (item.mediaType) {
        case MediaType.comic:
          if (item.chapters.isEmpty) {
            return (coverKey: null, overrideUnitCount: null);
          }
          final firstChapter = item.chapters.first;
          if (firstChapter.containerType == ChapterContainerType.pdf) {
            final res = await _runPdfSerialized(
              () => PdfCoverExtractor.extractMetadataAndCover(
                fileSource: _fileSource,
                sourceRoot: source.rootPath,
                relativePath: firstChapter.relativePath,
                maxWidth: 360,
              ),
            );
            String? key;
            if (res.coverJpg != null && res.coverJpg!.isNotEmpty) {
              key = 'cover_$itemUuid.jpg';
              await _coverStorage.writeCoverBytes(key, res.coverJpg!);
            }
            return (coverKey: key, overrideUnitCount: null);
          }
          Uint8List? rawBytes;
          if (firstChapter.containerType == ChapterContainerType.folder) {
            final entries = await _fileSource.listDirectory(
              source.rootPath,
              firstChapter.relativePath,
              recursive: false,
            );
            final imgs = sortedNaturally(
              entries.where(
                (e) =>
                    !e.isDirectory &&
                    MediaConstants.isImageExtension(p.extension(e.name)),
              ),
              (e) => e.name,
            );
            if (imgs.isNotEmpty) {
              rawBytes = await _fileSource.readAllBytes(
                source.rootPath,
                imgs.first.relativePath,
              );
            }
          } else {
            final parsedArch =
                splitArchiveChapterPath(firstChapter.relativePath);
            final raf = await _fileSource.openRandomAccess(
              source.rootPath,
              parsedArch.archivePath,
            );
            ComicArchiveMagic magic = ComicArchiveMagic.unknown;
            try {
              magic = detectComicArchiveMagic(await raf.readRange(0, 8));
            } catch (_) {}
            final useExternal =
                (firstChapter.containerType.isExternalArchive &&
                    magic != ComicArchiveMagic.zip) ||
                magic == ComicArchiveMagic.rar ||
                magic == ComicArchiveMagic.sevenZ;

            if (!useExternal) {
              try {
                final zip = await ZipRandomAccessReader.open(raf);
                final allImgs = zip.entries.where((e) {
                  if (e.isDirectory) return false;
                  final norm = e.name.replaceAll('\\', '/');
                  final lower = norm.toLowerCase();
                  if (lower.startsWith('__macosx/') ||
                      p.posix.basename(lower).startsWith('._')) {
                    return false;
                  }
                  return MediaConstants.isImageExtension(
                    p.posix.extension(norm),
                  );
                }).toList();
                final targetDir = parsedArch.innerDirPrefix;
                final scopedImgs = targetDir == null
                    ? allImgs
                    : allImgs
                        .where(
                          (e) =>
                              normalizeZipEntryParentDir(e.name) == targetDir,
                        )
                        .toList();
                final imgs = sortedNaturally(
                  scopedImgs.isNotEmpty ? scopedImgs : allImgs,
                  (e) => e.name,
                );
                if (imgs.isNotEmpty) {
                  rawBytes = await zip.readEntryBytes(imgs.first);
                }
              } finally {
                await raf.close();
              }
            } else {
              await raf.close();
              final nativeArchPath = _fileSource.resolveNativePath(
                source.rootPath,
                parsedArch.archivePath,
              );
              final entries =
                  await ExternalArchiveReader.listEntries(nativeArchPath);
              final allImgs = entries.where((e) {
                if (e.isDirectory) return false;
                final norm = e.name;
                final lower = norm.toLowerCase();
                if (lower.startsWith('__macosx/') ||
                    p.posix.basename(lower).startsWith('._')) {
                  return false;
                }
                return MediaConstants.isImageExtension(
                  p.posix.extension(norm),
                );
              }).toList();
              final targetDir = parsedArch.innerDirPrefix;
              final scopedImgs = targetDir == null
                  ? allImgs
                  : allImgs
                      .where(
                        (e) =>
                            normalizeZipEntryParentDir(e.name) == targetDir,
                      )
                      .toList();
              final imgs = sortedNaturally(
                scopedImgs.isNotEmpty ? scopedImgs : allImgs,
                (e) => e.name,
              );
              if (imgs.isNotEmpty) {
                rawBytes = await ExternalArchiveReader.readSingleEntryBytes(
                  nativeArchPath,
                  imgs.first,
                );
              }
            }
          }
          if (rawBytes != null && rawBytes.isNotEmpty) {
            final resized = await _resizeCoverToJpg(rawBytes, maxWidth: 360);
            final key = 'cover_$itemUuid.jpg';
            await _coverStorage.writeCoverBytes(key, resized ?? rawBytes);
            return (coverKey: key, overrideUnitCount: null);
          }
          return (coverKey: null, overrideUnitCount: null);

        case MediaType.book:
          if (item.subType == MediaSubType.epub) {
            final raf = await _fileSource.openRandomAccess(
              source.rootPath,
              item.relativePath,
            );
            final rawCover = await EpubBookHandle.extractCoverBytes(raf);
            if (rawCover != null && rawCover.isNotEmpty) {
              final resized = await _resizeCoverToJpg(rawCover, maxWidth: 360);
              final key = 'cover_$itemUuid.jpg';
              await _coverStorage.writeCoverBytes(key, resized ?? rawCover);
              return (coverKey: key, overrideUnitCount: null);
            }
          } else if (item.subType == MediaSubType.mobi ||
              item.subType == MediaSubType.azw3) {
            final raf = await _fileSource.openRandomAccess(
              source.rootPath,
              item.relativePath,
            );
            final rawCover = await MobiBookHandle.extractCoverBytes(raf);
            if (rawCover != null && rawCover.isNotEmpty) {
              final resized = await _resizeCoverToJpg(rawCover, maxWidth: 360);
              final key = 'cover_$itemUuid.jpg';
              await _coverStorage.writeCoverBytes(key, resized ?? rawCover);
              return (coverKey: key, overrideUnitCount: null);
            }
          } else if (item.subType == MediaSubType.pdf) {
            final res = await _runPdfSerialized(
              () => PdfCoverExtractor.extractMetadataAndCover(
                fileSource: _fileSource,
                sourceRoot: source.rootPath,
                relativePath: item.relativePath,
                maxWidth: 360,
              ),
            );
            String? key;
            if (res.coverJpg != null && res.coverJpg!.isNotEmpty) {
              key = 'cover_$itemUuid.jpg';
              await _coverStorage.writeCoverBytes(key, res.coverJpg!);
            }
            return (
              coverKey: key,
              overrideUnitCount: res.pageCount > 0 ? res.pageCount : null,
            );
          }
          return (coverKey: null, overrideUnitCount: null);

        case MediaType.video:
          if (item.chapters.isEmpty) {
            return (coverKey: null, overrideUnitCount: null);
          }
          final nativePath = _fileSource.resolveNativePath(
            source.rootPath,
            item.chapters.first.relativePath,
          );
          final thumb = await _videoThumbnailExtractor.extractVideoThumbnail(
            nativePath,
            maxWidth: 420,
            maxHeight: 280,
          );
          if (thumb != null && thumb.isNotEmpty) {
            final key = 'cover_$itemUuid.jpg';
            await _coverStorage.writeCoverBytes(key, thumb);
            return (coverKey: key, overrideUnitCount: null);
          }
          return (coverKey: null, overrideUnitCount: null);

        case MediaType.audio:
          if (item.chapters.isEmpty) {
            return (coverKey: null, overrideUnitCount: null);
          }
          final maxProbe = math.min(3, item.chapters.length);
          for (var i = 0; i < maxProbe; i++) {
            final nativePath = _fileSource.resolveNativePath(
              source.rootPath,
              item.chapters[i].relativePath,
            );
            final tag = await AudioTagParser.parseFile(
              nativePath,
              includeCover: true,
            );
            final rawCover = tag?.embeddedCoverBytes;
            if (rawCover != null && rawCover.isNotEmpty) {
              final resized = await _resizeCoverToJpg(rawCover, maxWidth: 400);
              final key = 'cover_$itemUuid.jpg';
              await _coverStorage.writeCoverBytes(key, resized ?? rawCover);
              return (coverKey: key, overrideUnitCount: null);
            }
          }
          return (coverKey: null, overrideUnitCount: null);
      }
    } catch (_) {
      return (coverKey: null, overrideUnitCount: null);
    }
  }

  /// Offloads CPU-intensive pure-Dart image decode + JPEG resize onto a
  /// background [Isolate] for real images (`>= 4 KB`) so UI stays 60/120fps.
  Future<Uint8List?> _resizeCoverToJpg(Uint8List raw, {int maxWidth = 360}) {
    if (raw.length < 4096) {
      return Future.value(_resizeCoverBytesSync(raw, maxWidth));
    }
    return Isolate.run(() => _resizeCoverBytesSync(raw, maxWidth));
  }
}
