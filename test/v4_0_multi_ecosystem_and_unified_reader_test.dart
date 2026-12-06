import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_discover_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/online_js_sandbox.dart';
import 'package:media_nook/data/parsers/online_rule_evaluator.dart';
import 'package:media_nook/data/parsers/venera_js_runtime.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_adapters.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/reflow_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/comic_reader/comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_book_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

Uint8List _tinyPng() => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );

class _FakeOnlineSvc implements OnlineSourceService {
  _FakeOnlineSvc({
    this.searchResults = const [],
    this.detailByUrl = const {},
    this.bookChapters = const {},
    this.comicPages = const {},
  });

  final List<OnlineSearchResult> searchResults;
  final Map<String, OnlineWorkDetail> detailByUrl;
  final Map<String, OnlineBookChapterContent> bookChapters;
  final Map<String, OnlineComicChapterPages> comicPages;

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async =>
      searchResults;

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) async =>
      searchResults;

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) async =>
      detailByUrl[item.detailUrl] ??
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
      bookChapters[chapter.url] ??
      OnlineBookChapterContent(
        title: chapter.title,
        paragraphs: ['Body for ${chapter.title}'],
      );

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      comicPages[chapter.url] ??
      OnlineComicChapterPages(title: chapter.title, imageUrls: const []);

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      OnlineResolvedStream(streamUrl: chapter.url);

  @override
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      LxMusicScriptInfo(name: source.name, sources: const {});

  @override
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      const OnlineResolvedStream(streamUrl: 'https://example.invalid/lx.flac');

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      _tinyPng();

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
  }) async =>
      const OnlineVideoPlaybackProbeReport(
        ok: true,
        stage: OnlineVideoProbeStage.ok,
        summary: 'ok',
      );
}

void main() {
  group('v4.0.0: Online Rule Bug Fixes (URL %0A, JS src, TOC, Covers)', () {
    test('resolveUrl sanitizes multi-line URLs to prevent %0A 404 errors', () {
      final resolved = OnlineRuleEvaluator.resolveUrl(
        'https://sample.invalid/search',
        '/comic/sample-slug/\n/comic/sample-slug/',
      );
      expect(resolved, 'https://sample.invalid/comic/sample-slug/');
      expect(resolved.contains('%0A'), isFalse);
    });

    test('QuickJS sandbox defines Legado global `src` in single & batch runs', () {
      final single = OnlineJsSandbox.evaluateSync(
        const OnlineJsEvalContext(
          script: 'var m = src.match(/img=([a-z0-9]+)/); m ? m[1] : "";',
          result: 'other',
          nodeRaw: '<div data="img=abc123"></div>',
        ),
      );
      expect(single.value, 'abc123');

      final batch = OnlineJsSandbox.evaluateBatchSync(
        items: const [
          (
            script: 'src.indexOf("ok1") >= 0 ? "hit1" : ""',
            result: '',
            nodeRaw: '<span>ok1</span>',
            title: '',
          ),
          (
            script: 'src.indexOf("ok2") >= 0 ? "hit2" : ""',
            result: '',
            nodeRaw: '<span>ok2</span>',
            title: '',
          ),
        ],
        template: const OnlineJsEvalContext(script: ''),
      );
      expect(batch.values, ['hit1', 'hit2']);
    });

    test('lazy-load cover attributes prioritize real URL over data:image placeholder', () {
      const html = '''
      <div class="card">
        <img src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" data-original="https://cdn.invalid/real-cover.jpg" />
      </div>
      ''';
      final extracted = OnlineRuleEvaluator.extractFirstString(html, 'img@src');
      expect(extracted, 'https://cdn.invalid/real-cover.jpg');
    });

    test('Legado multi-class selector & bracket slices parse TOC cleanly', () {
      const html = '''
      <div class="chapter-list clearfix">
        <ul>
          <li><a href="/skip">Intro</a></li>
          <li><a href="/ch/1">Chapter 1</a></li>
          <li><a href="/ch/2">Chapter 2</a></li>
        </ul>
      </div>
      ''';
      final nodes = OnlineRuleEvaluator.selectNodes(
        html,
        'class.chapter-list clearfix@tag.li[1:]@tag.a',
      );
      expect(nodes.length, 2);
      expect(
        OnlineRuleEvaluator.extractFirstString(nodes[0], '@href'),
        '/ch/1',
      );
      expect(
        OnlineRuleEvaluator.extractFirstString(nodes[1], '@text'),
        'Chapter 2',
      );
    });

    test('OnlineDiscoverController lazily hydrates missing book covers from detailRule.cover', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final src = const OnlineRuleSource(
        uuid: 'book-src-1',
        name: 'Text Search Book Source',
        mediaType: MediaType.book,
        baseUrl: 'https://books.invalid',
        searchUrl: '/search?q={{key}}',
        searchRule: OnlineListRule(list: '.item', title: 'a@text', url: 'a@href'),
        detailRule: OnlineDetailRule(cover: '.cover img@src'),
      );
      final searchItem = const OnlineSearchResult(
        sourceUuid: 'book-src-1',
        sourceName: 'Text Search Book Source',
        mediaType: MediaType.book,
        title: 'Sample Novel',
        detailUrl: 'https://books.invalid/book/1',
        coverUrl: null,
      );
      final fakeSvc = _FakeOnlineSvc(
        searchResults: [searchItem],
        detailByUrl: {
          'https://books.invalid/book/1': OnlineWorkDetail(
            source: src,
            title: 'Sample Novel',
            detailUrl: 'https://books.invalid/book/1',
            coverUrl: 'https://cdn.invalid/hydrated-cover.jpg',
            chapters: const [],
          ),
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeSvc),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(onlineDiscoverProvider.notifier);
      ctrl.setQuery('sample');
      await ctrl.runSearch([src]);
      // Allow background cover hydration microtasks to complete.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final results = container.read(onlineDiscoverProvider).results;
      expect(results, hasLength(1));
      expect(
        results.first.item.coverUrl,
        'https://cdn.invalid/hydrated-cover.jpg',
      );
    });
  });

  group('v4.0.0: Multi-Ecosystem Adapters & Loopback Protocol Integration', () {
    test('parses Yiciyuan comic JSON, TVBox config (with comments & JAR skip), and AntennaPod OPML', () {
      // 1. Yiciyuan comic JSON
      const yiciyuanJson = '''
      {
        "sourceName": "Sample Yiciyuan Comic",
        "sourceUrl": "https://ycy.invalid",
        "httpUserAgent": "CustomUA/1.0",
        "ruleSearchUrl": "/search.php@kw=\$keyword&p=\$page",
        "ruleSearchList": ".comic-item",
        "ruleSearchName": ".title@text",
        "ruleSearchNoteUrl": "a@href",
        "ruleChapterList": ".ep-list a",
        "ruleChapterName": "@text",
        "ruleContentUrl": "@href",
        "ruleBookContent": ".page img@src"
      }
      ''';
      final yRes = OnlineSourceAdapters.parseAny(yiciyuanJson);
      expect(yRes.detectedFormat, 'yiciyuan');
      expect(yRes.sources, hasLength(1));
      expect(yRes.sources.first.mediaType, MediaType.comic);
      expect(yRes.sources.first.searchMethod, 'POST');
      expect(yRes.sources.first.searchUrl, '/search.php');
      expect(yRes.sources.first.searchBody, 'kw={{key}}&p={{page}}');
      expect(yRes.sources.first.contentRule.images, '.page img@src');

      // 2. TVBox config with // comments, type 0/1 CMS sites, and type 3 JAR spider
      const tvboxJson = '''
      {
        // TVBox sample config
        "sites": [
          { "key": "cms_json", "name": "CMS JSON Site", "type": 1, "api": "https://cms1.invalid/api.php/provide/vod/" },
          { "key": "cms_xml", "name": "CMS XML Site", "type": 0, "api": "https://cms0.invalid/api.php/provide/vod/at/xml/" },
          { "key": "android_spider", "name": "Android JAR", "type": 3, "api": "csp_SampleJar" }
        ]
      }
      ''';
      final tvRes = OnlineSourceAdapters.parseAny(tvboxJson);
      expect(tvRes.detectedFormat, 'tvbox_maccms');
      expect(tvRes.sources, hasLength(2));
      expect(tvRes.skippedIncompatibleCount, 1);
      expect(tvRes.sources.first.engineType, OnlineSourceEngineType.maccms);
      expect(tvRes.sources.first.mediaType, MediaType.video);

      // 3. AntennaPod OPML export
      const opmlXml = '''
      <?xml version="1.0" encoding="UTF-8"?>
      <opml version="2.0">
        <body>
          <outline text="Tech">
            <outline text="Sample Tech Cast" type="rss" xmlUrl="https://cast.invalid/tech.xml" />
          </outline>
          <outline title="Sample History Cast" type="rss" xmlUrl="https://cast.invalid/history.xml" />
        </body>
      </opml>
      ''';
      final opmlRes = OnlineSourceAdapters.parseAny(opmlXml);
      expect(opmlRes.detectedFormat, 'opml');
      expect(opmlRes.sources, hasLength(2));
      expect(opmlRes.sources[0].engineType, OnlineSourceEngineType.podcastRss);
      expect(opmlRes.sources[0].groupName, 'Tech');
      expect(opmlRes.sources[1].mediaType, MediaType.audio);

      // 4. Self-hosted Jellyfin & OPDS builders strip secrets on share export
      final jf = OnlineSourceAdapters.buildJellyfinOrEmbySource(
        engine: OnlineSourceEngineType.jellyfin,
        name: 'Home Jellyfin',
        serverUrl: 'http://192.168.1.2:8096/',
        apiKey: 'super-secret-token',
      );
      expect(jf.headers['X-Emby-Token'], 'super-secret-token');
      expect(
        (jf.toShareableRuleJson()['headers'] as Map?)?.containsKey('X-Emby-Token') ??
            false,
        isFalse,
      );

      final opds = OnlineSourceAdapters.buildOpdsSource(
        name: 'Home Calibre',
        opdsUrl: 'http://192.168.1.2:8080/opds',
        username: 'reader',
        password: 'secret-password',
      );
      expect(opds.headers['Authorization'], startsWith('Basic '));
      expect(
        (opds.toShareableRuleJson()['headers'] as Map?)?.containsKey('Authorization') ??
            false,
        isFalse,
      );
    });

    test('end-to-end loopback HTTP: Venera JS, MacCMS JSON/XML, Podcast RSS, Jellyfin, Calibre OPDS', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        HttpOverrides.global = prevOverrides;
        await server.close(force: true);
      });

      final base = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final path = req.uri.path;
        final q = req.uri.queryParameters;

        // 1. Venera comic mock API
        if (path == '/venera/list') {
          req.response
            ..headers.contentType = ContentType.html
            ..write('<div class="c"><a href="c101">Sample Venera Comic</a><img src="$base/c.png"/></div>');
        } else if (path == '/venera/detail') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'title': 'Sample Venera Comic',
              'cover': '$base/c.png',
              'chapters': {'ep1': 'Episode 1'},
            }));
        } else if (path == '/venera/ep') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'images': ['$base/page1.png', '$base/page2.png'],
            }));
        }
        // 2. MacCMS JSON API
        else if (path == '/maccms/api') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'list': [
                {
                  'vod_id': 42,
                  'vod_name': 'Sample Series Alpha',
                  'vod_pic': '$base/poster.jpg',
                  'vod_remarks': '12 Episodes',
                  'vod_play_from': r'web$$$hls_m3u8',
                  'vod_play_url':
                      'EP1\$https://iframe.invalid/p1\$\$\$EP1\$$base/stream1.m3u8#EP2\$$base/stream2.m3u8',
                },
              ],
            }));
        }
        // 3. Podcast RSS 2.0 feed
        else if (path == '/podcast/feed.xml') {
          req.response
            ..headers.contentType = ContentType('application', 'xml')
            ..write('''
            <?xml version="1.0" encoding="UTF-8"?>
            <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
              <channel>
                <title>Sample Audio Journal</title>
                <itunes:author>Host A</itunes:author>
                <itunes:image href="$base/pod.png"/>
                <item>
                  <title>Pilot Episode</title>
                  <enclosure url="$base/ep1.mp3" type="audio/mpeg" />
                  <itunes:duration>15:30</itunes:duration>
                </item>
              </channel>
            </rss>
            ''');
        }
        // 4. Jellyfin REST mock
        else if (path == '/jf/Users') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode([{'Id': 'u-1', 'Name': 'Demo'}]));
        } else if (path == '/jf/Users/u-1/Items') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'Items': [
                {
                  'Id': 'ser-1',
                  'Name': 'Sample SciFi Show',
                  'Type': 'Series',
                  'ProductionYear': 2025,
                  'ImageTags': {'Primary': 'tag1'},
                },
              ],
            }));
        } else if (path == '/jf/Shows/ser-1/Episodes') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'Items': [
                {
                  'Id': 'ep-101',
                  'Name': 'First Light',
                  'ParentIndexNumber': 1,
                  'IndexNumber': 1,
                },
              ],
            }));
        }
        // 5. Calibre OPDS Atom mock + TXT book download
        else if (path == '/opds') {
          req.response
            ..headers.contentType = ContentType('application', 'atom+xml')
            ..write('''
            <?xml version="1.0" encoding="UTF-8"?>
            <feed xmlns="http://www.w3.org/2005/Atom">
              <title>Sample Calibre Library</title>
              <link rel="search" type="application/atom+xml" href="$base/opds/search?q={searchTerms}"/>
              <entry>
                <title>Sample OPDS Novel</title>
                <author><name>Author X</name></author>
                <link rel="http://opds-spec.org/image" href="$base/book.png"/>
                <link rel="http://opds-spec.org/acquisition" type="text/plain" href="$base/opds/book1.txt"/>
              </entry>
            </feed>
            ''');
        } else if (path == '/opds/search') {
          final query = q['q'] ?? '';
          req.response
            ..headers.contentType = ContentType('application', 'atom+xml')
            ..write('''
            <?xml version="1.0" encoding="UTF-8"?>
            <feed xmlns="http://www.w3.org/2005/Atom">
              <title>Search: $query</title>
              <entry>
                <title>Sample OPDS Novel</title>
                <link rel="http://opds-spec.org/acquisition" type="text/plain" href="$base/opds/book1.txt"/>
              </entry>
            </feed>
            ''');
        } else if (path == '/opds/book1.txt') {
          req.response
            ..headers.contentType = ContentType.text
            ..write('Chapter 1 Beginning\n\nFirst paragraph from Calibre OPDS.\n\nChapter 2 Next\n\nSecond chapter prose.');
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

      // A. Venera `.js` comic source end-to-end
      final veneraScript = '''
      class SampleVenera extends ComicSource {
        name = "Sample Venera"
        key = "sample_venera"
        version = "1.0.0"
        url = "$base"
        explore = [{
          title: "Latest",
          type: "singlePageWithMultiPart",
          load: async (page) => {
            let res = await Network.get("$base/venera/list");
            let doc = new HtmlDocument(res.body);
            let a = doc.querySelector(".c a");
            let img = doc.querySelector(".c img");
            return { "Latest": [new Comic({ id: a.attributes.href, title: a.text, cover: img.attributes.src })] };
          }
        }]
        search = {
          load: async (kw, opts, page) => {
            let hash = Convert.md5(Convert.encodeUtf8(kw));
            return { comics: [new Comic({ id: "c101", title: "Hit-" + hash.substring(0, 6), cover: "$base/c.png" })], maxPage: 1 };
          }
        }
        comic = {
          loadInfo: async (id) => {
            let res = await Network.get("$base/venera/detail");
            let j = JSON.parse(res.body);
            return new ComicDetails({ title: j.title, cover: j.cover, chapters: j.chapters });
          },
          loadEp: async (comicId, epId) => {
            let res = await Network.get("$base/venera/ep");
            let j = JSON.parse(res.body);
            return { images: j.images };
          },
          onImageLoad: (url, comicId, epId) => ({
            url: url,
            headers: { "X-Venera-Img": "ok" }
          })
        }
      }
      ''';
      final veneraRes = OnlineSourceAdapters.parseAny(veneraScript);
      expect(veneraRes.detectedFormat, 'venera');
      final vSrc = veneraRes.sources.first.copyWith(uuid: 'v-1');

      final vExplore = await VeneraJsRuntime.explore(
        source: vSrc,
        allowLoopbackForTest: true,
        useBackgroundIsolate: true,
      );
      expect(vExplore, hasLength(1));
      expect(vExplore.first.title, 'Sample Venera Comic');

      final vDetail = await VeneraJsRuntime.fetchDetailAndToc(
        source: vSrc,
        item: vExplore.first,
        allowLoopbackForTest: true,
        useBackgroundIsolate: true,
      );
      expect(vDetail.chapters, hasLength(1));
      final vPages = await VeneraJsRuntime.fetchComicPages(
        source: vSrc,
        chapter: vDetail.chapters.first,
        allowLoopbackForTest: true,
        useBackgroundIsolate: true,
      );
      expect(vPages.imageUrls, ['$base/page1.png', '$base/page2.png']);
      expect(vPages.headers['X-Venera-Img'], 'ok');

      // B. TVBox MacCMS JSON end-to-end (direct m3u8 route sorted first)
      final cmsSrc = OnlineRuleSource(
        uuid: 'cms-1',
        name: 'Sample CMS',
        mediaType: MediaType.video,
        baseUrl: '$base/maccms/api',
        engineType: OnlineSourceEngineType.maccms,
      );
      final cmsList = await client.search(source: cmsSrc, query: 'Alpha');
      expect(cmsList, hasLength(1));
      final cmsDetail = await client.fetchDetailAndToc(
        source: cmsSrc,
        item: cmsList.first,
      );
      expect(cmsDetail.chapters.first.url, '$base/stream1.m3u8');
      final cmsStream = await client.resolveStream(
        source: cmsSrc,
        chapter: cmsDetail.chapters.first,
      );
      expect(cmsStream.streamUrl, '$base/stream1.m3u8');

      // C. Podcast RSS 2.0 end-to-end
      final podSrc = OnlineSourceAdapters.buildPodcastRssSource(
        name: 'Audio Journal',
        feedUrl: '$base/podcast/feed.xml',
      ).copyWith(uuid: 'pod-1');
      final podHits = await client.search(source: podSrc, query: 'Pilot');
      expect(podHits, hasLength(1));
      final podDetail = await client.fetchDetailAndToc(
        source: podSrc,
        item: podHits.first,
      );
      expect(podDetail.chapters, hasLength(1));
      expect(podDetail.chapters.first.url, '$base/ep1.mp3');

      // D. Jellyfin REST end-to-end
      final jfSrc = OnlineSourceAdapters.buildJellyfinOrEmbySource(
        engine: OnlineSourceEngineType.jellyfin,
        name: 'Home JF',
        serverUrl: '$base/jf',
        apiKey: 'demo-token',
      ).copyWith(uuid: 'jf-1');
      final jfItems = await client.explore(source: jfSrc);
      expect(jfItems, hasLength(1));
      final jfDetail = await client.fetchDetailAndToc(
        source: jfSrc,
        item: jfItems.first,
      );
      expect(jfDetail.chapters.first.title, 'S01E01 · First Light');
      final jfStream = await client.resolveStream(
        source: jfSrc,
        chapter: jfDetail.chapters.first,
      );
      expect(jfStream.headers['X-Emby-Token'], 'demo-token');

      // E. Calibre OPDS Atom + in-memory book reading end-to-end
      final opdsSrc = OnlineSourceAdapters.buildOpdsSource(
        name: 'Home Calibre',
        opdsUrl: '$base/opds',
      ).copyWith(uuid: 'opds-1');
      final opdsItems = await client.search(source: opdsSrc, query: 'Novel');
      expect(opdsItems, hasLength(1));
      final opdsDetail = await client.fetchDetailAndToc(
        source: opdsSrc,
        item: opdsItems.first,
      );
      expect(opdsDetail.chapters.length, greaterThanOrEqualTo(2));
      final ch0 = await client.fetchBookChapter(
        source: opdsSrc,
        chapter: opdsDetail.chapters.first,
      );
      expect(
        ch0.paragraphs.any((p) => p.contains('First paragraph from Calibre OPDS')),
        isTrue,
      );
    });
  });

  group('v4.0.0: Unified Online/Local Readers & Connect Server Dialog', () {
    testWidgets(
      'OnlineBookReaderPage & OnlineComicReaderPage use unified ReflowReaderPage / ComicReaderPage workbench shells',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeSvc = _FakeOnlineSvc(
          bookChapters: const {
            'https://books.invalid/ch1': OnlineBookChapterContent(
              title: 'Chapter One',
              paragraphs: ['Unified online book prose paragraph.'],
            ),
            'https://books.invalid/ch2': OnlineBookChapterContent(
              title: 'Chapter Two',
              paragraphs: ['Second chapter prose.'],
            ),
          },
          comicPages: const {
            'https://comics.invalid/ep1': OnlineComicChapterPages(
              title: 'Episode 1',
              imageUrls: ['https://comics.invalid/p1.png'],
            ),
          },
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(fakeSvc),
          ],
        );
        addTearDown(container.dispose);

        final bookDetail = OnlineWorkDetail(
          source: OnlineRuleSource.templateFor(MediaType.book),
          title: 'Unified Online Book',
          detailUrl: 'https://books.invalid/b1',
          chapters: const [
            OnlineChapter(index: 0, title: 'Chapter One', url: 'https://books.invalid/ch1'),
            OnlineChapter(index: 1, title: 'Chapter Two', url: 'https://books.invalid/ch2'),
          ],
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: OnlineBookReaderPage(detail: bookDetail),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ReflowReaderPage), findsOneWidget);
        expect(find.byType(ReaderWorkbenchShell), findsOneWidget);
        expect(
          find.byKey(const Key('online_book_next_preloaded_badge')),
          findsOneWidget,
        );

        final comicDetail = OnlineWorkDetail(
          source: OnlineRuleSource.templateFor(MediaType.comic),
          title: 'Unified Online Comic',
          detailUrl: 'https://comics.invalid/c1',
          chapters: const [
            OnlineChapter(index: 0, title: 'Episode 1', url: 'https://comics.invalid/ep1'),
          ],
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: OnlineComicReaderPage(detail: comicDetail),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ComicReaderPage), findsOneWidget);
        expect(find.byType(ReaderWorkbenchShell), findsOneWidget);
      },
    );

    testWidgets('Connect Server dialog saves a Jellyfin source and renders its badge', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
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
          onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSvc()),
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
                  key: const Key('open_mgr_v4'),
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

      await tester.tap(find.byKey(const Key('open_mgr_v4')));
      await tester.pumpAndSettle();

      // Toolbar pills use uniform subtle color and merge import methods under "导入".
      final importMenuBtn = tester.widget<ModernPillButton>(
        find.byKey(const Key('online_import_menu_btn')),
      );
      final newTplBtn = tester.widget<ModernPillButton>(
        find.byKey(const Key('online_new_template_btn')),
      );
      final exportBtn = tester.widget<ModernPillButton>(
        find.byKey(const Key('online_export_copy_btn')),
      );
      expect(importMenuBtn.variant, ModernButtonVariant.subtle);
      expect(newTplBtn.variant, ModernButtonVariant.subtle);
      expect(exportBtn.variant, ModernButtonVariant.subtle);

      await tester.tap(find.byKey(const Key('online_import_menu_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('online_import_paste_btn')), findsOneWidget);
      expect(find.byKey(const Key('online_import_file_btn')), findsOneWidget);
      expect(find.byKey(const Key('online_import_url_btn')), findsOneWidget);
      expect(find.byKey(const Key('online_connect_server_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('online_connect_server_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('online_server_name_input')),
        'LivingRoom Media',
      );
      await tester.enterText(
        find.byKey(const Key('online_server_url_input')),
        'http://192.168.1.50:8096',
      );
      await tester.tap(find.byKey(const Key('online_server_save_btn')));
      await tester.pumpAndSettle();

      final saved = await container
          .read(onlineSourceRepositoryProvider)
          .getActiveSources();
      expect(saved, hasLength(1));
      expect(saved.first.engineType, OnlineSourceEngineType.jellyfin);
      expect(saved.first.name, 'LivingRoom Media');
      expect(find.text('Jellyfin'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'Multi-source import parses first and lets user selectively import a subset',
      (tester) async {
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
            onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSvc()),
          ],
        );
        addTearDown(container.dispose);

        // Pre-seed one existing source so the selective preview flags it as existing.
        final repo = container.read(onlineSourceRepositoryProvider);
        await repo.upsertSource(
          const OnlineRuleSource(
            uuid: '',
            name: 'Existing Book Hub',
            mediaType: MediaType.book,
            baseUrl: 'https://existing.example.invalid',
          ),
        );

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
                    key: const Key('open_mgr_selective'),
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

        await tester.tap(find.byKey(const Key('open_mgr_selective')));
        await tester.pumpAndSettle();

        // Open merged Import menu -> Paste JSON
        await tester.tap(find.byKey(const Key('online_import_menu_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('online_import_paste_btn')));
        await tester.pumpAndSettle();

        final multiJson = jsonEncode([
          {
            'bookSourceName': 'Existing Book Hub',
            'bookSourceUrl': 'https://existing.example.invalid',
            'bookSourceType': 0,
            'searchUrl': '/s?q={{key}}',
          },
          {
            'bookSourceName': 'Alpha Novel Mirror',
            'bookSourceUrl': 'https://alpha.example.invalid',
            'bookSourceType': 0,
            'searchUrl': '/s?q={{key}}',
          },
          {
            'bookSourceName': 'Beta Comic Mirror',
            'bookSourceUrl': 'https://beta.example.invalid',
            'bookSourceType': 2,
            'searchUrl': '/s?q={{key}}',
          },
        ]);

        await tester.enterText(
          find.byKey(const Key('online_paste_import_input')),
          multiJson,
        );
        await tester.tap(find.byKey(const Key('online_paste_import_submit_btn')));
        await tester.pumpAndSettle();

        // Selective import dialog appears with all 3 parsed items and Existing badge.
        expect(
          find.byKey(const Key('online_selective_import_dialog')),
          findsOneWidget,
        );
        expect(find.text('已存在'), findsOneWidget);
        expect(
          find.byKey(const Key('online_selective_only_new_btn')),
          findsOneWidget,
        );

        // Click "Only New" -> selects Alpha & Beta (2 items), excluding Existing.
        await tester.tap(find.byKey(const Key('online_selective_only_new_btn')));
        await tester.pumpAndSettle();
        expect(find.text('导入选中 (2)'), findsOneWidget);

        // Uncheck Beta (index 2) so only Alpha (index 1) is imported.
        await tester.tap(find.byKey(const Key('online_selective_item_2')));
        await tester.pumpAndSettle();
        expect(find.text('导入选中 (1)'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('online_selective_import_confirm_btn')),
        );
        await tester.pumpAndSettle();

        final active = await repo.getActiveSources();
        final names = {for (final s in active) s.name};
        expect(names, containsAll(['Existing Book Hub', 'Alpha Novel Mirror']));
        expect(names, isNot(contains('Beta Comic Mirror')));

        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'ComicReaderPage plain mouse wheel only turns pages and only Ctrl+wheel zooms',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final svc = _FakeOnlineSvc(
          comicPages: const {
            'https://example.invalid/wheel-ch1': OnlineComicChapterPages(
              title: 'Ch 1',
              imageUrls: [
                'https://example.invalid/p1.png',
                'https://example.invalid/p2.png',
                'https://example.invalid/p3.png',
              ],
            ),
          },
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(svc),
          ],
        );
        addTearDown(container.dispose);

        const comicSource = OnlineRuleSource(
          uuid: 'src-wheel',
          name: 'Test Comic Src',
          mediaType: MediaType.comic,
          baseUrl: 'https://example.invalid',
        );
        const comicDetail = OnlineWorkDetail(
          source: comicSource,
          title: 'Wheel Regression Comic',
          detailUrl: 'https://example.invalid/wheel-comic',
          chapters: [
            OnlineChapter(
              index: 0,
              title: 'Ch 1',
              url: 'https://example.invalid/wheel-ch1',
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const OnlineComicReaderPage(detail: comicDetail),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to single-page mode so wheel turns pages (1 / 3)
        await tester.tap(find.byTooltip('单页模式'));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3', skipOffstage: false), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);

        final viewerFinder = find.byKey(
          const Key('comic_paged_interactive_viewer'),
        );
        expect(viewerFinder, findsOneWidget);
        final viewerCenter = tester.getCenter(viewerFinder);

        double currentViewerScale() => tester
            .widget<InteractiveViewer>(viewerFinder)
            .transformationController!
            .value
            .getMaxScaleOnAxis();

        // 1. Plain mouse wheel DOWN -> advances to page 2 without zooming!
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: viewerCenter,
            scrollDelta: const Offset(0, 120),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 3', skipOffstage: false), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(currentViewerScale(), closeTo(1.0, 0.001));

        // 2. Plain mouse wheel UP -> goes back to page 1 without zooming!
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: viewerCenter,
            scrollDelta: const Offset(0, -120),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 3', skipOffstage: false), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(currentViewerScale(), closeTo(1.0, 0.001));

        // 3. Ctrl + mouse wheel UP -> zooms in to 112% and stays on page 1!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        try {
          tester.binding.handlePointerEvent(
            PointerScrollEvent(
              position: viewerCenter,
              scrollDelta: const Offset(0, -120),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('1 / 3', skipOffstage: false), findsOneWidget);
          expect(find.text('112%'), findsOneWidget);
          expect(currentViewerScale(), closeTo(1.12, 0.01));

          // 4. Ctrl + mouse wheel DOWN -> zooms back to 100% and stays on page 1!
          tester.binding.handlePointerEvent(
            PointerScrollEvent(
              position: viewerCenter,
              scrollDelta: const Offset(0, 120),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('1 / 3', skipOffstage: false), findsOneWidget);
          expect(find.text('100%'), findsOneWidget);
          expect(currentViewerScale(), closeTo(1.0, 0.01));
        } finally {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
