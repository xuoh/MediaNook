import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/online/online_discover_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_mini_player_bar.dart';
import 'package:media_nook/presentation/windows/pages/home/recent_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';

class _ControlledFakeOnlineService implements OnlineSourceService {
  int detailCalls = 0;
  _ControlledFakeOnlineService({required this.onSearch});

  final Future<List<OnlineSearchResult>> Function(
    OnlineRuleSource source,
    String query,
    int page,
  ) onSearch;

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) =>
      onSearch(source, query, page);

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
    detailCalls++;
    return OnlineWorkDetail(
      source: source,
      title: item.title,
      detailUrl: item.detailUrl,
      author: item.author,
      coverUrl: item.coverUrl,
      chapters: const [
        OnlineChapter(
          index: 0,
          title: '第 1 集',
          url: 'https://example.invalid/c1',
        ),
      ],
    );
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      const OnlineBookChapterContent(title: '第 1 章', paragraphs: ['示例正文']);

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      const OnlineComicChapterPages(title: '第 1 话', imageUrls: []);

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      const OnlineResolvedStream(streamUrl: 'https://example.invalid/stream.mp3');

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      LxMusicScriptInfo(name: source.name, sources: const {});

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      const OnlineResolvedStream(streamUrl: 'https://example.invalid/lx.flac');

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      null;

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

void main() {
  testWidgets('disabled sources do not backfill missing history covers', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final svc = _ControlledFakeOnlineService(
      onSearch: (_, _, _) async => const [],
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onlineSourceServiceProvider.overrideWithValue(svc),
      ],
    );
    addTearDown(container.dispose);
    final src = await container
        .read(onlineSourceRepositoryProvider)
        .upsertSource(
          OnlineRuleSource(
            uuid: 'src',
            name: 'Example',
            baseUrl: 'https://example.invalid',
            mediaType: MediaType.book,
            enabled: false,
          ),
        );
    await container
        .read(onlineReadingProgressRepositoryProvider)
        .saveProgress(
          sourceUuid: src.uuid,
          workKey: 'https://example.invalid/demo',
          mediaType: MediaType.book,
          workTitle: 'Sample history',
          chapterKey: 'first',
          chapterTitle: 'First',
          progressRatio: 0.25,
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FluentApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OnlineDiscoverPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(svc.detailCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  group('v3.4.0 P0: Schema v12 All-Media Online Favorites & History', () {
    test('persists favorites and enriched progress across all 4 media types (book, comic, video, audio)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, greaterThanOrEqualTo(12));

        final favRepo = DriftOnlineFavoriteRepository(db);
        final progRepo = DriftOnlineReadingProgressRepository(db);

        final types = [
          (MediaType.book, '示例在线图书', 'https://example.invalid/b1', '作者甲'),
          (MediaType.comic, '示例在线漫画', 'https://example.invalid/c1', '画师乙'),
          (MediaType.video, '示例在线剧集', 'https://example.invalid/v1', '导演丙'),
          (MediaType.audio, '示例在线有声书', 'https://example.invalid/a1', '播讲丁'),
        ];

        for (final entry in types) {
          final added = await favRepo.toggleFavorite(
            OnlineFavorite(
              sourceUuid: 'src-${entry.$1.value}',
              workKey: entry.$3,
              mediaType: entry.$1,
              title: entry.$2,
              author: entry.$4,
              coverUrl: '${entry.$3}/cover.jpg',
            ),
          );
          expect(added, isTrue);

          await progRepo.saveProgress(
            sourceUuid: 'src-${entry.$1.value}',
            workKey: entry.$3,
            mediaType: entry.$1,
            workTitle: entry.$2,
            coverUrl: '${entry.$3}/cover.jpg',
            author: entry.$4,
            chapterKey: '${entry.$3}/ch1',
            chapterTitle: '第 1 节',
            progressRatio: 0.4,
          );
        }

        // All 4 favorites returned together & individually filterable by MediaType.
        final allFavs = await favRepo.watchFavorites().first;
        expect(allFavs, hasLength(4));
        for (final entry in types) {
          final filtered =
              await favRepo.watchFavorites(mediaType: entry.$1).first;
          expect(filtered, hasLength(1));
          expect(filtered.single.title, entry.$2);
          expect(
            await favRepo.isFavorite(
              sourceUuid: 'src-${entry.$1.value}',
              workKey: entry.$3,
            ),
            isTrue,
          );
        }

        // Toggle off & re-favorite idempotently without unique constraint collision.
        final removed = await favRepo.toggleFavorite(
          const OnlineFavorite(
            sourceUuid: 'src-audio',
            workKey: 'https://example.invalid/a1',
            mediaType: MediaType.audio,
            title: '示例在线有声书',
          ),
        );
        expect(removed, isFalse);
        expect(await favRepo.watchFavorites().first, hasLength(3));

        final reAdded = await favRepo.toggleFavorite(
          const OnlineFavorite(
            sourceUuid: 'src-audio',
            workKey: 'https://example.invalid/a1',
            mediaType: MediaType.audio,
            title: '示例在线有声书',
          ),
        );
        expect(reAdded, isTrue);
        expect(await favRepo.watchFavorites().first, hasLength(4));

        // Saving updated progress with null coverUrl preserves stored coverUrl & author.
        await progRepo.saveProgress(
          sourceUuid: 'src-video',
          workKey: 'https://example.invalid/v1',
          mediaType: MediaType.video,
          workTitle: '示例在线剧集',
          chapterKey: 'https://example.invalid/v1/ch2',
          chapterTitle: '第 2 集',
          progressRatio: 0.7,
        );
        final updatedVideo = await progRepo.getProgress(
          sourceUuid: 'src-video',
          workKey: 'https://example.invalid/v1',
        );
        expect(updatedVideo, isNotNull);
        expect(updatedVideo!.coverUrl, 'https://example.invalid/v1/cover.jpg');
        expect(updatedVideo.author, '导演丙');
        expect(updatedVideo.chapterTitle, '第 2 集');

        final recentAll = await progRepo.watchRecent().first;
        expect(recentAll, hasLength(4));
        expect(recentAll.first.mediaType, MediaType.video);

        // Clear only audio history leaves the other 3 intact.
        await progRepo.clearAllProgress(mediaType: MediaType.audio);
        expect(await progRepo.watchRecent().first, hasLength(3));
        expect(
          await progRepo.watchRecent(mediaType: MediaType.audio).first,
          isEmpty,
        );
      },
    );
  });

  group('v3.4.0 P0: Streaming Multi-Source Search & Session Persistence', () {
    testWidgets(
      'streams fast source results immediately while slow source is pending, supports stop, and preserves state across remounts',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final sourceRepo = DriftOnlineSourceRepository(db);

        final fastSrc = OnlineRuleSource(
          uuid: 'src-fast',
          name: '极速漫画源',
          mediaType: MediaType.comic,
          baseUrl: 'https://fast.example.invalid',
          searchUrl: 'https://fast.example.invalid/s?q={{key}}',
          searchRule: const OnlineListRule(list: '.item', title: '.t', url: '.u'),
        );
        final slowSrc = OnlineRuleSource(
          uuid: 'src-slow',
          name: '慢速视频源',
          mediaType: MediaType.video,
          baseUrl: 'https://slow.example.invalid',
          searchUrl: 'https://slow.example.invalid/s?q={{key}}',
          searchRule: const OnlineListRule(list: '.item', title: '.t', url: '.u'),
        );
        await tester.runAsync(() async {
          await sourceRepo.upsertSource(fastSrc);
          await sourceRepo.upsertSource(slowSrc);
        });

        final slowCompleter = Completer<List<OnlineSearchResult>>();
        final fakeSvc = _ControlledFakeOnlineService(
          onSearch: (src, query, page) {
            if (src.uuid == 'src-fast') {
              return Future.value([
                OnlineSearchResult(
                  sourceUuid: src.uuid,
                  sourceName: src.name,
                  mediaType: MediaType.comic,
                  title: '极速命中漫画作品',
                  detailUrl: 'https://fast.example.invalid/comic/1',
                ),
              ]);
            }
            return slowCompleter.future;
          },
        );

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(fakeSvc),
          ],
        );
        addTearDown(container.dispose);

        Widget buildApp(Widget home) => UncontrolledProviderScope(
              container: container,
              child: FluentApp(
                locale: const Locale('zh'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: home,
              ),
            );

        await tester.pumpWidget(buildApp(const OnlineDiscoverPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        await tester.enterText(
          find.byKey(const Key('online_search_input')),
          '星辰',
        );
        await tester.tap(find.byKey(const Key('online_search_submit_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        // Fast source result MUST already be visible even while slow source is still running!
        expect(find.text('极速命中漫画作品'), findsOneWidget);
        expect(
          find.byKey(const Key('online_streaming_progress_bar')),
          findsOneWidget,
        );
        final midState = container.read(onlineDiscoverProvider);
        expect(midState.searching, isTrue);
        expect(midState.completedSourcesInFlight, 1);
        expect(midState.totalSourcesInFlight, 2);

        // Tap Stop button -> cancels waiting for slow source while keeping arrived results.
        await tester.tap(find.byKey(const Key('online_stop_search_btn')));
        await tester.pump();
        expect(container.read(onlineDiscoverProvider).searching, isFalse);
        expect(find.text('极速命中漫画作品'), findsOneWidget);

        // Complete slow source after cancel -> must NOT pollute state.
        slowCompleter.complete([
          OnlineSearchResult(
            sourceUuid: slowSrc.uuid,
            sourceName: slowSrc.name,
            mediaType: MediaType.video,
            title: '迟到视频结果',
            detailUrl: 'https://slow.example.invalid/v/1',
          ),
        ]);
        await tester.pump();
        expect(find.text('迟到视频结果'), findsNothing);

        // Unmount OnlineDiscoverPage (simulating tab switch) and mount again:
        // query & results MUST remain preserved!
        await tester.pumpWidget(buildApp(const SizedBox.shrink()));
        await tester.pump();
        await tester.pumpWidget(buildApp(const OnlineDiscoverPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.text('极速命中漫画作品'), findsOneWidget);
        final input =
            tester.widget<TextBox>(find.byKey(const Key('online_search_input')));
        expect(input.controller?.text, '星辰');

        final ctrl = container.read(onlineDiscoverProvider.notifier);
        ctrl.setSourceUuid(fastSrc.uuid);
        await tester.pump();
        await tester.tap(find.byKey(const Key('online_search_submit_btn')));
        await tester.pump();
        expect(find.text('极速命中漫画作品'), findsOneWidget);
        await tester.runAsync(() => sourceRepo.setEnabled(fastSrc.uuid, false));
        await tester.pumpAndSettle();
        expect(container.read(onlineDiscoverProvider).selectedSourceUuid, isNull);
        expect(find.text('极速命中漫画作品'), findsNothing);
        await tester.tap(find.byKey(const Key('online_search_submit_btn')));
        await tester.pump();
        expect(find.text('迟到视频结果'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('v3.4.0 P0: All-Media Favorites / History UI & Toast Mini-Player Offset',
      () {
    testWidgets(
      'OnlineDiscoverPage, OnlineDetailPage, and RecentPage manage Favorites & History across book/comic/video/audio',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final srcRepo = DriftOnlineSourceRepository(db);
        final favRepo = DriftOnlineFavoriteRepository(db);
        final progRepo = DriftOnlineReadingProgressRepository(db);

        final audioSrc = OnlineRuleSource(
          uuid: 'src-a',
          name: '示例音频源',
          mediaType: MediaType.audio,
          baseUrl: 'https://audio.example.invalid',
          searchUrl: 'https://audio.example.invalid/s?q={{key}}',
          searchRule: const OnlineListRule(list: '.i', title: '.t', url: '.u'),
        );
        final videoSrc = OnlineRuleSource(
          uuid: 'src-v',
          name: '示例视频源',
          mediaType: MediaType.video,
          baseUrl: 'https://video.example.invalid',
          searchUrl: 'https://video.example.invalid/s?q={{key}}',
          searchRule: const OnlineListRule(list: '.i', title: '.t', url: '.u'),
        );

        await tester.runAsync(() async {
          await srcRepo.upsertSource(audioSrc);
          await srcRepo.upsertSource(videoSrc);
          await favRepo.toggleFavorite(
            const OnlineFavorite(
              sourceUuid: 'src-a',
              workKey: 'https://audio.example.invalid/album/1',
              mediaType: MediaType.audio,
              title: '示例有声剧收藏',
              author: '播讲人甲',
            ),
          );
          await progRepo.saveProgress(
            sourceUuid: 'src-v',
            workKey: 'https://video.example.invalid/show/1',
            mediaType: MediaType.video,
            workTitle: '示例在线动画历史',
            chapterKey: 'https://video.example.invalid/show/1/ep3',
            chapterTitle: '第 03 集',
            progressRatio: 0.5,
          );
        });

        final fakeSvc = _ControlledFakeOnlineService(
          onSearch: (_, _, _) async => const [],
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(fakeSvc),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: OnlineDiscoverPage(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        // Landing view shows BOTH recent online video history and online audio favorite!
        expect(find.text('示例在线动画历史'), findsOneWidget);
        expect(find.text('示例有声剧收藏'), findsOneWidget);

        // Switch to Favorites tab -> shows audio favorite.
        await tester.tap(find.text('在线收藏 (1)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('online_favorites_grid')), findsOneWidget);
        expect(find.text('示例有声剧收藏'), findsOneWidget);

        // Filter Favorites to Video -> empty; back to Audio -> visible.
        await tester.tap(find.text('视频'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('示例有声剧收藏'), findsNothing);
        await tester.tap(find.text('音频'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('示例有声剧收藏'), findsOneWidget);

        // Switch to History tab with Video filter -> shows video history.
        await tester.tap(find.text('视频'));
        await tester.pump();
        await tester.tap(find.text('最近记录 (1)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('online_history_grid')), findsOneWidget);
        expect(find.text('示例在线动画历史'), findsOneWidget);

        // Test OnlineDetailPage Favorite toggle on a Video work.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: OnlineDetailPage(
                source: videoSrc,
                item: OnlineSearchResult(
                  sourceUuid: videoSrc.uuid,
                  sourceName: videoSrc.name,
                  mediaType: MediaType.video,
                  title: '示例在线动画历史',
                  detailUrl: 'https://video.example.invalid/show/1',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        final favBtn = find.byKey(const Key('online_detail_favorite_btn'));
        expect(favBtn, findsOneWidget);
        expect(find.text('收藏'), findsOneWidget);
        await tester.tap(favBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          find.descendant(of: favBtn, matching: find.text('已收藏')),
          findsOneWidget,
        );
        expect(
          await tester.runAsync(
            () => favRepo.isFavorite(
              sourceUuid: videoSrc.uuid,
              workKey: 'https://video.example.invalid/show/1',
            ),
          ),
          isTrue,
        );

        // Drain toast timer cleanly.
        await tester.pump(const Duration(seconds: 4));

        // Verify RecentPage also exposes Online History tab.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: RecentPage(
                onOpenItem: (_) {},
                onGoToHome: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.text('在线记录 (1)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('示例在线动画历史'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'ModernToast automatically elevates above AudioMiniPlayerBar when background audio is active',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Column(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (ctx) => Center(
                        child: ModernPillButton(
                          label: 'SHOW_TOAST_OFFSET',
                          onPressed: () => showModernToast(
                            ctx,
                            title: '加入播放队列',
                            message: '已加入播放队列',
                            severity: ModernToastSeverity.success,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const AudioMiniPlayerBar(),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Without active audio: Toast rests at bottom: 24 (bottom edge ≈ 776 on 800px height).
        await tester.tap(find.text('SHOW_TOAST_OFFSET'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));

        final cardFinder = find.byKey(const Key('modern_toast_card'));
        expect(cardFinder, findsOneWidget);
        final idleBottomGap = 800.0 - tester.getRect(cardFinder).bottom;
        expect(idleBottomGap, closeTo(24.0, 2.0));

        // 2. Activate audio track -> AudioMiniPlayerBar (78px) appears and Toast lifts to bottom: 92 (zero overlap!).
        await tester.runAsync(() async {
          await container.read(audioPlaybackProvider.notifier).playTrackList(
            const [
              AudioQueueTrack(
                mediaItemUuid: 'toast-offset-audio',
                sourceRootPath: '',
                relativePath: '',
                title: '示例避让测试音频',
                durationSec: 180,
              ),
            ],
          );
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        final liftedCardRect = tester.getRect(cardFinder);
        final miniBarRect = tester.getRect(find.byType(AudioMiniPlayerBar));
        final activeBottomGap = 800.0 - liftedCardRect.bottom;
        expect(activeBottomGap, closeTo(92.0, 2.0));
        expect(liftedCardRect.bottom, lessThanOrEqualTo(miniBarRect.top));

        // Drain toast auto-dismiss timer cleanly.
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
