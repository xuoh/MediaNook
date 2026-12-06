import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/drpy_js_runtime.dart';
import 'package:media_nook/data/parsers/iptv_live_parser.dart';
import 'package:media_nook/data/parsers/tvbox_config_unwrapper.dart';
import 'package:media_nook/data/parsers/tvbox_remote_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';

void main() {
  group('v4.4.0: TVBox Config Unwrapper, Punycode & Multi-Engine Adapter', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('encodes RFC 3492 Punycode IDN hostnames while keeping ASCII URLs intact', () {
      expect(
        TvBoxConfigUnwrapper.encodeIdnUri('https://bücher.example/cfg?a=1'),
        'https://xn--bcher-kva.example/cfg?a=1',
      );
      expect(
        TvBoxConfigUnwrapper.encodeIdnUri('http://www.测试.cc:8080/tv'),
        'http://www.xn--0zwm56d.cc:8080/tv',
      );
      expect(
        TvBoxConfigUnwrapper.encodeIdnUri('https://例え.jp/live.txt'),
        'https://xn--r8jz45g.jp/live.txt',
      );
      expect(
        TvBoxConfigUnwrapper.encodeIdnUri('https://video.example.invalid/api?wd=demo'),
        'https://video.example.invalid/api?wd=demo',
      );
    });

    test('unwraps TVBox image steganography (**+Base64), raw Base64, and AES-128-CBC hex envelopes', () {
      const sampleJson = '{"sites":[{"key":"k1","name":"Demo CMS","type":1,"api":"https://cms.example.invalid/api.php/provide/vod/"}]}';

      // 1. Image steganography (`<PNG bytes>**<Base64 JSON>`).
      final fakePngHeader = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      final stegoBytes = Uint8List.fromList([
        ...fakePngHeader,
        ...utf8.encode('**${base64.encode(utf8.encode(sampleJson))}'),
      ]);
      final stegoRes = TvBoxConfigUnwrapper.unwrapRawBytes(stegoBytes);
      expect(stegoRes.method, 'stego_base64');
      expect(stegoRes.text, sampleJson);

      // 2. Pure Base64 JSON.
      final b64Bytes = Uint8List.fromList(
        utf8.encode(base64.encode(utf8.encode(sampleJson))),
      );
      final b64Res = TvBoxConfigUnwrapper.unwrapRawBytes(b64Bytes);
      expect(b64Res.method, 'base64');
      expect(b64Res.text, sampleJson);

      // 3. TVBox AES-128-CBC `$#<key>#$` hex envelope.
      final cbcHex = TvBoxConfigUnwrapper.encodeTvBoxAesCbcHex(
        plainJson: sampleJson,
        keyText: 'demoKey99',
        ivTimestamp13: '1700000001234',
      );
      final cbcRes = TvBoxConfigUnwrapper.unwrapRawBytes(
        Uint8List.fromList(utf8.encode(cbcHex)),
      );
      expect(cbcRes.method, 'aes_cbc');
      expect(cbcRes.text, sampleJson);
    });

    test('loopback fetchSourcesFromUrl retries with okhttp/3.15, decrypts AES-CBC config, hydrates DRPY scripts, and extracts lives', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      const drpyScript = '''
var rule = {
  title: 'Demo DRPY Hub',
  host: 'https://drpy.example.invalid',
  homeUrl: '/',
  searchUrl: '/search?wd=**',
  推荐: '.card;a&&Text;img&&src;.tag&&Text;a&&href',
  二级: '*'
};
''';

      final tvBoxConfigJson = jsonEncode({
        'sites': [
          {
            'key': 'cms_demo',
            'name': 'Demo CMS Node',
            'type': 1,
            'api': '$base/cms/api',
          },
          {
            'key': 't4_demo',
            'name': 'Demo T4 Remote',
            'type': 4,
            'api': '$base/t4/spider',
            'ext': 'site=alpha',
          },
          {
            'key': 'drpy_demo',
            'name': 'Demo DRPY Site',
            'type': 3,
            'api': './lib/drpy2.min.js',
            'ext': './js/demo_rule.js',
          },
          {
            'key': 'jar_skip',
            'name': 'Android Only JAR Spider',
            'type': 3,
            'api': 'csp_AndroidOnlyDemo',
          },
        ],
        'lives': [
          {
            'name': 'Demo Live Pack',
            'type': 0,
            'url': './live/channels.txt',
            'ua': 'DemoPlayer/1.0',
          },
        ],
      });
      final encryptedConfig = TvBoxConfigUnwrapper.encodeTvBoxAesCbcHex(
        plainJson: tvBoxConfigJson,
        keyText: 'tvboxKey1',
        ivTimestamp13: '1700000099999',
      );

      final seenUas = <String>[];
      server.listen((req) async {
        if (req.uri.path == '/tv/config.json') {
          final ua = req.headers.value('user-agent') ?? '';
          seenUas.add(ua);
          if (!ua.toLowerCase().contains('okhttp')) {
            // Simulate remote TVBox config endpoint returning decoy HTML to browser UA.
            req.response.headers.contentType = ContentType.html;
            req.response.write('<!doctype html><html><body>Use TVBox client</body></html>');
          } else {
            req.response.headers.contentType = ContentType.text;
            req.response.write(encryptedConfig);
          }
        } else if (req.uri.path == '/tv/js/demo_rule.js') {
          req.response.headers.contentType = ContentType.text;
          req.response.write(drpyScript);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(allowLoopbackForJsTest: true);
      final sources = await client.fetchSourcesFromUrl(url: '$base/tv/config.json');

      // Browser UA attempted first, then automatically retried with okhttp/3.15.
      expect(seenUas.length, 2);
      expect(seenUas.last, TvBoxConfigUnwrapper.okhttpUserAgent);

      // Android-only csp_* skipped; all 4 desktop-compatible engines imported.
      expect(sources.length, 4);
      final cms = sources.firstWhere((s) => s.engineType == OnlineSourceEngineType.maccms);
      final t4 = sources.firstWhere((s) => s.engineType == OnlineSourceEngineType.tvBoxRemote);
      final drpy = sources.firstWhere((s) => s.engineType == OnlineSourceEngineType.drpyJs);
      final iptv = sources.firstWhere((s) => s.engineType == OnlineSourceEngineType.iptvLive);

      expect(cms.name, 'Demo CMS Node');
      expect(t4.name, 'Demo T4 Remote');
      expect(t4.engineConfig['ext'], 'site=alpha');
      expect(drpy.name, 'Demo DRPY Site');
      expect(drpy.scriptCode, contains('Demo DRPY Hub'));
      expect(drpy.hasSearch, isTrue);
      expect(drpy.hasExplore, isTrue);
      expect(iptv.name, 'Demo Live Pack');
      expect(iptv.baseUrl, '$base/tv/live/channels.txt');
      expect(iptv.headers['User-Agent'], 'DemoPlayer/1.0');
    });
  });

  group('v4.4.0: TVBox Type 4 Remote HTTP Spider End-to-End', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('explores via first category fallback, searches, fetches detail, and resolves play with JSON-string headers', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        final qp = req.uri.queryParameters;
        expect(qp['ext'], 'cfg=v1');
        req.response.headers.contentType = ContentType.json;

        if (qp['play'] != null) {
          req.response.write(jsonEncode({
            'parse': 0,
            'url': '$base/hls/episode1/index.m3u8',
            'header': jsonEncode({
              'User-Agent': 'CustomT4UA/2.0',
              'Referer': '$base/watch/',
            }),
            'danmaku': '$base/danmaku/ep1.xml',
            'sub': '$base/subs/ep1.vtt',
          }));
        } else if (qp['ac'] == 'detail' && qp['ids'] == 'vid_101') {
          req.response.write(jsonEncode({
            'list': [
              {
                'vod_id': 'vid_101',
                'vod_name': 'SeriesAlpha Season 1',
                'vod_pic': '$base/posters/a.jpg',
                'vod_actor': 'Actor One',
                'vod_content': '<p>Demo synopsis for SeriesAlpha.</p>',
                'type_name': 'Sci-Fi',
                'vod_play_from': r'LineA$$$LineB',
                'vod_play_url': r'EP 01$token_a1#EP 02$token_a2$$$EP 01$token_b1',
              },
            ],
          }));
        } else if (qp['wd'] == 'Alpha') {
          req.response.write(jsonEncode({
            'list': [
              {
                'vod_id': 'vid_101',
                'vod_name': 'SeriesAlpha Season 1',
                'vod_remarks': 'HD',
              },
            ],
          }));
        } else if (qp['t'] == 'cat_1') {
          req.response.write(jsonEncode({
            'list': [
              {
                'vod_id': 'vid_101',
                'vod_name': 'SeriesAlpha Season 1',
                'vod_remarks': '2 Episodes',
              },
            ],
          }));
        } else {
          // Home returns class list only -> client should follow `cat_1`.
          req.response.write(jsonEncode({
            'class': [
              {'type_id': 'cat_1', 'type_name': 'Featured'},
            ],
          }));
        }
        await req.response.close();
      });

      final source = OnlineRuleSource(
        uuid: 't4-1',
        name: 'Loopback T4',
        mediaType: MediaType.video,
        baseUrl: '$base/t4',
        engineType: OnlineSourceEngineType.tvBoxRemote,
        engineConfig: const {'ext': 'cfg=v1'},
      );
      final client = HttpOnlineSourceClient();

      final explored = await client.explore(source: source);
      expect(explored.length, 1);
      expect(explored.first.title, 'SeriesAlpha Season 1');
      expect(TvBoxRemoteParser.extractDetailId(explored.first.detailUrl), 'vid_101');

      final searched = await client.search(source: source, query: 'Alpha');
      expect(searched.length, 1);

      final detail = await client.fetchDetailAndToc(
        source: source,
        item: searched.first,
      );
      expect(detail.chapters.length, 3);
      expect(detail.chapters.first.title, '[LineA] EP 01');
      expect(detail.summary, 'Demo synopsis for SeriesAlpha.');

      final stream = await client.resolveStream(
        source: source,
        chapter: detail.chapters.first,
      );
      expect(stream.streamUrl, '$base/hls/episode1/index.m3u8');
      expect(stream.isHlsStream, isTrue);
      expect(stream.headers['User-Agent'], 'CustomT4UA/2.0');
      expect(stream.headers['Referer'], '$base/watch/');
      expect(stream.danmakuUrl, '$base/danmaku/ep1.xml');
      expect(stream.subtitleUrl, '$base/subs/ep1.vtt');
    });
  });

  group('v4.4.0: Isolated QuickJS DRPY2 & Functional TVBox JS Spiders', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('evaluates declarative drpy2 var rule = {...} across explore, search, detail, and lazy js play', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        req.response.headers.contentType = ContentType.html;
        if (req.uri.path == '/') {
          req.response.write('''
<html><body>
  <div class="grid">
    <div class="item">
      <a class="title" href="/vod/42.html">SeriesBeta</a>
      <img data-original="/img/beta.jpg" />
      <span class="note">Full HD</span>
    </div>
  </div>
</body></html>
''');
        } else if (req.uri.path == '/search') {
          req.response.write('''
<html><body>
  <div class="grid">
    <div class="item">
      <a class="title" href="/vod/42.html">SeriesBeta (${req.uri.queryParameters['wd']})</a>
      <img src="/img/beta.jpg" />
      <span class="note">Matched</span>
    </div>
  </div>
</body></html>
''');
        } else if (req.uri.path == '/vod/42.html') {
          req.response.write('''
<html><body>
  <h1 class="name">SeriesBeta Full</h1>
  <div class="intro">A clean test video work.</div>
  <ul class="tabs"><li>MainLine</li><li>BackupLine</li></ul>
  <div class="ep-list"><a href="/play/42-1.html">Ep 1</a><a href="/play/42-2.html">Ep 2</a></div>
  <div class="ep-list"><a href="/play/42-b1.html">Ep 1B</a></div>
</body></html>
''');
        } else if (req.uri.path == '/play/42-1.html') {
          req.response.write('''
<html><body>
  <div id="stream-url" data-src="$base/media/beta-ep1.m3u8"></div>
</body></html>
''');
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final drpyCode = '''
var rule = {
  title: 'Declarative DRPY Demo',
  host: '$base',
  homeUrl: '/',
  searchUrl: '/search?wd=**&pg=fypage',
  推荐: '.grid&&.item;.title&&Text;img&&data-original||src;.note&&Text;.title&&href',
  搜索: '*',
  二级: {
    title: 'h1.name&&Text',
    content: '.intro&&Text',
    tabs: '.tabs&&li',
    lists: '.ep-list:eq(#id)&&a'
  },
  lazy: `js:
    var pHtml = request(input);
    var sig = CryptoJS.MD5('ok').toString().slice(0, 6);
    input = pdfh(pHtml, '#stream-url&&data-src') + '?sig=' + sig;
  `
};
''';

      final parsed = OnlineSourceAdapters.parseAny(drpyCode);
      expect(parsed.detectedFormat, 'drpy_js');
      expect(parsed.sources.length, 1);
      final source = parsed.sources.first.copyWith(uuid: 'drpy-decl-1');
      expect(source.engineType, OnlineSourceEngineType.drpyJs);
      expect(source.usesJsScript, isTrue);

      final client = HttpOnlineSourceClient(allowLoopbackForJsTest: true);
      final explored = await client.explore(source: source);
      expect(explored.length, 1);
      expect(explored.first.title, 'SeriesBeta');
      expect(explored.first.coverUrl, '$base/img/beta.jpg');

      final searched = await client.search(source: source, query: 'Beta');
      expect(searched.length, 1);
      expect(searched.first.title, 'SeriesBeta (Beta)');

      final detail = await client.fetchDetailAndToc(
        source: source,
        item: explored.first,
      );
      expect(detail.title, 'SeriesBeta Full');
      expect(detail.summary, 'A clean test video work.');
      expect(detail.chapters.length, 3);
      expect(detail.chapters.first.title, '[MainLine] Ep 1');
      expect(detail.chapters.last.title, '[BackupLine] Ep 1B');

      final stream = await client.resolveStream(
        source: source,
        chapter: detail.chapters.first,
      );
      expect(stream.streamUrl, startsWith('$base/media/beta-ep1.m3u8?sig='));
      expect(stream.isHlsStream, isTrue);
    });

    test('executes functional TVBox JS spider exports with async req()', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'items': [
            {'id': 'sp-9', 'name': 'SeriesGamma', 'pic': '$base/g.jpg'},
          ],
          'stream': '$base/stream/gamma.m3u8',
        }));
        await req.response.close();
      });

      final spiderCode = '''
export default {
  async init(ext) { this.api = ext; },
  async homeVod() {
    var r = await req(this.api + '/feed');
    var data = JSON.parse(r.content);
    return JSON.stringify({ list: data.items.map(function(x) { return { vod_id: x.id, vod_name: x.name, vod_pic: x.pic }; }) });
  },
  async search(wd) {
    return JSON.stringify({ list: [{ vod_id: 'sp-9', vod_name: 'Found ' + wd }] });
  },
  async detail(id) {
    return JSON.stringify({ list: [{ vod_id: id, vod_name: 'SeriesGamma', vod_play_from: 'Fast', vod_play_url: 'EP1\$play9' }] });
  },
  async play(flag, id) {
    var r = await req(this.api + '/play/' + id);
    var data = JSON.parse(r.content);
    return JSON.stringify({ parse: 0, url: data.stream, header: { 'X-Flag': flag } });
  }
};
''';

      final parsed = OnlineSourceAdapters.parseAny(spiderCode);
      expect(parsed.detectedFormat, 'drpy_js');
      final source = parsed.sources.first.copyWith(
        uuid: 'drpy-fn-1',
        engineConfig: {'ext': base},
      );

      final explored = await DrpyJsRuntime.explore(
        source: source,
        allowLoopbackForTest: true,
      );
      expect(explored.length, 1);
      expect(explored.first.title, 'SeriesGamma');

      final detail = await DrpyJsRuntime.fetchDetailAndToc(
        source: source,
        item: explored.first,
        allowLoopbackForTest: true,
      );
      expect(detail.chapters.length, 1);

      final stream = await DrpyJsRuntime.resolveStream(
        source: source,
        chapter: detail.chapters.first,
        allowLoopbackForTest: true,
      );
      expect(stream.streamUrl, '$base/stream/gamma.m3u8');
      expect(stream.headers['X-Flag'], 'Fast');
      expect(stream.isHlsStream, isTrue);
    });
  });

  group('v4.4.0: IPTV Live Channels (#EXTM3U & TVBox #genre# TXT)', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('parses M3U and TVBox TXT channel lists, aggregates multi-route streams, and resolves headers', () async {
      const m3u = '''#EXTM3U
#EXTINF:-1 tvg-logo="https://logo.example.invalid/ch1.png" group-title="News",Channel Alpha
#EXTVLCOPT:http-user-agent=LivePlayer/3.0
#EXTVLCOPT:http-referrer=https://live.example.invalid/
https://stream.example.invalid/alpha/hd.m3u8
#EXTINF:-1 group-title="News",Channel Alpha
https://backup.example.invalid/alpha/sd.m3u8
#EXTINF:-1 group-title="Sports",Channel Beta
https://stream.example.invalid/beta/live.flv
''';

      final m3uImport = OnlineSourceAdapters.parseAny(
        m3u,
        fileNameHint: 'demo_channels.m3u',
      );
      expect(m3uImport.detectedFormat, 'iptv_live');
      expect(m3uImport.sources.length, 1);
      final localSource = m3uImport.sources.first.copyWith(uuid: 'iptv-m3u-1');
      expect(localSource.engineType, OnlineSourceEngineType.iptvLive);

      final client = HttpOnlineSourceClient();
      final all = await client.explore(source: localSource);
      expect(all.length, 2);
      expect(all.first.title, 'Channel Alpha');
      expect(all.first.category, 'News');
      expect(all.first.latestChapter, '2 条线路');

      final filtered = await client.search(source: localSource, query: 'Sports');
      expect(filtered.length, 1);
      expect(filtered.first.title, 'Channel Beta');

      final detail = await client.fetchDetailAndToc(
        source: localSource,
        item: all.first,
      );
      expect(detail.chapters.length, 2);
      final line1 = await client.resolveStream(
        source: localSource,
        chapter: detail.chapters.first,
      );
      expect(line1.streamUrl, 'https://stream.example.invalid/alpha/hd.m3u8');
      expect(line1.isHlsStream, isTrue);
      expect(line1.headers['User-Agent'], 'LivePlayer/3.0');
      expect(line1.headers['Referer'], 'https://live.example.invalid/');

      // TVBox TXT `#genre#` format with `#` multi-route & `$label` & `|Header=Val`.
      const txt = '''
Documentary,#genre#
Channel Gamma,https://live.example.invalid/g1.m3u8\$1080P#https://live.example.invalid/g2.m3u8|Referer=https://ref.example.invalid/
''';
      final txtChannels = IptvLiveParser.parseChannels(txt);
      expect(txtChannels.length, 1);
      expect(txtChannels.first.group, 'Documentary');
      expect(txtChannels.first.routes.length, 2);
      expect(txtChannels.first.routes.first.label, '1080P');
      expect(
        txtChannels.first.routes.last.headers['Referer'],
        'https://ref.example.invalid/',
      );
    });
  });

  group('v4.4.0: Manager UI Engine Badges (TVBox4 / DRPY / IPTV)', () {
    testWidgets('OnlineSourceManagerDialog renders TVBox4, DRPY, and IPTV badges', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      await repo.upsertSource(
        const OnlineRuleSource(
          uuid: '',
          name: 'Remote Spider Alpha',
          mediaType: MediaType.video,
          baseUrl: 'https://t4.example.invalid/api',
          engineType: OnlineSourceEngineType.tvBoxRemote,
          groupName: 'TVBox T4',
        ),
      );
      await repo.upsertSource(
        const OnlineRuleSource(
          uuid: '',
          name: 'Script Rule Beta',
          mediaType: MediaType.video,
          baseUrl: 'https://drpy.example.invalid',
          engineType: OnlineSourceEngineType.drpyJs,
          scriptCode: 'var rule = { title: "Script Rule Beta", host: "https://drpy.example.invalid" };',
          groupName: 'TVBox DRPY',
        ),
      );
      await repo.upsertSource(
        const OnlineRuleSource(
          uuid: '',
          name: 'Live Playlist Gamma',
          mediaType: MediaType.video,
          baseUrl: 'https://iptv.example.invalid/live.m3u',
          engineType: OnlineSourceEngineType.iptvLive,
          groupName: 'IPTV Live',
        ),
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
                  key: const Key('open_mgr_v44'),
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

      await tester.tap(find.byKey(const Key('open_mgr_v44')));
      await tester.pumpAndSettle();

      expect(find.text('TVBox4'), findsWidgets);
      expect(find.text('DRPY'), findsWidgets);
      expect(find.text('IPTV'), findsWidgets);
    });
  });
}
