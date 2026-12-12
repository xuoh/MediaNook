import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/online/online_chapter_cache.dart';
import 'package:media_nook/application/online/online_download_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/webdav_sync_client.dart';
import 'package:media_nook/data/parsers/lrc_parser.dart';
import 'package:media_nook/data/parsers/pdf_speech_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/local_online_offline_cache.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/datasources/webdav_sync_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reading_progress.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';
import 'package:media_nook/domain/repositories/repositories.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_now_playing_page.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/pdf_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';
import 'package:path/path.dart' as p;

class _DirectHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}

class _FakeOnlineSourceService implements OnlineSourceService {
  bool offline = false;
  int bookFetchCount = 0;
  int comicPageListFetchCount = 0;
  int imageFetchCount = 0;
  String? missingImage;

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    bookFetchCount++;
    if (offline) {
      throw const SocketException('Network offline');
    }
    return OnlineBookChapterContent(
      title: chapter.title,
      paragraphs: ['Paragraph 1 of ${chapter.title}', 'Paragraph 2 of ${chapter.title}'],
    );
  }

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    comicPageListFetchCount++;
    if (offline) {
      throw const SocketException('Network offline');
    }
    return OnlineComicChapterPages(
      title: chapter.title,
      imageUrls: [
        'https://img.example.invalid/${chapter.index}/01.png',
        'https://img.example.invalid/${chapter.index}/02.png',
      ],
      headers: const {'Referer': 'https://comic.example.invalid/'},
    );
  }

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async {
    imageFetchCount++;
    if (url == missingImage) return null;
    if (offline) {
      throw const SocketException('Network offline');
    }
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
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
  }) =>
      throw UnimplementedError();

  @override
  Future<List<OnlineRuleSource>> fetchSourcesFromUrl({
    required String url,
    String? httpProxy,
  }) async =>
      const [];

  @override
  Future<String?> fetchText({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      null;

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) =>
      throw UnimplementedError();

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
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
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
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
}

class _InMemoryByteSource implements RandomAccessByteSource {
  _InMemoryByteSource(this._bytes);
  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Future<Uint8List> readRange(int offset, int count) async {
    if (offset >= _bytes.length) return Uint8List(0);
    final end = (offset + count).clamp(0, _bytes.length);
    return Uint8List.sublistView(_bytes, offset, end);
  }

  @override
  Future<void> close() async {}
}

class _NoopProgressRepo implements ReadingProgressRepository {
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

class _FakeMediaFileSource implements MediaFileSource {
  _FakeMediaFileSource(this._bytes);
  final Uint8List _bytes;

  @override
  Future<bool> exists(String sourceRoot, String relativePath) async => true;

  @override
  Future<MediaFsStat> stat(String sourceRoot, String relativePath) async =>
      MediaFsStat(
        exists: true,
        isDirectory: false,
        size: _bytes.length,
        modifiedAt: DateTime.utc(2026, 12, 6),
      );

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
      _InMemoryByteSource(_bytes);

  @override
  Future<Uint8List> readAllBytes(String sourceRoot, String relativePath) async =>
      _bytes;

  @override
  String resolveNativePath(String sourceRoot, String relativePath) =>
      p.join(sourceRoot, relativePath);
}

class _LoopbackWebDavServer {
  _LoopbackWebDavServer._(this._server, this.username, this.password);

  final HttpServer _server;
  final String username;
  final String password;
  final Set<String> directories = {'/'};
  final Map<String, Uint8List> files = {};
  int revision = 0;
  int conflicts = 0;
  bool injectBookmarkOnPut = false;
  bool sendEtag = true;
  bool locked = false;
  String get etag => '"$revision"';

  String get baseUrl => 'http://127.0.0.1:${_server.port}/dav';

  static Future<_LoopbackWebDavServer> start({
    String username = 'demo-user',
    String password = 'demo-app-password',
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final wrapper = _LoopbackWebDavServer._(server, username, password);
    server.listen(wrapper._handle);
    return wrapper;
  }

  Future<void> close() => _server.close(force: true);

  String _normPath(String raw) {
    final trimmed = raw.endsWith('/') && raw.length > 1
        ? raw.substring(0, raw.length - 1)
        : raw;
    return trimmed.isEmpty ? '/' : trimmed;
  }

  Future<void> _handle(HttpRequest req) async {
    final expectedAuth =
        'Basic ${base64Encode(utf8.encode('$username:$password'))}';
    if (req.headers.value(HttpHeaders.authorizationHeader) != expectedAuth) {
      req.response.statusCode = HttpStatus.unauthorized;
      await req.response.close();
      return;
    }

    final path = _normPath(req.uri.path);
    switch (req.method.toUpperCase()) {
      case 'PROPFIND':
      case 'OPTIONS':
        req.response.statusCode = 207;
        req.response.write('<multistatus/>');
        await req.response.close();
        return;
      case 'MKCOL':
        if (directories.contains(path)) {
          req.response.statusCode = 405;
        } else {
          directories.add(path);
          req.response.statusCode = 201;
        }
        await req.response.close();
        return;
      case 'GET':
        final payload = files[path];
        if (payload == null) {
          req.response.statusCode = 404;
        } else {
          req.response.statusCode = 200;
          if (sendEtag) req.response.headers.set('ETag', etag);
          req.response.add(payload);
        }
        await req.response.close();
        return;
      case 'LOCK':
        expect(locked, isFalse);
        locked = true;
        req.response.headers.set('Lock-Token', '<urn:uuid:test-lock>');
        await req.response.close();
        return;
      case 'UNLOCK':
        expect(req.headers.value('Lock-Token'), '<urn:uuid:test-lock>');
        locked = false;
        await req.response.close();
        return;
      case 'PUT':
        final chunks = await req.fold<BytesBuilder>(
          BytesBuilder(copy: false),
          (b, data) => b..add(data),
        );
        if (injectBookmarkOnPut) {
          injectBookmarkOnPut = false;
          final snapshot =
              jsonDecode(utf8.decode(files[path]!)) as Map<String, dynamic>;
          final notes = snapshot['bookmarks'] as List;
          notes.add({
            ...notes.first as Map,
            'uuid': 'concurrent-note',
            'title': 'Concurrent note',
          });
          files[path] = Uint8List.fromList(utf8.encode(jsonEncode(snapshot)));
          revision++;
        }
        final matches = files.containsKey(path)
            ? (locked
                  ? req.headers.value('If') == '(<urn:uuid:test-lock>)'
                  : req.headers.value('If-Match') == etag)
            : req.headers.value('If-None-Match') == '*';
        if (!matches) {
          conflicts++;
          req.response.statusCode = 412;
          await req.response.close();
          return;
        }
        files[path] = chunks.takeBytes();
        revision++;
        req.response.statusCode = 201;
        await req.response.close();
        return;
      default:
        req.response.statusCode = 405;
        await req.response.close();
        return;
    }
  }
}

OnlineRuleSource _makeRuleSource(String uuid, MediaType type) {
  final now = DateTime.utc(2026, 12, 6);
  return OnlineRuleSource(
    uuid: uuid,
    name: 'Demo Source',
    mediaType: type,
    baseUrl: 'https://source.example.invalid',
    createdAt: now,
    updatedAt: now,
  );
}

MediaItemWithProgress _dummyVideoEntry() {
  final now = DateTime.utc(2026, 12, 6);
  return MediaItemWithProgress(
    sourceRootPath: r'C:\ExampleVideos',
    item: MediaItem(
      uuid: 'video-pip-demo',
      sourceUuid: 'src-videos',
      mediaType: MediaType.video,
      subType: MediaSubType.videoCollection,
      title: '示例剧集 Beta',
      relativePath: 'SeriesBeta',
      fileSize: 2048,
      fileModifiedAt: now,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

MediaItemWithProgress _dummyPdfEntry() {
  final now = DateTime.utc(2026, 12, 6);
  return MediaItemWithProgress(
    sourceRootPath: r'C:\ExampleBooks',
    item: MediaItem(
      uuid: 'pdf-tts-demo',
      sourceUuid: 'src-books',
      mediaType: MediaType.book,
      subType: MediaSubType.pdf,
      title: '示例文档手册',
      relativePath: 'Manual.pdf',
      fileSize: 1024,
      fileModifiedAt: now,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('v4.13.0 (1): Online Persistent Offline Cache & Batch Download', () {
    test(
      'batch downloads online book & comic chapters, skips cached, serves offline with 0 network calls, and clears cleanly',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('mn_offline_cache_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final diskCache = LocalOnlineOfflineCache(
          dataDirectoryPath: tempDir.path,
        );
        final fakeService = _FakeOnlineSourceService();

        final container = ProviderContainer(
          overrides: [
            onlineOfflineCacheServiceProvider.overrideWithValue(diskCache),
            onlineSourceServiceProvider.overrideWithValue(fakeService),
          ],
        );
        addTearDown(container.dispose);

        final bookSource = _makeRuleSource('src-book-1', MediaType.book);
        final bookChapters = [
          for (var i = 0; i < 4; i++)
            OnlineChapter(
              index: i,
              title: 'Chapter ${i + 1}',
              url: 'https://book.example.invalid/ch/${i + 1}',
            ),
        ];
        final bookDetail = OnlineWorkDetail(
          source: bookSource,
          title: '示例连载小说',
          detailUrl: 'https://book.example.invalid/work/alpha',
          chapters: bookChapters,
        );

        final dlCtrl = container.read(onlineOfflineDownloadProvider.notifier);
        final res1 = await dlCtrl.downloadChapters(
          detail: bookDetail,
          chapters: bookChapters,
        );
        expect(res1.isRunning, isFalse);
        expect(res1.completedCount, 4);
        expect(res1.failedCount, 0);
        expect(res1.skippedAlreadyCached, 0);
        expect(fakeService.bookFetchCount, 4);

        // Second run skips all 4 already-cached chapters without touching network.
        final res2 = await dlCtrl.downloadChapters(
          detail: bookDetail,
          chapters: bookChapters,
        );
        expect(res2.completedCount, 4);
        expect(res2.skippedAlreadyCached, 4);
        expect(fakeService.bookFetchCount, 4);

        // Fresh prefetch cache + offline service reads all 4 chapters purely from disk!
        fakeService.offline = true;
        final freshDiskCache = LocalOnlineOfflineCache(
          dataDirectoryPath: tempDir.path,
        );
        final coldPrefetch = OnlineChapterPrefetchCache(
          service: fakeService,
          diskCache: freshDiskCache,
        );
        for (final ch in bookChapters) {
          final loaded = await coldPrefetch.getOrFetchBookChapter(
            source: bookSource,
            chapter: ch,
          );
          expect(loaded.title, ch.title);
          expect(loaded.paragraphs.first, contains(ch.title));
        }
        expect(fakeService.bookFetchCount, 4);

        // Comic batch download (2 chapters × 2 images each).
        fakeService.offline = false;
        final comicSource = _makeRuleSource('src-comic-1', MediaType.comic);
        final comicChapters = [
          for (var i = 0; i < 2; i++)
            OnlineChapter(
              index: i,
              title: 'Episode ${i + 1}',
              url: 'https://comic.example.invalid/ep/${i + 1}',
            ),
        ];
        final comicDetail = OnlineWorkDetail(
          source: comicSource,
          title: '示例连载画集',
          detailUrl: 'https://comic.example.invalid/work/beta',
          chapters: comicChapters,
        );
        fakeService.missingImage = 'https://img.example.invalid/0/02.png';
        final partial = await dlCtrl.downloadChapters(
          detail: comicDetail, chapters: [comicChapters.first],
        );
        expect(partial.completedCount, 0);
        expect(partial.failedCount, 1);
        expect(partial.cachedPages, 1);
        expect(partial.totalPages, 2);
        expect((await freshDiskCache.getStats()).cachedComicChapters, 0);
        expect(await freshDiskCache.listCachedComicChapterUrls(
          sourceUuid: comicSource.uuid, candidateUrls: [comicChapters.first.url],
        ), isEmpty);
        // Reopening the app must restore failures with current chapter
        // metadata, even though no previous download job exists in memory.
        ProviderContainer restarted() {
          final next = ProviderContainer(overrides: [
            onlineOfflineCacheServiceProvider.overrideWithValue(freshDiskCache),
            onlineSourceServiceProvider.overrideWithValue(fakeService),
          ]);
          addTearDown(next.dispose);
          return next;
        }
        final key = OnlineOfflineDownloadController.workKeyFor(
          comicSource.uuid, comicDetail.detailUrl,
        );
        final second = restarted();
        final restored = second.read(onlineOfflineDownloadProvider.notifier);
        await restored.restoreFailures(comicDetail);
        expect(second.read(onlineOfflineDownloadProvider)[key]!.failedChapters,
            [comicChapters.first]);
        await restored.restoreFailures(bookDetail);
        expect(second.read(onlineOfflineDownloadProvider).length, 1);
        fakeService.missingImage = null;
        final comicRes = await restored.downloadChapters(
          detail: comicDetail,
          chapters: comicChapters,
        );
        expect(comicRes.completedCount, 2);
        expect(comicRes.failedCount, 0);
        final third = restarted();
        await third.read(onlineOfflineDownloadProvider.notifier).restoreFailures(comicDetail);
        expect(third.read(onlineOfflineDownloadProvider), isEmpty);
        await freshDiskCache.setChapterFailure(comicDetail, comicChapters.first, failed: true);
        expect(await freshDiskCache.failedChapters(comicDetail), hasLength(1));
        await freshDiskCache.clearFailures(comicDetail);
        expect(await freshDiskCache.failedChapters(comicDetail), isEmpty);
        expect(fakeService.comicPageListFetchCount, 3);
        expect(fakeService.imageFetchCount, 5);

        // Verify comic chapters & images load purely from disk while offline.
        fakeService.offline = true;
        final cachedPages = await coldPrefetch.getOrFetchComicChapter(
          source: comicSource,
          chapter: comicChapters.first,
        );
        expect(cachedPages.imageUrls.length, 2);
        final cachedImg = await coldPrefetch.getOrFetchComicImage(
          url: cachedPages.imageUrls.first,
          headers: cachedPages.headers,
        );
        expect(cachedImg!.take(4), [137, 80, 78, 71]);
        expect(fakeService.comicPageListFetchCount, 3);
        expect(fakeService.imageFetchCount, 5);

        final statsBefore = await freshDiskCache.getStats();
        expect(statsBefore.cachedBookChapters, 4);
        expect(statsBefore.cachedComicChapters, 2);
        expect(statsBefore.cachedComicImages, 4);
        expect(statsBefore.totalBytes, greaterThan(0));

        final damaged = await tempDir.list(recursive:true)
            .firstWhere((f) => f is File && f.path.endsWith('.bin'));
        await (damaged as File).writeAsString('<html>not an image</html>');
        expect((await freshDiskCache.getStats()).cachedComicChapters,1);
        fakeService.offline = false;
        final repair = await restored.downloadChapters(detail:comicDetail,chapters:comicChapters);
        expect(repair.skippedAlreadyCached,1);
        expect(fakeService.imageFetchCount,6);
        expect((await freshDiskCache.getStats()).cachedComicChapters,2);
        await expectLater(freshDiskCache.writeComicImage('bad', Uint8List.fromList([1,2,3])), throwsFormatException);

        // Type cleanup drops selected files and journal entries only.
        expect(statsBefore.bytesByType[MediaType.book], greaterThan(0));
        expect(statsBefore.bytesByType[MediaType.comic], greaterThan(0));
        expect(statsBefore.bytesByType.values.reduce((a,b) => a+b), statsBefore.totalBytes);
        expect(await restored.clearTypes({MediaType.comic}), isTrue);
        expect((await freshDiskCache.loadTasks()).map((t) => t.mediaType), [MediaType.book]);
        expect((await freshDiskCache.getStats()).cachedComicImages, 0);
        expect(await freshDiskCache.readBookChapter(sourceUuid:bookSource.uuid,
            chapterUrl:bookChapters.first.url), isNotNull);
        await restored.downloadChapters(detail: comicDetail, chapters: comicChapters);
        // Clear only the comic work cache; book chapters remain intact.
        await dlCtrl.clearWorkCache(comicDetail);
        final statsMid = await freshDiskCache.getStats();
        expect(statsMid.cachedBookChapters, 4);
        expect(statsMid.cachedComicChapters, 0);
        expect(statsMid.cachedComicImages, 0);

        await freshDiskCache.clearAll();
        final statsAfter = await freshDiskCache.getStats();
        expect(statsAfter.isEmpty, isTrue);
      },
    );
  });

  group('v4.13.0 (2): WebDAV Smart Cloud Sync & DPAPI / Backup Security', () {
    test('WebDAV merges episode checkpoints by work and path across devices', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await _LoopbackWebDavServer.start();
        addTearDown(server.close);
        final a = AppDatabase.inMemory();
        final b = AppDatabase.inMemory();
        addTearDown(a.close);
        addTearDown(b.close);
        for (final (db, pc) in [(a, 'A'), (b, 'B')]) {
          final src = await DriftMediaSourceRepository(db).addSource(
            name: 'Videos',
            rootPath: '$pc:/Videos',
            mediaType: MediaType.video,
          );
          await db.into(db.mediaItemsTable).insert(MediaItemsTableCompanion.insert(
            uuid: pc,
            sourceUuid: src.uuid,
            mediaType: MediaType.video.value,
            subType: MediaSubType.videoCollection.value,
            title: 'Series',
            relativePath: 'Series',
            fileModifiedAt: 1,
            createdAt: 1,
            updatedAt: 1,
          ));
          for (final ep in [1, 2]) {
            await db.into(db.mediaChaptersTable).insert(MediaChaptersTableCompanion.insert(
              uuid: '$pc-$ep',
              mediaItemUuid: pc,
              title: 'Episode $ep',
              relativePath: 'Series/S01E0$ep.mkv',
              containerType: ChapterContainerType.videoFile.value,
              fileModifiedAt: 1,
              createdAt: 1,
              updatedAt: 1,
            ));
            // A has the newer first episode, B the newer second one.
            final newer = (pc == 'A') == (ep == 1);
            await db.into(db.chapterReadingProgressTable).insert(
              ChapterReadingProgressTableCompanion.insert(
                uuid: 'cp-$pc-$ep',
                mediaItemUuid: pc,
                chapterUuid: '$pc-$ep',
                locatorJson: Value(jsonEncode({
                  'positionMs': newer ? ep * 42000 : 10000,
                  'durationMs': 100000,
                })),
                lastReadAt: newer ? 200 : 100,
                createdAt: 1,
                updatedAt: newer ? 200 : 100,
              ),
            );
          }
        }
        final goodCfg = WebDavSyncSettings(
          enabled: true,
          serverUrl: server.baseUrl,
          username: server.username,
          password: server.password,
          remoteDir: '/MediaNook/Sync',
        );

        Future<WebDavSyncResult> sync(AppDatabase db) =>
            HttpWebDavSyncClient(db: db).syncNow(goodCfg, followSystemProxy: false);
        expect((await sync(a)).pushedToRemote, 2);
        final result = await sync(b);
        expect(result.appliedFromRemote, 1);
        expect(result.pushedToRemote, 1);
        expect((await sync(a)).appliedFromRemote, 1);
        for (final db in [a, b]) {
          final rows = await db.select(db.chapterReadingProgressTable).get();
          expect(rows, hasLength(2));
          expect(rows.map((r) => r.lastReadAt), [200, 200]);
          for (final row in rows) {
            final ep = int.parse(row.chapterUuid.split('-').last);
            expect(jsonDecode(row.locatorJson!)['positionMs'], ep * 42000);
          }
          expect(rows.every((r) => r.chapterUuid.startsWith(r.mediaItemUuid)), isTrue);
        }
        final repeat = await sync(b);
        expect(repeat.appliedFromRemote, 0);
        expect(repeat.pushedToRemote, 0);
        await DriftMediaLibraryRepository(a).clearRecentHistory(mediaItemUuid: 'A');
        await sync(a);
        await sync(b);
        expect(await DriftReadingProgressRepository(b).getChapterProgress('B', 'B-1'), isNull);
        expect((await sync(b)).pushedToRemote, 0);
      }, _DirectHttpOverrides());
    });

    test('syncs duplicate relative paths independently and preserves ambiguous v1 rows', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await _LoopbackWebDavServer.start();
        addTearDown(server.close);
        final a = AppDatabase.inMemory();
        final b = AppDatabase.inMemory();
        addTearDown(a.close);
        addTearDown(b.close);
        for (final (db, pc) in [(a, 'A'), (b, 'B')]) {
          for (final shelf in ['East', 'West']) {
            final src = await DriftMediaSourceRepository(db).addSource(
              name: shelf,
              rootPath: 'C:/$pc/$shelf',
              mediaType: MediaType.book,
            );
            await db
                .into(db.mediaItemsTable)
                .insert(
                  MediaItemsTableCompanion.insert(
                    uuid: '$pc-$shelf',
                    sourceUuid: src.uuid,
                    mediaType: 'book',
                    subType: 'epub',
                    title: shelf,
                    relativePath: 'novels/series.epub',
                    fileModifiedAt: 1,
                    createdAt: 1,
                    updatedAt: 1,
                  ),
                );
            if (pc == 'A') {
              await DriftReadingProgressRepository(db).saveProgress(
                mediaItemUuid: '$pc-$shelf',
                pageIndex: shelf == 'East' ? 3 : 8,
                totalPages: 10,
                scrollFraction: 0,
                progressRatio: 0,
              );
            }
          }
        }
        final goodCfg = WebDavSyncSettings(
          enabled: true,
          serverUrl: server.baseUrl,
          username: server.username,
          password: server.password,
          remoteDir: '/MediaNook/Sync',
        );

        await HttpWebDavSyncClient(db: a)
            .syncNow(goodCfg, followSystemProxy: false);
        final path = server.files.keys.single;
        final snapshot = jsonDecode(
          utf8.decode(server.files[path]!),
        ) as Map<String, dynamic>;
        final rows = snapshot['readingProgress'] as List;
        expect(rows, hasLength(2));
        rows.add({
          'uuid': 'v1-progress',
          'mediaType': 'book',
          'relativePath': 'novels/series.epub',
          'updatedAtMs': DateTime.now().millisecondsSinceEpoch + 10000,
          'pageIndex': 99,
        });
        server.files[path] = Uint8List.fromList(
          utf8.encode(jsonEncode(snapshot)),
        );
        final sync = await HttpWebDavSyncClient(db: b)
            .syncNow(goodCfg, followSystemProxy: false);
        expect(sync.unresolved, 1);
        final progress = DriftReadingProgressRepository(b);
        expect((await progress.getProgress('B-East'))?.pageIndex, 3);
        expect((await progress.getProgress('B-West'))?.pageIndex, 8);
        await DriftBookmarkRepository(b)
            .addBookmark(mediaItemUuid: 'B-West', title: 'Note', pageIndex: 8);
        await HttpWebDavSyncClient(db: b)
            .syncNow(goodCfg, followSystemProxy: false);
        final stored = jsonDecode(utf8.decode(server.files[path]!)) as Map;
        expect(
          (stored['readingProgress'] as List).map((r) => r['pageIndex']),
          unorderedEquals([3, 8, 99]),
        );
      }, _DirectHttpOverrides());
    });

    test('mergeWebDavSyncPayloads applies LWW by updatedAtMs and honors isDeleted tombstones', () {
      final local = WebDavSyncPayload(
        exportedAtMs: 1000,
        readingProgress: [
          {
            'mediaType': 'book',
            'relativePath': 'Novel/Alpha.epub',
            'pageIndex': 3,
            'progressRatio': 0.3,
            'updatedAtMs': 2000,
            'isDeleted': false,
          },
          {
            'mediaType': 'book',
            'relativePath': 'Novel/LocalOnly.txt',
            'pageIndex': 10,
            'progressRatio': 0.8,
            'updatedAtMs': 2500,
            'isDeleted': false,
          },
        ],
        bookmarks: [
          {
            'uuid': 'bm-1',
            'mediaType': 'book',
            'relativePath': 'Novel/Alpha.epub',
            'title': 'Highlight A',
            'updatedAtMs': 1500,
            'isDeleted': false,
          },
        ],
      );
      final remote = WebDavSyncPayload(
        exportedAtMs: 3000,
        readingProgress: [
          {
            'mediaType': 'book',
            'relativePath': 'Novel/Alpha.epub',
            'pageIndex': 8,
            'progressRatio': 0.75,
            'updatedAtMs': 3500, // Newer remote wins
            'isDeleted': false,
          },
        ],
        bookmarks: [
          {
            'uuid': 'bm-1',
            'mediaType': 'book',
            'relativePath': 'Novel/Alpha.epub',
            'title': 'Highlight A',
            'updatedAtMs': 4000, // Newer remote delete tombstone wins!
            'isDeleted': true,
          },
        ],
      );

      final res = mergeWebDavSyncPayloads(
        local: local,
        remote: remote,
        nowMs: 5000,
      );
      expect(res.remoteNewerProgress.length, 1);
      expect(res.remoteNewerProgress.first['pageIndex'], 8);
      expect(res.remoteNewerBookmarks.length, 1);
      expect(res.remoteNewerBookmarks.first['isDeleted'], isTrue);
      expect(res.pushedCount, 1); // LocalOnly.txt pushed to remote
      expect(res.merged.readingProgress.length, 2);
    });

    test(
      'end-to-end WebDAV sync across two PCs with different drive roots + Basic Auth validation',
      () async {
        await HttpOverrides.runWithHttpOverrides(() async {
          final server = await _LoopbackWebDavServer.start();
          addTearDown(server.close);

          final dbA = AppDatabase.inMemory();
          final dbB = AppDatabase.inMemory();
          addTearDown(dbA.close);
          addTearDown(dbB.close);

          final now = DateTime.utc(2026, 12, 6, 12, 0, 0);
          final nowMs = now.millisecondsSinceEpoch;
          final srcRepoA = DriftMediaSourceRepository(dbA);
          final progRepoA = DriftReadingProgressRepository(dbA);
          final bmRepoA = DriftBookmarkRepository(dbA);
          final favRepoA = DriftOnlineFavoriteRepository(dbA);

          final srcA = await srcRepoA.addSource(
            name: 'Books PC-A',
            rootPath: r'C:\LibraryA',
            mediaType: MediaType.book,
          );
          await dbA.into(dbA.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'pc-a-book-uuid',
              sourceUuid: srcA.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例长篇书籍',
              relativePath: 'Novels/SampleBook.epub',
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
          await progRepoA.saveProgress(
            mediaItemUuid: 'pc-a-book-uuid',
            pageIndex: 4,
            totalPages: 20,
            scrollFraction: 0.25,
            progressRatio: 0.25,
          );
          await bmRepoA.addBookmark(
            mediaItemUuid: 'pc-a-book-uuid',
            title: 'Ch 5 Note',
            excerpt: 'Sample highlighted passage',
            pageIndex: 4,
          );
          await favRepoA.toggleFavorite(
            const OnlineFavorite(
              sourceUuid: 'online-src-1',
              workKey: 'https://book.example.invalid/item/1',
              mediaType: MediaType.book,
              title: '示例在线收藏',
            ),
          );

          // PC-B has a DIFFERENT drive root AND DIFFERENT local item UUID,
          // sharing only the normalized portable relativePath.
          final srcRepoB = DriftMediaSourceRepository(dbB);
          final progRepoB = DriftReadingProgressRepository(dbB);
          final bmRepoB = DriftBookmarkRepository(dbB);
          final favRepoB = DriftOnlineFavoriteRepository(dbB);

          final srcB = await srcRepoB.addSource(
            name: 'Books PC-B',
            rootPath: r'D:\MediaB',
            mediaType: MediaType.book,
          );
          await dbB.into(dbB.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'pc-b-book-uuid',
              sourceUuid: srcB.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例长篇书籍',
              relativePath: 'Novels/SampleBook.epub',
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

          final goodCfg = WebDavSyncSettings(
            enabled: true,
            serverUrl: server.baseUrl,
            username: server.username,
            password: server.password,
            remoteDir: '/MediaNook/Sync',
          );
          final badCfg = goodCfg.copyWith(password: 'wrong-password');

          final clientA = HttpWebDavSyncClient(db: dbA);
          final clientB = HttpWebDavSyncClient(db: dbB);

          // Auth check
          await clientA.testConnection(goodCfg, followSystemProxy: false);
          await expectLater(
            () => clientA.testConnection(badCfg, followSystemProxy: false),
            throwsStateError,
          );

          // 1. PC-A pushes initial snapshot
          final syncA1 = await clientA.syncNow(
            goodCfg,
            followSystemProxy: false,
          );
          expect(syncA1.pushedToRemote, greaterThanOrEqualTo(3));

          // 2. PC-B pulls & merges into its differently-rooted library
          final syncB1 = await clientB.syncNow(
            goodCfg,
            followSystemProxy: false,
          );
          expect(syncB1.appliedFromRemote, greaterThanOrEqualTo(3));

          final progB = await progRepoB.getProgress('pc-b-book-uuid');
          expect(progB, isNotNull);
          expect(progB!.pageIndex, 4);
          final bmsB = await bmRepoB.watchBookmarks('pc-b-book-uuid').first;
          expect(bmsB.length, 1);
          expect(bmsB.first.excerpt, 'Sample highlighted passage');
          final favsB = await favRepoB.watchFavorites().first;
          expect(favsB.length, 1);
          expect(favsB.first.title, '示例在线收藏');

          // 3. PC-B reads further (chapter 12) and pushes; PC-A receives update
          await Future<void>.delayed(const Duration(milliseconds: 25));
          await progRepoB.saveProgress(
            mediaItemUuid: 'pc-b-book-uuid',
            pageIndex: 12,
            totalPages: 20,
            scrollFraction: 0.6,
            progressRatio: 0.6,
          );
          server.injectBookmarkOnPut = true;
          final syncB2 = await clientB.syncNow(
            goodCfg,
            followSystemProxy: false,
          );
          expect(syncB2.pushedToRemote, greaterThanOrEqualTo(1));

          final syncA2 = await clientA.syncNow(
            goodCfg,
            followSystemProxy: false,
          );
          expect(syncA2.appliedFromRemote, greaterThanOrEqualTo(1));
          final progAAfter = await progRepoA.getProgress('pc-a-book-uuid');
          expect(progAAfter?.pageIndex, 12);
          expect(server.conflicts, 1);
          final notes = await bmRepoA.getBookmarks('pc-a-book-uuid');
          expect(notes.map((b) => b.uuid), contains('concurrent-note'));
          server.sendEtag = false;
          await bmRepoA.addBookmark(
            mediaItemUuid: 'pc-a-book-uuid', title: 'Locked write', pageIndex: 1,
          );
          await clientA.syncNow(goodCfg, followSystemProxy: false);
          expect(server.locked, isFalse);
          await clientB.syncNow(goodCfg, followSystemProxy: false);
          final lockedNotes = await bmRepoB.getBookmarks('pc-b-book-uuid');
          expect(lockedNotes.map((b) => b.title), contains('Locked write'));
        }, _DirectHttpOverrides());
      },
    );

    test(
      'WebDAV password is encrypted at rest via DPAPI and stripped in Fail-Closed backup ZIP',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('mn_webdav_sec_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final exeDir = p.join(tempDir.path, 'app');
        final dataDir = p.join(tempDir.path, 'data');
        await Directory(exeDir).create(recursive: true);
        final resolver = await StoragePathResolver.initializeForTesting(
          executableDir: exeDir,
          defaultDataDir: dataDir,
        );
        final db = AppDatabase.openFile(resolver.databaseFilePath);

        try {
          final settingsRepo = DriftSettingsRepository(db);
          const secretPassword = 'super-secret-webdav-app-token';
          await settingsRepo.saveSettings(
            const AppSettings(
              webDavSyncSettings: WebDavSyncSettings(
                enabled: true,
                serverUrl: 'https://dav.example.invalid/dav/',
                username: 'alice',
                password: secretPassword,
              ),
            ),
          );

          // Raw DB row must NOT contain plaintext password on Windows DPAPI
          final rawRows = await db
              .customSelect(
                "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
              )
              .get();
          expect(rawRows.length, 1);
          final rawJson = rawRows.first.read<String>('value_json');
          if (Platform.isWindows) {
            expect(rawJson.contains(secretPassword), isFalse);
            expect(rawJson.contains(SecretCipher.dpapiPrefix), isTrue);
          }

          // Round-trip decrypt restores exact password
          final loaded = await settingsRepo.loadSettings();
          expect(loaded.webDavSyncSettings.password, secretPassword);

          // Fail-Closed backup ZIP strips WebDAV password completely
          resolver.attachBeforeMigrateHook(db.checkpointWal);
          final zipPath = p.join(tempDir.path, 'backup.zip');
          await resolver.exportBackupZip(zipPath);

          final archive = ZipDecoder().decodeBytes(
            await File(zipPath).readAsBytes(),
          );
          final dbEntry = archive.findFile('db/medianook.sqlite');
          expect(dbEntry, isNotNull);

          final extractedDbPath = p.join(tempDir.path, 'extracted.db');
          await File(extractedDbPath).writeAsBytes(
            dbEntry!.content as List<int>,
            flush: true,
          );
          final extractedDb = AppDatabase.openFile(extractedDbPath);
          try {
            final extractedRaw = await extractedDb
                .customSelect(
                  "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
                )
                .getSingle();
            final jsonText = extractedRaw.read<String>('value_json');
            expect(jsonText.contains(secretPassword), isFalse);
            expect(jsonText.contains(SecretCipher.dpapiPrefix), isFalse);
            final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
            final webDavMap =
                decoded['webDavSyncSettings'] as Map<String, dynamic>;
            expect(webDavMap['password'], '');
            expect(webDavMap['username'], 'alice');
          } finally {
            await extractedDb.close();
          }
        } finally {
          await db.close();
        }
      },
    );
  });

  group('v4.13.0 (3A): Video Player Always-on-Top Mini-Window (PiP)', () {
    testWidgets('toggles compact PiP mode and restores full cinema HUD cleanly', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: VideoPlayerPage(
              entry: _dummyVideoEntry(),
              playlist: const [
                VideoPlaylistItem(
                  title: 'EP01',
                  relativePath: 'SeriesBeta/EP01.mp4',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('video_player_pip_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('video_player_pip_btn')));
      await tester.pump(const Duration(milliseconds: 200));

      // Compact PiP restore control appears cleanly (test at compact 480x270 too)
      expect(
        find.byKey(const Key('video_player_pip_restore_btn')),
        findsOneWidget,
      );
      await tester.binding.setSurfaceSize(const Size(480, 270));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      // Restore back to normal cinema view
      await tester.tap(find.byKey(const Key('video_player_pip_restore_btn')));
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const Key('video_player_pip_btn')), findsOneWidget);
    });
  });

  group('v4.13.0 (3B): PDF Reader Text-Extraction TTS', () {
    test('splitPdfExtractedTextToBlocks cleans CJK line wraps, English hyphens, and blank pages', () {
      expect(splitPdfExtractedTextToBlocks('   \n\r\n  '), isEmpty);

      const sample = '第一行中文内容\n紧接第二行继续。\n\n'
          'This is a hyphen-\nated word across lines.\n'
          'And a second sentence.';
      final blocks = splitPdfExtractedTextToBlocks(sample);
      expect(blocks.length, 2);
      expect(
        (blocks[0] as ReflowParagraphBlock).text,
        '第一行中文内容紧接第二行继续。',
      );
      expect(
        (blocks[1] as ReflowParagraphBlock).text,
        'This is a hyphenated word across lines. And a second sentence.',
      );
    });

    testWidgets('PdfReaderPage exposes unified TTS toolbar dropdown button', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final entry = _dummyPdfEntry();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            readingProgressRepositoryProvider.overrideWithValue(
              _NoopProgressRepo(),
            ),
            mediaFileSourceProvider.overrideWithValue(
              _FakeMediaFileSource(Uint8List.fromList(utf8.encode('%PDF-1.4'))),
            ),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PdfReaderPage(
              entry: entry,
              tabBarConfig: ReaderTabBarConfig(
                tabs: [
                  ReaderTabItem(
                    id: entry.item.uuid,
                    title: entry.item.title,
                    icon: FluentIcons.pdf,
                  ),
                ],
                activeTabId: entry.item.uuid,
                onSelectTab: (_) {},
                onCloseTab: (_) {},
                onExitWorkspace: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final ttsBtn = find.byKey(const Key('pdf_toolbar_tts_btn'));
      expect(ttsBtn, findsOneWidget);
      final chip = tester.widget<ReaderToolbarDropdownChip>(ttsBtn);
      expect(
        chip.onPressed,
        isNotNull,
        reason: 'TTS button should be enabled after PDF byteSource opens',
      );

      await tester.tap(ttsBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('pdf_tts_flyout_start_btn')), findsOneWidget);
      expect(
        find.byKey(const Key('pdf_tts_flyout_settings_btn')),
        findsOneWidget,
      );

      // Dismiss flyout and advance FakeAsync clock after unmount so Drift's
      // StreamQuery close timer fires cleanly before db.close() in tearDown.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('pdf_tts_flyout_start_btn')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('v4.13.0 (3C): Audio Player EQ Equalizer, ReplayGain & Lyric Offset', () {
    test('buildMpvEqualizerFilter and AudioPlayerSettings JSON round-trip accurately', () {
      expect(
        buildMpvEqualizerFilter(
          preset: 'flat',
          gainsDb: AudioPlayerSettings.defaultEqGains,
        ),
        '',
      );
      final bassFilter = buildMpvEqualizerFilter(
        preset: 'bass_boost',
        gainsDb: AudioPlayerSettings.defaultEqGains,
      );
      expect(bassFilter, startsWith('lavfi=['));
      expect(bassFilter, contains('equalizer=f=60:t=q:w=1:g=5.5'));
      expect(bassFilter, contains('equalizer=f=230:t=q:w=1:g=3.0'));

      final customFilter = buildMpvEqualizerFilter(
        preset: 'custom',
        gainsDb: const [20.0, 0.0, -18.0, 0.0, 2.5],
      );
      expect(customFilter, contains('equalizer=f=60:t=q:w=1:g=12.0'));
      expect(customFilter, contains('equalizer=f=910:t=q:w=1:g=-12.0'));
      expect(customFilter, contains('equalizer=f=14000:t=q:w=1:g=2.5'));

      final settings = const AudioPlayerSettings().copyWith(
        eqPreset: 'custom',
        eqBandGainsDb: const [4.0, 1.5, 0.0, -1.0, 3.0],
        replayGainMode: 'album',
      );
      final roundTrip = AudioPlayerSettings.fromJson(settings.toJson());
      expect(roundTrip.eqPreset, 'custom');
      expect(roundTrip.eqBandGainsDb, [4.0, 1.5, 0.0, -1.0, 3.0]);
      expect(roundTrip.replayGainMode, 'album');
      expect(AudioPlayerSettings.normalizeReplayGainMode('unknown'), 'no');
    });

    test('AudioPlaybackController manages EQ, ReplayGain, and lyric offset live', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      // Wait for settings hydration
      await container.read(appSettingsProvider.future);
      final ctrl = container.read(audioPlaybackProvider.notifier);

      await ctrl.setEqualizer(preset: 'rock');
      expect(container.read(audioPlaybackProvider).eqPreset, 'rock');
      expect(
        container.read(audioPlaybackProvider).eqBandGainsDb,
        AudioPlayerSettings.eqPresetCurves['rock'],
      );

      await ctrl.setEqBandGain(0, 8.5);
      expect(container.read(audioPlaybackProvider).eqPreset, 'custom');
      expect(container.read(audioPlaybackProvider).eqBandGainsDb[0], 8.5);

      await ctrl.setReplayGainMode('track');
      expect(container.read(audioPlaybackProvider).replayGainMode, 'track');

      // Verify lyric timing offset shifts activeLyricIndex
      final lyrics = LrcParser.parse(
        '[00:05.00]Line One\n[00:10.00]Line Two\n[00:15.00]Line Three',
      )!;
      final base = AudioPlaybackState(
        position: const Duration(milliseconds: 9700),
        currentLyrics: lyrics,
        lyricOffsetSec: 0.0,
      );
      expect(base.activeLyricIndex, 0);
      expect(base.copyWith(lyricOffsetSec: 0.5).activeLyricIndex, 1);
      expect(base.copyWith(lyricOffsetSec: -5.0).activeLyricIndex, -1);

      ctrl.shiftLyricOffset(0.5);
      expect(container.read(audioPlaybackProvider).lyricOffsetSec, 0.5);
      ctrl.setLyricOffset(0.0);
      expect(container.read(audioPlaybackProvider).lyricOffsetSec, 0.0);
    });

    testWidgets('AudioNowPlayingPage opens EQ / ReplayGain modal and shifts synced lyrics', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await container.read(appSettingsProvider.future);

      final ctrl = container.read(audioPlaybackProvider.notifier);
      await ctrl.playTrackList(const [
        AudioQueueTrack(
          mediaItemUuid: 'audio-eq-demo',
          sourceRootPath: r'C:\ExampleAudio',
          relativePath: 'Track01.flac',
          title: '示例无损单曲',
          artist: '示例乐团',
          durationSec: 210,
        ),
      ]);
      // Seed synced lyrics into playback state for UI verification
      ctrl.state = ctrl.state.copyWith(
        currentLyrics: LrcParser.parse(
          '[00:02.00]第一句歌词\n[00:06.00]第二句歌词',
        ),
        position: const Duration(seconds: 3),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AudioNowPlayingPage(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Verify synced lyric timing offset controls
      expect(find.byKey(const Key('audio_lyric_offset_bar')), findsOneWidget);
      await tester.tap(find.byKey(const Key('audio_lyric_offset_plus_btn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(audioPlaybackProvider).lyricOffsetSec, 0.5);

      await tester.tap(find.byKey(const Key('audio_lyric_offset_reset_btn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(audioPlaybackProvider).lyricOffsetSec, 0.0);

      // Open EQ & ReplayGain modal dialog
      final eqBtn = find.byKey(const Key('audio_now_playing_eq_btn'));
      await tester.ensureVisible(eqBtn);
      await tester.tap(eqBtn);
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const Key('audio_eq_preset_bass_boost')), findsOneWidget);
      await tester.tap(find.byKey(const Key('audio_eq_preset_bass_boost')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(audioPlaybackProvider).eqPreset, 'bass_boost');

      await tester.tap(find.byKey(const Key('audio_replaygain_track')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(audioPlaybackProvider).replayGainMode, 'track');
    });
  });
}
