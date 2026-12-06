import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/core/constants/media_constants.dart';
import 'package:media_nook/core/errors/app_failure.dart';
import 'package:media_nook/data/parsers/mobi_parser.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';

class _InMemoryRandomAccess implements RandomAccessByteSource {
  _InMemoryRandomAccess(this._bytes);
  final Uint8List _bytes;
  bool closed = false;

  @override
  int get length => _bytes.length;

  @override
  Future<Uint8List> readRange(int offset, int length) async {
    if (offset < 0 || offset >= _bytes.length || length <= 0) {
      return Uint8List(0);
    }
    final end = (offset + length).clamp(offset, _bytes.length);
    return Uint8List.sublistView(_bytes, offset, end);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

/// Minimal valid 1x1 PNG bytes for embedded cover/image tests.
final Uint8List _samplePngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
  0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
  0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D,
  0xB0, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
  0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Simple PalmDOC LZ77 encoder for test fixtures (uses space+char & literal runs).
Uint8List _encodePalmDocSimple(Uint8List plain) {
  final out = <int>[];
  var i = 0;
  while (i < plain.length) {
    final b = plain[i];
    // Encode space + ASCII letter as 0xC0..0xFF pair.
    if (b == 0x20 &&
        i + 1 < plain.length &&
        plain[i + 1] >= 0x40 &&
        plain[i + 1] <= 0x7F) {
      out.add(plain[i + 1] ^ 0x80);
      i += 2;
      continue;
    }
    if (b == 0x00 || (b >= 0x09 && b <= 0x7F)) {
      out.add(b);
      i++;
    } else {
      // Literal run of up to 8 high bytes.
      final runStart = i;
      while (i < plain.length &&
          i - runStart < 8 &&
          plain[i] != 0x00 &&
          !(plain[i] >= 0x09 && plain[i] <= 0x7F)) {
        i++;
      }
      final count = i - runStart;
      out.add(count);
      for (var k = runStart; k < i; k++) {
        out.add(plain[k]);
      }
    }
  }
  return Uint8List.fromList(out);
}

Uint8List _buildExthRecord(int type, Uint8List data) {
  final totalLen = 8 + data.length;
  final out = Uint8List(totalLen);
  final bd = ByteData.sublistView(out);
  bd.setUint32(0, type, Endian.big);
  bd.setUint32(4, totalLen, Endian.big);
  out.setRange(8, totalLen, data);
  return out;
}

Uint8List _uint32Bytes(int value) {
  final b = Uint8List(4);
  ByteData.sublistView(b).setUint32(0, value, Endian.big);
  return b;
}

Uint8List _buildMobiRecord0({
  required int compression,
  required int textLength,
  required int textRecordCount,
  int encryptionType = 0,
  int mobiVersion = 6,
  required String fullName,
  int firstImageIndex = 0xFFFFFFFF,
  int fdstIndex = 0xFFFFFFFF,
  List<(int, Uint8List)> exthEntries = const [],
}) {
  const mobiHeaderLen = 232;
  final exthBuilder = BytesBuilder();
  if (exthEntries.isNotEmpty) {
    final body = BytesBuilder();
    for (final (type, data) in exthEntries) {
      body.add(_buildExthRecord(type, data));
    }
    final bodyBytes = body.takeBytes();
    final header = Uint8List(12);
    header.setRange(0, 4, ascii.encode('EXTH'));
    final hbd = ByteData.sublistView(header);
    hbd.setUint32(4, 12 + bodyBytes.length, Endian.big);
    hbd.setUint32(8, exthEntries.length, Endian.big);
    exthBuilder.add(header);
    exthBuilder.add(bodyBytes);
  }
  final exthBytes = exthBuilder.takeBytes();
  final fullNameBytes = utf8.encode(fullName);
  final fullNameOffset = 16 + mobiHeaderLen + exthBytes.length;

  final totalLen = fullNameOffset + fullNameBytes.length;
  final rec0 = Uint8List(totalLen);
  final bd = ByteData.sublistView(rec0);

  // PalmDOC header (0..15)
  bd.setUint16(0, compression, Endian.big);
  bd.setUint32(4, textLength, Endian.big);
  bd.setUint16(8, textRecordCount, Endian.big);
  bd.setUint16(10, 4096, Endian.big);
  bd.setUint16(12, encryptionType, Endian.big);

  // MOBI header (16..16+mobiHeaderLen-1)
  rec0.setRange(16, 20, ascii.encode('MOBI'));
  bd.setUint32(20, mobiHeaderLen, Endian.big);
  bd.setUint32(24, 2, Endian.big); // MOBI book
  bd.setUint32(28, 65001, Endian.big); // UTF-8
  bd.setUint32(36, mobiVersion, Endian.big);
  bd.setUint32(84, fullNameOffset, Endian.big);
  bd.setUint32(88, fullNameBytes.length, Endian.big);
  bd.setUint32(108, firstImageIndex, Endian.big);
  bd.setUint32(112, 0xFFFFFFFF, Endian.big);
  bd.setUint32(116, 0, Endian.big);
  bd.setUint32(128, exthEntries.isNotEmpty ? 0x50 : 0, Endian.big);
  bd.setUint32(192, fdstIndex, Endian.big);

  if (exthBytes.isNotEmpty) {
    rec0.setRange(16 + mobiHeaderLen, fullNameOffset, exthBytes);
  }
  rec0.setRange(fullNameOffset, totalLen, fullNameBytes);
  return rec0;
}

Uint8List _buildPalmDb(String dbName, List<Uint8List> records) {
  final headerSize = 78 + records.length * 8;
  var offset = headerSize;
  final offsets = <int>[];
  for (final r in records) {
    offsets.add(offset);
    offset += r.length;
  }

  final out = Uint8List(offset);
  final nameBytes = utf8.encode(dbName);
  final copyLen = nameBytes.length.clamp(0, 31);
  out.setRange(0, copyLen, nameBytes.sublist(0, copyLen));
  out.setRange(60, 64, ascii.encode('BOOK'));
  out.setRange(64, 68, ascii.encode('MOBI'));

  final bd = ByteData.sublistView(out);
  bd.setUint16(76, records.length, Endian.big);
  for (var i = 0; i < records.length; i++) {
    bd.setUint32(78 + i * 8, offsets[i], Endian.big);
    bd.setUint32(78 + i * 8 + 4, i, Endian.big);
  }
  for (var i = 0; i < records.length; i++) {
    out.setRange(offsets[i], offsets[i] + records[i].length, records[i]);
  }
  return out;
}

void main() {
  group('MediaConstants & MediaSubType for MOBI/AZW3', () {
    test('recognizes .mobi and .azw3 as book extensions and enum values', () {
      expect(MediaConstants.isBookExtension('.mobi'), isTrue);
      expect(MediaConstants.isBookExtension('.AZW3'), isTrue);
      expect(MediaSubType.fromValue('mobi'), MediaSubType.mobi);
      expect(MediaSubType.fromValue('azw3'), MediaSubType.azw3);
    });
  });

  group('MobiBookHandle PalmDOC LZ77 decompression', () {
    test('decodes literals, space-char pairs, and overlapping back-references',
        () {
      // "ABABABAB X" encoded as:
      // 'A'(0x41), 'B'(0x42), back-ref dist=2 len=6 -> pair=(2<<3)|(6-3)=19=0x0013 -> 0x80,0x13
      // space+'X' -> 0x58 ^ 0x80 = 0xD8
      final compressed = Uint8List.fromList([0x41, 0x42, 0x80, 0x13, 0xD8]);
      final decoded = MobiBookHandle.decompressPalmDoc(compressed);
      expect(utf8.decode(decoded), 'ABABABAB X');
    });
  });

  group('MobiBookHandle MOBI6 parsing', () {
    late Uint8List mobiBytes;

    setUp(() {
      const html = '''
<html><body>
<h1>第一章 启程</h1>
<p>这是第一章的正文内容，包含中文与英文 Sample Text。</p>
<img recindex="00001" alt="插图一"/>
<mbp:pagebreak/>
<h1>第二章 旅途</h1>
<p>这是第二章的正文内容。</p>
</body></html>
''';
      final plainBytes = Uint8List.fromList(utf8.encode(html));
      final compressed = _encodePalmDocSimple(plainBytes);

      // Record 0: MOBI header, Record 1: compressed text, Record 2: PNG image (firstImageIndex=2)
      final rec0 = _buildMobiRecord0(
        compression: 2,
        textLength: plainBytes.length,
        textRecordCount: 1,
        fullName: 'Fallback Title',
        firstImageIndex: 2,
        exthEntries: [
          (503, Uint8List.fromList(utf8.encode('示例电子书'))),
          (100, Uint8List.fromList(utf8.encode('示例作者'))),
          (101, Uint8List.fromList(utf8.encode('示例出版社'))),
          (103, Uint8List.fromList(utf8.encode('<p>一段测试简介。</p>'))),
          (105, Uint8List.fromList(utf8.encode('科幻'))),
          (106, Uint8List.fromList(utf8.encode('2026-01-01'))),
          (524, Uint8List.fromList(utf8.encode('zh'))),
          (201, _uint32Bytes(0)), // coverOffset = 0 -> Record 2
        ],
      );

      mobiBytes = _buildPalmDb('Sample_Mobi', [rec0, compressed, _samplePngBytes]);
    });

    test('reads EXTH metadata and extracts cover without full decompression',
        () async {
      final meta = await MobiBookHandle.readMetadata(
        _InMemoryRandomAccess(mobiBytes),
      );
      expect(meta, isNotNull);
      expect(meta!.title, '示例电子书');
      expect(meta.authors, ['示例作者']);
      expect(meta.publisher, '示例出版社');
      expect(meta.description, '一段测试简介。');
      expect(meta.language, 'zh');
      expect(meta.publishDate, '2026-01-01');
      expect(meta.subjects, ['科幻']);
      expect(meta.isKf8, isFalse);

      final cover = await MobiBookHandle.extractCoverBytes(
        _InMemoryRandomAccess(mobiBytes),
      );
      expect(cover, isNotNull);
      expect(cover, equals(_samplePngBytes));
    });

    test('opens MOBI6, splits chapters, resolves recindex images', () async {
      final src = _InMemoryRandomAccess(mobiBytes);
      final book = await MobiBookHandle.open(src);
      expect(book.title, '示例电子书');
      expect(book.author, '示例作者');
      expect(book.detectedEncoding, 'UTF-8 (MOBI)');
      expect(book.chapterCount, 2);
      expect(book.toc.map((e) => e.title).toList(), ['第一章 启程', '第二章 旅途']);

      final ch0 = await book.loadChapter(0);
      expect(
        ch0.blocks.whereType<ReflowHeadingBlock>().first.text,
        '第一章 启程',
      );
      final imgBlock = ch0.blocks.whereType<ReflowImageBlock>().first;
      expect(imgBlock.resourcePath, 'mobi_img_0');
      final imgBytes = await book.loadResourceBytes(imgBlock.resourcePath);
      expect(imgBytes, equals(_samplePngBytes));

      final ch1 = await book.loadChapter(1);
      expect(
        ch1.blocks.whereType<ReflowParagraphBlock>().any(
              (b) => b.text.contains('第二章的正文内容'),
            ),
        isTrue,
      );

      await book.close();
      expect(src.closed, isTrue);
    });
  });

  group('MobiBookHandle Joint KF8 (.azw3) parsing', () {
    test('upgrades via BOUNDARY, parses FDST flows and kindle:embed images',
        () async {
      const kf8Html = '''
<html><body>
<h2>Chapter 1</h2>
<p class="lead">KF8 rich content.</p>
<img src="kindle:embed:0001?mime=image/png"/>
<h2>Chapter 2</h2>
<p>Second KF8 chapter.</p>
</body></html>
''';
      const kf8Css = '.lead { text-align: center; }';
      final htmlBytes = Uint8List.fromList(utf8.encode(kf8Html));
      final cssBytes = Uint8List.fromList(utf8.encode(kf8Css));
      final combinedFlow = Uint8List.fromList([...htmlBytes, ...cssBytes]);

      // Build FDST table pointing to Flow 0 (HTML) and Flow 1 (CSS)
      final fdst = Uint8List(12 + 2 * 8);
      fdst.setRange(0, 4, ascii.encode('FDST'));
      final fbd = ByteData.sublistView(fdst);
      fbd.setUint32(4, 12, Endian.big);
      fbd.setUint32(8, 2, Endian.big);
      fbd.setUint32(12, 0, Endian.big);
      fbd.setUint32(16, htmlBytes.length, Endian.big);
      fbd.setUint32(20, htmlBytes.length, Endian.big);
      fbd.setUint32(24, combinedFlow.length, Endian.big);

      // Record layout:
      // 0: MOBI6 header (points kf8Boundary=3, firstImageIndex=2)
      // 1: MOBI6 placeholder text
      // 2: Shared PNG image
      // 3: BOUNDARY
      // 4: KF8 Record 0 (baseRecordIndex=4, fdstIndex=2 -> rec 6)
      // 5: KF8 uncompressed flow stream
      // 6: FDST record
      final mobi6Rec0 = _buildMobiRecord0(
        compression: 1,
        textLength: 4,
        textRecordCount: 1,
        mobiVersion: 6,
        fullName: 'Old Mobi6 Name',
        firstImageIndex: 2,
        exthEntries: [
          (121, _uint32Bytes(3)), // kf8Boundary = 3
          (201, _uint32Bytes(0)), // coverOffset = 0 -> Record 2
        ],
      );
      final kf8Rec0 = _buildMobiRecord0(
        compression: 1,
        textLength: combinedFlow.length,
        textRecordCount: 1,
        mobiVersion: 8,
        fullName: 'Sample KF8 Book',
        fdstIndex: 2, // relative to baseRecordIndex 4 => record 6
        exthEntries: [
          (503, Uint8List.fromList(utf8.encode('Sample KF8 Novel'))),
          (100, Uint8List.fromList(utf8.encode('KF8 Author'))),
        ],
      );

      final azw3Bytes = _buildPalmDb('Sample_AZW3', [
        mobi6Rec0,
        Uint8List.fromList(ascii.encode('old!')),
        _samplePngBytes,
        Uint8List.fromList(ascii.encode('BOUNDARY')),
        kf8Rec0,
        combinedFlow,
        fdst,
      ]);

      final book = await MobiBookHandle.open(_InMemoryRandomAccess(azw3Bytes));
      expect(book.title, 'Sample KF8 Novel');
      expect(book.author, 'KF8 Author');
      expect(book.detectedEncoding, 'UTF-8 (AZW3/KF8)');
      expect(book.chapterCount, 2);
      expect(book.toc.map((e) => e.title).toList(), ['Chapter 1', 'Chapter 2']);

      final ch0 = await book.loadChapter(0);
      final imgBlock = ch0.blocks.whereType<ReflowImageBlock>().first;
      expect(imgBlock.resourcePath, 'mobi_img_0');
      expect(await book.loadResourceBytes(imgBlock.resourcePath), _samplePngBytes);

      // Verify FDST CSS (.lead { text-align: center; }) took effect!
      final leadPara = ch0.blocks
          .whereType<ReflowParagraphBlock>()
          .firstWhere((b) => b.text.contains('KF8 rich content'));
      expect(leadPara.isCentered, isTrue);

      await book.close();
    });
  });

  group('MobiBookHandle DRM protection', () {
    test('throws ParserFailure when encryptionType != 0', () async {
      final rec0 = _buildMobiRecord0(
        compression: 2,
        textLength: 10,
        textRecordCount: 1,
        encryptionType: 2,
        fullName: 'Encrypted Book',
      );
      final drmBytes = _buildPalmDb('DRM_Book', [
        rec0,
        Uint8List.fromList([1, 2, 3, 4]),
      ]);

      await expectLater(
        () => MobiBookHandle.open(_InMemoryRandomAccess(drmBytes)),
        throwsA(
          isA<ParserFailure>().having(
            (e) => e.message,
            'message',
            contains('DRM'),
          ),
        ),
      );
    });
  });
}
