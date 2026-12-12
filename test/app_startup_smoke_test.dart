import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/application/book_reader/bookmarks_provider.dart';
import 'package:media_nook/application/library/book_collections_controller.dart';
import 'package:media_nook/application/library/home_dashboard_provider.dart';
import 'package:media_nook/application/library/library_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/sources/sources_controller.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/book_collection.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/media_source.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reading_progress.dart';
import 'package:media_nook/domain/repositories/repositories.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/reflow_page_view.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/reflow_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';
import 'package:media_nook/presentation/windows/pages/library/sources_page.dart';
import 'package:media_nook/presentation/windows/pages/settings/settings_page.dart';
import 'package:media_nook/presentation/windows/shell/main_shell.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/theme/app_icons.dart';
import 'package:media_nook/presentation/windows/widgets/media_poster_card.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

class _FakeStorage implements StorageModeService, CoverStorageService {
  @override
  String get coverCacheDirectoryPath => 'C:\\MediaNook\\cache\\covers';
  @override
  String get currentDataDirectoryPath => 'C:\\MediaNook';
  @override
  String get defaultDataDirectoryPath => 'C:\\MediaNook';
  @override
  String get databaseFilePath => 'C:\\MediaNook\\db\\medianook.sqlite';
  @override
  bool get isCustomDataDirectory => false;
  @override
  Future<void> setCustomDataDirectory(String targetDirectoryPath) async {}
  @override
  Future<void> resetToDefaultDataDirectory() async {}
  @override
  Future<SavedWindowBounds?> loadWindowBounds({String? windowKey}) async => null;
  @override
  Future<void> saveWindowBounds({
    required double width,
    required double height,
    required bool isMaximized,
    String? windowKey,
  }) async {}
  @override
  Future<void> exportBackupZip(String destZipPath) async {}
  @override
  Future<void> stageRestoreBackupZip(String srcZipPath) async {}
  @override
  Future<void> clearAllCovers() async {}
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
  @override
  Future<void> deleteCover(String cacheKey) async {}
  @override
  Future<bool> hasCover(String cacheKey) async => false;
  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => null;
  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {}
}

class _FakeSettingsRepo implements SettingsRepository {
  @override
  Future<AppSettings> loadSettings() async => const AppSettings();
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

Widget _wrapFluent(Widget child, _FakeStorage storage) {
  return ProviderScope(
    overrides: [
      storageModeServiceProvider.overrideWithValue(storage),
      coverStorageProvider.overrideWithValue(storage),
      settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepo()),
      mediaSourcesProvider.overrideWith((ref) => Stream.value(const <MediaSource>[])),
      libraryItemsProvider.overrideWith(
        (ref, type) => Stream.value(const <MediaItemWithProgress>[]),
      ),
      bookCollectionsProvider.overrideWith(
        (ref) => Stream.value(const <BookCollectionWithItems>[]),
      ),
      bookLibraryEntriesProvider.overrideWithValue(
        const AsyncData(<BookLibraryEntry>[]),
      ),
      mediaLibraryEntriesProvider.overrideWith(
        (ref, type) => const AsyncData(<BookLibraryEntry>[]),
      ),
      homeDashboardProvider.overrideWithValue(
        const AsyncData(
          HomeDashboardData(
            bookCount: 0,
            comicCount: 0,
            videoCount: 0,
            recentlyAdded: [],
            recentlyRead: [],
            allItems: [],
          ),
        ),
      ),
    ],
    child: FluentApp(
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
        FluentLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'Library distinguishes an empty library from a search with no matches',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final source = await container
          .read(mediaSourceRepositoryProvider)
          .addSource(
            name: '示例书架',
            rootPath: 'C:/Books',
            mediaType: MediaType.book,
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: MediaLibraryPage(
              mediaType: MediaType.book,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('媒体库暂无内容'), findsOneWidget);
      expect(find.text('前往添加媒体源'), findsOneWidget);

      await db
          .into(db.mediaItemsTable)
          .insert(
            MediaItemsTableCompanion.insert(
              uuid: 'book-a',
              sourceUuid: source.uuid,
              mediaType: 'book',
              subType: 'txt',
              title: '示例图书',
              relativePath: 'book.txt',
              fileModifiedAt: 1,
              createdAt: 1,
              updatedAt: 1,
            ),
          );
      await tester.enterText(find.byType(AutoSuggestBox<String>), '不存在的关键词');
      await tester.pumpAndSettle();
      expect(find.text('没有符合条件的作品'), findsOneWidget);
      expect(find.text('前往添加媒体源'), findsNothing);

      await tester.tap(find.text('清除搜索和筛选'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaPosterCard), findsOneWidget);
      expect(
        container.read(libraryViewProvider)[MediaType.book]?.searchQuery,
        isEmpty,
      );
      expect(
        tester
            .widget<AutoSuggestBox<String>>(find.byType(AutoSuggestBox<String>))
            .controller
            ?.text,
        isEmpty,
      );
    },
  );

  testWidgets('Home, recent and collection Continue open the saved video episode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final source = await container
        .read(mediaSourceRepositoryProvider)
        .addSource(
          name: '示例剧集库',
          rootPath: 'C:/Library',
          mediaType: MediaType.video,
        );
    await db
        .into(db.mediaItemsTable)
        .insert(
          MediaItemsTableCompanion.insert(
            uuid: 'series-a',
            sourceUuid: source.uuid,
            mediaType: 'video',
            subType: 'video_collection',
            title: '示例系列',
            relativePath: 'Series',
            fileModifiedAt: 1,
            createdAt: 1,
            updatedAt: 1,
          ),
        );
    for (var episode = 1; episode <= 2; episode++) {
      await db
          .into(db.mediaChaptersTable)
          .insert(
            MediaChaptersTableCompanion.insert(
              uuid: 'ep-$episode',
              seasonNumber: Value(episode),
              episodeNumber: const Value(1),
              mediaItemUuid: 'series-a',
              title: '第 $episode 集',
              relativePath: 'Series/Episode $episode.mp4',
              containerType: 'video_file',
              fileModifiedAt: 1,
              createdAt: 1,
              updatedAt: 1,
            ),
          );
    }
    await container
        .read(readingProgressRepositoryProvider)
        .saveProgress(
          mediaItemUuid: 'series-a',
          chapterUuid: 'ep-2',
          pageIndex: 0,
          totalPages: 2,
          scrollFraction: 0,
          progressRatio: .25,
          locatorJson: '{"positionMs":42000,"durationMs":160000}',
        );
    final collection = await container
        .read(bookCollectionRepositoryProvider)
        .createCollection(title: '示例影视合集', mediaItemUuids: ['series-a']);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FluentApp(
          locale: Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: MainShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('home_continue_local_series-a'));
    expect(find.textContaining('00:42'), findsOneWidget);
    expect(find.textContaining('第 2 季 · 第 1 集'), findsOneWidget);
    final repo = container.read(readingProgressRepositoryProvider);
    await tester.tap(card, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('从继续列表移除'));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect((await repo.getProgress('series-a'))!.chapterUuid, 'ep-2');
    await repo.saveProgress(
      mediaItemUuid: 'series-a',
      chapterUuid: 'ep-2',
      pageIndex: 1,
      totalPages: 2,
      scrollFraction: .97,
      progressRatio: .985,
      locatorJson: '{"positionMs":155000,"durationMs":160000}',
    );
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await repo.saveProgress(
      mediaItemUuid: 'series-a',
      chapterUuid: 'ep-1',
      pageIndex: 0,
      totalPages: 2,
      scrollFraction: 1,
      progressRatio: .5,
      locatorJson: '{"positionMs":159000,"durationMs":160000}',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('下一集 · 第 2 季 · 第 1 集'), findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();
    final next = tester.widget<VideoPlayerPage>(find.byType(VideoPlayerPage));
    expect(next.playlist[next.initialIndex].chapterUuid, 'ep-2');
    Navigator.of(tester.element(find.byType(VideoPlayerPage))).pop();
    await tester.pumpAndSettle();
    await repo.saveProgress(
      mediaItemUuid: 'series-a',
      chapterUuid: 'ep-2',
      pageIndex: 1,
      totalPages: 2,
      scrollFraction: .25,
      progressRatio: .625,
      locatorJson: '{"positionMs":42000,"durationMs":160000}',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('00:42'), findsOneWidget);
    final replay = await container.read(mediaLibraryRepositoryProvider).getItemByUuid('series-a');
    expect(replay!.item.shelfStatus, ShelfStatus.completed);
    final library = container.read(mediaLibraryRepositoryProvider);
    await library.updateItemShelfStatus('series-a', ShelfStatus.completed);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await repo.saveProgress(
      mediaItemUuid: 'series-a',
      chapterUuid: 'ep-2',
      pageIndex: 1,
      totalPages: 2,
      scrollFraction: .25,
      progressRatio: .625,
      locatorJson: '{"positionMs":42000,"durationMs":160000}',
    );
    await library.updateItemUserRating('series-a', 4);
    await library.updateItemTags('series-a',['Sample']);
    await tester.pumpAndSettle();
    expect(find.textContaining('00:42'), findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();
    Future<void> checkPlayback() async {
      final playerFinder = find.byType(VideoPlayerPage);
      final player = tester.widget<VideoPlayerPage>(playerFinder);
      expect(player.playlist[player.initialIndex].chapterUuid, 'ep-2');
      expect(player.initialPosition, const Duration(seconds: 42));
      Navigator.of(tester.element(playerFinder)).pop();
      await tester.pumpAndSettle();
    }

    await checkPlayback();

    await tester.tap(find.byKey(const Key('home_continue_view_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MediaPosterCard).first);
    await tester.pumpAndSettle();
    await checkPlayback();

    await tester.tap(
      find.byKey(ValueKey('sidebar_collection_tile_${collection.uuid}')),
    );
    await tester.pumpAndSettle();
    final themeButton = find.byKey(const Key('sidebar_theme_button'));
    expect(themeButton, findsOneWidget);
    final backButton = find.byKey(const Key('embedded_collection_back'));
    expect(backButton, findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    await tester.tap(find.text('继续观看'));
    await tester.pumpAndSettle();
    await checkPlayback();
    await tester.tap(backButton);
    await tester.pumpAndSettle();
    expect(backButton, findsNothing);

    for (final expected in [
      AppThemePreference.light,
      AppThemePreference.dark,
      AppThemePreference.system,
    ]) {
      await tester.tap(themeButton);
      await tester.pumpAndSettle();
      expect(find.byType(MenuFlyout), findsNothing);
      expect(
        container.read(appSettingsProvider).requireValue.themePreference,
        expected,
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Ctrl+K opens a local excerpt at its saved paragraph ahead of resume progress', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final text = ['第一章 开始', '旧进度', '第二章 重逢',
      for (var i = 0; i < 100; i++) '第 $i 段，记录一段完整的旅程。'].join('\n\n');
    final container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      mediaFileSourceProvider.overrideWithValue(_FakeFileSource(utf8.encode(text))),
    ]);
    addTearDown(container.dispose);
    final source = await container.read(mediaSourceRepositoryProvider).addSource(
      name: '本地书架', rootPath: 'C:/Books', mediaType: MediaType.book);
    await db.into(db.mediaItemsTable).insert(MediaItemsTableCompanion.insert(
      uuid: 'txt', sourceUuid: source.uuid, mediaType: 'book', subType: 'txt',
      title: '旅途', relativePath: 'trip.txt', fileModifiedAt: 1, createdAt: 1, updatedAt: 1));
    await container.read(readingProgressRepositoryProvider).saveProgress(
      mediaItemUuid: 'txt', pageIndex: 0, totalPages: 2, scrollFraction: 0, progressRatio: 0);
    await container.read(bookmarkRepositoryProvider).addBookmark(mediaItemUuid: 'txt',
      title: '重逢', excerpt: '远方的摘录', pageIndex: 1, locatorJson: '{"chapterIndex":1,"block":70,"offset":4}');
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: FluentApp(
      locale: const Locale('zh'), supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates, home: const MainShell())));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('command_palette_input')), '远方');
    await tester.pumpAndSettle();
    await tester.tap(find.text('远方的摘录'));
    await tester.pumpAndSettle();
    final pages = tester.widgetList<ReflowPageView>(find.byType(ReflowPageView));
    expect(pages, isNotEmpty);
    expect(pages.first.chapterIndex, 1);
    expect(pages.expand((p) => p.page.items).map((item) => item.blockIndex), contains(70));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Library, Sources, and Settings pages render cleanly with zero layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final storage = _FakeStorage();

    for (final page in [
      const MainShell(),
      MediaLibraryPage(mediaType: MediaType.comic, onGoToSources: () {}),
      MediaLibraryPage(mediaType: MediaType.book, onGoToSources: () {}),
      MediaLibraryPage(mediaType: MediaType.video, onGoToSources: () {}),
      const SourcesPage(),
      const SettingsPage(),
    ]) {
      await tester.pumpWidget(_wrapFluent(page, storage));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Verify MainShell left sidebar displays text labels by default and hides them when collapsed
    await tester.pumpWidget(_wrapFluent(const MainShell(), storage));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('图书'), findsWidgets);
    expect(find.text('漫画'), findsWidgets);
    expect(find.text('视频'), findsWidgets);
    expect(find.text('媒体源'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);

    // Click collapse button -> sidebar labels should hide (Home stat pills keep their own text, but sidebar-only items hide)
    await tester.tap(find.byKey(const Key('sidebar_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsNothing);
    expect(find.text('媒体源'), findsNothing);
    expect(find.text('设置'), findsNothing);

    // Click again -> sidebar labels should reappear
    await tester.tap(find.byKey(const Key('sidebar_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('媒体源'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);

    // Click floating search pill -> Ctrl+K Command Palette opens with Quick Actions
    await tester.tap(find.text('Ctrl K'));
    await tester.pumpAndSettle();
    expect(find.text('快捷操作'), findsOneWidget);
    expect(find.text('切换深色 / 浅色外观'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('快捷操作'), findsNothing);
  });

  testWidgets(
      'Multi-tab ReflowReaderPage supports adding tabs, edge auto-hide, floating progress pill, direct ribbon controls (no gear button), and two-column width resize',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final storage = _FakeStorage();
    final sampleTxt = utf8.encode(
      '第一章 地球往事\n${"在漫长的岁月里，人类首次向宇宙发出了信号。" * 12}\n\n'
      '第二章 科学边界\n${"在物理学的世界里，没有什么是不可能的。她站在红岸基地的天文台上望着深邃的夜空。" * 12}\n',
    );
    final now = DateTime.utc(2026, 11, 24);
    final bookEntry1 = MediaItemWithProgress(
      sourceRootPath: 'C:\\Books',
      item: MediaItem(
        uuid: 'book-1',
        sourceUuid: 'src-1',
        mediaType: MediaType.book,
        subType: MediaSubType.txt,
        title: '测试小说甲',
        relativePath: 'novel_a.txt',
        fileSize: sampleTxt.length,
        fileModifiedAt: now,
        unitCount: 2,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final bookEntry2 = MediaItemWithProgress(
      sourceRootPath: 'C:\\Books',
      item: MediaItem(
        uuid: 'book-2',
        sourceUuid: 'src-1',
        mediaType: MediaType.book,
        subType: MediaSubType.txt,
        title: '测试小说乙 第01卷',
        relativePath: 'novel_b_01.txt',
        fileSize: sampleTxt.length,
        fileModifiedAt: now,
        unitCount: 2,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final settingsRepo = _FakeSettingsRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageModeServiceProvider.overrideWithValue(storage),
          coverStorageProvider.overrideWithValue(storage),
          settingsRepositoryProvider.overrideWithValue(settingsRepo),
          mediaFileSourceProvider.overrideWithValue(_FakeFileSource(sampleTxt)),
          readingProgressRepositoryProvider
              .overrideWithValue(_FakeProgressRepo()),
          bookmarkRepositoryProvider.overrideWithValue(_FakeBookmarkRepo()),
          bookBookmarksProvider('book-1').overrideWith(
            (ref) => Stream.value([
              BookBookmark(
                uuid: 'bm-1',
                mediaItemUuid: 'book-1',
                title: '第二章 科学边界',
                excerpt: '在物理学的世界里，没有什么是不可能的。',
                pageIndex: 1,
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
          bookBookmarksProvider('book-2').overrideWith(
            (ref) => Stream.value(const []),
          ),
          libraryItemsProvider.overrideWith(
            (ref, type) => Stream.value([bookEntry1, bookEntry2]),
          ),
        ],
        child: FluentApp(
          locale: const Locale('zh'),
          supportedLocales: const [Locale('zh'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            // ignore: deprecated_member_use
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            // ignore: deprecated_member_use
            GlobalCupertinoLocalizations.delegate,
            FluentLocalizations.delegate,
          ],
          home: ReflowReaderPage(entry: bookEntry1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 1. Direct ribbon controls & ZERO settings gear button
    expect(find.text('MediaNook'), findsOneWidget);
    expect(find.text('测试小说甲'), findsOneWidget);
    expect(find.text('字体'), findsOneWidget);
    expect(find.text('字号'), findsOneWidget);
    expect(find.text('行距'), findsOneWidget);
    expect(find.text('字间距'), findsOneWidget);
    expect(find.text('段落间距'), findsOneWidget);
    expect(find.text('阅读宽度'), findsOneWidget);
    expect(find.text('编码'), findsOneWidget);
    expect(find.text('背景配色'), findsOneWidget);
    expect(find.byIcon(FluentIcons.settings), findsNothing);
    expect(find.byIcon(AppIcons.settings), findsNothing);

    // 2. Edge-hover auto-show & auto-hide for Left TOC, Right Inspector, and Bottom Progress Pill
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(720, 450));
    await tester.pumpAndSettle();

    // Initially off-screen when hovering center
    expect(tester.getTopLeft(find.text('目录')).dx, lessThan(0));

    // Move mouse to left edge -> Left TOC slides into view (dx >= 0)
    await mouse.moveTo(const Offset(8, 450));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('目录')).dx, greaterThanOrEqualTo(0));

    // Regression: briefly leave left edge, re-enter before hide fires, then leave
    // again -> left sidebar MUST still hide reliably (cancelled timer nulled).
    await mouse.moveTo(const Offset(500, 450));
    await tester.pump(const Duration(milliseconds: 50));
    await mouse.moveTo(const Offset(120, 450));
    await tester.pump(const Duration(milliseconds: 50));
    await mouse.moveTo(const Offset(600, 450));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('目录')).dx, lessThan(0));

    // Move mouse to right edge -> Right Inspector slides in, then leaves cleanly
    await mouse.moveTo(const Offset(1432, 450));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('我的书签')).dx, lessThan(1440));

    await mouse.moveTo(const Offset(800, 450));
    await tester.pump(const Duration(milliseconds: 50));
    await mouse.moveTo(const Offset(1320, 450));
    await tester.pump(const Duration(milliseconds: 50));
    await mouse.moveTo(const Offset(720, 450));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('我的书签')).dx, greaterThanOrEqualTo(1440));

    // Move mouse to bottom edge -> ModernFloatingProgressPill floats into viewport
    await mouse.moveTo(const Offset(720, 885));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final pillRect = tester.getRect(find.byType(ModernFloatingProgressPill));
    expect(pillRect.bottom, lessThanOrEqualTo(900));
    expect(pillRect.width, lessThan(600)); // Leaves open space on both sides!

    // Move back to center -> Bottom pill & sidebars hide automatically
    await mouse.moveTo(const Offset(720, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(ModernFloatingProgressPill)).top,
      greaterThan(900),
    );

    // 3. Two-Column mode Reading Width adjustment (`maxColumnWidth`) resizes columns
    await tester.tap(find.byIcon(AppIcons.twoColumn));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReflowReaderPage).last),
    );
    await container.read(appSettingsProvider.notifier).updateReflowSettings(
          const ReflowReaderSettings(
            mode: BookReflowMode.doublePage,
            maxColumnWidth: 560,
          ),
        );
    await tester.pumpAndSettle();
    final narrowColWidth =
        tester.getSize(find.byType(ReflowPageView).first).width;

    await container.read(appSettingsProvider.notifier).updateReflowSettings(
          const ReflowReaderSettings(
            mode: BookReflowMode.doublePage,
            maxColumnWidth: 1160,
          ),
        );
    await tester.pumpAndSettle();
    final wideColWidth =
        tester.getSize(find.byType(ReflowPageView).first).width;
    expect(wideColWidth, greaterThan(narrowColWidth + 120));

    // 4. Continuous Scroll mode auto-appends the next chapter seamlessly
    await container.read(appSettingsProvider.notifier).updateReflowSettings(
          const ReflowReaderSettings(
            mode: BookReflowMode.scroll,
            maxColumnWidth: 760,
          ),
        );
    await tester.pumpAndSettle();
    expect(find.textContaining('第二章 科学边界'), findsWidgets);

    // 5. Focus Mode top-edge hover exposes both Fullscreen and Exit Focus buttons
    await tester.tap(find.byIcon(AppIcons.pageFit));
    await tester.pumpAndSettle();
    await mouse.moveTo(const Offset(720, 8));
    await tester.pumpAndSettle();
    expect(find.text('全屏显示'), findsOneWidget);
    expect(find.text('退出专注 (Esc)'), findsOneWidget);
    await tester.tap(find.text('退出专注 (Esc)'));
    await tester.pumpAndSettle();

    // 6. Multi-tab `+` button adds a new book tab without closing the first book
    await tester.tap(find.byIcon(AppIcons.add).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试小说乙 第01卷'));
    await tester.pumpAndSettle();
    expect(find.text('测试小说甲'), findsOneWidget);
    expect(find.text('测试小说乙 第01卷'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Right-clicking poster cards and collection cards reliably opens context menu and metadata dialog',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final now = DateTime.utc(2026, 11, 25);
    final bookEntry = MediaItemWithProgress(
      item: MediaItem(
        uuid: 'book-rc-1',
        sourceUuid: 'src-1',
        mediaType: MediaType.book,
        subType: MediaSubType.txt,
        title: '测试长篇小说：序章',
        relativePath: 'sample_book.txt',
        fileSize: 4096,
        fileModifiedAt: now,
        summary: '测试简介内容。',
        createdAt: now,
        updatedAt: now,
      ),
      sourceRootPath: 'C:\\Books',
    );
    final colEntry = BookCollectionWithItems(
      collection: BookCollection(
        uuid: 'col-rc-1',
        title: '示例合集甲',
        createdAt: now,
        updatedAt: now,
      ),
      items: [bookEntry],
    );

    final storage = _FakeStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageModeServiceProvider.overrideWithValue(storage),
          coverStorageProvider.overrideWithValue(storage),
          settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepo()),
          mediaFileSourceProvider.overrideWithValue(
            _FakeFileSource(Uint8List.fromList(utf8.encode('正文'))),
          ),
          mediaLibraryEntriesProvider.overrideWith(
            (ref, type) => AsyncData([
              StandaloneBookEntry(bookEntry),
              CollectionBookEntry(colEntry),
            ]),
          ),
          collectionsByTypeProvider.overrideWith(
            (ref, type) => const <BookCollectionWithItems>[],
          ),
        ],
        child: FluentApp(
          locale: const Locale('zh'),
          supportedLocales: const [Locale('zh'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            // ignore: deprecated_member_use
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            // ignore: deprecated_member_use
            GlobalCupertinoLocalizations.delegate,
            FluentLocalizations.delegate,
          ],
          home: MediaLibraryPage(
            mediaType: MediaType.book,
            onGoToSources: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Right-click standalone book card -> menu opens with cover/metadata/explorer items
    await tester.tap(
      find.byType(MediaPosterCard).first,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('修改预览图片...'), findsOneWidget);
    expect(find.text('查看元数据详情'), findsOneWidget);
    expect(find.text('在文件夹中定位'), findsOneWidget);

    // Click "查看元数据详情" -> metadata dialog opens and renders summary
    await tester.tap(find.text('查看元数据详情'));
    await tester.pumpAndSettle();
    expect(find.text('元数据详情'), findsOneWidget);
    expect(find.text('测试简介内容。'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // 2. Right-click grouped Book Collection card -> collection context menu opens
    await tester.tap(
      find.byType(BookCollectionPosterCard).first,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('打开合集'), findsOneWidget);
    expect(find.text('修改预览图片...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeFileSource implements MediaFileSource {
  const _FakeFileSource(this._bytes);
  final Uint8List _bytes;

  @override
  Future<bool> exists(String sourceRoot, String relativePath) async => true;

  @override
  Future<List<MediaFsEntry>> listDirectory(
    String sourceRoot,
    String relativePath, {
    bool recursive = false,
  }) async =>
      const [];

  @override
  Future<RandomAccessByteSource> openRandomAccess(
    String sourceRoot,
    String relativePath,
  ) async =>
      throw UnimplementedError();

  @override
  Future<Uint8List> readAllBytes(
    String sourceRoot,
    String relativePath,
  ) async =>
      _bytes;

  @override
  Future<MediaFsStat> stat(String sourceRoot, String relativePath) async =>
      MediaFsStat(
        exists: true,
        isDirectory: false,
        size: _bytes.length,
        modifiedAt: DateTime.utc(2026, 11, 24),
      );

  @override
  String resolveNativePath(String sourceRoot, String relativePath) =>
      '$sourceRoot\\$relativePath';
}

class _FakeProgressRepo implements ReadingProgressRepository {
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

class _FakeBookmarkRepo implements BookmarkRepository {
  @override
  Future<List<BookmarkSearchHit>> searchBookmarks(String query) async =>
      const [];

  @override
  Future<BookBookmark> addBookmark({
    required String mediaItemUuid,
    String? chapterUuid,
    required String title,
    String excerpt = '',
    required int pageIndex,
    String? locatorJson,
  }) async {
    final now = DateTime.now().toUtc();
    return BookBookmark(
      uuid: 'new-bm',
      mediaItemUuid: mediaItemUuid,
      title: title,
      excerpt: excerpt,
      pageIndex: pageIndex,
      locatorJson: locatorJson,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<List<BookBookmark>> getBookmarks(String mediaItemUuid) async =>
      const [];

  @override
  Future<void> softDeleteBookmark(String bookmarkUuid) async {}

  @override
  Stream<List<BookBookmark>> watchBookmarks(String mediaItemUuid) =>
      Stream.value(const []);
}
