import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/online/download_center.dart';
import 'package:media_nook/application/online/download_metrics.dart';
import 'package:media_nook/application/online/online_download_controller.dart';
import 'package:media_nook/domain/entities/download_task.dart';
import 'package:media_nook/presentation/windows/pages/online/download_center_page.dart';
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

        var transferred = 0;
        // 1. Direct MP4 episode
        final mp4Rec = await cache.downloadAndCacheMediaStream(
          onBytes: (amount, _) => transferred += amount,
          sourceUuid: 'src-v',
          chapterUrl: '$baseUrl/ep1.mp4',
          mediaType: MediaType.video,
          streamUrl: '$baseUrl/ep1.mp4',
          followSystemProxy: false,
        );
        expect(mp4Rec.isHlsPlaylist, isFalse);
        expect(File(mp4Rec.localPath).existsSync(), isTrue);
        expect(mp4Rec.sizeBytes, 2048);
        expect(transferred, 2048);
        expect(
          await cache.taskBytes(
            DownloadTask(
              sourceUuid: 'src-v',
              detailUrl: 'work',
              title: 'Sample',
              mediaType: MediaType.video,
              chapters: [
                OnlineChapter(index: 0, title: 'One', url: '$baseUrl/ep1.mp4'),
              ],
              status: DownloadStatus.completed,
            ),
          ),
          greaterThanOrEqualTo(2048),
        );
        transferred = 0;

        // 2. HLS Master -> Media -> Key + Disguised TS stripping -> local index.m3u8
        final parts = <int>[];
        final hlsRec = await cache.downloadAndCacheMediaStream(
          onParts: (done, total) => parts.add(total - done),
          onBytes: (amount, _) => transferred += amount,
          sourceUuid: 'src-v',
          chapterUrl: '$baseUrl/ep2.m3u8',
          mediaType: MediaType.video,
          streamUrl: '$baseUrl/ep2.m3u8',
          followSystemProxy: false,
        );
        expect(hlsRec.isHlsPlaylist, isTrue);
        expect(parts.last, 0);
        expect(transferred, greaterThan(0));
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

      // The controller publishes progress before the journal reaches disk.
      // Wait for the actual persisted result in the same real I/O zone as the tap.
      Future<DownloadTask?> tapAndWaitForSave(
        Finder button,
        DownloadStatus status,
      ) {
        return tester.runAsync(() async {
          return HttpOverrides.runWithHttpOverrides(() async {
            await tester.tap(button);
            final key = '${source.uuid}::${item.detailUrl}';
            final timer = Stopwatch()..start();
            while (true) {
              final saved = await diskCache.loadTask(key);
              if (saved != null && saved.status == status) return saved;
              if (timer.elapsed >= const Duration(seconds: 10)) {
                fail('Expected $status on disk, last observed ${saved?.status}');
              }
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
          }, _DirectHttpOverrides());
        });
      }

      final failed = await tapAndWaitForSave(
        find.byKey(const Key('online_cache_selected_btn')),
        DownloadStatus.failed,
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(fakeService.resolvedChapterUrls, ['$baseUrl/ep1.mp4', '$baseUrl/ep3.mp4']);
      expect(failed!.failures, {'$baseUrl/ep3.mp4': 'invalid'});
      final failedBtn = find.byKey(const Key('online_detail_offline_failed_btn'));
      await tester.ensureVisible(failedBtn);
      await tester.tap(failedBtn);
      await tester.pumpAndSettle();
      final failedDialog = find.byType(ModernModalDialog);
      expect(find.descendant(of: failedDialog, matching: find.text('第3集')), findsOneWidget);
      expect(find.descendant(of: failedDialog, matching: find.text('第1集')), findsNothing);
      fakeService.failedChapterUrls.clear();
      final retried = await tapAndWaitForSave(
        find.text('重试失败项'),
        DownloadStatus.completed,
      );
      await tester.pumpAndSettle();
      expect(fakeService.resolvedChapterUrls, ['$baseUrl/ep1.mp4', '$baseUrl/ep3.mp4', '$baseUrl/ep3.mp4']);
      expect(failedBtn, findsNothing);
      expect(retried!.failures, isEmpty);
      final cached = await tester.runAsync(
        () => diskCache.listCachedMediaStreamUrls(
          sourceUuid: 'vid-src-1',
          mediaType: MediaType.video,
          candidateUrls: ['$baseUrl/ep1.mp4', '$baseUrl/ep2.m3u8'],
        ),
      );
      expect(cached, {'$baseUrl/ep1.mp4'});
      final directory = await tester.runAsync(() =>
          container.read(downloadCenterProvider.notifier).offlineDetail(
            sourceUuid: source.uuid, detailUrl: item.detailUrl, mediaType: MediaType.video,
          ));
      expect(directory!.chapters.map((c) => c.index), [0,2]);
      expect(directory.totalChapters, 3);
      expect(directory.source.enabled, isFalse);

        // Clean up download controller state & unmount cleanly
        expect(
          container
              .read(onlineOfflineDownloadProvider)
              .values
              .first
              .completedCount,
          1,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
    );

    test('pause, resume, retry and remove validate persisted selections against disk', () async {
      final dir = await Directory.systemTemp.createTemp('mn_tasks_');
      addTearDown(() => dir.delete(recursive: true));
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final cache = LocalOnlineOfflineCache(dataDirectoryPath: dir.path);
      final blocked = Completer<OnlineBookChapterContent>();
      final service = _FakeSlowBookService(blocked);
      ProviderContainer open() => ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(service),
          onlineOfflineCacheServiceProvider.overrideWithValue(cache),
        ],
      );
      final first = open();
      final source = await first
          .read(onlineSourceRepositoryProvider)
          .upsertSource(
            OnlineRuleSource(
              uuid: 'src',
              name: 'Sample',
              baseUrl: 'https://example.invalid',
              mediaType: MediaType.book,
            ),
          );
      const a = OnlineChapter(
        index: 0,
        title: 'One',
        url: 'https://example.invalid/one',
      );
      const b = OnlineChapter(
        index: 1,
        title: 'Two',
        url: 'https://example.invalid/two',
      );
      final detail = OnlineWorkDetail(
        source: source,
        title: 'Sample',
        detailUrl: 'https://example.invalid/book',
        chapters: const [a, b],
      );
      final key = OnlineOfflineDownloadController.workKeyFor(
        source.uuid,
        detail.detailUrl,
      );
      final controller = first.read(onlineOfflineDownloadProvider.notifier);
      final request = controller.downloadChapters(
        detail: detail,
        chapters: detail.chapters,
      );
      await service.started.future;
      await controller.pause(key);
      expect((await cache.loadTask(key))!.status, DownloadStatus.paused);
      blocked.complete(
        const OnlineBookChapterContent(title: 'Sample', paragraphs: ['text']),
      );
      expect((await request).isCancelled, isTrue);
      first.dispose();

      final second = open();
      addTearDown(second.dispose);
      await second.read(restoreDownloadsProvider.future);
      final center = second.read(downloadCenterProvider.notifier);
      final resumed = second.read(onlineOfflineDownloadProvider.notifier);
      DownloadRecord read() => second.read(downloadCenterProvider)[key]!;
      expect(read().task.status, DownloadStatus.paused);
      expect(read().cached, isEmpty);
      final task = read().task;
      expect((await center.sourceFor(task))!.uuid, source.uuid);
      final subset = await resumed.downloadChapters(
        detail: detail,
        chapters: [a],
      );
      expect(subset.failedCount, 0);
      expect(read().task.status, DownloadStatus.paused);
      expect(read().cached, {a.url});
      expect((await cache.loadTask(key))!.status, DownloadStatus.paused);
      final broken = await dir
          .list(recursive: true)
          .where((f) => f is File && f.path.endsWith('.json'))
          .single;
      await (broken as File).writeAsString('{');
      expect((await cache.getStats()).cachedBookChapters, 0);
      expect(
        await cache.listCachedBookChapterUrls(
          sourceUuid: source.uuid,
          candidateUrls: [a.url],
        ),
        isEmpty,
      );
      final repaired = await resumed.downloadChapters(
        detail: detail,
        chapters: task.chapters,
      );
      expect(repaired.skippedAlreadyCached, 0);
      expect(read().task.status, DownloadStatus.completed);
      expect(read().cached, {a.url, b.url});

      await cache.clearCachedChapters(
        sourceUuid: source.uuid,
        mediaType: MediaType.book,
        chapterUrls: [b.url],
      );
      final third = open();
      addTearDown(third.dispose);
      await third.read(restoreDownloadsProvider.future);
      expect(
        third.read(downloadCenterProvider)[key]!.task.status,
        DownloadStatus.failed,
      );
      final retry = await resumed.downloadChapters(
        detail: detail,
        chapters: task.chapters,
      );
      expect(retry.skippedAlreadyCached, 1);
      await resumed.clearSelectedChapters(detail: detail, chapters: [b]);
      expect((await cache.loadTask(key))!.chapters.single.url, a.url);
      await second
          .read(onlineSourceRepositoryProvider)
          .softDeleteSource(source.uuid);
      expect(await center.sourceFor(task), isNull);
      await resumed.clearWorkCache(detail);
      expect(await cache.loadTasks(), isEmpty);
      expect(second.read(downloadCenterProvider), isEmpty);
    });

    test(
      'cache ahead only downloads following chapters from enabled sources',
      () async {
        final dir = await Directory.systemTemp.createTemp('mn_auto_');
        addTearDown(() => dir.delete(recursive: true));
        final cache = LocalOnlineOfflineCache(dataDirectoryPath: dir.path);
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final content = Completer<OnlineBookChapterContent>()
          ..complete(
            const OnlineBookChapterContent(
              title: 'Chapter',
              paragraphs: ['Text'],
            ),
          );
        final service = _FakeSlowBookService(content);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(service),
            onlineOfflineCacheServiceProvider.overrideWithValue(cache),
          ],
        );
        addTearDown(container.dispose);
        final repo = container.read(onlineSourceRepositoryProvider);
        final source = await repo.upsertSource(
          const OnlineRuleSource(
            uuid: 'src',
            name: 'Example',
            baseUrl: 'https://example.invalid',
            mediaType: MediaType.book,
          ),
        );
        final detail = OnlineWorkDetail(
          source: source,
          title: 'Example',
          detailUrl: 'work',
          chapters: List.generate(
            4,
            (i) => OnlineChapter(index: i, title: '$i', url: 'chapter$i'),
          ),
        );
        final controller = container.read(
          onlineOfflineDownloadProvider.notifier,
        );
        await controller.cacheAhead(detail, 0);
        expect(service.calls, 0);
        await container
            .read(mediaPreferencesProvider)
            .put(cacheAheadKey(detail), 1);
        await controller.cacheAhead(detail, 0);
        expect(service.calls, 1);
        final job = (await cache.loadTasks()).single;
        expect(job.chapters.single.url, 'chapter1');
        expect(job.status, DownloadStatus.completed);
        await controller.cacheAhead(detail, 0);
        expect(service.calls, 1);
        await cache.saveTask(job.withStatus(DownloadStatus.paused));
        container.invalidate(downloadCenterProvider);
        await controller.cacheAhead(detail, 1);
        expect(service.calls, 1);
        await cache.saveTask(job);
        await repo.upsertSource(source.copyWith(enabled: false));
        await controller.cacheAhead(detail, 1);
        expect(service.calls, 1);
      },
    );

    test(
      'priority takes the next slot and batch pause skips the rest of the queue',
      () async {
        final dir = await Directory.systemTemp.createTemp('mn_queue_');
        addTearDown(() => dir.delete(recursive: true));
        final cache = LocalOnlineOfflineCache(dataDirectoryPath: dir.path);
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final blocked = Completer<OnlineBookChapterContent>();
        final service = _FakeSlowBookService(blocked);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(service),
            onlineOfflineCacheServiceProvider.overrideWithValue(cache),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(
          onlineOfflineDownloadProvider.notifier,
        );
        final source = OnlineRuleSource(
          uuid: 'src',
          name: 'Demo',
          baseUrl: 'https://example.invalid',
          mediaType: MediaType.book,
        );
        final jobs = <Future<OnlineOfflineDownloadProgress>>[];
        for (var i = 0; i < 5; i++) {
          final detail = OnlineWorkDetail(
            source: source,
            detailUrl: 'work$i',
            title: 'Book $i',
            chapters: [
              OnlineChapter(
                index: 0,
                title: 'First',
                url: 'https://example.invalid/$i',
              ),
            ],
          );
          jobs.add(
            controller.downloadChapters(
              detail: detail,
              chapters: detail.chapters,
            ),
          );
        }
        await service.thirdStarted.future;
        expect(service.calls, 3);
        expect(container.read(onlineOfflineDownloadProvider)['src::work4']!.queued,isTrue);
        controller.promote('src::work4');
        expect(container.read(onlineOfflineDownloadProvider)['src::work4']!.priority,isTrue);
        await controller.pause('src::work0');
        expect(await service.fourthStarted.future.timeout(const Duration(seconds:5)),'https://example.invalid/4');
        await Future.wait([
          for (var i = 0; i < 5; i++) controller.pause('src::work$i'),
        ]);
        blocked.complete(
          const OnlineBookChapterContent(title: 'One', paragraphs: ['text']),
        );
        expect(
          (await Future.wait(jobs)).every((job) => job.isCancelled),
          isTrue,
        );
        expect(service.calls, 4);
        final saved = await cache.loadTasks();
        expect(saved, hasLength(5));
        expect(
          saved.every((task) => task.status == DownloadStatus.paused),
          isTrue,
        );
      },
    );

    testWidgets(
      'download center restores interrupted work as paused and filters a narrow list',
      (tester) async {
        tester.view.physicalSize = const Size(432, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final dir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('mn_center_'),
        ))!;
        addTearDown(() => dir.delete(recursive: true));
        final cache = LocalOnlineOfflineCache(dataDirectoryPath: dir.path);
        final container = ProviderContainer(
          overrides: [
            onlineOfflineCacheServiceProvider.overrideWithValue(cache),
            downloadStorageProvider.overrideWith(
              (ref) async => (used: 2048, free: 4096),
            ),
          ],
        );
        addTearDown(container.dispose);
        const task = DownloadTask(
          sourceUuid: 'src',
          detailUrl: 'work',
          title: '示例任务',
          mediaType: MediaType.comic,
          chapters: [OnlineChapter(index: 0, title: 'One', url: 'chapter')],
          status: DownloadStatus.active,
        );
        await tester.runAsync(() async {
          await cache.saveTask(task);
          await container.read(restoreDownloadsProvider.future);
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('zh'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: DownloadCenterPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('示例任务'), findsOneWidget);
        expect(find.text('全部恢复'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('download_search')),
          'nothing',
        );
        await tester.pumpAndSettle();
        expect(find.text('示例任务'), findsNothing);
        await tester.enterText(find.byKey(const Key('download_search')), 'one');
        await tester.pumpAndSettle();
        expect(find.text('示例任务'), findsOneWidget);
        expect(find.textContaining('可用空间'), findsOneWidget);
        await tester.tap(find.text('失败  0'));
        await tester.pumpAndSettle();
        expect(find.text('此分类暂无任务'), findsOneWidget);
        await tester.tap(find.text('已暂停  1'));
        await tester.pumpAndSettle();
        expect(find.text('示例任务'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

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
      expect(await dlCtrl.clearTypes({MediaType.book}), isFalse);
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
  final started = Completer<void>();
  final thirdStarted = Completer<void>();
  final fourthStarted = Completer<String>();
  int calls = 0;

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) {
    if (!started.isCompleted) started.complete();
    if (++calls == 3) thirdStarted.complete();
    if (calls == 4) fourthStarted.complete(chapter.url);
    return _completer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
