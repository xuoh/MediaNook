import '../../domain/entities/reflow_book.dart';

typedef SpeechAnchor = ({int chapter, int block, int offset});

class SpeechChunk {
  const SpeechChunk(this.anchor, this.end, this.original, this.spoken);
  final SpeechAnchor anchor;
  final int end;
  final String original, spoken;

  SpeechChunk? startingAt(int offset, SpeechDictionary dictionary) {
    if (offset <= anchor.offset) return this;
    if (offset >= end) return null;
    var index = offset - anchor.offset;
    if ((original.codeUnitAt(index) & 0xfc00) == 0xdc00) index--;
    final raw = original.substring(index);
    final text = _clean(raw, dictionary);
    if (text.isEmpty) return null;
    return SpeechChunk(
      (
        chapter: anchor.chapter,
        block: anchor.block,
        offset: anchor.offset + index,
      ),
      end,
      raw,
      text,
    );
  }
}

class SpeechDictionary {
  SpeechDictionary(String rules) {
    for (final line
        in rules
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)) {
      final split = line.indexOf('=>');
      if (split <= 0) throw const FormatException('pattern => replacement');
      final pattern = line.substring(0, split).trim();
      final replacement = line.substring(split + 2).trim();
      if (pattern.startsWith('re:')) {
        final regex = RegExp(pattern.substring(3), unicode: true);
        if (regex.hasMatch('')) throw const FormatException('Empty match');
        _rules.add((regex, replacement));
      } else {
        _rules.add((pattern, replacement));
      }
    }
  }
  final _rules = <(Pattern, String)>[];
  String apply(String text) {
    for (final (pattern, replacement) in _rules) {
      text = text.replaceAll(pattern, replacement);
    }
    return text;
  }
}

const _minChunkBreak = 24;
const _maxChunkLength = 80;

final _sentenceBreaks = RegExp(
  r'''(?:[。！？；!?;\n…]|\.(?=\s|$|["'”’）)》」』】]))["'”’）)》」』】]*''',
);
final _clauseBreaks = RegExp(r'''[，、：,:—–]["'”’）)》」』】]*\s*''');
final _closingPunct = RegExp(r'''^["'”’）)》」』】]''');
final _latinWordChar = RegExp(r'''[A-Za-z0-9'_’-]''');
final _whitespace = RegExp(r'\s');
final _decoration = RegExp(r'^[\s*＊=＝—_\-·•~～─━#]+$');
final _pageNumber = RegExp(
  r'^\s*(?:第\s*\d+\s*页|page\s+\d+(?:\s+of\s+\d+)?|[-—]\s*\d+\s*[-—])\s*$',
  caseSensitive: false,
);

int _selectSplitEnd(String original, int start) {
  var hardEnd = (start + _maxChunkLength).clamp(0, original.length);
  if (hardEnd < original.length &&
      (original.codeUnitAt(hardEnd) & 0xfc00) == 0xdc00) {
    hardEnd--;
  }
  if (hardEnd >= original.length) return original.length;

  final window = original.substring(start, hardEnd);

  // 1. Prefer the first primary sentence boundary once chunk reaches minimum length
  //    (or immediately on explicit newline).
  for (final boundary in _sentenceBreaks.allMatches(window)) {
    if (boundary.end >= _minChunkBreak || window[boundary.start] == '\n') {
      var candidate = start + boundary.end;
      // Absorb trailing closing quotes/brackets that sit immediately after the window.
      var absorbed = 0;
      while (candidate < original.length &&
          absorbed < 2 &&
          _closingPunct.hasMatch(original[candidate])) {
        candidate++;
        absorbed++;
      }
      return candidate;
    }
  }

  // 2. Otherwise fall back to the last clause break (comma / colon / dash) in the window.
  int? lastClauseEnd;
  for (final boundary in _clauseBreaks.allMatches(window)) {
    if (boundary.end >= _minChunkBreak) {
      lastClauseEnd = start + boundary.end;
    }
  }
  if (lastClauseEnd != null) return lastClauseEnd;

  // 3. Avoid bisecting Latin/ASCII words across chunk boundaries.
  if (hardEnd > start + 1 &&
      _latinWordChar.hasMatch(original[hardEnd - 1]) &&
      _latinWordChar.hasMatch(original[hardEnd])) {
    for (var pos = hardEnd - 1; pos > start + 12; pos--) {
      if (_whitespace.hasMatch(original[pos])) {
        return pos + 1;
      }
    }
  }

  return hardEnd;
}

List<SpeechChunk> splitSpeechChapter(
  ReflowChapterContent chapter,
  SpeechDictionary dictionary,
) {
  final result = <SpeechChunk>[];
  for (final (index, block) in chapter.blocks.indexed) {
    final original = switch (block) {
      ReflowHeadingBlock(:final effectiveRuns) ||
      ReflowParagraphBlock(:final effectiveRuns) =>
        effectiveRuns
            .where((run) => !run.isInlineImage)
            .map((run) => run.text)
            .join(),
      ReflowTableBlock(:final rows) =>
        rows
            .map((row) => row.map((cell) => cell.plainText).join('，'))
            .join('\n'),
      _ => '',
    };
    if (_pageNumber.hasMatch(original) || _decoration.hasMatch(original)) {
      continue;
    }
    var start = 0;
    while (start < original.length) {
      final end = _selectSplitEnd(original, start);
      final raw = original.substring(start, end);
      final clean = _clean(raw, dictionary);
      if (clean.isNotEmpty) {
        result.add(
          SpeechChunk(
            (chapter: chapter.chapterIndex, block: index, offset: start),
            end,
            raw,
            clean,
          ),
        );
      }
      start = end;
    }
  }
  return result;
}

String _clean(String raw, SpeechDictionary dictionary) {
  final clean = dictionary
      .apply(raw.replaceAll('\uFFFC', '').trim())
      .replaceAll(RegExp(r'(?:…+|\.{3,})'), '，')
      .trim();
  return _decoration.hasMatch(clean) || _pageNumber.hasMatch(clean)
      ? ''
      : clean;
}
