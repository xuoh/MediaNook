import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/local_hls_proxy_server.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_mini_player_bar.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_now_playing_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';

class _TestAudioPlaybackController extends AudioPlaybackController {
  _TestAudioPlaybackController(this._fixedState);

  final AudioPlaybackState _fixedState;

  @override
  AudioPlaybackState build() => _fixedState;
}

void main() {
  group('v4.3.0: LocalHlsProxyServer & TVBox MacCMS m3u8 Support', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('strips fake PNG prefix before MPEG-TS sync packets and leaves clean TS / fMP4 intact', () {
      final cleanTs = Uint8List(188 * 4);
      for (var i = 0; i < 4; i++) {
        cleanTs[i * 188] = 0x47;
      }
      expect(LocalHlsProxyServer.findMpegTsSyncOffset(cleanTs), 0);

      final fakePngPrefix = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      ]);
      final padded = Uint8List.fromList([...fakePngPrefix, ...cleanTs]);
      expect(
        LocalHlsProxyServer.findMpegTsSyncOffset(padded),
        fakePngPrefix.length,
      );

      final fmp4 = Uint8List(600);
      fmp4.setRange(4, 8, 'ftyp'.codeUnits);
      expect(LocalHlsProxyServer.findMpegTsSyncOffset(fmp4), 0);
    });

    test('rewrites master playlists, AES-128 keys, init maps, and unwraps HTML/query m3u8 wrappers', () {
      const master = '''#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=2400000
hd/variant.m3u8
''';
      final rewrittenMaster = LocalHlsProxyServer.rewriteM3u8Manifest(
        manifestText: master,
        baseUri: Uri.parse('https://cdn.example.invalid/vod/master.m3u8'),
        proxyBaseUrl: 'http://127.0.0.1:9999/hls/tok',
        sessionId: 's1',
      );
      expect(rewrittenMaster, contains('http://127.0.0.1:9999/hls/tok/manifest.m3u8?sid=s1&u='));

      const media = '''#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="enc.key"
#EXT-X-MAP:URI="init.mp4"
#EXTINF:4.0,
seg0.png
#EXT-X-ENDLIST
''';
      final rewrittenMedia = LocalHlsProxyServer.rewriteM3u8Manifest(
        manifestText: media,
        baseUri: Uri.parse('https://cdn.example.invalid/vod/hd/variant.m3u8'),
        proxyBaseUrl: 'http://127.0.0.1:9999/hls/tok',
        sessionId: 's1',
      );
      expect(rewrittenMedia, contains('URI="http://127.0.0.1:9999/hls/tok/key?sid=s1&u='));
      expect(rewrittenMedia, contains('URI="http://127.0.0.1:9999/hls/tok/seg.ts?sid=s1&u='));
      expect(
        LocalHlsProxyServer.unwrapEmbeddedStreamParam(
          'https://player.example.invalid/?url=https://cdn.example.invalid/stream/index.m3u8',
        ),
        'https://cdn.example.invalid/stream/index.m3u8',
      );
      expect(
        LocalHlsProxyServer.extractPlayableUrlFromHtml(
          '<script>var playUrl = "https:\\/\\/cdn.example.invalid\\/live\\/play.m3u8?tk=1";</script>',
          'https://player.example.invalid/share/99',
        ),
        'https://cdn.example.invalid/live/play.m3u8?tk=1',
      );
    });

    test('loopback LocalHlsProxyServer proxies nested m3u8, injects headers, strips fake PNG padding, and MacCMS client sniffs wrapper pages', () async {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(upstream.close);
      final base = 'http://127.0.0.1:${upstream.port}';

      final observedHeaders = <String, String>{};
      final tsPayload = Uint8List(188 * 4);
      for (var i = 0; i < 4; i++) {
        tsPayload[i * 188] = 0x47;
        tsPayload[i * 188 + 1] = 0x40;
      }
      final pngPrefix = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      ]);

      upstream.listen((req) async {
        if (req.uri.path == '/share/ep1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write('<script>const src="$base/hls/index.m3u8";</script>');
        } else if (req.uri.path == '/hls/index.m3u8') {
          observedHeaders['ua'] = req.headers.value('user-agent') ?? '';
          observedHeaders['ref'] = req.headers.value('referer') ?? '';
          req.response.headers.set('Content-Type', 'application/vnd.apple.mpegurl');
          req.response.write('''#EXTM3U
#EXT-X-VERSION:3
#EXT-X-KEY:METHOD=AES-128,URI="secret.key"
#EXTINF:4.0,
chunk.png
#EXT-X-ENDLIST
''');
        } else if (req.uri.path == '/hls/secret.key') {
          req.response.add(List<int>.filled(16, 0xAB));
        } else if (req.uri.path == '/hls/chunk.png') {
          req.response.headers.set('Content-Type', 'image/png');
          req.response.add([...pngPrefix, ...tsPayload]);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(
        followSystemProxy: false,
        allowLoopbackForJsTest: true,
      );
      final cmsSource = OnlineRuleSource(
        uuid: 'cms-test-1',
        name: 'Demo CMS',
        mediaType: MediaType.video,
        baseUrl: '$base/api.php/provide/vod',
        engineType: OnlineSourceEngineType.maccms,
      );
      final resolved = await client.resolveStream(
        source: cmsSource,
        chapter: OnlineChapter(index: 0, title: 'EP 1', url: '$base/share/ep1'),
      );
      expect(resolved.streamUrl, '$base/hls/index.m3u8');
      expect(resolved.isHlsStream, isTrue);
      expect(resolved.headers['User-Agent'], contains('Chrome/'));

      final proxy = LocalHlsProxyServer();
      addTearDown(proxy.dispose);
      final proxiedManifestUrl = await proxy.registerHlsStream(
        upstreamUrl: resolved.streamUrl,
        headers: resolved.headers,
        followSystemProxy: false,
      );

      final httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));

      final mReq = await httpClient.getUrl(Uri.parse(proxiedManifestUrl));
      final mResp = await mReq.close();
      final mText = await utf8.decodeStream(mResp);
      expect(mResp.statusCode, 200);
      expect(observedHeaders['ua'], contains('Chrome/'));
      expect(observedHeaders['ref'], '$base/share/ep1');

      final segUrl = RegExp(r'http://127\.0\.0\.1:\d+/hls/[^\s]+/seg\.ts\?[^\s]+')
          .firstMatch(mText)
          ?.group(0);
      expect(segUrl, isNotNull);

      final sReq = await httpClient.getUrl(Uri.parse(segUrl!));
      final sResp = await sReq.close();
      final sBytes = await sResp.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      expect(sResp.statusCode, 200);
      expect(sResp.headers.value(HttpHeaders.contentTypeHeader), 'video/mp2t');
      // Fake 16-byte PNG header must be stripped so stream starts cleanly with 0x47!
      expect(sBytes.length, tsPayload.length);
      expect(sBytes[0], 0x47);
      expect(sBytes[188], 0x47);
    });

    test('LocalHlsProxyServer forwards Range/206 for fMP4, retries 403 without Referer, and records clear firewall diagnostics', () async {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(upstream.close);
      final base = 'http://127.0.0.1:${upstream.port}';

      var manifestAttempts = 0;
      upstream.listen((req) async {
        if (req.uri.path == '/strict/index.m3u8') {
          manifestAttempts++;
          if (req.headers.value('referer') != null) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }
          req.response.headers.set('Content-Type', 'application/vnd.apple.mpegurl');
          req.response.write('#EXTM3U\n#EXTINF:4.0,\nmain.mp4\n#EXT-X-ENDLIST\n');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/strict/main.mp4') {
          final range = req.headers.value(HttpHeaders.rangeHeader);
          if (range == 'bytes=10-19') {
            req.response.statusCode = HttpStatus.partialContent;
            req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes 10-19/100');
            req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
            req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
            req.response.add(List<int>.generate(10, (i) => i + 10));
          } else {
            req.response.statusCode = HttpStatus.badRequest;
          }
          await req.response.close();
          return;
        }
        if (req.uri.path == '/waf/index.m3u8') {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.contentType = ContentType.html;
          req.response.write('<html><head><title>Website firewalls</title></head></html>');
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final proxy = LocalHlsProxyServer();
      addTearDown(proxy.dispose);
      final hc = HttpClient();
      addTearDown(() => hc.close(force: true));

      // 1. 403 Referer retry + Range/206 forwarding
      final strictUrl = await proxy.registerHlsStream(
        upstreamUrl: '$base/strict/index.m3u8',
        headers: {'Referer': 'https://blocked.example.invalid/'},
        followSystemProxy: false,
      );
      final mResp = await (await hc.getUrl(Uri.parse(strictUrl))).close();
      final mText = await utf8.decodeStream(mResp);
      expect(mResp.statusCode, 200);
      expect(manifestAttempts, 2);

      final segUrl = RegExp(r'http://127\.0\.0\.1:\d+/hls/[^\s]+/seg\.ts\?[^\s]+')
          .firstMatch(mText)
          ?.group(0);
      expect(segUrl, isNotNull);

      final rReq = await hc.getUrl(Uri.parse(segUrl!));
      rReq.headers.set(HttpHeaders.rangeHeader, 'bytes=10-19');
      final rResp = await rReq.close();
      final rBytes = await rResp.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      expect(rResp.statusCode, HttpStatus.partialContent);
      expect(rResp.headers.value(HttpHeaders.contentRangeHeader), 'bytes 10-19/100');
      expect(rBytes, List<int>.generate(10, (i) => i + 10));

      // 2. HTML firewall response records clear diagnostic for VideoPlayerPage
      final wafUrl = await proxy.registerHlsStream(
        upstreamUrl: '$base/waf/index.m3u8',
        followSystemProxy: false,
      );
      final wResp = await (await hc.getUrl(Uri.parse(wafUrl))).close();
      await wResp.drain<void>();
      expect(wResp.statusCode, HttpStatus.badGateway);
      final diag = proxy.getLastErrorForProxyUrl(wafUrl);
      expect(diag, isNotNull);
      expect(diag, contains('防火墙'));
    });
  });

  group('v4.3.0: Audio Quality Badge & Buffered Progress Bar', () {
    test('formats Hi-Res, Lossless, LX-resolved, HQ 320k, and local extension badges accurately', () {
      final hiRes = AudioPlaybackController.formatAudioQuality(
        resolvedQuality: 'flac24bit',
        resolvedByLx: true,
        codec: 'flac',
        sampleRate: 96000,
        bitrateBps: 2950000,
      );
      expect(hiRes.badge, 'LX · Hi-Res');
      expect(hiRes.isLossless, isTrue);
      expect(hiRes.details, contains('96 kHz'));
      expect(hiRes.details, contains('2950 kbps'));

      final flac = AudioPlaybackController.formatAudioQuality(
        resolvedQuality: 'flac',
        codec: 'flac',
        sampleRate: 44100,
        bitrateBps: 912000,
      );
      expect(flac.badge, 'FLAC');
      expect(flac.isLossless, isTrue);
      expect(flac.details, contains('44.1 kHz'));

      final mp3 = AudioPlaybackController.formatAudioQuality(
        resolvedQuality: '320k',
        mediaLocator: 'https://audio.example.invalid/track.mp3',
      );
      expect(mp3.badge, 'MP3 320k');
      expect(mp3.isLossless, isFalse);

      final localFlac = AudioPlaybackController.formatAudioQuality(
        mediaLocator: 'album/01_prelude.flac',
      );
      expect(localFlac.badge, 'FLAC');
      expect(localFlac.isLossless, isTrue);
    });

    testWidgets('AudioMiniPlayerBar & AudioNowPlayingPage render quality pill and buffer track', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const sampleTrack = AudioQueueTrack(
        mediaItemUuid: 'online-audio-1',
        sourceRootPath: '',
        relativePath: '',
        title: 'Demo Lossless Aria',
        artist: 'Synth Orchestra',
        albumTitle: 'Studio Masters',
        streamUrl: 'https://cdn.example.invalid/aria.flac',
      );
      const playbackState = AudioPlaybackState(
        queue: [sampleTrack],
        currentIndex: 0,
        isPlaying: true,
        position: Duration(seconds: 40),
        bufferedPosition: Duration(seconds: 120),
        duration: Duration(seconds: 200),
        audioQualityBadge: 'LX · FLAC',
        audioQualityDetails: 'FLAC · 44.1 kHz · 912 kbps · LX',
        isLosslessQuality: true,
      );
      expect(playbackState.bufferedRatio, closeTo(0.6, 0.001));

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          audioPlaybackProvider.overrideWith(
            () => _TestAudioPlaybackController(playbackState),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1. Mini player bar shows quality badge & buffered progress rail.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ScaffoldPage(
              content: Align(
                alignment: Alignment.bottomCenter,
                child: AudioMiniPlayerBar(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mini_player_quality_badge')), findsOneWidget);
      expect(find.text('LX · FLAC'), findsOneWidget);
      expect(find.byKey(const Key('mini_player_buffer_track')), findsOneWidget);

      // 2. Now Playing page shows detailed quality pill & buffered progress rail.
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
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('now_playing_quality_badge')), findsOneWidget);
      expect(find.text('FLAC · 44.1 kHz · 912 kbps · LX'), findsOneWidget);
      expect(find.byKey(const Key('now_playing_buffer_track')), findsOneWidget);
      expect(find.text('已缓冲 60%'), findsOneWidget);
    });
  });

  group('v4.3.0: Source Search (Manager & Enabled Dropdown), Selection Contrast & LX Resolver UX', () {
    testWidgets('OnlineSourceManagerDialog filters sources via search box & keeps soft selection contrast', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final srcRepo = DriftOnlineSourceRepository(db);
      await srcRepo.upsertSource(
        const OnlineRuleSource(
          uuid: '',
          name: 'Alpha Books Hub',
          mediaType: MediaType.book,
          baseUrl: 'https://books.example.invalid',
          searchUrl: 'https://books.example.invalid/s?q={{key}}',
        ),
      );
      await srcRepo.upsertSource(
        OnlineSourceAdapters.parseMusicFreeScript(
          'module.exports = { platform: "Gamma Audio", search: async () => ({ data: [] }), getMediaSource: async () => ({ url: "" }) };',
          sourceUrlHint: 'https://audio.example.invalid/gamma.js',
        )!,
      );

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
            home: Consumer(
              builder: (ctx, ref, _) => Center(
                child: Button(
                  key: const Key('open_mgr_v43'),
                  onPressed: () => showOnlineSourceManagerDialog(
                    context: ctx,
                    ref: ref,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_mgr_v43')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('online_manager_source_search_input')), findsOneWidget);
      expect(find.text('Alpha Books Hub'), findsWidgets);
      expect(find.text('Gamma Audio'), findsWidgets);

      await tester.enterText(
        find.byKey(const Key('online_manager_source_search_input')),
        'Gamma',
      );
      await tester.pumpAndSettle();

      expect(find.text('Gamma Audio'), findsWidgets);
      expect(find.text('Alpha Books Hub'), findsNothing);
    });

    testWidgets('OnlineDiscoverPage separates LX resolver pill from searchable dropdown and supports searching enabled sources', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final srcRepo = DriftOnlineSourceRepository(db);
      await srcRepo.upsertSource(
        OnlineSourceAdapters.parseLxMusicScript(
          '/*! @name Multi Resolver LX */\nglobalThis.lx.on("request", () => "");\nglobalThis.lx.send("inited", {status:true,sources:{wy:{name:"A",actions:["musicUrl"],qualitys:["flac"]}}});',
        )!,
      );
      await srcRepo.upsertSource(
        OnlineSourceAdapters.parseMusicFreeScript(
          'module.exports = { platform: "Delta Music Search", search: async () => ({ data: [] }), getMediaSource: async () => ({ url: "" }) };',
          sourceUrlHint: 'https://audio.example.invalid/delta.js',
        )!,
      );
      await srcRepo.upsertSource(
        OnlineSourceAdapters.parseMusicFreeScript(
          'module.exports = { platform: "Epsilon Radio", search: async () => ({ data: [] }), getMediaSource: async () => ({ url: "" }) };',
          sourceUrlHint: 'https://audio.example.invalid/epsilon.js',
        )!,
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
            home: ScaffoldPage(
              content: OnlineDiscoverPage(initialMediaType: MediaType.audio),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // LX stream-resolver-only source appears as a dedicated status pill, NOT a search source.
      expect(find.byKey(const Key('online_lx_resolver_ready_pill')), findsOneWidget);
      expect(find.text('LX 解析源 (1)'), findsOneWidget);

      // Open enabled-source dropdown and filter using the embedded search input.
      await tester.tap(find.byKey(const Key('online_source_selector_dropdown')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('modern_dropdown_search_input')), findsOneWidget);
      expect(find.text('Delta Music Search'), findsOneWidget);
      expect(find.text('Epsilon Radio'), findsOneWidget);
      expect(find.text('Multi Resolver LX'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('modern_dropdown_search_input')),
        'Epsilon',
      );
      await tester.pumpAndSettle();

      expect(find.text('Epsilon Radio'), findsOneWidget);
      expect(find.text('Delta Music Search'), findsNothing);
    });
  });
}
