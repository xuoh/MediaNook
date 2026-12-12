import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:media_nook/application/book_reader/reflow_paginator.dart';
import 'package:media_nook/application/book_reader/reflow_typography.dart';
import 'package:media_nook/application/library/book_collections_controller.dart';
import 'package:media_nook/application/library/library_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/core/utils/path_exclusion.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/parsers/comic_content_provider.dart';
import 'package:media_nook/data/parsers/epub_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/datasources/video_scraper_service.dart';
import 'package:media_nook/domain/entities/book_collection.dart';
import 'package:media_nook/domain/entities/media_chapter.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/media_source.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';
import 'package:media_nook/domain/entities/video_scrape_result.dart';
import 'package:media_nook/domain/repositories/repositories.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/reflow_page_view.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';
import 'package:media_nook/presentation/windows/pages/library/sources_page.dart';
import 'package:media_nook/presentation/windows/shell/main_shell.dart';
import 'package:media_nook/presentation/windows/widgets/reader_selection_toolbar.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

class _MemCovers implements CoverStorageService {
  final Map<String, Uint8List> _store = {};

  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => _store[cacheKey];

  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {
    _store[cacheKey] = bytes;
  }

  @override
  Future<bool> hasCover(String cacheKey) async => _store.containsKey(cacheKey);

  @override
  Future<void> deleteCover(String cacheKey) async {
    _store.remove(cacheKey);
  }

  @override
  Future<void> clearAllCovers() async => _store.clear();

  @override
  Future<int> getCoverCacheSizeBytes() async => 0;

  @override
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);
}

class _FakeThumb implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
}

class _UnreadableSubdirFileSource implements MediaFileSource {
  _UnreadableSubdirFileSource(this._delegate, this.failingRelDir);

  final LocalMediaFileSource _delegate;
  final String failingRelDir;

  @override
  String resolveNativePath(String sourceRootPath, String relativePath) =>
      _delegate.resolveNativePath(sourceRootPath, relativePath);

  @override
  Future<bool> exists(String sourceRoot, String relativePath) =>
      _delegate.exists(sourceRoot, relativePath);

  @override
  Future<MediaFsStat> stat(String sourceRoot, String relativePath) =>
      _delegate.stat(sourceRoot, relativePath);

  @override
  Future<List<MediaFsEntry>> listDirectory(
    String sourceRootPath,
    String relativePath, {
    bool recursive = false,
  }) async {
    if (relativePath.toLowerCase() == failingRelDir.toLowerCase()) {
      throw const FileSystemException('Access denied');
    }
    return _delegate.listDirectory(
      sourceRootPath,
      relativePath,
      recursive: recursive,
    );
  }

  @override
  Future<Uint8List> readAllBytes(String sourceRootPath, String relativePath) =>
      _delegate.readAllBytes(sourceRootPath, relativePath);

  @override
  Future<RandomAccessByteSource> openRandomAccess(
    String sourceRootPath,
    String relativePath,
  ) =>
      _delegate.openRandomAccess(sourceRootPath, relativePath);
}

class _TrackingVideoScraper implements VideoScraperService {
  final List<String> scrapedQueries = [];

  @override
  Future<List<VideoScrapeCandidate>> search({
    required String query,
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
    VideoScraperSource? sourceOverride,
  }) async {
    scrapedQueries.add(query);
    return [
      VideoScrapeCandidate(
        provider: 'tmdb',
        providerId: 'id-$query',
        mediaKind: preferredMediaKind ?? 'movie',
        title: '$query (已刮削)',
        year: 2024,
        rating: 8.6,
        summary: '测试简介 $query',
      ),
    ];
  }

  @override
  Future<void> testTmdbConnection(VideoScraperSettings settings) async {}

  @override
  Future<Uint8List?> downloadImage(
    String url, {
    required VideoScraperSettings settings,
  }) async =>
      null;

  @override
  Future<List<VideoEpisodeMetadata>> fetchEpisodes({
    required VideoScrapeCandidate series,
    required int seasonNumber,
    required VideoScraperSettings settings,
  }) async =>
      const [];

  @override
  Future<void> exportNfoAndPoster({
    required String sourceRootPath,
    required String relativePath,
    required bool isCollection,
    required VideoScrapeCandidate metadata,
    Uint8List? posterBytes,
    Uint8List? backdropBytes,
  }) async {}
}

Uint8List _buildMinimalEpub({
  required String title,
  required String author,
  required String publisher,
  required String description,
  required String publishDate,
}) {
  final archive = Archive();
  const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
  final opfXml = '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>$title</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:publisher>$publisher</dc:publisher>
    <dc:description>$description</dc:description>
    <dc:date>$publishDate</dc:date>
    <dc:language>zh-CN</dc:language>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>''';
  const ch1 = '''<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml"><body><p>第一章 示例正文内容。</p></body></html>''';

  archive.addFile(
    ArchiveFile.bytes('META-INF/container.xml', utf8.encode(containerXml)),
  );
  archive.addFile(ArchiveFile.bytes('OEBPS/content.opf', utf8.encode(opfXml)));
  archive.addFile(ArchiveFile.bytes('OEBPS/ch1.xhtml', utf8.encode(ch1)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _MemSourceRepo implements MediaSourceRepository {
  _MemSourceRepo(this._sources);
  final List<MediaSource> _sources;

  @override
  Stream<List<MediaSource>> watchActiveSources() => Stream.value(_sources);

  @override
  Future<List<MediaSource>> getActiveSources() async => _sources;

  @override
  Future<MediaSource?> getByUuid(String uuid) async =>
      _sources.where((s) => s.uuid == uuid).firstOrNull;

  @override
  Future<MediaSource> addSource({
    required String name,
    required String rootPath,
    required MediaType mediaType,
    String providerType = MediaSource.providerLocal,
    List<String> excludedSubdirs = const [],
    List<String> includedFiles = const [],
  }) async {
    final now = DateTime.utc(2026, 11, 29);
    final s = MediaSource(
      uuid: 'src-${_sources.length + 1}',
      name: name,
      rootPath: rootPath,
      mediaType: mediaType,
      providerType: providerType,
      excludedSubdirs: excludedSubdirs,
      includedFiles: includedFiles,
      createdAt: now,
      updatedAt: now,
    );
    _sources.add(s);
    return s;
  }

  @override
  Future<void> updateSourceConfig({
    required String uuid,
    String? name,
    List<String>? excludedSubdirs,
    List<String>? excludedItems,
    List<String>? includedFiles,
  }) async {}

  @override
  Future<void> softDeleteSource(String uuid) async {}

  @override
  Future<void> updateLastScanned(
    String uuid,
    DateTime timestamp, {
    String? error,
  }) async {}
}

class _MemLibraryRepo implements MediaLibraryRepository {
  _MemLibraryRepo(this.items);
  final List<MediaItemWithProgress> items;

  @override
  Stream<List<MediaItemWithProgress>> watchItemsByType(
    MediaType type, {
    String searchQuery = '',
    LibrarySortBy sortBy = LibrarySortBy.titleAsc,
  }) {
    final q = searchQuery.trim().toLowerCase();
    return Stream.value(
      items.where((i) {
        if (i.item.mediaType != type) return false;
        if (q.isEmpty) return true;
        return i.item.title.toLowerCase().contains(q) ||
            (i.item.originalTitle?.toLowerCase().contains(q) ?? false) ||
            (i.item.author?.toLowerCase().contains(q) ?? false) ||
            (i.item.publisher?.toLowerCase().contains(q) ?? false) ||
            (i.item.summary?.toLowerCase().contains(q) ?? false);
      }).toList(),
    );
  }

  @override
  Future<MediaItemWithProgress?> getItemByUuid(String uuid) async =>
      items.where((i) => i.item.uuid == uuid).firstOrNull;

  @override
  Future<List<MediaChapter>> getChaptersForItems(
    List<String> itemUuids,
  ) async => const [];

  @override
  Future<List<MediaChapter>> getChaptersForItem(String mediaItemUuid) async =>
      const [];

  @override
  Future<void> touchLastOpened(String mediaItemUuid, DateTime when) async {}

  @override
  Future<void> updateCoverCacheKey(
    String mediaItemUuid,
    String? coverCacheKey,
  ) async {}

  @override
  Future<void> updateItemMetadata({
    required String mediaItemUuid,
    String? title,
    String? originalTitle,
    String? author,
    String? publisher,
    int? year,
    double? rating,
    String? summary,
    String? coverCacheKey,
    bool clearAuthor = false,
    bool clearSummary = false,
    bool markUserEdited = false,
    bool resetUserEditedFields = false,
  }) async {}

  @override
  Future<void> excludeItemFromIndex(String mediaItemUuid) async {}

  @override
  Future<void> updateChapterMetadata({
    required String chapterUuid,
    String? title,
    String? summary,
    int? seasonNumber,
    int? episodeNumber,
    String? seasonName,
    String? coverCacheKey,
    bool clearSummary = false,
    bool clearCover = false,
    bool clearSeasonName = false,
    bool clearSeasonNumber = false,
  }) async {}

  @override
  Future<void> clearRecentHistory({String? mediaItemUuid}) async {}

  @override
  Future<Set<String>> getAllReferencedCoverKeys() async => const {};

  @override
  Future<void> updateItemShelfStatus(String mediaItemUuid, ShelfStatus status) async {}

  @override
  Future<void> batchUpdateShelfStatus(List<String> mediaItemUuids, ShelfStatus status) async {}

  @override
  Future<void> updateItemUserRating(String mediaItemUuid, int rating) async {}

  @override
  Future<void> updateItemAudioCategory(String mediaItemUuid, AudioCategory category) async {}

  @override
  Future<void> updateItemTags(String mediaItemUuid, List<String> tags) async {}

  @override
  Future<void> batchAddTag(List<String> mediaItemUuids, String tagName) async {}

  @override
  Future<List<MediaItemWithProgress>> getAllActiveItems({
    MediaType? type,
  }) async =>
      items.where((e) => type == null || e.item.mediaType == type).toList();
}

class _MemCollectionRepo implements BookCollectionRepository {
  @override
  Stream<List<BookCollectionWithItems>> watchCollections() =>
      Stream.value(const []);

  @override
  Stream<BookCollectionWithItems?> watchCollectionByUuid(
    String collectionUuid,
  ) =>
      Stream.value(null);

  @override
  Future<BookCollection> createCollection({
    required String title,
    required List<String> mediaItemUuids,
    MediaType? mediaType,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> addBooksToCollection({
    required String collectionUuid,
    required List<String> mediaItemUuids,
  }) async {}

  @override
  Future<void> removeBookFromCollection({
    required String collectionUuid,
    required String mediaItemUuid,
  }) async {}

  @override
  Future<void> renameCollection({
    required String collectionUuid,
    required String newTitle,
  }) async {}

  @override
  Future<void> reorderCollections(List<String> orderedCollectionUuids) async {}

  @override
  Future<void> softDeleteCollection(String collectionUuid) async {}
}

class _MemSettingsRepo implements SettingsRepository {
  _MemSettingsRepo(this.current);
  AppSettings current;

  @override
  Future<AppSettings> loadSettings() async => current;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    current = settings;
  }
}

void main() {
  group('1. Book Reader Text Selection, Highlighting & Copy', () {
    test('ReflowBookLocator round-trips isHighlight and ReflowTypography highlights saved snippets', () {
      const loc = ReflowBookLocator(
        chapterIndex: 2,
        blockIndex: 5,
        charOffset: 12,
        isHighlight: true,
      );
      final parsed = ReflowBookLocator.fromSaved(
        locatorJson: loc.toJsonString(),
        fallbackChapter: 0,
      );
      expect(parsed.chapterIndex, 2);
      expect(parsed.blockIndex, 5);
      expect(parsed.charOffset, 12);
      expect(parsed.isHighlight, isTrue);

      const type = ReflowTypography(
        baseStyle: TextStyle(fontSize: 16),
        quoteColor: Color(0xFF666666),
        fontSize: 16,
        lineHeight: 1.6,
        savedHighlights: ['关键句子'],
        savedHighlightBgColor: Color(0x66FDE047),
      );
      const block = ReflowParagraphBlock(text: '前文内容，关键句子在这里，后文内容。');
      final span = type.spanOf(block);
      final flatText = span.toPlainText();
      expect(flatText, contains('关键句子'));
      final highlightedSpans = (span.children ?? const [])
          .whereType<TextSpan>()
          .where((s) => s.style?.backgroundColor == const Color(0x66FDE047))
          .toList();
      expect(highlightedSpans, hasLength(1));
      expect(highlightedSpans.single.text, '关键句子');
    });

    testWidgets('ReflowRichBlock registers with SelectionArea and ReaderSelectionActionBar fires actions', (tester) async {
      var copied = false;
      var highlighted = false;
      var searched = false;
      var bookmarked = false;
      final palette = ReaderWorkbenchPalette.fromSettings(
        const ReflowReaderSettings(),
      );

      await tester.pumpWidget(
        FluentApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Column(
            children: [
              SelectionArea(
                child: ReflowRichBlock(
                  block: const ReflowParagraphBlock(text: '这是一段可供选择和复制的示例图书文字。'),
                  type: const ReflowTypography(
                    baseStyle: TextStyle(fontSize: 16, color: Color(0xFF222222)),
                    quoteColor: Color(0xFF666666),
                    fontSize: 16,
                    lineHeight: 1.6,
                  ),
                ),
              ),
              ReaderSelectionActionBar(
                palette: palette,
                onCopy: () => copied = true,
                onToggleHighlight: () => highlighted = true,
                onSearch: () => searched = true,
                onBookmark: () => bookmarked = true,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final richText = tester.widget<RichText>(find.byType(RichText).first);
      expect(richText.selectionRegistrar, isNotNull);

      // Verify I-beam text mouse cursor when hovering selectable prose
      final textCursors = tester
          .widgetList<MouseRegion>(find.byType(MouseRegion))
          .where((r) => r.cursor == SystemMouseCursors.text)
          .toList();
      expect(textCursors, isNotEmpty);

      await tester.tap(find.text('复制'));
      await tester.tap(find.text('高亮'));
      await tester.tap(find.text('搜全书'));
      await tester.tap(find.text('摘录书签'));
      await tester.pump();
      expect(copied, isTrue);
      expect(highlighted, isTrue);
      expect(searched, isTrue);
      expect(bookmarked, isTrue);
    });

    test('highlight range merge/subtract avoids overlapping duplicates and scopes single-char highlights precisely', () {
      const r1 = ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 2, end: 6);
      const r2 = ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 4, end: 9);
      final merged = mergeHighlightRanges([r1, r2]);
      expect(merged, equals([
        const ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 2, end: 9),
      ]));

      // Partial cancel (subtract inner word [4, 6)) splits cleanly without leaving stuck overlay
      const cut = ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 4, end: 6);
      expect(areHighlightRangesCovered([cut], merged), isTrue);
      final afterCut = subtractHighlightRanges(merged, [cut]);
      expect(afterCut, equals([
        const ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 2, end: 4),
        const ReflowHighlightRange(chapterIndex: 1, blockIndex: 2, start: 6, end: 9),
      ]));

      // Full cancel removes everything cleanly
      expect(subtractHighlightRanges(afterCut, merged), isEmpty);

      // Locator JSON round-trips highlightRanges
      final loc = ReflowBookLocator(
        chapterIndex: 1,
        blockIndex: 2,
        charOffset: 2,
        isHighlight: true,
        highlightRanges: merged,
      );
      final restored = ReflowBookLocator.fromSaved(
        locatorJson: loc.toJsonString(),
        fallbackChapter: 0,
      );
      expect(restored.isHighlight, isTrue);
      expect(restored.highlightRanges, equals(merged));

      // Exact blockHighlightRanges marks ONLY the targeted occurrence of '的'
      const type = ReflowTypography(
        baseStyle: TextStyle(fontSize: 16),
        quoteColor: Color(0xFF666666),
        fontSize: 16,
        lineHeight: 1.6,
        savedHighlightBgColor: Color(0x66FDE047),
      );
      const block = ReflowParagraphBlock(text: '风的影子与光的轨迹。');
      final span = type.spanOf(
        block,
        blockHighlightRanges: const [(start: 1, end: 2)],
      );
      final hlSpans = (span.children ?? const [])
          .whereType<TextSpan>()
          .where((s) => s.style?.backgroundColor == const Color(0x66FDE047))
          .toList();
      expect(hlSpans, hasLength(1));
      expect(hlSpans.single.text, '的');
      // Identical indent WidgetSpan across repeated spanOf calls (RenderComparison.identical)
      final span2 = type.spanOf(
        block,
        blockHighlightRanges: const [(start: 1, end: 2)],
      );
      expect(span.compareTo(span2), RenderComparison.identical);
    });

    testWidgets('continuous mouse drag selects smoothly across adjacent paragraphs in paged ReflowPageView', (tester) async {
      final tracker = ReflowSelectionTracker();
      final blocks = const <ReflowBlock>[
        ReflowParagraphBlock(text: '第一段正文示例文字用于验证连续拖拽选中效果。'),
        ReflowParagraphBlock(text: '第二段正文内容紧随其后验证跨段落不会中断。'),
      ];
      const type = ReflowTypography(
        baseStyle: TextStyle(fontSize: 18, color: Color(0xFF222222)),
        quoteColor: Color(0xFF666666),
        fontSize: 18,
        lineHeight: 1.6,
      );
      const contentSize = Size(420, 320);
      final pages = ReflowPaginator.paginateSync(
        blocks: blocks,
        type: type,
        content: contentSize,
        imageSizes: const {},
      );
      expect(pages, hasLength(1));

      final selectedNotifier = ValueNotifier<String>('');
      addTearDown(selectedNotifier.dispose);

      await tester.pumpWidget(
        FluentApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Align(
            alignment: Alignment.topLeft,
            child: SelectionArea(
              onSelectionChanged: (content) {
                selectedNotifier.value = content?.plainText ?? '';
              },
              child: ReflowPageView(
                page: pages.first,
                blocks: blocks,
                type: type,
                content: contentSize,
                images: ReflowBookImageCache(null),
                mutedColor: const Color(0xFF888888),
                chapterIndex: 0,
                selectionTracker: tracker,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final richTexts = find.byType(RichText);
      expect(richTexts, findsNWidgets(2));
      final p1Rect = tester.getRect(richTexts.at(0));
      final p2Rect = tester.getRect(richTexts.at(1));

      // Drag continuously from mid-Paragraph 1 across the gap into mid-Paragraph 2
      final start = Offset(p1Rect.left + 80, p1Rect.top + 12);
      final midGap = Offset(p1Rect.left + 120, (p1Rect.bottom + p2Rect.top) / 2);
      final end = Offset(p2Rect.left + 160, p2Rect.top + 12);

      final gesture = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await gesture.moveTo(Offset(p1Rect.left + 140, p1Rect.top + 12));
      await tester.pump();
      await gesture.moveTo(midGap);
      await tester.pump();
      await gesture.moveTo(end);
      await tester.pump();
      await gesture.up();
      await tester.pump();

      final trackedText = tracker.extractSelectedPlainText();
      final trackedRanges = tracker.extractSelectedRanges();
      expect(trackedText, contains('\n'));
      expect(trackedRanges.map((r) => r.blockIndex).toSet(), equals({0, 1}));
      expect(selectedNotifier.value.length, greaterThan(6));
    });

    testWidgets('continuous mouse drag selects smoothly across adjacent paragraphs in continuous scroll mode', (tester) async {
      final tracker = ReflowSelectionTracker();
      final blocks = const <ReflowBlock>[
        ReflowParagraphBlock(text: '滚动模式第一段正文用于验证鼠标连续跨段选择体验。'),
        ReflowParagraphBlock(text: '滚动模式第二段正文验证拖拽越过段间距不中断。'),
      ];
      const type = ReflowTypography(
        baseStyle: TextStyle(fontSize: 18, color: Color(0xFF222222)),
        quoteColor: Color(0xFF666666),
        fontSize: 18,
        lineHeight: 1.6,
      );

      await tester.pumpWidget(
        FluentApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: SelectionArea(
            child: ListView.builder(
              itemCount: blocks.length,
              itemBuilder: (context, idx) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ReflowScrollBlockView(
                  block: blocks[idx],
                  type: type,
                  width: 420,
                  maxImageHeight: 300,
                  images: ReflowBookImageCache(null),
                  mutedColor: const Color(0xFF888888),
                  isFirst: idx == 0,
                  chapterIndex: 0,
                  blockIndex: idx,
                  selectionTracker: tracker,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final richTexts = find.byType(RichText);
      expect(richTexts, findsNWidgets(2));
      final p1Rect = tester.getRect(richTexts.at(0));
      final p2Rect = tester.getRect(richTexts.at(1));

      final gesture = await tester.startGesture(
        Offset(p1Rect.left + 80, p1Rect.top + 12),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await gesture.moveTo(Offset(p1Rect.left + 140, (p1Rect.bottom + p2Rect.top) / 2));
      await tester.pump();
      await gesture.moveTo(Offset(p2Rect.left + 160, p2Rect.top + 12));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      final trackedText = tracker.extractSelectedPlainText();
      final trackedRanges = tracker.extractSelectedRanges();
      expect(trackedText, contains('\n'));
      expect(trackedRanges.map((r) => r.blockIndex).toSet(), equals({0, 1}));
    });
  });

  group('2. Scan Progress, Cover Extraction Progress & Failure Visibility', () {
    test('reports walking/indexing/covers progress and records failedDirs + lastScanError', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v23_scan_');
      addTearDown(() => tmp.delete(recursive: true));

      Directory(p.join(tmp.path, 'Readable')).createSync();
      Directory(p.join(tmp.path, 'LockedDir')).createSync();
      File(p.join(tmp.path, 'Readable', '示例影片1.mp4')).writeAsBytesSync([1, 2, 3]);
      File(p.join(tmp.path, 'Readable', '示例影片2.mp4')).writeAsBytesSync([4, 5, 6]);

      final srcRepo = DriftMediaSourceRepository(db);
      final src = await srcRepo.addSource(
        name: '示例视频源',
        rootPath: tmp.path,
        mediaType: MediaType.video,
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: _UnreadableSubdirFileSource(
          const LocalMediaFileSource(),
          'LockedDir',
        ),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      final updates = <ScanProgressUpdate>[];
      final res = await scanner.scanSource(src.uuid, onProgress: updates.add);

      expect(res.added, 1); // 'Readable' becomes a videoCollection
      expect(res.failedDirs, contains('LockedDir'));
      expect(res.hasWarnings, isTrue);

      expect(updates.any((u) => u.phase == ScanPhase.walking), isTrue);
      expect(updates.any((u) => u.phase == ScanPhase.indexing), isTrue);
      final coverUpdates =
          updates.where((u) => u.phase == ScanPhase.covers).toList();
      expect(coverUpdates, isNotEmpty);
      expect(coverUpdates.last.processed, coverUpdates.last.total);

      final updatedSrc = await srcRepo.getByUuid(src.uuid);
      expect(updatedSrc?.lastScanError, contains('LockedDir'));
    });

    testWidgets('SourcesPage displays lastScanError warning banner and details dialog', (tester) async {
      final now = DateTime.utc(2026, 11, 28);
      final fakeSrcRepo = _MemSourceRepo([
        MediaSource(
          uuid: 'src-warn-1',
          name: '示例图书源',
          rootPath: 'Z:\\MissingDrive\\Books',
          mediaType: MediaType.book,
          excludedSubdirs: const ['花絮', 'Sample'],
          lastScannedAt: now,
          lastScanError: '已跳过 2 个无法读取的子目录：\nLockedA\nLockedB',
          createdAt: now,
          updatedAt: now,
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaSourceRepositoryProvider.overrideWithValue(fakeSrcRepo),
            coverStorageProvider.overrideWithValue(_MemCovers()),
          ],
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: SourcesPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('已跳过 2 个无法读取的子目录'), findsOneWidget);
      expect(find.text('已排除 2 项'), findsOneWidget);

      await tester.tap(find.text('查看详情'));
      await tester.pumpAndSettle();
      expect(find.text('扫描警告与跳过目录'), findsOneWidget);
      expect(find.textContaining('LockedA'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('3. Book & Comic Metadata Persistence, Full-Field Search & Author Browse', () {
    test('persists EPUB metadata + ComicInfo author/publisher, searches summary/author/publisher, and filters by author', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v23_meta_');
      addTearDown(() => tmp.delete(recursive: true));

      final booksDir = Directory(p.join(tmp.path, 'Books'))..createSync();
      // Human-named file keeps its clean local filename even if OPF `<dc:title>`
      // carries noisy converter/packager tags (embedded title stays searchable in originalTitle).
      File(p.join(booksDir.path, '星海漫游录.epub')).writeAsBytesSync(
        _buildMinimalEpub(
          title: '1_星海无删减校对修正4',
          author: '林青羽',
          publisher: '晨星出版社',
          description: '关于星际灯塔守护者的科幻长篇。',
          publishDate: '2024-06-15',
        ),
      );
      // Opaque numeric-ID filename falls back to clean embedded `<dc:title>`.
      File(p.join(booksDir.path, '20220301.epub')).writeAsBytesSync(
        _buildMinimalEpub(
          title: '微风城笔记',
          author: '周明远',
          publisher: '云端书局',
          description: '记录山谷小镇四季变迁的散文集。',
          publishDate: '2022-03-01',
        ),
      );

      final comicsDir = Directory(p.join(tmp.path, 'Comics'))..createSync();
      const comicXml = '''<ComicInfo>
        <Title>云端航行 第一卷</Title>
        <Series>云端航行</Series>
        <Writer>陈墨</Writer>
        <Publisher>极光社</Publisher>
        <Year>2023</Year>
        <Summary>蒸汽飞艇冒险物语。</Summary>
      </ComicInfo>''';
      final cbz = Archive()
        ..addFile(ArchiveFile.bytes('ComicInfo.xml', utf8.encode(comicXml)))
        ..addFile(ArchiveFile.bytes('001.jpg', [0xFF, 0xD8, 0xFF, 0xD9]));
      File(p.join(comicsDir.path, 'comic_01.cbz'))
          .writeAsBytesSync(ZipEncoder().encode(cbz));

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final bookSrc = await srcRepo.addSource(
        name: 'Books',
        rootPath: booksDir.path,
        mediaType: MediaType.book,
      );
      final comicSrc = await srcRepo.addSource(
        name: 'Comics',
        rootPath: comicsDir.path,
        mediaType: MediaType.comic,
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      await scanner.scanSource(bookSrc.uuid);
      await scanner.scanSource(comicSrc.uuid);

      final books = await libRepo.watchItemsByType(MediaType.book).first;
      expect(books, hasLength(2));
      final b1 = books.firstWhere((e) => e.item.title == '星海漫游录').item;
      expect(b1.author, '林青羽');
      expect(b1.publisher, '晨星出版社');
      expect(b1.year, 2024);
      expect(b1.summary, contains('星际灯塔'));
      expect(b1.originalTitle, '1_星海无删减校对修正4');
      final b2 = books.firstWhere((e) => e.item.title == '微风城笔记').item;
      expect(b2.originalTitle, '20220301');

      final comics = await libRepo.watchItemsByType(MediaType.comic).first;
      expect(comics, hasLength(1));
      final c1 = comics.single.item;
      expect(c1.title, '云端航行 第一卷');
      expect(c1.author, '陈墨');
      expect(c1.publisher, '极光社');
      expect(c1.originalTitle, '云端航行');

      // Full-field search matches summary, author, and publisher!
      expect(
        (await libRepo
                .watchItemsByType(MediaType.book, searchQuery: '星际灯塔')
                .first)
            .map((e) => e.item.title),
        equals(['星海漫游录']),
      );
      expect(
        (await libRepo
                .watchItemsByType(MediaType.book, searchQuery: '云端书局')
                .first)
            .map((e) => e.item.title),
        equals(['微风城笔记']),
      );
      expect(
        (await libRepo
                .watchItemsByType(MediaType.comic, searchQuery: '极光社')
                .first)
            .map((e) => e.item.author),
        equals(['陈墨']),
      );

      // Author browse & filter via Riverpod providers
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final sub1 = container.listen(
        mediaLibraryEntriesProvider(MediaType.book),
        (_, _) {},
      );
      addTearDown(sub1.close);
      for (var i = 0; i < 30; i++) {
        if (container.read(mediaLibraryEntriesProvider(MediaType.book)).hasValue) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final authors = container.read(libraryAuthorsProvider(MediaType.book));
      expect(authors.map((a) => a.author), containsAll(['林青羽', '周明远']));

      container
          .read(libraryViewProvider.notifier)
          .setSelectedAuthor(MediaType.book, '林青羽');
      final filtered =
          container.read(mediaLibraryEntriesProvider(MediaType.book)).asData?.value ??
              const [];
      expect(filtered, hasLength(1));
      expect(filtered.single.displayTitle, '星海漫游录');
    });

    testWidgets('MediaLibraryPage top search bar hints summary search and matches by summary without empty dropdown', (tester) async {
      final now = DateTime.utc(2026, 11, 29);
      final fakeLibRepo = _MemLibraryRepo([
        MediaItemWithProgress(
          item: MediaItem(
            uuid: 'b-sum-1',
            sourceUuid: 'src-b',
            relativePath: 'book1.epub',
            mediaType: MediaType.book,
            subType: MediaSubType.epub,
            title: '星海漫游录',
            author: '林青羽',
            publisher: '晨星出版社',
            summary: '讲述星际灯塔守护者穿越星云的长篇科幻。',
            fileSize: 2048,
            fileModifiedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
          sourceRootPath: r'D:\Books',
        ),
        MediaItemWithProgress(
          item: MediaItem(
            uuid: 'b-sum-2',
            sourceUuid: 'src-b',
            relativePath: 'book2.epub',
            mediaType: MediaType.book,
            subType: MediaSubType.epub,
            title: '山谷随笔',
            author: '周明远',
            summary: '田园四季散文记录。',
            fileSize: 1024,
            fileModifiedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
          sourceRootPath: r'D:\Books',
        ),
      ]);

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryRepositoryProvider.overrideWithValue(fakeLibRepo),
            bookCollectionRepositoryProvider
                .overrideWithValue(_MemCollectionRepo()),
            mediaSourceRepositoryProvider.overrideWithValue(_MemSourceRepo([])),
            settingsRepositoryProvider
                .overrideWithValue(_MemSettingsRepo(const AppSettings())),
            coverStorageProvider.overrideWithValue(_MemCovers()),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaLibraryPage(
              mediaType: MediaType.book,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Placeholder explicitly tells users they can search author/publisher/summary
      expect(find.text('搜索标题、作者、出版社或简介...'), findsOneWidget);

      // AutoSuggestBox must disable built-in clear button so no duplicate '×' shows
      final searchBox = tester.widget<AutoSuggestBox<String>>(
        find.byType(AutoSuggestBox<String>),
      );
      expect(searchBox.clearButtonEnabled, isFalse);

      // Type a summary-only keyword into the search box
      await tester.enterText(find.byType(AutoSuggestBox<String>), '星际灯塔');
      await tester.pumpAndSettle();

      expect(find.byIcon(FluentIcons.clear), findsNothing);
      expect(find.text('星海漫游录'), findsAtLeastNWidgets(1));
      expect(find.text('山谷随笔'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    test('EpubBookHandle.readMetadata tolerates UTF-8 BOM and unescaped ampersands in OPF', () async {
      final tmp = await Directory.systemTemp.createTemp('mn_v232_epub_');
      addTearDown(() => tmp.delete(recursive: true));

      final archive = Archive()
        ..addFile(
          ArchiveFile.bytes(
            'META-INF/container.xml',
            utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>'''),
          ),
        )
        ..addFile(
          ArchiveFile.bytes(
            'OEBPS/content.opf',
            utf8.encode('\uFEFF<?xml version="1.0" encoding="UTF-8"?>'
                '<package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
                '<dc:title>示例奇幻长篇</dc:title>'
                '<dc:creator>示例作者甲</dc:creator>'
                '<dc:publisher>星云&晨光社</dc:publisher>'
                '<dc:description>网络连载版，共235章 & 番外篇。</dc:description>'
                '<dc:date>2021</dc:date>'
                '</metadata></package>'),
          ),
        );
      final epubPath = p.join(tmp.path, 'broken_amp.epub');
      File(epubPath).writeAsBytesSync(ZipEncoder().encode(archive));

      final raf = await const LocalMediaFileSource()
          .openRandomAccess(tmp.path, 'broken_amp.epub');
      final meta = await EpubBookHandle.readMetadata(raf);
      expect(meta, isNotNull);
      expect(meta!.title, '示例奇幻长篇');
      expect(meta.authors, equals(['示例作者甲']));
      expect(meta.publisher, '星云&晨光社');
      expect(meta.description, contains('共235章'));
    });

    test('multi-chapter ZIP comic expands all internal chapter folders and opens per-chapter pages', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v232_zipch_');
      addTearDown(() => tmp.delete(recursive: true));

      final fakeJpg1 = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0xFF, 0xD9]);
      final fakeJpg2 = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x02, 0xFF, 0xD9]);
      final zipArchive = Archive()
        ..addFile(ArchiveFile.bytes('示例漫画总集/index.cdif', utf8.encode('meta')))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第1话/001.jpg', fakeJpg1))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第1话/002.jpg', fakeJpg2))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第2话/001.jpg', fakeJpg1))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第10话/001.jpg', fakeJpg1))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第10话/002.jpg', fakeJpg2))
        ..addFile(ArchiveFile.bytes('示例漫画总集/第10话/003.jpg', fakeJpg1));
      File(p.join(tmp.path, '示例漫画总集.zip'))
          .writeAsBytesSync(ZipEncoder().encode(zipArchive));

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final src = await srcRepo.addSource(
        name: 'Comics',
        rootPath: tmp.path,
        mediaType: MediaType.comic,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      await scanner.scanSource(src.uuid);
      final items = await libRepo.watchItemsByType(MediaType.comic).first;
      expect(items, hasLength(1));
      final comic = items.single.item;
      expect(comic.subType, MediaSubType.comicSeries);
      expect(comic.unitCount, 3);

      final chapters = await libRepo.getChaptersForItem(comic.uuid);
      expect(chapters.map((c) => c.title).toList(), equals(['第1话', '第2话', '第10话']));
      expect(chapters.map((c) => c.pageCount).toList(), equals([2, 1, 3]));

      // Verify ComicChapterSession opens ONLY the targeted chapter's pages inside the ZIP
      for (var i = 0; i < chapters.length; i++) {
        final session = await ComicChapterSession.open(
          fileSource: const LocalMediaFileSource(),
          sourceRoot: tmp.path,
          chapter: chapters[i],
        );
        expect(session.pageCount, chapters[i].pageCount);
        final page0 = await session.loadPageBytes(0);
        expect(page0, equals(fakeJpg1));
        await session.close();
      }
    });

    test('CBZ with bare numeric ComicInfo <Title> syncs filename and handles renames without staying stuck', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v232_cbz_');
      addTearDown(() => tmp.delete(recursive: true));

      const bareXml = '''<?xml version="1.0" encoding="UTF-8"?>
<ComicInfo>
  <Title>70</Title>
  <Series>示例穿越日常</Series>
  <Number>70</Number>
  <Writer>示例工作室</Writer>
  <Summary>穿越日常测试简介。</Summary>
</ComicInfo>''';
      final cbzBytes = ZipEncoder().encode(
        Archive()
          ..addFile(ArchiveFile.bytes('ComicInfo.xml', utf8.encode(bareXml)))
          ..addFile(ArchiveFile.bytes('001.jpg', [0xFF, 0xD8, 0xFF, 0xD9])),
      );

      final origFile = File(p.join(tmp.path, '示例穿越日常70.cbz'))
        ..writeAsBytesSync(cbzBytes);
      // Also test a bare numeric filename '70.cbz' -> should compose '示例穿越日常 70'
      File(p.join(tmp.path, '70.cbz')).writeAsBytesSync(cbzBytes);

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final src = await srcRepo.addSource(
        name: 'Comics',
        rootPath: tmp.path,
        mediaType: MediaType.comic,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      await scanner.scanSource(src.uuid);
      var comics = await libRepo.watchItemsByType(MediaType.comic).first;
      expect(comics, hasLength(2));
      final namedComic = comics
          .firstWhere((e) => e.item.relativePath == '示例穿越日常70.cbz')
          .item;
      final bareFileComic =
          comics.firstWhere((e) => e.item.relativePath == '70.cbz').item;

      expect(namedComic.title, '示例穿越日常70');
      expect(namedComic.originalTitle, '示例穿越日常');
      expect(namedComic.author, '示例工作室');
      expect(bareFileComic.title, '示例穿越日常 70');

      // Rename the file on disk and rescan -> title syncs cleanly and preserves UUID!
      final mtime = origFile.lastModifiedSync();
      final renamed = File(p.join(tmp.path, '示例穿越日常 第70话.cbz'));
      origFile.renameSync(renamed.path);
      renamed.setLastModifiedSync(mtime);

      await scanner.scanSource(src.uuid);
      comics = await libRepo.watchItemsByType(MediaType.comic).first;
      final synced = comics.firstWhere((e) => e.item.uuid == namedComic.uuid).item;
      expect(synced.title, '示例穿越日常 第70话');
      expect(synced.relativePath, '示例穿越日常 第70话.cbz');
    });
  });

  group('4. Media Source Excluded Subdirectories', () {
    test('path exclusion utility matches segment names and relative prefixes', () {
      final rules = normalizeExcludePatterns(['  花絮 ', 'SeriesA\\Extras/', 'sample', 'SAMPLE']);
      expect(rules, equals(['花絮', 'SeriesA/Extras', 'sample']));
      expect(isExcludedRelativePath('花絮', rules), isTrue);
      expect(isExcludedRelativePath('Movies/花絮/clip.mp4', rules), isTrue);
      expect(isExcludedRelativePath('SeriesA/Extras/bonus.mkv', rules), isTrue);
      expect(isExcludedRelativePath('SeriesB/Extras/bonus.mkv', rules), isFalse);
      expect(isExcludedRelativePath('SeriesA/Main/ep01.mkv', rules), isFalse);
      expect(
        tryRelativeSubdirPath(r'D:\Media\Videos', r'D:\Media\Videos\SeriesA\花絮'),
        'SeriesA/花絮',
      );
      expect(
        tryRelativeSubdirPath(r'D:\Media\Videos', r'E:\Other\Folder'),
        isNull,
      );
    });

    test('scanner skips excluded subdirectories and removes newly excluded items on rescan', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v23_excl_');
      addTearDown(() => tmp.delete(recursive: true));

      Directory(p.join(tmp.path, '正片')).createSync();
      Directory(p.join(tmp.path, '花絮')).createSync();
      Directory(p.join(tmp.path, '广告')).createSync();
      File(p.join(tmp.path, '正片', '示例书籍A.txt')).writeAsStringSync('第一章 正文');
      File(p.join(tmp.path, '花絮', '示例花絮.txt')).writeAsStringSync('花絮内容');
      File(p.join(tmp.path, '广告', '示例广告.txt')).writeAsStringSync('推广内容');

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final src = await srcRepo.addSource(
        name: 'Books',
        rootPath: tmp.path,
        mediaType: MediaType.book,
        excludedSubdirs: const ['花絮'],
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      await scanner.scanSource(src.uuid);
      var items = await libRepo.watchItemsByType(MediaType.book).first;
      expect(items.map((e) => e.item.title), unorderedEquals(['示例书籍A', '示例广告']));

      // Now also exclude '广告' and rescan -> '示例广告' should be removed cleanly!
      await srcRepo.updateSourceConfig(
        uuid: src.uuid,
        excludedSubdirs: const ['花絮', '广告'],
      );
      final res2 = await scanner.scanSource(src.uuid);
      expect(res2.removed, 1);
      items = await libRepo.watchItemsByType(MediaType.book).first;
      expect(items.map((e) => e.item.title), equals(['示例书籍A']));
    });
  });

  group('5. Multi-Select Batch Video Scraping', () {
    testWidgets('scrapes ONLY the selected videos via multi-select bar', (tester) async {
      final now = DateTime.utc(2026, 11, 29);
      MediaItemWithProgress mkVideo(String id, String title) =>
          MediaItemWithProgress(
            item: MediaItem(
              uuid: id,
              sourceUuid: 'src-v',
              relativePath: '$title.mp4',
              mediaType: MediaType.video,
              subType: MediaSubType.videoSingle,
              title: title,
              fileSize: 1024,
              fileModifiedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
            sourceRootPath: r'D:\Videos',
          );

      final fakeLibRepo = _MemLibraryRepo([
        mkVideo('v-1', '测试电影甲'),
        mkVideo('v-2', '测试电影乙'),
        mkVideo('v-3', '测试电影丙'),
      ]);
      final fakeScraper = _TrackingVideoScraper();
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryRepositoryProvider.overrideWithValue(fakeLibRepo),
            bookCollectionRepositoryProvider
                .overrideWithValue(_MemCollectionRepo()),
            mediaSourceRepositoryProvider.overrideWithValue(_MemSourceRepo([])),
            settingsRepositoryProvider
                .overrideWithValue(_MemSettingsRepo(const AppSettings())),
            coverStorageProvider.overrideWithValue(_MemCovers()),
            videoScraperServiceProvider.overrideWithValue(fakeScraper),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaLibraryPage(
              mediaType: MediaType.video,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('多选整理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('测试电影甲'));
      await tester.tap(find.text('测试电影丙'));
      await tester.pumpAndSettle();

      expect(find.text('刮削所选'), findsOneWidget);
      await tester.tap(find.text('刮削所选'));
      // Advance fake clock past scrapeBatch's 220ms inter-item rate-limit pauses.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 260));
      }
      await tester.pump(const Duration(seconds: 5));

      expect(fakeScraper.scrapedQueries, unorderedEquals(['测试电影甲', '测试电影丙']));
      expect(fakeScraper.scrapedQueries, isNot(contains('测试电影乙')));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('6. Sidebar Width & Expanded State Persistence', () {
    test('DriftSettingsRepository persists sidebarExpanded and sidebarWidth', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftSettingsRepository(db);

      await repo.saveSettings(
        const AppSettings(
          sidebarExpanded: false,
          sidebarWidth: 256.0,
          metadataSyncVersion: AppSettings.currentMetadataSyncVersion,
        ),
      );
      final loaded = await repo.loadSettings();
      expect(loaded.sidebarExpanded, isFalse);
      expect(loaded.sidebarWidth, 256.0);
      expect(loaded.metadataSyncVersion, AppSettings.currentMetadataSyncVersion);
    });

    testWidgets('MainShell hydrates saved sidebar layout and persists toggle', (tester) async {
      final settingsRepo = _MemSettingsRepo(
        const AppSettings(sidebarExpanded: false, sidebarWidth: 252.0),
      );

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(settingsRepo),
            mediaSourceRepositoryProvider.overrideWithValue(_MemSourceRepo([])),
            mediaLibraryRepositoryProvider
                .overrideWithValue(_MemLibraryRepo(const [])),
            bookCollectionRepositoryProvider
                .overrideWithValue(_MemCollectionRepo()),
            coverStorageProvider.overrideWithValue(_MemCovers()),
          ],
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MainShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially collapsed (66px) per persisted settings!
      final toggleBtn = find.byKey(const Key('sidebar_toggle_button'));
      expect(toggleBtn, findsOneWidget);
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();

      expect(settingsRepo.current.sidebarExpanded, isTrue);
      expect(settingsRepo.current.sidebarWidth, 252.0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('7. Cross-Source Duplicate Prevention & Move Re-Homing', () {
    test('skips overlapping & copied files across sources and re-homes moved files preserving progress', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tmp = await Directory.systemTemp.createTemp('mn_v23_dedup_');
      addTearDown(() => tmp.delete(recursive: true));

      final rootA = Directory(p.join(tmp.path, 'BooksA'))..createSync();
      final nestedB = Directory(p.join(rootA.path, 'NestedB'))..createSync();
      final disjointC = Directory(p.join(tmp.path, 'BooksC'))..createSync();

      final payload = Uint8List.fromList(List<int>.generate(2048, (i) => i % 251));
      final fileOverlap = File(p.join(nestedB.path, '示例重叠书.txt'))
        ..writeAsBytesSync(payload);
      final fileCopyA = File(p.join(rootA.path, '示例副本书.txt'))
        ..writeAsBytesSync(payload);
      final fileCopyC = File(p.join(disjointC.path, '示例副本书.txt'))
        ..writeAsBytesSync(payload);
      // Force different mtime on copy to verify fast content fingerprint dedup!
      fileCopyC.setLastModifiedSync(
        fileCopyA.lastModifiedSync().add(const Duration(hours: 2)),
      );

      final movePayload =
          Uint8List.fromList(List<int>.generate(2400, (i) => (i * 7 + 3) % 251));
      final moveOrig = File(p.join(rootA.path, '示例迁移书.txt'))
        ..writeAsBytesSync(movePayload);
      final origMtime = moveOrig.lastModifiedSync();

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final progRepo = DriftReadingProgressRepository(db);

      final srcA = await srcRepo.addSource(
        name: 'SourceA',
        rootPath: rootA.path,
        mediaType: MediaType.book,
      );
      final srcB = await srcRepo.addSource(
        name: 'SourceB',
        rootPath: nestedB.path,
        mediaType: MediaType.book,
      );
      final srcC = await srcRepo.addSource(
        name: 'SourceC',
        rootPath: disjointC.path,
        mediaType: MediaType.book,
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _FakeThumb(),
        sourceRepository: srcRepo,
      );

      // 1. Scan SourceA -> indexes 3 books
      final resA = await scanner.scanSource(srcA.uuid);
      expect(resA.added, 3);
      expect(fileOverlap.existsSync(), isTrue);

      // 2. Scan overlapping nested SourceB -> skips overlapping book!
      final resB = await scanner.scanSource(srcB.uuid);
      expect(resB.added, 0);
      expect(resB.skippedDuplicates, 1);

      // 3. Scan disjoint SourceC containing identical-content copy with altered mtime -> skips duplicate!
      final resC = await scanner.scanSource(srcC.uuid);
      expect(resC.added, 0);
      expect(resC.skippedDuplicates, 1);

      final allBeforeMove = await libRepo.watchItemsByType(MediaType.book).first;
      expect(allBeforeMove, hasLength(3));

      // 4. Save progress on '示例迁移书', move file from SourceA to SourceC -> UUID & progress survive!
      final movingItem =
          allBeforeMove.firstWhere((e) => e.item.title == '示例迁移书').item;
      await progRepo.saveProgress(
        mediaItemUuid: movingItem.uuid,
        pageIndex: 4,
        totalPages: 10,
        scrollFraction: 0.4,
        progressRatio: 0.4,
      );

      final moveDest = File(p.join(disjointC.path, '示例迁移书_已移动.txt'));
      moveOrig.renameSync(moveDest.path);
      moveDest.setLastModifiedSync(origMtime);

      final resC2 = await scanner.scanSource(srcC.uuid);
      expect(resC2.moved, 1);

      final allAfterMove = await libRepo.watchItemsByType(MediaType.book).first;
      expect(allAfterMove, hasLength(3));
      final migrated = allAfterMove.firstWhere((e) => e.item.uuid == movingItem.uuid);
      expect(migrated.item.sourceUuid, srcC.uuid);
      expect(migrated.item.relativePath, '示例迁移书_已移动.txt');
      expect(migrated.progress?.progressRatio, closeTo(0.4, 0.01));
    });
  });
}
