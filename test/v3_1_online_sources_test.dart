import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/online_source_client.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/online_rule_secrets.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';

void main() {
  group('Online rule secret sanitization & encryption', () {
    test('strips standard headers, mediaHeaders, and inline searchUrl headers', () {
      const cookie = 'session_id=SECRET_INLINE_COOKIE_4410';
      const token = 'Bearer SECRET_SHARE_TOKEN_5520';
      final source = OnlineRuleSource(
        uuid: 'src-1',
        name: '示例分享源',
        mediaType: MediaType.book,
        baseUrl: 'https://books.example.invalid',
        headers: {
          'Authorization': token,
          'Accept-Language': 'zh-CN',
        },
        searchUrl:
            '/search?q={{key}},{"method":"GET","headers":{"Cookie":"$cookie","X-View":"card"}}',
        exploreUrl:
            '热门::/hot,{"headers":{"Cookie":"$cookie"}}\n新作::/new',
        contentRule: const OnlineContentRule(
          content: '#c@html',
          mediaHeaders: {
            'Cookie': cookie,
            'Referer': 'https://books.example.invalid',
          },
        ),
      );

      final share = source.toShareableRuleJson();
      final headers = Map<String, dynamic>.from(share['headers'] as Map);
      expect(headers['Accept-Language'], 'zh-CN');
      expect(headers.containsKey('Authorization'), isFalse);
      expect(jsonEncode(share).contains(token), isFalse);
      expect(jsonEncode(share).contains(cookie), isFalse);

      final media = Map<String, dynamic>.from(
        (share['contentRule'] as Map)['mediaHeaders'] as Map,
      );
      expect(media['Referer'], 'https://books.example.invalid');
      expect(media.containsKey('Cookie'), isFalse);

      expect(share['searchUrl'] as String, contains('X-View'));
      expect(share['searchUrl'] as String, isNot(contains('Cookie')));
      expect(share['exploreUrl'] as String, contains('/hot'));
      expect(share['exploreUrl'] as String, isNot(contains('Cookie')));
    });

    test('protect/unprotect and fail-closed decrypt do not expose ciphertext as a credential', () {
      const plain = 'Cookie=SECRET_DPAPI_VALUE_7781';
      final protected = SecretCipher.protect(plain);
      if (Platform.isWindows) {
        expect(SecretCipher.isProtected(protected), isTrue);
        expect(protected.contains(plain), isFalse);
        expect(SecretCipher.unprotect(protected), plain);
      } else {
        expect(protected, plain);
      }
      expect(SecretCipher.unprotect('dpapi:@@@not-valid-base64@@@'), isEmpty);
      expect(SecretCipher.unprotect('dpapi:'), isEmpty);
    });

    test('upsert encrypts sensitive headers and maps them back to plaintext', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftOnlineSourceRepository(db);
      const cookie = 'session_id=SECRET_STORE_COOKIE_6633';
      const auth = 'Bearer SECRET_STORE_AUTH_7744';

      final saved = await repo.upsertSource(
        OnlineRuleSource(
          uuid: '',
          name: '示例加密源',
          mediaType: MediaType.book,
          baseUrl: 'https://books.example.invalid',
          headers: {'Authorization': auth, 'User-Agent': 'MediaNook-Test'},
          searchUrl:
              '/s?q={{key}},{"headers":{"Cookie":"$cookie","X-Mode":"list"}}',
          contentRule: const OnlineContentRule(
            content: '#c',
            mediaHeaders: {'Cookie': cookie},
          ),
        ),
      );

      expect(saved.headers['Authorization'], auth);
      final loaded = await repo.getByUuid(saved.uuid);
      expect(loaded, isNotNull);
      expect(loaded!.headers['Authorization'], auth);
      expect(loaded.headers['User-Agent'], 'MediaNook-Test');
      expect(loaded.searchUrl, contains(cookie));
      expect(loaded.contentRule.mediaHeaders['Cookie'], cookie);

      final raw = await db.customSelect(
        'SELECT rule_json FROM online_sources WHERE uuid = ?',
        variables: [Variable(saved.uuid)],
      ).getSingle();
      final rawJson = raw.read<String>('rule_json');
      expect(rawJson.contains(auth), isFalse);
      expect(rawJson.contains(cookie), isFalse);
      if (Platform.isWindows) {
        expect(rawJson.contains(SecretCipher.dpapiPrefix), isTrue);
      }

      final runtime = OnlineRuleSecrets.unprotectRuleMap(
        Map<String, dynamic>.from(jsonDecode(rawJson) as Map),
      );
      expect((runtime['headers'] as Map)['Authorization'], auth);
    });

    test('exportBackupZip strips inline searchUrl headers and leaves zero residual bytes', () async {
      final tmpDir = await Directory.systemTemp.createTemp('medianook_v31_bkp_');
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

      const secretCookie = 'session_id=SECRET_BACKUP_INLINE_COOKIE_3366';
      await repo.upsertSource(
        OnlineRuleSource(
          uuid: '',
          name: '示例备份源',
          mediaType: MediaType.book,
          baseUrl: 'https://books.example.invalid',
          headers: const {'Accept-Language': 'zh-CN'},
          searchUrl:
              '/search?q={{key}},{"headers":{"Cookie":"$secretCookie","X-View":"card"}}',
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
      final exported = dbEntry.content as List<int>;
      final rawLatin1 = latin1.decode(exported);
      expect(rawLatin1.contains(secretCookie), isFalse);
      expect(rawLatin1.contains(SecretCipher.dpapiPrefix), isFalse);

      final verifyFile = File(p.join(tmpDir.path, 'verify.sqlite'));
      await verifyFile.writeAsBytes(exported, flush: true);
      final rawDb = sq.sqlite3.open(verifyFile.path);
      try {
        final rows = rawDb.select('SELECT rule_json FROM online_sources');
        expect(rows, hasLength(1));
        final parsed =
            jsonDecode(rows.first['rule_json'] as String) as Map<String, dynamic>;
        expect((parsed['headers'] as Map)['Accept-Language'], 'zh-CN');
        expect(parsed['searchUrl'] as String, contains('X-View'));
        expect(parsed['searchUrl'] as String, isNot(contains('Cookie')));
        expect(parsed['searchUrl'] as String, isNot(contains(secretCookie)));
      } finally {
        rawDb.close();
      }
    });
  });

  group('Explore entries & pagination parameters', () {
    test('parses multi-line category::URL and JSON array exploreUrl entries', () {
      const multi = '热门推荐::/hot?page={{page}}\n完结榜单::/done?page={{page}}\n';
      final fromLines = OnlineExploreEntry.parseAll(multi);
      expect(fromLines, hasLength(2));
      expect(fromLines[0].title, '热门推荐');
      expect(fromLines[0].urlTemplate, '/hot?page={{page}}');
      expect(fromLines[1].title, '完结榜单');

      const jsonArr =
          '[{"title":"新作","url":"/new?page={{page}}"},{"name":"经典","url":"/classic"}]';
      final fromJson = OnlineExploreEntry.parseAll(jsonArr);
      expect(fromJson, hasLength(2));
      expect(fromJson[0].title, '新作');
      expect(fromJson[1].title, '经典');
      expect(fromJson[1].urlTemplate, '/classic');

      final source = OnlineRuleSource(
        uuid: 'e1',
        name: '示例发现源',
        mediaType: MediaType.book,
        baseUrl: 'https://books.example.invalid',
        exploreUrl: multi,
      );
      expect(source.exploreEntries, hasLength(2));
    });
  });

  group('HttpOnlineSourceClient next-page and explore pagination', () {
    late HttpServer server;
    late String baseUrl;
    HttpOverrides? prevOverrides;

    setUp(() async {
      prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final path = req.uri.path;
        final page = req.uri.queryParameters['page'] ?? '1';
        req.response.headers.contentType = ContentType.html;
        if (path == '/book/ch/1') {
          final p = req.uri.queryParameters['p'] ?? '1';
          if (p == '1') {
            req.response.write(
              '<html><body><div id="c">第一页段落。</div>'
              '<a class="next" href="/book/ch/1?p=2">下一页</a></body></html>',
            );
          } else if (p == '2') {
            req.response.write(
              '<html><body><div id="c">第二页段落。</div></body></html>',
            );
          } else {
            req.response.statusCode = HttpStatus.notFound;
          }
        } else if (path == '/book/loop/1') {
          final p = req.uri.queryParameters['p'] ?? '1';
          final next = p == '1' ? '2' : '1';
          req.response.write(
            '<html><body><div id="c">循环页$p。</div>'
            '<a class="next" href="/book/loop/1?p=$next">下一页</a></body></html>',
          );
        } else if (path == '/book/single/1') {
          req.response.write(
            '<html><body><div id="c">仅一页正文。</div>'
            '<a class="next" href="/book/single/1?p=2">下一页</a></body></html>',
          );
        } else if (path == '/toc') {
          if (page == '1') {
            req.response.write(
              '<html><body><ul id="toc">'
              '<li><a href="/book/ch/a">示例章甲</a></li>'
              '<li><a href="/book/ch/b">示例章乙</a></li>'
              '</ul><a class="next" href="/toc?page=2">下一页</a></body></html>',
            );
          } else {
            req.response.write(
              '<html><body><ul id="toc">'
              '<li><a href="/book/ch/c">示例章丙</a></li>'
              '<li><a href="/book/ch/d">示例章丁</a></li>'
              '</ul></body></html>',
            );
          }
        } else if (path == '/explore/hot') {
          req.response.write(
            '<html><body><div class="row"><a href="/d/$page">热门条目$page</a></div></body></html>',
          );
        } else if (path == '/explore/new') {
          req.response.write(
            '<html><body><div class="row"><a href="/d/n$page">新作条目$page</a></div></body></html>',
          );
        } else if (path.startsWith('/d/')) {
          req.response.write('<html><body><h1>详情</h1></body></html>');
        } else {
          req.response.statusCode = HttpStatus.notFound;
        }
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      HttpOverrides.global = prevOverrides;
    });

    OnlineRuleSource bookSource({String nextContentUrl = 'a.next@href'}) {
      return OnlineRuleSource(
        uuid: 'book-1',
        name: '示例分页书源',
        mediaType: MediaType.book,
        baseUrl: baseUrl,
        searchRule: const OnlineListRule(list: '.row', title: 'a@text', url: 'a@href'),
        tocRule: const OnlineTocRule(
          list: '#toc a',
          title: '@text',
          url: '@href',
          nextUrl: 'a.next@href',
        ),
        contentRule: OnlineContentRule(
          content: '#c@html',
          nextContentUrl: nextContentUrl,
        ),
        exploreUrl: '热门::/explore/hot?page={{page}}\n新作::/explore/new?page={{page}}',
        exploreRule: const OnlineListRule(list: '.row', title: 'a@text', url: 'a@href'),
      );
    }

    test('concatenates multi-page book chapter bodies until no next page', () async {
      final client = HttpOnlineSourceClient();
      final pages = await client.fetchBookChapter(
        source: bookSource(),
        chapter: OnlineChapter(
          index: 0,
          title: '示例章',
          url: '$baseUrl/book/ch/1',
        ),
      );
      final text = pages.paragraphs.join();
      expect(text, contains('第一页段落'));
      expect(text, contains('第二页段落'));
    });

    test('cycle protection stops when a next page URL repeats', () async {
      final client = HttpOnlineSourceClient();
      final pages = await client.fetchBookChapter(
        source: bookSource(),
        chapter: OnlineChapter(
          index: 0,
          title: '循环章',
          url: '$baseUrl/book/loop/1?p=1',
        ),
      );
      final text = pages.paragraphs.join();
      expect(text, contains('循环页1'));
      expect(text, contains('循环页2'));
      expect('循环页1'.allMatches(text).length, 1);
      expect('循环页2'.allMatches(text).length, 1);
    });

    test('keeps single-page behavior when nextContentUrl is empty', () async {
      final client = HttpOnlineSourceClient();
      final pages = await client.fetchBookChapter(
        source: bookSource(nextContentUrl: ''),
        chapter: OnlineChapter(
          index: 0,
          title: '单页章',
          url: '$baseUrl/book/single/1',
        ),
      );
      final text = pages.paragraphs.join();
      expect(text, contains('仅一页正文'));
      expect(text, isNot(contains('第二页')));
    });

    test('loads subsequent TOC pages via nextTocUrl', () async {
      final client = HttpOnlineSourceClient();
      final item = OnlineSearchResult(
        sourceUuid: 'book-1',
        sourceName: '示例分页书源',
        mediaType: MediaType.book,
        title: '示例长篇',
        detailUrl: '$baseUrl/toc?page=1',
      );
      final detail = await client.fetchDetailAndToc(
        source: bookSource(),
        item: item,
      );
      expect(detail.chapters.map((c) => c.title).toList(), [
        '示例章甲',
        '示例章乙',
        '示例章丙',
        '示例章丁',
      ]);
    });

    test('explore follows a selected category entry and page parameter', () async {
      final client = HttpOnlineSourceClient();
      final src = bookSource();
      final page2hot = await client.explore(source: src, page: 2);
      expect(page2hot, hasLength(1));
      expect(page2hot.first.title, '热门条目2');

      final newPage1 = await client.explore(
        source: src,
        page: 1,
        exploreUrl: src.exploreEntries[1].urlTemplate,
      );
      expect(newPage1, hasLength(1));
      expect(newPage1.first.title, '新作条目1');
    });
  });

  group('Schema v11 online reading progress', () {
    test('schema version is 11 and progress can be saved then restored', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, greaterThanOrEqualTo(11));

      final repo = DriftOnlineReadingProgressRepository(db);
      await repo.saveProgress(
        sourceUuid: 'src-progress-1',
        workKey: 'https://books.example.invalid/works/alpha',
        mediaType: MediaType.book,
        workTitle: '示例长篇',
        chapterKey: 'https://books.example.invalid/works/alpha/c3',
        chapterTitle: '第三章',
        chapterIndex: 2,
        pageIndex: 4,
        totalPages: 12,
        scrollFraction: 0.42,
        progressRatio: 0.35,
        positionMs: 0,
        durationMs: 0,
      );

      final loaded = await repo.getProgress(
        sourceUuid: 'src-progress-1',
        workKey: 'https://books.example.invalid/works/alpha',
      );
      expect(loaded, isNotNull);
      expect(loaded!.chapterKey, 'https://books.example.invalid/works/alpha/c3');
      expect(loaded.chapterIndex, 2);
      expect(loaded.pageIndex, 4);
      expect(loaded.scrollFraction, closeTo(0.42, 0.0001));
      expect(loaded.workTitle, '示例长篇');

      await repo.saveProgress(
        sourceUuid: 'src-progress-1',
        workKey: 'https://books.example.invalid/works/alpha',
        mediaType: MediaType.book,
        workTitle: '示例长篇',
        chapterKey: 'https://books.example.invalid/works/alpha/c4',
        chapterTitle: '第四章',
        chapterIndex: 3,
        pageIndex: 0,
        totalPages: 12,
        scrollFraction: 0.0,
        progressRatio: 0.4,
      );
      final updated = await repo.getProgress(
        sourceUuid: 'src-progress-1',
        workKey: 'https://books.example.invalid/works/alpha',
      );
      expect(updated!.chapterIndex, 3);
      expect(updated.chapterTitle, '第四章');
    });
  });
}
