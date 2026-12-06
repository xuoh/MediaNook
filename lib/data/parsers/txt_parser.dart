import 'dart:typed_data';

import '../../core/utils/text_encoding.dart';
import '../../domain/entities/reflow_book.dart';

class TxtSection {
  const TxtSection({required this.title, required this.body});
  final String title;
  final String body;
}

/// Pure Dart TXT book parser with automatic encoding detection
/// (UTF-8 / UTF-16 / GBK / GB18030 / Big5 / Shift-JIS) and regex chapter splitting.
class TxtBookHandle implements ReflowBookHandle {
  TxtBookHandle._({
    required this.title,
    required this.detectedEncoding,
    required List<TxtSection> sections,
  })  : _sections = sections,
        toc = [
          for (var i = 0; i < sections.length; i++)
            ReflowTocEntry(title: sections[i].title, chapterIndex: i),
        ];

  static final RegExp _chapterHeadingPattern = RegExp(
    r'^\s*('
    r'(?:第[零一二三四五六七八九十百千万两〇0-9]{1,8}[章节回卷集部篇节](?:[\s：:、.—\-].{0,40})?)|'
    r'(?:(?:序章|楔子|引子|尾声|后记|番外|终章)(?:[\s：:、.—\-].{0,30})?)|'
    r'(?:(?:Chapter|CHAPTER|Part|PART|Book|BOOK)\s+[0-9IVXivx]+(?:[\s:.\-].{0,50})?)|'
    r'(?:(?:Prologue|Epilogue)(?:[\s:.\-].{0,40})?)'
    r')\s*$',
  );

  static const int _fallbackChunkLength = 12000;

  final List<TxtSection> _sections;

  @override
  final String title;

  @override
  String? get author => null;

  @override
  final String? detectedEncoding;

  @override
  final List<ReflowTocEntry> toc;

  @override
  int get chapterCount => _sections.length;

  @override
  late final List<int> chapterWeights = [
    for (final s in _sections) s.body.length * 3 + 500,
  ];

  factory TxtBookHandle.fromBytes({
    required String title,
    required Uint8List bytes,
    TextEncoding? overrideEncoding,
  }) {
    final decoded = overrideEncoding != null
        ? TextEncodingDetector.decodeWithEncoding(bytes, overrideEncoding)
        : TextEncodingDetector.decodeBytes(bytes);
    final normalized =
        decoded.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final sections = splitIntoSections(normalized, fallbackTitle: title);
    return TxtBookHandle._(
      title: title,
      detectedEncoding: decoded.encodingName,
      sections: sections,
    );
  }

  static List<TxtSection> splitIntoSections(
    String fullText, {
    required String fallbackTitle,
  }) {
    final lines = fullText.split('\n');
    final sections = <TxtSection>[];

    String? currentTitle;
    final currentBuffer = StringBuffer();

    void flushCurrent() {
      final content = currentBuffer.toString().trim();
      if (content.isEmpty && currentTitle == null) return;
      sections.add(
        TxtSection(
          title: currentTitle ?? '序言 / 前言',
          body: content,
        ),
      );
      currentBuffer.clear();
    }

    var detectedHeadings = 0;
    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isNotEmpty &&
          trimmed.length <= 60 &&
          _chapterHeadingPattern.hasMatch(trimmed)) {
        detectedHeadings++;
        flushCurrent();
        currentTitle = trimmed;
      } else {
        currentBuffer.writeln(rawLine);
      }
    }
    flushCurrent();

    // If no chapter headings were found (or only 1 massive block), split by size
    // at paragraph boundaries so large novels remain smooth to paginate.
    if (detectedHeadings == 0 && fullText.length > _fallbackChunkLength) {
      return _splitByCharacterBudget(fullText, fallbackTitle);
    }

    if (sections.isEmpty) {
      return [TxtSection(title: fallbackTitle, body: fullText.trim())];
    }

    return sections;
  }

  static List<TxtSection> _splitByCharacterBudget(
    String fullText,
    String fallbackTitle,
  ) {
    final paragraphs = fullText.split('\n');
    final sections = <TxtSection>[];
    final buf = StringBuffer();
    var part = 1;

    for (final line in paragraphs) {
      buf.writeln(line);
      if (buf.length >= _fallbackChunkLength) {
        sections.add(
          TxtSection(
            title: '$fallbackTitle ($part)',
            body: buf.toString().trim(),
          ),
        );
        buf.clear();
        part++;
      }
    }
    if (buf.isNotEmpty) {
      sections.add(
        TxtSection(
          title: '$fallbackTitle ($part)',
          body: buf.toString().trim(),
        ),
      );
    }
    return sections;
  }

  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async {
    if (chapterIndex < 0 || chapterIndex >= _sections.length) {
      return ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: '',
        blocks: const [],
      );
    }
    final sec = _sections[chapterIndex];
    final blocks = <ReflowBlock>[
      ReflowHeadingBlock(text: sec.title, level: 2),
    ];

    for (final rawLine in sec.body.split('\n')) {
      final line = rawLine.trim();
      if (line.isNotEmpty) {
        blocks.add(ReflowParagraphBlock(text: line));
      }
    }

    return ReflowChapterContent(
      chapterIndex: chapterIndex,
      title: sec.title,
      blocks: blocks,
    );
  }

  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) async => null;

  @override
  Future<void> close() async {}
}
