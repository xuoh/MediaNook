import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/ai/ai_assistant_controller.dart';
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/online/online_work_aggregator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/stats/media_activity_tracker.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/danmaku_client.dart';
import 'package:media_nook/data/datasources/remote/local_hls_proxy_server.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/video_player_entities.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_mini_player_bar.dart';
import 'package:media_nook/presentation/windows/pages/home/recent_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/danmaku_overlay.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/shell/window_geometry_guard.dart';
import 'package:media_nook/presentation/windows/widgets/global_ai_assistant_host.dart';

class _MultiQualityAudioOnlineService implements OnlineSourceService {
  _MultiQualityAudioOnlineService({this.singleFixedRate = false});

  final bool singleFixedRate;
  OnlineAudioQuality? lastRequestedQuality;

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async {
    lastRequestedQuality = preferredAudioQuality;
    if (singleFixedRate) {
      return const OnlineResolvedStream(
        streamUrl: 'https://cdn.example.test/fixed_audio.mp3',
      );
    }
    return switch (preferredAudioQuality) {
      OnlineAudioQuality.flac24bit => const OnlineResolvedStream(
          streamUrl: 'https://cdn.example.test/track_hires.flac',
          resolvedQuality: 'flac24bit',
        ),
      OnlineAudioQuality.flac || OnlineAudioQuality.auto =>
        const OnlineResolvedStream(
          streamUrl: 'https://cdn.example.test/track_lossless.flac',
          resolvedQuality: 'flac',
        ),
      OnlineAudioQuality.k320 => const OnlineResolvedStream(
          streamUrl: 'https://cdn.example.test/track_320k.mp3',
          resolvedQuality: '320k',
        ),
      OnlineAudioQuality.k128 => const OnlineResolvedStream(
          streamUrl: 'https://cdn.example.test/track_128k.mp3',
          resolvedQuality: '128k',
        ),
    };
  }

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
  }) async =>
      throw UnimplementedError();

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      throw UnimplementedError();

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      throw UnimplementedError();

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      throw UnimplementedError();

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      throw UnimplementedError();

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
      throw UnimplementedError();

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      throw UnimplementedError();
}

void main() {
  group('v5.0.2 (1): HLS M3U8 Discontinuity Ad Filtering', () {
    test('strips mid-roll spliced ad block and collapses discontinuity for continuous main stream', () {
      final buf = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:6');
      for (var i = 1; i <= 30; i++) {
        buf.writeln('#EXTINF:5.000,');
        buf.writeln('main/seg_${i.toString().padLeft(4, '0')}.ts');
      }
      buf
        ..writeln('#EXT-X-DISCONTINUITY')
        ..writeln('#EXTINF:5.000,')
        ..writeln('https://adcdn.example.test/promo/ad_01.ts')
        ..writeln('#EXTINF:5.000,')
        ..writeln('https://adcdn.example.test/promo/ad_02.ts')
        ..writeln('#EXTINF:5.000,')
        ..writeln('https://adcdn.example.test/promo/ad_03.ts')
        ..writeln('#EXT-X-DISCONTINUITY');
      for (var i = 31; i <= 60; i++) {
        buf.writeln('#EXTINF:5.000,');
        buf.writeln('main/seg_${i.toString().padLeft(4, '0')}.ts');
      }
      buf.writeln('#EXT-X-ENDLIST');

      final res = LocalHlsProxyServer.stripDiscontinuityAds(
        manifestText: buf.toString(),
        baseUri: Uri.parse('https://video.example.test/vod/ep1/index.m3u8'),
      );

      expect(res.stats.removedBlocks, 1);
      expect(res.stats.removedSegments, 3);
      expect(res.stats.removedDurationSec, closeTo(15.0, 0.01));
      expect(res.manifest, isNot(contains('ad_01.ts')));
      expect(res.manifest, isNot(contains('#EXT-X-DISCONTINUITY')));
      expect(res.manifest, contains('main/seg_0030.ts'));
      expect(res.manifest, contains('main/seg_0031.ts'));
      expect(res.manifest, contains('#EXT-X-ENDLIST'));
    });

    test('preserves long legitimate chapter discontinuity blocks (> 75s)', () {
      final buf = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3');
      for (var i = 1; i <= 25; i++) {
        buf.writeln('#EXTINF:6.000,');
        buf.writeln('part1/seg_$i.ts');
      }
      buf.writeln('#EXT-X-DISCONTINUITY');
      for (var i = 1; i <= 20; i++) {
        buf.writeln('#EXTINF:6.000,');
        buf.writeln('part2/seg_$i.ts');
      }
      buf.writeln('#EXT-X-ENDLIST');

      final res = LocalHlsProxyServer.stripDiscontinuityAds(
        manifestText: buf.toString(),
        baseUri: Uri.parse('https://video.example.test/vod/index.m3u8'),
      );

      expect(res.stats.removedBlocks, 0);
      expect(res.manifest, contains('#EXT-X-DISCONTINUITY'));
      expect(res.manifest, contains('part2/seg_1.ts'));
    });
  });

  group('v5.0.2 (2): Window Restore Size Guard & Compact PiP', () {
    test('sanitizeRestoredWindowSize repairs polluted maximized bounds and preserves normal sizes', () {
      // Previously polluted by saving maximized 1920x1040 on 1920x1080 screen
      final repaired = sanitizeRestoredWindowSize(
        savedWidth: 1920,
        savedHeight: 1040,
        defaultSize: const Size(1280, 820),
        logicalScreenWidth: 1920,
        logicalScreenHeight: 1080,
      );
      expect(repaired.width, lessThan(1600));
      expect(repaired.height, lessThan(920));
      expect(repaired, const Size(1280, 820));

      // Legitimate user-chosen normal size is kept intact
      final normal = sanitizeRestoredWindowSize(
        savedWidth: 1360,
        savedHeight: 840,
        defaultSize: const Size(1280, 820),
        logicalScreenWidth: 1920,
        logicalScreenHeight: 1080,
      );
      expect(normal, const Size(1360, 840));
    });

    test('isPersistableNormalWindowSize rejects maximized, minimized, fullscreen, and PiP bounds', () {
      expect(
        isPersistableNormalWindowSize(
          size: const Size(1920, 1040),
          isMaximized: true,
          isMinimized: false,
          isFullScreen: false,
          isPip: false,
          logicalScreenWidth: 1920,
          logicalScreenHeight: 1080,
        ),
        isFalse,
      );
      expect(
        isPersistableNormalWindowSize(
          size: const Size(420, 236),
          isMaximized: false,
          isMinimized: false,
          isFullScreen: false,
          isPip: true,
          logicalScreenWidth: 1920,
          logicalScreenHeight: 1080,
        ),
        isFalse,
      );
      expect(
        isPersistableNormalWindowSize(
          size: const Size(1320, 800),
          isMaximized: false,
          isMinimized: false,
          isFullScreen: false,
          isPip: false,
          logicalScreenWidth: 1920,
          logicalScreenHeight: 1080,
        ),
        isTrue,
      );
    });
  });

  group('v5.0.2 (3): Video Player Integrated AI Trigger Auto-Hides with HUD', () {
    testWidgets('mounts AI button inside top HUD, hides global floating pill, and auto-hides on mouse exit', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final now = DateTime.now().toUtc();
      final entry = MediaItemWithProgress(
        sourceRootPath: 'X:/Videos',
        item: MediaItem(
          uuid: 'vid-ai-1',
          sourceUuid: 'src-v1',
          mediaType: MediaType.video,
          subType: MediaSubType.videoSingle,
          title: 'SeriesAlpha',
          relativePath: 'SeriesAlpha.mp4',
          fileSize: 1024,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      const playlist = [
        VideoPlaylistItem(
          title: 'Episode 1',
          relativePath: 'SeriesAlpha.mp4',
          chapterUuid: 'ch-v1',
        ),
      ];

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      final beforeCount = activeReaderAiTriggerCount.value;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 960,
                height: 540,
                child: VideoPlayerPage(
                  entry: entry,
                  playlist: playlist,
                  initialIndex: 0,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Global floating AI trigger suppressed because VideoPlayerPage hosts its own in HUD
      expect(activeReaderAiTriggerCount.value, beforeCount + 1);
      expect(find.byKey(const Key('vp_ai_assistant_btn')), findsOneWidget);

      // Tapping HUD AI button toggles the AI drawer
      await tester.tap(find.byKey(const Key('vp_ai_assistant_btn')));
      await tester.pump();
      expect(container.read(aiAssistantProvider).isDrawerOpen, isTrue);

      // Mouse exiting player bounds immediately hides top HUD (including AI button)
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(480, 270));
      await tester.pump();
      await mouse.moveTo(const Offset(1100, 650));
      await tester.pump();
      final topHud = tester.widget<AnimatedOpacity>(
        find.byKey(const Key('vp_top_hud_opacity')),
      );
      expect(topHud.opacity, 0.0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
      expect(activeReaderAiTriggerCount.value, beforeCount);
    });
  });

  group('v5.0.2 (4): Video Source Resolution Extraction & M3U8 Parsing', () {
    test('parses M3U8 master playlist RESOLUTION, stream URL hints, and caches probed quality', () {
      const masterM3u8 = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1800000,RESOLUTION=1280x720
720p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=4500000,RESOLUTION=1920x1080
1080p/index.m3u8
''';
      expect(
        OnlineMediaQualityExtractor.parseM3u8BestResolution(masterM3u8)?.code,
        '1080P',
      );
      expect(
        OnlineMediaQualityExtractor.extractFromStreamUrl(
          'https://cdn.example.test/hls/1280x720/index.m3u8',
        )?.code,
        '720P',
      );
      expect(
        OnlineMediaQualityExtractor.extractFromStreamUrl(
          'https://cdn.example.test/vod/2160p/play.m3u8',
        )?.code,
        '4K',
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(onlineProbedQualityCacheProvider.notifier).record(
            sourceUuid: 'src-1',
            detailUrl: 'https://vod.example.test/1',
            badge: const OnlineQualityBadge(
              code: '1080P',
              tier: OnlineQualityTier.high,
            ),
          );
      final cached = container.read(onlineProbedQualityCacheProvider)[
          OnlineProbedQualityNotifier.cacheKey(
        'src-1',
        'https://vod.example.test/1',
      )];
      expect(cached?.code, '1080P');
    });
  });

  group('v5.0.2 (5): Precision Focus/Idle/Playback Activity Tracker', () {
    test('reading counts only when focused & active (<5m idle); video/audio/TTS always count in background', () async {
      var now = DateTime(2026, 12, 10, 10, 0, 0);
      final recorded = <({String dateKey, MediaType type, int sec})>[];

      final tracker = MediaActivityTracker(
        onRecordSeconds: (dateKey, type, sec) async {
          recorded.add((dateKey: dateKey, type: type, sec: sec));
        },
        clock: () => now,
        idleTimeout: const Duration(minutes: 5),
        flushThresholdSeconds: 30,
        autoStartTicker: false,
      );
      addTearDown(tracker.dispose);

      // 1. Online comic reading while window is focused & active -> counts 20s
      final comicToken = tracker.startReadingSession(MediaType.comic);
      for (var i = 0; i < 20; i++) {
        now = now.add(const Duration(seconds: 1));
        tracker.tick();
      }
      expect(tracker.pendingSecondsFor(MediaType.comic), 20);

      // 2. Window loses focus -> immediately flushes 20s and stops counting comic
      tracker.setWindowFocused(false);
      await Future<void>.delayed(Duration.zero);
      expect(
        recorded.where((r) => r.type == MediaType.comic).fold(0, (a, b) => a + b.sec),
        20,
      );
      for (var i = 0; i < 60; i++) {
        now = now.add(const Duration(seconds: 1));
        tracker.tick();
      }
      expect(tracker.pendingSecondsFor(MediaType.comic), 0);

      // 3. Audio + Video + Book TTS playing while window unfocused & idle -> ALL count!
      final audioToken = tracker.startPlaybackSession(MediaType.audio);
      final videoToken = tracker.startPlaybackSession(MediaType.video);
      final ttsToken = tracker.startPlaybackSession(MediaType.book);
      now = now.add(const Duration(minutes: 10));
      for (var i = 0; i < 15; i++) {
        now = now.add(const Duration(seconds: 1));
        tracker.tick();
      }
      expect(tracker.pendingSecondsFor(MediaType.audio), 15);
      expect(tracker.pendingSecondsFor(MediaType.video), 15);
      expect(tracker.pendingSecondsFor(MediaType.book), 15);
      expect(tracker.pendingSecondsFor(MediaType.comic), 0);
      tracker.endSession(audioToken);
      tracker.endSession(videoToken);
      tracker.endSession(ttsToken);

      // 4. Regain focus -> counts until 5 minutes of inactivity, then pauses!
      tracker.setWindowFocused(true);
      now = now.add(const Duration(minutes: 4, seconds: 50));
      for (var i = 0; i < 10; i++) {
        tracker.tick();
        now = now.add(const Duration(seconds: 1));
      }
      expect(tracker.pendingSecondsFor(MediaType.comic), 10);

      // Now idle >= 5 minutes -> stops counting until user interacts again
      for (var i = 0; i < 25; i++) {
        tracker.tick();
        now = now.add(const Duration(seconds: 1));
      }
      expect(tracker.pendingSecondsFor(MediaType.comic), 10);

      // User scrolls / moves mouse -> resumes counting!
      tracker.markUserInteraction();
      tracker.tick(seconds: 5);
      expect(tracker.pendingSecondsFor(MediaType.comic), 15);

      tracker.endSession(comicToken);
      await tracker.flush();
      expect(
        recorded.where((r) => r.type == MediaType.comic).fold(0, (a, b) => a + b.sec),
        35,
      );
      expect(
        recorded.where((r) => r.type == MediaType.audio).fold(0, (a, b) => a + b.sec),
        15,
      );
      expect(
        recorded.where((r) => r.type == MediaType.video).fold(0, (a, b) => a + b.sec),
        15,
      );
      expect(
        recorded.where((r) => r.type == MediaType.book).fold(0, (a, b) => a + b.sec),
        15,
      );
    });
  });

  group('v5.0.2 (6): Online Audio Quality Switcher in Player Bar', () {
    test('switchOnlineAudioQuality switches bitrate, preserves position, and detects single-rate rule sources', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final srcRepo = DriftOnlineSourceRepository(db);
      final mfSource = const OnlineRuleSource(
        uuid: 'mf-src-1',
        name: 'Sample MusicFree',
        mediaType: MediaType.audio,
        baseUrl: 'https://music.example.test',
        engineType: OnlineSourceEngineType.musicFree,
      );
      await srcRepo.upsertSource(mfSource);
      await srcRepo.upsertSource(
        const OnlineRuleSource(
          uuid: 'rule-fixed-1',
          name: 'Fixed Rule Audio',
          mediaType: MediaType.audio,
          baseUrl: 'https://fixed.example.test',
          engineType: OnlineSourceEngineType.rule,
        ),
      );

      final fakeService = _MultiQualityAudioOnlineService();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeService),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appSettingsProvider.future);

      final ctrl = container.read(audioPlaybackProvider.notifier);
      await ctrl.playTrackList(
        const [
          AudioQueueTrack(
            mediaItemUuid: 'online-track-1',
            sourceRootPath: '',
            relativePath: '',
            title: 'Sample Sonata',
            artist: 'Sample Artist',
            onlineSourceUuid: 'mf-src-1',
            onlineChapterUrl: 'mf://track-1',
            onlineWorkKey: 'work-1',
          ),
        ],
        initialPosition: const Duration(seconds: 83),
        autoResume: false,
      );
      expect(container.read(audioPlaybackProvider).position, const Duration(seconds: 83));

      // Switch to 320k -> updates quality badge and keeps position at 83s
      final res320 = await ctrl.switchOnlineAudioQuality(OnlineAudioQuality.k320);
      expect(res320.switched, isTrue);
      expect(fakeService.lastRequestedQuality, OnlineAudioQuality.k320);
      expect(container.read(audioPlaybackProvider).position, const Duration(seconds: 83));
      expect(container.read(audioPlaybackProvider).audioQualityBadge, contains('320k'));
      expect(container.read(audioPlaybackProvider).isLosslessQuality, isFalse);

      // Switch to Hi-Res -> upgrades to lossless Hi-Res while keeping position at 83s
      final resHiRes = await ctrl.switchOnlineAudioQuality(OnlineAudioQuality.flac24bit);
      expect(resHiRes.switched, isTrue);
      expect(container.read(audioPlaybackProvider).audioQualityBadge, 'Hi-Res');
      expect(container.read(audioPlaybackProvider).isLosslessQuality, isTrue);
      expect(container.read(audioPlaybackProvider).position, const Duration(seconds: 83));

      // Fixed single-rate plain rule source -> honestly reports singleFixedRate
      final fixedContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(
            _MultiQualityAudioOnlineService(singleFixedRate: true),
          ),
        ],
      );
      addTearDown(fixedContainer.dispose);
      await fixedContainer.read(appSettingsProvider.future);
      final fixedCtrl = fixedContainer.read(audioPlaybackProvider.notifier);
      await fixedCtrl.playTrackList(
        const [
          AudioQueueTrack(
            mediaItemUuid: 'fixed-track-1',
            sourceRootPath: '',
            relativePath: '',
            title: 'Fixed Story',
            onlineSourceUuid: 'rule-fixed-1',
            onlineChapterUrl: 'https://fixed.example.test/ch1',
            onlineWorkKey: 'fixed-work',
          ),
        ],
        autoResume: false,
      );
      final fixedRes = await fixedCtrl.switchOnlineAudioQuality(OnlineAudioQuality.flac);
      expect(fixedRes.switched, isFalse);
      expect(fixedRes.singleFixedRate, isTrue);
    });

    testWidgets('AudioMiniPlayerBar opens quality switcher Flyout for online tracks', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await DriftOnlineSourceRepository(db).upsertSource(
        const OnlineRuleSource(
          uuid: 'mf-ui-1',
          name: 'Sample MusicFree',
          mediaType: MediaType.audio,
          baseUrl: 'https://music.example.test',
          engineType: OnlineSourceEngineType.musicFree,
        ),
      );

      final fakeService = _MultiQualityAudioOnlineService();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeService),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));
      await tester.runAsync(
        () => container.read(audioPlaybackProvider.notifier).playTrackList(
          const [
            AudioQueueTrack(
              mediaItemUuid: 'online-ui-track',
              sourceRootPath: '',
              relativePath: '',
              title: 'Sample Melody',
              artist: 'Sample Composer',
              onlineSourceUuid: 'mf-ui-1',
              onlineChapterUrl: 'mf://track-ui',
              onlineWorkKey: 'work-ui',
            ),
          ],
          autoResume: false,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Align(
              alignment: Alignment.bottomCenter,
              child: AudioMiniPlayerBar(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byKey(const Key('mini_player_quality_badge')), findsOneWidget);
      await tester.tap(find.byKey(const Key('mini_player_quality_badge')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('audio_quality_switcher_menu')), findsOneWidget);
      expect(find.byKey(const Key('audio_quality_opt_flac24bit')), findsOneWidget);
      expect(find.byKey(const Key('audio_quality_opt_320k')), findsOneWidget);

      await tester.tap(find.byKey(const Key('audio_quality_opt_320k')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(fakeService.lastRequestedQuality, OnlineAudioQuality.k320);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('v5.0.2 (7): Self-Hosted DandanPlay Danmaku Matching, Isolate Parsing & Rendering', () {
    test('normalizes DandanPlay base URLs with token path prefix and accidental /api/v2 suffix', () {
      const withToken = DanmakuSourceConfig(
        id: 'd1',
        name: 'SelfHosted',
        baseUrl: 'https://danmu.example.test/sampletoken123/',
      );
      expect(
        withToken.dandanPlayBaseUrl,
        'https://danmu.example.test/sampletoken123',
      );

      const withApiSuffix = DanmakuSourceConfig(
        id: 'd2',
        name: 'SelfHostedApi',
        baseUrl: 'https://danmu.example.test/sampletoken123/api/v2/',
      );
      expect(
        withApiSuffix.dandanPlayBaseUrl,
        'https://danmu.example.test/sampletoken123',
      );
    });

    test('buildDandanMatchFileName converts CJK/EP episode names to SxxExx and strips online quality noise', () {
      expect(
        HttpDanmakuClient.buildDandanMatchFileName(
          fallbackTitle: '示例剧集 第01集',
        ),
        '示例剧集 S01E01.mp4',
      );
      expect(
        HttpDanmakuClient.buildDandanMatchFileName(
          fallbackTitle: '示例番剧 EP12',
        ),
        '示例番剧 S01E12.mp4',
      );
      expect(
        HttpDanmakuClient.buildDandanMatchFileName(
          fallbackTitle: '示例剧集 第05集',
          localFileName: '05.mkv',
        ),
        '示例剧集 S01E05.mkv',
      );
      expect(
        HttpDanmakuClient.buildDandanMatchFileName(
          fallbackTitle: '示例电影2 HD中字',
        ),
        '示例电影2',
      );
      expect(
        HttpDanmakuClient.buildDandanMatchFileName(
          fallbackTitle: 'SeriesAlpha',
          localFileName: 'SeriesAlpha.S02E03.1080p.mkv',
        ),
        'SeriesAlpha.S02E03.1080p.mkv',
      );
    });

    test('rankDanmakuCandidatesForTitle prioritizes direct matches and matching episode numbers', () {
      const candidates = [
        DanmakuMatchCandidate(
          episodeId: '1',
          animeTitle: '示例剧集',
          episodeTitle: '第1集',
          sourceId: 's1',
          sourceName: 'SelfHosted',
        ),
        DanmakuMatchCandidate(
          episodeId: '5',
          animeTitle: '示例剧集',
          episodeTitle: '第5集 高能回',
          sourceId: 's1',
          sourceName: 'SelfHosted',
        ),
        DanmakuMatchCandidate(
          episodeId: '99',
          animeTitle: '示例剧集',
          episodeTitle: '第5集 精确命中',
          sourceId: 's1',
          sourceName: 'SelfHosted',
          isDirectMatch: true,
        ),
      ];
      final ranked = rankDanmakuCandidatesForTitle(candidates, '示例剧集 第05集');
      expect(ranked.map((c) => c.episodeId).toList(), ['99', '5', '1']);
    });

    test('matches token-prefixed DandanPlay server, parses >64KB payload off-thread, and surfaces total source errors', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      String? receivedMatchFileName;
      var searchCalled = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/token-abc/api/v2/match' && req.method == 'POST') {
          final bodyStr = await utf8.decoder.bind(req).join();
          final body = jsonDecode(bodyStr) as Map<String, dynamic>;
          receivedMatchFileName = body['fileName'] as String?;
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'errorCode': 0,
              'success': true,
              'isMatched': true,
              'matches': [
                {
                  'episodeId': 20005,
                  'animeTitle': '示例剧集',
                  'episodeTitle': '第5集',
                  'shift': 0,
                },
              ],
            }));
        } else if (path == '/token-abc/api/v2/search/episodes') {
          searchCalled = true;
          req.response.statusCode = 500;
          req.response.write('upstream error');
        } else if (path == '/token-abc/api/v2/comment/20005') {
          // Generate >100KB DandanPlay v2 JSON payload to exercise Isolate.run path.
          final comments = List.generate(
            2000,
            (i) => {
              'cid': i + 1,
              'p': '${(2000 - i) * 0.5},1,16777215,[sample]',
              'm': '弹幕测试文本编号_$i 覆盖大体积解析性能验证',
            },
          );
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'count': comments.length, 'comments': comments}));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final client = HttpDanmakuClient(followSystemProxy: false);
      final source = DanmakuSourceConfig(
        id: 'self_hosted',
        name: 'SelfHosted',
        apiType: DanmakuApiType.dandanplay,
        baseUrl: 'http://127.0.0.1:${server.port}/token-abc/api/v2/',
      );

      final matched = await client.matchVideoFile(
        nativeVideoPath: '',
        fallbackTitle: '示例剧集 第05集',
        sources: [source],
        allowSearchFallback: false,
      );
      expect(receivedMatchFileName, '示例剧集 S01E05.mp4');
      expect(searchCalled, isFalse);
      expect(matched, hasLength(1));
      expect(matched.first.isDirectMatch, isTrue);

      final comments = await client.fetchComments(
        candidate: matched.first,
        source: source,
      );
      expect(comments, hasLength(2000));
      expect(comments.first.timeSec, closeTo(0.5, 0.001));
      expect(comments.last.timeSec, closeTo(1000.0, 0.001));

      // Verify pre-sorted fast path in DanmakuTimelineEngine preserves order cleanly.
      final engine = DanmakuTimelineEngine(comments: comments);
      expect(engine.comments, hasLength(2000));
      expect(engine.comments.first.timeSec, closeTo(0.5, 0.001));

      // When every enabled source fails (HTTP 500), error must surface instead of empty list.
      await expectLater(
        () => client.searchEpisodes(query: '示例剧集', sources: [source]),
        throwsA(isA<StateError>()),
      );
      expect(searchCalled, isTrue);
    });
  });

  group('v5.0.2 (8): Online History Multi-Select Selective Delete', () {
    test('clearProgressBatch soft-deletes only selected online history rows atomically', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftOnlineReadingProgressRepository(db);

      await repo.saveProgress(
        sourceUuid: 'src-1',
        workKey: 'work-a',
        mediaType: MediaType.comic,
        workTitle: '示例在线作品 A',
      );
      await repo.saveProgress(
        sourceUuid: 'src-1',
        workKey: 'work-b',
        mediaType: MediaType.video,
        workTitle: '示例在线作品 B',
      );
      await repo.saveProgress(
        sourceUuid: 'src-2',
        workKey: 'work-c',
        mediaType: MediaType.book,
        workTitle: '示例在线作品 C',
      );

      final deleted = await repo.clearProgressBatch(const [
        (sourceUuid: 'src-1', workKey: 'work-a'),
        (sourceUuid: 'src-2', workKey: 'work-c'),
      ]);
      expect(deleted, 2);

      final remaining = await repo.getRecent();
      expect(remaining, hasLength(1));
      expect(remaining.first.workKey, 'work-b');
      expect(remaining.first.workTitle, '示例在线作品 B');
    });

    testWidgets('RecentPage online scope supports selecting multiple entries and deleting only chosen items', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftOnlineReadingProgressRepository(db);

      await tester.runAsync(() async {
        await repo.saveProgress(
          sourceUuid: 'src-1',
          workKey: 'w1',
          mediaType: MediaType.comic,
          workTitle: '示例在线条目一',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await repo.saveProgress(
          sourceUuid: 'src-1',
          workKey: 'w2',
          mediaType: MediaType.video,
          workTitle: '示例在线条目二',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await repo.saveProgress(
          sourceUuid: 'src-1',
          workKey: 'w3',
          mediaType: MediaType.book,
          workTitle: '示例在线条目三',
        );
      });

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: RecentPage(
              initialScope: RecentPageScope.online,
              onOpenItem: (_) {},
              onGoToHome: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('recent_online_select_delete_btn')), findsOneWidget);
      expect(find.byKey(const Key('online_history_batch_bar')), findsNothing);

      // Enter selection mode
      await tester.tap(find.byKey(const Key('recent_online_select_delete_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('online_history_batch_bar')), findsOneWidget);

      // Select card 0 (w3, most recent) and card 2 (w1, oldest), leaving card 1 (w2) unselected
      await tester.tap(find.byKey(const Key('recent_online_card_0')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('recent_online_card_2')));
      await tester.pump();

      // Tap delete selected -> confirm dialog
      await tester.tap(find.byKey(const Key('online_history_delete_selected_btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('online_history_delete_selected_confirm_btn')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('online_history_delete_selected_confirm_btn')),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      final remaining = await tester.runAsync(() => repo.getRecent());
      expect(remaining, hasLength(1));
      expect(remaining!.first.workKey, 'w2');
      expect(remaining.first.workTitle, '示例在线条目二');
      expect(find.byKey(const Key('online_history_batch_bar')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
