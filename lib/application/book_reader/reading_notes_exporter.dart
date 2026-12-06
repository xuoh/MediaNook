import 'dart:convert';

import '../../domain/entities/reading_progress.dart';
import 'reflow_paginator.dart';

class ReadingNotesSummary {
  const ReadingNotesSummary({
    required this.totalCount,
    required this.highlightCount,
    required this.bookmarkCount,
  });

  final int totalCount;
  final int highlightCount;
  final int bookmarkCount;
}

class _NormalizedNoteEntry {
  const _NormalizedNoteEntry({
    required this.bookmark,
    required this.isHighlight,
    required this.chapterIndex,
    required this.blockIndex,
    required this.charOffset,
    required this.pageNumber,
    required this.groupTitle,
  });

  final BookBookmark bookmark;
  final bool isHighlight;
  final int chapterIndex;
  final int blockIndex;
  final int charOffset;
  final int pageNumber;
  final String groupTitle;
}

/// Pure Dart formatter for exporting book highlights and bookmarks to
/// Obsidian/Notion-friendly Markdown or structured JSON.
abstract final class ReadingNotesExporter {
  static ReadingNotesSummary summarize(
    List<BookBookmark> bookmarks, {
    bool isPdf = false,
  }) {
    var highlights = 0;
    for (final bm in bookmarks) {
      if (!isPdf) {
        final loc = ReflowBookLocator.fromSaved(
          locatorJson: bm.locatorJson,
          fallbackChapter: bm.pageIndex,
        );
        if (loc.isHighlight) highlights++;
      }
    }
    return ReadingNotesSummary(
      totalCount: bookmarks.length,
      highlightCount: highlights,
      bookmarkCount: bookmarks.length - highlights,
    );
  }

  static String sanitizeFileName(String rawTitle, {String fallback = 'ReadingNotes'}) {
    final cleaned = rawTitle
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned;
  }

  static String formatMarkdown({
    required String bookTitle,
    String? author,
    required List<BookBookmark> bookmarks,
    Map<int, String> chapterTitles = const {},
    bool isPdf = false,
    bool isZh = true,
    DateTime? exportedAt,
  }) {
    final now = exportedAt ?? DateTime.now();
    final summary = summarize(bookmarks, isPdf: isPdf);
    final entries = _normalizeAndSort(
      bookmarks,
      chapterTitles: chapterTitles,
      isPdf: isPdf,
      isZh: isZh,
    );

    final buf = StringBuffer();
    buf.writeln('# ${bookTitle.trim().isEmpty ? (isZh ? '读书笔记' : 'Reading Notes') : bookTitle.trim()}');
    buf.writeln();
    if (author != null && author.trim().isNotEmpty) {
      buf.writeln('- **${isZh ? '作者' : 'Author'}**：${author.trim()}');
    }
    buf.writeln(
      '- **${isZh ? '导出时间' : 'Exported'}**：${_formatTimestamp(now)}',
    );
    buf.writeln(
      isZh
          ? '- **统计**：共 ${summary.totalCount} 条（高亮 ${summary.highlightCount} · 书签 ${summary.bookmarkCount}）'
          : '- **Summary**: ${summary.totalCount} items (${summary.highlightCount} highlights · ${summary.bookmarkCount} bookmarks)',
    );
    buf.writeln();

    if (entries.isEmpty) {
      buf.writeln(isZh ? '_暂无高亮或书签记录。_' : '_No highlights or bookmarks._');
      return buf.toString();
    }

    String? currentGroup;
    for (final entry in entries) {
      if (entry.groupTitle != currentGroup) {
        currentGroup = entry.groupTitle;
        buf.writeln('---');
        buf.writeln();
        buf.writeln('## $currentGroup');
        buf.writeln();
      }

      final typeBadge = entry.isHighlight
          ? (isZh ? '高亮' : 'Highlight')
          : (isZh ? '书签' : 'Bookmark');
      final locLabel = isPdf
          ? (isZh ? '第 ${entry.pageNumber} 页' : 'Page ${entry.pageNumber}')
          : (isZh ? '第 ${entry.chapterIndex + 1} 章' : 'Chapter ${entry.chapterIndex + 1}');
      final ts = _formatTimestamp(entry.bookmark.createdAt);
      final titleText = entry.bookmark.title.trim();
      final excerptText = entry.bookmark.excerpt.trim();

      if (excerptText.isNotEmpty) {
        final quoted = excerptText
            .split('\n')
            .map((line) => '> $line')
            .join('\n');
        buf.writeln(quoted);
        buf.writeln();
      }

      final metaParts = <String>[
        '**[$typeBadge]**',
        if (titleText.isNotEmpty && titleText != currentGroup) titleText,
        locLabel,
        ts,
      ];
      buf.writeln('- ${metaParts.join(' · ')}');
      buf.writeln();
    }

    return buf.toString();
  }

  static String formatJson({
    required String bookTitle,
    String? author,
    required List<BookBookmark> bookmarks,
    Map<int, String> chapterTitles = const {},
    bool isPdf = false,
    DateTime? exportedAt,
  }) {
    final now = (exportedAt ?? DateTime.now()).toUtc();
    final summary = summarize(bookmarks, isPdf: isPdf);
    final entries = _normalizeAndSort(
      bookmarks,
      chapterTitles: chapterTitles,
      isPdf: isPdf,
      isZh: false,
    );

    final payload = <String, Object?>{
      'bookTitle': bookTitle.trim(),
      if (author != null && author.trim().isNotEmpty) 'author': author.trim(),
      'format': isPdf ? 'pdf' : 'reflow',
      'exportedAt': now.toIso8601String(),
      'totalCount': summary.totalCount,
      'highlightCount': summary.highlightCount,
      'bookmarkCount': summary.bookmarkCount,
      'items': [
        for (final entry in entries)
          {
            'type': entry.isHighlight ? 'highlight' : 'bookmark',
            'title': entry.bookmark.title,
            'excerpt': entry.bookmark.excerpt,
            if (isPdf)
              'pageNumber': entry.pageNumber
            else ...{
              'chapterIndex': entry.chapterIndex,
              'chapterTitle': entry.groupTitle,
              'blockIndex': entry.blockIndex,
              'charOffset': entry.charOffset,
            },
            'createdAt': entry.bookmark.createdAt.toUtc().toIso8601String(),
          },
      ],
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static List<_NormalizedNoteEntry> _normalizeAndSort(
    List<BookBookmark> bookmarks, {
    required Map<int, String> chapterTitles,
    required bool isPdf,
    required bool isZh,
  }) {
    final list = <_NormalizedNoteEntry>[];
    for (final bm in bookmarks) {
      if (isPdf) {
        final pageNum = bm.pageIndex + 1;
        final heading = bm.title.trim().isNotEmpty
            ? bm.title.trim()
            : (isZh ? '第 $pageNum 页' : 'Page $pageNum');
        list.add(
          _NormalizedNoteEntry(
            bookmark: bm,
            isHighlight: false,
            chapterIndex: bm.pageIndex,
            blockIndex: 0,
            charOffset: 0,
            pageNumber: pageNum,
            groupTitle: heading,
          ),
        );
      } else {
        final loc = ReflowBookLocator.fromSaved(
          locatorJson: bm.locatorJson,
          fallbackChapter: bm.pageIndex,
        );
        final mappedTitle = chapterTitles[loc.chapterIndex]?.trim();
        final fallbackTitle = isZh
            ? '第 ${loc.chapterIndex + 1} 章'
            : 'Chapter ${loc.chapterIndex + 1}';
        final groupTitle = (mappedTitle != null && mappedTitle.isNotEmpty)
            ? mappedTitle
            : (bm.title.trim().isNotEmpty && !loc.isHighlight
                ? bm.title.trim()
                : fallbackTitle);
        list.add(
          _NormalizedNoteEntry(
            bookmark: bm,
            isHighlight: loc.isHighlight,
            chapterIndex: loc.chapterIndex,
            blockIndex: loc.blockIndex,
            charOffset: loc.charOffset,
            pageNumber: loc.chapterIndex + 1,
            groupTitle: groupTitle,
          ),
        );
      }
    }

    list.sort((a, b) {
      final c1 = a.chapterIndex.compareTo(b.chapterIndex);
      if (c1 != 0) return c1;
      final c2 = a.blockIndex.compareTo(b.blockIndex);
      if (c2 != 0) return c2;
      final c3 = a.charOffset.compareTo(b.charOffset);
      if (c3 != 0) return c3;
      return a.bookmark.createdAt.compareTo(b.bookmark.createdAt);
    });
    return list;
  }

  static String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
