import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/library/library_controller.dart';
import 'package:media_nook/application/library/home_dashboard_provider.dart';
import 'package:media_nook/application/library/video_scraper_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/core/utils/episode_number_parser.dart';
import 'package:media_nook/core/utils/video_title_cleaner.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/datasources/video_scraper_service.dart';
import 'package:media_nook/domain/entities/media_chapter.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/video_scrape_result.dart';
import 'package:media_nook/presentation/windows/pages/library/video_collection_page.dart';
import 'package:media_nook/presentation/windows/theme/app_icons.dart';
import 'package:path/path.dart' as p;

class _MemCovers implements CoverStorageService {
  final Map<String, Uint8List> store = {};
  @override
  Future<void> clearAllCovers() async => store.clear();
  @override
  Future<({int freedBytes, int removedCount})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<void> deleteCover(String cacheKey) async => store.remove(cacheKey);
  @override
  Future<({int freedBytes, int removedCount})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<int> getCoverCacheSizeBytes() async => 0;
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

class _FixedThumb implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
}

class _CapturingScraper implements VideoScraperService {
  _CapturingScraper({this.downloadResponses = const {}});

  final Map<String, Uint8List> downloadResponses;
  final List<({String query, int? year, String? preferredKind})> searchCalls =
      [];
  final List<int> fetchedSeasons = [];
  final List<String> downloadedUrls = [];

  @override
  Future<List<VideoScrapeCandidate>> search({
    required String query,
    int? year,
    String? preferredMediaKind,
    required VideoScraperSettings settings,
    VideoScraperSource? sourceOverride,
  }) async {
    searchCalls.add((
      query: query,
      year: year,
      preferredKind: preferredMediaKind,
    ));
    return [
      VideoScrapeCandidate(
        provider: 'tmdb',
        providerId: '1429',
        mediaKind: preferredMediaKind ?? 'tv',
        title: query,
        year: year ?? 2013,
        rating: 8.7,
        summary: 'Summary for $query',
      ),
    ];
  }

  @override
  Future<List<VideoEpisodeMetadata>> fetchEpisodes({
    required VideoScrapeCandidate series,
    required int seasonNumber,
    required VideoScraperSettings settings,
  }) async {
    fetchedSeasons.add(seasonNumber);
    return [
      for (var ep = 1; ep <= 22; ep++)
        VideoEpisodeMetadata(
          seasonNumber: seasonNumber,
          episodeNumber: ep,
          title: 'S${seasonNumber}E$ep Title',
          summary: 'Episode overview $seasonNumber-$ep',
        ),
    ];
  }

  @override
  Future<Uint8List?> downloadImage(
    String url, {
    required VideoScraperSettings settings,
  }) async {
    downloadedUrls.add(url);
    return downloadResponses[url];
  }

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
  test('online switching matches episodes across season naming styles', () {
    final titles = ['S01E08', 'S02E01', 'S02E08', 'S03E08'];
    expect(matchOnlineEpisode(titles, 'Season 2 Episode 8', 1), 2);
    expect(matchOnlineEpisode(titles, '第二季第8集', 1), 2);
    expect(matchOnlineEpisode(titles, 'EP08', 3), 3);
    expect(matchOnlineEpisode(['第1集', '第8集'], 'S02E08', 0), 1);
    expect(matchOnlineEpisode(['第1集', '第8集'], '第8集', 0), 1);
  });
  group('Chinese Fansub & Movie Title Cleaning', () {
    test(
      'cleans bracketed fansub release with glued director prefix & CJK punct',
      () {
        final res = cleanVideoTitleForScrape(
          '[测试字幕组][2016][新海诚示例电影。][BDrip][简体][1080P][MP4].mp4',
        );
        expect(res.query, '示例电影');
        expect(res.year, 2016);
        expect(res.fallbackQueries, contains('新海诚示例电影'));
      },
    );

    test('cleans site-prefixed and multi-language movie filenames', () {
      final m1 = cleanVideoTitleForScrape(
        '[示例资源站www.example.com]经典影片-1972_蓝光国英双语双字.mp4',
      );
      expect(m1.query, '经典影片');
      expect(m1.year, 1972);

      final m2 = cleanVideoTitleForScrape(
        '奇幻·系列第一部-2001_蓝光国粤英3语双字加长版.mp4',
      );
      expect(m2.query, '奇幻·系列第一部');
      expect(m2.year, 2001);
      expect(m2.fallbackQueries, contains('奇幻 系列第一部'));
    });

    test('extracts Chinese season suffix hint from series folder title', () {
      final res = cleanVideoTitleForScrape('示例校园番剧第三季');
      expect(res.query, '示例校园番剧');
      expect(res.seasonHint, 3);
    });

    test('extractVideoMediaTags parses resolution, source, codec, audio & ext',
        () {
      final tags = extractVideoMediaTags(
        '[测试字幕组][2016][示例电影][BDrip][简体][1080P][MP4].mp4',
      );
      expect(tags, containsAll(['1080P', 'Blu-ray', 'MP4']));
    });
  });

  group('Multi-Level Season, Chinese Numeral & Specials Parsing', () {
    test('parses multi-level season folders, CJK-attached numbers, part2 & finale',
        () {
      final s1 = parseSeasonAndEpisode('示例长篇/示例长篇 S01/示例长篇17.mp4');
      expect(s1.season, 1);
      expect(s1.episode, 17);
      expect(s1.isSpecial, isFalse);

      final s1Explicit =
          parseSeasonAndEpisode('示例长篇/示例长篇 S01/示例长篇S01E22.mp4');
      expect(s1Explicit.season, 1);
      expect(s1Explicit.episode, 22);

      final s3p2 = parseSeasonAndEpisode(
        '示例长篇/示例长篇 S03/示例长篇 S03 part2/示例长篇01.mp4',
      );
      expect(s3p2.season, 3);
      expect(s3p2.part, 2);
      expect(s3p2.episode, 1);

      final finale = parseSeasonAndEpisode(
        '示例长篇/示例长篇 最终季 完结篇 前篇/示例长篇 最终篇 完结篇 前篇 2023.mp4',
      );
      expect(finale.isSpecial, isFalse);
      expect(finale.isFinalSeason, isTrue);
      expect(finale.isFinaleArc, isTrue);

      // Verify full series resolution maps all 3 最终季 完结篇 files into Season 4
      // sequentially after S04E28 (S04E29, S04E30, S04E31) rather than OVA.
      final slots = resolveSeriesEpisodes(
        seriesRootRelPath: '示例长篇',
        chapters: const [
          (
            relativePath: '示例长篇/示例长篇 S01/示例长篇01.mp4',
            title: '示例长篇01',
          ),
          (
            relativePath: '示例长篇/示例长篇 S04/示例长篇 S04 最终季 part1/16.mkv',
            title: '16',
          ),
          (
            relativePath: '示例长篇/示例长篇 S04/示例长篇 S04 最终季 part2/28.mp4',
            title: '28',
          ),
          (
            relativePath:
                '示例长篇/示例长篇 最终季 完结篇 前篇/示例长篇 最终篇 完结篇 前篇 2023.mp4',
            title: '示例长篇 最终篇 完结篇 前篇 2023',
          ),
          (
            relativePath:
                '示例长篇/示例长篇 最终季 完结篇 后篇/[SubGroup] SampleLong [91-94][WebRip 1080p HEVC].mkv',
            title: '[SubGroup] SampleLong [91-94][WebRip 1080p HEVC]',
          ),
          (
            relativePath:
                '示例长篇/示例长篇 最终季 完结篇 后篇/[SubGroup][SampleLong The Final Season 完结篇][02][1080p].mp4',
            title: '[SubGroup][SampleLong The Final Season 完结篇][02][1080p]',
          ),
        ],
      );
      expect(slots[3].season, 4);
      expect(slots[3].episode, 29);
      expect(slots[3].isSpecial, isFalse);
      expect(slots[4].season, 4);
      expect(slots[4].episode, 30);
      expect(slots[5].season, 4);
      expect(slots[5].episode, 31);
    });

    test('parses Chinese numeral season folders & NCOP/NCED/OAD specials', () {
      final s2 = parseSeasonAndEpisode(
        '示例番剧乙/第二季/[SubGroup] SampleAnime 第05話 [1080P].mkv',
      );
      expect(s2.season, 2);
      expect(s2.episode, 5);

      final ncop = parseSeasonAndEpisode('示例番剧丙/第一季/NCOP.mkv');
      expect(ncop.isSpecial, isTrue);
      expect(ncop.season, 0);

      final oad = parseSeasonAndEpisode(
        '示例番剧丁/[SubGroup] SampleShow OAD/[SubGroup] SampleShow OAD 第01話.mkv',
      );
      expect(oad.isSpecial, isTrue);
      expect(oad.season, 0);
      expect(oad.episode, 1);
    });
  });

  group('Movie Series Auto-Split & Multi-Season Scanning / Scraping', () {
    test('opens an existing v14 library with series fields ready for its next scan', () async {
      final temp = await Directory.systemTemp.createTemp(
        'video_series_upgrade',
      );
      addTearDown(() => temp.delete(recursive: true));
      final path = p.join(temp.path, 'library.sqlite');
      final before = AppDatabase.openFile(path);
      await before
          .into(before.mediaItemsTable)
          .insert(
            MediaItemsTableCompanion.insert(
              uuid: 'legacy',
              sourceUuid: 'src',
              mediaType: 'video',
              subType: 'video_collection',
              title: 'Example',
              relativePath: 'Example',
              fileModifiedAt: 1,
              createdAt: 1,
              updatedAt: 1,
            ),
          );
      await before.customStatement(
        'ALTER TABLE media_items DROP COLUMN video_series_path',
      );
      await before.customStatement(
        'ALTER TABLE media_items DROP COLUMN video_series_role',
      );
      await before.customStatement('PRAGMA user_version = 14');
      await before.close();
      final after = AppDatabase.openFile(path);
      addTearDown(after.close);
      final row = await after.select(after.mediaItemsTable).getSingle();
      expect(row.uuid, 'legacy');
      expect(row.videoSeriesPath, isNull);
      expect(row.videoSeriesRole, isNull);
    });

    test('detects multi-film anthology folder and rejects TV series', () {
      expect(
        isMovieSeriesFolder([
          '奇幻系列第一部-2001_蓝光国粤英3语双字加长版.mp4',
          '奇幻系列第二部-2002_蓝光国英粤3语双字加长版.mp4',
          '奇幻系列第三部-2004_蓝光国粤英3语双字加长版.mp4',
        ]),
        isTrue,
      );
      expect(
        isMovieSeriesFolder([
          '[SubGroup][SeriesBeta][01][1080p].mkv',
          '[SubGroup][SeriesBeta][02][1080p].mkv',
        ]),
        isFalse,
      );
    });

    test(
        'scanner splits movie-series folder into individual movies + auto box-set collection, and tags multi-season anime seasons',
        () async {
      final tmp = await Directory.systemTemp.createTemp('medianook_v18_');
      addTearDown(() => tmp.delete(recursive: true));

      // 1. Movie series folder (3 films across distinct years)
      final sagaDir = Directory(p.join(tmp.path, '示例电影系列'))..createSync();
      File(p.join(sagaDir.path, '示例系列第一部-2001_蓝光.mp4'))
          .writeAsBytesSync([0, 1]);
      File(p.join(sagaDir.path, '示例系列第二部-2002_蓝光.mp4'))
          .writeAsBytesSync([0, 2]);
      File(p.join(sagaDir.path, '示例系列第三部-2005_蓝光.mp4'))
          .writeAsBytesSync([0, 3]);

      // 2. Multi-season anime with unnamed sibling subfolders
      final showSub = p.join(tmp.path, '示例日常番');
      final u1 = Directory(p.join(showSub, '[SubGroup] SampleDaily'))
        ..createSync(recursive: true);
      final u2 = Directory(p.join(showSub, '[SubGroup] SampleDaily R'))
        ..createSync(recursive: true);
      final uOad = Directory(p.join(showSub, '[SubGroup] SampleDaily OAD'))
        ..createSync(recursive: true);
      File(p.join(u1.path, '第01話.mkv')).writeAsBytesSync([1]);
      File(p.join(u2.path, '第01話.mkv')).writeAsBytesSync([2]);
      File(p.join(uOad.path, '第01話.mkv')).writeAsBytesSync([3]);

      // 3. Multi-season anime with Part 1 & Part 2
      final longShow = p.join(tmp.path, '示例长篇');
      final s3p1 = Directory(p.join(longShow, '示例长篇 S03', '示例长篇 S03 part1'))
        ..createSync(recursive: true);
      final s3p2 = Directory(p.join(longShow, '示例长篇 S03', '示例长篇 S03 part2'))
        ..createSync(recursive: true);
      File(p.join(s3p1.path, '示例长篇01.mp4')).writeAsBytesSync([1]);
      File(p.join(s3p1.path, '示例长篇02.mp4')).writeAsBytesSync([2]);
      File(p.join(s3p2.path, '示例长篇01.mp4')).writeAsBytesSync([3]);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final colRepo = DriftBookCollectionRepository(db);

      final src = await srcRepo.addSource(
        name: 'Videos',
        rootPath: tmp.path,
        mediaType: MediaType.video,
      );

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: srcRepo,
      );

      await scanner.scanSource(src.uuid);

      final allVideos = await libRepo.watchItemsByType(MediaType.video).first;

      // Movie series should be 3 standalone `videoSingle` items, auto-grouped in a collection
      final sagaMovies = allVideos
          .where((v) => v.item.relativePath.startsWith('示例电影系列/'))
          .toList();
      expect(sagaMovies.length, 3);
      expect(
        sagaMovies.every((v) => v.item.subType == MediaSubType.videoSingle),
        isTrue,
      );

      final collections = await colRepo.watchCollections().first;
      expect(collections.length, 1);
      expect(collections.first.collection.title, '示例电影系列');
      expect(collections.first.items.length, 3);

      // Unnamed sibling subfolders -> S1, S2, and S0 (OAD)
      final dailyItem =
          allVideos.firstWhere((v) => v.item.title == '示例日常番');
      final dailyEps = await libRepo.getChaptersForItem(dailyItem.item.uuid);
      expect(dailyEps.map((e) => e.seasonNumber).toSet(), equals({0, 1, 2}));

      // Split-cour Part 1 (ep 1,2) + Part 2 (ep 1 -> offset to ep 3)
      final longItem = allVideos.firstWhere((v) => v.item.title == '示例长篇');
      final fakeScraper = _CapturingScraper();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(_MemCovers()),
          videoScraperServiceProvider.overrideWithValue(fakeScraper),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(videoScraperControllerProvider.notifier)
          .scrapeSingleAuto(longItem);

      expect(fakeScraper.searchCalls.first.preferredKind, 'tv');
      expect(fakeScraper.fetchedSeasons, contains(3));

      final longEps = await libRepo.getChaptersForItem(longItem.item.uuid);
      final epNums = longEps.map((e) => e.episodeNumber).toList()..sort();
      expect(epNums, equals([1, 2, 3]));
    });
  });

  group('Unified Cinema VideoCollectionPage Widget & Re-Match Tests', () {
    testWidgets(
      'related works open each other from details even with a filtered library',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final now = DateTime.utc(2026);
        MediaItemWithProgress work(
          String title,
          VideoSeriesRole role, {
          String source = 'videos',
        }) => MediaItemWithProgress(
          sourceRootPath: 'E:/Videos',
          item: MediaItem(
            uuid: title,
            sourceUuid: source,
            mediaType: MediaType.video,
            subType: role == VideoSeriesRole.movie
                ? MediaSubType.videoSingle
                : MediaSubType.videoCollection,
            title: title,
            relativePath: title,
            fileSize: 10,
            fileModifiedAt: now,
            videoSeriesPath: 'Example',
            videoSeriesRole: role,
            createdAt: now,
            updatedAt: now,
          ),
        );
        final main = work('Principal', VideoSeriesRole.main);
        final side = work('Companion', VideoSeriesRole.spinoff);
        final film = work('Feature', VideoSeriesRole.movie);
        final foreign = work(
          'Different source',
          VideoSeriesRole.main,
          source: 'other',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              allLibraryVideosProvider.overrideWith(
                (_) => Stream.value([main, side, film, foreign]),
              ),
              libraryItemsProvider(MediaType.video)
                  .overrideWith((_) => Stream.value([side])),
              itemChaptersProvider.overrideWith((ref, id) async => []),
              coverStorageProvider.overrideWithValue(_MemCovers()),
            ],
            child: FluentApp(
              locale: const Locale('zh'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: VideoCollectionPage(entry: side),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final shelf = find.byKey(const Key('video_related_works'));
        await tester.ensureVisible(shelf);
        expect(
          find.descendant(of: shelf, matching: find.text('Different source')),
          findsNothing,
        );
        await tester.tap(
          find.descendant(of: shelf, matching: find.text('Feature')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(film.item.uuid)), findsOneWidget);
        expect(Navigator.of(tester.element(find.byType(VideoCollectionPage))).canPop(), isFalse);
        await tester.ensureVisible(shelf);
        await tester.tap(
          find.descendant(of: shelf, matching: find.text('Principal')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(main.item.uuid)), findsOneWidget);
        expect(Navigator.of(tester.element(find.byType(VideoCollectionPage))).canPop(), isFalse);
        expect(
          find.descendant(of: shelf, matching: find.text('Companion')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
        'self-heals stale S00 完结篇 episodes into Season 4 and switches between Story Cards and Compact Matrix',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 26);
      final seriesEntry = MediaItemWithProgress(
        sourceRootPath: 'C:\\Videos',
        item: MediaItem(
          uuid: 'series-uuid',
          sourceUuid: 'src-v',
          mediaType: MediaType.video,
          subType: MediaSubType.videoCollection,
          title: '示例长篇',
          relativePath: '示例长篇',
          fileSize: 1024 * 1024 * 1024,
          fileModifiedAt: now,
          unitCount: 3,
          year: 2013,
          rating: 8.9,
          summary: '示例长篇剧集剧情简介。',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final chapters = [
        MediaChapter(
          uuid: 'ep-s1',
          mediaItemUuid: 'series-uuid',
          title: '序幕',
          relativePath: '示例长篇/示例长篇 S01/示例长篇01.mp4',
          containerType: ChapterContainerType.videoFile,
          sortIndex: 0,
          fileSize: 400 * 1024 * 1024,
          fileModifiedAt: now,
          seasonNumber: 1,
          episodeNumber: 1,
          summary: '第一集简介内容。',
          createdAt: now,
          updatedAt: now,
        ),
        MediaChapter(
          uuid: 'ep-s4-28',
          mediaItemUuid: 'series-uuid',
          title: '黎明',
          relativePath: '示例长篇/示例长篇 S04/示例长篇 S04 最终季 part2/28.mp4',
          containerType: ChapterContainerType.videoFile,
          sortIndex: 1,
          fileSize: 450 * 1024 * 1024,
          fileModifiedAt: now,
          seasonNumber: 4,
          episodeNumber: 28,
          createdAt: now,
          updatedAt: now,
        ),
        // Simulate stale DB row where 完结篇 was wrongly stored as seasonNumber = 0
        MediaChapter(
          uuid: 'ep-finale-1',
          mediaItemUuid: 'series-uuid',
          title: '示例长篇 最终篇 完结篇 前篇 2023',
          relativePath:
              '示例长篇/示例长篇 最终季 完结篇 前篇/示例长篇 最终篇 完结篇 前篇 2023.mp4',
          containerType: ChapterContainerType.videoFile,
          sortIndex: 2,
          fileSize: 900 * 1024 * 1024,
          fileModifiedAt: now,
          seasonNumber: 0,
          episodeNumber: 1,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            coverStorageProvider.overrideWithValue(_MemCovers()),
            allLibraryVideosProvider.overrideWith(
              (ref) => Stream.value([seriesEntry]),
            ),
            itemChaptersProvider('series-uuid').overrideWith(
              (ref) async => chapters,
            ),
          ],
          child: FluentApp(
            locale: const Locale('zh'),
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              // ignore: deprecated_member_use
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              // ignore: deprecated_member_use
              GlobalCupertinoLocalizations.delegate,
              FluentLocalizations.delegate,
            ],
            home: VideoCollectionPage(entry: seriesEntry),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('第 1 季'), findsOneWidget);
      expect(find.text('第 4 季'), findsOneWidget);
      expect(find.text('特别篇 / OVA'), findsNothing);

      await tester.tap(find.text('整理系列作品'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grouping_mode')), findsOneWidget);
      expect(find.text('锁定手动归类，重扫时保留'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ep-s1')));
      await tester.pumpAndSettle();
      final season = tester.widget<TextBox>(find.byKey(const Key('grouping_season')));
      expect(season.controller!.text, '1');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('第 4 季'));
      await tester.pumpAndSettle();
      expect(find.text('S04E28'), findsOneWidget);
      expect(find.text('S04E29'), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.grid));
      await tester.pumpAndSettle();
      expect(find.text('28'), findsOneWidget);
      expect(find.text('29'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test(
        're-matching clears stale episode metadata, Bangumi guards multi-season overwrite, and manual episode edit persists',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);

      final tmp = await Directory.systemTemp.createTemp('medianook_v182_');
      addTearDown(() => tmp.delete(recursive: true));

      final showDir = Directory(p.join(tmp.path, 'SeriesBeta'))..createSync();
      File(p.join(showDir.path, '[SubGroup][SeriesBeta][01].mkv'))
          .writeAsBytesSync([1, 2]);
      File(p.join(showDir.path, '[SubGroup][SeriesBeta][02].mkv'))
          .writeAsBytesSync([3, 4]);

      final src = await srcRepo.addSource(
        name: 'Videos',
        rootPath: tmp.path,
        mediaType: MediaType.video,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemCovers(),
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: srcRepo,
      );
      await scanner.scanSource(src.uuid);

      final item = (await libRepo.watchItemsByType(MediaType.video).first).first;
      final chapters = await libRepo.getChaptersForItem(item.item.uuid);

      await libRepo.updateChapterMetadata(
        chapterUuid: chapters[0].uuid,
        title: 'WRONG SHOW EP 1',
        summary: 'Wrong show summary',
        coverCacheKey: 'ep_still_old.jpg',
        seasonNumber: 1,
        episodeNumber: 1,
      );
      await libRepo.updateChapterMetadata(
        chapterUuid: chapters[1].uuid,
        title: 'WRONG SHOW EP 2',
        summary: 'Wrong show summary 2',
        coverCacheKey: 'ep_still_old2.jpg',
        seasonNumber: 1,
        episodeNumber: 2,
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(_MemCovers()),
          videoScraperServiceProvider.overrideWithValue(_CapturingScraper()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(videoScraperControllerProvider.notifier)
          .applyCandidate(
            item,
            const VideoScrapeCandidate(
              provider: 'bangumi',
              providerId: '120925',
              mediaKind: 'anime',
              title: 'SeriesBeta',
              year: 2015,
              rating: 7.4,
            ),
          );

      final afterRescrape = await libRepo.getChaptersForItem(item.item.uuid);
      expect(afterRescrape[0].title, 'S1E1 Title');
      expect(afterRescrape[0].coverCacheKey, isNull);

      await container
          .read(videoScraperControllerProvider.notifier)
          .updateEpisodeManual(
            mediaItemUuid: item.item.uuid,
            chapterUuid: afterRescrape[1].uuid,
            title: '手动修订标题',
            summary: '手动修订的简介',
            seasonNumber: 1,
            episodeNumber: 2,
          );
      final afterManual = await libRepo.getChaptersForItem(item.item.uuid);
      expect(afterManual[1].title, '手动修订标题');
      expect(afterManual[1].summary, '手动修订的简介');
    });

    test('finds a titled feature next to regular seasons without taking loose episodes or extras', () {
      const root = '示例系列';
      final slots = resolveSeriesEpisodes(
        seriesRootRelPath: root,
        chapters: const [
          (relativePath: '$root/第一季/01.mkv', title: '01'),
          (relativePath: '$root/$root！远行记.mp4', title: '错误匹配的第12集'),
          (relativePath: '$root/$root！归来 S01E02.mkv', title: '归来'),
          (relativePath: '$root/$root！预告.mp4', title: '预告'),
          (relativePath: '$root/$root！完结篇.mp4', title: '完结篇'),
        ],
      );
      expect(slots.map((slot) => slot.isMovie), [false, true, false, false, false]);
      expect(slots[2].episode, 2);
      expect(slots[2].season, 1);
    });

    test(
        'separates theatrical movies and spin-off subfolders from Season 1/2 even with colliding S01E01 filenames',
        () {
      final slots = resolveSeriesEpisodes(
        seriesRootRelPath: '奇幻喜剧主系列',
        chapters: const [
          (
            relativePath: '奇幻喜剧主系列/第一季/S01E01.mkv',
            title: 'S01E01',
          ),
          (
            relativePath: '奇幻喜剧主系列/第二季/S02E01.mkv',
            title: 'S02E01',
          ),
          (
            relativePath: '奇幻喜剧主系列/剧场版 冒险篇/[Sub] 冒险篇.mkv',
            title: '[Sub] 冒险篇',
          ),
          (
            relativePath: '奇幻喜剧主系列/奇幻喜剧衍生篇/S01E01.mkv',
            title: 'S01E01',
          ),
          (
            relativePath: '奇幻喜剧主系列/奇幻喜剧衍生篇/S01E02.mkv',
            title: 'S01E02',
          ),
          (
            relativePath: '奇幻喜剧主系列/[SubGroup] 番外外传 [1080P]/01.mkv',
            title: '01',
          ),
        ],
      );

      expect(slots[0].season, 1);
      expect(slots[0].seasonName, isNull);
      expect(slots[1].season, 2);
      expect(slots[1].seasonName, isNull);
      expect(slots[2].season, isNull);
      expect(slots[2].isMovie, isTrue);
      expect(slots[2].seasonName, '剧场版');
      // Colliding S01E01 inside distinct sibling folder stays in its own named tab!
      expect(slots[3].season, isNull);
      expect(slots[3].seasonName, '奇幻喜剧衍生篇');
      expect(slots[3].episode, 1);
      expect(slots[4].season, isNull);
      expect(slots[4].seasonName, '奇幻喜剧衍生篇');
      expect(slots[4].episode, 2);
      // Fansub brackets stripped cleanly from explicit spin-off folder
      expect(slots[5].season, isNull);
      expect(slots[5].seasonName, '番外外传');
    });

    test(
        'custom season name persists across rescans and manual episode matching falls back to poster or local thumbnail when stillUrl is absent',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);

      final tmp = await Directory.systemTemp.createTemp('medianook_v21_');
      addTearDown(() => tmp.delete(recursive: true));

      final showDir = Directory(p.join(tmp.path, '示例主系列'))..createSync();
      final s1Dir = Directory(p.join(showDir.path, '第一季'))..createSync();
      final finDir = Directory(p.join(showDir.path, '最终章'))..createSync();
      File(p.join(s1Dir.path, '01.mkv')).writeAsBytesSync([1]);
      File(p.join(finDir.path, '01.mkv')).writeAsBytesSync([2]);
      File(p.join(finDir.path, '02.mkv')).writeAsBytesSync([3]);

      final src = await srcRepo.addSource(
        name: 'Videos',
        rootPath: tmp.path,
        mediaType: MediaType.video,
      );
      final covers = _MemCovers();
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: covers,
        videoThumbnailExtractor: _NoopThumb(),
        sourceRepository: srcRepo,
      );
      await scanner.scanSource(src.uuid);

      final item = (await libRepo.watchItemsByType(MediaType.video).first).first;
      final chapters = await libRepo.getChaptersForItem(item.item.uuid);
      final finCh1 = chapters.firstWhere((c) => c.relativePath.contains('最终章/01'));
      final finCh2 = chapters.firstWhere((c) => c.relativePath.contains('最终章/02'));

      final fakePosterBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9, 8, 7]);
      final scraper = _CapturingScraper(
        downloadResponses: {
          'https://example.invalid/poster.jpg': fakePosterBytes,
        },
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(covers),
          videoScraperServiceProvider.overrideWithValue(scraper),
          videoThumbnailExtractorProvider.overrideWithValue(_FixedThumb()),
        ],
      );
      addTearDown(container.dispose);

      // 1. Custom season name + batch move sibling chapter
      final ctrl = container.read(videoScraperControllerProvider.notifier);
      await ctrl.updateEpisodeManual(
        mediaItemUuid: item.item.uuid,
        chapterUuid: finCh1.uuid,
        title: '终章前篇',
        seasonName: '最终季',
        episodeNumber: 1,
        extraChapterUuidsForSeason: [finCh1.uuid, finCh2.uuid],
      );

      var updated = await libRepo.getChaptersForItem(item.item.uuid);
      final u1 = updated.firstWhere((c) => c.uuid == finCh1.uuid);
      final u2 = updated.firstWhere((c) => c.uuid == finCh2.uuid);
      expect(u1.seasonName, '最终季');
      expect(u1.seasonNumber, isNull);
      expect(u2.seasonName, '最终季');
      expect(u2.seasonNumber, isNull);

      // Incremental rescan MUST preserve user-assigned custom seasonName
      await scanner.scanSource(src.uuid);
      updated = await libRepo.getChaptersForItem(item.item.uuid);
      expect(
        updated.firstWhere((c) => c.uuid == finCh1.uuid).seasonName,
        '最终季',
      );

      // 2. Manual remote apply with null stillUrl falls back to series posterUrl
      await ctrl.applySingleEpisodeMetadata(
        mediaItemUuid: item.item.uuid,
        chapter: u1,
        meta: const VideoEpisodeMetadata(
          seasonNumber: 1,
          episodeNumber: 1,
          title: '终章前篇·官方标题',
          summary: '官方简介',
          stillUrl: null,
        ),
        overrideSeasonName: '最终季',
        secondaryFallbackImageUrl: 'https://example.invalid/poster.jpg',
        sourceRootPath: tmp.path,
      );

      updated = await libRepo.getChaptersForItem(item.item.uuid);
      final afterPosterFallback = updated.firstWhere((c) => c.uuid == finCh1.uuid);
      expect(afterPosterFallback.coverCacheKey, 'ep_still_${finCh1.uuid}.jpg');
      expect(covers.store['ep_still_${finCh1.uuid}.jpg'], fakePosterBytes);
      expect(afterPosterFallback.seasonName, '最终季');

      // 3. When ALL remote URLs fail/absent, falls back to local video thumbnail
      await ctrl.applySingleEpisodeMetadata(
        mediaItemUuid: item.item.uuid,
        chapter: u2,
        meta: const VideoEpisodeMetadata(
          seasonNumber: 1,
          episodeNumber: 2,
          title: '终章后篇·官方标题',
          stillUrl: 'https://example.invalid/missing.jpg',
        ),
        overrideSeasonName: '最终季',
        sourceRootPath: tmp.path,
      );

      updated = await libRepo.getChaptersForItem(item.item.uuid);
      final afterLocalFallback = updated.firstWhere((c) => c.uuid == finCh2.uuid);
      expect(afterLocalFallback.coverCacheKey, 'ep_${finCh2.uuid}.jpg');
      expect(covers.store['ep_${finCh2.uuid}.jpg'], isNotEmpty);
    });
  });
}
