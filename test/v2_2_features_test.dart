import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/library/book_collections_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/book_collection.dart';
import 'package:media_nook/domain/entities/media_chapter.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/reading_progress.dart';
import 'package:media_nook/domain/repositories/repositories.dart';
import 'package:media_nook/presentation/windows/pages/comic_reader/comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/library/book_collection_page.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';
import 'package:media_nook/presentation/windows/theme/app_icons.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';
import 'package:path/path.dart' as p;

// Valid 1×1 transparent PNG bytes for comic reader page tests.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _MemCovers implements CoverStorageService {
  final Map<String, Uint8List> store = {};

  @override
  Future<void> clearAllCovers() async => store.clear();

  @override
  Future<({int freedBytes, int removedCount})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<void> deleteCover(String cacheKey) async => store.remove(cacheKey);

  @override
  Future<({int freedBytes, int removedCount})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<int> getCoverCacheSizeBytes() async => 0;

  @override
  Future<bool> hasCover(String cacheKey) async => store.containsKey(cacheKey);

  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => store[cacheKey];

  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async =>
      store[cacheKey] = bytes;
}

class _ConcurrencyTrackingThumb implements VideoThumbnailExtractor {
  int active = 0;
  int peak = 0;
  int calls = 0;

  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async {
    calls++;
    active++;
    if (active > peak) peak = active;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    active--;
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
  }
}

class _MemComicFileSource implements MediaFileSource {
  _MemComicFileSource(this.pagesByChapter);

  final Map<String, List<String>> pagesByChapter;

  @override
  Future<bool> exists(String rootPath, String relativePath) async => true;

  @override
  Future<MediaFsStat> stat(String rootPath, String relativePath) async =>
      MediaFsStat(
        exists: true,
        isDirectory: pagesByChapter.containsKey(relativePath.replaceAll('\\', '/')),
        size: _tinyPng.length,
        modifiedAt: DateTime.utc(2026, 11, 28),
      );

  @override
  Future<List<MediaFsEntry>> listDirectory(
    String rootPath,
    String relativePath, {
    bool recursive = false,
  }) async {
    final norm = relativePath.replaceAll('\\', '/');
    final files = pagesByChapter[norm] ?? const <String>[];
    final now = DateTime.utc(2026, 11, 28);
    return [
      for (final f in files)
        MediaFsEntry(
          name: f,
          relativePath: '$norm/$f',
          isDirectory: false,
          size: _tinyPng.length,
          modifiedAt: now,
        ),
    ];
  }

  @override
  Future<RandomAccessByteSource> openRandomAccess(
    String rootPath,
    String relativePath,
  ) {
    throw UnsupportedError('Folder comics do not use random access');
  }

  @override
  Future<Uint8List> readAllBytes(String rootPath, String relativePath) async =>
      _tinyPng;

  @override
  String resolveNativePath(String rootPath, String relativePath) =>
      p.join(rootPath, relativePath);
}

class _MemBookmarkRepo implements BookmarkRepository {
  @override
  Future<List<BookmarkSearchHit>> searchBookmarks(String query) async => [
    for (final b in _items)
      if (!b.isDeleted &&
          (b.title.contains(query) || b.excerpt.contains(query)))
        (bookmark: b, workTitle: b.mediaItemUuid),
  ];

  final List<BookBookmark> _items = [];
  final StreamController<List<BookBookmark>> _ctrl =
      StreamController<List<BookBookmark>>.broadcast();
  int _seq = 0;

  void _emit(String mediaItemUuid) {
    _ctrl.add(
      _items
          .where((b) => b.mediaItemUuid == mediaItemUuid && !b.isDeleted)
          .toList(),
    );
  }

  @override
  Stream<List<BookBookmark>> watchBookmarks(String mediaItemUuid) async* {
    yield _items
        .where((b) => b.mediaItemUuid == mediaItemUuid && !b.isDeleted)
        .toList();
    yield* _ctrl.stream;
  }

  @override
  Future<List<BookBookmark>> getBookmarks(String mediaItemUuid) async => _items
      .where((b) => b.mediaItemUuid == mediaItemUuid && !b.isDeleted)
      .toList();

  @override
  Future<BookBookmark> addBookmark({
    required String mediaItemUuid,
    String? chapterUuid,
    required String title,
    String excerpt = '',
    required int pageIndex,
    String? locatorJson,
  }) async {
    final now = DateTime.utc(2026, 11, 28);
    final bm = BookBookmark(
      uuid: 'bm-${++_seq}',
      mediaItemUuid: mediaItemUuid,
      chapterUuid: chapterUuid,
      title: title,
      excerpt: excerpt,
      pageIndex: pageIndex,
      locatorJson: locatorJson,
      createdAt: now,
      updatedAt: now,
    );
    _items.insert(0, bm);
    _emit(mediaItemUuid);
    return bm;
  }

  @override
  Future<void> softDeleteBookmark(String bookmarkUuid) async {
    final idx = _items.indexWhere((b) => b.uuid == bookmarkUuid);
    if (idx < 0) return;
    final old = _items.removeAt(idx);
    _emit(old.mediaItemUuid);
  }

  Future<void> dispose() => _ctrl.close();
}

class _NoopProgressRepo implements ReadingProgressRepository {
  @override
  Future<ReadingProgress?> getProgress(String mediaItemUuid) async => null;

  @override
  Future<void> saveProgress({
    required String mediaItemUuid,
    String? chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  }) async {}

  @override
  Future<Map<String, double>> videoChapterFractions(String mediaItemUuid) async =>
      const {};

  @override
  Future<ReadingProgress?> getChapterProgress(
    String mediaItemUuid,
    String chapterUuid,
  ) async =>
      null;

  @override
  Future<void> saveChapterProgress({
    required String mediaItemUuid,
    required String chapterUuid,
    required int pageIndex,
    required int totalPages,
    required double scrollFraction,
    required double progressRatio,
    String? locatorJson,
  }) async {}
}

void main() {
  group('Collection mediaType Isolation (Schema v6)', () {
    test(
        'same-title book collection and auto-grouped movie box-set stay strictly isolated by mediaType',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final colRepo = DriftBookCollectionRepository(db);

      final tmp = await Directory.systemTemp.createTemp('medianook_v22_col_');
      addTearDown(() => tmp.delete(recursive: true));

      final booksDir = Directory(p.join(tmp.path, 'Books'))..createSync();
      File(p.join(booksDir.path, '奇幻系列 第一卷.txt')).writeAsStringSync('第一章 内容');
      File(p.join(booksDir.path, '奇幻系列 第二卷.txt')).writeAsStringSync('第二章 内容');

      final videosDir = Directory(p.join(tmp.path, 'Videos'))..createSync();
      final sagaDir = Directory(p.join(videosDir.path, '奇幻系列'))..createSync();
      File(p.join(sagaDir.path, '奇幻系列第一部-2001.mp4')).writeAsBytesSync([1, 2]);
      File(p.join(sagaDir.path, '奇幻系列第二部-2002.mp4')).writeAsBytesSync([3, 4]);
      File(p.join(sagaDir.path, '奇幻系列第三部-2004.mp4')).writeAsBytesSync([5, 6]);

      final bookSrc = await srcRepo.addSource(
        name: 'Books',
        rootPath: booksDir.path,
        mediaType: MediaType.book,
      );
      final videoSrc = await srcRepo.addSource(
        name: 'Videos',
        rootPath: videosDir.path,
        mediaType: MediaType.video,
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _ConcurrencyTrackingThumb(),
        sourceRepository: srcRepo,
      );

      // 1. Scan books and create a Book collection named "奇幻系列".
      await scanner.scanSource(bookSrc.uuid);
      final books = await libRepo.watchItemsByType(MediaType.book).first;
      expect(books.length, 2);
      final bookCol = await colRepo.createCollection(
        title: '奇幻系列',
        mediaItemUuids: books.map((b) => b.item.uuid).toList(),
        mediaType: MediaType.book,
      );
      expect(bookCol.mediaType, MediaType.book);

      // 2. Scan videos containing a movie-series folder ALSO named "奇幻系列".
      await scanner.scanSource(videoSrc.uuid);

      final allCols = await colRepo.watchCollections().first;
      expect(allCols.length, 2);

      final bookCols =
          allCols.where((c) => c.collection.mediaType == MediaType.book).toList();
      final videoCols = allCols
          .where((c) => c.collection.mediaType == MediaType.video)
          .toList();

      expect(bookCols.length, 1);
      expect(bookCols.single.collection.title, '奇幻系列');
      expect(bookCols.single.items.length, 2);
      expect(
        bookCols.single.items.every((i) => i.item.mediaType == MediaType.book),
        isTrue,
      );

      expect(videoCols.length, 1);
      expect(videoCols.single.collection.title, '奇幻系列');
      expect(videoCols.single.items.length, 3);
      expect(
        videoCols.single.items.every((i) => i.item.mediaType == MediaType.video),
        isTrue,
      );

      // Verify Riverpod collectionsByTypeProvider isolates them cleanly.
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final sub = container.listen(bookCollectionsProvider, (_, _) {});
      addTearDown(sub.close);
      for (var i = 0; i < 30; i++) {
        if (container.read(bookCollectionsProvider).hasValue) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(
        container.read(collectionsByTypeProvider(MediaType.book)).length,
        1,
      );
      expect(
        container.read(collectionsByTypeProvider(MediaType.video)).length,
        1,
      );
    });
  });

  group('Parallel Cover Extraction Pool', () {
    test('extracts multiple covers concurrently within bounded worker limit',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final tmp = await Directory.systemTemp.createTemp('medianook_v22_par_');
      addTearDown(() => tmp.delete(recursive: true));

      for (var i = 1; i <= 8; i++) {
        File(p.join(tmp.path, '示例影片_$i.mp4')).writeAsBytesSync([i, i + 1]);
      }

      final src = await srcRepo.addSource(
        name: 'Videos',
        rootPath: tmp.path,
        mediaType: MediaType.video,
      );
      final covers = _MemCovers();
      final thumbTracker = _ConcurrencyTrackingThumb();
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: covers,
        videoThumbnailExtractor: thumbTracker,
        sourceRepository: srcRepo,
        coverConcurrency: 4,
      );

      await scanner.scanSource(src.uuid);

      expect(thumbTracker.calls, 8);
      expect(thumbTracker.peak, greaterThanOrEqualTo(2));
      expect(thumbTracker.peak, lessThanOrEqualTo(4));

      final items = await libRepo.watchItemsByType(MediaType.video).first;
      expect(items.length, 8);
      for (final entry in items) {
        expect(entry.item.coverCacheKey, isNotNull);
        expect(covers.store.containsKey(entry.item.coverCacheKey), isTrue);
      }
    });
  });

  group('Comic Reader Bookmarks', () {
    testWidgets('adds, lists, jumps across chapters, and deletes comic bookmarks',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final bmRepo = _MemBookmarkRepo();
      addTearDown(bmRepo.dispose);
      final now = DateTime.utc(2026, 11, 28);

      final entry = MediaItemWithProgress(
        sourceRootPath: 'mem://comics',
        item: MediaItem(
          uuid: 'comic-bm-uuid',
          sourceUuid: 'src-c',
          mediaType: MediaType.comic,
          subType: MediaSubType.comicSeries,
          title: '示例漫画',
          relativePath: '示例漫画',
          fileSize: 400,
          fileModifiedAt: now,
          unitCount: 2,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final chapters = [
        MediaChapter(
          uuid: 'ch-1',
          mediaItemUuid: 'comic-bm-uuid',
          title: '第01话',
          relativePath: '示例漫画/第01话',
          containerType: ChapterContainerType.folder,
          sortIndex: 0,
          fileSize: 200,
          fileModifiedAt: now,
          pageCount: 2,
          createdAt: now,
          updatedAt: now,
        ),
        MediaChapter(
          uuid: 'ch-2',
          mediaItemUuid: 'comic-bm-uuid',
          title: '第02话',
          relativePath: '示例漫画/第02话',
          containerType: ChapterContainerType.folder,
          sortIndex: 1,
          fileSize: 200,
          fileModifiedAt: now,
          pageCount: 2,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final memFs = _MemComicFileSource(const {
        '示例漫画/第01话': ['01.png', '02.png'],
        '示例漫画/第02话': ['01.png', '02.png'],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookmarkRepositoryProvider.overrideWithValue(bmRepo),
            readingProgressRepositoryProvider
                .overrideWithValue(_NoopProgressRepo()),
            coverStorageProvider.overrideWithValue(_MemCovers()),
            mediaFileSourceProvider.overrideWithValue(memFs),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: ComicReaderPage(
              entry: entry,
              chapters: chapters,
              initialChapterIndex: 0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);

      // 1. Tap toolbar bookmark button on Chapter 1 Page 1.
      final addBmBtn = find.byIcon(AppIcons.bookmark).first;
      await tester.tap(addBmBtn);
      await tester.pump(const Duration(milliseconds: 250));

      var saved = await bmRepo.getBookmarks('comic-bm-uuid');
      expect(saved.length, 1);
      expect(saved.single.chapterUuid, 'ch-1');
      expect(saved.single.pageIndex, 0);
      expect(find.byIcon(AppIcons.bookmarkFilled), findsAtLeastNWidgets(1));

      // 2. Navigate to Chapter 2, pin right inspector, then jump back via bookmark tile.
      await tester.tap(find.byIcon(AppIcons.forward).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byIcon(AppIcons.bookmarkFilled), findsNothing);

      await tester.tap(find.byIcon(AppIcons.panelRight).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Bookmark tile for 第01话 is visible in the right sidebar -> tap to jump back!
      expect(find.byType(ReaderBookmarkTile), findsOneWidget);
      await tester.tap(find.byType(ReaderBookmarkTile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byIcon(AppIcons.bookmarkFilled), findsAtLeastNWidgets(1));

      // 3. Delete bookmark from toolbar toggle button.
      await tester.tap(find.byIcon(AppIcons.bookmarkFilled).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      saved = await bmRepo.getBookmarks('comic-bm-uuid');
      expect(saved, isEmpty);
      expect(tester.takeException(), isNull);

      // Advance past auto-dismiss toast timer and unmount widget tree cleanly.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('Collection Add-to-Existing & Add-More-Items Regression Tests', () {
    testWidgets(
        'ModernDropdownPill normalizes minWidth > default maxWidth without crashing, and BookCollectionPage Add-More dialog reactively loads ungrouped items',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1. Regression for BoxConstraints(340.0<=w<=280.0; NOT NORMALIZED)
      String selectedVal = 'col-1';
      await tester.pumpWidget(
        FluentApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(
            child: SizedBox(
              width: 380,
              child: ModernDropdownPill<String>(
                value: selectedVal,
                minWidth: 340,
                expand: true,
                onChanged: (v) => selectedVal = v,
                options: const [
                  ModernOption(value: 'col-1', label: '示例轻小说合集 (2 卷)'),
                  ModernOption(value: 'col-2', label: '另一套示例合集 (3 卷)'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('示例轻小说合集 (2 卷)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('另一套示例合集 (3 卷)'));
      await tester.pumpAndSettle();
      expect(selectedVal, 'col-2');
      expect(tester.takeException(), isNull);

      // 2. Regression for BookCollectionPage "Add More" finding zero ungrouped items
      //    when opened directly before MediaLibraryPage was ever mounted.
      final now = DateTime.utc(2026, 11, 28);
      final book1 = MediaItemWithProgress(
        sourceRootPath: 'C:\\Books',
        item: MediaItem(
          uuid: 'b-1',
          sourceUuid: 'src-b',
          mediaType: MediaType.book,
          subType: MediaSubType.epub,
          title: '示例轻小说 第1卷',
          relativePath: 'b1.epub',
          fileSize: 100,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final book2 = MediaItemWithProgress(
        sourceRootPath: 'C:\\Books',
        item: MediaItem(
          uuid: 'b-2',
          sourceUuid: 'src-b',
          mediaType: MediaType.book,
          subType: MediaSubType.epub,
          title: '示例轻小说 第2卷',
          relativePath: 'b2.epub',
          fileSize: 100,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final book3 = MediaItemWithProgress(
        sourceRootPath: 'C:\\Books',
        item: MediaItem(
          uuid: 'b-3',
          sourceUuid: 'src-b',
          mediaType: MediaType.book,
          subType: MediaSubType.epub,
          title: '示例短篇集 第1卷',
          relativePath: 'b3.epub',
          fileSize: 100,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final col = BookCollectionWithItems(
        collection: BookCollection(
          uuid: 'col-1',
          title: '示例轻小说合集',
          mediaType: MediaType.book,
          createdAt: now,
          updatedAt: now,
        ),
        items: [book1],
      );
      final col2 = BookCollectionWithItems(
        collection: BookCollection(
          uuid: 'col-2',
          title: '示例短篇合集',
          mediaType: MediaType.book,
          createdAt: now,
          updatedAt: now,
        ),
        items: [book3],
      );

      final addedCalls = <(String, List<String>)>[];
      final fakeColRepo = _MemCollectionRepo(
        initial: [col, col2],
        onAddBooks: (colId, ids) => addedCalls.add((colId, ids)),
      );
      final fakeLibRepo = _MemLibraryRepo([book1, book2, book3]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookCollectionRepositoryProvider.overrideWithValue(fakeColRepo),
            mediaLibraryRepositoryProvider.overrideWithValue(fakeLibRepo),
            coverStorageProvider.overrideWithValue(_MemCovers()),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const BookCollectionPage(
              collectionUuid: 'col-1',
              initialTitle: '示例轻小说合集',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Click "添加更多图书" -> dialog must reactively stream and list ungrouped book2!
      await tester.tap(find.byIcon(AppIcons.add).first);
      await tester.pumpAndSettle();
      expect(find.text('示例轻小说 第2卷'), findsOneWidget);
      await tester.tap(find.text('示例轻小说 第2卷'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(addedCalls, hasLength(1));
      expect(addedCalls.first.$1, 'col-1');
      expect(addedCalls.first.$2, equals(['b-2']));
      expect(tester.takeException(), isNull);

      // 3. Verify MediaLibraryPage full end-to-end "Add to existing collection"
      // flow: multi-select -> select book2 -> open dialog -> switch to existing
      // collection -> open ModernDropdownPill -> choose col-2 -> confirm.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookCollectionRepositoryProvider.overrideWithValue(fakeColRepo),
            mediaLibraryRepositoryProvider.overrideWithValue(fakeLibRepo),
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

      // Enter multi-select and select standalone book2
      await tester.tap(find.text('多选整理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('示例轻小说 第2卷'));
      await tester.pumpAndSettle();

      // Open "添加到合集" modal and switch to "加入已有合集"
      await tester.tap(find.text('添加到合集'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入已有合集'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Open ModernDropdownPill (previously crashed with BoxConstraints(340<=w<=280))
      await tester.tap(
        find.descendant(
          of: find.byType(ModernModalDialog),
          matching: find.byType(ModernDropdownPill<String>),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Select col-2 from flyout menu; modal must stay open for Confirm
      await tester.tap(find.textContaining('示例短篇合集').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(addedCalls, hasLength(2));
      expect(addedCalls.last.$1, 'col-2');
      expect(addedCalls.last.$2, equals(['b-2']));

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}

class _MemLibraryRepo implements MediaLibraryRepository {
  _MemLibraryRepo(this.items);
  final List<MediaItemWithProgress> items;

  @override
  Stream<List<MediaItemWithProgress>> watchItemsByType(
    MediaType type, {
    String searchQuery = '',
    LibrarySortBy sortBy = LibrarySortBy.titleAsc,
  }) =>
      Stream.value(items.where((i) => i.item.mediaType == type).toList());

  @override
  Future<MediaItemWithProgress?> getItemByUuid(String uuid) async => null;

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
  _MemCollectionRepo({required this.initial, required this.onAddBooks});
  final List<BookCollectionWithItems> initial;
  final void Function(String colId, List<String> ids) onAddBooks;

  @override
  Stream<List<BookCollectionWithItems>> watchCollections() =>
      Stream.value(initial);

  @override
  Stream<BookCollectionWithItems?> watchCollectionByUuid(
    String collectionUuid,
  ) =>
      Stream.value(
        initial
            .where((c) => c.collection.uuid == collectionUuid)
            .firstOrNull,
      );

  @override
  Future<BookCollection> createCollection({
    required String title,
    required List<String> mediaItemUuids,
    MediaType? mediaType,
  }) async =>
      initial.first.collection;

  @override
  Future<void> addBooksToCollection({
    required String collectionUuid,
    required List<String> mediaItemUuids,
  }) async {
    onAddBooks(collectionUuid, mediaItemUuids);
  }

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
