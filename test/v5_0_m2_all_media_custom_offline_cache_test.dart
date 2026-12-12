import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/online/online_download_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/storage/local_online_offline_cache.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';

class _DirectHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}

class _FakeVideoOnlineService implements OnlineSourceService {
  _FakeVideoOnlineService(this.baseUrl);
  final String baseUrl;
  final List<String> resolvedChapterUrls = [];
  final Set<String> failedChapterUrls = {};

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) async =>
      OnlineWorkDetail(
        source: source,
        title: item.title,
        detailUrl: item.detailUrl,
        chapters: [
          OnlineChapter(index: 0, title: '第1集', url: '$baseUrl/ep1.mp4'),
          OnlineChapter(index: 1, title: '第2集', url: '$baseUrl/ep2.m3u8'),
          OnlineChapter(index: 2, title: '第3集', url: '$baseUrl/ep3.mp4'),
        ],
      );

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async {
    resolvedChapterUrls.add(chapter.url);
    if (failedChapterUrls.contains(chapter.url)) throw StateError('No stream');
    return OnlineResolvedStream(
      streamUrl: chapter.url,
      isHlsStream: chapter.url.endsWith('.m3u8'),
      lyricsTextOrUrl: source.mediaType == MediaType.audio
          ? '[00:00.00]Sample Cached Lyric'
          : null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('v5.0 M2: All-Media Offline Cache (Video MP4/HLS + Audio) & Custom Selection', () {
    test('caches direct MP4, HLS (.m3u8 + key + disguised TS), and audio tracks selectively', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        // Build valid 3x188-byte MPEG-TS payload prefixed with 12 fake PNG bytes.
        final tsPayload = Uint8List(12 + 188 * 3);
        tsPayload[0] = 0x89;
        tsPayload[1] = 0x50;
        tsPayload[12] = 0x47;
        tsPayload[12 + 188] = 0x47;
        tsPayload[12 + 376] = 0x47;

        final hits = <String, int>{};
        var failSecond = false;
        server.listen((req) async {
          hits.update(req.uri.path, (n) => n + 1, ifAbsent: () => 1);
          switch (req.uri.path) {
            case '/ep1.mp4':
              req.response.headers.contentType = ContentType('video', 'mp4');
              req.response.add(Uint8List.fromList(List.filled(2048, 0x42)));
            case '/ep2.m3u8':
              req.response.headers.contentType =
                  ContentType('application', 'vnd.apple.mpegurl');
              req.response.write(
                '#EXTM3U\n'
                '#EXT-X-STREAM-INF:BANDWIDTH=2000000\n'
                'media.m3u8\n',
              );
            case '/media.m3u8':
              req.response.headers.contentType =
                  ContentType('application', 'vnd.apple.mpegurl');
              req.response.write(
                '#EXTM3U\n'
                '#EXT-X-VERSION:3\n'
                '#EXT-X-KEY:METHOD=AES-128,URI="secret.key"\n'
                '#EXTINF:6.0,\n'
                'seg0.ts\n'
                '#EXTINF:6.0,\n'
                'seg1.ts\n'
                '#EXT-X-ENDLIST\n',
              );
            case '/secret.key':
              req.response.add(Uint8List.fromList(List.filled(16, 0xAA)));
            case '/seg0.ts':
              req.response.add(tsPayload);
            case '/seg1.ts':
              if (failSecond) {
                req.response.statusCode = 503;
              } else {
                req.response.add(tsPayload);
              }
            case '/track1.mp3':
              req.response.headers.contentType = ContentType('audio', 'mpeg');
              req.response.add(Uint8List.fromList(List.filled(1024, 0x33)));
            default:
              req.response.statusCode = 404;
          }
          await req.response.close();
        });

        final tempDir = await Directory.systemTemp.createTemp('mn_v5_cache_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        final baseUrl = 'http://127.0.0.1:${server.port}';
        final cache = LocalOnlineOfflineCache(dataDirectoryPath: tempDir.path);

        // 1. Direct MP4 episode
        final mp4Rec = await cache.downloadAndCacheMediaStream(
          sourceUuid: 'src-v',
          chapterUrl: '$baseUrl/ep1.mp4',
          mediaType: MediaType.video,
          streamUrl: '$baseUrl/ep1.mp4',
          followSystemProxy: false,
        );
        expect(mp4Rec.isHlsPlaylist, isFalse);
        expect(File(mp4Rec.localPath).existsSync(), isTrue);
        expect(mp4Rec.sizeBytes, 2048);

        // 2. HLS Master -> Media -> Key + Disguised TS stripping -> local index.m3u8
        final hlsRec = await cache.downloadAndCacheMediaStream(
          sourceUuid: 'src-v',
          chapterUrl: '$baseUrl/ep2.m3u8',
          mediaType: MediaType.video,
          streamUrl: '$baseUrl/ep2.m3u8',
          followSystemProxy: false,
        );
        expect(hlsRec.isHlsPlaylist, isTrue);
        final localPlaylist = await File(hlsRec.localPath).readAsString();
        expect(localPlaylist, contains('URI="key_0.bin"'));
        expect(localPlaylist, contains('seg_00000.ts'));
        final segFile = File(
          '${File(hlsRec.localPath).parent.path}${Platform.pathSeparator}seg_00000.ts',
        );
        final segBytes = await segFile.readAsBytes();
        expect(segBytes.first, 0x47);
        expect(segBytes.length, 188 * 3);

        // 3. Audio track with lyrics preserved
        final audioRec = await cache.downloadAndCacheMediaStream(
          sourceUuid: 'src-a',
          chapterUrl: '$baseUrl/track1.mp3',
          mediaType: MediaType.audio,
          streamUrl: '$baseUrl/track1.mp3',
          lyrics: '[00:01.00]Hello offline',
          followSystemProxy: false,
        );
        expect(audioRec.lyrics, '[00:01.00]Hello offline');

        final stats = await cache.getStats();
        expect(stats.cachedVideoEpisodes, 2);
        expect(stats.cachedAudioTracks, 1);
        expect(stats.totalCachedUnits, 3);

        // Missing parts and truncated direct files must not be counted or
        // played. Retrying an unchanged playlist only fetches failed parts.
        final hlsUrl = '$baseUrl/ep2.m3u8';
        final dir = segFile.parent.path;
        final otherSegment = File('$dir/seg_00001.ts');
        await otherSegment.delete();
        await File(mp4Rec.localPath).writeAsBytes([1]);
        await File(audioRec.localPath).delete();
        expect((await cache.getStats()).totalCachedUnits, 0);
        expect(await cache.listCachedMediaStreamUrls(
          sourceUuid: 'src-v',
          mediaType: MediaType.video,
          candidateUrls: ['$baseUrl/ep1.mp4', hlsUrl],
        ), isEmpty);
        expect(await cache.readCachedMediaStream(
          sourceUuid: 'src-v', chapterUrl: hlsUrl, mediaType: MediaType.video,
        ), isNull);
        Future<void> repair() async {
          await cache.downloadAndCacheMediaStream(
            sourceUuid: 'src-v',
            chapterUrl: hlsUrl,
            mediaType: MediaType.video,
            streamUrl: hlsUrl,
            followSystemProxy: false,
          );
        }
        failSecond = true;
        await expectLater(repair(), throwsA(isA<HttpException>()));
        expect((await cache.getStats()).cachedVideoEpisodes, 0);
        failSecond = false;
        await repair();
        expect(hits['/seg0.ts'], 1);
        expect(hits['/seg1.ts'], 3);
        expect(hits['/secret.key'], 1);
        expect((await cache.getStats()).cachedVideoEpisodes, 1);
        await File('$dir/key_0.bin').delete();
        await segFile.writeAsBytes([1]);
        expect((await cache.getStats()).cachedVideoEpisodes, 0);
        await repair();
        expect(hits['/secret.key'], 2);
        expect(hits['/seg0.ts'], 2);
        expect(hits['/seg1.ts'], 3);

        // 4. Selective single-episode removal leaves the other episode intact
        await cache.clearCachedChapters(
          sourceUuid: 'src-v',
          mediaType: MediaType.video,
          chapterUrls: ['$baseUrl/ep1.mp4'],
        );
        final remaining = await cache.listCachedMediaStreamUrls(
          sourceUuid: 'src-v',
          mediaType: MediaType.video,
          candidateUrls: ['$baseUrl/ep1.mp4', '$baseUrl/ep2.m3u8'],
        );
        expect(remaining, {'$baseUrl/ep2.m3u8'});
      }, _DirectHttpOverrides());
    });

    testWidgets('OnlineDetailPage exposes offline cache & custom episode picker for Video works', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late HttpServer server;
      late Directory tempDir;
      await tester.runAsync(() async {
        await HttpOverrides.runWithHttpOverrides(() async {
          server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          server.listen((req) async {
            req.response.headers.contentType = ContentType('video', 'mp4');
            req.response.add(Uint8List.fromList(List.filled(512, 0x55)));
            await req.response.close();
          });
          tempDir = await Directory.systemTemp.createTemp('mn_v5_vid_ui_');
        }, _DirectHttpOverrides());
      });
      addTearDown(() async {
        await server.close(force: true);
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final fakeService = _FakeVideoOnlineService(baseUrl);
      final diskCache = LocalOnlineOfflineCache(dataDirectoryPath: tempDir.path);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeService),
          onlineOfflineCacheServiceProvider.overrideWithValue(diskCache),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      final now = DateTime.utc(2026, 12, 6);
      final source = OnlineRuleSource(
        uuid: 'vid-src-1',
        name: 'Demo Video Source',
        mediaType: MediaType.video,
        baseUrl: baseUrl,
        createdAt: now,
        updatedAt: now,
      );
      final item = OnlineSearchResult(
        sourceUuid: 'vid-src-1',
        sourceName: 'Demo Video Source',
        mediaType: MediaType.video,
        title: '示例动画系列',
        detailUrl: '$baseUrl/work/1',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OnlineDetailPage(source: source, item: item),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Offline cache button is now available for Video works too!
      final cacheBtn = find.byKey(const Key('online_detail_offline_cache_btn'));
      expect(cacheBtn, findsOneWidget);
      await tester.tap(cacheBtn);
      await tester.pump(const Duration(milliseconds: 250));

      fakeService.failedChapterUrls.add('$baseUrl/ep3.mp4');
      // Download two episodes so the failure list can distinguish their results.
      await tester.tap(find.byKey(const Key('offline_chapter_pick_0')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('offline_chapter_pick_2')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('缓存所选 (2)'), findsOneWidget);

      await tester.runAsync(() async {
        await HttpOverrides.runWithHttpOverrides(() async {
          await tester.tap(find.byKey(const Key('online_cache_selected_btn')));
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }, _DirectHttpOverrides());
      });
      await tester.pump(const Duration(milliseconds: 250));

      expect(fakeService.resolvedChapterUrls, ['$baseUrl/ep1.mp4', '$baseUrl/ep3.mp4']);
      final failedBtn = find.byKey(const Key('online_detail_offline_failed_btn'));
      await tester.ensureVisible(failedBtn);
      await tester.tap(failedBtn);
      await tester.pumpAndSettle();
      final failedDialog = find.byType(ModernModalDialog);
      expect(find.descendant(of: failedDialog, matching: find.text('第3集')), findsOneWidget);
      expect(find.descendant(of: failedDialog, matching: find.text('第1集')), findsNothing);
      fakeService.failedChapterUrls.clear();
      await tester.runAsync(() async {
        await HttpOverrides.runWithHttpOverrides(() async {
          await tester.tap(find.text('重试失败项'));
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }, _DirectHttpOverrides());
      });
      await tester.pumpAndSettle();
      expect(fakeService.resolvedChapterUrls, ['$baseUrl/ep1.mp4', '$baseUrl/ep3.mp4', '$baseUrl/ep3.mp4']);
      expect(failedBtn, findsNothing);
      final cached = await tester.runAsync(
        () => diskCache.listCachedMediaStreamUrls(
          sourceUuid: 'vid-src-1',
          mediaType: MediaType.video,
          candidateUrls: ['$baseUrl/ep1.mp4', '$baseUrl/ep2.m3u8'],
        ),
      );
      expect(cached, {'$baseUrl/ep1.mp4'});

      // Clean up download controller state & unmount cleanly
      expect(
        container.read(onlineOfflineDownloadProvider).values.first.completedCount,
        1,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    test('deduplicates repeated chapter URLs to 1 and cancel() stops running state immediately', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_v5_book_dl_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final hangCompleter = Completer<OnlineBookChapterContent>();
      final fakeBookService = _FakeSlowBookService(hangCompleter);
      final diskCache = LocalOnlineOfflineCache(dataDirectoryPath: tempDir.path);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeBookService),
          onlineOfflineCacheServiceProvider.overrideWithValue(diskCache),
        ],
      );
      addTearDown(container.dispose);

      final now = DateTime.utc(2026, 12, 6);
      final source = OnlineRuleSource(
        uuid: 'book-src-1',
        name: 'Demo Book Source',
        mediaType: MediaType.book,
        baseUrl: 'https://example.invalid',
        createdAt: now,
        updatedAt: now,
      );
      const dupUrl = 'https://example.invalid/ch/1';
      final detail = OnlineWorkDetail(
        source: source,
        title: '示例长篇小说',
        detailUrl: 'https://example.invalid/book/1',
        chapters: const [
          OnlineChapter(index: 0, title: '最新：第一章', url: dupUrl),
          OnlineChapter(index: 1, title: '第一章', url: dupUrl),
        ],
      );

      final dlCtrl = container.read(onlineOfflineDownloadProvider.notifier);
      final future = dlCtrl.downloadChapters(
        detail: detail,
        chapters: detail.chapters,
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final key = OnlineOfflineDownloadController.workKeyFor(
        source.uuid,
        detail.detailUrl,
      );
      final running = container.read(onlineOfflineDownloadProvider)[key];
      expect(running, isNotNull);
      expect(running!.totalCount, 1); // Duplicate URL collapsed to 1!
      expect(running.isRunning, isTrue);

      // Cancel must immediately clear isRunning even while fetchBookChapter is blocked
      dlCtrl.cancel(key);
      final stopped = container.read(onlineOfflineDownloadProvider)[key]!;
      expect(stopped.isRunning, isFalse);
      expect(stopped.isCancelled, isTrue);

      hangCompleter.complete(
        const OnlineBookChapterContent(
          title: '第一章',
          paragraphs: ['第一章正文内容'],
        ),
      );
      await future;
      final afterResolve = container.read(onlineOfflineDownloadProvider)[key]!;
      expect(afterResolve.isRunning, isFalse);
      expect(afterResolve.isCancelled, isTrue);
    });
  });
}

class _FakeSlowBookService implements OnlineSourceService {
  _FakeSlowBookService(this._completer);
  final Completer<OnlineBookChapterContent> _completer;

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) =>
      _completer.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
