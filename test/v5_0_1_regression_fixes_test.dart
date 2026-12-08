import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/ai/ai_tool_registry.dart';
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/library/library_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/stats/annual_report_provider.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/local_hls_proxy_server.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/online_rule_evaluator.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/home/annual_report_page.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

void main() {
  group('v5.0.1 (1): Audiobook Stream Extraction & Resolution', () {
    test('extractPlayableAudioUrlFromHtml handles sourceRegex, audio tag, escaped JS, and unwrapping', () {
      const pageUrl = 'https://audio.example.test/book/1/ep1.html';

      // 1. Custom Legado sourceRegex takes top priority
      final customHit = LocalHlsProxyServer.extractPlayableAudioUrlFromHtml(
        'window.__PLAY__ = {"stream":"https:\\/\\/cdn.example.test\\/tracks\\/ep01.m4a?token=abc"};',
        pageUrl,
        sourceRegex: r'"stream":"([^"]+)"',
      );
      expect(customHit, 'https://cdn.example.test/tracks/ep01.m4a?token=abc');

      // 2. HTML <audio src> relative resolution
      final tagHit = LocalHlsProxyServer.extractPlayableAudioUrlFromHtml(
        '<html><body><audio controls src="/media/chapter_02.mp3?k=1"></audio></body></html>',
        pageUrl,
      );
      expect(tagHit, 'https://audio.example.test/media/chapter_02.mp3?k=1');

      // 3. Escaped JS URL fallback
      final jsHit = LocalHlsProxyServer.extractPlayableAudioUrlFromHtml(
        'var src = "https:\\/\\/cdn.example.test\\/hls\\/ep03.m3u8?s=9";',
        pageUrl,
      );
      expect(jsHit, 'https://cdn.example.test/hls/ep03.m3u8?s=9');

      // 4. Direct audio detection & embedded param unwrap
      expect(
        LocalHlsProxyServer.looksLikeDirectAudioUrl(
          'https://cdn.example.test/ch10.m4b?auth=1',
        ),
        isTrue,
      );
      expect(
        LocalHlsProxyServer.unwrapEmbeddedStreamParam(
          'https://player.example.test/?audio=https%3A%2F%2Fcdn.example.test%2Fep1.mp3',
        ),
        'https://cdn.example.test/ep1.mp3',
      );
      expect(
        OnlineRuleEvaluator.applyReplaceRegex(
          'http://old.example.test/a.mp3',
          '##http://old\\.example\\.test##https://new.example.test',
        ),
        'https://new.example.test/a.mp3',
      );
    });

    test('OnlineSourceClient.resolveStream resolves HTML audio wrapper, HLS, and direct binary audio URLs', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final baseUrl = 'http://127.0.0.1:${server.port}';

      var binaryEndpointRequested = false;
      server.listen((req) async {
        if (req.uri.path == '/ep-html') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><script>var u = "$baseUrl/streams/ep1.m4a?t=ok";</script></body></html>',
          );
        } else if (req.uri.path == '/ep-hls') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><audio src="$baseUrl/streams/ep2.m3u8"></audio></body></html>',
          );
        } else if (req.uri.path == '/direct.mp3') {
          binaryEndpointRequested = true;
          req.response.statusCode = 200;
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final client = HttpOnlineSourceClient();
      final source = OnlineRuleSource(
        uuid: 'audio-src-1',
        name: 'Sample Audio Source',
        mediaType: MediaType.audio,
        baseUrl: baseUrl,
        contentRule: const OnlineContentRule(
          sourceRegex: r'var u = "([^"]+)"',
        ),
      );

      // 1. HTML wrapper with sourceRegex
      final s1 = await client.resolveStream(
        source: source,
        chapter: OnlineChapter(index: 0, title: 'Ch1', url: '$baseUrl/ep-html'),
      );
      expect(s1.streamUrl, '$baseUrl/streams/ep1.m4a?t=ok');
      expect(s1.isHlsStream, isFalse);

      // 2. HTML <audio src="...m3u8"> sets isHlsStream
      final s2 = await client.resolveStream(
        source: source.copyWith(contentRule: const OnlineContentRule()),
        chapter: OnlineChapter(index: 1, title: 'Ch2', url: '$baseUrl/ep-hls'),
      );
      expect(s2.streamUrl, '$baseUrl/streams/ep2.m3u8');
      expect(s2.isHlsStream, isTrue);

      // 3. Direct binary .mp3 URL bypasses HTML download
      final s3 = await client.resolveStream(
        source: source,
        chapter: OnlineChapter(
          index: 2,
          title: 'Ch3',
          url: '$baseUrl/direct.mp3',
        ),
      );
      expect(s3.streamUrl, '$baseUrl/direct.mp3');
      expect(binaryEndpointRequested, isFalse);
    });
  });

  group('v5.0.1 (2): Reader Left TOC Auto-Scroll Sync', () {
    testWidgets('scrollReaderTocToIndex jumps to active chapter 100 inside viewport', (
      tester,
    ) async {
      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);

      await tester.pumpWidget(
        FluentApp(
          home: SizedBox(
            width: 320,
            height: 400,
            child: ListView.builder(
              controller: scrollCtrl,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: 200,
              itemExtent: ReaderTocItemTile.itemExtent,
              itemBuilder: (_, index) => SizedBox(
                height: ReaderTocItemTile.itemExtent,
                child: Text('第 ${index + 1} 章'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(scrollCtrl.offset, 0.0);

      // Active chapter is index 99 (Chapter 100)
      scrollReaderTocToIndex(scrollCtrl, 99, animate: false);
      await tester.pump();

      expect(scrollCtrl.offset, greaterThan(3000.0));
      expect(find.text('第 100 章'), findsOneWidget);
    });
  });

  group('v5.0.1 (3): Annual Report Includes Online Works & Activity', () {
    test('DriftOnlineReadingProgressRepository logs activity & computeAnnualReportSummary merges online stats', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final onlineProgressRepo = DriftOnlineReadingProgressRepository(db);
      final onlineFavRepo = DriftOnlineFavoriteRepository(db);
      final orgRepo = DriftLibraryOrganizationRepository(db);

      await onlineProgressRepo.saveProgress(
        sourceUuid: 'src-online-book',
        workKey: 'work-online-1',
        mediaType: MediaType.book,
        workTitle: '在线示例长篇',
        author: '示例网文作者',
        chapterKey: 'ch-10',
        chapterTitle: '第十章',
        chapterIndex: 9,
        totalPages: 10,
        progressRatio: 0.99,
      );
      final nowUtc = DateTime.now().toUtc();
      await onlineFavRepo.toggleFavorite(
        OnlineFavorite(
          uuid: 'fav-online-2',
          sourceUuid: 'src-online-audio',
          workKey: 'work-online-2',
          mediaType: MediaType.audio,
          title: '在线示例有声书',
          author: '示例演播者',
          createdAt: nowUtc,
          updatedAt: nowUtc,
        ),
      );

      final logs = await orgRepo.getActivityLogs();
      expect(logs, isNotEmpty);
      expect(logs.first.mediaType, MediaType.book);
      expect(logs.first.worksCompleted, greaterThanOrEqualTo(1));

      final progressList = await onlineProgressRepo.getRecent();
      final favList = await onlineFavRepo.getFavorites();
      final now = DateTime.now();

      final report = computeAnnualReportSummary(
        query: AnnualReportQuery(kind: AnnualReportRangeKind.year, year: now.year),
        items: const [],
        activityLogs: logs,
        onlineProgress: progressList,
        onlineFavorites: favList,
        nowOverride: now,
      );

      expect(report.totalWorks, 2);
      expect(report.onlineWorksCount, 2);
      expect(report.completedWorks, 1);
      expect(report.countByType[MediaType.book], 1);
      expect(report.countByType[MediaType.audio], 1);
      expect(report.onlineRecentlyCompleted.map((e) => e.workTitle), contains('在线示例长篇'));
      expect(report.topAuthors.map((a) => a.name), contains('示例网文作者'));
      expect(report.toSummaryMap()['onlineWorks'], 2);
    });

    testWidgets('AnnualReportPage displays online works badge and online completed title', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await DriftOnlineReadingProgressRepository(db).saveProgress(
        sourceUuid: 'src-online-1',
        workKey: 'online-book-1',
        mediaType: MediaType.book,
        workTitle: '在线完结示例作',
        author: '示例作者',
        progressRatio: 0.98,
      );

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AnnualReportPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('stats_online_works_badge')), findsOneWidget);
      expect(find.textContaining('含 1 部在线'), findsOneWidget);
      expect(find.text('在线完结示例作'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('v5.0.1 (4 & 5): Audio Category Filters, Play All & Smart View Removal', () {
    test('AI tool registry removes Smart View tools and keeps tag/collection tools', () {
      final toolNames = AiToolRegistry.openAiToolSchemas
          .map((t) => (t['function'] as Map<String, dynamic>)['name'] as String)
          .toSet();
      expect(toolNames, isNot(contains('create_smart_view')));
      expect(toolNames, isNot(contains('delete_tag_or_smart_view')));
      expect(toolNames, isNot(contains('list_tags_and_smart_views')));
      expect(toolNames, contains('list_tags_and_collections'));
      expect(toolNames, contains('delete_tag'));
    });

    testWidgets('Audio category switch keeps Clear Filters hidden, preserves category on clear, and Play All queues visible music tracks', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final src = await DriftMediaSourceRepository(db).addSource(
        name: 'Audio Root',
        rootPath: 'X:/Audio',
        mediaType: MediaType.audio,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'music-1',
              sourceUuid: src.uuid,
              mediaType: MediaType.audio.value,
              subType: MediaSubType.audioSingle.value,
              title: 'Nocturne Op 9',
              relativePath: 'Nocturne.flac',
              unitCount: const Value(240),
              userRating: const Value(5),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'music-2',
              sourceUuid: src.uuid,
              mediaType: MediaType.audio.value,
              subType: MediaSubType.audioSingle.value,
              title: 'Waltz in A Minor',
              relativePath: 'Waltz.flac',
              unitCount: const Value(180),
              userRating: const Value(3),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'abook-1',
              sourceUuid: src.uuid,
              mediaType: MediaType.audio.value,
              subType: MediaSubType.audioAlbum.value,
              title: '示例有声小说',
              relativePath: '示例有声小说',
              unitCount: const Value(100),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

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
            home: MediaLibraryPage(
              mediaType: MediaType.audio,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Switch to Music category -> Clear Filters must NOT appear!
      await tester.tap(find.text('音乐 (2)'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const Key('library_clear_filters_btn')), findsNothing);
      expect(find.text('Nocturne Op 9'), findsOneWidget);
      expect(find.text('Waltz in A Minor'), findsOneWidget);
      expect(find.text('示例有声小说'), findsNothing);

      // Apply a secondary filter (5★) -> Clear Filters appears, then clearing keeps Music category
      container
          .read(libraryViewProvider.notifier)
          .setMinUserRating(MediaType.audio, 5);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const Key('library_clear_filters_btn')), findsOneWidget);
      expect(find.text('Nocturne Op 9'), findsOneWidget);
      expect(find.text('Waltz in A Minor'), findsNothing);

      await tester.tap(find.byKey(const Key('library_clear_filters_btn')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const Key('library_clear_filters_btn')), findsNothing);
      expect(
        container.read(libraryViewProvider)[MediaType.audio]!.audioFilter,
        AudioLibraryFilter.music,
      );
      expect(find.text('Nocturne Op 9'), findsOneWidget);
      expect(find.text('Waltz in A Minor'), findsOneWidget);

      // Tap Play All -> queues ONLY the 2 visible music tracks!
      await tester.tap(find.byKey(const Key('audio_play_all_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final audioState = container.read(audioPlaybackProvider);
      expect(audioState.queue.length, 2);
      expect(
        audioState.queue.map((t) => t.title).toList(),
        containsAll(['Nocturne Op 9', 'Waltz in A Minor']),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('v5.0.1 (6): Video Player Instant HUD Hide on Mouse Exit', () {
    testWidgets('exiting VideoPlayerPage pointer hides top & bottom HUD immediately without waiting 3s', (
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
          uuid: 'vid-exit-1',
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

      // Place VideoPlayerPage in an inset box so pointer can cleanly exit bounds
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

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(480, 270));
      await tester.pump();

      AnimatedOpacity topHud() => tester.widget<AnimatedOpacity>(
            find.byKey(const Key('vp_top_hud_opacity')),
          );
      AnimatedOpacity bottomHud() => tester.widget<AnimatedOpacity>(
            find.byKey(const Key('vp_bottom_hud_opacity')),
          );

      // Inside player -> HUD is visible
      expect(topHud().opacity, 1.0);
      expect(bottomHud().opacity, 1.0);

      // Move pointer outside player bounds -> hides IMMEDIATELY (no 3s wait!)
      await mouse.moveTo(const Offset(1100, 650));
      await tester.pump();
      expect(topHud().opacity, 0.0);
      expect(bottomHud().opacity, 0.0);

      // Move pointer back inside -> immediately reveals again
      await mouse.moveTo(const Offset(480, 270));
      await tester.pump();
      expect(topHud().opacity, 1.0);
      expect(bottomHud().opacity, 1.0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
