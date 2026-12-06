import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/library/video_scraper_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/utils/episode_number_parser.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/parsers/comic_info_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/datasources/video_scraper_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/video_scrape_result.dart';
import 'package:path/path.dart' as p;

class _InMemoryCovers implements CoverStorageService {
  final Map<String, Uint8List> store = {};

  @override
  Future<void> clearAllCovers() async => store.clear();
  @override
  Future<void> deleteCover(String cacheKey) async => store.remove(cacheKey);
  @override
  Future<int> getCoverCacheSizeBytes() async =>
      store.values.fold<int>(0, (s, b) => s + b.length);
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
  @override
  Future<bool> hasCover(String cacheKey) async => store.containsKey(cacheKey);
  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => store[cacheKey];
  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async =>
      store[cacheKey] = bytes;
}

class _NoopThumb implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      null;
}

class _FakeVideoScraper implements VideoScraperService {
  _FakeVideoScraper({
    this.onSearch,
    this.episodes = const [],
  });

  final Future<List<VideoScrapeCandidate>> Function(String query)? onSearch;
  final List<VideoEpisodeMetadata> episodes;
  int searchCalls = 0;

  @override
  Future<List<VideoScrapeCandidate>> search({
    required String query,
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
    VideoScraperSource? sourceOverride,
  }) async {
    searchCalls++;
    if (onSearch != null) return onSearch!(query);
    return [
      VideoScrapeCandidate(
        provider: 'tmdb',
        providerId: '9901',
        mediaKind: 'tv',
        title: 'Scraped $query',
        originalTitle: 'Original $query',
        year: 2024,
        rating: 8.8,
        summary: 'Scraped overview for $query',
        posterUrl: 'https://example.test/poster.jpg',
        backdropUrl: 'https://example.test/backdrop.jpg',
      ),
    ];
  }

  @override
  Future<List<VideoEpisodeMetadata>> fetchEpisodes({
    required VideoScrapeCandidate series,
    required int seasonNumber,
    required VideoScraperSettings settings,
  }) async =>
      episodes.where((e) => e.seasonNumber == seasonNumber).toList();

  @override
  Future<Uint8List?> downloadImage(
    String url, {
    required VideoScraperSettings settings,
  }) async =>
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

  @override
  Future<void> exportNfoAndPoster({
    required String sourceRootPath,
    required String relativePath,
    required bool isCollection,
    required VideoScrapeCandidate metadata,
    Uint8List? posterBytes,
    Uint8List? backdropBytes,
  }) async {}

  @override
  Future<void> testTmdbConnection(VideoScraperSettings settings) async {}
}

void main() {
  group('ComicInfo.xml Parser & Scanner Integration', () {
    test('parses ComicRack XML fields and normalizes 0..5 rating to 0..10', () {
      const xml = '''<?xml version="1.0" encoding="utf-8"?>
<ComicInfo>
  <Title>Volume 1: Dawn</Title>
  <Series>Starlight Chronicle</Series>
  <Number>1</Number>
  <Year>2022</Year>
  <Writer>Alice Chen</Writer>
  <Publisher>Nova Press</Publisher>
  <CommunityRating>4.5</CommunityRating>
  <Summary>An epic sci-fi adventure.</Summary>
</ComicInfo>''';
      final parsed = parseComicInfo(Uint8List.fromList(utf8.encode(xml)));
      expect(parsed, isNotNull);
      expect(parsed!.title, 'Volume 1: Dawn');
      expect(parsed.series, 'Starlight Chronicle');
      expect(parsed.year, 2022);
      expect(parsed.writer, 'Alice Chen');
      expect(parsed.publisher, 'Nova Press');
      expect(parsed.rating, closeTo(9.0, 0.01));
      expect(parsed.summary, 'An epic sci-fi adventure.');
      expect(parsed.formattedAuthorOrSeries, 'Alice Chen · Nova Press');

      // Invalid XML safely returns null
      expect(parseComicInfo(Uint8List.fromList(utf8.encode('not xml'))), isNull);
    });

    test('scans CBZ containing ComicInfo.xml and populates Drift metadata', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_comicinfo_');
      final db = AppDatabase.inMemory();
      addTearDown(() async {
        await db.close();
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      const xml = '''<ComicInfo>
        <Title>Skybound Vol.1</Title>
        <Writer>Kenji Sato</Writer>
        <Year>2023</Year>
        <CommunityRating>4.2</CommunityRating>
        <Summary>Flying ships over cloud seas.</Summary>
      </ComicInfo>''';
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('ComicInfo.xml', utf8.encode(xml)))
        ..addFile(ArchiveFile.bytes('001.jpg', [0xFF, 0xD8, 0xFF, 0xD9]));
      final cbzBytes = ZipEncoder().encode(archive);
      await File(p.join(tempDir.path, 'raw_vol_01.cbz')).writeAsBytes(cbzBytes);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final src = await sourceRepo.addSource(
        name: 'Comics',
        rootPath: tempDir.path,
        mediaType: MediaType.comic,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _InMemoryCovers(),
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: sourceRepo,
      );

      final res = await scanner.scanSource(src.uuid);
      expect(res.ok, isTrue);
      expect(res.added, 1);

      final items =
          await libraryRepo.watchItemsByType(MediaType.comic).first;
      expect(items, hasLength(1));
      final item = items.first.item;
      expect(item.title, 'Skybound Vol.1');
      expect(item.author, 'Kenji Sato');
      expect(item.year, 2023);
      expect(item.rating, closeTo(8.4, 0.01));
      expect(item.summary, 'Flying ships over cloud seas.');
    });
  });

  group('Episode Number Parser & Episode Metadata Scraping', () {
    test('extracts season and episode numbers across common naming patterns', () {
      final r1 = parseSeasonAndEpisode('Season 2/Show.S02E05.1080p.mkv');
      expect(r1.season, 2);
      expect(r1.episode, 5);

      final r2 = parseSeasonAndEpisode('[SubGroup][SeriesAlpha][08][1080p].mkv');
      expect(r2.season, isNull);
      expect(r2.episode, 8);

      final r3 = parseSeasonAndEpisode('第2季/第12话 终章.mp4');
      expect(r3.season, 2);
      expect(r3.episode, 12);

      final r4 = parseSeasonAndEpisode('Anime - 03 [BDrip].mkv');
      expect(r4.episode, 3);

      final r5 = parseSeasonAndEpisode('Show.EP07.x265.mkv');
      expect(r5.episode, 7);
    });

    test('scrapes series + per-episode metadata and preserves it across incremental rescans', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_ep_scrape_');
      final db = AppDatabase.inMemory();
      final covers = _InMemoryCovers();
      addTearDown(() async {
        await db.close();
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final showDir = Directory(p.join(tempDir.path, 'SeriesAlpha'));
      await showDir.create(recursive: true);
      final ep1File = File(p.join(showDir.path, 'SeriesAlpha.S01E01.mkv'));
      final ep2File = File(p.join(showDir.path, 'SeriesAlpha.S01E02.mkv'));
      await ep1File.writeAsBytes([1, 2, 3, 4]);
      await ep2File.writeAsBytes([5, 6, 7, 8]);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final src = await sourceRepo.addSource(
        name: 'Videos',
        rootPath: tempDir.path,
        mediaType: MediaType.video,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: covers,
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: sourceRepo,
      );

      await scanner.scanSource(src.uuid);
      var videos = await libraryRepo.watchItemsByType(MediaType.video).first;
      expect(videos, hasLength(1));

      final fakeScraper = _FakeVideoScraper(
        episodes: const [
          VideoEpisodeMetadata(
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'The Journey\'s End',
            summary: 'After a ten-year quest, the party returns.',
            stillUrl: 'https://example.test/s1e1.jpg',
          ),
          VideoEpisodeMetadata(
            seasonNumber: 1,
            episodeNumber: 2,
            title: 'It Didn\'t Have to Be Magic',
            summary: 'Fern begins her apprenticeship.',
            stillUrl: 'https://example.test/s1e2.jpg',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(covers),
          videoScraperServiceProvider.overrideWithValue(fakeScraper),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(videoScraperControllerProvider.notifier)
          .scrapeSingleAuto(videos.first);
      expect(ok, isTrue);

      videos = await libraryRepo.watchItemsByType(MediaType.video).first;
      expect(videos.first.item.title, 'Scraped SeriesAlpha');
      expect(videos.first.item.rating, 8.8);
      expect(videos.first.item.coverCacheKey, startsWith('video_poster_'));

      var chapters = await libraryRepo.getChaptersForItem(videos.first.item.uuid);
      expect(chapters, hasLength(2));
      expect(chapters[0].title, 'The Journey\'s End');
      expect(chapters[0].seasonNumber, 1);
      expect(chapters[0].episodeNumber, 1);
      expect(chapters[0].summary, 'After a ten-year quest, the party returns.');
      expect(chapters[0].coverCacheKey, startsWith('ep_still_'));
      expect(chapters[1].title, 'It Didn\'t Have to Be Magic');

      // Mutate file size/timestamp to force an incremental update on rescan,
      // and verify scraped series + episode metadata & covers survive intact!
      await ep1File.writeAsBytes([1, 2, 3, 4, 9, 10]);
      await scanner.scanSource(src.uuid);

      videos = await libraryRepo.watchItemsByType(MediaType.video).first;
      expect(videos.first.item.title, 'Scraped SeriesAlpha');
      expect(videos.first.item.summary, 'Scraped overview for SeriesAlpha');
      expect(videos.first.item.coverCacheKey, startsWith('video_poster_'));

      chapters = await libraryRepo.getChaptersForItem(videos.first.item.uuid);
      expect(chapters[0].title, 'The Journey\'s End');
      expect(chapters[0].coverCacheKey, startsWith('ep_still_'));
    });

    test('batch scrape honors cancelBatch mid-flight', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_batch_cancel_');
      final db = AppDatabase.inMemory();
      final covers = _InMemoryCovers();
      addTearDown(() async {
        await db.close();
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      for (final name in ['MovieA.mkv', 'MovieB.mkv', 'MovieC.mkv']) {
        await File(p.join(tempDir.path, name)).writeAsBytes([1, 2, 3]);
      }

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final src = await sourceRepo.addSource(
        name: 'Movies',
        rootPath: tempDir.path,
        mediaType: MediaType.video,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: covers,
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: sourceRepo,
      );
      await scanner.scanSource(src.uuid);
      final videos = await libraryRepo.watchItemsByType(MediaType.video).first;
      expect(videos, hasLength(3));

      final firstStarted = Completer<void>();
      final allowFirstFinish = Completer<void>();
      final fakeScraper = _FakeVideoScraper(
        onSearch: (q) async {
          if (!firstStarted.isCompleted) {
            firstStarted.complete();
            await allowFirstFinish.future;
          }
          return [
            VideoScrapeCandidate(
              provider: 'tmdb',
              providerId: '1',
              mediaKind: 'movie',
              title: 'Matched $q',
              year: 2023,
              rating: 8.0,
              summary: 'Summary $q',
            ),
          ];
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(covers),
          videoScraperServiceProvider.overrideWithValue(fakeScraper),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(videoScraperControllerProvider.notifier);
      final batchFuture = controller.scrapeBatch(videos, onlyUnscraped: true);

      await firstStarted.future;
      controller.cancelBatch();
      allowFirstFinish.complete();

      final summary = await batchFuture;
      expect(summary, isNotNull);
      expect(summary!.cancelled, isTrue);
      expect(summary.total, 1);
      expect(summary.succeeded, 1);
      expect(fakeScraper.searchCalls, 1);
    });
  });

  group('StoragePathResolver Migration & Window Bounds Persistence', () {
    test('migrates db & cover cache, invokes WAL hook, persists config, and saves window bounds', () async {
      final rootTmp = await Directory.systemTemp.createTemp('mn_storage_test_');
      addTearDown(() async {
        if (await rootTmp.exists()) await rootTmp.delete(recursive: true);
      });

      final exeDir = p.join(rootTmp.path, 'exe');
      final defaultDir = p.join(rootTmp.path, 'default_data');
      final customDir = p.join(rootTmp.path, 'custom_data');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: defaultDir,
      );
      expect(resolver.isCustomDataDirectory, isFalse);

      // Write dummy DB file + cover file + verify cache size calculation.
      await File(resolver.databaseFilePath).writeAsBytes([10, 20, 30, 40]);
      await resolver.writeCoverBytes('test_cover.jpg', Uint8List.fromList([1, 2, 3, 4, 5]));
      expect(await resolver.getCoverCacheSizeBytes(), 5);

      var hookCalled = false;
      resolver.attachBeforeMigrateHook(() async => hookCalled = true);

      await resolver.setCustomDataDirectory(customDir);
      expect(hookCalled, isTrue);
      expect(resolver.isCustomDataDirectory, isTrue);
      expect(p.equals(resolver.currentDataDirectoryPath, customDir), isTrue);
      expect(await File(p.join(customDir, 'db', 'medianook.sqlite')).exists(), isTrue);
      expect(await File(p.join(customDir, 'cache', 'covers', 'test_cover.jpg')).exists(), isTrue);

      // Re-initializing should automatically pick up the custom directory from data_dir.cfg!
      final reinitialized = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: defaultDir,
      );
      expect(reinitialized.isCustomDataDirectory, isTrue);
      expect(p.equals(reinitialized.currentDataDirectoryPath, customDir), isTrue);

      // Window bounds save/load & clamping.
      await reinitialized.saveWindowBounds(
        width: 1440,
        height: 900,
        isMaximized: true,
      );
      final bounds = await reinitialized.loadWindowBounds();
      expect(bounds, isNotNull);
      expect(bounds!.width, 1440);
      expect(bounds.height, 900);
      expect(bounds.isMaximized, isTrue);

      // Resetting back to default clears data_dir.cfg and migrates back.
      await reinitialized.resetToDefaultDataDirectory();
      expect(reinitialized.isCustomDataDirectory, isFalse);
      expect(p.equals(reinitialized.currentDataDirectoryPath, defaultDir), isTrue);
    });
  });
}
