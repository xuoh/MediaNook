import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/audio_player/system_media_coordinator.dart';
import 'package:media_nook/application/online/online_chapter_cache.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/windows_system_media_control_service.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/online_rule_evaluator.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/datasources/system_media_control_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/pages/online/online_book_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_cover_image.dart';
import 'package:media_nook/presentation/windows/shell/main_shell.dart';
import 'package:media_nook/presentation/windows/widgets/desktop_shortcuts_scope.dart';

// 1x1 valid transparent PNG bytes for comic image tests.
final Uint8List _kTinyPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ),
);

class _FakeStorageModeService implements StorageModeService {
  @override
  String get currentDataDirectoryPath => r'C:\FakeData';
  @override
  String get defaultDataDirectoryPath => r'C:\FakeData';
  @override
  String get databaseFilePath => r'C:\FakeData\db\medianook.sqlite';
  @override
  String get coverCacheDirectoryPath => r'C:\FakeData\cache\covers';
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
}

class _FakeCoverStorage implements CoverStorageService {
  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => null;
  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {}
  @override
  Future<bool> hasCover(String cacheKey) async => false;
  @override
  Future<void> deleteCover(String cacheKey) async {}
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
}

class _FakeSystemMediaControlService implements SystemMediaControlService {
  final StreamController<SystemMediaCommand> _ctrl =
      StreamController<SystemMediaCommand>.broadcast();
  final List<SystemMediaPlaybackState> pushedStates = [];
  int clearCount = 0;

  void emit(SystemMediaCommand cmd) => _ctrl.add(cmd);

  @override
  Stream<SystemMediaCommand> get onCommand => _ctrl.stream;

  @override
  Future<void> updatePlaybackState(SystemMediaPlaybackState state) async {
    pushedStates.add(state);
  }

  @override
  Future<void> clearPlaybackState() async {
    clearCount++;
  }

  @override
  Future<void> dispose() async {
    await _ctrl.close();
  }
}

class _CountingOnlineSourceService implements OnlineSourceService {
  final Map<String, int> bookCalls = {};
  final Map<String, int> comicCalls = {};
  final Map<String, int> imageCalls = {};
  final Set<String> failOnceUrls = {};
  final Map<String, Completer<OnlineBookChapterContent>> pendingBookCompleters =
      {};

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async =>
      const [];

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) async =>
      const [];

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    bookCalls[chapter.url] = (bookCalls[chapter.url] ?? 0) + 1;
    if (failOnceUrls.remove(chapter.url)) {
      throw StateError('Simulated transient network error');
    }
    final gate = pendingBookCompleters[chapter.url];
    if (gate != null) {
      return gate.future;
    }
    return OnlineBookChapterContent(
      title: chapter.title,
      paragraphs: ['Paragraph for ${chapter.title}'],
    );
  }

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    comicCalls[chapter.url] = (comicCalls[chapter.url] ?? 0) + 1;
    return OnlineComicChapterPages(
      title: chapter.title,
      imageUrls: [
        '${chapter.url}/p1.png',
        '${chapter.url}/p2.png',
        '${chapter.url}/p3.png',
        '${chapter.url}/p4.png',
      ],
      headers: const {'Referer': 'https://example.invalid/'},
    );
  }

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    imageCalls[url] = (imageCalls[url] ?? 0) + 1;
    return _kTinyPng;
  }

  @override
  Future<String?> fetchText({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      null;

  @override
  Future<List<OnlineRuleSource>> fetchSourcesFromUrl({
    required String url,
    String? httpProxy,
  }) async =>
      const [];

  @override
  Future<OnlineRuleTestReport> testSource({
    required OnlineRuleSource source,
    required String keyword,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) =>
      throw UnimplementedError();
}

OnlineRuleSource _sampleSource({
  String uuid = 'src-1',
  MediaType type = MediaType.book,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return OnlineRuleSource(
    uuid: uuid,
    name: '示例规则源',
    mediaType: type,
    baseUrl: 'https://example.invalid',
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrapFluentApp({
  required Widget home,
  required ProviderContainer container,
  GlobalKey<NavigatorState>? navigatorKey,
  bool Function()? onRootBack,
  bool Function()? onRootForward,
  Locale locale = const Locale('zh'),
}) {
  final navKey = navigatorKey ?? GlobalKey<NavigatorState>();
  return UncontrolledProviderScope(
    container: container,
    child: FluentApp(
      navigatorKey: navKey,
      locale: locale,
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
      builder: (context, child) => DesktopShortcutsScope(
        navigatorKey: navKey,
        onRootBack: onRootBack,
        onRootForward: onRootForward,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
}

Future<void> _seedBookItem(
  AppDatabase db, {
  required String sourceUuid,
  required String itemUuid,
  required String title,
}) async {
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  await db.into(db.mediaItemsTable).insert(
        MediaItemsTableCompanion.insert(
          uuid: itemUuid,
          sourceUuid: sourceUuid,
          mediaType: MediaType.book.value,
          subType: MediaSubType.epub.value,
          title: title,
          relativePath: '$title.epub',
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
}

void main() {
  group('v3.6.0 P2: Schema v13, Collection Order & Settings Persistence', () {
    test(
      'persists sidebarCollectionsExpanded and custom collection sortOrder with append-at-end semantics',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        expect(db.schemaVersion, greaterThanOrEqualTo(13));

        final settingsRepo = DriftSettingsRepository(db);
        const collapsed = AppSettings(sidebarCollectionsExpanded: false);
        await settingsRepo.saveSettings(collapsed);
        final loaded = await settingsRepo.loadSettings();
        expect(loaded.sidebarCollectionsExpanded, isFalse);

        final srcRepo = DriftMediaSourceRepository(db);
        final src = await srcRepo.addSource(
          name: '示例书库',
          rootPath: r'C:\ExampleBooks',
          mediaType: MediaType.book,
        );
        await _seedBookItem(
          db,
          sourceUuid: src.uuid,
          itemUuid: 'item-1',
          title: '示例作品甲',
        );
        await _seedBookItem(
          db,
          sourceUuid: src.uuid,
          itemUuid: 'item-2',
          title: '示例作品乙',
        );
        await _seedBookItem(
          db,
          sourceUuid: src.uuid,
          itemUuid: 'item-3',
          title: '示例作品丙',
        );
        await _seedBookItem(
          db,
          sourceUuid: src.uuid,
          itemUuid: 'item-4',
          title: '示例作品丁',
        );

        final colRepo = DriftBookCollectionRepository(db);
        final colA = await colRepo.createCollection(
          title: 'SeriesA',
          mediaItemUuids: ['item-1'],
        );
        final colB = await colRepo.createCollection(
          title: 'SeriesB',
          mediaItemUuids: ['item-2'],
        );
        final colC = await colRepo.createCollection(
          title: 'SeriesC',
          mediaItemUuids: ['item-3'],
        );

        final beforeReorder = await colRepo.watchCollections().first;
        expect(
          beforeReorder.map((c) => c.collection.title).toList(),
          ['SeriesA', 'SeriesB', 'SeriesC'],
        );

        await colRepo.reorderCollections([colC.uuid, colA.uuid, colB.uuid]);
        final afterReorder = await colRepo.watchCollections().first;
        expect(
          afterReorder.map((c) => c.collection.title).toList(),
          ['SeriesC', 'SeriesA', 'SeriesB'],
        );
        expect(
          afterReorder.map((c) => c.collection.sortOrder).toList(),
          [1, 2, 3],
        );

        // Creating a new collection after custom reorder appends cleanly at end.
        await colRepo.createCollection(
          title: 'Series0',
          mediaItemUuids: ['item-4'],
        );
        final afterAppend = await colRepo.watchCollections().first;
        expect(
          afterAppend.map((c) => c.collection.title).toList(),
          ['SeriesC', 'SeriesA', 'SeriesB', 'Series0'],
        );
        expect(afterAppend.last.collection.sortOrder, 4);
      },
    );
  });

  group('v3.6.0 P2: OnlineChapterPrefetchCache & Reader Silent Prefetch', () {
    test(
      'deduplicates in-flight fetches, isolates prefetch errors, enforces LRU, and warms comic opening images',
      () async {
        final svc = _CountingOnlineSourceService();
        final cache = OnlineChapterPrefetchCache(
          service: svc,
          maxBookChapters: 2,
          maxComicChapters: 2,
          maxComicImages: 4,
        );
        final bookSrc = _sampleSource(uuid: 'book-src', type: MediaType.book);
        const ch1 = OnlineChapter(index: 0, title: 'Ch1', url: 'https://e/b1');
        const ch2 = OnlineChapter(index: 1, title: 'Ch2', url: 'https://e/b2');
        const ch3 = OnlineChapter(index: 2, title: 'Ch3', url: 'https://e/b3');

        // 1. In-flight deduplication: concurrent prefetch + explicit fetch share 1 request.
        final gate = Completer<OnlineBookChapterContent>();
        svc.pendingBookCompleters[ch2.url] = gate;
        final fPrefetch = cache.prefetchBookChapter(source: bookSrc, chapter: ch2);
        final fExplicit =
            cache.getOrFetchBookChapter(source: bookSrc, chapter: ch2);
        expect(svc.bookCalls[ch2.url], 1);
        gate.complete(
          const OnlineBookChapterContent(title: 'Ch2', paragraphs: ['Ready']),
        );
        final res = await Future.wait([fPrefetch, fExplicit]);
        expect(res[1]?.title, 'Ch2');
        expect(svc.bookCalls[ch2.url], 1);

        // 2. Error isolation: failed prefetch swallows error & doesn't poison cache.
        svc.failOnceUrls.add(ch1.url);
        final failed = await cache.prefetchBookChapter(
          source: bookSrc,
          chapter: ch1,
        );
        expect(failed, isNull);
        expect(
          cache.peekBookChapter(sourceUuid: bookSrc.uuid, chapterUrl: ch1.url),
          isNull,
        );
        final recovered = await cache.getOrFetchBookChapter(
          source: bookSrc,
          chapter: ch1,
        );
        expect(recovered.title, 'Ch1');

        // 3. Bounded LRU eviction (maxBookChapters == 2): adding ch3 evicts oldest (ch2).
        await cache.getOrFetchBookChapter(source: bookSrc, chapter: ch3);
        expect(cache.cachedBookChapterCount, 2);
        expect(
          cache.peekBookChapter(sourceUuid: bookSrc.uuid, chapterUrl: ch2.url),
          isNull,
        );
        expect(
          cache.peekBookChapter(sourceUuid: bookSrc.uuid, chapterUrl: ch3.url),
          isNotNull,
        );

        // 4. Comic prefetch warms chapter page list + first 2 opening images.
        final comicSrc =
            _sampleSource(uuid: 'comic-src', type: MediaType.comic);
        const c1 = OnlineChapter(index: 0, title: 'Ep1', url: 'https://e/c1');
        final pages = await cache.prefetchComicChapter(
          source: comicSrc,
          chapter: c1,
          warmOpeningImages: 2,
        );
        expect(pages, isNotNull);
        // Allow microtasks for queued background image fetches to settle.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(cache.peekComicImage('https://e/c1/p1.png'), isNotNull);
        expect(cache.peekComicImage('https://e/c1/p2.png'), isNotNull);
        expect(cache.peekComicImage('https://e/c1/p3.png'), isNull);

        // 5. Source invalidation clears chapters for that source only.
        cache.invalidateSource(bookSrc.uuid);
        expect(cache.cachedBookChapterCount, 0);
        expect(cache.cachedComicChapterCount, 1);
      },
    );

    testWidgets(
      'OnlineBookReaderPage & OnlineComicReaderPage silently preload next chapter for instant switching',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final svc = _CountingOnlineSourceService();
        final fakeSmtc = _FakeSystemMediaControlService();
        addTearDown(fakeSmtc.dispose);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            coverStorageProvider.overrideWithValue(_FakeCoverStorage()),
            onlineSourceServiceProvider.overrideWithValue(svc),
            systemMediaControlServiceProvider.overrideWithValue(fakeSmtc),
          ],
        );
        addTearDown(container.dispose);

        final bookSrc = _sampleSource(uuid: 'b-src', type: MediaType.book);
        final bookDetail = OnlineWorkDetail(
          source: bookSrc,
          title: '示例在线连载',
          detailUrl: 'https://e/work-1',
          chapters: const [
            OnlineChapter(index: 0, title: '第 1 章', url: 'https://e/w1/c1'),
            OnlineChapter(index: 1, title: '第 2 章', url: 'https://e/w1/c2'),
            OnlineChapter(index: 2, title: '第 3 章', url: 'https://e/w1/c3'),
          ],
        );

        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            home: OnlineBookReaderPage(detail: bookDetail),
          ),
        );
        await tester.pumpAndSettle();

        // Chapter 1 loaded AND Chapter 2 silently prefetched!
        expect(
          find.textContaining('Paragraph for 第 1 章', findRichText: true),
          findsOneWidget,
        );
        expect(svc.bookCalls['https://e/w1/c1'], 1);
        expect(svc.bookCalls['https://e/w1/c2'], 1);
        expect(
          find.byKey(const Key('online_book_next_preloaded_badge')),
          findsOneWidget,
        );

        // Switching to Chapter 2 uses the cache (zero duplicate fetch) and prefetches Chapter 3!
        await tester.tap(find.byTooltip('下一章'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Paragraph for 第 2 章', findRichText: true),
          findsOneWidget,
        );
        expect(svc.bookCalls['https://e/w1/c2'], 1);
        expect(svc.bookCalls['https://e/w1/c3'], 1);

        // OnlineComicReaderPage silently preloads next chapter & opening images.
        final comicSrc = _sampleSource(uuid: 'c-src', type: MediaType.comic);
        final comicDetail = OnlineWorkDetail(
          source: comicSrc,
          title: '示例在线漫画',
          detailUrl: 'https://e/comic-1',
          chapters: const [
            OnlineChapter(index: 0, title: '第 1 话', url: 'https://e/cm1/1'),
            OnlineChapter(index: 1, title: '第 2 话', url: 'https://e/cm1/2'),
          ],
        );
        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            home: OnlineComicReaderPage(detail: comicDetail),
          ),
        );
        await tester.pumpAndSettle();

        expect(svc.comicCalls['https://e/cm1/1'], 1);
        expect(svc.comicCalls['https://e/cm1/2'], 1);
        // Opening 3 images of chapter 2 were warmed up in the background.
        expect(svc.imageCalls['https://e/cm1/2/p1.png'], 1);
        expect(svc.imageCalls['https://e/cm1/2/p2.png'], 1);
        expect(svc.imageCalls['https://e/cm1/2/p3.png'], 1);
      },
    );
  });

  group('v3.6.0 P2: SystemMediaCoordinator, Hardware Keys & Back/Forward Nav', () {
    test(
      'parses commands, deduplicates OS+Flutter events, syncs SMTC, and prioritizes foreground video',
      () async {
        expect(
          WindowsSystemMediaControlService.parseCommand('playPause'),
          SystemMediaCommand.playPause,
        );
        expect(
          WindowsSystemMediaControlService.parseCommand('navigateBack'),
          SystemMediaCommand.navigateBack,
        );
        expect(
          WindowsSystemMediaControlService.parseCommand('unknownCmd'),
          isNull,
        );

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeSmtc = _FakeSystemMediaControlService();
        addTearDown(fakeSmtc.dispose);
        var now = DateTime.utc(2026, 1, 1, 12, 0, 0);

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            coverStorageProvider.overrideWithValue(_FakeCoverStorage()),
            systemMediaControlServiceProvider.overrideWithValue(fakeSmtc),
          ],
        );
        addTearDown(container.dispose);

        final coordinator = SystemMediaCoordinator(
          service: fakeSmtc,
          readAudioController: () =>
              container.read(audioPlaybackProvider.notifier),
          readAudioState: () => container.read(audioPlaybackProvider),
          clock: () => now,
        );
        addTearDown(coordinator.dispose);

        // Start audio playback -> SMTC receives track metadata.
        await container.read(audioPlaybackProvider.notifier).playTrackList([
          const AudioQueueTrack(
            mediaItemUuid: 'a1',
            sourceRootPath: r'C:\Audio',
            relativePath: 'track1.mp3',
            title: '示例曲目一',
            artist: '示例歌手',
            albumTitle: '示例专辑',
          ),
          const AudioQueueTrack(
            mediaItemUuid: 'a2',
            sourceRootPath: r'C:\Audio',
            relativePath: 'track2.mp3',
            title: '示例曲目二',
            artist: '示例歌手',
            albumTitle: '示例专辑',
          ),
        ]);
        coordinator.syncAudioState(container.read(audioPlaybackProvider));
        expect(fakeSmtc.pushedStates.last.title, '示例曲目一');
        expect(fakeSmtc.pushedStates.last.isPlaying, isTrue);
        expect(fakeSmtc.pushedStates.last.canNext, isTrue);

        // Duplicate suppression within 160ms: second playPause is ignored.
        expect(
          await coordinator.dispatchCommand(SystemMediaCommand.playPause),
          isTrue,
        );
        expect(container.read(audioPlaybackProvider).isPlaying, isFalse);

        now = now.add(const Duration(milliseconds: 50));
        expect(
          await coordinator.dispatchCommand(SystemMediaCommand.playPause),
          isFalse,
        );
        expect(container.read(audioPlaybackProvider).isPlaying, isFalse);

        // After dedup window elapses, command executes again.
        now = now.add(const Duration(milliseconds: 200));
        expect(
          await coordinator.dispatchCommand(SystemMediaCommand.next),
          isTrue,
        );
        expect(container.read(audioPlaybackProvider).currentIndex, 1);

        // Foreground video delegate overrides audio commands & restores SMTC on unregister.
        var videoToggled = 0;
        final videoDelegate = ForegroundMediaDelegate(
          onPlay: () async {},
          onPause: () async {},
          onTogglePlayPause: () async => videoToggled++,
        );
        coordinator.registerForegroundMedia(videoDelegate);
        now = now.add(const Duration(milliseconds: 300));
        await coordinator.dispatchCommand(SystemMediaCommand.playPause);
        expect(videoToggled, 1);

        coordinator.unregisterForegroundMedia(videoDelegate);
        expect(fakeSmtc.pushedStates.last.title, '示例曲目二');
      },
    );

    testWidgets(
      'Alt+Left / Alt+Right navigate shell tab history, Mouse Back pops sub-route, and MediaPlayPause toggles audio',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeSmtc = _FakeSystemMediaControlService();
        addTearDown(fakeSmtc.dispose);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            storageModeServiceProvider
                .overrideWithValue(_FakeStorageModeService()),
            coverStorageProvider.overrideWithValue(_FakeCoverStorage()),
            systemMediaControlServiceProvider.overrideWithValue(fakeSmtc),
          ],
        );
        addTearDown(container.dispose);

        final navKey = GlobalKey<NavigatorState>();
        final shellKey = GlobalKey<MainShellState>();

        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            navigatorKey: navKey,
            onRootBack: () =>
                shellKey.currentState?.navigateBackInHistory() ?? false,
            onRootForward: () =>
                shellKey.currentState?.navigateForwardInHistory() ?? false,
            home: MainShell(key: shellKey),
          ),
        );
        await tester.pumpAndSettle();

        // Start on Home -> switch to Settings via sidebar nav.
        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();
        expect(find.text('外观与语言'), findsWidgets);

        // Alt + ArrowLeft -> navigates back to Home via shell tab history!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect(find.text('外观与语言'), findsNothing);

        // Alt + ArrowRight -> returns to Settings!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect(find.text('外观与语言'), findsWidgets);

        // Push a modal sub-page and dismiss it via Mouse Back side button (kBackMouseButton).
        navKey.currentState!.push(
          FluentPageRoute<void>(
            builder: (_) => const Center(child: Text('SubPageSentinel')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('SubPageSentinel'), findsOneWidget);

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 180)),
        );
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await gesture.down(const Offset(400, 300));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('SubPageSentinel'), findsNothing);

        // Hardware MediaPlayPause key toggles active background audio playback.
        await tester.runAsync(
          () => container.read(audioPlaybackProvider.notifier).playTrackList([
            const AudioQueueTrack(
              mediaItemUuid: 'bg-1',
              sourceRootPath: r'C:\Audio',
              relativePath: 'song.mp3',
              title: '示例背景音轨',
            ),
          ]),
        );
        await tester.pumpAndSettle();
        expect(container.read(audioPlaybackProvider).isPlaying, isTrue);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.mediaPlayPause);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.mediaPlayPause);
        await tester.pumpAndSettle();
        expect(container.read(audioPlaybackProvider).isPlaying, isFalse);
      },
    );
  });

  group('v3.6.0 P2: Collapsible & Drag-Reorderable Sidebar Collections', () {
    testWidgets(
      'collapses/expands sidebar collections with persistence and reorders collections via drag handle',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeSmtc = _FakeSystemMediaControlService();
        addTearDown(fakeSmtc.dispose);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            storageModeServiceProvider
                .overrideWithValue(_FakeStorageModeService()),
            coverStorageProvider.overrideWithValue(_FakeCoverStorage()),
            systemMediaControlServiceProvider.overrideWithValue(fakeSmtc),
          ],
        );
        addTearDown(container.dispose);

        final colRepo = DriftBookCollectionRepository(db);
        late final String colAUuid;
        late final String colBUuid;
        late final String colCUuid;
        await tester.runAsync(() async {
          final srcRepo = DriftMediaSourceRepository(db);
          final src = await srcRepo.addSource(
            name: '示例书库',
            rootPath: r'C:\ExampleBooks',
            mediaType: MediaType.book,
          );
          await _seedBookItem(
            db,
            sourceUuid: src.uuid,
            itemUuid: 'b1',
            title: '示例书一',
          );
          await _seedBookItem(
            db,
            sourceUuid: src.uuid,
            itemUuid: 'b2',
            title: '示例书二',
          );
          await _seedBookItem(
            db,
            sourceUuid: src.uuid,
            itemUuid: 'b3',
            title: '示例书三',
          );

          final colA = await colRepo.createCollection(
            title: '示例合集A',
            mediaItemUuids: ['b1'],
          );
          final colB = await colRepo.createCollection(
            title: '示例合集B',
            mediaItemUuids: ['b2'],
          );
          final colC = await colRepo.createCollection(
            title: '示例合集C',
            mediaItemUuids: ['b3'],
          );
          colAUuid = colA.uuid;
          colBUuid = colB.uuid;
          colCUuid = colC.uuid;
        });

        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            home: const MainShell(),
          ),
        );
        await tester.pumpAndSettle();

        // All 3 collections visible under the collapsible header.
        expect(find.byKey(const Key('sidebar_collections_header')), findsOneWidget);
        expect(find.text('示例合集A'), findsOneWidget);
        expect(find.text('示例合集B'), findsOneWidget);
        expect(find.text('示例合集C'), findsOneWidget);

        // Collapse collections section and verify persistence in AppSettings.
        await tester.tap(find.byKey(const Key('sidebar_collections_header')));
        await tester.pumpAndSettle();
        expect(find.text('示例合集A'), findsNothing);
        final savedAfterCollapse = await tester.runAsync(
          () => DriftSettingsRepository(db).loadSettings(),
        );
        expect(savedAfterCollapse!.sidebarCollectionsExpanded, isFalse);

        // Expand back.
        await tester.tap(find.byKey(const Key('sidebar_collections_header')));
        await tester.pumpAndSettle();
        expect(find.text('示例合集A'), findsOneWidget);

        // Drag collection C's handle upward smoothly past collection A.
        final dragC = find.byKey(Key('sidebar_collection_drag_$colCUuid'));
        final tileA = find.byKey(ValueKey('sidebar_collection_tile_$colAUuid'));
        final startPos = tester.getCenter(dragC);
        final targetY = tester.getTopLeft(tileA).dy - 24;

        final drag = await tester.startGesture(startPos);
        await tester.pump(const Duration(milliseconds: 50));
        for (var step = 1; step <= 6; step++) {
          final y = startPos.dy + (targetY - startPos.dy) * (step / 6);
          await drag.moveTo(Offset(startPos.dx, y));
          await tester.pump(const Duration(milliseconds: 60));
        }
        await drag.up();
        await tester.pumpAndSettle();

        // Verify sidebar collection titles preserve inherited Fluent font family
        // (never reset to Roboto by m.Material).
        final colTextElem = tester.element(find.text('示例合集A'));
        final inheritedStyle = DefaultTextStyle.of(colTextElem).style;
        expect(inheritedStyle.fontFamily, isNot('Roboto'));

        // Verify persisted order in SQLite moved colC ahead of colA & colB.
        final persisted = await tester.runAsync(
          () => colRepo.watchCollections().first,
        );
        expect(
          persisted!.map((c) => c.collection.uuid).toList(),
          [colCUuid, colAUuid, colBUuid],
        );
      },
    );
  });

  group('v3.6.1: Online Cover Robustness, Header Refetch & Legacy Backfill', () {
    test(
      'resolveUrl preserves Legado inline options and fetchImageBytes handles inline headers, 403/HTML Referer fallback',
      () async {
        expect(
          OnlineRuleEvaluator.resolveUrl(
            'https://host.test/list/1',
            '/img/cover.jpg,{"headers":{"Referer":"https://ref.test/"}}',
          ),
          'https://host.test/img/cover.jpg,{"headers":{"Referer":"https://ref.test/"}}',
        );

        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);
        {
          final server =
              await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          addTearDown(() => server.close(force: true));
          server.listen((req) {
            final ref = req.headers.value('referer') ?? '';
            if (req.uri.path == '/reject-cross-ref.png') {
              if (ref.contains('wrong-origin')) {
                req.response.statusCode = 403;
                req.response.close();
                return;
              }
              req.response.headers.contentType = ContentType('image', 'png');
              req.response.add(_kTinyPng);
              req.response.close();
              return;
            }
            if (req.uri.path == '/inline-ref.png') {
              if (ref == 'https://inline-ok.test/') {
                req.response.headers.contentType = ContentType('image', 'png');
                req.response.add(_kTinyPng);
              } else {
                req.response.statusCode = 403;
              }
              req.response.close();
              return;
            }
            if (req.uri.path == '/html-anti-hotlink.png') {
              if (ref.contains('wrong-origin')) {
                req.response.headers.contentType = ContentType.html;
                req.response
                    .write('<!DOCTYPE html><html><body>403</body></html>');
              } else {
                req.response.headers.contentType = ContentType('image', 'png');
                req.response.add(_kTinyPng);
              }
              req.response.close();
              return;
            }
            req.response.statusCode = 404;
            req.response.close();
          });

          final base = 'http://127.0.0.1:${server.port}';
          final client = HttpOnlineSourceClient(followSystemProxy: false);

          // 1. 403 on cross-origin Referer -> retries without Referer and succeeds.
          final b1 = await client.fetchImageBytes(
            url: '$base/reject-cross-ref.png',
            headers: const {'Referer': 'https://wrong-origin.invalid/'},
          );
          expect(b1, isNotNull);
          expect(b1!.length, _kTinyPng.length);

          // 2. Legado inline headers option is stripped & forwarded properly.
          final b2 = await client.fetchImageBytes(
            url:
                '$base/inline-ref.png,{"headers":{"Referer":"https://inline-ok.test/"}}',
          );
          expect(b2, isNotNull);
          expect(b2!.length, _kTinyPng.length);

          // 3. HTTP 200 HTML anti-hotlink error page is rejected and retried without Referer.
          final b3 = await client.fetchImageBytes(
            url: '$base/html-anti-hotlink.png',
            headers: const {'Referer': 'https://wrong-origin.invalid/'},
          );
          expect(b3, isNotNull);
          expect(b3!.length, _kTinyPng.length);
        }
      },
    );

    test(
      'DriftOnlineReadingProgressRepository.backfillMetadata fills missing cover without altering lastReadAt',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = DriftOnlineReadingProgressRepository(db);

        await repo.saveProgress(
          sourceUuid: 'src-comic',
          workKey: 'https://example.invalid/c1',
          mediaType: MediaType.comic,
          workTitle: '示例漫画',
          chapterTitle: '第1话',
        );
        final before = await repo.getProgress(
          sourceUuid: 'src-comic',
          workKey: 'https://example.invalid/c1',
        );
        expect(before, isNotNull);
        expect(before!.coverUrl, isNull);

        await Future<void>.delayed(const Duration(milliseconds: 15));
        await repo.backfillMetadata(
          sourceUuid: 'src-comic',
          workKey: 'https://example.invalid/c1',
          coverUrl: 'https://example.invalid/c1/cover.jpg',
          author: '示例画师',
        );
        final after = await repo.getProgress(
          sourceUuid: 'src-comic',
          workKey: 'https://example.invalid/c1',
        );
        expect(after!.coverUrl, 'https://example.invalid/c1/cover.jpg');
        expect(after.author, '示例画师');
        expect(after.lastReadAt, before.lastReadAt);
      },
    );

    testWidgets(
      'OnlineCoverImage automatically refetches when source headers arrive after initial render',
      (tester) async {
        OnlineCoverMemoryCache.clear();
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeSmtc = _FakeSystemMediaControlService();
        addTearDown(fakeSmtc.dispose);

        final headerAwareSvc = _HeaderGatedImageService(
          requiredReferer: 'https://comic-host.invalid/',
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            coverStorageProvider.overrideWithValue(_FakeCoverStorage()),
            onlineSourceServiceProvider.overrideWithValue(headerAwareSvc),
            systemMediaControlServiceProvider.overrideWithValue(fakeSmtc),
          ],
        );
        addTearDown(container.dispose);

        // Initial render before source stream resolves (empty headers -> fails).
        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            home: const SizedBox(
              width: 120,
              height: 160,
              child: OnlineCoverImage(
                url: 'https://comic-host.invalid/cover.png',
                headers: {},
                mediaType: MediaType.comic,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Image), findsNothing);
        expect(headerAwareSvc.attempts, 1);

        // Rebuild once source stream resolves with real Referer -> auto-refetches & renders!
        await tester.pumpWidget(
          _wrapFluentApp(
            container: container,
            home: const SizedBox(
              width: 120,
              height: 160,
              child: OnlineCoverImage(
                url: 'https://comic-host.invalid/cover.png',
                headers: {'Referer': 'https://comic-host.invalid/'},
                mediaType: MediaType.comic,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(headerAwareSvc.attempts, 2);
        expect(find.byType(Image), findsOneWidget);
      },
    );
  });
}

class _HeaderGatedImageService extends _CountingOnlineSourceService {
  _HeaderGatedImageService({required this.requiredReferer});
  final String requiredReferer;
  int attempts = 0;

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    attempts++;
    if (headers['Referer'] == requiredReferer) {
      return _kTinyPng;
    }
    return null;
  }
}
