import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_discover_controller.dart';
import 'package:media_nook/application/online/online_source_validator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/local_hls_proxy_server.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _ControlledOnlineService implements OnlineSourceService {
  _ControlledOnlineService({
    this.onSearch,
    this.onExplore,
    this.onResolveStream,
    this.onProbeVideoPlayback,
  });

  final Future<List<OnlineSearchResult>> Function(
    OnlineRuleSource source,
    String query,
    int page,
  )? onSearch;
  final Future<List<OnlineSearchResult>> Function(
    OnlineRuleSource source,
    int page,
  )? onExplore;
  final Future<OnlineResolvedStream> Function(
    OnlineRuleSource source,
    OnlineChapter chapter,
  )? onResolveStream;
  final Future<OnlineVideoPlaybackProbeReport> Function(
    OnlineRuleSource source,
  )? onProbeVideoPlayback;

  final List<String> searchedSourceUuids = <String>[];
  final List<String> exploredSourceUuids = <String>[];

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async {
    searchedSourceUuids.add(source.uuid);
    if (onSearch != null) return onSearch!(source, query, page);
    return const [];
  }

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) async {
    exploredSourceUuids.add(source.uuid);
    if (onExplore != null) return onExplore!(source, page);
    return const [];
  }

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
        chapters: const [],
      );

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
  }) async {
    if (onResolveStream != null) return onResolveStream!(source, chapter);
    return OnlineResolvedStream(streamUrl: chapter.url);
  }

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
    required String keyword,
    String? httpProxy,
  }) async =>
      const OnlineRuleTestReport(ok: true, summary: 'ok');

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async {
    if (onProbeVideoPlayback != null) return onProbeVideoPlayback!(source);
    return const OnlineVideoPlaybackProbeReport(
      ok: true,
      stage: OnlineVideoProbeStage.ok,
      summary: '抽检可播',
    );
  }
}

OnlineRuleSource _videoMacCmsSource({
  required String uuid,
  required String name,
  required String baseUrl,
  bool searchable = true,
}) {
  return OnlineRuleSource(
    uuid: uuid,
    name: name,
    mediaType: MediaType.video,
    baseUrl: baseUrl,
    engineType: OnlineSourceEngineType.maccms,
    engineConfig: {
      'apiType': 1,
      'searchable': searchable,
    },
    enabled: true,
  );
}

Widget _wrapTestApp({
  required ProviderContainer container,
  required Widget home,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: FluentApp(
      locale: const Locale('zh'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  group('P0 Acceptance 1: TVBox searchable=false browse-only discipline', () {
    test('TVBox searchable:0 / false sets isBrowseOnly & excludes keyword search',
        () async {
      final tvboxJson = jsonEncode({
        'sites': [
          {
            'key': 'browse_only_site',
            'name': 'BrowseOnlyDemo',
            'type': 1,
            'api': 'https://browse.example.invalid/api.php/provide/vod/',
            'searchable': 0,
          },
          {
            'key': 'searchable_site',
            'name': 'SearchableDemo',
            'type': 1,
            'api': 'https://search.example.invalid/api.php/provide/vod/',
            'searchable': 1,
          },
        ],
      });

      final parsed = OnlineSourceAdapters.parseAny(tvboxJson);
      expect(parsed.sources, hasLength(2));

      final browseOnly = parsed.sources[0].copyWith(uuid: 'src-browse-only');
      final searchable = parsed.sources[1].copyWith(uuid: 'src-searchable');

      expect(browseOnly.isSearchDisabled, isTrue);
      expect(browseOnly.hasSearch, isFalse);
      expect(browseOnly.hasExplore, isTrue);
      expect(browseOnly.isBrowseOnly, isTrue);

      expect(searchable.isSearchDisabled, isFalse);
      expect(searchable.hasSearch, isTrue);
      expect(searchable.isBrowseOnly, isFalse);

      // Verify keyword search sends ZERO requests to the browse-only source,
      // while Discover/Explore still loads items from it.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final svc = _ControlledOnlineService(
        onSearch: (src, query, _) async => [
          OnlineSearchResult(
            sourceUuid: src.uuid,
            sourceName: src.name,
            mediaType: MediaType.video,
            title: 'SeriesAlpha',
            detailUrl: '${src.baseUrl}?id=101',
          ),
        ],
        onExplore: (src, _) async => [
          OnlineSearchResult(
            sourceUuid: src.uuid,
            sourceName: src.name,
            mediaType: MediaType.video,
            title: 'DiscoverShowBeta',
            detailUrl: '${src.baseUrl}?id=202',
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(onlineDiscoverProvider.notifier);
      ctrl.setQuery('SeriesAlpha');
      final searchOk = await ctrl.runSearch([browseOnly, searchable]);
      expect(searchOk, isTrue);
      expect(svc.searchedSourceUuids, equals(['src-searchable']));
      expect(svc.searchedSourceUuids, isNot(contains('src-browse-only')));

      // Selecting the browse-only source and running Discover/Explore succeeds.
      ctrl.setSourceUuid(browseOnly.uuid);
      final exploreOk = await ctrl.runExplore([browseOnly, searchable]);
      expect(exploreOk, isTrue);
      expect(svc.exploredSourceUuids, contains('src-browse-only'));
      expect(
        container.read(onlineDiscoverProvider).results.first.item.title,
        'DiscoverShowBeta',
      );

      // Batch validator also respects searchable=false (probes explore, 0 search calls).
      final validator = OnlineSourceValidator(service: svc);
      final checkRes = await validator.checkSource(
        browseOnly,
        probeKeywords: const ['custom_kw'],
      );
      expect(checkRes.isValid, isTrue);
      expect(checkRes.probeMode, 'explore');
      expect(svc.searchedSourceUuids, isNot(contains('src-browse-only')));
    });
  });

  group('P0 Acceptance 2: Quick validation labels vs playback spot-check', () {
    test(
        'Searchable video source with 404 manifest passes list check as explore/search OK but fails spot-check at manifest stage with host & HTTP 404',
        () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/vod') {
          final ac = req.uri.queryParameters['ac'] ?? 'list';
          if (ac == 'detail') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {
                      'vod_id': 1,
                      'vod_name': 'SeriesManifest404',
                      'vod_play_from': 'RouteAlpha',
                      'vod_play_url': '第01集\$$base/hls/dead.m3u8',
                    },
                  ],
                }),
              );
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {
                      'vod_id': 1,
                      'vod_name': 'SeriesManifest404',
                      'vod_remarks': '1080P',
                    },
                  ],
                }),
              );
          }
          await req.response.close();
          return;
        }
        if (path == '/hls/dead.m3u8') {
          req.response.statusCode = HttpStatus.notFound;
          req.response.write('Not Found');
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(followSystemProxy: false);
      final src = _videoMacCmsSource(
        uuid: 'vid-404',
        name: 'BadManifestDemo',
        baseUrl: '$base/api/vod',
      );

      // Lightweight quick validation probes list only (explore -> probeMode == 'explore').
      final validator = OnlineSourceValidator(service: client);
      final quick = await validator.checkSource(src);
      expect(quick.isValid, isTrue);
      expect(quick.probeMode, 'explore');

      // On-demand video spot-check fetches manifest and pinpoints stage + host + HTTP 404.
      final probe = await client.probeVideoPlayback(source: src);
      expect(probe.ok, isFalse);
      expect(probe.stage, OnlineVideoProbeStage.manifest);
      expect(probe.host, '127.0.0.1');
      expect(probe.httpStatus, HttpStatus.notFound);
      expect(probe.summary, contains('播放清单'));
      expect(probe.summary, contains('404'));
    }, _RealHttpOverrides()));

    test(
        'probeVideoPlayback verifies HLS first segment, MP4 byte-range prefix, and multi-route fallback when route 1 returns 404',
        () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';
      String? observedMp4RangeHeader;
      String? observedSegRangeHeader;

      // Minimal valid MPEG-TS sync payload (3 * 188 bytes)
      final fakeTsBytes = Uint8List(188 * 4);
      for (var i = 0; i < 4; i++) {
        fakeTsBytes[i * 188] = 0x47;
      }
      // Minimal fake MP4 ftyp prefix
      final fakeMp4Bytes = Uint8List(4096)
        ..[4] = 0x66
        ..[5] = 0x74
        ..[6] = 0x79
        ..[7] = 0x70;

      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/multi') {
          final ac = req.uri.queryParameters['ac'] ?? 'list';
          if (ac == 'detail') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {
                      'vod_id': 7,
                      'vod_name': 'MultiRouteWork',
                      'vod_play_from': r'RouteDead$$$RouteAlive',
                      'vod_play_url':
                          '第01集\$$base/hls/route1.m3u8\$\$\$第01集\$$base/hls/master.m3u8',
                    },
                  ],
                }),
              );
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {'vod_id': 7, 'vod_name': 'MultiRouteWork'},
                  ],
                }),
              );
          }
          await req.response.close();
          return;
        }
        if (path == '/api/mp4') {
          final ac = req.uri.queryParameters['ac'] ?? 'list';
          if (ac == 'detail') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {
                      'vod_id': 8,
                      'vod_name': 'DirectMp4Work',
                      'vod_play_from': 'DirectMP4',
                      'vod_play_url': '正片\$$base/media/sample.mp4',
                    },
                  ],
                }),
              );
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 1,
                  'list': [
                    {'vod_id': 8, 'vod_name': 'DirectMp4Work'},
                  ],
                }),
              );
          }
          await req.response.close();
          return;
        }
        if (path == '/hls/route1.m3u8') {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
        if (path == '/hls/master.m3u8') {
          req.response
            ..statusCode = HttpStatus.ok
            ..write(
              '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1200000\nvariant.m3u8\n',
            );
          await req.response.close();
          return;
        }
        if (path == '/hls/variant.m3u8') {
          req.response
            ..statusCode = HttpStatus.ok
            ..write('#EXTM3U\n#EXTINF:4.0,\nseg0.ts\n#EXT-X-ENDLIST\n');
          await req.response.close();
          return;
        }
        if (path == '/hls/seg0.ts') {
          observedSegRangeHeader = req.headers.value(HttpHeaders.rangeHeader);
          req.response
            ..statusCode = HttpStatus.partialContent
            ..add(fakeTsBytes);
          await req.response.close();
          return;
        }
        if (path == '/media/sample.mp4') {
          observedMp4RangeHeader = req.headers.value(HttpHeaders.rangeHeader);
          req.response
            ..statusCode = HttpStatus.partialContent
            ..add(fakeMp4Bytes);
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(followSystemProxy: false);

      // Multi-route: RouteDead returns 404, RouteAlive resolves master->variant->seg0.ts -> OK!
      final multiSrc = _videoMacCmsSource(
        uuid: 'vid-multi',
        name: 'MultiRouteDemo',
        baseUrl: '$base/api/multi',
      );
      final multiProbe = await client.probeVideoPlayback(source: multiSrc);
      expect(multiProbe.ok, isTrue);
      expect(multiProbe.stage, OnlineVideoProbeStage.ok);
      expect(multiProbe.routesTried, 2);
      expect(multiProbe.testedRoute, 'RouteAlive');
      expect(multiProbe.bytesRead, fakeTsBytes.length);
      expect(multiProbe.priorRouteWarning, contains('404'));
      expect(observedSegRangeHeader, startsWith('bytes=0-'));

      // Direct MP4: reads only small range prefix
      final mp4Src = _videoMacCmsSource(
        uuid: 'vid-mp4',
        name: 'DirectMp4Demo',
        baseUrl: '$base/api/mp4',
      );
      final mp4Probe = await client.probeVideoPlayback(source: mp4Src);
      expect(mp4Probe.ok, isTrue);
      expect(mp4Probe.stage, OnlineVideoProbeStage.ok);
      expect(mp4Probe.bytesRead, fakeMp4Bytes.length);
      expect(observedMp4RangeHeader, startsWith('bytes=0-'));
    }, _RealHttpOverrides()));

    testWidgets(
        'Source Manager shows Browse-Only badge, step-explicit validation badges, and on-demand video spot-check without marking source invalid',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      final browseSrc = await repo.upsertSource(
        _videoMacCmsSource(
          uuid: 'browse-v1',
          name: 'BrowseOnlyVideo',
          baseUrl: 'https://browse.example.invalid/api',
          searchable: false,
        ),
      );
      final searchOnlyBook = await repo.upsertSource(
        const OnlineRuleSource(
          uuid: 'search-b1',
          name: 'SearchOnlyBook',
          mediaType: MediaType.book,
          baseUrl: 'https://books.example.invalid',
          searchUrl: '/search?q={{key}}',
          searchRule: OnlineListRule(list: '.item', title: 'a@text', url: 'a@href'),
          enabled: true,
        ),
      );

      final svc = _ControlledOnlineService(
        onExplore: (src, _) async => [
          OnlineSearchResult(
            sourceUuid: src.uuid,
            sourceName: src.name,
            mediaType: src.mediaType,
            title: 'DiscoverHit',
            detailUrl: '${src.baseUrl}/d1',
          ),
        ],
        onSearch: (src, _, _) async => [
          OnlineSearchResult(
            sourceUuid: src.uuid,
            sourceName: src.name,
            mediaType: src.mediaType,
            title: 'SearchHit',
            detailUrl: '${src.baseUrl}/s1',
          ),
        ],
        onProbeVideoPlayback: (src) async => const OnlineVideoPlaybackProbeReport(
          ok: false,
          stage: OnlineVideoProbeStage.manifest,
          host: 'cdn.example.invalid',
          httpStatus: 404,
          testedRoute: 'RouteAlpha',
          latencyMs: 95,
          summary: '播放清单阶段失败（cdn.example.invalid · HTTP 404）',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _wrapTestApp(
          container: container,
          home: Consumer(
            builder: (context, ref, _) => Center(
              child: FilledButton(
                onPressed: () => showOnlineSourceManagerDialog(
                  context: context,
                  ref: ref,
                ),
                child: const Text('OpenManager'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenManager'));
      await tester.pumpAndSettle();

      // 1. Browse-only source displays the explicit "仅浏览" badge.
      expect(
        find.byKey(Key('online_source_browse_only_badge_${browseSrc.uuid}')),
        findsOneWidget,
      );
      expect(find.text('仅浏览'), findsOneWidget);

      // 2. Quick validation labels distinguish "发现页可用" vs "搜索有结果".
      await tester.tap(find.byKey(const Key('online_validate_sources_btn')));
      await tester.pumpAndSettle();
      // Let any completion toast auto-dismiss cleanly.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(
        find.byKey(Key('online_source_badge_valid_${browseSrc.uuid}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('online_source_badge_valid_${searchOnlyBook.uuid}')),
        findsOneWidget,
      );
      expect(find.text('发现页可用'), findsOneWidget);
      expect(find.text('搜索有结果'), findsOneWidget);

      // 3. Select the video source and trigger on-demand "抽检播放": shows
      // stage + host + HTTP 404 WITHOUT flipping the source into invalid cleanup!
      await tester.tap(find.text('BrowseOnlyVideo'));
      await tester.pumpAndSettle();

      final spotBtn = find.byKey(const Key('online_spot_check_playback_btn'));
      expect(spotBtn, findsOneWidget);
      await tester.tap(spotBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('online_spot_check_report_card')),
        findsOneWidget,
      );
      expect(find.textContaining('cdn.example.invalid'), findsWidgets);
      expect(find.textContaining('HTTP 404'), findsWidgets);

      // Invalid cleanup button must NOT appear because spot-check failure never
      // marks a source invalid.
      expect(
        find.byKey(const Key('online_remove_invalid_sources_btn')),
        findsNothing,
      );
      final persistedList = await repo.getActiveSources();
      final persisted =
          persistedList.firstWhere((s) => s.uuid == browseSrc.uuid);
      expect(persisted.lastError, isNull);
    });
  });

  group('P1: Bounded 6-global / 2-per-host cancellable search queue', () {
    test('rule search preserves literal keywords in JSON, form and URL templates',
        () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <({Map<String, String> params, String body})>[];
      server.listen((request) async {
        requests.add((
          params: request.uri.queryParameters,
          body: await utf8.decoder.bind(request).join(),
        ));
        request.response
          ..headers.contentType = ContentType.json
          ..write('[]');
        await request.response.close();
      });
      final source = OnlineRuleSource(
        uuid: 'echo',
        name: 'Echo',
        mediaType: MediaType.book,
        baseUrl: 'http://127.0.0.1:${server.port}',
        searchUrl: '/list?q={{ Key }}&p={page}',
        searchMethod: 'POST',
        searchBody: '{"text":"prefix {{key}}","page":{{page}}}',
      );
      const keyword = '甲 "乙"\\丙\n&+ {query} {{page}}';
      final client = HttpOnlineSourceClient(followSystemProxy: false);
      for (final candidate in [
        source,
        source.copyWith(searchUrl: '${source.searchUrl},${jsonEncode({
          'method': 'POST',
          'body': {'text': 'prefix {query}', 'page': 2},
        })}'),
        source.copyWith(searchBody: 'text={{key}}&page={page}'),
      ]) {
        await client.search(source: candidate, query: keyword, page: 2);
      }
      expect(requests, hasLength(3));
      for (final request in requests) {
        expect(request.params, {'q': keyword, 'p': '2'});
      }
      for (final request in requests.take(2)) {
        expect(jsonDecode(request.body), {'text': 'prefix $keyword', 'page': 2});
      }
      expect(Uri.splitQueryString(requests.last.body), {'text': keyword, 'page': '2'});
    }, _RealHttpOverrides()));

    test('a podcast feed does not fetch or repeat the show past page one', () async {
      final source = OnlineRuleSource(
        uuid: 'feed', name: 'Feed', mediaType: MediaType.audio,
        engineType: OnlineSourceEngineType.podcastRss,
        baseUrl: 'https://example.invalid/feed.xml',
      );
      final client = HttpOnlineSourceClient(followSystemProxy: false);
      expect(await client.search(source: source, query: 'example', page: 2), isEmpty);
      expect(await client.explore(source: source, page: 2), isEmpty);
    });

    test('OPDS searches relative templates and prefers Atom over HTML',
        () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final keywords = <String?>[];
      server.listen((request) async {
        final path = request.uri.path;
        request.response.headers.contentType = ContentType('application', 'xml');
        switch (path) {
          case '/catalog/direct':
            request.response.write('<feed><link rel="search" type="application/atom+xml" '
                'href="find?q={searchTerms}"/></feed>');
          case '/catalog/descriptor':
            request.response.write('<feed><link rel="search" type="application/opensearchdescription+xml" '
                'href="search.xml"/></feed>');
          case '/catalog/search.xml':
            request.response.write('<os:OpenSearchDescription xmlns:os="http://a9.com/-/spec/opensearch/1.1/">'
                '<os:Url type="text/html" template="site?q={searchTerms}"/>'
                '<os:Url type="application/atom+xml" template="find?q={searchTerms}"/>'
                '</os:OpenSearchDescription>');
          case '/catalog/find':
            keywords.add(request.uri.queryParameters['q']);
            request.response.write('<feed><entry><title>Example</title>'
                '<link rel="http://opds-spec.org/acquisition" type="text/plain" href="item.txt"/>'
                '</entry></feed>');
          default:
            request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
      final client = HttpOnlineSourceClient(followSystemProxy: false);
      const keyword = '示例 + &';
      for (final path in ['direct', 'descriptor']) {
        final source = OnlineRuleSource(
          uuid: path, name: 'OPDS', mediaType: MediaType.book,
          engineType: OnlineSourceEngineType.opds,
          baseUrl: 'http://127.0.0.1:${server.port}/catalog/$path',
        );
        final hits = await client.search(source: source, query: keyword);
        expect(hits.single.title, 'Example');
      }
      expect(keywords, [keyword, keyword]);
    }, _RealHttpOverrides()));

    for (final edit in ['keyword', 'clear', 'source', 'media type']) {
      test('changing $edit invalidates the old page without submitting', () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final sources = [
          for (var index = 0; index < 4; index++)
            _videoMacCmsSource(
              uuid: 'source-$index',
              name: 'Source $index',
              baseUrl: 'https://same.example.invalid/$index',
            ),
        ];
        final slow = Completer<List<OnlineSearchResult>>();
        final svc = _ControlledOnlineService(onSearch: (source, query, page) {
          if (source == sources.first) {
            return Future.value([
              OnlineSearchResult(
                sourceUuid: source.uuid,
                sourceName: source.name,
                mediaType: source.mediaType,
                title: query,
                detailUrl: '${source.baseUrl}/$page',
              ),
            ]);
          }
          return slow.future;
        });
        final container = ProviderContainer(overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ]);
        addTearDown(container.dispose);
        final ctrl = container.read(onlineDiscoverProvider.notifier);
        OnlineDiscoverState listing() => container.read(onlineDiscoverProvider);

        ctrl.setQuery('first');
        final pending = ctrl.runSearch(sources, pageOverride: 2);
        await Future<void>.delayed(Duration.zero);
        expect(listing().results, hasLength(1));
        expect(svc.searchedSourceUuids, hasLength(3));
        switch (edit) {
          case 'keyword':
            ctrl.setQuery('second');
          case 'clear':
            ctrl.clearQuery();
          case 'source':
            ctrl.setSourceUuid(sources.last.uuid);
          case 'media type':
            ctrl.setMediaType(MediaType.audio);
        }
        expect(listing().searching, isFalse);
        expect(listing().hasExecutedQuery, isFalse);
        expect(listing().page, 1);
        expect(listing().totalSourcesInFlight, 0);
        expect(listing().completedSourcesInFlight, 0);
        expect(listing().results, isEmpty);
        expect(listing().aggregatedResults, isEmpty);
        expect(await ctrl.changePage(sources, 1), isFalse);
        slow.completeError(StateError('late response'));
        await pending;
        await Future<void>.delayed(Duration.zero);
        expect(listing().errors, isEmpty);
        expect(svc.searchedSourceUuids, hasLength(3));
      });
    }

    test('empty page permits back, not next; unsupported mode clears old hits', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final browse = _videoMacCmsSource(
        uuid: 'browse', name: 'Browse', baseUrl: 'https://example.invalid',
        searchable: false,
      );
      final svc = _ControlledOnlineService(onExplore: (source, page) async => [
        if (page == 1)
          OnlineSearchResult(
            sourceUuid: source.uuid, sourceName: source.name,
            mediaType: source.mediaType, title: 'Example', detailUrl: '/1',
          ),
      ]);
      final container = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onlineSourceServiceProvider.overrideWithValue(svc),
      ]);
      addTearDown(container.dispose);
      final ctrl = container.read(onlineDiscoverProvider.notifier);
      ctrl.setQuery('example');
      await ctrl.runExplore([browse]);
      expect(await ctrl.changePage([browse], 1), isTrue);
      expect(await ctrl.changePage([browse], 1), isFalse);
      expect(await ctrl.changePage([browse], -1), isTrue);
      expect(container.read(onlineDiscoverProvider).results, hasLength(1));
      expect(await ctrl.runSearch([browse]), isFalse);
      final state = container.read(onlineDiscoverProvider);
      expect(state.results, isEmpty);
      expect(state.isExploreMode, isFalse);
      expect(state.canGoForward, isFalse);
      expect(svc.searchedSourceUuids, isEmpty);
      expect(svc.exploredSourceUuids, hasLength(3));
    });

    test('enforces max 6 global and max 2 per host concurrency simultaneously',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      // 18 sources distributed across 4 hosts (5 + 5 + 5 + 3).
      final sources = <OnlineRuleSource>[
        for (var i = 0; i < 18; i++)
          _videoMacCmsSource(
            uuid: 'q-src-$i',
            name: 'Source $i',
            baseUrl: 'https://host${i % 4}.example.invalid/api/$i',
          ),
      ];

      var activeGlobal = 0;
      var maxGlobal = 0;
      final activeByHost = <String, int>{};
      final maxByHost = <String, int>{};
      final started = <String>[];
      final gates = <Completer<void>>[];

      final svc = _ControlledOnlineService(
        onSearch: (src, query, _) async {
          final host = Uri.parse(src.baseUrl).host;
          started.add(src.uuid);
          activeGlobal++;
          if (activeGlobal > maxGlobal) maxGlobal = activeGlobal;
          activeByHost[host] = (activeByHost[host] ?? 0) + 1;
          if ((activeByHost[host]!) > (maxByHost[host] ?? 0)) {
            maxByHost[host] = activeByHost[host]!;
          }

          final gate = Completer<void>();
          gates.add(gate);
          try {
            await gate.future;
          } finally {
            activeGlobal--;
            activeByHost[host] = (activeByHost[host] ?? 1) - 1;
          }
          return [
            OnlineSearchResult(
              sourceUuid: src.uuid,
              sourceName: src.name,
              mediaType: MediaType.video,
              title: 'Hit ${src.uuid}',
              detailUrl: '${src.baseUrl}/item',
            ),
          ];
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(onlineDiscoverProvider.notifier);
      ctrl.setQuery('demo');
      final searchFuture = ctrl.runSearch(sources);

      // Allow initial wave to dispatch.
      await Future<void>.delayed(Duration.zero);
      expect(activeGlobal, 6);
      expect(maxGlobal, 6);
      for (final count in activeByHost.values) {
        expect(count, lessThanOrEqualTo(2));
      }

      // Release waves until all 18 complete.
      var cursor = 0;
      while (cursor < 18) {
        while (cursor < gates.length) {
          gates[cursor++].complete();
        }
        await Future<void>.delayed(Duration.zero);
      }
      await searchFuture;

      expect(started, hasLength(18));
      expect(maxGlobal, lessThanOrEqualTo(6));
      for (final peak in maxByHost.values) {
        expect(peak, lessThanOrEqualTo(2));
      }
      expect(container.read(onlineDiscoverProvider).searching, isFalse);
      expect(container.read(onlineDiscoverProvider).results, hasLength(18));
    });

    test(
        'stopping search or changing keyword never launches queued tasks and blocks stale results/errors',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final sources = <OnlineRuleSource>[
        for (var i = 0; i < 16; i++)
          _videoMacCmsSource(
            uuid: 'c-src-$i',
            name: 'CancelSrc $i',
            baseUrl: 'https://h$i.example.invalid/api',
          ),
      ];

      final oldQueryGates = <Completer<List<OnlineSearchResult>>>[];
      final oldStarted = <String>[];
      final newStarted = <String>[];

      final svc = _ControlledOnlineService(
        onSearch: (src, query, _) {
          if (query == 'old_keyword') {
            oldStarted.add(src.uuid);
            final c = Completer<List<OnlineSearchResult>>();
            oldQueryGates.add(c);
            return c.future;
          }
          newStarted.add(src.uuid);
          return Future.value([
            OnlineSearchResult(
              sourceUuid: src.uuid,
              sourceName: src.name,
              mediaType: MediaType.video,
              title: 'FreshResult ${src.uuid}',
              detailUrl: '${src.baseUrl}/fresh',
            ),
          ]);
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(onlineDiscoverProvider.notifier);

      // 1. Start old search -> only first 6 start, 10 remain queued.
      ctrl.setQuery('old_keyword');
      final oldFuture = ctrl.runSearch(sources);
      await Future<void>.delayed(Duration.zero);
      expect(oldStarted, hasLength(6));

      // 2. Stop search -> queued 10 must NEVER start, and late old errors/results are ignored.
      ctrl.cancelInFlight();
      await oldFuture;
      expect(container.read(onlineDiscoverProvider).searching, isFalse);

      oldQueryGates[0].completeError(StateError('stale upstream error'));
      for (var i = 1; i < oldQueryGates.length; i++) {
        oldQueryGates[i].complete([
          OnlineSearchResult(
            sourceUuid: sources[i].uuid,
            sourceName: sources[i].name,
            mediaType: MediaType.video,
            title: 'StaleLeak $i',
            detailUrl: 'https://stale.invalid/$i',
          ),
        ]);
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(oldStarted, hasLength(6)); // 0 of the 10 queued items started!
      expect(container.read(onlineDiscoverProvider).results, isEmpty);
      expect(container.read(onlineDiscoverProvider).errors, isEmpty);

      // 3. Preemption by new keyword: start another slow old query, then switch keyword.
      oldStarted.clear();
      oldQueryGates.clear();
      ctrl.setQuery('old_keyword');
      final preemptedOld = ctrl.runSearch(sources);
      await Future<void>.delayed(Duration.zero);
      expect(oldStarted, hasLength(6));

      ctrl.setQuery('new_keyword');
      final freshFuture = ctrl.runSearch(sources);
      await preemptedOld;
      await freshFuture;

      // Late completion/failure of preempted old tasks must NEVER overwrite new query state.
      oldQueryGates.first.completeError(StateError('preempted error'));
      for (var i = 1; i < oldQueryGates.length; i++) {
        oldQueryGates[i].complete([
          OnlineSearchResult(
            sourceUuid: sources[i].uuid,
            sourceName: sources[i].name,
            mediaType: MediaType.video,
            title: 'OldLeak $i',
            detailUrl: 'https://old.invalid/$i',
          ),
        ]);
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(oldStarted, hasLength(6));
      expect(newStarted, hasLength(16));
      final finalState = container.read(onlineDiscoverProvider);
      expect(finalState.query, 'new_keyword');
      expect(finalState.errors, isEmpty);
      expect(
        finalState.results.every((r) => r.item.title.startsWith('FreshResult')),
        isTrue,
      );
    });
  });

  group('P1 Acceptance 3: Objective diagnostics & per-route failure recovery',
      () {
    test('LocalHlsProxyServer reports objective 404/403 and non-firewall reset diagnostics',
        () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/missing.m3u8') {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
        if (req.uri.path == '/denied.m3u8') {
          req.response.statusCode = HttpStatus.forbidden;
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final proxy = LocalHlsProxyServer();
      addTearDown(proxy.dispose);

      final httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));

      // 404 manifest
      final url404 = await proxy.registerHlsStream(
        upstreamUrl: 'http://127.0.0.1:${server.port}/missing.m3u8',
        followSystemProxy: false,
      );
      final r404 = await (await httpClient.getUrl(Uri.parse(url404))).close();
      await r404.drain<void>();
      final diag404 = proxy.getLastErrorForProxyUrl(url404) ?? '';
      expect(diag404, contains('不存在'));
      expect(diag404, contains('404'));
      expect(diag404, isNot(contains('防火墙')));

      // 403 manifest
      final url403 = await proxy.registerHlsStream(
        upstreamUrl: 'http://127.0.0.1:${server.port}/denied.m3u8',
        followSystemProxy: false,
      );
      final r403 = await (await httpClient.getUrl(Uri.parse(url403))).close();
      await r403.drain<void>();
      final diag403 = proxy.getLastErrorForProxyUrl(url403) ?? '';
      expect(diag403, contains('被拒绝'));
      expect(diag403, contains('403'));
      expect(diag403, isNot(contains('防火墙')));

      // Connection reset & TLS handshake errors MUST NOT assert "防火墙"
      final resetDiag = LocalHlsProxyServer.formatUpstreamTransportError(
        'https://cdn.example.invalid/live.m3u8',
        const SocketException('Connection reset by peer'),
      );
      expect(resetDiag, contains('连接中断'));
      expect(resetDiag, isNot(contains('防火墙')));

      final tlsDiag = LocalHlsProxyServer.formatUpstreamTransportError(
        'https://cdn.example.invalid/live.m3u8',
        const HandshakeException('Handshake error in client'),
      );
      expect(tlsDiag, contains('TLS 握手失败'));
      expect(tlsDiag, isNot(contains('防火墙')));
    }, _RealHttpOverrides()));

    test('findRouteCandidatesForEpisode matches same episode across distinct routes',
        () {
      final playlist = const [
        VideoPlaylistItem(title: '[线路甲] 第01集', relativePath: ''),
        VideoPlaylistItem(title: '[线路甲] 第02集', relativePath: ''),
        VideoPlaylistItem(title: '[线路乙] 第01集', relativePath: ''),
        VideoPlaylistItem(title: '[线路乙] 第02集', relativePath: ''),
        VideoPlaylistItem(title: '[线路丙] EP02', relativePath: ''),
      ];
      final routes = VideoPlayerPage.findRouteCandidatesForEpisode(playlist, 1);
      expect(routes, hasLength(3));
      expect(routes[0].routeName, '线路甲');
      expect(routes[0].playlistIndex, 1);
      expect(routes[0].isCurrent, isTrue);
      expect(routes[1].routeName, '线路乙');
      expect(routes[1].playlistIndex, 3);
      expect(routes[1].isCurrent, isFalse);
      expect(routes[2].routeName, '线路丙');
      expect(routes[2].playlistIndex, 4);
      expect(routes[2].isCurrent, isFalse);
    });

    testWidgets(
        'VideoPlayerPage switches from failed route 1 (HTTP 404) to healthy route 2 on same source without marking source invalid',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);
      final src = await repo.upsertSource(
        _videoMacCmsSource(
          uuid: 'multi-route-vid',
          name: 'MultiRoutePlayerDemo',
          baseUrl: 'https://multi.example.invalid/api',
        ),
      );

      final resolvedUrls = <String>[];
      final svc = _ControlledOnlineService(
        onResolveStream: (source, chapter) async {
          resolvedUrls.add(chapter.url);
          if (chapter.url.contains('dead-route')) {
            throw StateError(
              'HTTP 404 (https://cdn1.example.invalid/dead-route/index.m3u8)',
            );
          }
          return OnlineResolvedStream(
            streamUrl: 'https://cdn2.example.invalid/good-route/index.m3u8',
            isHlsStream: true,
          );
        },
      );

      final playlist = [
        VideoPlaylistItem(
          title: '[线路甲] 第01集',
          relativePath: '',
          badge: '1',
          onlineSource: src,
          onlineChapter: const OnlineChapter(
            index: 0,
            title: '[线路甲] 第01集',
            url: 'https://cdn1.example.invalid/dead-route/index.m3u8',
          ),
        ),
        VideoPlaylistItem(
          title: '[线路乙] 第01集',
          relativePath: '',
          badge: '2',
          onlineSource: src,
          onlineChapter: const OnlineChapter(
            index: 1,
            title: '[线路乙] 第01集',
            url: 'https://cdn2.example.invalid/good-route/index.m3u8',
          ),
        ),
      ];

      final entry = MediaItemWithProgress(
        item: MediaItem(
          uuid: 'online-video-multi-1',
          sourceUuid: src.uuid,
          mediaType: MediaType.video,
          subType: MediaSubType.videoCollection,
          title: 'SeriesMultiRoute',
          relativePath: 'https://multi.example.invalid/detail/1',
          fileSize: 0,
          fileModifiedAt: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
        sourceRootPath: '',
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(svc),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _wrapTestApp(
          container: container,
          home: VideoPlayerPage(
            entry: entry,
            playlist: playlist,
            initialIndex: 1,
            activeOnlineSource: (
              source: src,
              item: OnlineSearchResult(
                sourceUuid: src.uuid,
                sourceName: src.name,
                mediaType: MediaType.video,
                title: 'SeriesMultiRoute',
                detailUrl: 'https://multi.example.invalid/detail/1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the Sources drawer -> verify "当前源线路" pills show both routes.
      await tester.tap(find.byKey(const Key('video_player_switch_source_btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('video_player_routes_section')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('video_player_route_option_0')), findsOneWidget);
      expect(find.byKey(const Key('video_player_route_option_1')), findsOneWidget);

      // Switch to Route 1 (which returns HTTP 404) -> triggers objective error
      // overlay with BOTH "换线路（线路乙）" & "换同作品源" buttons!
      await tester.tap(find.byKey(const Key('video_player_route_option_0')));
      await tester.pumpAndSettle();

      expect(find.textContaining('当前播放地址不存在'), findsOneWidget);
      expect(find.textContaining('HTTP 404'), findsOneWidget);
      expect(find.textContaining('防火墙'), findsNothing);
      final switchRouteBtn =
          find.byKey(const Key('video_playback_error_switch_route_btn'));
      final switchSourceBtn =
          find.byKey(const Key('video_playback_error_switch_source_btn'));
      expect(switchRouteBtn, findsOneWidget);
      expect(switchSourceBtn, findsOneWidget);
      expect(find.text('换线路（线路乙）'), findsOneWidget);

      // Tapping "换线路" switches directly to Route 2 -> succeeds & clears error overlay!
      await tester.tap(switchRouteBtn);
      await tester.pumpAndSettle();

      expect(
        resolvedUrls,
        equals([
          'https://cdn1.example.invalid/dead-route/index.m3u8',
          'https://cdn2.example.invalid/good-route/index.m3u8',
        ]),
      );
      expect(
        find.byKey(const Key('video_playback_error_switch_route_btn')),
        findsNothing,
      );
      expect(find.textContaining('当前播放地址不存在'), findsNothing);

      // Single-route playback failure must NEVER pollute OnlineSourceRepository.lastError.
      final persistedList = await repo.getActiveSources();
      final persisted = persistedList.firstWhere((s) => s.uuid == src.uuid);
      expect(persisted.lastError, isNull);

      // Drain OSD auto-hide timer cleanly before test teardown.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });
}
