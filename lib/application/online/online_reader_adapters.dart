import 'dart:async';
import 'dart:typed_data';

import '../../domain/datasources/online_source_service.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reflow_book.dart';
import 'online_chapter_cache.dart';

/// Bridges an [OnlineWorkDetail] (online rule/OPDS/Jellyfin book) into the
/// unified [ReflowBookHandle] interface consumed by the local Sky-Glass
/// `ReflowReaderPage`, preserving session-level LRU caching and silent
/// next-chapter preloading.
class OnlineReflowBookHandle implements ReflowBookHandle {
  OnlineReflowBookHandle({
    required this.detail,
    required this.service,
    required this.cache,
    this.httpProxy,
    this.onPrefetchUpdated,
  });

  final OnlineWorkDetail detail;
  final OnlineSourceService service;
  final OnlineChapterPrefetchCache cache;
  final String? httpProxy;
  final void Function(int chapterIndex)? onPrefetchUpdated;

  bool _closed = false;

  @override
  String get title => detail.title;

  @override
  String? get author => detail.author;

  @override
  String? get detectedEncoding => null;

  @override
  List<ReflowTocEntry> get toc => [
        for (var i = 0; i < detail.chapters.length; i++)
          ReflowTocEntry(
            title: detail.chapters[i].title,
            chapterIndex: i,
          ),
      ];

  @override
  int get chapterCount => detail.chapters.length;

  @override
  List<int> get chapterWeights => List<int>.filled(detail.chapters.length, 1);

  bool isNextChapterPreloaded(int currentIndex) {
    final nextIdx = currentIndex + 1;
    if (nextIdx < 0 || nextIdx >= detail.chapters.length) return false;
    return cache.peekBookChapter(
          sourceUuid: detail.source.uuid,
          chapterUrl: detail.chapters[nextIdx].url,
        ) !=
        null;
  }

  /// Silently warms up [targetIndex] in the bounded [OnlineChapterPrefetchCache].
  void prefetchChapter(int targetIndex) {
    if (_closed || targetIndex < 0 || targetIndex >= detail.chapters.length) {
      return;
    }
    final ch = detail.chapters[targetIndex];
    unawaited(
      cache
          .prefetchBookChapter(
            source: detail.source,
            chapter: ch,
            httpProxy: httpProxy,
          )
          .then((_) {
        if (!_closed) onPrefetchUpdated?.call(targetIndex);
      }),
    );
  }

  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async {
    if (detail.chapters.isEmpty) {
      return const ReflowChapterContent(
        chapterIndex: 0,
        title: '',
        blocks: [],
      );
    }
    final idx = chapterIndex.clamp(0, detail.chapters.length - 1);
    final chapter = detail.chapters[idx];
    final loaded = await cache.getOrFetchBookChapter(
      source: detail.source,
      chapter: chapter,
      httpProxy: httpProxy,
    );

    // Silently prefetch the immediately following chapter for instant turns.
    prefetchChapter(idx + 1);

    final headingTitle =
        loaded.title.trim().isNotEmpty ? loaded.title.trim() : chapter.title;
    final blocks = <ReflowBlock>[
      if (headingTitle.isNotEmpty)
        ReflowHeadingBlock(text: headingTitle, level: 2),
      for (final para in loaded.paragraphs)
        if (para.trim().isNotEmpty) ReflowParagraphBlock(text: para),
    ];
    return ReflowChapterContent(
      chapterIndex: idx,
      title: headingTitle,
      blocks: blocks,
    );
  }

  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) {
    final trimmed = resourcePath.trim();
    if (detail.isOffline || trimmed.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    return service.fetchImageBytes(
      url: trimmed,
      headers: {
        'Referer': detail.detailUrl,
        ...detail.source.headers,
      },
      httpProxy: httpProxy,
    );
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}

/// Constructs a lightweight synthetic [MediaItemWithProgress] representing an
/// online book or comic so the unified desktop readers (`ReflowReaderPage` /
/// `ComicReaderPage`) share 100% of their workbench chrome with local media.
MediaItemWithProgress buildSyntheticOnlineMediaEntry(OnlineWorkDetail detail) {
  final now = DateTime.now().toUtc();
  final isComic = detail.source.mediaType == MediaType.comic;
  return MediaItemWithProgress(
    item: MediaItem(
      uuid: 'online::${detail.source.uuid}::${detail.detailUrl}',
      sourceUuid: detail.source.uuid,
      mediaType: isComic ? MediaType.comic : MediaType.book,
      subType: isComic ? MediaSubType.comicSeries : MediaSubType.epub,
      title: detail.title,
      relativePath: detail.detailUrl,
      fileSize: 0,
      fileModifiedAt: now,
      unitCount: detail.chapters.length,
      author: detail.author,
      summary: detail.summary,
      createdAt: now,
      updatedAt: now,
    ),
    sourceRootPath: detail.source.normalizedBaseUrl,
  );
}

/// Converts [OnlineWorkDetail.chapters] into synthetic [MediaChapter] entries
/// for the unified `ComicReaderPage` chapter sidebar & navigation controls.
List<MediaChapter> buildSyntheticOnlineChapters(OnlineWorkDetail detail) {
  final now = DateTime.now().toUtc();
  final itemUuid = 'online::${detail.source.uuid}::${detail.detailUrl}';
  return [
    for (var i = 0; i < detail.chapters.length; i++)
      MediaChapter(
        uuid: 'online-ch::$i::${detail.chapters[i].url}',
        mediaItemUuid: itemUuid,
        title: detail.chapters[i].title,
        relativePath: detail.chapters[i].url,
        containerType: ChapterContainerType.folder,
        sortIndex: i,
        fileSize: 0,
        fileModifiedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
  ];
}
