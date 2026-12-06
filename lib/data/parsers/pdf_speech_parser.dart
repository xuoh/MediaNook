import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/reflow_book.dart';

final RegExp _cjkCharPattern = RegExp(
  r'[\u2E80-\u9FFF\uF900-\uFAFF\uFE30-\uFE4F\uFF00-\uFFEF\u3000-\u303F]',
);
final RegExp _controlCharsPattern = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]');
final RegExp _multiSpacePattern = RegExp(r'[ \t]{2,}');
final RegExp _latinHyphenBreak = RegExp(r'[A-Za-z]-$');
final RegExp _latinLowerStart = RegExp(r'^[a-z]');

/// Splits raw text extracted from a PDF page into clean [ReflowParagraphBlock]s
/// ready for sentence-level TTS chunking (`splitSpeechChapter`).
///
/// Handles common PDF extraction artifacts:
/// - De-hyphenates wrapped English words (`word-\nwrap` → `wordwrap`).
/// - Avoids inserting stray ASCII spaces between wrapped CJK lines.
/// - Preserves blank-line paragraph breaks and breaks overly long unbroken
///   runs at sentence terminators.
List<ReflowBlock> splitPdfExtractedTextToBlocks(String rawText) {
  if (rawText.trim().isEmpty) return const [];

  final normalized = rawText
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\u00A0', ' ')
      .replaceAll(_controlCharsPattern, '');

  final lines = normalized.split('\n');
  final blocks = <ReflowBlock>[];
  final buf = StringBuffer();

  void flush() {
    final text = buf.toString().replaceAll(_multiSpacePattern, ' ').trim();
    buf.clear();
    if (text.isNotEmpty) {
      blocks.add(ReflowParagraphBlock(text: text));
    }
  }

  for (final rawLine in lines) {
    final line = rawLine.replaceAll(_multiSpacePattern, ' ').trim();
    if (line.isEmpty) {
      flush();
      continue;
    }

    if (buf.isEmpty) {
      buf.write(line);
    } else {
      final prev = buf.toString();
      if (_latinHyphenBreak.hasMatch(prev) && _latinLowerStart.hasMatch(line)) {
        final withoutHyphen = prev.substring(0, prev.length - 1);
        buf
          ..clear()
          ..write(withoutHyphen)
          ..write(line);
      } else {
        final prevLast = prev.substring(prev.length - 1);
        final nextFirst = line.substring(0, 1);
        final joinTightly =
            _cjkCharPattern.hasMatch(prevLast) ||
            _cjkCharPattern.hasMatch(nextFirst);
        if (!joinTightly) {
          buf.write(' ');
        }
        buf.write(line);
      }
    }

    // Break long unbroken PDF text streams cleanly after sentence endings so
    // TTS chunking remains responsive even on PDFs without blank-line gaps.
    final cur = buf.toString();
    if (cur.length >= 220 && _endsWithSentenceTerminator(cur)) {
      flush();
    }
  }
  flush();

  return blocks;
}

bool _endsWithSentenceTerminator(String text) {
  if (text.isEmpty) return false;
  final last = text.codeUnitAt(text.length - 1);
  return last == 0x3002 /* 。 */ ||
      last == 0xFF01 /* ！ */ ||
      last == 0xFF1F /* ？ */ ||
      last == 0x002E /* . */ ||
      last == 0x0021 /* ! */ ||
      last == 0x003F /* ? */ ||
      last == 0x300D /* 」 */ ||
      last == 0x300F /* 』 */ ||
      last == 0x201D /* ” */;
}

/// Page-oriented [ReflowBookHandle] backed by `pdfrx` [PdfDocument.openCustom]
/// over abstract [RandomAccessByteSource] (zero `dart:io`), enabling unified
/// background & in-reader TTS playback for PDF documents.
///
/// Each PDF page (1-based `pageNumber`) maps 1:1 to a `ReflowBookHandle`
/// chapter (`chapterIndex = pageNumber - 1`), so `TtsPlaybackController`
/// automatically persists page-compatible progress and skips blank/image pages.
class PdfReflowBookHandle implements ReflowBookHandle {
  PdfReflowBookHandle._(
    this._document,
    this._byteSource,
    this._pageOutlineTitles, {
    required this.title,
    required List<ReflowTocEntry> toc,
  }) : toc = List.unmodifiable(toc),
       chapterWeights = List<int>.filled(_document.pages.length, 1);

  final PdfDocument _document;
  final RandomAccessByteSource _byteSource;
  final Map<int, String> _pageOutlineTitles;
  bool _closed = false;

  @override
  final String title;

  @override
  String? get author => null;

  @override
  String? get detectedEncoding => null;

  @override
  final List<ReflowTocEntry> toc;

  @override
  int get chapterCount => _document.pages.length;

  @override
  final List<int> chapterWeights;

  static Future<PdfReflowBookHandle> open(
    RandomAccessByteSource byteSource, {
    required String title,
    required String sourceName,
  }) async {
    final document = await PdfDocument.openCustom(
      fileSize: byteSource.length,
      sourceName: sourceName,
      read: (buffer, position, size) async {
        final chunk = await byteSource.readRange(position, size);
        buffer.setRange(0, chunk.length, chunk);
        return chunk.length;
      },
    );

    final tocEntries = <ReflowTocEntry>[];
    final pageTitles = <int, String>{};
    try {
      final outline = await document.loadOutline();
      void walk(List<PdfOutlineNode> nodes, int depth) {
        for (final node in nodes) {
          final pageNumber = node.dest?.pageNumber;
          final nodeTitle = node.title.trim();
          if (pageNumber != null &&
              pageNumber >= 1 &&
              pageNumber <= document.pages.length &&
              nodeTitle.isNotEmpty) {
            final chapterIdx = pageNumber - 1;
            tocEntries.add(
              ReflowTocEntry(
                title: nodeTitle,
                chapterIndex: chapterIdx,
                depth: depth,
              ),
            );
            pageTitles.putIfAbsent(chapterIdx, () => nodeTitle);
          }
          if (node.children.isNotEmpty) {
            walk(node.children, depth + 1);
          }
        }
      }

      walk(outline, 0);
    } catch (_) {
      // Outline is optional; fall back to page numbers.
    }

    if (tocEntries.isEmpty) {
      for (var i = 0; i < document.pages.length; i++) {
        tocEntries.add(ReflowTocEntry(title: 'P.${i + 1}', chapterIndex: i));
      }
    }

    return PdfReflowBookHandle._(
      document,
      byteSource,
      pageTitles,
      title: title,
      toc: tocEntries,
    );
  }

  String _titleForPage(int chapterIndex) {
    final direct = _pageOutlineTitles[chapterIndex];
    if (direct != null && direct.isNotEmpty) {
      return '$direct · P.${chapterIndex + 1}';
    }
    String? nearest;
    var nearestPage = -1;
    for (final entry in _pageOutlineTitles.entries) {
      if (entry.key <= chapterIndex && entry.key > nearestPage) {
        nearestPage = entry.key;
        nearest = entry.value;
      }
    }
    if (nearest != null && nearest.isNotEmpty) {
      return '$nearest · P.${chapterIndex + 1}';
    }
    return 'P.${chapterIndex + 1}';
  }

  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async {
    if (_closed || chapterIndex < 0 || chapterIndex >= _document.pages.length) {
      return ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: 'P.${chapterIndex + 1}',
        blocks: const [],
      );
    }
    final rawText = await _document.pages[chapterIndex].loadText();
    final blocks = splitPdfExtractedTextToBlocks(rawText?.fullText ?? '');
    return ReflowChapterContent(
      chapterIndex: chapterIndex,
      title: _titleForPage(chapterIndex),
      blocks: blocks,
    );
  }

  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) async => null;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _document.dispose();
    } catch (_) {}
    try {
      await _byteSource.close();
    } catch (_) {}
  }
}
