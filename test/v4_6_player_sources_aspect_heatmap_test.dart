import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_work_aggregator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/video_player_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/danmaku_overlay.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';

class _StubPlayerSwitchService implements OnlineSourceService {
  _StubPlayerSwitchService({required this.detailByKey});

  final Map<String, OnlineWorkDetail> detailByKey;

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
  }) async {
    return detailByKey['${source.uuid}::${item.detailUrl}']!;
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      OnlineBookChapterContent(title: chapter.title, paragraphs: const []);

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

void main() {
  group('v4.6.0: Quality Badge Extractor (Video Clarity & Audio Quality)', () {
    test('extracts video clarity tags and decoded pixel resolution labels', () {
      const vidSrc = OnlineRuleSource(
        uuid: 'v1',
        name: 'CMS 影视站',
        mediaType: MediaType.video,
        baseUrl: 'https://v1.example.invalid/api',
        engineType: OnlineSourceEngineType.maccms,
      );

      OnlineQualityBadge? badgeFor(String title, [String? remarks]) =>
          OnlineMediaQualityExtractor.extract((
            source: vidSrc,
            item: OnlineSearchResult(
              sourceUuid: vidSrc.uuid,
              sourceName: vidSrc.name,
              mediaType: MediaType.video,
              title: title,
              detailUrl: 'https://v1.example.invalid/d/1',
              latestChapter: remarks,
            ),
          ));

      expect(badgeFor('示例影片', '4K 杜比')?.code, '4K');
      expect(badgeFor('示例影片 [蓝光]')?.code, 'blueray');
      expect(badgeFor('示例影片', '1080P超清')?.code, '1080P');
      expect(badgeFor('示例影片', 'HD高清')?.code, 'hd');
      expect(badgeFor('示例影片', 'TC抢先版')?.code, 'cam');

      expect(
        OnlineMediaQualityExtractor.fromDecodedResolution(3840, 2160)?.code,
        '4K',
      );
      expect(
        OnlineMediaQualityExtractor.fromDecodedResolution(1920, 1080)?.code,
        '1080P',
      );
      expect(
        OnlineMediaQualityExtractor.fromDecodedResolution(1280, 720)?.code,
        '720P',
      );
      expect(
        OnlineMediaQualityExtractor.fromDecodedResolution(640, 480)?.code,
        '480P',
      );
    });

    test('extracts audio quality tags from metadata and engine capabilities', () {
      const mfSrc = OnlineRuleSource(
        uuid: 'mf1',
        name: 'MusicFree Demo',
        mediaType: MediaType.audio,
        baseUrl: 'https://a1.example.invalid',
        engineType: OnlineSourceEngineType.musicFree,
        scriptCode: 'module.exports={};',
      );
      const subSrc = OnlineRuleSource(
        uuid: 'sub1',
        name: 'Navidrome Local',
        mediaType: MediaType.audio,
        baseUrl: 'https://sub.example.invalid',
        engineType: OnlineSourceEngineType.subsonic,
      );

      final explicitFlac = OnlineMediaQualityExtractor.extract((
        source: mfSrc,
        item: const OnlineSearchResult(
          sourceUuid: 'mf1',
          sourceName: 'MusicFree Demo',
          mediaType: MediaType.audio,
          title: '示例曲目 (FLAC无损)',
          detailUrl: 'musicfree://1',
        ),
      ));
      expect(explicitFlac?.code, 'FLAC');
      expect(explicitFlac?.tier, OnlineQualityTier.premium);

      final inferred320 = OnlineMediaQualityExtractor.extract(
        (
          source: mfSrc,
          item: const OnlineSearchResult(
            sourceUuid: 'mf1',
            sourceName: 'MusicFree Demo',
            mediaType: MediaType.audio,
            title: '示例曲目',
            detailUrl: 'musicfree://2',
          ),
        ),
        preferredAudioQuality: OnlineAudioQuality.k320,
      );
      expect(inferred320?.code, '320k');

      final subLossless = OnlineMediaQualityExtractor.extract((
        source: subSrc,
        item: const OnlineSearchResult(
          sourceUuid: 'sub1',
          sourceName: 'Navidrome Local',
          mediaType: MediaType.audio,
          title: '示例专辑',
          detailUrl: 'subsonic://album/1',
        ),
      ));
      expect(subLossless?.code, 'lossless');
    });
  });

  group('v4.6.0: True Video Aspect Ratio Geometry (Fixes rotate == null Swap Bug)', () {
    test('treats rotate == null as 0 degrees instead of swapping width & height', () {
      final landscape = VideoPlayerPage.computeDisplayGeometry(
        w: 1920,
        h: 1080,
        dw: 1920,
        dh: 1080,
        aspect: 1920 / 1080,
        rotate: null,
      );
      expect(landscape, isNotNull);
      expect(landscape!.width, 1920);
      expect(landscape.height, 1080);
      expect(landscape.aspectRatio, closeTo(16 / 9, 0.001));

      // Genuine 90° rotated phone video MUST swap width & height and invert aspect.
      final rotated90 = VideoPlayerPage.computeDisplayGeometry(
        w: 1920,
        h: 1080,
        dw: 1920,
        dh: 1080,
        aspect: 1920 / 1080,
        rotate: 90,
      );
      expect(rotated90, isNotNull);
      expect(rotated90!.width, 1080);
      expect(rotated90.height, 1920);
      expect(rotated90.aspectRatio, closeTo(9 / 16, 0.001));

      // Anamorphic stream with non-square PAR uses DAR correctly.
      final anamorphic = VideoPlayerPage.computeDisplayGeometry(
        w: 720,
        h: 480,
        par: 32 / 27,
        aspect: 16 / 9,
        rotate: null,
      );
      expect(anamorphic, isNotNull);
      expect(anamorphic!.aspectRatio, closeTo(16 / 9, 0.001));
    });
  });

  group('v4.6.0: Danmaku Density Heatmap Builder & Interactive Bar', () {
    test('buckets comments accurately, respects offset, and identifies dense peak', () {
      final comments = <DanmakuComment>[
        const DanmakuComment(timeSec: 5.0, text: 'intro'),
        for (var i = 0; i < 12; i++)
          DanmakuComment(timeSec: 50.0 + i * 0.1, text: 'peak $i'),
        const DanmakuComment(timeSec: 95.0, text: 'outro'),
      ];

      final data = DanmakuHeatmapBuilder.build(
        comments: comments,
        durationSec: 100.0,
        bucketCount: 20,
      );
      expect(data.totalCount, 14);
      expect(data.maxCount, 12);
      // Peak is around ratio 0.50 (50s / 100s) -> bucket index 10.
      expect(data.counts[10], 12);
      expect(data.normalized[10], closeTo(1.0, 0.01));
      expect(data.countAtRatio(0.52), 12);
    });

    testWidgets('DanmakuHeatmapBar shows hover count tooltip and seeks on tap', (tester) async {
      final data = DanmakuHeatmapBuilder.build(
        comments: [
          for (var i = 0; i < 8; i++)
            DanmakuComment(timeSec: 60.0 + i * 0.2, text: 'hit $i'),
        ],
        durationSec: 120.0,
        bucketCount: 24,
      );
      double? soughtRatio;

      await tester.pumpWidget(
        FluentApp(
          home: Center(
            child: SizedBox(
              width: 400,
              child: DanmakuHeatmapBar(
                data: data,
                progress: 0.25,
                duration: const Duration(seconds: 120),
                accentColor: const Color(0xFF38BDF8),
                tooltipBuilder: (time, count) =>
                    '${time.inSeconds}s · $count 条弹幕',
                onSeekRatio: (r) => soughtRatio = r,
              ),
            ),
          ),
        ),
      );

      final barFinder = find.byType(DanmakuHeatmapBar);
      final center = tester.getCenter(barFinder);

      // Hover over center (t = 60s, peak bucket with 8 danmaku).
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(center);
      await tester.pump();

      expect(find.textContaining('8 条弹幕'), findsOneWidget);

      // Tap center to seek to ~0.50.
      await tester.tapAt(center);
      await tester.pump();
      expect(soughtRatio, isNotNull);
      expect(soughtRatio!, closeTo(0.5, 0.05));
    });
  });

  group('v4.6.0: In-Player Source Switching (Outside Settings) & Detail Quality Badges', () {
    testWidgets('OnlineDetailPage displays video clarity tags and VideoPlayerPage exposes Switch Source outside Settings', (tester) async {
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
        const OnlineRuleSource(
          uuid: '',
          name: '蓝光影视源',
          mediaType: MediaType.video,
          baseUrl: 'https://v1.example.invalid/api',
          engineType: OnlineSourceEngineType.maccms,
        ),
      );
      final src2 = await repo.upsertSource(
        const OnlineRuleSource(
          uuid: '',
          name: '极清4K影视源',
          mediaType: MediaType.video,
          baseUrl: 'https://v2.example.invalid/api',
          engineType: OnlineSourceEngineType.tvBoxRemote,
        ),
      );

      final item1 = OnlineSearchResult(
        sourceUuid: src1.uuid,
        sourceName: src1.name,
        mediaType: MediaType.video,
        title: '星际远航',
        detailUrl: 'https://v1.example.invalid/d/1',
        latestChapter: '蓝光 全12集',
      );
      final item2 = OnlineSearchResult(
        sourceUuid: src2.uuid,
        sourceName: src2.name,
        mediaType: MediaType.video,
        title: '星际远航',
        detailUrl: 'tvbox4://detail?id=2',
        latestChapter: '4K HDR 全12集',
      );

      final stubSvc = _StubPlayerSwitchService(
        detailByKey: {
          '${src1.uuid}::${item1.detailUrl}': OnlineWorkDetail(
            source: src1,
            title: '星际远航',
            detailUrl: item1.detailUrl,
            chapters: const [
              OnlineChapter(index: 0, title: '第1集 蓝光', url: 'https://v1.example.invalid/ep1.m3u8'),
            ],
          ),
          '${src2.uuid}::${item2.detailUrl}': OnlineWorkDetail(
            source: src2,
            title: '星际远航',
            detailUrl: item2.detailUrl,
            chapters: const [
              OnlineChapter(index: 0, title: '第1集 4K版', url: 'https://v2.example.invalid/ep1.m3u8'),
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

      // 1. Verify OnlineDetailPage displays clarity badges ("蓝光", "4K") on inline source chips.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OnlineDetailPage(
              source: src1,
              item: item1,
              alternativeSources: [
                (source: src1, item: item1),
                (source: src2, item: item2),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('蓝光'), findsWidgets);
      expect(find.text('4K'), findsWidgets);

      // 2. Tap episode -> enters VideoPlayerPage with Switch Source button directly on HUD bar (outside Settings)!
      await tester.tap(find.text('第1集 蓝光'));
      await tester.pumpAndSettle();

      expect(find.byType(VideoPlayerPage), findsOneWidget);
      final hudSwitchBtn = find.byKey(const Key('video_player_switch_source_btn'));
      expect(hudSwitchBtn, findsOneWidget);
      expect(find.byTooltip('换源 (2)'), findsOneWidget);

      // Open the in-player Sources drawer -> shows both sources + quality tags ("蓝光" & "4K").
      await tester.tap(hudSwitchBtn);
      await tester.pumpAndSettle();

      expect(find.text('切换视频源'), findsOneWidget);
      expect(find.byKey(const Key('video_player_source_option_1')), findsOneWidget);
      expect(find.text('4K'), findsWidgets);

      // Click the 4K source inside the player -> switches playlist & title cleanly!
      await tester.tap(find.byKey(const Key('video_player_source_option_1')));
      await tester.pumpAndSettle();

      expect(find.textContaining('极清4K影视源'), findsWidgets);
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
