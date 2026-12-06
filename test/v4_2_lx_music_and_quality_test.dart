import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/online/online_source_validator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/lrc_parser.dart';
import 'package:media_nook/data/parsers/lx_music_js_runtime.dart';
import 'package:media_nook/data/parsers/musicfree_js_runtime.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';
import 'package:media_nook/presentation/windows/pages/settings/settings_page.dart';

void main() {
  group('v4.2.0: LX Music Adapter, Quality Cascades & Settings Persistence', () {
    test('detects LX Music .js header metadata and infers platform codes', () {
      const sampleLx = r'''
/*!
 * @name Demo Lossless Resolver
 * @description Test LX custom audio script
 * @version v2.1.0
 * @author SynthLab
 * @homepage https://lx.example.invalid/source
 */
const { EVENT_NAMES, on, send } = globalThis.lx;
on(EVENT_NAMES.request, async () => 'https://cdn.example.invalid/demo.flac');
send(EVENT_NAMES.inited, {
  status: true,
  sources: {
    wy: { name: 'NetEase', type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac'] }
  }
});
''';

      expect(OnlineSourceAdapters.looksLikeLxMusicScript(sampleLx), isTrue);
      expect(OnlineSourceAdapters.looksLikeMusicFreeScript(sampleLx), isFalse);
      expect(OnlineSourceAdapters.looksLikeVeneraScript(sampleLx), isFalse);

      final parsed = OnlineSourceAdapters.parseAny(sampleLx);
      expect(parsed.detectedFormat, 'lx_music');
      expect(parsed.sources, hasLength(1));

      final src = parsed.sources.first;
      expect(src.name, 'Demo Lossless Resolver');
      expect(src.engineType, OnlineSourceEngineType.lxMusic);
      expect(src.mediaType, MediaType.audio);
      expect(src.isStreamResolverOnly, isTrue);
      expect(src.hasSearch, isFalse);
      expect(src.hasExplore, isFalse);
      expect(src.usesJsScript, isTrue);
      expect(src.baseUrl, 'https://lx.example.invalid/source');
      expect(src.engineConfig['version'], 'v2.1.0');
      expect(src.engineConfig['author'], 'SynthLab');

      expect(LxMusicJsRuntime.inferPlatformCode('网易云音乐'), 'wy');
      expect(LxMusicJsRuntime.inferPlatformCode('QQ Music'), 'tx');
      expect(LxMusicJsRuntime.inferPlatformCode('Kuwo Synth'), 'kw');
      expect(LxMusicJsRuntime.inferPlatformCode('Kugou Hub'), 'kg');
      expect(LxMusicJsRuntime.inferPlatformCode('Migu Stream'), 'mg');
      expect(
        LxMusicJsRuntime.inferPlatformCode('custom', availableCodes: ['wy']),
        'wy',
      );

      expect(
        OnlineAudioQuality.flac24bit.lxQualityCascade,
        ['flac24bit', 'flac', '320k', '128k'],
      );
      expect(
        OnlineAudioQuality.k320.lxQualityCascade,
        ['320k', '128k', 'flac'],
      );
      expect(
        OnlineAudioQuality.k128.musicFreeQualityCascade,
        ['standard', 'low', 'high'],
      );
    });

    test('persists OnlineSourceSettings audio quality and LX resolver flag in Drift', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftSettingsRepository(db);

      await repo.saveSettings(
        const AppSettings(
          onlineSourceSettings: OnlineSourceSettings(
            preferredAudioQuality: OnlineAudioQuality.flac24bit,
            enableLxMusicResolver: false,
          ),
        ),
      );
      final reloaded = await repo.loadSettings();
      expect(
        reloaded.onlineSourceSettings.preferredAudioQuality,
        OnlineAudioQuality.flac24bit,
      );
      expect(reloaded.onlineSourceSettings.enableLxMusicResolver, isFalse);
    });
  });

  group('v4.2.0: Real Loopback HTTP End-to-End LX Music Tests', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('LX Music .js runs lx.request + utils (md5/aes/zlib/buffer), cascades flac24bit->flac, validates & returns synced lyrics', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      final lxScript = '''
/*!
 * @name Loopback LX Resolver
 * @description End-to-end test LX script
 * @version v2.0.0
 * @author TestRunner
 */
const { EVENT_NAMES, on, send, request, utils } = globalThis.lx;

function httpGet(url, headers) {
  return new Promise((resolve, reject) => {
    request(url, { method: 'GET', headers: headers || {} }, (err, resp, body) => {
      if (err) return reject(err);
      resolve({ resp, body });
    });
  });
}

on(EVENT_NAMES.request, async ({ source, action, info }) => {
  if (action === 'musicUrl') {
    const id = info.musicInfo.songmid || info.musicInfo.id;
    const sig = utils.crypto.md5(source + ':' + id + ':' + info.type);
    const enc = utils.crypto.aesEncrypt(
      utils.buffer.from('ping', 'utf8'),
      'aes-128-ecb',
      utils.buffer.from('1234567890abcdef', 'utf8')
    );
    const deflated = await utils.zlib.deflate(utils.buffer.from('ok', 'utf8'));
    const inflated = await utils.zlib.inflate(deflated);
    const check = utils.buffer.bufToString(inflated, 'utf8');
    const { resp, body } = await httpGet(
      '$base/lx/url?src=' + source + '&id=' + id + '&q=' + info.type + '&sig=' + sig + '&z=' + check + '&aes=' + utils.buffer.bufToString(enc, 'hex')
    );
    if (resp.statusCode !== 200 || !body || !body.url) {
      throw new Error('Quality unavailable: ' + info.type);
    }
    return body.url;
  }
  if (action === 'lyric') {
    const id = info.musicInfo.songmid || info.musicInfo.id;
    const { body } = await httpGet('$base/lx/lyric?id=' + id);
    return body;
  }
  throw new Error('Unsupported action: ' + action);
});

send(EVENT_NAMES.inited, {
  openDevTools: false,
  status: true,
  sources: {
    wy: { name: 'Demo WY', type: 'music', actions: ['musicUrl', 'lyric'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] },
    kw: { name: 'Demo KW', type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac'] }
  }
});
''';

      final requestedQualities = <String>[];
      String? observedSig;
      String? observedZlib;
      String? observedAes;

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/lx/url') {
          final q = req.uri.queryParameters['q'] ?? '';
          requestedQualities.add(q);
          observedSig = req.uri.queryParameters['sig'];
          observedZlib = req.uri.queryParameters['z'];
          observedAes = req.uri.queryParameters['aes'];
          if (q == 'flac24bit') {
            req.response.statusCode = 404;
            req.response.write(jsonEncode({'error': 'no master'}));
          } else {
            final id = req.uri.queryParameters['id'] ?? 'x';
            req.response.write(jsonEncode({
              'url': '$base/audio/$id-$q.flac',
            }));
          }
        } else if (req.uri.path == '/lx/lyric') {
          req.response.write(jsonEncode({
            'lyric': '[00:02.00]Lossless studio verse\n[00:06.00]Chorus melody',
            'tlyric': '[00:02.00]无损录音室主歌\n[00:06.00]副歌旋律',
          }));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final parsed = OnlineSourceAdapters.parseLxMusicScript(lxScript)!
          .copyWith(uuid: 'lx-loopback-1');

      final client = HttpOnlineSourceClient(
        enableJsSandbox: true,
        allowJsNetwork: true,
        followSystemProxy: false,
        allowLoopbackForJsTest: true,
      );

      // 1. Inspect & OnlineSourceValidator check + live testSource.
      final info = await client.inspectLxMusicSource(source: parsed);
      expect(info.platformCodes, containsAll(['wy', 'kw']));
      expect(info.sources['wy']!.qualities, contains('flac24bit'));

      final validator = OnlineSourceValidator(service: client);
      final check = await validator.checkSource(parsed);
      expect(check.isValid, isTrue);
      expect(check.probeMode, 'lx_init');
      expect(check.hitCount, 2);

      final report = await client.testSource(source: parsed, keyword: '');
      expect(report.ok, isTrue);
      expect(report.summary, contains('2 个平台'));

      // 2. Resolve with flac24bit -> automatically cascades to flac!
      final stream = await client.resolveWithLxMusic(
        source: parsed,
        platformHint: '网易云',
        musicInfo: {'id': 'trk-88', 'title': 'Acoustic Suite', 'artist': 'Trio'},
        preferredAudioQuality: OnlineAudioQuality.flac24bit,
      );
      expect(requestedQualities, ['flac24bit', 'flac']);
      expect(stream.streamUrl, '$base/audio/trk-88-flac.flac');
      expect(
        observedSig,
        crypto.md5.convert(utf8.encode('wy:trk-88:flac')).toString(),
      );
      expect(observedZlib, 'ok');
      expect(observedAes, isNotEmpty);

      final lrc = LrcParser.parse(stream.lyricsTextOrUrl ?? '');
      expect(lrc, isNotNull);
      expect(lrc!.isSynced, isTrue);
      expect(lrc.lines.first.text, 'Lossless studio verse');
      expect(lrc.lines.first.translation, '无损录音室主歌');
    });

    test('AudioPlaybackController automatically falls back to & upgrades lossless via enabled LX Music source', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      final mfScript = '''
module.exports = {
  platform: "NetEase Mirror",
  author: "Demo",
  version: "1.0.0",
  supportedSearchType: ["music"],
  async search() { return { isEnd: true, data: [] }; },
  async getMediaSource(item, quality) {
    if (item.id === 'vip-track') {
      throw new Error('VIP restricted');
    }
    return { url: '$base/mf/' + item.id + '-128k.mp3' };
  },
  async getLyric(item) {
    return { rawLrc: '[00:01.00]Synced MusicFree lyric' };
  }
};
''';

      final lxScript = '''
/*!
 * @name Auto LX Upgrader
 * @version v2.0.0
 */
const { EVENT_NAMES, on, send, request } = globalThis.lx;
on(EVENT_NAMES.request, async ({ source, action, info }) => {
  if (action !== 'musicUrl') throw new Error('unsupported');
  return await new Promise((resolve, reject) => {
    request('$base/lx-play/' + source + '/' + info.musicInfo.id + '/' + info.type, {}, (err, resp, body) => {
      if (err || resp.statusCode !== 200) return reject(err || new Error('fail'));
      resolve(body.url);
    });
  });
});
send(EVENT_NAMES.inited, {
  status: true,
  sources: {
    wy: { name: 'WY', type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac'] }
  }
});
''';

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path.startsWith('/lx-play/')) {
          final segs = req.uri.pathSegments;
          final id = segs[2];
          final q = segs[3];
          req.response.write(jsonEncode({'url': '$base/lossless/$id-$q.flac'}));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final srcRepo = DriftOnlineSourceRepository(db);
      final mfSource = await srcRepo.upsertSource(
        OnlineSourceAdapters.parseMusicFreeScript(mfScript)!,
      );
      await srcRepo.upsertSource(
        OnlineSourceAdapters.parseLxMusicScript(lxScript)!,
      );

      final settingsRepo = DriftSettingsRepository(db);
      await settingsRepo.saveSettings(
        const AppSettings(
          onlineSourceSettings: OnlineSourceSettings(
            preferredAudioQuality: OnlineAudioQuality.flac,
            enableLxMusicResolver: true,
          ),
        ),
      );

      final client = HttpOnlineSourceClient(
        enableJsSandbox: true,
        allowJsNetwork: true,
        followSystemProxy: false,
        allowLoopbackForJsTest: true,
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);

      // Wait for settings to hydrate so preferredAudioQuality == flac is active.
      await container.read(appSettingsProvider.future);
      final ctrl = container.read(audioPlaybackProvider.notifier);

      // 1. Track A (normal MusicFree track) upgrades to lossless FLAC via LX Music
      // while keeping MusicFree synced lyrics!
      final trackARef = MusicFreeJsRuntime.encodeItemRef({
        'id': 'normal-track',
        'title': 'Daylight Melody',
        'artist': 'Demo Artist',
        'platform': 'wy',
      });
      await ctrl.playTrackList([
        AudioQueueTrack(
          mediaItemUuid: 'online::${mfSource.uuid}::daylight',
          sourceRootPath: mfSource.normalizedBaseUrl,
          relativePath: trackARef,
          title: 'Daylight Melody',
          artist: 'Demo Artist',
          onlineSourceUuid: mfSource.uuid,
          onlineWorkKey: trackARef,
          onlineChapterUrl: trackARef,
          trackNumber: 0,
        ),
      ], autoResume: false);
      await ctrl.waitForLyricsLoad();
      expect(
        ctrl.lastResolvedOnlineStreamUrl,
        '$base/lossless/normal-track-flac.flac',
      );
      final stA = container.read(audioPlaybackProvider);
      expect(stA.errorMessage, isNull);
      expect(stA.currentLyrics?.lines.first.text, 'Synced MusicFree lyric');

      // 2. Track B (fails on MusicFree) seamlessly falls back to LX Music!
      final trackBRef = MusicFreeJsRuntime.encodeItemRef({
        'id': 'vip-track',
        'title': 'Concert Encore',
        'artist': 'Demo Artist',
        'platform': 'wy',
      });
      await ctrl.playTrackList([
        AudioQueueTrack(
          mediaItemUuid: 'online::${mfSource.uuid}::encore',
          sourceRootPath: mfSource.normalizedBaseUrl,
          relativePath: trackBRef,
          title: 'Concert Encore',
          artist: 'Demo Artist',
          onlineSourceUuid: mfSource.uuid,
          onlineWorkKey: trackBRef,
          onlineChapterUrl: trackBRef,
          trackNumber: 0,
        ),
      ], autoResume: false);
      expect(
        ctrl.lastResolvedOnlineStreamUrl,
        '$base/lossless/vip-track-flac.flac',
      );
      expect(container.read(audioPlaybackProvider).errorMessage, isNull);
    });
  });

  group('v4.2.0: Settings Quality Controls & Manager LX Badge UI', () {
    testWidgets('SettingsPage renders audio quality dropdown & LX toggle and persists selection', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      late Directory tempDir;
      late StoragePathResolver resolver;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('mn_v42_settings_');
        resolver = await StoragePathResolver.initializeForTesting(
          executableDir: p.join(tempDir.path, 'app'),
          defaultDataDir: p.join(tempDir.path, 'data'),
        );
      });
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          storageModeServiceProvider.overrideWithValue(resolver),
          coverStorageProvider.overrideWithValue(resolver),
          coverCacheSizeBytesProvider.overrideWith((_) async => 0),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Library & Sources category where online source settings live.
      await tester.tap(find.text('阅读与媒体库'));
      await tester.pumpAndSettle();

      final qualityFinder = find.byKey(
        const Key('settings_online_audio_quality_dropdown'),
      );
      await tester.ensureVisible(qualityFinder);
      await tester.pumpAndSettle();

      expect(qualityFinder, findsOneWidget);
      expect(
        find.byKey(const Key('settings_lx_resolver_toggle')),
        findsNothing,
      );

      await tester.tap(qualityFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('无损 (FLAC)'));
      await tester.pumpAndSettle();

      final updated = container.read(appSettingsProvider).asData!.value;
      expect(
        updated.onlineSourceSettings.preferredAudioQuality,
        OnlineAudioQuality.flac,
      );
    });

    testWidgets('OnlineSourceManagerDialog renders LX badge for imported LX Music script', (tester) async {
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
          '/*! @name Studio LX Pack */\nglobalThis.lx.on("request", () => "");\nglobalThis.lx.send("inited", {status:true,sources:{}});',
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
                  key: const Key('open_mgr_v42'),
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

      await tester.tap(find.byKey(const Key('open_mgr_v42')));
      await tester.pumpAndSettle();

      expect(find.text('Studio LX Pack'), findsWidgets);
      expect(find.text('LX'), findsOneWidget);
    });
  });

  group('v4.2.1: Obfuscated Plugin Detection, Web Globals, Headers & Binary Probe Regression', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('detects bracket-notation LX scripts, preserves manifest names on obfuscated MusicFree bundles, and unwraps prefixed IDs', () {
      const obfuscatedLx = r'''
/**
 * @name Obfuscated Multi Resolver
 * @version 1.6.4
 * @author SynthPack
 */
var _0x1a = globalThis['lx'];
var _0x2b = require('crypto');
_0x1a['on']('request', async function() { return ''; });
_0x1a['send']('inited', { status: !0x0, sources: { wy: { name: 'Alpha', actions: ['musicUrl'], qualitys: ['128k'] } } });
''';
      expect(OnlineSourceAdapters.looksLikeLxMusicScript(obfuscatedLx), isTrue);
      final lxRes = OnlineSourceAdapters.parseAny(obfuscatedLx);
      expect(lxRes.detectedFormat, 'lx_music');
      expect(lxRes.sources.single.name, 'Obfuscated Multi Resolver');
      expect(lxRes.sources.single.engineType, OnlineSourceEngineType.lxMusic);

      // Obfuscated MusicFree bundle containing an unrelated API payload literal `platform: "pc"`.
      const obfuscatedMf = r'''
var _0x9f = ['exports', 'axios'];
var _ax = require(_0x9f[1]);
var payload = { platform: "pc", ver: 1 };
module[_0x9f[0]] = { search: async function() { return { data: [] }; } };
''';
      expect(
        OnlineSourceAdapters.looksLikeMusicFreeScript(
          obfuscatedMf,
          fileNameHint: 'alpha-audio.plugin.js',
        ),
        isTrue,
      );
      final parsedWithHint = OnlineSourceAdapters.parseMusicFreeScript(
        obfuscatedMf,
        fileNameHint: 'alpha-audio.plugin.js',
        nameHint: '示例音频源 Alpha',
        versionHint: '2.3.1',
        force: true,
      )!;
      expect(parsedWithHint.name, '示例音频源 Alpha');
      expect(parsedWithHint.engineConfig['version'], '2.3.1');

      // Even without nameHint, generic client literals like "pc" should fall back to file stem.
      final parsedNoHint = OnlineSourceAdapters.parseMusicFreeScript(
        obfuscatedMf,
        fileNameHint: 'alpha-audio.plugin.js',
      )!;
      expect(parsedNoHint.name, 'alpha-audio');

      // Subscription manifest entry extractor preserves name & version.
      final entries = OnlineSourceAdapters.extractMusicFreePluginEntries(
        jsonEncode({
          'plugins': [
            {
              'name': '示例音频源 Beta',
              'url': './beta.plugin.js',
              'version': '1.2.3',
            },
          ],
        }),
        'https://plugins.example.invalid/sub/main.json',
      );
      expect(entries, hasLength(1));
      expect(entries.single.name, '示例音频源 Beta');
      expect(entries.single.version, '1.2.3');
      expect(entries.single.url, 'https://plugins.example.invalid/sub/beta.plugin.js');

      // normalizeMusicInfo unwraps prefixed track IDs and nested `_src` metadata.
      final unwrapped = LxMusicJsRuntime.normalizeMusicInfo({
        'id': 'wy_884422',
        '_src': {
          'wy': {'id': 884422},
        },
        'title': 'Demo Song',
        'artist': 'Demo Artist',
      });
      expect(unwrapped['id'], '884422');
      expect(unwrapped['songmid'], '884422');
      expect(unwrapped['name'], 'Demo Song');
      expect(unwrapped['singer'], 'Demo Artist');
    });

    test('LX Music runtime supports watchdog setTimeout, URL, real response headers, manual redirect, and lossless binary ID3 probes', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        if (req.uri.path == '/redir') {
          req.response.statusCode = 302;
          req.response.headers.set('Location', '$base/stream.mp3');
          req.response.headers.set('X-Probe-Token', 'redir-ok');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/stream.mp3') {
          req.response.statusCode = 206;
          req.response.headers.set('Content-Type', 'audio/mpeg; charset=UTF-8');
          req.response.headers.set('Content-Range', 'bytes 0-11/4096000');
          // Real MP3 ID3v2.4 header with null bytes that must NOT be mis-decoded as UTF-16LE.
          req.response.add([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0xFF, 0xFB]);
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final lxScript = '''
/**
 * @name Watchdog & Binary Probe LX
 * @version 1.0.0
 */
var lx = globalThis['lx'];
function reqAsync(url, opts) {
  return new Promise(function(resolve, reject) {
    var timer = setTimeout(function() { reject(new Error('watchdog_fired')); }, 4500);
    lx.request(url, opts || {}, function(err, resp, body) {
      clearTimeout(timer);
      if (err) return reject(err);
      resolve({ resp: resp, body: body });
    });
  });
}
lx.on(lx.EVENT_NAMES.request, async function(ctx) {
  var u = new URL('/redir', '$base');
  var r1 = await reqAsync(u.toString(), { method: 'GET', follow_max: 0, timeout: 4000 });
  if (r1.resp.statusCode !== 302 || r1.resp.headers['x-probe-token'] !== 'redir-ok') {
    throw new Error('bad redirect header: ' + r1.resp.statusCode);
  }
  var target = r1.resp.headers['location'];
  var r2 = await reqAsync(target, { method: 'GET', headers: { Range: 'bytes=0-11' }, timeout: 4000 });
  if (r2.resp.statusCode !== 206) throw new Error('expected 206');
  var head3 = String(r2.body).slice(0, 3);
  if (head3 !== 'ID3') throw new Error('corrupted binary header: ' + head3);
  if (String(r2.body).charCodeAt(10) !== 0xFF || String(r2.body).charCodeAt(11) !== 0xFB) {
    throw new Error('corrupted mpeg sync bytes');
  }
  return target;
});
lx.send(lx.EVENT_NAMES.inited, {
  status: true,
  sources: {
    wy: { name: 'Alpha', type: 'music', actions: ['musicUrl'], qualitys: ['128k', 'flac'] }
  }
});
''';

      final src = OnlineSourceAdapters.parseLxMusicScript(lxScript)!
          .copyWith(uuid: 'lx-v421-1');
      final resolved = await LxMusicJsRuntime.resolveMusicUrl(
        source: src,
        platformHint: 'wy',
        musicInfo: {'id': 'wy_101', 'title': 'Probe Track'},
        preferredAudioQuality: OnlineAudioQuality.auto,
        followSystemProxy: false,
        allowLoopbackForTest: true,
      );
      expect(resolved.streamUrl, '$base/stream.mp3');
    });

    test('MusicFree runtime supports fetch/Headers/AbortController/TextDecoder/URL, axios arraybuffer & maxRedirects:0, and bitrate quality keys', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';
      final requestedQualities = <String>[];

      server.listen((req) async {
        if (req.uri.path == '/sub/main.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'plugins': [
              {
                'name': 'Loopback Obfuscated Audio',
                'url': '$base/sub/obf.plugin.js',
                'version': '3.0.1',
              },
            ],
          }));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/sub/obf.plugin.js') {
          req.response.headers.contentType = ContentType('application', 'javascript');
          req.response.write('''
var _axios = require('axios');
var _dummy = { platform: 'pc' };
module['exports'] = {
  search: async function(q) {
    var ctrl = new AbortController();
    var timer = setTimeout(function() { ctrl.abort(); }, 4000);
    var hdrs = new Headers({ 'X-Client-Check': 'v421' });
    var res = await fetch(new URL('/api/search?q=' + encodeURIComponent(q), '$base').toString(), {
      headers: hdrs,
      signal: ctrl.signal,
      timeout: 3000
    });
    clearTimeout(timer);
    var json = await res.json();
    return { isEnd: true, data: json.items };
  },
  getMediaSource: async function(item, quality) {
    var check = await _axios.get('$base/api/resolve', {
      params: { id: item.id, q: quality },
      maxRedirects: 0,
      timeout: 3000,
      validateStatus: function(s) { return s >= 200 && s < 400; }
    });
    if (check.status !== 302) return null;
    var loc = check.headers['location'];
    var probe = await _axios.get(loc, { responseType: 'arraybuffer', timeout: 3000 });
    var bytes = new Uint8Array(probe.data);
    var tag = new TextDecoder('utf-8').decode(bytes.slice(0, 3));
    if (tag !== 'ID3' || bytes[10] !== 0xFF) throw new Error('bad binary arraybuffer');
    return { url: loc };
  }
};
''');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/search') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'items': [
              {
                'id': 'trk-9',
                'title': 'Loopback Aria',
                'artist': 'Synth Ensemble',
                'qualities': {
                  '128k': {'size': 3000000},
                  '320k': {'size': 8000000},
                  'flac': {'size': 28000000},
                },
              },
            ],
          }));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/resolve') {
          final q = req.uri.queryParameters['q'] ?? '';
          requestedQualities.add(q);
          if (q == 'flac') {
            req.response.statusCode = 200;
            req.response.write('unavailable');
          } else {
            req.response.statusCode = 302;
            req.response.headers.set('Location', '$base/media/trk-9-$q.mp3');
          }
          await req.response.close();
          return;
        }
        if (req.uri.path.startsWith('/media/')) {
          req.response.statusCode = 206;
          req.response.headers.set('Content-Type', 'audio/mpeg');
          req.response.add([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0xFF, 0xFB]);
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(
        enableJsSandbox: true,
        allowJsNetwork: true,
        followSystemProxy: false,
        allowLoopbackForJsTest: true,
      );

      final imported = await client.fetchSourcesFromUrl(url: '$base/sub/main.json');
      expect(imported, hasLength(1));
      final src = imported.single.copyWith(uuid: 'mf-v421-1');
      expect(src.name, 'Loopback Obfuscated Audio');
      expect(src.engineConfig['version'], '3.0.1');

      final results = await client.search(source: src, query: 'aria');
      expect(results, hasLength(1));
      expect(results.single.title, 'Loopback Aria');

      final detail = await client.fetchDetailAndToc(source: src, item: results.single);
      final stream = await client.resolveStream(
        source: src,
        chapter: detail.chapters.single,
        preferredAudioQuality: OnlineAudioQuality.auto,
      );
      // Bitrate keys mapped from `super`->`flac` then `high`->`320k`.
      expect(requestedQualities, ['flac', '320k']);
      expect(stream.streamUrl, '$base/media/trk-9-320k.mp3');
    });
  });
}
