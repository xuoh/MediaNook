import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:enough_convert/enough_convert.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/parsers/online_rule_evaluator.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_book_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_comic_reader_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_cover_image.dart';
import 'package:media_nook/presentation/windows/pages/online/online_detail_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';

Uint8List _samplePngBytes() {
  final image = img.Image(width: 16, height: 16);
  img.fill(image, color: img.ColorRgb8(64, 132, 238));
  return Uint8List.fromList(img.encodePng(image));
}

class _FakeOnlineSourceService implements OnlineSourceService {
  _FakeOnlineSourceService({
    this.searchResults = const [],
    this.detailByUrl = const {},
    this.chaptersByUrl = const {},
    this.comicPagesByUrl = const {},
    this.streamsByUrl = const {},
    this.textsByUrl = const {},
    this.imageBytes,
  });

  final List<OnlineSearchResult> searchResults;
  final Map<String, OnlineWorkDetail> detailByUrl;
  final Map<String, OnlineBookChapterContent> chaptersByUrl;
  final Map<String, OnlineComicChapterPages> comicPagesByUrl;
  final Map<String, OnlineResolvedStream> streamsByUrl;
  final Map<String, String> textsByUrl;
  final Uint8List? imageBytes;

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async =>
      searchResults
          .where((r) => r.sourceUuid == source.uuid || r.sourceUuid.isEmpty)
          .map(
            (r) => OnlineSearchResult(
              sourceUuid: source.uuid,
              sourceName: source.name,
              mediaType: source.mediaType,
              title: r.title,
              detailUrl: r.detailUrl,
              author: r.author,
              coverUrl: r.coverUrl,
              summary: r.summary,
              latestChapter: r.latestChapter,
              category: r.category,
            ),
          )
          .toList();

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) =>
      search(source: source, query: '', page: page, httpProxy: httpProxy);

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) async {
    return detailByUrl[item.detailUrl] ??
        OnlineWorkDetail(
          source: source,
          title: item.title,
          detailUrl: item.detailUrl,
          author: item.author,
          summary: item.summary,
          chapters: const [],
        );
  }

  @override
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    return chaptersByUrl[chapter.url] ??
        OnlineBookChapterContent(
          title: chapter.title,
          paragraphs: const ['默认测试段落。'],
        );
  }

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    return comicPagesByUrl[chapter.url] ??
        OnlineComicChapterPages(
          title: chapter.title,
          imageUrls: const [],
        );
  }

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async {
    final s = streamsByUrl[chapter.url];
    if (s == null) throw StateError('No mock stream for ${chapter.url}');
    return s;
  }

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
      throw StateError('No mock LX stream');

  @override
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      imageBytes;

  @override
  Future<String?> fetchText({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  }) async =>
      textsByUrl[url];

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
      const OnlineRuleTestReport(
        ok: true,
        summary: '测试通过：命中 1 条，目录 2 章/集',
        searchCount: 1,
        firstResultTitle: '示例作品甲',
        chapterCount: 2,
        firstChapterTitle: '第一章 序幕',
        contentPreview: '测试正文预览',
      );

  @override
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  }) async =>
      const OnlineVideoPlaybackProbeReport(
        ok: true,
        stage: OnlineVideoProbeStage.ok,
        summary: '抽检可播',
      );
}

void main() {
  group('OnlineRuleEvaluator', () {
    test('extracts JSONPath arrays, nested paths, fallback ||, and concat &&', () {
      const payload = '''
      {
        "data": {
          "items": [
            {
              "name": "示例作品甲",
              "meta": {"writer": "作者甲", "tag": "科幻"},
              "cover": "/img/alpha.png",
              "url": "/detail/101"
            },
            {
              "altName": "示例作品乙",
              "meta": {"writer": "作者乙", "tag": "冒险"},
              "url": "/detail/102"
            }
          ]
        }
      }
      ''';

      final nodes = OnlineRuleEvaluator.selectNodes(payload, r'$.data.items[*]');
      expect(nodes, hasLength(2));
      expect(
        OnlineRuleEvaluator.extractString(nodes[0], r'$.name || $.altName'),
        '示例作品甲',
      );
      expect(
        OnlineRuleEvaluator.extractString(nodes[1], r'$.name || $.altName'),
        '示例作品乙',
      );
      expect(
        OnlineRuleEvaluator.extractString(
          nodes[0],
          r'$.meta.writer && $.meta.tag',
        ),
        '作者甲\n科幻',
      );
    });

    test('extracts CSS selectors, lazy data-src, Legado shorthand, regex, and ## replacement', () {
      const html = '''
      <html><body>
        <div class="book-list">
          <div class="card">
            <a class="title" href="/book/1">示例长篇【精校版】</a>
            <span class="author">笔名示例<span>(签约)</span></span>
            <img data-original="/covers/c1.jpg" src="" />
          </div>
        </div>
        <script>var stream = "https://cdn.example.invalid/hls/ep1.m3u8";</script>
      </body></html>
      ''';

      final nodes = OnlineRuleEvaluator.selectNodes(html, '.book-list > .card');
      expect(nodes, hasLength(1));

      expect(
        OnlineRuleEvaluator.extractString(
          nodes.first,
          'a.title@text##【.*?】##',
        ),
        '示例长篇',
      );
      expect(
        OnlineRuleEvaluator.extractString(nodes.first, 'a.title@href'),
        '/book/1',
      );
      expect(
        OnlineRuleEvaluator.extractString(nodes.first, 'span.author@ownText'),
        '笔名示例',
      );
      expect(
        OnlineRuleEvaluator.extractString(nodes.first, 'img@src'),
        '/covers/c1.jpg',
      );
      // Legado shorthand
      expect(
        OnlineRuleEvaluator.extractString(html, 'class.card@tag.a.0@text##【.*?】##'),
        '示例长篇',
      );
      // Regex extraction
      expect(
        OnlineRuleEvaluator.extractString(html, r'regex:stream\s*=\s*"([^"]+)"'),
        'https://cdn.example.invalid/hls/ep1.m3u8',
      );
    });

    test('resolves relative URLs and cleans HTML chapter paragraphs', () {
      expect(
        OnlineRuleEvaluator.resolveUrl('https://host.invalid/a/b/index.html', '/c/1.jpg'),
        'https://host.invalid/c/1.jpg',
      );
      expect(
        OnlineRuleEvaluator.resolveUrl('https://host.invalid/a/b/', '//cdn.invalid/x.png'),
        'https://cdn.invalid/x.png',
      );

      const rawHtml = '''
      <div id="content">
        <script>alert("ad")</script>
        <p>第一段正文内容。</p>
        <p>广告水印行请忽略</p>
        <p>第二段开始。<br/>第二段换行后内容。</p>
      </div>
      ''';
      final paras = OnlineRuleEvaluator.htmlOrTextToParagraphs(
        rawHtml,
        replaceRegex: '广告水印行请忽略',
      );
      expect(paras, ['第一段正文内容。', '第二段开始。', '第二段换行后内容。']);
    });
  });

  group('OnlineRuleSource Serialization & Legado Compatibility', () {
    test('round-trips all 4 MediaType templates via toRuleJson/fromRuleJson', () {
      for (final type in MediaType.values) {
        final tpl = OnlineRuleSource.templateFor(type);
        final parsed = OnlineRuleSource.fromRuleJson(tpl.toRuleJson());
        expect(parsed.mediaType, type);
        expect(parsed.name, tpl.name);
        expect(parsed.baseUrl, tpl.baseUrl);
        expect(parsed.searchUrl, tpl.searchUrl);
      }
    });

    test('imports Legado book, comic (type=2), and audio (type=1) JSON rules seamlessly', () {
      const legadoPack = '''
      [
        {
          "bookSourceName": "兼容书源示例",
          "bookSourceUrl": "https://book.example.invalid",
          "bookSourceType": 0,
          "bookSourceGroup": "小说",
          "header": "{\\"User-Agent\\": \\"CustomAgent/1.0\\"}",
          "searchUrl": "/search?q={{key}}",
          "ruleSearch": {
            "bookList": ".item",
            "name": "a@text",
            "bookUrl": "a@href",
            "author": ".author@text"
          },
          "ruleToc": {
            "chapterList": ".toc a",
            "chapterName": "@text",
            "chapterUrl": "@href"
          },
          "ruleContent": {
            "content": "#body@html"
          }
        },
        {
          "bookSourceName": "兼容漫源示例",
          "bookSourceUrl": "https://comic.example.invalid",
          "bookSourceType": 2,
          "searchUrl": "/s?k={{key}}",
          "ruleSearch": {"bookList": "\$.list[*]", "name": "\$.t", "bookUrl": "\$.u"},
          "ruleToc": {"chapterList": "\$.chs[*]", "chapterName": "\$.t", "chapterUrl": "\$.u"},
          "ruleContent": {"content": "\$.imgs[*]"}
        },
        {
          "bookSourceName": "兼容听书源示例",
          "bookSourceUrl": "https://audio.example.invalid",
          "bookSourceType": 1,
          "searchUrl": "/s?k={{key}}",
          "ruleSearch": {"bookList": "\$.list[*]", "name": "\$.t", "bookUrl": "\$.u"},
          "ruleToc": {"chapterList": "\$.tracks[*]", "chapterName": "\$.t", "chapterUrl": "\$.u"},
          "ruleContent": {"content": "\$.playUrl"}
        }
      ]
      ''';

      final parsed = OnlineRuleSource.parseListFromJsonString(legadoPack);
      expect(parsed, hasLength(3));
      expect(parsed[0].mediaType, MediaType.book);
      expect(parsed[0].headers['User-Agent'], 'CustomAgent/1.0');
      expect(parsed[0].contentRule.content, '#body@html');

      expect(parsed[1].mediaType, MediaType.comic);
      expect(parsed[1].contentRule.images, r'$.imgs[*]');

      expect(parsed[2].mediaType, MediaType.audio);
      expect(parsed[2].contentRule.streamUrl, r'$.playUrl');
    });
  });

  group('HttpOnlineSourceClient Live Loopback End-to-End (All 4 Media Types)', () {
    late HttpServer server;
    late String baseUrl;
    final samplePng = _samplePngBytes();
    HttpOverrides? prevOverrides;

    setUpAll(() async {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        final path = req.uri.path;
        // ---- 1. GBK-encoded HTML Book endpoints ----
        if (path == '/book/search') {
          const html = '''
          <html><body>
            <div class="list">
              <div class="row">
                <a class="t" href="/book/detail/1">示例奇幻长篇</a>
                <span class="a">示例作者</span>
                <p class="d">这是一部用于验证 GBK 编码解析的示例长篇。</p>
              </div>
            </div>
          </body></html>
          ''';
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'gbk');
          req.response.add(const GbkEncoder().convert(html));
          await req.response.close();
          return;
        }
        if (path == '/book/detail/1') {
          const html = '''
          <html><body>
            <h1>示例奇幻长篇（修订版）</h1>
            <a id="toc-link" href="/book/toc/1">全部目录</a>
          </body></html>
          ''';
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'gbk');
          req.response.add(const GbkEncoder().convert(html));
          await req.response.close();
          return;
        }
        if (path == '/book/toc/1') {
          const html = '''
          <html><body>
            <ul class="chapters">
              <li><a href="/book/ch/1">第一章 启程</a></li>
              <li><a href="/book/ch/2">第二章 远航</a></li>
            </ul>
          </body></html>
          ''';
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'gbk');
          req.response.add(const GbkEncoder().convert(html));
          await req.response.close();
          return;
        }
        if (path == '/book/ch/1') {
          const html = '''
          <html><body>
            <div id="txt">
              <p>清晨的薄雾笼罩着港湾。</p>
              <p>[广告提示] 欢迎收藏本站</p>
              <p>远方传来了起航的钟声。</p>
            </div>
          </body></html>
          ''';
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'gbk');
          req.response.add(const GbkEncoder().convert(html));
          await req.response.close();
          return;
        }

        // ---- 2. JSON Comic endpoints with Referer-checked image ----
        if (path == '/comic/explore' || path == '/comic/search') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'data': [
              {
                'title': '示例条漫系列',
                'author': '画师示例',
                'cover': '/comic/img/cover.png',
                'url': '/comic/detail/9',
              }
            ],
          }));
          await req.response.close();
          return;
        }
        if (path == '/comic/detail/9') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'chapters': [
              {'title': '第 1 话', 'url': '/comic/ch/9-1'},
            ],
          }));
          await req.response.close();
          return;
        }
        if (path == '/comic/ch/9-1') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'pages': ['/comic/img/p1.png', '/comic/img/p2.png'],
          }));
          await req.response.close();
          return;
        }
        if (path.startsWith('/comic/img/')) {
          final referer = req.headers.value('referer') ?? '';
          if (!referer.contains('127.0.0.1')) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }
          req.response.headers.contentType = ContentType('image', 'png');
          req.response.add(samplePng);
          await req.response.close();
          return;
        }

        // ---- 3. POST JSON Video endpoints ----
        if (path == '/video/search' && req.method == 'POST') {
          final body = await utf8.decoder.bind(req).join();
          final okBody = body.contains('keyword=');
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'items': okBody
                ? [
                    {
                      'name': '示例剧集甲',
                      'url': '/video/detail/7',
                      'overview': '用于测试 POST 搜索与在线视频流解析的示例剧集。',
                    }
                  ]
                : [],
          }));
          await req.response.close();
          return;
        }
        if (path == '/video/detail/7') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'episodes': [
              {'title': '第 01 集', 'url': '/video/play/7-1'},
            ],
          }));
          await req.response.close();
          return;
        }
        if (path == '/video/play/7-1') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'stream': '$baseUrl/cdn/ep1.m3u8',
            'danmaku': '$baseUrl/cdn/ep1.xml',
            'sub': '$baseUrl/cdn/ep1.vtt',
          }));
          await req.response.close();
          return;
        }

        // ---- 4. JSON Audio endpoints + LRC ----
        if (path == '/audio/search') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'albums': [
              {
                'title': '示例有声专辑',
                'artist': '播讲人示例',
                'url': '/audio/detail/3',
              }
            ],
          }));
          await req.response.close();
          return;
        }
        if (path == '/audio/detail/3') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'tracks': [
              {'title': '第 01 轨 引子', 'url': '/audio/track/3-1'},
            ],
          }));
          await req.response.close();
          return;
        }
        if (path == '/audio/track/3-1') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'audioUrl': '$baseUrl/cdn/track1.mp3',
            'lrcUrl': '/audio/lyrics/3-1.lrc',
          }));
          await req.response.close();
          return;
        }
        if (path == '/audio/lyrics/3-1.lrc') {
          req.response.write('[00:01.00]第一句示例歌词\n[00:05.50]第二句示例歌词\n');
          await req.response.close();
          return;
        }

        // ---- 5. Remote rule pack URL ----
        if (path == '/rules.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode([
            OnlineRuleSource.templateFor(MediaType.book)
                .copyWith(name: '远程同步图书源', baseUrl: baseUrl)
                .toRuleJson(),
          ]));
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });
    });

    tearDownAll(() async {
      await server.close(force: true);
      HttpOverrides.global = prevOverrides;
    });

    test('executes GBK HTML book rule end-to-end (search -> detail/toc -> chapter -> testSource)', () async {
      final client = HttpOnlineSourceClient();
      final src = OnlineRuleSource(
        uuid: 'book-src-1',
        name: '本地回环图书源',
        mediaType: MediaType.book,
        baseUrl: baseUrl,
        charset: 'gbk',
        searchUrl: '/book/search?q={{key}}',
        searchRule: const OnlineListRule(
          list: '.list > .row',
          title: 'a.t@text',
          url: 'a.t@href',
          author: '.a@text',
          summary: '.d@text',
        ),
        detailRule: const OnlineDetailRule(
          title: 'h1@text',
          tocUrl: '#toc-link@href',
        ),
        tocRule: const OnlineTocRule(
          list: 'ul.chapters a',
          title: '@text',
          url: '@href',
        ),
        contentRule: const OnlineContentRule(
          content: '#txt@html',
          replaceRegex: r'\[广告提示\].*',
        ),
      );

      final hits = await client.search(source: src, query: '示例');
      expect(hits, hasLength(1));
      expect(hits.first.title, '示例奇幻长篇');
      expect(hits.first.author, '示例作者');

      final detail = await client.fetchDetailAndToc(source: src, item: hits.first);
      expect(detail.title, '示例奇幻长篇（修订版）');
      expect(detail.chapters, hasLength(2));
      expect(detail.chapters.first.title, '第一章 启程');

      final ch = await client.fetchBookChapter(
        source: src,
        chapter: detail.chapters.first,
      );
      expect(ch.paragraphs, ['清晨的薄雾笼罩着港湾。', '远方传来了起航的钟声。']);

      final report = await client.testSource(source: src, keyword: '示例');
      expect(report.ok, isTrue);
      expect(report.chapterCount, 2);
      expect(report.contentPreview, contains('清晨的薄雾'));
    });

    test('executes JSON comic rule + Referer-checked fetchImageBytes', () async {
      final client = HttpOnlineSourceClient();
      final src = OnlineRuleSource(
        uuid: 'comic-src-1',
        name: '本地回环漫画源',
        mediaType: MediaType.comic,
        baseUrl: baseUrl,
        exploreUrl: '/comic/explore',
        searchUrl: '/comic/search?q={{key}}',
        searchRule: const OnlineListRule(
          list: r'$.data[*]',
          title: r'$.title',
          url: r'$.url',
          author: r'$.author',
          cover: r'$.cover',
        ),
        tocRule: const OnlineTocRule(
          list: r'$.chapters[*]',
          title: r'$.title',
          url: r'$.url',
        ),
        contentRule: const OnlineContentRule(images: r'$.pages[*]'),
      );

      final explored = await client.explore(source: src);
      expect(explored, hasLength(1));
      final detail = await client.fetchDetailAndToc(
        source: src,
        item: explored.first,
      );
      final pages = await client.fetchComicPages(
        source: src,
        chapter: detail.chapters.first,
      );
      expect(pages.imageUrls, hasLength(2));
      final bytes = await client.fetchImageBytes(
        url: pages.imageUrls.first,
        headers: pages.headers,
      );
      expect(bytes, isNotNull);
      expect(bytes!.length, samplePng.length);
    });

    test('executes POST JSON video rule + stream/danmaku/subtitle extraction', () async {
      final client = HttpOnlineSourceClient();
      final src = OnlineRuleSource(
        uuid: 'video-src-1',
        name: '本地回环视频源',
        mediaType: MediaType.video,
        baseUrl: baseUrl,
        searchUrl: '/video/search,{"method":"POST","body":"keyword={{key}}"}',
        searchRule: const OnlineListRule(
          list: r'$.items[*]',
          title: r'$.name',
          url: r'$.url',
          summary: r'$.overview',
        ),
        tocRule: const OnlineTocRule(
          list: r'$.episodes[*]',
          title: r'$.title',
          url: r'$.url',
        ),
        contentRule: const OnlineContentRule(
          streamUrl: r'$.stream',
          danmakuUrl: r'$.danmaku',
          subtitles: r'$.sub',
          mediaHeaders: {'X-Client-Mode': 'Cinema'},
        ),
      );

      final hits = await client.search(source: src, query: '剧集');
      expect(hits, hasLength(1));
      final detail = await client.fetchDetailAndToc(source: src, item: hits.first);
      final stream = await client.resolveStream(
        source: src,
        chapter: detail.chapters.first,
      );
      expect(stream.streamUrl, '$baseUrl/cdn/ep1.m3u8');
      expect(stream.danmakuUrl, '$baseUrl/cdn/ep1.xml');
      expect(stream.subtitleUrl, '$baseUrl/cdn/ep1.vtt');
      expect(stream.headers['X-Client-Mode'], 'Cinema');
    });

    test('executes JSON audio rule + remote .lrc fetchText + fetchSourcesFromUrl', () async {
      final client = HttpOnlineSourceClient();
      final src = OnlineRuleSource(
        uuid: 'audio-src-1',
        name: '本地回环音频源',
        mediaType: MediaType.audio,
        baseUrl: baseUrl,
        searchUrl: '/audio/search?q={{key}}',
        searchRule: const OnlineListRule(
          list: r'$.albums[*]',
          title: r'$.title',
          url: r'$.url',
          author: r'$.artist',
        ),
        tocRule: const OnlineTocRule(
          list: r'$.tracks[*]',
          title: r'$.title',
          url: r'$.url',
        ),
        contentRule: const OnlineContentRule(
          streamUrl: r'$.audioUrl',
          lyrics: r'$.lrcUrl',
        ),
      );

      final report = await client.testSource(source: src, keyword: '有声');
      expect(report.ok, isTrue);
      expect(report.contentPreview, '$baseUrl/cdn/track1.mp3');

      final hits = await client.search(source: src, query: '有声');
      final detail = await client.fetchDetailAndToc(source: src, item: hits.first);
      final stream = await client.resolveStream(
        source: src,
        chapter: detail.chapters.first,
      );
      expect(stream.lyricsTextOrUrl, '$baseUrl/audio/lyrics/3-1.lrc');
      final lrcRaw = await client.fetchText(url: stream.lyricsTextOrUrl!);
      expect(lrcRaw, contains('第一句示例歌词'));

      final remotePack = await client.fetchSourcesFromUrl(url: '$baseUrl/rules.json');
      expect(remotePack, hasLength(1));
      expect(remotePack.first.name, '远程同步图书源');
    });
  });

  group('Drift Schema v10 Repository & Fail-Closed Backup Header Sanitization', () {
    test('CRUD, dedup import, toggle, and soft delete on OnlineSourcesTable', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      final tplBook = OnlineRuleSource.templateFor(MediaType.book);
      final tplVideo = OnlineRuleSource.templateFor(MediaType.video);

      final imported1 = await repo.importSources([tplBook, tplVideo]);
      expect(imported1, 2);

      // Re-importing same (mediaType, baseUrl, name) updates in place rather than duplicating.
      final imported2 = await repo.importSources([
        tplBook.copyWith(comment: '已更新备注'),
      ]);
      expect(imported2, 1);

      final all = await repo.getActiveSources();
      expect(all, hasLength(2));
      final booksOnly = await repo.getActiveSources(mediaType: MediaType.book);
      expect(booksOnly, hasLength(1));
      expect(booksOnly.first.comment, '已更新备注');

      await repo.setEnabled(booksOnly.first.uuid, false);
      final enabledBooks = (await repo.getActiveSources(
        mediaType: MediaType.book,
      ))
          .where((s) => s.enabled)
          .toList();
      expect(enabledBooks, isEmpty);

      await repo.softDeleteSource(booksOnly.first.uuid);
      expect(await repo.getActiveSources(), hasLength(1));
    });

    test('exportBackupZip strips Authorization & Cookie from online_sources.rule_json and leaves zero residual bytes', () async {
      final tmpDir = await Directory.systemTemp.createTemp('medianook_v3_bkp_');
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmpDir.path, 'bin'),
        defaultDataDir: p.join(tmpDir.path, 'data'),
      );
      final dbFile = File(resolver.databaseFilePath);
      await dbFile.parent.create(recursive: true);

      final db = AppDatabase(NativeDatabase(dbFile));
      final repo = DriftOnlineSourceRepository(db);

      const secretAuth = 'Bearer SECRET_ONLINE_AUTH_TOKEN_8842';
      const secretCookie = 'session_id=SECRET_ONLINE_COOKIE_9951';

      await repo.upsertSource(
        OnlineRuleSource.templateFor(MediaType.comic).copyWith(
          headers: {
            'Authorization': secretAuth,
            'Accept-Language': 'zh-CN',
          },
          contentRule: const OnlineContentRule(
            images: r'$.pages[*]',
            mediaHeaders: {
              'Cookie': secretCookie,
              'X-Custom-Format': 'webp',
            },
          ),
        ),
      );
      await db.checkpointWal();
      await db.close();

      final zipPath = p.join(tmpDir.path, 'backup.zip');
      await resolver.exportBackupZip(zipPath);

      final archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
      final dbEntry = archive.files.firstWhere(
        (f) => f.name.endsWith('medianook.sqlite'),
      );
      final exportedDbBytes = Uint8List.fromList(dbEntry.content as List<int>);
      final rawLatin1 = latin1.decode(exportedDbBytes);

      // Zero raw secret bytes anywhere in the vacuumed backup SQLite binary.
      expect(rawLatin1.contains(secretAuth), isFalse);
      expect(rawLatin1.contains(secretCookie), isFalse);

      // Non-sensitive headers remain intact in the exported SQLite row.
      final verifyFile = File(p.join(tmpDir.path, 'verify.sqlite'));
      await verifyFile.writeAsBytes(exportedDbBytes, flush: true);
      final rawDb = sq.sqlite3.open(verifyFile.path);
      try {
        final rows = rawDb.select('SELECT rule_json FROM online_sources');
        expect(rows, hasLength(1));
        final parsed =
            jsonDecode(rows.first['rule_json'] as String) as Map<String, dynamic>;
        final headers = parsed['headers'] as Map<String, dynamic>;
        expect(headers['Accept-Language'], 'zh-CN');
        expect(headers.containsKey('Authorization'), isFalse);
        final mediaHeaders =
            (parsed['contentRule'] as Map<String, dynamic>)['mediaHeaders']
                as Map<String, dynamic>;
        expect(mediaHeaders['X-Custom-Format'], 'webp');
        expect(mediaHeaders.containsKey('Cookie'), isFalse);
      } finally {
        rawDb.close();
      }
    });
  });

  group('Online Audio Controller & Online UI Widget Tests', () {
    test('AudioPlaybackController resolves online audio stream & remote .lrc lyrics without polluting local reading_progress', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);
      final savedSrc = await repo.upsertSource(
        OnlineRuleSource.templateFor(MediaType.audio).copyWith(
          name: '测试在线音频源',
          baseUrl: 'https://audio.example.invalid',
        ),
      );

      final fakeSvc = _FakeOnlineSourceService(
        streamsByUrl: {
          'https://audio.example.invalid/track/1': const OnlineResolvedStream(
            streamUrl: 'https://cdn.example.invalid/t1.mp3',
            headers: {'Referer': 'https://audio.example.invalid'},
            lyricsTextOrUrl: 'https://audio.example.invalid/t1.lrc',
          ),
        },
        textsByUrl: {
          'https://audio.example.invalid/t1.lrc':
              '[00:02.00]在线歌词第一行\n[00:08.00]在线歌词第二行',
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeSvc),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(audioPlaybackProvider.notifier);
      await ctrl.playTrackList([
        AudioQueueTrack(
          mediaItemUuid: 'online-audio::test::1',
          sourceRootPath: '',
          relativePath: '',
          title: '在线测试音轨',
          artist: '播讲示例',
          albumTitle: '在线测试专辑',
          trackNumber: 1,
          isLongAudio: true,
          onlineSourceUuid: savedSrc.uuid,
          onlineChapterUrl: 'https://audio.example.invalid/track/1',
        ),
      ]);
      await ctrl.waitForLyricsLoad();

      final st = container.read(audioPlaybackProvider);
      expect(st.hasActiveTrack, isTrue);
      expect(st.errorMessage, isNull);
      expect(st.currentLyrics, isNotNull);
      expect(st.currentLyrics!.isSynced, isTrue);
      expect(st.currentLyrics!.lines.first.text, '在线歌词第一行');

      // Calling persistProgressNow on an online track must be a no-op.
      await ctrl.seek(const Duration(seconds: 30));
      await ctrl.persistProgressNow();
      final savedProgress = await container
          .read(readingProgressRepositoryProvider)
          .getProgress('online-audio::test::1');
      expect(savedProgress, isNull);
    });

    testWidgets('OnlineDiscoverPage -> OnlineDetailPage -> OnlineBookReaderPage end-to-end flow', (tester) async {
      OnlineCoverMemoryCache.clear();
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final bookSrc = await tester.runAsync(() async {
        final repo = DriftOnlineSourceRepository(db);
        return repo.upsertSource(
          OnlineRuleSource.templateFor(MediaType.book).copyWith(
            name: '示例在线图书源',
            baseUrl: 'https://books.example.invalid',
          ),
        );
      });

      final fakeSvc = _FakeOnlineSourceService(
        searchResults: const [
          OnlineSearchResult(
            sourceUuid: '',
            sourceName: '示例在线图书源',
            mediaType: MediaType.book,
            title: '示例在线长篇小说',
            detailUrl: 'https://books.example.invalid/book/100',
            author: '作者示例',
            summary: '用于界面测试的在线图书简介。',
          ),
        ],
        detailByUrl: {
          'https://books.example.invalid/book/100': OnlineWorkDetail(
            source: bookSrc!,
            title: '示例在线长篇小说',
            detailUrl: 'https://books.example.invalid/book/100',
            author: '作者示例',
            summary: '用于界面测试的在线图书简介。',
            chapters: const [
              OnlineChapter(
                index: 0,
                title: '第一章 序幕',
                url: 'https://books.example.invalid/book/100/ch1',
              ),
              OnlineChapter(
                index: 1,
                title: '第二章 旅程',
                url: 'https://books.example.invalid/book/100/ch2',
              ),
            ],
          ),
        },
        chaptersByUrl: const {
          'https://books.example.invalid/book/100/ch1':
              OnlineBookChapterContent(
            title: '第一章 序幕',
            paragraphs: ['第一章的第一段测试正文。'],
          ),
          'https://books.example.invalid/book/100/ch2':
              OnlineBookChapterContent(
            title: '第二章 旅程',
            paragraphs: ['第二章的新旅程正文。'],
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

      await tester.runAsync(() async {
        await container.read(appSettingsProvider.future);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OnlineDiscoverPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('已启用 1 个规则源'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('online_search_input')), '示例');
      await tester.tap(find.byKey(const Key('online_search_submit_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('示例在线长篇小说'), findsOneWidget);

      // Tap result card -> opens OnlineDetailPage
      await tester.tap(find.text('示例在线长篇小说'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(OnlineDetailPage), findsOneWidget);
      expect(find.text('第一章 序幕'), findsOneWidget);
      expect(find.text('第二章 旅程'), findsOneWidget);

      // Launch OnlineBookReaderPage (unified ReflowReaderPage workbench) via primary CTA
      await tester.tap(find.byKey(const Key('online_detail_primary_cta')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(OnlineBookReaderPage), findsOneWidget);
      expect(
        find.textContaining('第一章的第一段测试正文。', findRichText: true),
        findsOneWidget,
      );

      // Navigate to Next Chapter via unified ReaderWorkbenchShell toolbar
      await tester.tap(find.byTooltip('下一章'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.textContaining('第二章的新旅程正文。', findRichText: true),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('OnlineComicReaderPage renders pages via fetchImageBytes and toggles single-page mode', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final comicSrc = OnlineRuleSource.templateFor(MediaType.comic);
      final detail = OnlineWorkDetail(
        source: comicSrc,
        title: '示例在线漫画',
        detailUrl: 'https://comics.example.invalid/c1',
        chapters: const [
          OnlineChapter(
            index: 0,
            title: '第 1 话',
            url: 'https://comics.example.invalid/c1/ch1',
          ),
        ],
      );

      final fakeSvc = _FakeOnlineSourceService(
        comicPagesByUrl: const {
          'https://comics.example.invalid/c1/ch1': OnlineComicChapterPages(
            title: '第 1 话',
            imageUrls: [
              'https://comics.example.invalid/p1.png',
              'https://comics.example.invalid/p2.png',
            ],
          ),
        },
        imageBytes: _samplePngBytes(),
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(fakeSvc),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OnlineComicReaderPage(detail: detail),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byType(Image, skipOffstage: false), findsAtLeastNWidgets(1));

      // Switch to Single-Page mode via unified ComicReaderPage Ribbon button
      await tester.tap(find.byTooltip('单页模式'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('1 / 2', skipOffstage: false), findsOneWidget);

      // Default comic direction is RTL, so PageDown / ArrowLeft advances to page 2.
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('2 / 2', skipOffstage: false), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('OnlineSourceManagerDialog batch-selects all and deletes all in one action', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);

      await tester.runAsync(() async {
        await repo.importSources([
          OnlineRuleSource.templateFor(MediaType.book).copyWith(name: '测试源一'),
          OnlineRuleSource.templateFor(MediaType.comic).copyWith(name: '测试源二'),
          OnlineRuleSource.templateFor(MediaType.video).copyWith(name: '测试源三'),
        ]);
      });

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSourceService()),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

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
                  onPressed: () => showOnlineSourceManagerDialog(
                    context: ctx,
                    ref: ref,
                  ),
                  child: const Text('OPEN_MGR'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('OPEN_MGR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('测试源一'), findsOneWidget);
      expect(find.text('测试源三'), findsOneWidget);

      await tester.tap(find.byKey(const Key('online_batch_mode_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('online_batch_select_all_btn')));
      await tester.pump();
      expect(find.text('已选 3 / 3 条'), findsOneWidget);

      await tester.tap(find.byKey(const Key('online_batch_delete_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('online_batch_delete_confirm_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final remaining = await tester.runAsync(() => repo.getActiveSources());
      expect(remaining, isEmpty);

      // Drain showModernToast's 3.2s auto-dismiss timer cleanly.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('MediaLibraryPage header wraps cleanly with zero overflow at 920px minimum width', (tester) async {
      await tester.binding.setSurfaceSize(const Size(920, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaLibraryPage(
              mediaType: MediaType.audio,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('v3.0.1 Smart Audio Partition Folder Merging', () {
    test('isAudioPartitionFolderName identifies numeric ranges & disc/volume labels without false positives', () {
      expect(isAudioPartitionFolderName('1-100'), isTrue);
      expect(isAudioPartitionFolderName('101-200'), isTrue);
      expect(isAudioPartitionFolderName('001~100'), isTrue);
      expect(isAudioPartitionFolderName('CD1'), isTrue);
      expect(isAudioPartitionFolderName('Disc 2'), isTrue);
      expect(isAudioPartitionFolderName('Vol.3'), isTrue);
      expect(isAudioPartitionFolderName('第一部'), isTrue);
      expect(isAudioPartitionFolderName('第1-100集'), isTrue);
      expect(isAudioPartitionFolderName('番外'), isTrue);

      expect(isAudioPartitionFolderName('AlbumAlpha'), isFalse);
      expect(isAudioPartitionFolderName('ArtistOne - Greatest Hits'), isFalse);
      expect(isAudioPartitionFolderName('古典钢琴精选集'), isFalse);
    });

    test('merges mounted audiobook root with numeric partition folders (1-100, 101-200, 201-300) into ONE album while keeping mixed album folders separate', () async {
      final tmpDir = await Directory.systemTemp.createTemp('medianook_audio_part_');
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final sourceRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmpDir.path, 'bin'),
        defaultDataDir: p.join(tmpDir.path, 'data'),
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: resolver,
        videoThumbnailExtractor: _NoopVideoThumbExtractor(),
        sourceRepository: sourceRepo,
      );

      // Case 1: Single audiobook mounted directly as source root with 1-100, 101-200, 201-300 subfolders.
      final bookRoot = Directory(p.join(tmpDir.path, '示例有声长篇合集'));
      for (final part in const ['1-100', '101-200', '201-300']) {
        final d = Directory(p.join(bookRoot.path, part));
        await d.create(recursive: true);
        await File(p.join(d.path, '${part}_01.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
        await File(p.join(d.path, '${part}_02.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
      }
      final bookSrc = await sourceRepo.addSource(
        name: '示例有声长篇合集',
        rootPath: bookRoot.path,
        mediaType: MediaType.audio,
      );
      await scanner.scanSource(bookSrc.uuid);

      final itemsAfterBook = await libRepo.watchItemsByType(MediaType.audio).first;
      expect(itemsAfterBook, hasLength(1));
      expect(itemsAfterBook.single.item.title, '示例有声长篇合集');
      expect(itemsAfterBook.single.item.relativePath, '.');
      expect(itemsAfterBook.single.item.subType, MediaSubType.audioAlbum);
      expect(itemsAfterBook.single.item.unitCount, 6);

      final chapters = await libRepo.getChaptersForItem(itemsAfterBook.single.item.uuid);
      expect(chapters, hasLength(6));
      expect(
        chapters.map((c) => c.seasonName).toSet(),
        {'1-100', '101-200', '201-300'},
      );

      // Case 2: Mixed music library root with distinct album folders stays separated!
      final musicRoot = Directory(p.join(tmpDir.path, '混合音乐库'));
      for (final album in const ['专辑甲', '专辑乙']) {
        final d = Directory(p.join(musicRoot.path, album));
        await d.create(recursive: true);
        await File(p.join(d.path, '01.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
        await File(p.join(d.path, '02.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
      }
      final musicSrc = await sourceRepo.addSource(
        name: '混合音乐库',
        rootPath: musicRoot.path,
        mediaType: MediaType.audio,
      );
      await scanner.scanSource(musicSrc.uuid);

      final allAudioItems = await libRepo.watchItemsByType(MediaType.audio).first;
      expect(allAudioItems, hasLength(3));
      expect(
        allAudioItems.map((e) => e.item.title).toSet(),
        {'示例有声长篇合集', '专辑甲', '专辑乙'},
      );
    });
  });

  group('v3.0.2 Audio Root Bonus Merge, Legado Syntax & JS Diagnostics', () {
    test('merges partitioned audiobook root WITH loose root bonus tracks & non-standard root cover image while keeping mixed music library separate', () async {
      final tmpDir = await Directory.systemTemp.createTemp('medianook_audio_v302_');
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final sourceRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmpDir.path, 'bin'),
        defaultDataDir: p.join(tmpDir.path, 'data'),
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: resolver,
        videoThumbnailExtractor: _NoopVideoThumbExtractor(),
        sourceRepository: sourceRepo,
      );

      // Case A: Partitioned audiobook root with loose bonus .wma tracks AND a non-standard cover image in root.
      final bookRoot = Directory(p.join(tmpDir.path, '示例有声长篇含附赠'));
      for (final part in const ['1-100', '101-200', '201-300']) {
        final d = Directory(p.join(bookRoot.path, part));
        await d.create(recursive: true);
        await File(p.join(d.path, '${part}_01.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
        await File(p.join(d.path, '${part}_02.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
      }
      await File(p.join(bookRoot.path, '片头曲.wma')).writeAsBytes([0x30, 0x26, 0xB2, 0x75]);
      await File(p.join(bookRoot.path, '片尾曲.wma')).writeAsBytes([0x30, 0x26, 0xB2, 0x75]);
      await File(p.join(bookRoot.path, '简介宣传图.png')).writeAsBytes(_samplePngBytes());

      final bookSrc = await sourceRepo.addSource(
        name: '示例有声长篇含附赠',
        rootPath: bookRoot.path,
        mediaType: MediaType.audio,
      );
      await scanner.scanSource(bookSrc.uuid);

      final items = await libRepo.watchItemsByType(MediaType.audio).first;
      expect(items, hasLength(1));
      expect(items.single.item.title, '示例有声长篇含附赠');
      expect(items.single.item.relativePath, '.');
      expect(items.single.item.subType, MediaSubType.audioAlbum);
      expect(items.single.item.unitCount, 8);
      expect(items.single.item.coverCacheKey, isNotNull);
      expect(items.single.item.coverCacheKey!.isNotEmpty, isTrue);

      final chapters = await libRepo.getChaptersForItem(items.single.item.uuid);
      expect(chapters, hasLength(8));
      expect(
        chapters.map((c) => c.seasonName).toSet(),
        {'1-100', '101-200', '201-300', '附赠 / 根目录'},
      );
      // Numeric partitions sort ahead of root bonus group.
      expect(chapters.first.seasonName, '1-100');
      expect(chapters.last.seasonName, '附赠 / 根目录');

      // Case B: Mixed music library root with loose singles AND distinct album folders stays separate.
      final mixedRoot = Directory(p.join(tmpDir.path, '混合曲库根目录'));
      for (final album in const ['独立专辑甲', '独立专辑乙']) {
        final d = Directory(p.join(mixedRoot.path, album));
        await d.create(recursive: true);
        await File(p.join(d.path, '01.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
        await File(p.join(d.path, '02.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
      }
      await File(p.join(mixedRoot.path, '散落单曲一.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);
      await File(p.join(mixedRoot.path, '散落单曲二.mp3')).writeAsBytes([0xFF, 0xFB, 0x90, 0x00]);

      final mixedSrc = await sourceRepo.addSource(
        name: '混合曲库根目录',
        rootPath: mixedRoot.path,
        mediaType: MediaType.audio,
      );
      await scanner.scanSource(mixedSrc.uuid);

      final allItems = await libRepo.watchItemsByType(MediaType.audio).first;
      // 1 merged audiobook + 2 separate albums + 2 loose singles = 5 items.
      expect(allItems, hasLength(5));
      expect(
        allItems.map((e) => e.item.title).toSet(),
        {'示例有声长篇含附赠', '独立专辑甲', '独立专辑乙', '散落单曲一', '散落单曲二'},
      );
    });

    test('OnlineRuleEvaluator supports Legado && union, leading - reverse, bare steps/attrs, !exclusion, regex \$1 backrefs, and img HTML extraction', () {
      const html = '''
      <html><body>
        <ul class="featured">
          <li>
            <a class="t" href="/comic/900/">示例主推漫画</a>
            <div class="cover" style="background-image:url(https://img.example.invalid/c0.jpg)"></div>
          </li>
        </ul>
        <ul class="regular">
          <li>
            <a class="t" href="/comic/901/">示例普通漫画</a>
            <div class="cover" style="background-image:url(https://img.example.invalid/c1.jpg)"></div>
          </li>
        </ul>
        <ul id="toc-list">
          <li><a href="/ch/3">第 3 话</a></li>
          <li><a href="/ch/2">第 2 话</a></li>
          <li><a href="/ch/1">第 1 话</a></li>
        </ul>
      </body></html>
      ''';

      // && union in selectNodes
      final combined = OnlineRuleEvaluator.selectNodes(
        html,
        'class.featured&&class.regular@tag.li',
      );
      expect(combined, hasLength(2));
      expect(
        OnlineRuleEvaluator.extractString(
          combined[0],
          r'class.t@href##(\/.*\/)##https://m.example.invalid$1',
        ),
        'https://m.example.invalid/comic/900/',
      );
      expect(
        OnlineRuleEvaluator.extractString(
          combined[1],
          r'class.cover@style##.*\(([^\)]+)\)##$1',
        ),
        'https://img.example.invalid/c1.jpg',
      );

      // Leading '-' reverse prefix + bare tag steps '@li@a' + bare 'text' / 'href'
      final reversedToc = OnlineRuleEvaluator.selectNodes(html, '-id.toc-list@li@a');
      expect(reversedToc, hasLength(3));
      expect(OnlineRuleEvaluator.extractString(reversedToc.first, 'text'), '第 1 话');
      expect(OnlineRuleEvaluator.extractString(reversedToc.first, 'href'), '/ch/1');
      expect(OnlineRuleEvaluator.extractString(reversedToc.last, 'text'), '第 3 话');

      // !0:1 index exclusion
      final excluded = OnlineRuleEvaluator.selectNodes(html, 'id.toc-list@li!0:1@a');
      expect(excluded, hasLength(1));
      expect(OnlineRuleEvaluator.extractString(excluded.single, 'text'), '第 1 话');

      // Declarative <img> HTML extraction
      const imgFragment =
          '<p><img src="/p/1.jpg"><img data-src="https://cdn.example.invalid/p/2.webp"></p>';
      expect(
        OnlineRuleEvaluator.extractImgUrlsFromHtml(imgFragment),
        ['/p/1.jpg', 'https://cdn.example.invalid/p/2.webp'],
      );
    });

    test('detects JS-dependent Legado rules and handles multi-line exploreUrl, inline GBK charset, and HTML <img> comic pages', () async {
      final jsBookSrc = OnlineRuleSource(
        uuid: 'js-src-1',
        name: '脚本依赖示例源',
        mediaType: MediaType.book,
        baseUrl: 'https://js.example.invalid',
        searchUrl: '@js: var q = key; "https://js.example.invalid/s?q=" + q',
        searchRule: const OnlineListRule(
          list: '<js>Packages.javax.crypto.Cipher.getInstance("DESede")</js>',
          title: 'name',
          url: 'url',
        ),
        contentRule: const OnlineContentRule(
          content: '@js: eval(result)',
        ),
      );
      expect(jsBookSrc.usesUnsupportedScript, isTrue);
      expect(
        jsBookSrc.unsupportedScriptFields,
        containsAll(['searchUrl', 'searchRule.list', 'contentRule.content']),
      );

      final client = HttpOnlineSourceClient(enableJsSandbox: false);
      final jsReport = await client.testSource(source: jsBookSrc, keyword: '测试');
      expect(jsReport.ok, isFalse);
      expect(jsReport.error, 'unsupported_js_script');
      expect(jsReport.summary, contains('沙箱 JS 规则引擎'));

      // Live loopback verification for inline GBK charset, multi-line exploreUrl, and HTML <img> comic extraction.
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      String? capturedRawQuery;
      addTearDown(() async {
        await server.close(force: true);
        HttpOverrides.global = prevOverrides;
      });
      final baseUrl = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        if (req.uri.path == '/gbk-search') {
          capturedRawQuery = req.uri.query;
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'gbk');
          const html =
              '<html><body><div class="row"><a href="/c/1">示例GBK漫画</a></div></body></html>';
          req.response.add(const GbkEncoder().convert(html));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/explore/hot/1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><div class="row"><a href="/c/1">示例发现漫画</a></div></body></html>',
          );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/c/1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><ul id="chs"><li><a href="/p/2">第2话</a></li><li><a href="/p/1">第1话</a></li></ul></body></html>',
          );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/p/1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><div id="viewer"><img data-src="/img/a.jpg"><img src="/img/b.jpg"></div></body></html>',
          );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final declarativeComicSrc = OnlineRuleSource(
        uuid: 'decl-comic-1',
        name: '纯声明式示例漫源',
        mediaType: MediaType.comic,
        baseUrl: baseUrl,
        searchUrl: '/gbk-search?k={{key}},{"charset":"gbk"}',
        exploreUrl: '分类标题::\n热门推荐::/explore/hot/{{page}}\n完结榜单::/explore/done/{{page}}',
        searchRule: const OnlineListRule(
          list: 'class.row',
          title: 'tag.a@text',
          url: 'tag.a@href',
        ),
        tocRule: const OnlineTocRule(
          list: '-id.chs@li@a',
          title: 'text',
          url: 'href',
        ),
        contentRule: const OnlineContentRule(
          images: 'id.viewer@html',
        ),
      );
      expect(declarativeComicSrc.usesUnsupportedScript, isFalse);

      final searchHits = await client.search(source: declarativeComicSrc, query: '示例');
      expect(searchHits, hasLength(1));
      expect(searchHits.single.title, '示例GBK漫画');
      // '示例' in GBK is 0xCA 0xBE 0xC0 0xFD
      expect(capturedRawQuery, contains('%CA%BE%C0%FD'));

      final exploreHits = await client.explore(source: declarativeComicSrc, page: 1);
      expect(exploreHits, hasLength(1));
      expect(exploreHits.single.title, '示例发现漫画');

      final detail = await client.fetchDetailAndToc(
        source: declarativeComicSrc,
        item: exploreHits.single,
      );
      expect(detail.chapters, hasLength(2));
      expect(detail.chapters.first.title, '第1话');

      final pages = await client.fetchComicPages(
        source: declarativeComicSrc,
        chapter: detail.chapters.first,
      );
      expect(pages.imageUrls, ['$baseUrl/img/a.jpg', '$baseUrl/img/b.jpg']);
    });

    testWidgets('OnlineSourceManagerDialog displays JS compatibility warning badge on script-dependent rules', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);
      await tester.runAsync(() async {
        await repo.importSources([
          OnlineRuleSource.templateFor(MediaType.book).copyWith(
            name: '含脚本测试源',
            contentRule: const OnlineContentRule(content: '@js: eval(result)'),
          ),
        ]);
      });

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineSourceServiceProvider.overrideWithValue(_FakeOnlineSourceService()),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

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
                  onPressed: () => showOnlineSourceManagerDialog(
                    context: ctx,
                    ref: ref,
                  ),
                  child: const Text('OPEN_JS_BADGE_MGR'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('OPEN_JS_BADGE_MGR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('含脚本测试源'), findsOneWidget);
      expect(find.text('JS'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}

class _NoopVideoThumbExtractor implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      null;
}
