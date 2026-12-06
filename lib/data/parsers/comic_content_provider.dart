import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/constants/media_constants.dart';
import '../../core/utils/lru_cache.dart';
import '../../core/utils/natural_sort.dart';
import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import 'external_archive_reader.dart';
import 'zip_random_access_reader.dart';

const String kArchiveChapterSeparator = '::';

/// Splits a comic chapter [relativePath] into `(archivePath, innerDirPrefix)`.
///
/// For whole-archive chapters (no `::` separator), `innerDirPrefix` is `null`.
/// For chapters backed by a subdirectory inside a multi-chapter `.zip` / `.cbz`
/// archive (`archive.zip::Series/Ch01`), `archivePath` is `archive.zip` and
/// `innerDirPrefix` is the normalized POSIX parent directory (`Series/Ch01`,
/// or `''` for images at the archive root).
({String archivePath, String? innerDirPrefix}) splitArchiveChapterPath(
  String relativePath,
) {
  final idx = relativePath.indexOf(kArchiveChapterSeparator);
  if (idx < 0) return (archivePath: relativePath, innerDirPrefix: null);
  return (
    archivePath: relativePath.substring(0, idx),
    innerDirPrefix: relativePath.substring(idx + kArchiveChapterSeparator.length),
  );
}

/// Returns the normalized POSIX parent directory of a ZIP entry name
/// (returning `''` for root-level entries).
String normalizeZipEntryParentDir(String entryName) {
  final norm = entryName.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
  final dir = p.posix.dirname(norm);
  return dir == '.' ? '' : dir;
}

const Set<String> _excludedArtworkBaseNames = {
  'poster',
  'cover',
  'folder',
  'default',
  'thumb',
  'banner',
  'fanart',
  'landscape',
};

class ComicPageInfo {
  const ComicPageInfo({
    required this.index,
    required this.name,
    this.width,
    this.height,
  });

  final int index;
  final String name;
  final int? width;
  final int? height;

  bool get isWideSpread =>
      width != null &&
      height != null &&
      height! > 0 &&
      (width! / height!) > 1.15;
}

class ImageDimensions {
  const ImageDimensions(this.width, this.height);
  final int width;
  final int height;

  double get aspectRatio => height == 0 ? 1.0 : width / height;
  bool get isWideSpread => aspectRatio > 1.15;
}

/// Fast header-only image dimension parser (PNG, JPEG, GIF, WebP, BMP) so
/// double-page spread pairing can detect wide spreads without full decoding.
ImageDimensions? probeImageDimensions(Uint8List bytes) {
  if (bytes.length < 12) return null;
  final bd = ByteData.sublistView(bytes);

  // PNG: 89 50 4E 47 0D 0A 1A 0A, IHDR width/height at 16..23
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return ImageDimensions(
      bd.getUint32(16, Endian.big),
      bd.getUint32(20, Endian.big),
    );
  }

  // GIF: GIF87a / GIF89a
  if (bytes.length >= 10 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return ImageDimensions(
      bd.getUint16(6, Endian.little),
      bd.getUint16(8, Endian.little),
    );
  }

  // BMP: BM
  if (bytes.length >= 26 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    return ImageDimensions(
      bd.getInt32(18, Endian.little).abs(),
      bd.getInt32(22, Endian.little).abs(),
    );
  }

  // WebP: RIFF....WEBP
  if (bytes.length >= 30 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    final chunk = String.fromCharCodes(bytes.sublist(12, 16));
    if (chunk == 'VP8X' && bytes.length >= 30) {
      final w = 1 + (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16));
      final h = 1 + (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16));
      return ImageDimensions(w, h);
    }
    if (chunk == 'VP8 ' && bytes.length >= 30) {
      final w = bd.getUint16(26, Endian.little) & 0x3FFF;
      final h = bd.getUint16(28, Endian.little) & 0x3FFF;
      return ImageDimensions(w, h);
    }
    if (chunk == 'VP8L' && bytes.length >= 25) {
      final b0 = bytes[21];
      final b1 = bytes[22];
      final b2 = bytes[23];
      final b3 = bytes[24];
      final w = 1 + (((b1 & 0x3F) << 8) | b0);
      final h = 1 + (((b3 & 0x0F) << 10) | (b2 << 2) | ((b1 & 0xC0) >> 6));
      return ImageDimensions(w, h);
    }
  }

  // JPEG: FF D8
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 9 < bytes.length) {
      if (bytes[i] != 0xFF) {
        i++;
        continue;
      }
      while (i < bytes.length && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= bytes.length) break;
      final marker = bytes[i++];
      if (marker == 0xD8 || marker == 0xD9 || marker == 0x01) continue;
      if (i + 2 > bytes.length) break;
      final segLen = bd.getUint16(i, Endian.big);
      if (segLen < 2 || i + segLen > bytes.length) break;

      final isSof = (marker >= 0xC0 && marker <= 0xC3) ||
          (marker >= 0xC5 && marker <= 0xC7) ||
          (marker >= 0xC9 && marker <= 0xCB) ||
          (marker >= 0xCD && marker <= 0xCF);
      if (isSof && i + 7 < bytes.length) {
        final h = bd.getUint16(i + 3, Endian.big);
        final w = bd.getUint16(i + 5, Endian.big);
        return ImageDimensions(w, h);
      }
      i += segLen;
    }
  }

  return null;
}

/// Unified comic chapter session supporting:
/// - Image folders (`ChapterContainerType.folder`)
/// - On-demand ZIP/CBZ archives (`ChapterContainerType.zip` / `cbz`) with LRU cache
/// - RAR/CBR & 7Z/CB7 archives (`ChapterContainerType.rar` / `cbr` / `sevenZ` / `cb7`)
/// - PDF comics (`ChapterContainerType.pdf`) rendered page-by-page via `pdfrx`
/// - Viewport-capped decoding (`ResizeImage`) to keep GPU/RAM usage bounded.
class ComicChapterSession {
  ComicChapterSession._({
    required this.sourceRoot,
    this.fileSource,
    required this.pageNames,
    this.folderEntries,
    this.zipReader,
    this.zipEntries,
    this.externalArchiveSession,
    this.externalArchiveFiles,
    this.pdfDocument,
    this.pdfByteSource,
    this.customPageLoader,
    Map<int, ImageDimensions>? initialDimensions,
  }) {
    if (initialDimensions != null) {
      _dimensionsCache.addAll(initialDimensions);
    }
  }

  /// Creates an in-memory/remote-backed [ComicChapterSession] (e.g. for online
  /// rule / Venera / OPDS comics) so online comics reuse the exact same
  /// `ComicReaderPage` workbench, spread pairing, caching, and navigation UI.
  factory ComicChapterSession.custom({
    required List<String> pageNames,
    required Future<Uint8List> Function(int pageIndex) pageLoader,
    String sourceRoot = '',
    Map<int, ImageDimensions>? initialDimensions,
  }) {
    return ComicChapterSession._(
      sourceRoot: sourceRoot,
      pageNames: List<String>.unmodifiable(pageNames),
      customPageLoader: pageLoader,
      initialDimensions: initialDimensions,
    );
  }

  final String sourceRoot;
  final MediaFileSource? fileSource;
  final List<String> pageNames;
  final List<MediaFsEntry>? folderEntries;
  final ZipRandomAccessReader? zipReader;
  final List<ZipEntryInfo>? zipEntries;
  final ExternalArchiveSession? externalArchiveSession;
  final List<ExtractedArchiveFile>? externalArchiveFiles;
  final PdfDocument? pdfDocument;
  final RandomAccessByteSource? pdfByteSource;
  final Future<Uint8List> Function(int pageIndex)? customPageLoader;

  final LruCache<int, Uint8List> _pageCache = LruCache<int, Uint8List>(
    maxEntries: 20,
    maxWeight: 96 * 1024 * 1024, // 96 MB cap
    weightOf: (b) => b.lengthInBytes,
  );

  final Map<int, ImageDimensions> _dimensionsCache = {};
  final Map<int, Future<Uint8List>> _inflight = {};

  int get pageCount => pageNames.length;
  bool get isPdf => pdfDocument != null;

  static Future<ComicChapterSession> open({
    required MediaFileSource fileSource,
    required String sourceRoot,
    required MediaChapter chapter,
    bool excludeArtwork = false,
  }) async {
    switch (chapter.containerType) {
      case ChapterContainerType.folder:
        final rawEntries = await fileSource.listDirectory(
          sourceRoot,
          chapter.relativePath,
          recursive: false,
        );
        final images = sortedNaturally(
          rawEntries.where((e) {
            if (e.isDirectory ||
                !MediaConstants.isImageExtension(p.extension(e.name))) {
              return false;
            }
            if (excludeArtwork) {
              final base = p.basenameWithoutExtension(e.name).toLowerCase();
              if (_excludedArtworkBaseNames.contains(base)) return false;
            }
            return true;
          }),
          (e) => e.name,
        );

        return ComicChapterSession._(
          sourceRoot: sourceRoot,
          fileSource: fileSource,
          pageNames: images.map((e) => e.name).toList(),
          folderEntries: images,
        );

      case ChapterContainerType.pdf:
        final raf = await fileSource.openRandomAccess(
          sourceRoot,
          chapter.relativePath,
        );
        try {
          final doc = await PdfDocument.openCustom(
            read: (buffer, position, size) async {
              final chunk = await raf.readRange(position, size);
              buffer.setRange(0, chunk.length, chunk);
              return chunk.length;
            },
            fileSize: raf.length,
            sourceName: '$sourceRoot::${chapter.relativePath}',
          );
          final dims = <int, ImageDimensions>{};
          final names = <String>[];
          for (var i = 0; i < doc.pages.length; i++) {
            final pg = doc.pages[i];
            names.add('Page ${i + 1}');
            if (pg.width > 0 && pg.height > 0) {
              dims[i] = ImageDimensions(
                (pg.width * 2).round(),
                (pg.height * 2).round(),
              );
            }
          }
          return ComicChapterSession._(
            sourceRoot: sourceRoot,
            fileSource: fileSource,
            pageNames: names,
            pdfDocument: doc,
            pdfByteSource: raf,
            initialDimensions: dims,
          );
        } catch (e) {
          await raf.close();
          rethrow;
        }

      case ChapterContainerType.audioFile:
        throw UnsupportedError('Audio files cannot be opened as comic chapters.');

      case ChapterContainerType.zip:
      case ChapterContainerType.cbz:
      case ChapterContainerType.rar:
      case ChapterContainerType.cbr:
      case ChapterContainerType.sevenZ:
      case ChapterContainerType.cb7:
      case ChapterContainerType.videoFile:
        final parsedPath = splitArchiveChapterPath(chapter.relativePath);
        final targetDir = parsedPath.innerDirPrefix;
        final raf = await fileSource.openRandomAccess(
          sourceRoot,
          parsedPath.archivePath,
        );
        ComicArchiveMagic magic = ComicArchiveMagic.unknown;
        try {
          magic = detectComicArchiveMagic(await raf.readRange(0, 8));
        } catch (_) {}

        final preferExternal =
            (chapter.containerType.isExternalArchive &&
                magic != ComicArchiveMagic.zip) ||
            magic == ComicArchiveMagic.rar ||
            magic == ComicArchiveMagic.sevenZ;

        if (!preferExternal) {
          try {
            final reader = await ZipRandomAccessReader.open(raf);
            final imageEntries = sortedNaturally(
              reader.entries.where((e) {
                if (e.isDirectory) return false;
                final normName = e.name.replaceAll('\\', '/');
                final lower = normName.toLowerCase();
                if (lower.startsWith('__macosx/') ||
                    p.posix.basename(lower).startsWith('._')) {
                  return false;
                }
                if (!MediaConstants.isImageExtension(
                  p.posix.extension(normName),
                )) {
                  return false;
                }
                if (targetDir != null) {
                  return normalizeZipEntryParentDir(normName) == targetDir;
                }
                return true;
              }),
              (e) => targetDir != null
                  ? p.posix.basename(e.name.replaceAll('\\', '/'))
                  : e.name,
            );

            return ComicChapterSession._(
              sourceRoot: sourceRoot,
              fileSource: fileSource,
              pageNames: imageEntries.map((e) => e.name).toList(),
              zipReader: reader,
              zipEntries: imageEntries,
            );
          } catch (e) {
            await raf.close();
            rethrow;
          }
        }

        await raf.close();
        final nativeArchivePath = fileSource.resolveNativePath(
          sourceRoot,
          parsedPath.archivePath,
        );
        final extSession = await ExternalArchiveReader.openSession(
          nativeArchivePath,
        );
        try {
          final imageFiles = sortedNaturally(
            extSession.files.where((f) {
              final normName = f.relativePosixPath;
              final lower = normName.toLowerCase();
              if (lower.startsWith('__macosx/') ||
                  p.posix.basename(lower).startsWith('._')) {
                return false;
              }
              if (!MediaConstants.isImageExtension(
                p.posix.extension(normName),
              )) {
                return false;
              }
              if (targetDir != null) {
                return normalizeZipEntryParentDir(normName) == targetDir;
              }
              return true;
            }),
            (f) => targetDir != null
                ? p.posix.basename(f.relativePosixPath)
                : f.relativePosixPath,
          );
          return ComicChapterSession._(
            sourceRoot: sourceRoot,
            fileSource: fileSource,
            pageNames: imageFiles.map((f) => f.relativePosixPath).toList(),
            externalArchiveSession: extSession,
            externalArchiveFiles: imageFiles,
          );
        } catch (_) {
          await extSession.close();
          rethrow;
        }
    }
  }

  ImageDimensions? getCachedDimensions(int pageIndex) =>
      _dimensionsCache[pageIndex];

  /// Builds a memory-efficient [ImageProvider] for PDF comic pages rendered
  /// directly via PDFium to a GPU `ui.Image` capped at [targetPixelWidth].
  ImageProvider? buildPdfPageProvider(
    int pageIndex, {
    required int targetPixelWidth,
  }) {
    final doc = pdfDocument;
    if (doc == null || pageIndex < 0 || pageIndex >= doc.pages.length) {
      return null;
    }
    return _ComicPdfPageProvider(
      document: doc,
      pageIndex: pageIndex,
      targetWidth: targetPixelWidth.clamp(240, 2600),
    );
  }

  Future<Uint8List> loadPageBytes(int pageIndex) async {
    if (pageIndex < 0 || pageIndex >= pageCount) {
      return Uint8List(0);
    }
    if (pdfDocument != null) {
      return Uint8List(0);
    }
    final cached = _pageCache.get(pageIndex);
    if (cached != null) return cached;

    final existing = _inflight[pageIndex];
    if (existing != null) return existing;

    final future = _readPageUncached(pageIndex);
    _inflight[pageIndex] = future;
    try {
      final bytes = await future;
      _pageCache.put(pageIndex, bytes);
      if (!_dimensionsCache.containsKey(pageIndex)) {
        final dims = probeImageDimensions(bytes);
        if (dims != null) {
          _dimensionsCache[pageIndex] = dims;
        }
      }
      return bytes;
    } finally {
      _inflight.remove(pageIndex);
    }
  }

  Future<ImageDimensions?> ensurePageDimensions(int pageIndex) async {
    if (_dimensionsCache.containsKey(pageIndex)) {
      return _dimensionsCache[pageIndex];
    }
    if (pageIndex < 0 || pageIndex >= pageCount || pdfDocument != null) {
      return _dimensionsCache[pageIndex];
    }
    await loadPageBytes(pageIndex);
    return _dimensionsCache[pageIndex];
  }

  void prefetchAround(int centerPage, {int radius = 2}) {
    if (pdfDocument != null) return;
    for (var delta = 1; delta <= radius; delta++) {
      final next = centerPage + delta;
      if (next < pageCount && !_pageCache.containsKey(next)) {
        loadPageBytes(next).ignore();
      }
      final prev = centerPage - delta;
      if (prev >= 0 && !_pageCache.containsKey(prev)) {
        loadPageBytes(prev).ignore();
      }
    }
  }

  Future<Uint8List> _readPageUncached(int pageIndex) async {
    if (customPageLoader != null) {
      return customPageLoader!(pageIndex);
    }
    if (folderEntries != null) {
      return fileSource!.readAllBytes(
        sourceRoot,
        folderEntries![pageIndex].relativePath,
      );
    }
    if (externalArchiveSession != null) {
      return externalArchiveSession!.readFileBytes(
        externalArchiveFiles![pageIndex],
      );
    }
    return zipReader!.readEntryBytes(zipEntries![pageIndex]);
  }

  Future<void> close() async {
    _pageCache.clear();
    _dimensionsCache.clear();
    _inflight.clear();
    await zipReader?.close();
    await externalArchiveSession?.close();
    await pdfDocument?.dispose();
    await pdfByteSource?.close();
  }
}

@immutable
class _ComicPdfPageProvider extends ImageProvider<_ComicPdfPageProvider> {
  const _ComicPdfPageProvider({
    required this.document,
    required this.pageIndex,
    required this.targetWidth,
  });

  final PdfDocument document;
  final int pageIndex;
  final int targetWidth;

  @override
  Future<_ComicPdfPageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _ComicPdfPageProvider key,
    ImageDecoderCallback decode,
  ) =>
      OneFrameImageStreamCompleter(_render());

  Future<ImageInfo> _render() async {
    final page = document.pages[pageIndex];
    if (page.width <= 0 || page.height <= 0) {
      throw StateError('PDF page ${pageIndex + 1} has invalid dimensions');
    }
    final targetHeight =
        (page.height * targetWidth / page.width).round().clamp(1, 16000);
    final rendered = await page.render(
      fullWidth: targetWidth.toDouble(),
      fullHeight: targetHeight.toDouble(),
      width: targetWidth,
      height: targetHeight,
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) {
      throw StateError('Failed to render PDF comic page ${pageIndex + 1}');
    }
    try {
      return ImageInfo(image: await rendered.createImage());
    } finally {
      rendered.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _ComicPdfPageProvider &&
      identical(other.document, document) &&
      other.pageIndex == pageIndex &&
      other.targetWidth == targetWidth;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(document), pageIndex, targetWidth);
}
