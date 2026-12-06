import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_discover_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';

class _StubMultiSourceService implements OnlineSourceService {
  _StubMultiSourceService({
    required this.searchBySource,
    required this.detailByKey,
  });

  final Map<String, List<OnlineSearchResult>> searchBySource;
  final Map<String, OnlineWorkDetail> detailByKey;
  final List<String> detailCalls = [];

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async {
    return searchBySource[source.uuid] ?? const [];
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
    final key = '${source.uuid}::${item.detailUrl}';
    detailCalls.add(key);
    final found = detailByKey[key];
    if (found == null) {
      throw StateError('No stub detail for $key');
    }
    return found;
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      OnlineBookChapterContent(title: chapter.title, paragraphs: const ['Demo']);

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      OnlineComicChapterPages(title: chapter.title, imageUrls: const []);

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
    String keyword = 'test',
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

OnlineRuleSource _makeSource(
  String uuid,
  String name,
  MediaType mediaType,
) {
  return OnlineRuleSource(
    uuid: uuid,
    name: name,
    mediaType: mediaType,
    baseUrl: 'https://$uuid.example.invalid',
    searchUrl: '/search?q={{key}}',
    searchRule: const OnlineListRule(list: '.item', title: 'a', url: 'a@href'),
  );
}

void main() {
  group('v4.5.0: OnlineWorkAggregator Smart Cross-Source Grouping', () {
    test('merges noisy title variants, prefers richest primary, preserves seasons/types/authors', () {
      final bookSrcA = _makeSource('book-a', '书源甲', MediaType.book);
      final bookSrcB = _makeSource('book-b', '书源乙', MediaType.book);
      final bookSrcC = _makeSource('book-c', '书源丙', MediaType.book);
      final videoSrcA = _makeSource('vid-a', '影视源甲', MediaType.video);
      final videoSrcB = _makeSource('vid-b', '影视源乙', MediaType.video);

      final raw = <OnlineResultPair>[
        // Same book across 3 sources (one omits author/cover, one has bracket noise).
        (
          source: bookSrcA,
          item: const OnlineSearchResult(
            sourceUuid: 'book-a',
            sourceName: '书源甲',
            mediaType: MediaType.book,
            title: '《示例长篇》',
            detailUrl: 'https://book-a.example.invalid/b/1',
            latestChapter: '第100章',
          ),
        ),
        (
          source: bookSrcB,
          item: const OnlineSearchResult(
            sourceUuid: 'book-b',
            sourceName: '书源乙',
            mediaType: MediaType.book,
            title: '示例长篇 [完结]',
            detailUrl: 'https://book-b.example.invalid/b/9',
            author: '作者：墨羽',
            coverUrl: 'https://book-b.example.invalid/c/9.jpg',
            summary: '完整简介内容',
            latestChapter: '第120章',
          ),
        ),
        (
          source: bookSrcC,
          item: const OnlineSearchResult(
            sourceUuid: 'book-c',
            sourceName: '书源丙',
            mediaType: MediaType.book,
            title: '示例长篇 (精校)',
            detailUrl: 'https://book-c.example.invalid/b/55',
            author: '墨羽',
          ),
        ),
        // Same title book by a DIFFERENT author -> MUST NOT merge.
        (
          source: bookSrcC,
          item: const OnlineSearchResult(
            sourceUuid: 'book-c',
            sourceName: '书源丙',
            mediaType: MediaType.book,
            title: '示例长篇',
            detailUrl: 'https://book-c.example.invalid/b/99',
            author: '另一位作者',
          ),
        ),
        // Same title as VIDEO across 2 video sources with different actors -> MUST merge
        // together as 1 video card, separate from the book!
        (
          source: videoSrcA,
          item: const OnlineSearchResult(
            sourceUuid: 'vid-a',
            sourceName: '影视源甲',
            mediaType: MediaType.video,
            title: '示例长篇 [HD]',
            detailUrl: 'https://vid-a.example.invalid/v/1',
            author: '演员甲,演员乙',
          ),
        ),
        (
          source: videoSrcB,
          item: const OnlineSearchResult(
            sourceUuid: 'vid-b',
            sourceName: '影视源乙',
            mediaType: MediaType.video,
            title: '示例长篇 (1080P)',
            detailUrl: 'https://vid-b.example.invalid/v/2',
            author: '导演丙',
            coverUrl: 'https://vid-b.example.invalid/p/2.jpg',
          ),
        ),
        // Distinct season -> MUST remain separate!
        (
          source: videoSrcA,
          item: const OnlineSearchResult(
            sourceUuid: 'vid-a',
            sourceName: '影视源甲',
            mediaType: MediaType.video,
            title: '示例长篇 第2季',
            detailUrl: 'https://vid-a.example.invalid/v/s2',
          ),
        ),
      ];

      final grouped = OnlineWorkAggregator.aggregate(raw, query: '示例长篇');

      // Expect 4 logical works:
      // 1) Book 示例长篇 (墨羽) — 3 sources merged, primary is book-b (has cover + summary)
      // 2) Book 示例长篇 (另一位作者) — 1 source
      // 3) Video 示例长篇 — 2 sources merged, primary is vid-b (has cover)
      // 4) Video 示例长篇 第2季 — 1 source
      expect(grouped.length, 4);

      final mainBook = grouped.firstWhere(
        (w) => w.mediaType == MediaType.book && w.sourceCount == 3,
      );
      expect(mainBook.primary.source.uuid, 'book-b');
      expect(mainBook.displayCoverUrl, 'https://book-b.example.invalid/c/9.jpg');
      expect(mainBook.distinctSourceNames, ['书源乙', '书源甲', '书源丙']);

      final otherAuthorBook = grouped.firstWhere(
        (w) => w.mediaType == MediaType.book && w.sourceCount == 1,
      );
      expect(otherAuthorBook.bestAuthor, '另一位作者');

      final mainVideo = grouped.firstWhere(
        (w) => w.mediaType == MediaType.video && w.sourceCount == 2,
      );
      expect(mainVideo.primary.source.uuid, 'vid-b');

      final season2 = grouped.firstWhere(
        (w) => w.mediaType == MediaType.video && w.sourceCount == 1,
      );
      expect(season2.displayTitle, '示例长篇 第2季');
    });
  });

  group('v4.5.0: Aggregated Search Card & In-Detail Source Switching UI', () {
    testWidgets('search collapses 3 sources into 1 work card and lets user switch source inside OnlineDetailPage', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      final src1 = await repo.upsertSource(
        _makeSource('', '书源Alpha', MediaType.book),
      );
      final src2 = await repo.upsertSource(
        _makeSource('', '书源Beta', MediaType.book),
      );
      final src3 = await repo.upsertSource(
        _makeSource('', '书源Gamma', MediaType.book),
      );

      final item1 = OnlineSearchResult(
        sourceUuid: src1.uuid,
        sourceName: src1.name,
        mediaType: MediaType.book,
        title: '星海漫游',
        detailUrl: 'https://a.example.invalid/w/1',
        latestChapter: '第10章',
      );
      final item2 = OnlineSearchResult(
        sourceUuid: src2.uuid,
        sourceName: src2.name,
        mediaType: MediaType.book,
        title: '星海漫游 [精校]',
        detailUrl: 'https://b.example.invalid/w/2',
        author: '林岚',
        coverUrl: 'https://b.example.invalid/cover.jpg',
        summary: '一部科幻冒险长篇',
        latestChapter: '第20章',
      );
      final item3 = OnlineSearchResult(
        sourceUuid: src3.uuid,
        sourceName: src3.name,
        mediaType: MediaType.book,
        title: '《星海漫游》',
        detailUrl: 'https://c.example.invalid/w/3',
        author: '林岚',
        latestChapter: '第35章',
      );

      final stubSvc = _StubMultiSourceService(
        searchBySource: {
          src1.uuid: [item1],
          src2.uuid: [item2],
          src3.uuid: [item3],
        },
        detailByKey: {
          '${src1.uuid}::${item1.detailUrl}': OnlineWorkDetail(
            source: src1,
            title: '星海漫游',
            detailUrl: item1.detailUrl,
            chapters: const [
              OnlineChapter(index: 0, title: 'Alpha 第1章', url: 'https://a.example.invalid/c1'),
            ],
          ),
          '${src2.uuid}::${item2.detailUrl}': OnlineWorkDetail(
            source: src2,
            title: '星海漫游',
            detailUrl: item2.detailUrl,
            author: '林岚',
            chapters: const [
              OnlineChapter(index: 0, title: 'Beta 第1章', url: 'https://b.example.invalid/c1'),
              OnlineChapter(index: 1, title: 'Beta 第2章', url: 'https://b.example.invalid/c2'),
            ],
          ),
          '${src3.uuid}::${item3.detailUrl}': OnlineWorkDetail(
            source: src3,
            title: '星海漫游',
            detailUrl: item3.detailUrl,
            author: '林岚',
            chapters: const [
              OnlineChapter(index: 0, title: 'Gamma 第1章', url: 'https://c.example.invalid/c1'),
              OnlineChapter(index: 1, title: 'Gamma 第2章', url: 'https://c.example.invalid/c2'),
              OnlineChapter(index: 2, title: 'Gamma 第3章', url: 'https://c.example.invalid/c3'),
            ],
          ),
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(stubSvc),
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
            home: ScaffoldPage(
              content: OnlineDiscoverPage(initialMediaType: MediaType.book),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Execute search across all 3 enabled book sources.
      await tester.enterText(find.byKey(const Key('online_search_input')), '星海漫游');
      await tester.tap(find.byKey(const Key('online_search_submit_btn')));
      await tester.pumpAndSettle();

      // Raw results = 3, but aggregated UI displays ONE unified work card with "3 个源".
      final discoverState = container.read(onlineDiscoverProvider);
      expect(discoverState.results.length, 3);
      expect(discoverState.aggregatedResults.length, 1);
      expect(find.text('3 个源'), findsOneWidget);
      expect(find.text('第 1 页 · 1 部作品（聚合 3 条来源）'), findsOneWidget);

      // Tap the unified card -> opens OnlineDetailPage on primary source (src2, richest).
      await tester.tap(find.text('星海漫游 [精校]'));
      await tester.pumpAndSettle();

      expect(find.byType(OnlineDetailPage), findsOneWidget);
      expect(find.text('Beta 第1章'), findsOneWidget);
      expect(find.byKey(const Key('online_detail_source_strip')), findsOneWidget);
      expect(find.text('换源 (3)'), findsOneWidget);

      // 1-click switch to src3 via inline source chip strip!
      final gammaChip = find.descendant(
        of: find.byKey(const Key('online_detail_source_strip')),
        matching: find.text('书源Gamma'),
      );
      expect(gammaChip, findsOneWidget);
      await tester.tap(gammaChip);
      await tester.pumpAndSettle();

      expect(find.text('Gamma 第1章'), findsOneWidget);
      expect(find.text('Gamma 第3章'), findsOneWidget);
      expect(find.text('Beta 第1章'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('OnlineDetailPage opened with single source auto-searches other enabled sources via Switch Source modal', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      final src1 = await repo.upsertSource(
        _makeSource('', '影视源一', MediaType.video),
      );
      final src2 = await repo.upsertSource(
        _makeSource('', '影视源二', MediaType.video),
      );

      final item1 = OnlineSearchResult(
        sourceUuid: src1.uuid,
        sourceName: src1.name,
        mediaType: MediaType.video,
        title: '云端纪元',
        detailUrl: 'https://v1.example.invalid/v/1',
      );
      final item2 = OnlineSearchResult(
        sourceUuid: src2.uuid,
        sourceName: src2.name,
        mediaType: MediaType.video,
        title: '云端纪元 (1080P)',
        detailUrl: 'https://v2.example.invalid/v/2',
        latestChapter: '全12集',
      );

      final stubSvc = _StubMultiSourceService(
        searchBySource: {
          src2.uuid: [item2],
        },
        detailByKey: {
          '${src1.uuid}::${item1.detailUrl}': OnlineWorkDetail(
            source: src1,
            title: '云端纪元',
            detailUrl: item1.detailUrl,
            chapters: const [
              OnlineChapter(index: 0, title: '源一 EP01', url: 'https://v1.example.invalid/ep1.m3u8'),
            ],
          ),
          '${src2.uuid}::${item2.detailUrl}': OnlineWorkDetail(
            source: src2,
            title: '云端纪元',
            detailUrl: item2.detailUrl,
            chapters: const [
              OnlineChapter(index: 0, title: '源二 高清 EP01', url: 'https://v2.example.invalid/ep1.m3u8'),
            ],
          ),
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(stubSvc),
        ],
      );
      addTearDown(container.dispose);

      // Simulate opening directly from Favorites/History (no pre-aggregated alternatives).
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OnlineDetailPage(source: src1, item: item1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('源一 EP01'), findsOneWidget);
      expect(find.byKey(const Key('online_detail_switch_source_btn')), findsOneWidget);

      // Tap "换源" -> opens modal and automatically searches src2!
      await tester.tap(find.byKey(const Key('online_detail_switch_source_btn')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('switch_source_option_1')),
          matching: find.text('影视源二'),
        ),
        findsOneWidget,
      );
      expect(find.text('全12集'), findsWidgets);

      // Tap src2 in the modal -> switches detail page to src2!
      await tester.tap(find.byKey(const Key('switch_source_option_1')));
      await tester.pumpAndSettle();

      expect(find.text('源二 高清 EP01'), findsOneWidget);
      expect(find.text('源一 EP01'), findsNothing);
      expect(find.byKey(const Key('online_detail_source_strip')), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
