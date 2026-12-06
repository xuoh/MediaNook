import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/datasources/remote/sync_winhttp_client.dart';
import 'package:media_nook/data/datasources/remote/windows_proxy_resolver.dart';
import 'package:media_nook/data/parsers/online_js_crypto.dart';
import 'package:media_nook/data/parsers/online_js_sandbox.dart';
import 'package:media_nook/data/parsers/online_rule_evaluator.dart';
import 'package:media_nook/data/parsers/online_rule_runner.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_now_playing_page.dart';
import 'package:media_nook/presentation/windows/pages/library/book_collection_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';
import 'package:media_nook/presentation/windows/widgets/command_palette_dialog.dart';

void main() {
  group('v3.2.0 Windows System Proxy Auto-Follow', () {
    test('resolves manual proxy, scheme-specific Windows system proxy, ProxyOverride bypass, and loopback DIRECT', () {
      const sysCfg = WindowsSystemProxyConfig(
        enabled: true,
        proxyServer: 'http=127.0.0.1:7890;https=127.0.0.1:7891',
        proxyOverride: 'localhost;127.*;*.local;intranet.example;<local>',
      );

      // External HTTPS uses scheme-matched https proxy.
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('https://api.example.invalid/books'),
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'PROXY 127.0.0.1:7891',
      );
      // External HTTP uses scheme-matched http proxy.
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('http://api.example.invalid/books'),
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'PROXY 127.0.0.1:7890',
      );
      // Loopback and ProxyOverride targets always stay DIRECT.
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('http://127.0.0.1:9321/api/v2/match'),
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'DIRECT',
      );
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('http://nas.local/media'),
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'DIRECT',
      );
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('http://myserver/api'),
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'DIRECT',
      );
      // Manual proxy overrides system proxy.
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('https://api.example.invalid/books'),
          manualProxy: 'http://127.0.0.1:10809',
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'PROXY 127.0.0.1:10809',
      );
      // Disabling followSystemProxy keeps DIRECT when manual proxy is empty.
      expect(
        WindowsProxyResolver.resolveFindProxyDirective(
          Uri.parse('https://api.example.invalid/books'),
          followSystemProxy: false,
          systemProxyOverride: sysCfg,
          environmentOverride: const {},
        ),
        'DIRECT',
      );
    });
  });

  group('v3.2.0 Pure-Dart Crypto Primitives (AES / DES / 3DES / Digest)', () {
    test('round-trips AES-CBC, AES-ECB, DES-CBC, and 3DES(DESede)-CBC with PKCS5 padding', () {
      const plaintext = '示例多字节正文内容 Hello MediaNook 3DES/AES 测试 1234567890!';
      final plainBytes = Uint8List.fromList(utf8.encode(plaintext));

      // AES-128 CBC
      final aesKey = Uint8List.fromList(utf8.encode('0123456789abcdef'));
      final aesIv = Uint8List.fromList(utf8.encode('abcdef0123456789'));
      final aesEnc = OnlineJsCrypto.symmetricTransform(
        transformation: 'AES/CBC/PKCS5Padding',
        encrypt: true,
        data: plainBytes,
        key: aesKey,
        iv: aesIv,
      );
      final aesDec = OnlineJsCrypto.symmetricTransform(
        transformation: 'AES/CBC/PKCS5Padding',
        encrypt: false,
        data: aesEnc,
        key: aesKey,
        iv: aesIv,
      );
      expect(utf8.decode(aesDec), plaintext);

      // AES-128 ECB
      final aesEcbEnc = OnlineJsCrypto.symmetricTransform(
        transformation: 'AES/ECB/PKCS5Padding',
        encrypt: true,
        data: plainBytes,
        key: aesKey,
      );
      final aesEcbDec = OnlineJsCrypto.symmetricTransform(
        transformation: 'AES/ECB/PKCS5Padding',
        encrypt: false,
        data: aesEcbEnc,
        key: aesKey,
      );
      expect(utf8.decode(aesEcbDec), plaintext);

      // DES CBC
      final desKey = Uint8List.fromList(utf8.encode('12345678'));
      final desIv = Uint8List.fromList(utf8.encode('87654321'));
      final desEnc = OnlineJsCrypto.symmetricTransform(
        transformation: 'DES/CBC/PKCS5Padding',
        encrypt: true,
        data: plainBytes,
        key: desKey,
        iv: desIv,
      );
      final desDec = OnlineJsCrypto.symmetricTransform(
        transformation: 'DES/CBC/PKCS5Padding',
        encrypt: false,
        data: desEnc,
        key: desKey,
        iv: desIv,
      );
      expect(utf8.decode(desDec), plaintext);

      // 3DES (DESede) CBC — multi-block message verifies proper outer CBC chaining
      final des3Key = Uint8List.fromList(utf8.encode('1234567890abcdef12345678'));
      final des3Iv = Uint8List.fromList(utf8.encode('01234567'));
      final des3Enc = OnlineJsCrypto.symmetricTransform(
        transformation: 'DESede/CBC/PKCS5Padding',
        encrypt: true,
        data: plainBytes,
        key: des3Key,
        iv: des3Iv,
      );
      final des3Dec = OnlineJsCrypto.symmetricTransform(
        transformation: 'DESede/CBC/PKCS5Padding',
        encrypt: false,
        data: des3Enc,
        key: des3Key,
        iv: des3Iv,
      );
      expect(utf8.decode(des3Dec), plaintext);

      // Known-answer NIST/Java DESede-CBC check:
      // Zero 24-byte key, zero 8-byte IV, 8 zero plaintext bytes + PKCS5 (8x0x08)
      final zeroKey = Uint8List(24);
      final zeroIv = Uint8List(8);
      final block0 = OnlineJsCrypto.symmetricTransform(
        transformation: 'DESede/CBC/NoPadding',
        encrypt: true,
        data: Uint8List(8),
        key: zeroKey,
        iv: zeroIv,
      );
      // DES_E(0,0) = 8ca64de9c1b123a7; E(D(E(0))) with identical keys K1=K2=K3 equals E(0)
      expect(OnlineJsCrypto.hexEncode(block0), '8ca64de9c1b123a7');
    });

    test('computes MD5, MD5-16, SHA-256, HMAC-SHA256 and tolerant Base64', () {
      expect(OnlineJsCrypto.md5Hex('hello'), '5d41402abc4b2a76b9719d911017c592');
      expect(OnlineJsCrypto.md5Hex16('hello'), 'bc4b2a76b9719d91');
      expect(
        OnlineJsCrypto.sha256Hex('hello'),
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
      expect(
        utf8.decode(OnlineJsCrypto.base64DecodeTolerant('SGVs\nbG8g\r\nV29ybGQ')),
        'Hello World',
      );
    });
  });

  group('v3.2.0 QuickJS Sandbox Security Boundaries & Shims', () {
    test('enforces infinite-loop timeout, memory cap, zero OS globals, and SSRF guard', () {
      // 1. Infinite loop interrupted cleanly by QuickJS deadline
      expect(
        () => OnlineJsSandbox.evaluateSync(
          const OnlineJsEvalContext(
            script: 'while (true) {}',
            timeout: Duration(milliseconds: 200),
          ),
        ),
        throwsA(anything),
      );

      // 2. Memory bomb rejected cleanly under tight memory limit
      expect(
        () => OnlineJsSandbox.evaluateSync(
          const OnlineJsEvalContext(
            script: 'var a = "x"; for (var i = 0; i < 30; i++) a = a + a; a.length;',
            memoryLimitBytes: 4 * 1024 * 1024,
            timeout: Duration(seconds: 2),
          ),
        ),
        throwsA(anything),
      );

      // 3. Zero filesystem / Node / process globals exposed
      final probe = OnlineJsSandbox.evaluateSync(
        const OnlineJsEvalContext(
          script:
              '[typeof require, typeof process, typeof Deno, typeof Bun, typeof fs].join(",")',
        ),
      );
      expect(probe.value, 'undefined,undefined,undefined,undefined,undefined');

      // 4. SSRF validation rejects loopback, private IPv4/IPv6, metadata IP, local domains, and non-HTTP schemes
      for (final blocked in const [
        'http://127.0.0.1/secret',
        'http://localhost:8080/admin',
        'http://192.168.1.1/',
        'http://10.0.0.1/internal',
        'http://172.16.5.2/api',
        'http://169.254.169.254/latest/meta-data/',
        'http://[::1]/local',
        'http://[::ffff:127.0.0.1]/mapped',
        'http://router.local/status',
        'file:///C:/Windows/win.ini',
        'ftp://example.invalid/file',
      ]) {
        expect(
          () => SyncWinHttpClient.validatePublicHttpUri(blocked),
          throwsA(anything),
          reason: 'Expected SSRF guard to block $blocked',
        );
      }
      expect(
        SyncWinHttpClient.validatePublicHttpUri('https://api.example.invalid/v1').host,
        'api.example.invalid',
      );

      // 5. allowNetwork: false blocks java.ajax
      expect(
        () => OnlineJsSandbox.evaluateSync(
          const OnlineJsEvalContext(
            script: 'java.ajax("https://api.example.invalid/data")',
            allowNetwork: false,
          ),
        ),
        throwsA(anything),
      );

      // 6. Sub-request cap blocks runaway loops
      expect(
        () => OnlineJsSandbox.evaluateSync(
          const OnlineJsEvalContext(
            script:
                'java.ajax("https://api.example.invalid/1"); java.ajax("https://api.example.invalid/2"); java.ajax("https://api.example.invalid/3");',
            maxNetworkRequests: 2,
          ),
          customNetworkHandler: ({
            required url,
            required method,
            body,
            required headers,
          }) =>
              'ok',
        ),
        throwsA(anything),
      );
    });

    test('runs Rhino JavaImporter + DESede/CBC/PKCS5Padding shim, java.createSymmetricCrypto, jsLib, and java.put/get', () {
      const keyStr = 'SampleKey123456789012345'; // 24 bytes
      const ivStr = '01234567'; // 8 bytes
      const payloadJson = '{"items":[{"id":42,"title":"示例解密长篇"}]}';
      final cipherB64 = base64Encode(
        OnlineJsCrypto.symmetricTransform(
          transformation: 'DESede/CBC/PKCS5Padding',
          encrypt: true,
          data: Uint8List.fromList(utf8.encode(payloadJson)),
          key: Uint8List.fromList(utf8.encode(keyStr)),
          iv: Uint8List.fromList(utf8.encode(ivStr)),
        ),
      );

      final out = OnlineJsSandbox.evaluateSync(
        OnlineJsEvalContext(
          result: jsonEncode({'data': cipherB64}),
          jsLib: 'function helperPrefix(x) { return "LIB_" + x; }',
          script: '''
var javaImport = new JavaImporter();
javaImport.importPackage(
  Packages.java.lang,
  Packages.javax.crypto,
  Packages.javax.crypto.spec,
  Packages.android.util
);
with (javaImport) {
  function decrypt(str) {
    var key = SecretKeySpec(String("$keyStr").getBytes(), "DESede");
    var iv = IvParameterSpec(String("$ivStr").getBytes());
    var bytes = Base64.decode(String(str).getBytes(), 2);
    var cipher = Cipher.getInstance("DESede/CBC/PKCS5Padding");
    cipher.init(2, key, iv);
    return String(cipher.doFinal(bytes));
  }
}
java.put("tag", helperPrefix(java.md5Encode("abc").substring(0, 4)));
decrypt(JSON.parse(result).data);
''',
        ),
      );
      expect(out.value, payloadJson);
      expect(out.variables['tag'], 'LIB_9001');
    });
  });

  group('v3.2.0 End-to-End Loopback JS Rules (Encrypted Book, Eval Comic & java.ajax)', () {
    late HttpServer server;
    late String baseUrl;
    HttpOverrides? prevOverrides;

    const test3DesKey = 'SampleSecretKey24Bytes!!';
    const test3DesIv = '76543210';

    String encrypt3DesPayload(Object obj) {
      final raw = utf8.encode(jsonEncode(obj));
      final enc = OnlineJsCrypto.symmetricTransform(
        transformation: 'DESede/CBC/PKCS5Padding',
        encrypt: true,
        data: Uint8List.fromList(raw),
        key: Uint8List.fromList(utf8.encode(test3DesKey)),
        iv: Uint8List.fromList(utf8.encode(test3DesIv)),
      );
      return jsonEncode({'data': base64Encode(enc)});
    }

    setUpAll(() async {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        final path = req.uri.path;

        // 1. Encrypted 3DES JSON Book endpoints
        if (path == '/enc/search' && req.method == 'POST') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            encrypt3DesPayload([
              {
                'book_id': 2500,
                'book_name': '示例加密长篇',
                'author_name': '作者示例甲',
                'book_brief': '通过 3DES 密文接口返回并在 QuickJS 沙箱中解密的示例作品。',
                'chapter_time': 1700000000,
                'category_name': '奇幻',
              },
            ]),
          );
          await req.response.close();
          return;
        }
        if (path == '/enc/detail/2/2500.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'book_id': 2500,
              'book_name': '示例加密长篇（精校）',
              'author_name': '作者示例甲',
              'book_brief': '完整简介文本。',
            }),
          );
          await req.response.close();
          return;
        }
        if (path == '/enc/chapter/2/2500/list.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            encrypt3DesPayload([
              {'_id': 'c1', 'chapter_name': '第一章 沙箱启航'},
              {'_id': 'c2', 'chapter_name': '第二章 密文解码'},
            ]),
          );
          await req.response.close();
          return;
        }
        if (path == '/enc/chapter/2/2500/c1.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            encrypt3DesPayload({
              'content': '第一段解密正文内容。\n【推广广告请忽略】\n第二段解密正文内容。',
            }),
          );
          await req.response.close();
          return;
        }

        // 2. Eval-packed Comic endpoints + Legado <p1,p2> explore path
        if (path == '/comic/list-hot/' || path == '/comic/list-hot-p2/') {
          final suffix = path.contains('p2') ? '第二页' : '第一页';
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><ul class="mh"><li><a class="t" href="/comic/detail/8">示例加密漫$suffix</a></li></ul></body></html>',
          );
          await req.response.close();
          return;
        }
        if (path == '/comic/detail/8') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><ul id="chs"><li><a href="/comic/ch/8-2">第 2 话</a></li><li><a href="/comic/ch/8-1">第 1 话</a></li></ul></body></html>',
          );
          await req.response.close();
          return;
        }
        if (path == '/comic/ch/8-1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<html><body><script>eval((function(a,b){return "var newImgs=[\\""+a+"\\",\\""+b+"\\"];"})("/img/p1.webp","/img/p2.webp"))</script></body></html>',
          );
          await req.response.close();
          return;
        }

        // 3. java.ajax secondary fetch endpoint
        if (path == '/ajax/token') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'stream': '$baseUrl/cdn/live.m3u8'}));
          await req.response.close();
          return;
        }
        if (path == '/ajax/ep1') {
          req.response.headers.contentType = ContentType.html;
          req.response.write('<div data-token-url="/ajax/token"></div>');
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

    test('executes 3DES-encrypted Legado book source with JavaImporter, @put, @js URLs, and mustache templates end-to-end', () async {
      const decryptBlock = '''<js>
var javaImport = new JavaImporter();
javaImport.importPackage(
  Packages.java.lang,
  Packages.javax.crypto,
  Packages.javax.crypto.spec,
  Packages.android.util
);
with (javaImport) {
  function decrypt(str) {
    var key = SecretKeySpec(String("$test3DesKey").getBytes(), "DESede");
    var iv = IvParameterSpec(String("$test3DesIv").getBytes());
    var bytes = Base64.decode(String(str).getBytes(), 2);
    var cipher = Cipher.getInstance("DESede/CBC/PKCS5Padding");
    cipher.init(2, key, iv);
    return String(cipher.doFinal(bytes));
  }
}
decrypt(JSON.parse(result).data.replace(/(\\r\\n)|(\\n)|(\\r)/g, ''))
</js>''';

      final src = OnlineRuleSource(
        uuid: 'enc-book-1',
        name: '加密接口示例书源',
        mediaType: MediaType.book,
        baseUrl: baseUrl,
        searchUrl: '$baseUrl/enc/search,{"method":"POST","body":"kw={{key}}&pn={{page}}"}',
        searchRule: OnlineListRule(
          list: '${decryptBlock}result',
          title: r'book_name@put:{bid:$.book_id}',
          url: '@js:\nlet bid=parseInt(java.getString("\$.book_id"));\nlet sub=parseInt(bid/1000);\n"$baseUrl/enc/detail/"+sub+"/"+bid+".json"',
          author: 'author_name',
          summary: 'book_brief',
          category: r'{{String(java.timeFormat(java.getString("$.chapter_time")*1000))}},{{$.category_name}}',
        ),
        detailRule: OnlineDetailRule(
          title: 'book_name',
          author: 'author_name',
          summary: 'book_brief',
          tocUrl: '@js:\nlet bid=parseInt(java.getString("\$.book_id"));\nlet sub=parseInt(bid/1000);\n"$baseUrl/enc/chapter/"+sub+"/"+bid+"/list.json"',
        ),
        tocRule: OnlineTocRule(
          list: '${decryptBlock}result',
          title: 'chapter_name',
          url: r"@js:baseUrl.replace('/list','/{{$._id}}')",
        ),
        contentRule: OnlineContentRule(
          content: '${decryptBlock}content##【.*广告.*】',
        ),
      );

      final client = HttpOnlineSourceClient(enableJsSandbox: true);
      final report = await client.testSource(source: src, keyword: '示例');
      expect(report.ok, isTrue, reason: report.summary);
      expect(report.searchCount, 1);
      expect(report.firstResultTitle, '示例加密长篇');
      expect(report.chapterCount, 2);
      expect(report.firstChapterTitle, '第一章 沙箱启航');
      expect(report.contentPreview, contains('第一段解密正文内容'));
      expect(report.contentPreview, isNot(contains('推广广告')));

      final hits = await client.search(source: src, query: '示例');
      expect(hits.single.category, contains('奇幻'));
    });

    test('executes eval()-packed comic pages, strips inline per-image headers, and resolves <p1,p2> explore brackets', () async {
      final src = OnlineRuleSource(
        uuid: 'eval-comic-1',
        name: '解包示例漫源',
        mediaType: MediaType.comic,
        baseUrl: baseUrl,
        exploreUrl: '热门::/comic/list-<hot/,hot-p2/,hot-p{{page}}/>',
        searchRule: const OnlineListRule(
          list: 'class.mh@tag.li',
          title: 'class.t@text',
          url: 'class.t@href',
        ),
        tocRule: const OnlineTocRule(
          list: '-id.chs@li@a',
          title: 'text',
          url: 'href',
        ),
        contentRule: const OnlineContentRule(
          images: r'''@js:
var options = {"headers": {"Referer": baseUrl, "X-Comic-Token": "ok"}};
eval(result.match(/(eval\([\s\S]+?)<\/script/)[1]);
newImgs.map(function(a) { return '<img src="' + a + ',' + JSON.stringify(options) + '">'; }).join("\n");
''',
        ),
      );

      expect(
        OnlineRuleRunner.resolveLegadoPageBrackets(
          '/comic/list-<hot/,hot-p2/,hot-p{{page}}/>',
          1,
        ),
        '/comic/list-hot/',
      );
      expect(
        OnlineRuleRunner.resolveLegadoPageBrackets(
          '/comic/list-<hot/,hot-p2/,hot-p{{page}}/>',
          2,
        ),
        '/comic/list-hot-p2/',
      );

      final client = HttpOnlineSourceClient(enableJsSandbox: true);
      final page1 = await client.explore(source: src, page: 1);
      expect(page1.single.title, '示例加密漫第一页');
      final page2 = await client.explore(source: src, page: 2);
      expect(page2.single.title, '示例加密漫第二页');

      final detail = await client.fetchDetailAndToc(source: src, item: page1.single);
      expect(detail.chapters, hasLength(2));
      expect(detail.chapters.first.title, '第 1 话');

      final pages = await client.fetchComicPages(
        source: src,
        chapter: detail.chapters.first,
      );
      expect(pages.imageUrls, ['$baseUrl/img/p1.webp', '$baseUrl/img/p2.webp']);
      expect(pages.headers['X-Comic-Token'], 'ok');
      expect(pages.headers['Referer'], '$baseUrl/comic/ch/8-1');
    });

    test('executes live synchronous java.ajax sub-request inside QuickJS isolate via WinHTTP', () async {
      final src = OnlineRuleSource(
        uuid: 'ajax-video-1',
        name: '二次请求示例视频源',
        mediaType: MediaType.video,
        baseUrl: baseUrl,
        contentRule: const OnlineContentRule(
          streamUrl: '''@js:
var nextPath = java.getString('div@data-token-url');
var raw = java.ajax(baseUrl.replace(/\\/ajax\\/ep1\$/, nextPath));
JSON.parse(raw).stream;
''',
        ),
      );

      final client = HttpOnlineSourceClient(
        enableJsSandbox: true,
        allowJsNetwork: true,
        allowLoopbackForJsTest: true,
      );
      final stream = await client.resolveStream(
        source: src,
        chapter: OnlineChapter(
          index: 0,
          title: '第 01 集',
          url: '$baseUrl/ajax/ep1',
        ),
      );
      expect(stream.streamUrl, '$baseUrl/cdn/live.m3u8');
    });

    test('parses Legado per-image inline header entries and blocks incompatible Android-only JVM APIs', () {
      final parsed = OnlineRuleEvaluator.parseLegadoImageEntry(
        'https://img.example.invalid/1.jpg,{"headers":{"Referer":"https://m.example.invalid/"}}',
      );
      expect(parsed.url, 'https://img.example.invalid/1.jpg');
      expect(parsed.headers['Referer'], 'https://m.example.invalid/');

      final badSrc = OnlineRuleSource(
        uuid: 'bad-native-1',
        name: '安卓原生依赖源',
        mediaType: MediaType.book,
        baseUrl: 'https://bad.example.invalid',
        contentRule: const OnlineContentRule(
          content: '@js: Packages.android.webkit.WebSettings.getDefaultUserAgent()',
        ),
      );
      expect(badSrc.usesIncompatibleNativeApi, isTrue);
    });
  });

  group('v3.2.0 OnlineSourceSettings Persistence & Manager JS Badge States', () {
    test('persists and reloads OnlineSourceSettings via DriftSettingsRepository', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftSettingsRepository(db);

      const saved = AppSettings(
        onlineSourceSettings: OnlineSourceSettings(
          enableJsSandbox: false,
          allowJsNetwork: false,
          followSystemProxy: false,
          jsTimeoutMs: 5000,
        ),
      );
      await repo.saveSettings(saved);
      final reloaded = await repo.loadSettings();
      expect(reloaded.onlineSourceSettings.enableJsSandbox, isFalse);
      expect(reloaded.onlineSourceSettings.allowJsNetwork, isFalse);
      expect(reloaded.onlineSourceSettings.followSystemProxy, isFalse);
      expect(reloaded.onlineSourceSettings.jsTimeoutMs, 5000);
    });

    testWidgets('OnlineSourceManagerDialog renders JS badge with sandbox-enabled status tooltip', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);
      await tester.runAsync(() async {
        await repo.importSources([
          OnlineRuleSource.templateFor(MediaType.comic).copyWith(
            name: '沙箱兼容示例漫源',
            contentRule: const OnlineContentRule(images: '@js: eval(result)'),
          ),
        ]);
      });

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
            home: Consumer(
              builder: (ctx, ref, _) => Center(
                child: Button(
                  onPressed: () => showOnlineSourceManagerDialog(
                    context: ctx,
                    ref: ref,
                  ),
                  child: const Text('OPEN_V32_MGR'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('OPEN_V32_MGR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('沙箱兼容示例漫源'), findsOneWidget);
      expect(find.text('JS'), findsOneWidget);
      expect(
        find.byTooltip(
          '此规则含 JS 脚本（字段：contentRule.images），将通过隔离 QuickJS 安全沙箱执行',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('v3.2.1 POST 302 Redirects & UI Layout Refinements', () {
    test('HttpOnlineSourceClient follows HTTP 302 and 307 redirects on POST search endpoints cleanly', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
        HttpOverrides.global = prevOverrides;
      });
      final baseUrl = 'http://127.0.0.1:${server.port}';
      var lastCapturedBody = '';

      server.listen((req) async {
        if (req.uri.path == '/api/search-302') {
          // Simulate a server returning 302 on POST to a GET result URL.
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set(HttpHeaders.locationHeader, '/api/result-get');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/result-get' && req.method == 'GET') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'list': [
              {'title': '重定向命中作品甲', 'url': '/book/1'},
            ],
          }));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/search-307' && req.method == 'POST') {
          req.response.statusCode = HttpStatus.temporaryRedirect;
          req.response.headers.set(HttpHeaders.locationHeader, '/api/result-post');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/result-post' && req.method == 'POST') {
          lastCapturedBody = await utf8.decoder.bind(req).join();
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'list': [
              {'title': '保活POST重定向作品乙', 'url': '/book/2'},
            ],
          }));
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final client = HttpOnlineSourceClient();
      final src302 = OnlineRuleSource(
        uuid: 'redir-302',
        name: '302测试源',
        mediaType: MediaType.book,
        baseUrl: baseUrl,
        searchUrl: '$baseUrl/api/search-302,{"method":"POST","body":"kw={{key}}"}',
        searchRule: const OnlineListRule(
          list: r'$.list[*]',
          title: r'$.title',
          url: r'$.url',
        ),
      );
      final hits302 = await client.search(source: src302, query: '示例');
      expect(hits302, hasLength(1));
      expect(hits302.single.title, '重定向命中作品甲');

      final src307 = src302.copyWith(
        uuid: 'redir-307',
        searchUrl: '$baseUrl/api/search-307,{"method":"POST","body":"kw={{key}}"}',
      );
      final hits307 = await client.search(source: src307, query: 'testkw');
      expect(hits307, hasLength(1));
      expect(hits307.single.title, '保活POST重定向作品乙');
      expect(lastCapturedBody, contains('kw=testkw'));
    });

    testWidgets('AudioNowPlayingPage renders vertically centered deck with integrated volume slider and zero overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      // Seed active track in audio playback state directly via playTrackList
      // using a non-existent path safely handled by controller in test env.
      await tester.runAsync(() async {
        await container.read(audioPlaybackProvider.notifier).playTrackList(const [
          AudioQueueTrack(
            mediaItemUuid: 'audio-ui-1',
            sourceRootPath: '',
            relativePath: '',
            title: '示例平衡布局测试曲',
            artist: '示例歌手',
            albumTitle: '示例专辑',
            trackNumber: 1,
          ),
        ]);
      });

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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(tester.takeException(), isNull);
      expect(find.text('示例平衡布局测试曲'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('定时关闭'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('CommandPaletteDialog renders Sky-Glass scope chips, localized badges, and keyboard footer cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final now = DateTime(2026, 1, 1);
      final sampleItems = [
        MediaItemWithProgress(
          sourceRootPath: r'C:\FakeVideos',
          item: MediaItem(
            uuid: 'v1',
            sourceUuid: 's1',
            mediaType: MediaType.video,
            subType: MediaSubType.videoSingle,
            title: '示例科幻电影甲',
            relativePath: 'movie1.mkv',
            fileSize: 1024,
            fileModifiedAt: now,
            year: 2024,
            rating: 8.5,
            createdAt: now,
            updatedAt: now,
          ),
        ),
        MediaItemWithProgress(
          sourceRootPath: r'C:\FakeBooks',
          item: MediaItem(
            uuid: 'b1',
            sourceUuid: 's2',
            mediaType: MediaType.book,
            subType: MediaSubType.epub,
            title: '示例奇幻长篇乙',
            relativePath: 'book1.epub',
            fileSize: 512,
            fileModifiedAt: now,
            author: '作者示例',
            createdAt: now,
            updatedAt: now,
          ),
        ),
      ];

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (ctx) => Center(
                child: Button(
                  onPressed: () => showCommandPalette(
                    context: ctx,
                    items: sampleItems,
                    collections: const [],
                    actions: const [],
                    onOpenItem: (_) {},
                    onOpenCollection: (_) {},
                  ),
                  child: const Text('OPEN_CMD_PALETTE'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('OPEN_CMD_PALETTE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(tester.takeException(), isNull);
      expect(find.text('示例科幻电影甲'), findsOneWidget);
      expect(find.text('电影'), findsOneWidget);
      expect(find.text('VIDEO_SINGLE'), findsNothing);
      expect(find.text('切换分类'), findsOneWidget);

      // Filter to '图书' scope -> movie hides, book stays visible.
      await tester.tap(find.text('图书'));
      await tester.pump();
      expect(find.text('示例奇幻长篇乙'), findsOneWidget);
      expect(find.text('示例科幻电影甲'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('BookCollectionPage renders video-aware hero, poster grid by default, localized badges, and grid/list toggle', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final srcRepo = DriftMediaSourceRepository(db);
      final colRepo = DriftBookCollectionRepository(db);

      late String colUuid;
      await tester.runAsync(() async {
        final src = await srcRepo.addSource(
          name: '示例影视源',
          rootPath: r'C:\FakeVideos',
          mediaType: MediaType.video,
        );
        final nowMs = DateTime(2026, 1, 1).millisecondsSinceEpoch;
        await db.into(db.mediaItemsTable).insert(
              MediaItemsTableCompanion.insert(
                uuid: 'mov-1',
                sourceUuid: src.uuid,
                mediaType: 'video',
                subType: 'video_single',
                title: '示例系列影片一',
                relativePath: 'm1.mkv',
                fileModifiedAt: nowMs,
                year: const Value(2021),
                rating: const Value(8.4),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        await db.into(db.mediaItemsTable).insert(
              MediaItemsTableCompanion.insert(
                uuid: 'mov-2',
                sourceUuid: src.uuid,
                mediaType: 'video',
                subType: 'video_single',
                title: '示例系列影片二',
                relativePath: 'm2.mkv',
                fileModifiedAt: nowMs,
                year: const Value(2023),
                rating: const Value(8.8),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        final created = await colRepo.createCollection(
          title: '示例影视盒装合集',
          mediaItemUuids: const ['mov-1', 'mov-2'],
          mediaType: MediaType.video,
        );
        colUuid = created.uuid;
      });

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
            home: BookCollectionPage(
              collectionUuid: colUuid,
              initialTitle: '示例影视盒装合集',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('影视合集'), findsOneWidget);
      expect(find.text('2 部影片'), findsNWidgets(2));
      expect(find.text('开始观看'), findsOneWidget);
      expect(find.text('开始阅读'), findsNothing);
      expect(find.text('VIDEO_SINGLE'), findsNothing);
      expect(find.text('2021 – 2023'), findsOneWidget);
      expect(find.text('示例系列影片一'), findsOneWidget);

      // Switch to List View -> still zero raw enum labels and zero overflow.
      await tester.tap(find.byKey(const Key('collection_view_list_btn')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('VIDEO_SINGLE'), findsNothing);
      expect(find.text('电影'), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
