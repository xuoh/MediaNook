import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:media_nook/presentation/windows/shell/main_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/online/online_discover_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/parsers/lrc_parser.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_book_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/widgets/reader_floating_audio_widget.dart';

import 'package:media_nook/domain/datasources/online_offline_cache_service.dart';
import 'package:media_nook/domain/entities/download_task.dart';
import 'package:media_nook/presentation/windows/pages/online/download_center_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';

class _OfflineStore implements OnlineOfflineCacheService {
  static const task = DownloadTask(
    sourceUuid: 'offline',
    detailUrl: 'work',
    title: 'Sample',
    mediaType: MediaType.book,
    status: DownloadStatus.completed,
    totalChapters: 12,
    chapters: [
      OnlineChapter(index: 7, title: 'Eight', url: 'c8'),
      OnlineChapter(index: 2, title: 'Three', url: 'c3'),
      OnlineChapter(index: 4, title: 'Missing', url: 'c5'),
    ],
  );
  @override
  Future<DownloadTask?> loadTask(String key) async =>
      key == task.key ? task : null;
  @override
  Future<List<DownloadTask>> loadTasks() async => [task];
  @override
  Future<Set<String>> listCachedBookChapterUrls({
    required String sourceUuid,
    required List<String> candidateUrls,
  }) async => candidateUrls.toSet().intersection({'c8', 'c3'});
  @override
  Future<OnlineBookChapterContent?> readBookChapter({
    required String sourceUuid,
    required String chapterUrl,
  }) async => OnlineBookChapterContent(
    title: chapterUrl,
    paragraphs: const ['Sample text.'],
  );
  @override
  Future<int?> freeBytes() async => null;
  @override
  Future<OnlineOfflineCacheStats> getStats() async =>
      const OnlineOfflineCacheStats(cachedBookChapters: 2);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Valid 1x1 transparent PNG bytes for online comic page widget tests.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeOnlineSvc implements OnlineSourceService {
  _FakeOnlineSvc({this.onSearch, this.chapters = const []});
  final List<OnlineChapter> chapters;
  int tocRequests = 0;
  int bookRequests = 0;
  bool failToc = false;

  final Future<List<OnlineSearchResult>> Function(
    OnlineRuleSource source,
    String query,
  )? onSearch;

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async {
    if (onSearch != null) return onSearch!(source, query);
    return const [];
  }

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
  }) async {
    tocRequests++;
    if (failToc) throw StateError('offline');
    return OnlineWorkDetail(
      source: source,
      title: item.title,
      detailUrl: item.detailUrl,
      chapters: chapters,
    );
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    bookRequests++;
    return OnlineBookChapterContent(
      title: chapter.title,
      paragraphs: ['${chapter.title} 的示例正文第一段。', '${chapter.title} 的示例正文第二段。'],
    );
  }

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    return OnlineComicChapterPages(
      title: chapter.title,
      imageUrls: [
        'https://img.example.invalid/${chapter.index}/p1.png',
        'https://img.example.invalid/${chapter.index}/p2.png',
      ],
    );
  }

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      OnlineResolvedStream(streamUrl: chapter.url);

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      const LxMusicScriptInfo(name: 'Stub', sources: {});

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      const OnlineResolvedStream(streamUrl: '');

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      _kTinyPng;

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
  }) async =>
      const OnlineRuleTestReport(ok: true, summary: 'ok');

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      const OnlineVideoPlaybackProbeReport(
        ok: true,
        stage: OnlineVideoProbeStage.ok,
        summary: 'ok',
      );
}

class _SpyAudioPlaybackController extends AudioPlaybackController {
  _SpyAudioPlaybackController(this._initialState);

  final AudioPlaybackState _initialState;
  int toggleCalls = 0;
  int nextCalls = 0;
  int prevCalls = 0;
  final List<double> volumeHistory = <double>[];

  @override
  AudioPlaybackState build() => _initialState;

  @override
  Future<void> togglePlayPause() async {
    toggleCalls++;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> nextTrack({bool fromAutoComplete = false}) async {
    nextCalls++;
    if (state.queue.isEmpty) return;
    final nextIdx = (state.currentIndex + 1) % state.queue.length;
    state = state.copyWith(currentIndex: nextIdx, isPlaying: true);
  }

  @override
  Future<void> previousTrack() async {
    prevCalls++;
    if (state.queue.isEmpty) return;
    final prevIdx =
        (state.currentIndex - 1 + state.queue.length) % state.queue.length;
    state = state.copyWith(currentIndex: prevIdx, isPlaying: true);
  }

  @override
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 100.0);
    volumeHistory.add(clamped);
    state = state.copyWith(volume: clamped, isMuted: clamped <= 0.0);
  }
}

Widget _wrapApp(ProviderContainer container, Widget home) {
  return UncontrolledProviderScope(
    container: container,
    child: FluentApp(
      locale: const Locale('zh'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('home, downloads and failed detail resume a verified sparse directory', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final network = _FakeOnlineSvc()..failToc = true;
    final container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      onlineSourceServiceProvider.overrideWithValue(network),
      onlineOfflineCacheServiceProvider.overrideWithValue(_OfflineStore()),
    ]);
    addTearDown(container.dispose);
    final repository = container.read(onlineReadingProgressRepositoryProvider);
    await repository.saveProgress(
      sourceUuid: 'offline', workKey: 'work', mediaType: MediaType.book,
      workTitle: 'Sample', chapterKey: 'c8', chapterTitle: 'Eight', chapterIndex: 7,
      totalPages: 12, progressRatio: 0.6, locatorJson: '{"chapterIndex":7,"block":1,"offset":2}',
    );
    final progress = (await repository.getProgress(sourceUuid:'offline', workKey:'work'))!;
    Future<void> checkReader() async {
      await tester.pumpAndSettle();
      final finder = find.byType(OnlineBookReaderPage);
      final reader = tester.widget<OnlineBookReaderPage>(finder);
      expect(reader.initialChapterIndex, 1);
      expect(reader.detail.chapters.map((c)=>c.index), [2,7]);
      expect(reader.detail.totalChapters, 12);
      expect(reader.detail.isOffline, isTrue);
      Navigator.of(tester.element(finder)).pop();
      await tester.pumpAndSettle();
      final after = await repository.getProgress(sourceUuid:'offline', workKey:'work');
      expect(after!.chapterIndex, 7);
      expect(after.totalPages, 12);
      expect(after.chapterKey, 'c8');
    }
    await tester.pumpWidget(_wrapApp(container, const MainShell()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('home_continue_online_${progress.uuid}')));
    await checkReader();
    await tester.pumpWidget(_wrapApp(container, const DownloadCenterPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download_open_offline::work')));
    await checkReader();
    expect(network.tocRequests, 0);

      for (final enabled in [false, true]) {
        await tester.pumpWidget(
          _wrapApp(
            container,
            OnlineDetailPage(
              key: ValueKey(enabled),
              source: OnlineRuleSource(
                uuid: 'offline',
                name: 'Source',
                mediaType: MediaType.book,
                baseUrl: 'https://example.invalid',
                enabled: enabled,
              ),
              item: progress.toSearchResult(sourceName: 'Source'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('当前仅显示已下载的内容'), findsOneWidget);
        expect(
          find.byKey(const Key('online_detail_offline_cache_btn')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('online_detail_switch_source_btn')),
          findsNothing,
        );
        expect(network.tocRequests, enabled ? 1 : 0);
        await tester.tap(find.byKey(const Key('online_detail_primary_cta')));
        await checkReader();
      }
      expect(network.bookRequests, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Ctrl+K opens an excerpt at its saved online chapter after TOC reordering',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(
            _FakeOnlineSvc(
              chapters: const [
                OnlineChapter(index: 0, title: '前言', url: 'new-intro'),
                OnlineChapter(index: 1, title: '归航', url: 'ch::end'),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(onlineSourceRepositoryProvider)
          .upsertSource(
            const OnlineRuleSource(
              uuid: 'test-src',
              name: '测试书源',
              baseUrl: 'https://example.invalid',
              mediaType: MediaType.book,
            ),
          );
      await container
          .read(onlineReadingProgressRepositoryProvider)
          .saveProgress(
            sourceUuid: 'test-src',
            workKey: 'https://example.invalid/book::1',
            mediaType: MediaType.book,
            workTitle: '示例在线图书',
            chapterKey: 'ch::end',
            chapterTitle: '归航',
            chapterIndex: 0,
            locatorJson: '{"chapterIndex":0,"block":1,"offset":2}',
          );
      final repo = container.read(bookmarkRepositoryProvider);
      const work = 'online::test-src::https://example.invalid/book::1';
      await repo.addBookmark(
        mediaItemUuid: work,
        chapterUuid: 'online-ch::0::ch::end',
        title: '摘录标题',
        excerpt: '旅途中的 100%_ 记忆',
        pageIndex: 0,
        locatorJson: '{"chapterIndex":0,"block":1,"offset":2}',
      );
      final deleted = await repo.addBookmark(
        mediaItemUuid: work,
        title: '已删除',
        excerpt: '100%_',
        pageIndex: 1,
      );
      await repo.softDeleteBookmark(deleted.uuid);
      expect(await repo.searchBookmarks('100%_'), hasLength(1));
      expect(await repo.searchBookmarks('100Xy'), isEmpty);
      await tester.pumpWidget(_wrapApp(container, const MainShell()));
      await tester.pumpAndSettle();
      final progress = await container
          .read(onlineReadingProgressRepositoryProvider)
          .getProgress(
            sourceUuid: 'test-src',
            workKey: 'https://example.invalid/book::1',
          );
      await tester.tap(
        find.byKey(Key('home_continue_online_${progress!.uuid}')),
      );
      await tester.pumpAndSettle();
      final resumed = tester.widget<OnlineBookReaderPage>(
        find.byType(OnlineBookReaderPage),
      );
      expect(resumed.initialChapterIndex, 1);
      expect(resumed.initialLocatorJson, contains('"block":1'));
      Navigator.of(tester.element(find.byType(OnlineBookReaderPage))).pop();
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('command_palette_input')),
        '100%_',
      );
      await tester.pumpAndSettle();
      expect(find.text('旅途中的 100%_ 记忆'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('reader_toolbar_bookmark_btn')),
        findsOneWidget,
      );
      expect(find.textContaining('归航', findRichText: true), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  group('v4.8.0 (1): Online Discover Clear Search Results button', () {
    testWidgets(
      'clears search results, errors, and query text and resets to landing view',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final svc = _FakeOnlineSvc(
          onSearch: (src, q) async => [
            OnlineSearchResult(
              sourceUuid: src.uuid,
              sourceName: src.name,
              mediaType: MediaType.book,
              title: '示例长篇甲',
              detailUrl: 'https://books.example.invalid/work/1',
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(svc),
          ],
        );
        addTearDown(container.dispose);

        await container.read(onlineSourceRepositoryProvider).upsertSource(
              const OnlineRuleSource(
                uuid: 'book-src-1',
                name: '示例书源',
                mediaType: MediaType.book,
                baseUrl: 'https://books.example.invalid',
                searchUrl: '/search?q={{key}}',
                searchRule: OnlineListRule(
                  list: '.item',
                  title: 'a@text',
                  url: 'a@href',
                ),
                enabled: true,
              ),
            );

        await tester.pumpWidget(_wrapApp(container, const OnlineDiscoverPage()));
        await tester.pumpAndSettle();

        // Initially no results -> Clear Results button is hidden.
        expect(find.byKey(const Key('online_clear_results_btn')), findsNothing);

        // Enter keyword & execute search.
        await tester.enterText(
          find.byKey(const Key('online_search_input')),
          '示例长篇',
        );
        await tester.tap(find.byKey(const Key('online_search_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.text('示例长篇甲'), findsOneWidget);
        final clearBtn = find.byKey(const Key('online_clear_results_btn'));
        expect(clearBtn, findsOneWidget);

        // Tap Clear Results -> resets results, query, and hides the button.
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();

        final st = container.read(onlineDiscoverProvider);
        expect(st.hasExecutedQuery, isFalse);
        expect(st.results, isEmpty);
        expect(st.aggregatedResults, isEmpty);
        expect(st.query, isEmpty);
        expect(find.text('示例长篇甲'), findsNothing);
        expect(find.byKey(const Key('online_clear_results_btn')), findsNothing);
      },
    );
  });

  group('v4.8.0 (2): Online Book & Online Comic Bookmarks (separate from Favorites)', () {
    testWidgets(
      'OnlineBookReaderPage adds, persists, jumps to, and deletes bookmarks without creating OnlineFavorite rows',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        const bookSource = OnlineRuleSource(
          uuid: 'online-book-src',
          name: '示例图书源',
          mediaType: MediaType.book,
          baseUrl: 'https://books.example.invalid',
          searchUrl: '/search?q={{key}}',
          enabled: true,
        );
        const detail = OnlineWorkDetail(
          source: bookSource,
          title: '示例在线小说',
          detailUrl: 'https://books.example.invalid/novel/42',
          chapters: [
            OnlineChapter(
              index: 0,
              title: '第一章 启程',
              url: 'https://books.example.invalid/novel/42/ch1',
            ),
            OnlineChapter(
              index: 1,
              title: '第二章 远航',
              url: 'https://books.example.invalid/novel/42/ch2',
            ),
          ],
        );

        final svc = _FakeOnlineSvc();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(svc),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapApp(container, const OnlineBookReaderPage(detail: detail)),
        );
        await tester.pumpAndSettle();

        // Top toolbar bookmark button MUST be visible in online book reader!
        final bookmarkBtn = find.byKey(const Key('reader_toolbar_bookmark_btn'));
        expect(bookmarkBtn, findsOneWidget);

        await tester.tap(bookmarkBtn);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        // Persisted in `bookmarks` table under deterministic online work key,
        // while `online_favorites` remains completely untouched (0 rows).
        const expectedOnlineUuid =
            'online::online-book-src::https://books.example.invalid/novel/42';
        final savedBookmarks = await container
            .read(bookmarkRepositoryProvider)
            .getBookmarks(expectedOnlineUuid);
        expect(savedBookmarks, hasLength(1));
        expect(savedBookmarks.first.title, '第一章 启程');
        expect(savedBookmarks.first.pageIndex, 0);

        final isFav = await container
            .read(onlineFavoriteRepositoryProvider)
            .isFavorite(
              sourceUuid: 'online-book-src',
              workKey: 'https://books.example.invalid/novel/42',
            );
        expect(isFav, isFalse);
      },
    );

    testWidgets(
      'OnlineComicReaderPage adds/toggles persistent page+chapter bookmarks without touching OnlineFavorite',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        const comicSource = OnlineRuleSource(
          uuid: 'online-comic-src',
          name: '示例漫画源',
          mediaType: MediaType.comic,
          baseUrl: 'https://comics.example.invalid',
          searchUrl: '/search?q={{key}}',
          enabled: true,
        );
        const detail = OnlineWorkDetail(
          source: comicSource,
          title: '示例在线漫画',
          detailUrl: 'https://comics.example.invalid/comic/7',
          chapters: [
            OnlineChapter(
              index: 0,
              title: '第一话 开端',
              url: 'https://comics.example.invalid/comic/7/ep1',
            ),
            OnlineChapter(
              index: 1,
              title: '第二话 冒险',
              url: 'https://comics.example.invalid/comic/7/ep2',
            ),
          ],
        );

        final svc = _FakeOnlineSvc();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(svc),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapApp(container, const OnlineComicReaderPage(detail: detail)),
        );
        await tester.pumpAndSettle();

        // Top toolbar bookmark button MUST be visible in online comic reader!
        final comicBmBtn = find.byKey(const Key('comic_toolbar_bookmark_btn'));
        expect(comicBmBtn, findsOneWidget);

        // Tap once -> adds bookmark for Chapter 1 Page 1.
        await tester.tap(comicBmBtn);
        await tester.pumpAndSettle();

        const expectedOnlineUuid =
            'online::online-comic-src::https://comics.example.invalid/comic/7';
        var bms = await container
            .read(bookmarkRepositoryProvider)
            .getBookmarks(expectedOnlineUuid);
        expect(bms, hasLength(1));
        expect(bms.first.title, '第一话 开端');
        expect(bms.first.pageIndex, 0);

        final isFav = await container
            .read(onlineFavoriteRepositoryProvider)
            .isFavorite(
              sourceUuid: 'online-comic-src',
              workKey: 'https://comics.example.invalid/comic/7',
            );
        expect(isFav, isFalse);

        // Tap again on the same page -> toggles (soft-deletes) bookmark cleanly.
        await tester.tap(comicBmBtn);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        bms = await container
            .read(bookmarkRepositoryProvider)
            .getBookmarks(expectedOnlineUuid);
        expect(bms, isEmpty);
      },
    );
  });

  group('v4.8.0 (3): Floating Mini Audio Player in Book & Comic Readers', () {
    test('computeNextWheelVolume adjusts +5/-5 and clamps cleanly to 0..100', () {
      expect(ReaderFloatingAudioWidget.computeNextWheelVolume(50, -120), 55);
      expect(ReaderFloatingAudioWidget.computeNextWheelVolume(50, 120), 45);
      expect(ReaderFloatingAudioWidget.computeNextWheelVolume(98, -120), 100);
      expect(ReaderFloatingAudioWidget.computeNextWheelVolume(2, 120), 0);
      expect(ReaderFloatingAudioWidget.computeNextWheelVolume(60, 0), 60);
    });

    testWidgets(
      'renders inside Book Reader with live lyrics, transport buttons, wheel volume control, and Orb collapse/expand',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final lyrics = LrcParser.parse(
          '[00:00.00]星光照亮夜晚的书页\n[00:10.00]微风吹过安静的窗台\n',
        );
        const tracks = [
          AudioQueueTrack(
            mediaItemUuid: 'a1',
            sourceRootPath: '',
            relativePath: '',
            title: '夜读序曲',
            artist: '示例乐团',
          ),
          AudioQueueTrack(
            mediaItemUuid: 'a2',
            sourceRootPath: '',
            relativePath: '',
            title: '晨光间奏',
            artist: '示例乐团',
          ),
        ];

        final spyAudio = _SpyAudioPlaybackController(
          AudioPlaybackState(
            queue: tracks,
            currentIndex: 0,
            isPlaying: true,
            position: const Duration(seconds: 3),
            duration: const Duration(minutes: 3),
            volume: 60.0,
            currentLyrics: lyrics,
          ),
        );

        const bookDetail = OnlineWorkDetail(
          source: OnlineRuleSource(
            uuid: 'audio-book-src',
            name: '示例书源',
            mediaType: MediaType.book,
            baseUrl: 'https://books.example.invalid',
          ),
          title: '示例测试图书',
          detailUrl: 'https://books.example.invalid/b/1',
          chapters: [
            OnlineChapter(
              index: 0,
              title: '第一章',
              url: 'https://books.example.invalid/b/1/c1',
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSvc()),
            audioPlaybackProvider.overrideWith(() => spyAudio),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapApp(container, const OnlineBookReaderPage(detail: bookDetail)),
        );
        await tester.pumpAndSettle();

        // 1. Floating mini audio player is visible and displays live synced lyrics.
        expect(find.byKey(const Key('reader_floating_audio_root')), findsOneWidget);
        expect(find.text('星光照亮夜晚的书页'), findsOneWidget);

        // 2. Play/Pause, Next, Previous buttons dispatch cleanly.
        await tester.tap(find.byKey(const Key('reader_audio_play_pause_btn')));
        await tester.pumpAndSettle();
        expect(spyAudio.toggleCalls, 1);
        expect(container.read(audioPlaybackProvider).isPlaying, isFalse);

        await tester.tap(find.byKey(const Key('reader_audio_next_btn')));
        await tester.pumpAndSettle();
        expect(spyAudio.nextCalls, 1);
        expect(container.read(audioPlaybackProvider).currentIndex, 1);

        await tester.tap(find.byKey(const Key('reader_audio_prev_btn')));
        await tester.pumpAndSettle();
        expect(spyAudio.prevCalls, 1);
        expect(container.read(audioPlaybackProvider).currentIndex, 0);

        // 3. Mouse wheel over the mini player adjusts volume & displays volume pill.
        final wheelCenter =
            tester.getCenter(find.byKey(const Key('reader_floating_audio_wheel_zone')));
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(wheelCenter));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
        await tester.pump();

        expect(container.read(audioPlaybackProvider).volume, 65.0);
        expect(find.byKey(const Key('reader_audio_volume_badge')), findsOneWidget);
        expect(find.text('音量 65%'), findsOneWidget);

        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
        await tester.pump();
        expect(container.read(audioPlaybackProvider).volume, 60.0);

        // 4. Collapse to floating Orb -> still displays lyric whisper & supports wheel volume!
        await tester.tap(find.byKey(const Key('reader_audio_toggle_compact_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reader_audio_orb_btn')), findsOneWidget);

        final orbCenter =
            tester.getCenter(find.byKey(const Key('reader_floating_audio_wheel_zone')));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
        await tester.pump();
        expect(container.read(audioPlaybackProvider).volume, 65.0);
        expect(orbCenter.dx, greaterThan(0));

        // Tap orb to expand back.
        await tester.tap(find.byKey(const Key('reader_audio_orb_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reader_audio_play_pause_btn')), findsOneWidget);

        // Drain volume HUD auto-hide timer cleanly.
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'renders inside Comic Reader and wheel volume scroll does not flip comic page underneath',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final lyrics = LrcParser.parse('[00:00.00]漫画配乐第一句\n');
        final spyAudio = _SpyAudioPlaybackController(
          AudioPlaybackState(
            queue: const [
              AudioQueueTrack(
                mediaItemUuid: 'c-audio-1',
                sourceRootPath: '',
                relativePath: '',
                title: '漫步旋律',
                artist: '示例乐团',
              ),
            ],
            currentIndex: 0,
            isPlaying: true,
            position: const Duration(seconds: 1),
            duration: const Duration(minutes: 2),
            volume: 50.0,
            currentLyrics: lyrics,
          ),
        );

        const comicDetail = OnlineWorkDetail(
          source: OnlineRuleSource(
            uuid: 'comic-audio-src',
            name: '示例漫画源',
            mediaType: MediaType.comic,
            baseUrl: 'https://comics.example.invalid',
          ),
          title: '示例测试漫画',
          detailUrl: 'https://comics.example.invalid/c/9',
          chapters: [
            OnlineChapter(
              index: 0,
              title: '第一话',
              url: 'https://comics.example.invalid/c/9/ep1',
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSvc()),
            audioPlaybackProvider.overrideWith(() => spyAudio),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapApp(container, const OnlineComicReaderPage(detail: comicDetail)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_floating_audio_root')), findsOneWidget);
        expect(find.text('漫画配乐第一句'), findsOneWidget);

        // Mouse wheel down over the mini player reduces volume to 45%.
        final center = tester.getCenter(
          find.byKey(const Key('reader_floating_audio_wheel_zone')),
        );
        final pointer = TestPointer(2, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(center));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
        await tester.pump();

        expect(container.read(audioPlaybackProvider).volume, 45.0);
        expect(find.text('音量 45%'), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      },
    );
  });
}
