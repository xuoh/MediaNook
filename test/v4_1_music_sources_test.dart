import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_source_validator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/lrc_parser.dart';
import 'package:media_nook/data/parsers/self_hosted_media_parser.dart';
import 'package:media_nook/data/parsers/subsonic_parser.dart';
import 'package:media_nook/data/storage/online_rule_secrets.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';

void main() {
  group('v4.1.0: MusicFree & Subsonic Adapters + Security', () {
    test('detects MusicFree CommonJS plugin, decodes unicode escapes, and extracts subscription URLs', () {
      const sampleScript = r'''
const axios = require("axios");
module.exports = {
  platform: "\u6d4b\u8bd5\u97f3\u4e50\u6e90",
  author: "DemoDev",
  version: "0.2.1",
  srcUrl: "https://plugins.example.invalid/demo.js",
  supportedSearchType: ["music", "album"],
  async search(query, page, type) { return { isEnd: true, data: [] }; },
  async getMediaSource(item, quality) { return { url: item.url }; }
};
''';

      expect(OnlineSourceAdapters.looksLikeMusicFreeScript(sampleScript), isTrue);
      expect(OnlineSourceAdapters.looksLikeVeneraScript(sampleScript), isFalse);

      final parsed = OnlineSourceAdapters.parseAny(sampleScript);
      expect(parsed.detectedFormat, 'musicfree');
      expect(parsed.sources, hasLength(1));

      final src = parsed.sources.first;
      expect(src.name, '测试音乐源');
      expect(src.mediaType, MediaType.audio);
      expect(src.engineType, OnlineSourceEngineType.musicFree);
      expect(src.hasSearch, isTrue);
      expect(src.hasExplore, isTrue);
      expect(src.usesJsScript, isTrue);
      expect(src.baseUrl, 'https://plugins.example.invalid/demo.js');

      const repoJson = '''
{
  "plugins": [
    {"name": "Alpha", "url": "scripts/alpha.js", "version": "1.0.0"},
    {"name": "Beta", "url": "https://cdn.example.invalid/beta.js", "version": "1.2.0"}
  ]
}
''';
      final urls = OnlineSourceAdapters.extractMusicFreePluginUrls(
        repoJson,
        'https://repo.example.invalid/index/plugins.json',
      );
      expect(urls, [
        'https://repo.example.invalid/index/scripts/alpha.js',
        'https://cdn.example.invalid/beta.js',
      ]);
    });

    test('Subsonic builder stores Basic auth protected by DPAPI and strips secrets on share/backup', () {
      final src = OnlineSourceAdapters.buildSubsonicSource(
        name: 'Home Navidrome',
        serverUrl: 'http://192.168.1.20:4533/',
        username: 'listener',
        password: 'super-secret-password',
      );
      expect(src.engineType, OnlineSourceEngineType.subsonic);
      expect(src.mediaType, MediaType.audio);
      expect(src.normalizedBaseUrl, 'http://192.168.1.20:4533');

      final creds = SubsonicParser.extractCredentials(src);
      expect(creds.username, 'listener');
      expect(creds.password, 'super-secret-password');

      // Signed endpoint uses salted MD5 token (never raw password in query string).
      final signed = SubsonicParser.buildEndpointUrl(
        src,
        'ping',
        fixedSaltForTest: 'testsalt',
      );
      final uri = Uri.parse(signed);
      expect(uri.path, '/rest/ping.view');
      expect(uri.queryParameters['u'], 'listener');
      expect(uri.queryParameters['s'], 'testsalt');
      expect(
        uri.queryParameters['t'],
        crypto.md5.convert(utf8.encode('super-secret-passwordtestsalt')).toString(),
      );
      expect(signed, isNot(contains('super-secret-password')));

      // Shareable JSON & Fail-Closed backup stripping remove Authorization.
      final shareable = src.toShareableRuleJson();
      expect(
        (shareable['headers'] as Map?)?.containsKey('Authorization') ?? false,
        isFalse,
      );
      final stripped = OnlineRuleSecrets.stripSensitiveRuleMap(src.toRuleJson());
      expect(
        (stripped['headers'] as Map?)?.containsKey('Authorization') ?? false,
        isFalse,
      );
    });
  });

  group('v4.1.0: Real Loopback HTTP End-to-End Tests', () {
    HttpOverrides? prevOverrides;
    setUp(() {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    test('MusicFree .js plugin runs axios + cheerio + crypto-js in isolated QuickJS and returns stream + bilingual lyrics', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      final pluginScript = '''
const axios = require("axios");
const cheerio = require("cheerio");
const CryptoJS = require("crypto-js");

module.exports = {
  platform: "Loopback Synth Audio",
  author: "TestSuite",
  version: "1.0.0",
  srcUrl: "$base/plugins/demo.js",
  supportedSearchType: ["music"],
  async search(query, page, type) {
    const sig = CryptoJS.MD5(query + ":salt").toString();
    const res = await axios.get("$base/api/search", {
      params: { q: query, page: page, sig: sig }
    });
    return { isEnd: true, data: res.data.items };
  },
  async getTopLists() {
    return [{
      title: "Featured",
      data: [{ id: "chart-1", title: "Weekly Instrumental Chart", coverImg: "$base/chart.png" }]
    }];
  },
  async getTopListDetail(topListItem) {
    const res = await axios.get("$base/api/chart/" + topListItem.id, { responseType: "text" });
    const \$ = cheerio.load(res.data);
    const list = [];
    \$(".track-row").each(function(_, el) {
      const node = \$(el);
      list.push({
        id: node.attr("data-id"),
        title: node.find(".t-name").text().trim(),
        artist: node.find(".t-artist").text().trim(),
        artwork: "$base/cover.png"
      });
    });
    return { topListItem: topListItem, musicList: list };
  },
  async getMediaSource(musicItem, quality) {
    const res = await axios.get("$base/api/stream/" + musicItem.id, {
      params: { q: quality }
    });
    return {
      url: res.data.playUrl,
      headers: { Referer: "$base/player" }
    };
  },
  async getLyric(musicItem) {
    const res = await axios.get("$base/api/lyric/" + musicItem.id);
    return { rawLrc: res.data.lrc, translation: res.data.trans };
  }
};
''';

      String? observedSig;
      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/plugins.json') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'plugins': [
                {'name': 'Loopback Synth Audio', 'url': '/plugins/demo.js'},
              ],
            }));
        } else if (path == '/plugins/demo.js') {
          req.response
            ..headers.contentType = ContentType('application', 'javascript')
            ..write(pluginScript);
        } else if (path == '/api/search') {
          observedSig = req.uri.queryParameters['sig'];
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'items': [
                {
                  'id': 'trk-101',
                  'title': 'Midnight Horizon',
                  'artist': 'Studio Ensemble',
                  'album': 'Demo Anthology',
                  'artwork': '$base/cover.png',
                  'extraToken': 'preserved-xyz',
                },
              ],
            }));
        } else if (path == '/api/chart/chart-1') {
          req.response
            ..headers.contentType = ContentType.html
            ..write('''
<html><body>
  <div class="track-row" data-id="trk-202">
    <span class="t-name">Morning Breeze</span>
    <span class="t-artist">Acoustic Trio</span>
  </div>
</body></html>
''');
        } else if (path.startsWith('/api/stream/')) {
          final id = path.split('/').last;
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'playUrl': '$base/media/$id.flac',
            }));
        } else if (path.startsWith('/api/lyric/')) {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'lrc': '[00:01.00]First instrumental verse\n[00:05.50]Second verse line',
              'trans': '[00:01.00]第一段主歌\n[00:05.50]第二段歌词',
            }));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final client = HttpOnlineSourceClient(
        enableJsSandbox: true,
        allowJsNetwork: true,
        followSystemProxy: false,
        allowLoopbackForJsTest: true,
      );

      // 1. Fetch plugin subscription JSON -> auto-downloads `.js` source.
      final imported = await client.fetchSourcesFromUrl(url: '$base/plugins.json');
      expect(imported, hasLength(1));
      final source = imported.first.copyWith(uuid: 'mf-loopback-1');
      expect(source.engineType, OnlineSourceEngineType.musicFree);
      expect(source.name, 'Loopback Synth Audio');

      // 2. Search uses axios + crypto-js MD5 signature.
      final searchHits = await client.search(source: source, query: 'horizon');
      expect(searchHits, hasLength(1));
      expect(searchHits.first.title, 'Midnight Horizon');
      expect(searchHits.first.author, 'Studio Ensemble · Demo Anthology');
      expect(
        observedSig,
        crypto.md5.convert(utf8.encode('horizon:salt')).toString(),
      );

      // 3. Explore (getTopLists) + Detail (getTopListDetail with cheerio).
      final charts = await client.explore(source: source);
      expect(charts, hasLength(1));
      expect(charts.first.title, 'Weekly Instrumental Chart');

      final chartDetail = await client.fetchDetailAndToc(
        source: source,
        item: charts.first,
      );
      expect(chartDetail.chapters, hasLength(1));
      expect(chartDetail.chapters.first.title, 'Morning Breeze - Acoustic Trio');

      // 4. Resolve stream + bilingual synced lyrics.
      final stream = await client.resolveStream(
        source: source,
        chapter: chartDetail.chapters.first,
      );
      expect(stream.streamUrl, '$base/media/trk-202.flac');
      expect(stream.headers['Referer'], '$base/player');
      expect(stream.lyricsTextOrUrl, isNotNull);

      final parsedLrc = LrcParser.parse(stream.lyricsTextOrUrl!);
      expect(parsedLrc, isNotNull);
      expect(parsedLrc!.isSynced, isTrue);
      expect(parsedLrc.lines, hasLength(2));
      expect(parsedLrc.lines.first.text, 'First instrumental verse');
      expect(parsedLrc.lines.first.translation, '第一段主歌');

      // 5. Batch validator marks the MusicFree plugin healthy.
      final validator = OnlineSourceValidator(service: client);
      final check = await validator.checkSource(source);
      expect(check.isValid, isTrue);
    });

    test('Navidrome / Subsonic end-to-end explore, search3, multi-disc getAlbum, stream & OpenSubsonic synced lyrics', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';
      const user = 'musicuser';
      const pass = 'demo-pass-123';

      bool verifiedTokenAuth(HttpRequest req) {
        final q = req.uri.queryParameters;
        final u = q['u'] ?? '';
        final s = q['s'] ?? '';
        final t = q['t'] ?? '';
        if (u != user || s.isEmpty || t.isEmpty) return false;
        final expected = crypto.md5.convert(utf8.encode('$pass$s')).toString();
        return t == expected;
      }

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        if (!verifiedTokenAuth(req)) {
          req.response.write(jsonEncode({
            'subsonic-response': {
              'status': 'failed',
              'error': {'code': 40, 'message': 'Wrong username or password'},
            },
          }));
          await req.response.close();
          return;
        }
        final path = req.uri.path;
        if (path == '/rest/getAlbumList2.view') {
          req.response.write(jsonEncode({
            'subsonic-response': {
              'status': 'ok',
              'albumList2': {
                'album': [
                  {
                    'id': 'alb-1',
                    'name': 'Studio Album Alpha',
                    'artist': 'Northern Quartet',
                    'year': 2024,
                    'songCount': 2,
                    'coverArt': 'cov-alb-1',
                    'genre': 'Jazz',
                  },
                ],
              },
            },
          }));
        } else if (path == '/rest/search3.view') {
          req.response.write(jsonEncode({
            'subsonic-response': {
              'status': 'ok',
              'searchResult3': {
                'album': [
                  {
                    'id': 'alb-1',
                    'name': 'Studio Album Alpha',
                    'artist': 'Northern Quartet',
                    'coverArt': 'cov-alb-1',
                  },
                ],
                'song': [
                  {
                    'id': 'song-9',
                    'title': 'Harbor Echoes',
                    'artist': 'Northern Quartet',
                    'album': 'Studio Album Alpha',
                    'coverArt': 'cov-song-9',
                  },
                ],
              },
            },
          }));
        } else if (path == '/rest/getAlbum.view') {
          req.response.write(jsonEncode({
            'subsonic-response': {
              'status': 'ok',
              'album': {
                'id': 'alb-1',
                'name': 'Studio Album Alpha',
                'artist': 'Northern Quartet',
                'coverArt': 'cov-alb-1',
                'song': [
                  {
                    'id': 'song-1',
                    'title': 'Overture',
                    'artist': 'Northern Quartet',
                    'discNumber': 1,
                    'track': 1,
                  },
                  {
                    'id': 'song-2',
                    'title': 'Encore',
                    'artist': 'Northern Quartet',
                    'discNumber': 2,
                    'track': 1,
                  },
                ],
              },
            },
          }));
        } else if (path == '/rest/getLyricsBySongId.view') {
          final id = req.uri.queryParameters['id'];
          if (id == 'song-1') {
            req.response.write(jsonEncode({
              'subsonic-response': {
                'status': 'ok',
                'lyricsList': {
                  'structuredLyrics': [
                    {
                      'synced': true,
                      'line': [
                        {'start': 1500, 'value': 'Opening chord line'},
                        {'start': 8250, 'value': 'Second melodic phrase'},
                      ],
                    },
                  ],
                },
              },
            }));
          } else {
            req.response.write(jsonEncode({
              'subsonic-response': {
                'status': 'ok',
                'lyricsList': {'structuredLyrics': []},
              },
            }));
          }
        } else if (path == '/rest/getLyrics.view') {
          req.response.write(jsonEncode({
            'subsonic-response': {
              'status': 'ok',
              'lyrics': {
                'artist': 'Northern Quartet',
                'title': 'Encore',
                'value': 'Legacy unsynced verse one\nLegacy unsynced verse two',
              },
            },
          }));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final source = OnlineSourceAdapters.buildSubsonicSource(
        name: 'Local Navidrome',
        serverUrl: base,
        username: user,
        password: pass,
      ).copyWith(uuid: 'sub-1');

      final client = HttpOnlineSourceClient(followSystemProxy: false);

      final albums = await client.explore(source: source);
      expect(albums, hasLength(1));
      expect(albums.first.title, 'Studio Album Alpha');
      expect(albums.first.coverUrl, contains('/rest/getCoverArt.view'));

      final searchHits = await client.search(source: source, query: 'Alpha');
      expect(searchHits, hasLength(2));
      expect(searchHits[1].title, 'Harbor Echoes');

      final detail = await client.fetchDetailAndToc(
        source: source,
        item: albums.first,
      );
      expect(detail.chapters, hasLength(2));
      expect(detail.chapters[0].title, 'D1-01 · Overture');
      expect(detail.chapters[1].title, 'D2-01 · Encore');

      // Song 1 -> OpenSubsonic synced lyrics.
      final stream1 = await client.resolveStream(
        source: source,
        chapter: detail.chapters[0],
      );
      expect(stream1.streamUrl, contains('/rest/stream.view'));
      expect(stream1.streamUrl, contains('id=song-1'));
      final lrc1 = LrcParser.parse(stream1.lyricsTextOrUrl ?? '');
      expect(lrc1, isNotNull);
      expect(lrc1!.isSynced, isTrue);
      expect(lrc1.lines.first.timestamp, const Duration(milliseconds: 1500));
      expect(lrc1.lines.first.text, 'Opening chord line');

      // Song 2 -> falls back to legacy Subsonic getLyrics.view.
      final stream2 = await client.resolveStream(
        source: source,
        chapter: detail.chapters[1],
      );
      final lrc2 = LrcParser.parse(stream2.lyricsTextOrUrl ?? '');
      expect(lrc2, isNotNull);
      expect(lrc2!.isSynced, isFalse);
      expect(lrc2.lines.first.text, 'Legacy unsynced verse one');
    });

    test('Jellyfin audio resolves AlbumId cover fallback, multi-disc tracks, and synced /Audio/{id}/Lyrics', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        final path = req.uri.path;
        if (path == '/Users') {
          req.response.write(jsonEncode([{'Id': 'u-audio'}]));
        } else if (path == '/Users/u-audio/Items' &&
            req.uri.queryParameters['ParentId'] == 'alb-jf-1') {
          req.response.write(jsonEncode({
            'Items': [
              {
                'Id': 'jf-trk-1',
                'Name': 'First Movement',
                'ParentIndexNumber': 1,
                'IndexNumber': 1,
              },
              {
                'Id': 'jf-trk-2',
                'Name': 'Second Movement',
                'ParentIndexNumber': 2,
                'IndexNumber': 1,
              },
            ],
          }));
        } else if (path == '/Users/u-audio/Items') {
          req.response.write(jsonEncode({
            'Items': [
              {
                'Id': 'jf-single-1',
                'Name': 'Solo Piano',
                'Type': 'Audio',
                'AlbumId': 'alb-jf-1',
                'AlbumPrimaryImageTag': 'img-tag-9',
                'Artists': ['Chamber Pianist'],
              },
              {
                'Id': 'alb-jf-1',
                'Name': 'Concert Hall Suite',
                'Type': 'MusicAlbum',
                'ImageTags': {'Primary': 'img-tag-9'},
                'AlbumArtist': 'Chamber Pianist',
              },
            ],
          }));
        } else if (path == '/Audio/jf-trk-1/Lyrics') {
          // .NET ticks: 12,340,000 ticks = 1234 ms -> [00:01.23]
          req.response.write(jsonEncode({
            'Lyrics': [
              {'Start': 12340000, 'Text': 'Soft piano intro'},
              {'Start': 650000000, 'Text': 'Main theme swells'},
            ],
          }));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final source = OnlineSourceAdapters.buildJellyfinOrEmbySource(
        engine: OnlineSourceEngineType.jellyfin,
        name: 'Home Jellyfin Audio',
        serverUrl: base,
        apiKey: 'jf-secret-token',
        mediaType: MediaType.audio,
      ).copyWith(uuid: 'jf-aud-1');

      final client = HttpOnlineSourceClient(followSystemProxy: false);

      final items = await client.explore(source: source);
      expect(items, hasLength(2));
      // Individual audio item falls back cleanly to AlbumId primary image!
      expect(
        items[0].coverUrl,
        '$base/Items/alb-jf-1/Images/Primary?maxWidth=480&quality=90',
      );

      final albumDetail = await client.fetchDetailAndToc(
        source: source,
        item: items[1],
      );
      expect(albumDetail.chapters, hasLength(2));
      expect(albumDetail.chapters[0].title, 'D1-01 · First Movement');
      expect(albumDetail.chapters[1].title, 'D2-01 · Second Movement');

      final stream = await client.resolveStream(
        source: source,
        chapter: albumDetail.chapters[0],
      );
      expect(stream.streamUrl, '$base/Audio/jf-trk-1/stream?static=true');
      expect(stream.headers['X-Emby-Token'], 'jf-secret-token');

      final parsedLrc = LrcParser.parse(stream.lyricsTextOrUrl ?? '');
      expect(parsedLrc, isNotNull);
      expect(parsedLrc!.isSynced, isTrue);
      expect(parsedLrc.lines, hasLength(2));
      expect(parsedLrc.lines[0].text, 'Soft piano intro');
      expect(parsedLrc.lines[1].timestamp, const Duration(seconds: 65));

      expect(
        SelfHostedMediaParser.extractJellyfinAudioIdFromStreamUrl(
          stream.streamUrl,
        ),
        'jf-trk-1',
      );
    });
  });

  group('v4.1.0: Connect Server Dialog (Navidrome / Subsonic) UI Test', () {
    testWidgets('Connect Server dialog saves Navidrome/Subsonic source with Subsonic badge', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(
            HttpOnlineSourceClient(followSystemProxy: false),
          ),
        ],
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
                  key: const Key('open_mgr_v41'),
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

      await tester.tap(find.byKey(const Key('open_mgr_v41')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('online_import_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('online_connect_server_btn')));
      await tester.pumpAndSettle();

      // Switch server type to Navidrome / Subsonic
      await tester.tap(find.text('Navidrome / Subsonic'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('online_server_name_input')),
        'Studio Navidrome',
      );
      await tester.enterText(
        find.byKey(const Key('online_server_url_input')),
        'http://192.168.1.33:4533',
      );
      await tester.enterText(
        find.byKey(const Key('online_server_username_input')),
        'dj_user',
      );
      await tester.enterText(
        find.byKey(const Key('online_server_password_input')),
        'my-secret-pass',
      );

      await tester.tap(find.byKey(const Key('online_server_save_btn')));
      await tester.pumpAndSettle();

      final saved = await container
          .read(onlineSourceRepositoryProvider)
          .getActiveSources();
      expect(saved, hasLength(1));
      expect(saved.first.engineType, OnlineSourceEngineType.subsonic);
      expect(saved.first.mediaType, MediaType.audio);
      expect(saved.first.name, 'Studio Navidrome');
      expect(find.text('Subsonic'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });
}
