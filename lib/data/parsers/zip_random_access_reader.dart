import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/text_encoding.dart';
import '../../domain/datasources/media_file_source.dart';

/// Metadata for a single entry parsed from a ZIP Central Directory.
class ZipEntryInfo {
  const ZipEntryInfo({
    required this.name,
    required this.compressionMethod,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
    required this.isDirectory,
  });

  final String name;
  final int compressionMethod;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
  final bool isDirectory;
}

/// On-demand random-access ZIP/CBZ/EPUB reader backed purely by
/// [RandomAccessByteSource]. Reads only the Central Directory on open and
/// decompresses individual entries in memory without writing temp files.
class ZipRandomAccessReader {
  ZipRandomAccessReader._(this._source, this.entries)
      : _entryByNormalizedPath = {
          for (final e in entries) _normalizePath(e.name): e,
        };

  static const int _eocdSig = 0x06054b50;
  static const int _zip64EocdLocatorSig = 0x07064b50;
  static const int _zip64EocdSig = 0x06064b50;
  static const int _cdEntrySig = 0x02014b50;
  static const int _localHeaderSig = 0x04034b50;

  final RandomAccessByteSource _source;
  final List<ZipEntryInfo> entries;
  final Map<String, ZipEntryInfo> _entryByNormalizedPath;

  static String _normalizePath(String p) =>
      p.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '').toLowerCase();

  /// Opens a ZIP archive by reading only its EOCD + Central Directory.
  static Future<ZipRandomAccessReader> open(
    RandomAccessByteSource source,
  ) async {
    final fileLength = source.length;
    if (fileLength < 22) {
      throw const ArchiveFailure('File is too small to be a valid ZIP archive');
    }

    // EOCD is at most 22 + 65535 bytes from the end of the file.
    final tailSize = fileLength < 65557 ? fileLength : 65557;
    final tailOffset = fileLength - tailSize;
    final tail = await source.readRange(tailOffset, tailSize);
    final tailData = ByteData.sublistView(tail);

    var eocdPosInTail = -1;
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tailData.getUint32(i, Endian.little) == _eocdSig) {
        final commentLen = tailData.getUint16(i + 20, Endian.little);
        if (i + 22 + commentLen == tail.length) {
          eocdPosInTail = i;
          break;
        }
      }
    }
    if (eocdPosInTail < 0) {
      throw const ArchiveFailure('Invalid ZIP archive: EOCD record not found');
    }

    var cdSize = tailData.getUint32(eocdPosInTail + 12, Endian.little);
    var cdOffset = tailData.getUint32(eocdPosInTail + 16, Endian.little);
    var totalEntries = tailData.getUint16(eocdPosInTail + 10, Endian.little);

    // Check for ZIP64 EOCD Locator immediately before EOCD
    final eocdFileOffset = tailOffset + eocdPosInTail;
    if ((cdOffset == 0xFFFFFFFF ||
            cdSize == 0xFFFFFFFF ||
            totalEntries == 0xFFFF) &&
        eocdFileOffset >= 20) {
      final locatorBytes = await source.readRange(eocdFileOffset - 20, 20);
      final locatorData = ByteData.sublistView(locatorBytes);
      if (locatorData.getUint32(0, Endian.little) == _zip64EocdLocatorSig) {
        final zip64EocdOffset = locatorData.getUint64(8, Endian.little);
        final z64Bytes = await source.readRange(zip64EocdOffset, 56);
        final z64Data = ByteData.sublistView(z64Bytes);
        if (z64Bytes.length >= 56 &&
            z64Data.getUint32(0, Endian.little) == _zip64EocdSig) {
          totalEntries = z64Data.getUint64(32, Endian.little);
          cdSize = z64Data.getUint64(40, Endian.little);
          cdOffset = z64Data.getUint64(48, Endian.little);
        }
      }
    }

    if (cdOffset < 0 || cdOffset + cdSize > fileLength) {
      throw const ArchiveFailure(
        'Invalid ZIP archive: Central Directory out of bounds',
      );
    }

    final cdBytes = await source.readRange(cdOffset, cdSize);
    final cdData = ByteData.sublistView(cdBytes);
    final entries = <ZipEntryInfo>[];

    var offset = 0;
    while (offset + 46 <= cdBytes.length && entries.length < totalEntries + 1) {
      final sig = cdData.getUint32(offset, Endian.little);
      if (sig != _cdEntrySig) break;

      final flags = cdData.getUint16(offset + 8, Endian.little);
      final method = cdData.getUint16(offset + 10, Endian.little);
      var compSize = cdData.getUint32(offset + 20, Endian.little);
      var uncompSize = cdData.getUint32(offset + 24, Endian.little);
      final nameLen = cdData.getUint16(offset + 28, Endian.little);
      final extraLen = cdData.getUint16(offset + 30, Endian.little);
      final commentLen = cdData.getUint16(offset + 32, Endian.little);
      var localHeaderOffset = cdData.getUint32(offset + 42, Endian.little);

      final nameStart = offset + 46;
      final extraStart = nameStart + nameLen;
      final nextOffset = extraStart + extraLen + commentLen;
      if (nextOffset > cdBytes.length) break;

      final rawName = cdBytes.sublist(nameStart, extraStart);
      final isUtf8 = (flags & (1 << 11)) != 0;
      final decodedName = TextEncodingDetector.decodeZipFilename(
        rawName,
        isUtf8FlagSet: isUtf8,
      ).replaceAll('\\', '/');

      // Parse ZIP64 extra field (0x0001) when needed
      if (uncompSize == 0xFFFFFFFF ||
          compSize == 0xFFFFFFFF ||
          localHeaderOffset == 0xFFFFFFFF) {
        var ex = extraStart;
        final exEnd = extraStart + extraLen;
        while (ex + 4 <= exEnd) {
          final headerId = cdData.getUint16(ex, Endian.little);
          final dataSize = cdData.getUint16(ex + 2, Endian.little);
          ex += 4;
          if (headerId == 0x0001 && ex + dataSize <= exEnd) {
            var zPos = ex;
            if (uncompSize == 0xFFFFFFFF && zPos + 8 <= ex + dataSize) {
              uncompSize = cdData.getUint64(zPos, Endian.little);
              zPos += 8;
            }
            if (compSize == 0xFFFFFFFF && zPos + 8 <= ex + dataSize) {
              compSize = cdData.getUint64(zPos, Endian.little);
              zPos += 8;
            }
            if (localHeaderOffset == 0xFFFFFFFF && zPos + 8 <= ex + dataSize) {
              localHeaderOffset = cdData.getUint64(zPos, Endian.little);
            }
            break;
          }
          ex += dataSize;
        }
      }

      final isDir = decodedName.endsWith('/');
      entries.add(
        ZipEntryInfo(
          name: decodedName,
          compressionMethod: method,
          compressedSize: compSize,
          uncompressedSize: uncompSize,
          localHeaderOffset: localHeaderOffset,
          isDirectory: isDir,
        ),
      );

      offset = nextOffset;
    }

    return ZipRandomAccessReader._(source, entries);
  }

  ZipEntryInfo? findEntry(String entryPath) {
    return _entryByNormalizedPath[_normalizePath(entryPath)];
  }

  /// Reads and decompresses a single entry on demand directly into memory.
  Future<Uint8List> readEntryBytes(ZipEntryInfo entry) async {
    if (entry.isDirectory) return Uint8List(0);

    final lfh = await _source.readRange(entry.localHeaderOffset, 30);
    if (lfh.length < 30) {
      throw ArchiveFailure('Truncated ZIP local header for ${entry.name}');
    }
    final lfhData = ByteData.sublistView(lfh);
    if (lfhData.getUint32(0, Endian.little) != _localHeaderSig) {
      throw ArchiveFailure('Corrupt ZIP local header for ${entry.name}');
    }

    final lfhNameLen = lfhData.getUint16(26, Endian.little);
    final lfhExtraLen = lfhData.getUint16(28, Endian.little);
    final dataOffset = entry.localHeaderOffset + 30 + lfhNameLen + lfhExtraLen;

    if (entry.compressedSize == 0) return Uint8List(0);

    final compressed = await _source.readRange(dataOffset, entry.compressedSize);
    switch (entry.compressionMethod) {
      case 0: // STORE
        return compressed;
      case 8: // DEFLATE
        try {
          return Inflate(compressed).getBytes();
        } catch (e) {
          throw ArchiveFailure('Failed to inflate ZIP entry ${entry.name}', e);
        }
      default:
        throw ArchiveFailure(
          'Unsupported ZIP compression method ${entry.compressionMethod} for ${entry.name}',
        );
    }
  }

  Future<void> close() => _source.close();
}
