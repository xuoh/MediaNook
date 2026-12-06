import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:html/parser.dart' as html_parser;

import '../../core/errors/app_failure.dart';
import '../../core/utils/lru_cache.dart';
import '../../core/utils/text_encoding.dart';
import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/reflow_book.dart';
import 'epub_parser.dart';

/// Lightweight metadata extracted on-demand from a MOBI / AZW3 (KF8) header.
class MobiMetadata {
  const MobiMetadata({
    this.title,
    this.authors = const [],
    this.publisher,
    this.description,
    this.language,
    this.publishDate,
    this.subjects = const [],
    this.isKf8 = false,
  });

  final String? title;
  final List<String> authors;
  final String? publisher;
  final String? description;
  final String? language;
  final String? publishDate;
  final List<String> subjects;
  final bool isKf8;
}

class _PalmRecordEntry {
  const _PalmRecordEntry({required this.offset, required this.length});
  final int offset;
  final int length;
}

class _PalmDbHeader {
  const _PalmDbHeader({
    required this.name,
    required this.type,
    required this.creator,
    required this.records,
  });

  final String name;
  final String type;
  final String creator;
  final List<_PalmRecordEntry> records;
}

class _ExthData {
  String? updatedTitle;
  final List<String> authors = [];
  String? publisher;
  String? description;
  String? language;
  String? publishDate;
  final List<String> subjects = [];
  int? coverOffset;
  int? thumbOffset;
  int? kf8Boundary;
}

class _MobiHeader {
  const _MobiHeader({
    required this.baseRecordIndex,
    required this.compression,
    required this.textLength,
    required this.textRecordCount,
    required this.maxRecordSize,
    required this.encryptionType,
    required this.textEncoding,
    required this.mobiVersion,
    required this.fullName,
    required this.firstImageIndex,
    required this.huffRecordOffset,
    required this.huffRecordCount,
    required this.fdstIndex,
    required this.extraDataFlags,
    required this.exth,
  });

  final int baseRecordIndex;
  final int compression;
  final int textLength;
  final int textRecordCount;
  final int maxRecordSize;
  final int encryptionType;
  final int textEncoding;
  final int mobiVersion;
  final String? fullName;
  final int? firstImageIndex;
  final int? huffRecordOffset;
  final int huffRecordCount;
  final int? fdstIndex;
  final int extraDataFlags;
  final _ExthData exth;

  bool get isKf8 => mobiVersion >= 8;
}

class _MobiChapterSlice {
  const _MobiChapterSlice({
    required this.title,
    required this.html,
    required this.byteWeight,
  });

  final String title;
  final String html;
  final int byteWeight;
}

/// Pure Flutter/Dart parser for Kindle `.mobi` (MOBI6 / PalmDOC) and `.azw3`
/// (KF8 / Joint MOBI-KF8) e-books, with zero `dart:io` coupling.
///
/// Features:
/// - Fast on-demand header/cover/metadata reading via [RandomAccessByteSource]
/// - DRM detection (`encryptionType != 0`) with clear user-facing [ParserFailure]
/// - PalmDOC LZ77 (`compression == 2`) & HUFF/CDIC (`compression == 17480`) decompression
/// - Joint MOBI6+KF8 (`BOUNDARY`) automatic upgrade to KF8 flows + FDST CSS extraction
/// - Embedded image resolution (`recindex` and `kindle:embed:` base-32 references)
/// - Reuses [epubHtmlToBlocks] for rich typography, tables, inline images, and CSS
class MobiBookHandle implements ReflowBookHandle {
  MobiBookHandle._({
    required this._source,
    required this._palmDb,
    required this._firstImageIndex,
    required this._chapters,
    required this._stylesheets,
    required this.title,
    required this.author,
    required this.detectedEncoding,
  })  : toc = [
          for (var i = 0; i < _chapters.length; i++)
            ReflowTocEntry(title: _chapters[i].title, chapterIndex: i),
        ],
        chapterWeights = [
          for (final c in _chapters) c.byteWeight,
        ];

  final RandomAccessByteSource _source;
  final _PalmDbHeader _palmDb;
  final int? _firstImageIndex;
  final List<_MobiChapterSlice> _chapters;
  final List<String> _stylesheets;

  final LruCache<int, ReflowChapterContent> _chapterCache =
      LruCache<int, ReflowChapterContent>(
    maxEntries: 6,
    maxWeight: 6,
    weightOf: (_) => 1,
  );

  @override
  final String title;

  @override
  final String? author;

  @override
  final String? detectedEncoding;

  @override
  final List<ReflowTocEntry> toc;

  @override
  int get chapterCount => _chapters.length;

  @override
  final List<int> chapterWeights;

  /// Quickly reads MOBI / EXTH metadata without decompressing book text.
  /// Always closes [source] before returning.
  static Future<MobiMetadata?> readMetadata(
    RandomAccessByteSource source,
  ) async {
    try {
      final parsed = await _readEffectiveHeaders(source);
      if (parsed == null) return null;
      final primary = parsed.active;
      final fallback = parsed.mobi6;

      final title = primary.exth.updatedTitle ??
          primary.fullName ??
          fallback.exth.updatedTitle ??
          fallback.fullName ??
          (parsed.palmDb.name.isEmpty ? null : parsed.palmDb.name);

      final authors = primary.exth.authors.isNotEmpty
          ? primary.exth.authors
          : fallback.exth.authors;
      final subjects = primary.exth.subjects.isNotEmpty
          ? primary.exth.subjects
          : fallback.exth.subjects;

      return MobiMetadata(
        title: title,
        authors: List<String>.unmodifiable(authors),
        publisher: primary.exth.publisher ?? fallback.exth.publisher,
        description: _cleanHtmlDescription(
          primary.exth.description ?? fallback.exth.description,
        ),
        language: primary.exth.language ?? fallback.exth.language,
        publishDate: primary.exth.publishDate ?? fallback.exth.publishDate,
        subjects: List<String>.unmodifiable(subjects),
        isKf8: primary.isKf8,
      );
    } catch (_) {
      return null;
    } finally {
      await source.close();
    }
  }

  /// Quickly extracts embedded cover image bytes without decompressing book text.
  /// Always closes [source] before returning.
  static Future<Uint8List?> extractCoverBytes(
    RandomAccessByteSource source,
  ) async {
    try {
      final parsed = await _readEffectiveHeaders(source);
      if (parsed == null) return null;

      final firstImg =
          parsed.effectiveFirstImageIndex ?? parsed.mobi6.firstImageIndex;
      if (firstImg == null || firstImg >= parsed.palmDb.records.length) {
        return null;
      }

      final coverOffset = parsed.active.exth.coverOffset ??
          parsed.mobi6.exth.coverOffset ??
          parsed.active.exth.thumbOffset ??
          parsed.mobi6.exth.thumbOffset;

      if (coverOffset != null) {
        final targetIdx = firstImg + coverOffset;
        if (targetIdx >= 0 && targetIdx < parsed.palmDb.records.length) {
          final bytes = await _readRecord(source, parsed.palmDb, targetIdx);
          if (_isSupportedImageBytes(bytes)) return bytes;
        }
      }

      // Fallback: probe first few image records starting at firstImg.
      final maxProbe = math.min(parsed.palmDb.records.length, firstImg + 8);
      for (var i = firstImg; i < maxProbe; i++) {
        final bytes = await _readRecord(source, parsed.palmDb, i);
        if (_isSupportedImageBytes(bytes)) return bytes;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await source.close();
    }
  }

  /// Opens a `.mobi` or `.azw3` file for reflowable reading.
  /// Takes ownership of [source] (closes it on error or when [close] is called).
  static Future<MobiBookHandle> open(
    RandomAccessByteSource source, {
    String fallbackTitle = '',
  }) async {
    try {
      final parsed = await _readEffectiveHeaders(source);
      if (parsed == null) {
        throw const ParserFailure('无法识别的 MOBI / AZW3 文件格式');
      }

      final active = parsed.active;
      final mobi6 = parsed.mobi6;

      if (active.encryptionType != 0 || mobi6.encryptionType != 0) {
        throw const ParserFailure('这本书带有 DRM 版权保护，无法打开');
      }

      // Prepare HUFF/CDIC decoder if needed.
      _HuffCdicDecoder? huffDecoder;
      if (active.compression == 17480) {
        huffDecoder = await _loadHuffDecoder(source, parsed.palmDb, active);
      }

      // Decompress all text records.
      final textBuilder = BytesBuilder(copy: false);
      final firstTextRec = active.baseRecordIndex + 1;
      final lastTextRec = math.min(
        parsed.palmDb.records.length - 1,
        firstTextRec + active.textRecordCount - 1,
      );

      for (var i = firstTextRec; i <= lastTextRec; i++) {
        var rec = await _readRecord(source, parsed.palmDb, i);
        if (rec.isEmpty) continue;
        rec = _stripTrailingExtraData(rec, active.extraDataFlags);
        if (rec.isEmpty) continue;

        final Uint8List decoded;
        switch (active.compression) {
          case 1:
            decoded = rec;
          case 2:
            decoded = decompressPalmDoc(rec);
          case 17480:
            decoded = huffDecoder!.decompress(rec);
          default:
            throw ParserFailure(
              '不支持的 MOBI / AZW3 压缩算法 (type=${active.compression})',
            );
        }
        textBuilder.add(decoded);
      }

      var rawStream = textBuilder.takeBytes();
      if (active.textLength > 0 && rawStream.length > active.textLength) {
        rawStream = Uint8List.sublistView(rawStream, 0, active.textLength);
      }

      // In KF8, separate HTML flow (flow 0) and CSS flows via FDST table.
      Uint8List htmlBytes = rawStream;
      final stylesheets = <String>[];
      if (active.isKf8 && active.fdstIndex != null) {
        final fdstRecIdx = active.baseRecordIndex + active.fdstIndex!;
        if (fdstRecIdx > 0 && fdstRecIdx < parsed.palmDb.records.length) {
          final fdstBytes = await _readRecord(source, parsed.palmDb, fdstRecIdx);
          final flows = _parseFdstFlows(fdstBytes, rawStream.length);
          if (flows.isNotEmpty) {
            final (s0, e0) = flows.first;
            htmlBytes = Uint8List.sublistView(rawStream, s0, e0);
            for (var fi = 1; fi < flows.length; fi++) {
              final (sf, ef) = flows[fi];
              if (ef <= sf || ef - sf > 512 * 1024) continue;
              final flowText = _decodeMobiBytes(
                Uint8List.sublistView(rawStream, sf, ef),
                active.textEncoding,
              ).trim();
              if (_looksLikeCss(flowText)) {
                stylesheets.add(flowText);
              }
            }
          }
        }
      }

      final htmlStr = _decodeMobiBytes(htmlBytes, active.textEncoding);
      final normalizedHtml = _rewriteMobiImageReferences(htmlStr);

      final title = active.exth.updatedTitle ??
          active.fullName ??
          mobi6.exth.updatedTitle ??
          mobi6.fullName ??
          (parsed.palmDb.name.isNotEmpty ? parsed.palmDb.name : fallbackTitle);
      final effectiveTitle = title.trim().isEmpty ? 'Untitled' : title.trim();

      final authors = active.exth.authors.isNotEmpty
          ? active.exth.authors
          : mobi6.exth.authors;
      final author = authors.isEmpty ? null : authors.join(' / ');

      final chapters = _splitHtmlIntoChapters(
        normalizedHtml,
        fallbackTitle: effectiveTitle,
      );

      final encodingLabel = active.isKf8
          ? (active.textEncoding == 65001 ? 'UTF-8 (AZW3/KF8)' : 'AZW3/KF8')
          : (active.textEncoding == 65001 ? 'UTF-8 (MOBI)' : 'CP1252 (MOBI)');

      return MobiBookHandle._(
        source: source,
        palmDb: parsed.palmDb,
        firstImageIndex: parsed.effectiveFirstImageIndex,
        chapters: chapters,
        stylesheets: stylesheets,
        title: effectiveTitle,
        author: author,
        detectedEncoding: encodingLabel,
      );
    } catch (e) {
      await source.close();
      rethrow;
    }
  }

  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async {
    final idx = chapterIndex.clamp(0, _chapters.length - 1);
    final cached = _chapterCache.get(idx);
    if (cached != null) return cached;

    final slice = _chapters[idx];
    final parsed = epubHtmlToBlocks(
      slice.html,
      chapterZipPath: 'chapter_$idx.html',
      externalStylesheets: _stylesheets,
    );

    final blocks = parsed.blocks.isEmpty
        ? const <ReflowBlock>[ReflowParagraphBlock(text: '')]
        : parsed.blocks;

    final content = ReflowChapterContent(
      chapterIndex: idx,
      title: slice.title,
      blocks: blocks,
      anchors: parsed.anchors,
    );
    _chapterCache.put(idx, content);
    return content;
  }

  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) async {
    final firstImg = _firstImageIndex;
    if (firstImg == null) return null;

    final normalized = resourcePath.trim().replaceAll('\\', '/');
    final match = RegExp(r'mobi_img_(\d+)$').firstMatch(normalized);
    if (match == null) return null;

    final imgOffset = int.tryParse(match.group(1)!);
    if (imgOffset == null || imgOffset < 0) return null;

    final recIdx = firstImg + imgOffset;
    if (recIdx < 0 || recIdx >= _palmDb.records.length) return null;

    try {
      final bytes = await _readRecord(_source, _palmDb, recIdx);
      return _isSupportedImageBytes(bytes) ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    _chapterCache.clear();
    await _source.close();
  }

  // ---------------------------------------------------------------------------
  // PalmDOC LZ77 Decompression (exposed for unit tests)
  // ---------------------------------------------------------------------------

  static Uint8List decompressPalmDoc(Uint8List input) {
    final out = <int>[];
    var i = 0;
    final len = input.length;

    while (i < len) {
      final b = input[i++];
      if (b == 0x00 || (b >= 0x09 && b <= 0x7F)) {
        out.add(b);
      } else if (b >= 0x01 && b <= 0x08) {
        final count = math.min(b, len - i);
        for (var k = 0; k < count; k++) {
          out.add(input[i++]);
        }
      } else if (b >= 0x80 && b <= 0xBF) {
        if (i >= len) break;
        final next = input[i++];
        final pair = ((b << 8) | next) & 0x3FFF;
        final distance = pair >> 3;
        final copyLen = (pair & 0x07) + 3;
        if (distance <= 0 || distance > out.length) continue;
        for (var k = 0; k < copyLen; k++) {
          out.add(out[out.length - distance]);
        }
      } else {
        // 0xC0..0xFF: space + (b ^ 0x80)
        out.add(0x20);
        out.add(b ^ 0x80);
      }
    }

    return Uint8List.fromList(out);
  }

  // ---------------------------------------------------------------------------
  // Header & Record Parsing
  // ---------------------------------------------------------------------------

  static Future<
      ({
        _PalmDbHeader palmDb,
        _MobiHeader mobi6,
        _MobiHeader active,
        int? effectiveFirstImageIndex,
      })?> _readEffectiveHeaders(RandomAccessByteSource source) async {
    final palmDb = await _readPalmDbHeader(source);
    if (palmDb == null || palmDb.records.isEmpty) return null;

    final rec0 = await _readRecord(source, palmDb, 0);
    final mobi6 = _parseMobiHeader(rec0, baseRecordIndex: 0);
    if (mobi6 == null) return null;

    var active = mobi6;
    final boundary = mobi6.exth.kf8Boundary;
    if (boundary != null &&
        boundary > 0 &&
        boundary + 1 < palmDb.records.length) {
      final boundaryRec = await _readRecord(source, palmDb, boundary);
      if (_asciiPrefixEquals(boundaryRec, 0, 'BOUNDARY')) {
        final kf8Rec0 = await _readRecord(source, palmDb, boundary + 1);
        final kf8Header =
            _parseMobiHeader(kf8Rec0, baseRecordIndex: boundary + 1);
        if (kf8Header != null) {
          active = kf8Header;
        }
      }
    }

    // In Joint MOBI/KF8 files, shared images live at mobi6.firstImageIndex.
    int? effectiveFirstImageIndex;
    if (mobi6.firstImageIndex != null &&
        mobi6.firstImageIndex! < palmDb.records.length) {
      effectiveFirstImageIndex = mobi6.firstImageIndex;
    } else if (active.firstImageIndex != null &&
        active.firstImageIndex! < palmDb.records.length) {
      effectiveFirstImageIndex = active.firstImageIndex;
    }

    return (
      palmDb: palmDb,
      mobi6: mobi6,
      active: active,
      effectiveFirstImageIndex: effectiveFirstImageIndex,
    );
  }

  static Future<_PalmDbHeader?> _readPalmDbHeader(
    RandomAccessByteSource source,
  ) async {
    final fileSize = source.length;
    if (fileSize < 78) return null;

    final head = await source.readRange(0, 78);
    if (head.length < 78) return null;

    final bd = ByteData.sublistView(head);
    final numRecords = bd.getUint16(76, Endian.big);
    if (numRecords <= 0 || numRecords > 65535) return null;

    final tableSize = numRecords * 8;
    if (78 + tableSize > fileSize) return null;

    final type = _readAscii(head, 60, 4);
    final creator = _readAscii(head, 64, 4);
    if (!((type == 'BOOK' && creator == 'MOBI') ||
        (type == 'TEXt' && creator == 'REAd'))) {
      return null;
    }

    // Trim NUL-terminated database name.
    var nameEnd = 32;
    for (var i = 0; i < 32; i++) {
      if (head[i] == 0) {
        nameEnd = i;
        break;
      }
    }
    final name = utf8
        .decode(head.sublist(0, nameEnd), allowMalformed: true)
        .replaceAll('_', ' ')
        .trim();

    final tableBytes = await source.readRange(78, tableSize);
    if (tableBytes.length < tableSize) return null;
    final tbd = ByteData.sublistView(tableBytes);

    final offsets = <int>[];
    for (var i = 0; i < numRecords; i++) {
      offsets.add(tbd.getUint32(i * 8, Endian.big));
    }

    final records = <_PalmRecordEntry>[];
    for (var i = 0; i < numRecords; i++) {
      final start = offsets[i];
      final end = (i + 1 < numRecords) ? offsets[i + 1] : fileSize;
      if (start < 0 || start > fileSize) {
        records.add(const _PalmRecordEntry(offset: 0, length: 0));
      } else {
        final clampedEnd = end.clamp(start, fileSize);
        records.add(_PalmRecordEntry(offset: start, length: clampedEnd - start));
      }
    }

    return _PalmDbHeader(
      name: name,
      type: type,
      creator: creator,
      records: records,
    );
  }

  static Future<Uint8List> _readRecord(
    RandomAccessByteSource source,
    _PalmDbHeader palmDb,
    int index,
  ) async {
    if (index < 0 || index >= palmDb.records.length) return Uint8List(0);
    final entry = palmDb.records[index];
    if (entry.length <= 0) return Uint8List(0);
    return source.readRange(entry.offset, entry.length);
  }

  static _MobiHeader? _parseMobiHeader(
    Uint8List rec0, {
    required int baseRecordIndex,
  }) {
    if (rec0.length < 16) return null;
    final bd = ByteData.sublistView(rec0);

    final compression = bd.getUint16(0, Endian.big);
    final textLength = bd.getUint32(4, Endian.big);
    final textRecordCount = bd.getUint16(8, Endian.big);
    final maxRecordSize = bd.getUint16(10, Endian.big);
    final encryptionType = bd.getUint16(12, Endian.big);

    var textEncoding = 65001;
    var mobiVersion = 6;
    String? fullName;
    int? firstImageIndex;
    int? huffRecordOffset;
    var huffRecordCount = 0;
    int? fdstIndex;
    var extraDataFlags = 0;
    final exth = _ExthData();

    if (rec0.length >= 24 && _asciiPrefixEquals(rec0, 16, 'MOBI')) {
      final mobiHeaderLength = bd.getUint32(20, Endian.big);
      if (rec0.length >= 32) {
        textEncoding = bd.getUint32(28, Endian.big);
      }
      if (rec0.length >= 40) {
        mobiVersion = bd.getUint32(36, Endian.big);
      }
      if (rec0.length >= 92) {
        final fnOffset = bd.getUint32(84, Endian.big);
        final fnLength = bd.getUint32(88, Endian.big);
        if (fnLength > 0 && fnOffset + fnLength <= rec0.length) {
          final rawName = _decodeMobiBytes(
            Uint8List.sublistView(rec0, fnOffset, fnOffset + fnLength),
            textEncoding,
          ).trim();
          if (rawName.isNotEmpty) fullName = rawName;
        }
      }
      if (rec0.length >= 112) {
        final imgIdx = bd.getUint32(108, Endian.big);
        if (imgIdx != 0xFFFFFFFF) {
          firstImageIndex = imgIdx;
        }
      }
      if (rec0.length >= 120) {
        final hOff = bd.getUint32(112, Endian.big);
        final hCnt = bd.getUint32(116, Endian.big);
        if (hOff != 0xFFFFFFFF && hCnt > 0) {
          huffRecordOffset = hOff;
          huffRecordCount = hCnt;
        }
      }
      if (mobiVersion >= 8 && mobiHeaderLength >= 180 && rec0.length >= 196) {
        final fdst = bd.getUint32(192, Endian.big);
        if (fdst != 0xFFFFFFFF && fdst > 0) {
          fdstIndex = fdst;
        }
      }
      if (mobiHeaderLength >= 228 && rec0.length >= 244) {
        extraDataFlags = bd.getUint16(242, Endian.big);
      }

      if (rec0.length >= 132) {
        final exthFlags = bd.getUint32(128, Endian.big);
        if ((exthFlags & 0x40) != 0) {
          final exthStart = 16 + mobiHeaderLength;
          _parseExth(rec0, exthStart, textEncoding, exth);
        }
      }
    }

    return _MobiHeader(
      baseRecordIndex: baseRecordIndex,
      compression: compression,
      textLength: textLength,
      textRecordCount: textRecordCount,
      maxRecordSize: maxRecordSize,
      encryptionType: encryptionType,
      textEncoding: textEncoding,
      mobiVersion: mobiVersion,
      fullName: fullName,
      firstImageIndex: firstImageIndex,
      huffRecordOffset: huffRecordOffset,
      huffRecordCount: huffRecordCount,
      fdstIndex: fdstIndex,
      extraDataFlags: extraDataFlags,
      exth: exth,
    );
  }

  static void _parseExth(
    Uint8List rec0,
    int exthStart,
    int textEncoding,
    _ExthData out,
  ) {
    if (exthStart + 12 > rec0.length) return;
    if (!_asciiPrefixEquals(rec0, exthStart, 'EXTH')) return;

    final bd = ByteData.sublistView(rec0);
    final recordCount = bd.getUint32(exthStart + 8, Endian.big);
    var pos = exthStart + 12;

    for (var i = 0; i < recordCount; i++) {
      if (pos + 8 > rec0.length) break;
      final type = bd.getUint32(pos, Endian.big);
      final length = bd.getUint32(pos + 4, Endian.big);
      if (length < 8 || pos + length > rec0.length) break;

      final data = Uint8List.sublistView(rec0, pos + 8, pos + length);
      pos += length;

      switch (type) {
        case 100: // Author
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty && !out.authors.contains(s)) out.authors.add(s);
        case 101: // Publisher
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty) out.publisher = s;
        case 103: // Description
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty) out.description = s;
        case 105: // Subject
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty && !out.subjects.contains(s)) out.subjects.add(s);
        case 106: // Publishing date
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty) out.publishDate = s;
        case 121: // KF8 boundary record index
          if (data.length >= 4) {
            final v = ByteData.sublistView(data).getUint32(0, Endian.big);
            if (v != 0xFFFFFFFF) out.kf8Boundary = v;
          }
        case 201: // Cover offset
          if (data.length >= 4) {
            final v = ByteData.sublistView(data).getUint32(0, Endian.big);
            if (v != 0xFFFFFFFF) out.coverOffset = v;
          }
        case 202: // Thumbnail offset
          if (data.length >= 4) {
            final v = ByteData.sublistView(data).getUint32(0, Endian.big);
            if (v != 0xFFFFFFFF) out.thumbOffset = v;
          }
        case 503: // Updated title
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty) out.updatedTitle = s;
        case 524: // Language
          final s = _decodeMobiBytes(data, textEncoding).trim();
          if (s.isNotEmpty) out.language = s;
      }
    }
  }

  static Uint8List _stripTrailingExtraData(Uint8List rec, int flags) {
    if (flags == 0 || rec.isEmpty) return rec;
    var end = rec.length;

    // Bits 1..15: backward variable-width integer lengths.
    for (var bit = 15; bit >= 1; bit--) {
      if ((flags & (1 << bit)) != 0) {
        if (end <= 0) return Uint8List(0);
        var size = 0;
        var shift = 0;
        var pos = end - 1;
        while (pos >= 0 && shift < 28) {
          final b = rec[pos--];
          size |= (b & 0x7F) << shift;
          shift += 7;
          if ((b & 0x80) != 0) break;
        }
        if (size > 0 && size <= end) {
          end -= size;
        }
      }
    }

    // Bit 0: multibyte character overlap count.
    if ((flags & 1) != 0 && end > 0) {
      final overlap = (rec[end - 1] & 0x03) + 1;
      if (overlap <= end) {
        end -= overlap;
      }
    }

    return end == rec.length ? rec : Uint8List.sublistView(rec, 0, end);
  }

  static List<(int, int)> _parseFdstFlows(Uint8List fdst, int streamLength) {
    if (fdst.length < 12 || !_asciiPrefixEquals(fdst, 0, 'FDST')) {
      return const [];
    }
    final bd = ByteData.sublistView(fdst);
    final secOffset = bd.getUint32(4, Endian.big);
    final secCount = bd.getUint32(8, Endian.big);
    if (secCount <= 0 || secOffset + secCount * 8 > fdst.length) {
      return const [];
    }

    final result = <(int, int)>[];
    for (var i = 0; i < secCount; i++) {
      final start = bd.getUint32(secOffset + i * 8, Endian.big);
      final end = bd.getUint32(secOffset + i * 8 + 4, Endian.big);
      if (start >= 0 && end >= start && end <= streamLength) {
        result.add((start, end));
      }
    }
    return result;
  }

  static Future<_HuffCdicDecoder> _loadHuffDecoder(
    RandomAccessByteSource source,
    _PalmDbHeader palmDb,
    _MobiHeader header,
  ) async {
    final rawOff = header.huffRecordOffset;
    if (rawOff == null || header.huffRecordCount < 2) {
      throw const ParserFailure('MOBI / AZW3 HUFF 字典头缺失，无法解压');
    }

    // In Joint KF8 files, huffRecordOffset may be relative to baseRecordIndex
    // or absolute; probe both.
    var huffStart = header.baseRecordIndex + rawOff;
    var huffBytes = await _readRecord(source, palmDb, huffStart);
    if (!_asciiPrefixEquals(huffBytes, 0, 'HUFF')) {
      huffStart = rawOff;
      huffBytes = await _readRecord(source, palmDb, huffStart);
    }
    if (!_asciiPrefixEquals(huffBytes, 0, 'HUFF')) {
      throw const ParserFailure('MOBI / AZW3 HUFF 字典头无效，无法解压');
    }

    final cdics = <Uint8List>[];
    for (var i = 1; i < header.huffRecordCount; i++) {
      final cdic = await _readRecord(source, palmDb, huffStart + i);
      if (_asciiPrefixEquals(cdic, 0, 'CDIC')) {
        cdics.add(cdic);
      }
    }
    if (cdics.isEmpty) {
      throw const ParserFailure('MOBI / AZW3 CDIC 字典记录缺失，无法解压');
    }
    return _HuffCdicDecoder(huffBytes, cdics);
  }

  // ---------------------------------------------------------------------------
  // HTML Preprocessing & Chapter Splitting
  // ---------------------------------------------------------------------------

  static final RegExp _recindexImgPattern = RegExp(
    r'<img\b([^>]*?)\brecindex\s*=\s*["\x27]?(\d+)["\x27]?([^>]*)>',
    caseSensitive: false,
  );

  static final RegExp _kindleEmbedPattern = RegExp(
    r'''(src|href|xlink:href)\s*=\s*(["'])kindle:embed:([0-9a-zA-Z]+)(?:\?[^"']*)?\2''',
    caseSensitive: false,
  );

  static final RegExp _pagebreakPattern = RegExp(
    r'<mbp:pagebreak\b[^>]*\/?>|<div\b[^>]*class\s*=\s*["\x27][^"\x27]*mbp_pagebreak[^"\x27]*["\x27][^>]*>\s*</div>',
    caseSensitive: false,
  );

  static final RegExp _headingSplitPattern = RegExp(
    r'(?=<h[12]\b[^>]*>)',
    caseSensitive: false,
  );

  static final RegExp _headingTitlePattern = RegExp(
    r'<h[1-3]\b[^>]*>([\s\S]*?)</h[1-3]>',
    caseSensitive: false,
  );

  static String _rewriteMobiImageReferences(String html) {
    // 1. Rewrite <img recindex="00001"> -> <img src="mobi_img_0">
    var out = html.replaceAllMapped(_recindexImgPattern, (m) {
      final before = m.group(1) ?? '';
      final idxStr = m.group(2) ?? '';
      final after = m.group(3) ?? '';
      final idx1 = int.tryParse(idxStr);
      if (idx1 == null || idx1 <= 0) return m.group(0)!;
      final imgKey = 'mobi_img_${idx1 - 1}';
      // Remove any existing src attribute to avoid duplicates.
      final cleanedAttrs = '$before $after'.replaceAll(
        RegExp(r'''\bsrc\s*=\s*["'][^"']*["']''', caseSensitive: false),
        '',
      );
      return '<img src="$imgKey"$cleanedAttrs>';
    });

    // 2. Rewrite kindle:embed:XXXX (base-32 1-based index) -> mobi_img_<idx-1>
    out = out.replaceAllMapped(_kindleEmbedPattern, (m) {
      final attr = m.group(1)!;
      final quote = m.group(2)!;
      final b32 = m.group(3)!;
      final idx1 = int.tryParse(b32, radix: 32);
      if (idx1 == null || idx1 <= 0) return m.group(0)!;
      return '$attr=${quote}mobi_img_${idx1 - 1}$quote';
    });

    return out;
  }

  static List<_MobiChapterSlice> _splitHtmlIntoChapters(
    String html, {
    required String fallbackTitle,
  }) {
    // Strip outer <html>/<head>/<body> wrappers so chapter fragments parse cleanly.
    final bodyMatch = RegExp(
      r'<body\b[^>]*>([\s\S]*?)</body>',
      caseSensitive: false,
    ).firstMatch(html);
    final bodyHtml = bodyMatch != null ? bodyMatch.group(1)! : html;

    // 1. Primary split: <mbp:pagebreak/>
    var rawParts = bodyHtml.split(_pagebreakPattern);
    rawParts = rawParts.where(_hasVisibleHtmlContent).toList();

    // 2. Secondary split: <h1> / <h2> if no pagebreaks found.
    if (rawParts.length <= 1) {
      final headingParts = bodyHtml
          .split(_headingSplitPattern)
          .where(_hasVisibleHtmlContent)
          .toList();
      if (headingParts.length >= 2) {
        rawParts = headingParts;
      }
    }

    // 3. Chunk any overly large chapter (> 40,000 chars) so pagination stays instant.
    final normalizedParts = <String>[];
    for (final part in rawParts) {
      if (part.length > 40000) {
        normalizedParts.addAll(_chunkLargeHtml(part, targetChars: 18000));
      } else {
        normalizedParts.add(part);
      }
    }

    if (normalizedParts.isEmpty) {
      return [
        _MobiChapterSlice(
          title: fallbackTitle,
          html: bodyHtml,
          byteWeight: math.max(500, bodyHtml.length),
        ),
      ];
    }

    final chapters = <_MobiChapterSlice>[];
    for (var i = 0; i < normalizedParts.length; i++) {
      final part = normalizedParts[i];
      final title = _extractChapterTitle(
        part,
        fallback: normalizedParts.length == 1
            ? fallbackTitle
            : '第 ${i + 1} 章',
      );
      chapters.add(
        _MobiChapterSlice(
          title: title,
          html: part,
          byteWeight: math.max(500, part.length),
        ),
      );
    }
    return chapters;
  }

  static bool _hasVisibleHtmlContent(String html) {
    if (html.trim().isEmpty) return false;
    if (RegExp(r'<img\b|<image\b|<svg\b', caseSensitive: false).hasMatch(html)) {
      return true;
    }
    final stripped = html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .trim();
    return stripped.isNotEmpty;
  }

  static List<String> _chunkLargeHtml(
    String html, {
    required int targetChars,
  }) {
    final chunks = <String>[];
    var start = 0;
    final closeTagPattern = RegExp(r'</(?:p|div|blockquote|li|h[1-6])>', caseSensitive: false);

    while (start < html.length) {
      if (html.length - start <= targetChars + 4000) {
        final tail = html.substring(start);
        if (_hasVisibleHtmlContent(tail)) chunks.add(tail);
        break;
      }

      var cut = start + targetChars;
      final match = closeTagPattern.firstMatch(html.substring(cut));
      if (match != null && match.end < 8000) {
        cut += match.end;
      } else {
        final nextClose = html.indexOf('>', cut);
        if (nextClose != -1 && nextClose - cut < 500) {
          cut = nextClose + 1;
        }
      }

      final slice = html.substring(start, cut);
      if (_hasVisibleHtmlContent(slice)) chunks.add(slice);
      start = cut;
    }

    return chunks;
  }

  static String _extractChapterTitle(
    String html, {
    required String fallback,
  }) {
    final hMatch = _headingTitlePattern.firstMatch(html);
    if (hMatch != null) {
      final text = html_parser.parseFragment(hMatch.group(1)!).text?.trim();
      if (text != null && text.isNotEmpty) {
        return _truncateTitle(text);
      }
    }

    // Fallback: first short non-empty text line.
    final snippet = html.length > 600 ? html.substring(0, 600) : html;
    final plain = html_parser.parseFragment(snippet).text ?? '';
    for (final line in plain.split('\n')) {
      final t = line.trim();
      if (t.isNotEmpty && t.length <= 48) {
        return _truncateTitle(t);
      }
      if (t.isNotEmpty) break;
    }
    return fallback;
  }

  static String _truncateTitle(String raw) {
    final singleLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 48) return singleLine;
    return '${singleLine.substring(0, 47)}…';
  }

  // ---------------------------------------------------------------------------
  // Utilities
  // ---------------------------------------------------------------------------

  static String _decodeMobiBytes(Uint8List bytes, int textEncoding) {
    if (bytes.isEmpty) return '';
    if (textEncoding == 65001) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    if (textEncoding == 1252) {
      return _decodeCp1252(bytes);
    }
    return TextEncodingDetector.decodeBytes(bytes).text;
  }

  static String _decodeCp1252(Uint8List bytes) {
    // Windows-1252 extensions in 0x80..0x9F.
    const cp1252Extra = <int, int>{
      0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E,
      0x85: 0x2026, 0x86: 0x2020, 0x87: 0x2021, 0x88: 0x02C6,
      0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152,
      0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C,
      0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014,
      0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A,
      0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178,
    };
    final codes = List<int>.filled(bytes.length, 0);
    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      codes[i] = cp1252Extra[b] ?? b;
    }
    return String.fromCharCodes(codes);
  }

  static String? _cleanHtmlDescription(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final text = html_parser.parseFragment(raw).text?.trim();
    if (text == null || text.isEmpty) return null;
    return text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  }

  static bool _looksLikeCss(String text) {
    if (text.isEmpty || text.startsWith('<')) return false;
    return text.contains('{') && text.contains('}') && text.contains(':');
  }

  static bool _isSupportedImageBytes(Uint8List bytes) {
    if (bytes.length < 4) return false;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // GIF: 47 49 46 38
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        _asciiPrefixEquals(bytes, 0, 'RIFF') &&
        _asciiPrefixEquals(bytes, 8, 'WEBP')) {
      return true;
    }
    // BMP: 42 4D
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) return true;
    return false;
  }

  static bool _asciiPrefixEquals(Uint8List bytes, int offset, String ascii) {
    if (offset < 0 || offset + ascii.length > bytes.length) return false;
    for (var i = 0; i < ascii.length; i++) {
      if (bytes[offset + i] != ascii.codeUnitAt(i)) return false;
    }
    return true;
  }

  static String _readAscii(Uint8List bytes, int offset, int length) {
    if (offset < 0 || offset + length > bytes.length) return '';
    return String.fromCharCodes(bytes.sublist(offset, offset + length));
  }
}

/// Pure-Dart HUFF/CDIC decompressor (`compression == 17480`) for Kindle MOBI/AZW3.
class _HuffCdicDecoder {
  _HuffCdicDecoder(Uint8List huff, List<Uint8List> cdics) {
    final hbd = ByteData.sublistView(huff);
    final off1 = hbd.getUint32(8, Endian.big);
    final off2 = hbd.getUint32(12, Endian.big);

    _dict1CodeLen = Uint8List(256);
    _dict1Term = Uint8List(256);
    _dict1MaxCode = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      final pos = off1 + i * 4;
      if (pos + 4 > huff.length) break;
      final v = hbd.getUint32(pos, Endian.big);
      _dict1CodeLen[i] = v & 0x1F;
      _dict1Term[i] = (v & 0x80) != 0 ? 1 : 0;
      _dict1MaxCode[i] = v >> 8;
    }

    _minCode = List<BigInt>.filled(33, BigInt.zero);
    _maxCode = List<BigInt>.filled(33, BigInt.zero);
    for (var codelen = 1; codelen <= 32; codelen++) {
      final idx = (codelen - 1) * 2;
      final pos = off2 + idx * 4;
      if (pos + 8 > huff.length) break;
      final minC = hbd.getUint32(pos, Endian.big);
      final maxC = hbd.getUint32(pos + 4, Endian.big);
      _minCode[codelen] = BigInt.from(minC) << (32 - codelen);
      _maxCode[codelen] =
          ((BigInt.from(maxC) + BigInt.one) << (32 - codelen)) - BigInt.one;
    }

    _dictionary = <({Uint8List bytes, bool resolved})>[];
    for (final cdic in cdics) {
      if (cdic.length < 16) continue;
      final cbd = ByteData.sublistView(cdic);
      final phrases = cbd.getUint32(8, Endian.big);
      final bits = cbd.getUint32(12, Endian.big);
      final n = math.min(1 << bits, phrases - _dictionary.length);
      for (var i = 0; i < n; i++) {
        final offPos = 16 + i * 2;
        if (offPos + 2 > cdic.length) break;
        final phraseOff = 16 + cbd.getUint16(offPos, Endian.big);
        if (phraseOff + 2 > cdic.length) break;
        final lenAndFlag = cbd.getUint16(phraseOff, Endian.big);
        final resolved = (lenAndFlag & 0x8000) != 0;
        final sliceLen = lenAndFlag & 0x7FFF;
        if (phraseOff + 2 + sliceLen > cdic.length) break;
        _dictionary.add((
          bytes: Uint8List.sublistView(
            cdic,
            phraseOff + 2,
            phraseOff + 2 + sliceLen,
          ),
          resolved: resolved,
        ));
      }
    }
  }

  late final Uint8List _dict1CodeLen;
  late final Uint8List _dict1Term;
  late final Uint32List _dict1MaxCode;
  late final List<BigInt> _minCode;
  late final List<BigInt> _maxCode;
  late final List<({Uint8List bytes, bool resolved})> _dictionary;

  Uint8List decompress(Uint8List input, {int depth = 0}) {
    if (depth > 32 || input.isEmpty) return Uint8List(0);

    final out = BytesBuilder(copy: false);
    final totalBits = input.length * 8;
    var bitPos = 0;

    while (bitPos < totalBits) {
      final peek32 = _readBits32(input, bitPos);
      final top8 = (peek32 >> 24).toInt() & 0xFF;
      var codelen = _dict1CodeLen[top8];
      final term = _dict1Term[top8] != 0;
      var maxcode = BigInt.from(_dict1MaxCode[top8]);

      if (!term) {
        while (codelen < 32 && peek32 < _minCode[codelen]) {
          codelen++;
        }
        if (codelen < 1 || codelen > 32) break;
        maxcode = _maxCode[codelen];
      } else {
        if (codelen < 1 || codelen > 32) break;
        maxcode = ((maxcode + BigInt.one) << (32 - codelen)) - BigInt.one;
      }

      if (bitPos + codelen > totalBits) break;
      bitPos += codelen;

      final dictIdx = ((maxcode - peek32) >> (32 - codelen)).toInt();
      if (dictIdx < 0 || dictIdx >= _dictionary.length) break;

      var entry = _dictionary[dictIdx];
      if (!entry.resolved) {
        final expanded = decompress(entry.bytes, depth: depth + 1);
        entry = (bytes: expanded, resolved: true);
        _dictionary[dictIdx] = entry;
      }
      out.add(entry.bytes);
    }

    return out.takeBytes();
  }

  static BigInt _readBits32(Uint8List data, int bitPos) {
    final byteIdx = bitPos >> 3;
    final bitOffset = bitPos & 7;
    var acc = BigInt.zero;
    for (var i = 0; i < 5; i++) {
      final b = (byteIdx + i < data.length) ? data[byteIdx + i] : 0;
      acc = (acc << 8) | BigInt.from(b);
    }
    return (acc >> (8 - bitOffset)) & BigInt.from(0xFFFFFFFF);
  }
}
