import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:enough_convert/enough_convert.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/danmaku_client.dart';
import 'package:media_nook/data/datasources/remote/subtitle_client.dart';
import 'package:media_nook/data/parsers/danmaku_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reading_progress.dart';
import 'package:media_nook/presentation/windows/pages/video_player/danmaku_overlay.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';

void main() {
  group('1. DanmakuParser Multi-Format Parsing', () {
    test('parses standard & malformed Bilibili/DandanPlay XML and sorts by time', () {
      const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<i>
  <d p="18.5,5,25,16711680,1700000000,0,abc,1">顶部红字</d>
  <d p="3.2,1,25,16777215,1700000000,0,abc,2">开场滚动弹幕</d>
  <d p="9.0,4,25,65280,1700000000,0,abc,3">底部绿字</d>
</i>''';
      final parsed = DanmakuParser.parseAny(xml, sourceName: 'sample.xml');
      expect(parsed, hasLength(3));
      expect(parsed[0].timeSec, closeTo(3.2, 0.001));
      expect(parsed[0].mode, DanmakuMode.scroll);
      expect(parsed[0].colorArgb, 0xFFFFFFFF);
      expect(parsed[0].text, '开场滚动弹幕');

      expect(parsed[1].timeSec, closeTo(9.0, 0.001));
      expect(parsed[1].mode, DanmakuMode.bottom);
      expect(parsed[1].colorArgb, 0xFF00FF00);

      expect(parsed[2].timeSec, closeTo(18.5, 0.001));
      expect(parsed[2].mode, DanmakuMode.top);
      expect(parsed[2].colorArgb, 0xFFFF0000);

      // Malformed XML with unescaped '&' falls back cleanly to regex parser.
      const brokenXml =
          '<i><d p="5.0,1,25,16777215">A & B 测试</d><d p="2.0,5,25,255">Top</d></i>';
      final fallback = DanmakuParser.parseXml(brokenXml);
      expect(fallback, hasLength(2));
      expect(fallback[0].timeSec, closeTo(2.0, 0.001));
      expect(fallback[0].mode, DanmakuMode.top);
      expect(fallback[1].text, 'A & B 测试');
    });

    test('parses DandanPlay v2, DPlayer array, and generic JSON payloads', () {
      const dandanJson = '''
{
  "count": 2,
  "comments": [
    {"p": "12.50,1,16777215,u1", "m": "前方高能"},
    {"p": "4.00,5,16776960,u2", "m": "黄字顶部"}
  ]
}''';
      final dandan = DanmakuParser.parseAny(dandanJson);
      expect(dandan, hasLength(2));
      expect(dandan[0].timeSec, closeTo(4.0, 0.001));
      expect(dandan[0].mode, DanmakuMode.top);
      expect(dandan[0].colorArgb, 0xFFFFFF00);
      expect(dandan[1].text, '前方高能');

      const dplayerJson = '''
{
  "code": 0,
  "data": [
    [6.5, 0, 16711935, "user1", "DPlayer 滚动"],
    [2.5, 2, 65535, "user2", "DPlayer 底部"]
  ]
}''';
      final dplayer = DanmakuParser.parseAny(dplayerJson);
      expect(dplayer, hasLength(2));
      expect(dplayer[0].mode, DanmakuMode.bottom);
      expect(dplayer[0].text, 'DPlayer 底部');
      expect(dplayer[1].mode, DanmakuMode.scroll);
      expect(dplayer[1].colorArgb, 0xFFFF00FF);

      const genericJson = '''
[
  {"time": 10.25, "text": "Generic Item", "mode": "top", "color": "#3366FF"}
]''';
      final generic = DanmakuParser.parseAny(genericJson);
      expect(generic, hasLength(1));
      expect(generic.first.mode, DanmakuMode.top);
      expect(generic.first.colorArgb, 0xFF3366FF);
    });

    test('parses ASS Dialogue danmaku with BGR->RGB color and mode extraction', () {
      const ass = '''[Script Info]
Title: Sample Danmaku

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:10.50,0:00:15.50,R2L,,0,0,0,,{\\move(1920,40,-200,40)\\c&H00FF00&}绿色滚动
Dialogue: 0,0:00:05.00,0:00:09.00,Top,,0,0,0,,{\\an8\\c&HFF0000&}蓝色顶部
Dialogue: 0,0:00:07.25,0:00:11.25,Bottom,,0,0,0,,{\\an2}底部提示
''';
      final parsed = DanmakuParser.parseAny(ass);
      expect(parsed, hasLength(3));
      expect(parsed[0].timeSec, closeTo(5.0, 0.01));
      expect(parsed[0].mode, DanmakuMode.top);
      expect(parsed[0].colorArgb, 0xFF0000FF); // BGR FF0000 -> RGB 0000FF
      expect(parsed[0].text, '蓝色顶部');

      expect(parsed[1].timeSec, closeTo(7.25, 0.01));
      expect(parsed[1].mode, DanmakuMode.bottom);

      expect(parsed[2].timeSec, closeTo(10.5, 0.01));
      expect(parsed[2].mode, DanmakuMode.scroll);
      expect(parsed[2].colorArgb, 0xFF00FF00);
      expect(parsed[2].text, '绿色滚动');
    });
  });

  group('2. DanmakuTimelineEngine Scheduling & Filtering', () {
    test('avoids lane collisions, blocks keywords/modes, and seeks cleanly', () {
      final comments = [
        const DanmakuComment(timeSec: 1.0, text: '第一条滚动', mode: DanmakuMode.scroll),
        const DanmakuComment(timeSec: 1.1, text: '第二条滚动', mode: DanmakuMode.scroll),
        const DanmakuComment(timeSec: 1.2, text: '剧透内容禁止', mode: DanmakuMode.scroll),
        const DanmakuComment(timeSec: 1.3, text: '顶部弹幕', mode: DanmakuMode.top),
        const DanmakuComment(timeSec: 1.4, text: '底部弹幕', mode: DanmakuMode.bottom),
        const DanmakuComment(timeSec: 30.0, text: '后半段弹幕', mode: DanmakuMode.scroll),
      ];
      final engine = DanmakuTimelineEngine(comments: comments);
      const settings = VideoPlayerSettings(
        danmakuEnabled: true,
        danmakuHideTop: true,
        danmakuHideBottom: false,
        danmakuBlockKeywords: ['剧透'],
      );

      // Start from t=0 and advance smoothly to t=1.5 so [1.0..1.4] comments spawn.
      engine.advance(
        nowSec: 0.0,
        canvasWidth: 1280,
        canvasHeight: 720,
        settings: settings,
        measureWidth: (_) => 160,
      );
      engine.advance(
        nowSec: 1.5,
        canvasWidth: 1280,
        canvasHeight: 720,
        settings: settings,
        measureWidth: (_) => 160,
      );

      // Blocked keyword ('剧透') and top mode should be excluded.
      final activeTexts = engine.activeItems.map((e) => e.comment.text).toList();
      expect(activeTexts, containsAll(['第一条滚动', '第二条滚动', '底部弹幕']));
      expect(activeTexts, isNot(contains('剧透内容禁止')));
      expect(activeTexts, isNot(contains('顶部弹幕')));

      // Two simultaneous scroll items must occupy distinct lanes.
      final scrollLanes = engine.activeItems
          .where((e) => e.comment.mode == DanmakuMode.scroll)
          .map((e) => e.lane)
          .toSet();
      expect(scrollLanes.length, 2);

      // Seeking to 29.8 clears earlier items and advancing to 30.2 spawns only 30.0.
      engine.seekTo(29.8);
      expect(engine.activeItems, isEmpty);
      engine.advance(
        nowSec: 30.2,
        canvasWidth: 1280,
        canvasHeight: 720,
        settings: settings,
        measureWidth: (_) => 160,
      );
      expect(engine.activeItems.map((e) => e.comment.text), ['后半段弹幕']);
    });
  });

  group('3. HttpDanmakuClient Local & Custom Server Sources', () {
    late Directory tempDir;
    late HttpDanmakuClient client;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mn_v26_danmaku_');
      client = HttpDanmakuClient();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('auto-discovers local sidecar XML danmaku beside video file', () async {
      final videoPath = p.join(tempDir.path, 'SeriesAlpha_E01.mkv');
      final sidecarPath = p.join(tempDir.path, 'SeriesAlpha_E01.xml');
      await File(videoPath).writeAsBytes(utf8.encode('fake-video-bytes'));
      await File(sidecarPath).writeAsString(
        '<i><d p="2.5,1,25,16777215">本地自动弹幕</d></i>',
      );

      final found = await client.findAutoSidecarDanmaku(videoPath);
      expect(found, isNotNull);
      expect(found!.fileName, 'SeriesAlpha_E01.xml');
      expect(found.comments, hasLength(1));
      expect(found.comments.first.text, '本地自动弹幕');
    });

    test('matches, searches, and fetches comments from DandanPlay & generic HTTP APIs',
        () async {
      // Allow real loopback 127.0.0.1 HTTP despite TestWidgetsFlutterBinding in suite.
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      String? receivedMd5;
      String? receivedAuth;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        receivedAuth = req.headers.value('Authorization');
        final path = req.uri.path;
        if (path == '/api/v2/match' && req.method == 'POST') {
          final bodyStr = await utf8.decoder.bind(req).join();
          final body = jsonDecode(bodyStr) as Map<String, dynamic>;
          receivedMd5 = body['fileHash'] as String?;
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'isMatched': true,
              'matches': [
                {
                  'episodeId': 10001,
                  'animeTitle': 'SeriesAlpha',
                  'episodeTitle': '第1话 启程',
                },
              ],
            }));
        } else if (path == '/api/v2/search/episodes') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'animes': [
                {
                  'animeTitle': 'SeriesAlpha',
                  'episodes': [
                    {'episodeId': 10002, 'episodeTitle': '第2话 重逢'},
                  ],
                },
              ],
            }));
        } else if (path == '/api/v2/comment/10001') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'comments': [
                {'p': '8.0,1,16777215,u1', 'm': '服务端匹配弹幕'},
              ],
            }));
        } else if (path == '/custom/search') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'results': [
                {
                  'id': 'ep_custom_1',
                  'animeTitle': 'SampleFilm',
                  'episodeTitle': '正片',
                },
              ],
            }));
        } else if (path == '/custom/comments/ep_custom_1') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode([
              {'time': 4.5, 'text': '自定义源弹幕', 'mode': 'top', 'color': '#00FFAA'},
            ]));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final videoFile = File(p.join(tempDir.path, 'SeriesAlpha S01E01.mp4'));
      await videoFile.writeAsBytes(utf8.encode('deterministic-media-payload'));

      final dandanSource = DanmakuSourceConfig(
        id: 'src_dandan',
        name: 'Local Dandan Mock',
        apiType: DanmakuApiType.dandanplay,
        baseUrl: baseUrl,
        customHeaders: const {'Authorization': 'Bearer test-token'},
      );

      final matches = await client.matchVideoFile(
        nativeVideoPath: videoFile.path,
        fallbackTitle: 'SeriesAlpha',
        sources: [dandanSource],
      );
      expect(matches, hasLength(1));
      expect(matches.first.episodeId, '10001');
      expect(receivedMd5, hasLength(32));
      expect(receivedAuth, 'Bearer test-token');

      final searched = await client.searchEpisodes(
        query: 'SeriesAlpha',
        sources: [dandanSource],
      );
      expect(searched, hasLength(1));
      expect(searched.first.episodeId, '10002');

      final comments = await client.fetchComments(
        candidate: matches.first,
        source: dandanSource,
      );
      expect(comments, hasLength(1));
      expect(comments.first.text, '服务端匹配弹幕');

      // Generic custom API template
      final customSource = DanmakuSourceConfig(
        id: 'src_custom',
        name: 'Generic Custom Mock',
        apiType: DanmakuApiType.genericApi,
        baseUrl: baseUrl,
        searchPath: '/custom/search?q={query}',
        commentPath: '/custom/comments/{id}',
      );
      final customSearch = await client.searchEpisodes(
        query: 'SampleFilm',
        sources: [customSource],
      );
      expect(customSearch, hasLength(1));
      expect(customSearch.first.episodeId, 'ep_custom_1');

      final customComments = await client.fetchComments(
        candidate: customSearch.first,
        source: customSource,
      );
      expect(customComments, hasLength(1));
      expect(customComments.first.text, '自定义源弹幕');
      expect(customComments.first.mode, DanmakuMode.top);
    });
  });

  group('4. LocalAndOnlineSubtitleClient Discovery, Search & Safe Save', () {
    late Directory tempDir;
    late LocalAndOnlineSubtitleClient subClient;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mn_v26_sub_');
      subClient = LocalAndOnlineSubtitleClient();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('discovers local & Subs/ subtitles with priority and decodes GBK', () async {
      final videoPath = p.join(tempDir.path, 'SampleFilm.2025.mkv');
      await File(videoPath).writeAsBytes([0, 1, 2]);

      final exactZh = p.join(tempDir.path, 'SampleFilm.2025.chs.srt');
      final exactEn = p.join(tempDir.path, 'SampleFilm.2025.en.srt');
      final subsDir = Directory(p.join(tempDir.path, 'Subs'));
      await subsDir.create();
      final nestedSub = p.join(subsDir.path, 'extra_track.ass');

      // Encode Chinese SRT in GBK to verify automatic CJK decoding.
      const gbkSrt = '1\r\n00:00:01,000 --> 00:00:03,000\r\n你好世界，这是中文字幕\r\n';
      await File(exactZh).writeAsBytes(const GbkCodec().encode(gbkSrt));
      await File(exactEn).writeAsString(
        '1\r\n00:00:01,000 --> 00:00:03,000\r\nHello world\r\n',
      );
      await File(nestedSub).writeAsString('[Script Info]\nTitle: Extra\n');

      final discovered = await subClient.discoverLocalSubtitles(videoPath);
      expect(discovered, hasLength(3));
      // Exact stem + Chinese hint should rank first.
      expect(discovered.first.fileName, 'SampleFilm.2025.chs.srt');
      expect(discovered.first.isExactStemMatch, isTrue);
      expect(discovered.first.languageHint, '简体中文');

      final decodedText = await subClient.readLocalSubtitleText(exactZh);
      expect(decodedText, contains('你好世界，这是中文字幕'));
    });

    test('searches custom online API, auto-extracts zipped subtitle, and saves without overwrite',
        () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final zipArchive = Archive()
        ..addFile(
          ArchiveFile.bytes(
            'SampleFilm.zh.ass',
            utf8.encode('[Script Info]\nTitle: OnlineZippedSub\n'),
          ),
        );
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(zipArchive));

      server.listen((req) async {
        if (req.uri.path == '/subs/search') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'results': [
                {
                  'id': 'sub_1',
                  'title': 'SampleFilm 中文字幕包',
                  'language': 'zh-cn',
                  'format': 'ass',
                  'downloadUrl': 'http://127.0.0.1:${server.port}/subs/dl/1.zip',
                  'downloads': 520,
                },
              ],
            }));
        } else if (req.uri.path == '/subs/dl/1.zip') {
          req.response
            ..headers.contentType = ContentType.binary
            ..add(zipBytes);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final settings = VideoPlayerSettings(
        customSubtitleApiUrl:
            'http://127.0.0.1:${server.port}/subs/search?q={query}&lang={lang}',
      );

      final candidates = await subClient.searchOnlineSubtitles(
        query: 'SampleFilm',
        language: 'zh-cn',
        playerSettings: settings,
      );
      expect(candidates, hasLength(1));
      expect(candidates.first.provider, 'custom');

      final downloaded = await subClient.downloadOnlineSubtitle(
        candidate: candidates.first,
        playerSettings: settings,
      );
      expect(downloaded, isNotNull);
      expect(downloaded!.format, 'ass');
      expect(downloaded.content, contains('OnlineZippedSub'));

      final videoPath = p.join(tempDir.path, 'SampleFilm.mp4');
      await File(videoPath).writeAsBytes([1, 2, 3]);

      final saved1 = await subClient.saveSubtitleBesideVideo(
        nativeVideoPath: videoPath,
        fileName: 'zh.ass',
        content: downloaded.content,
      );
      final saved2 = await subClient.saveSubtitleBesideVideo(
        nativeVideoPath: videoPath,
        fileName: 'zh.ass',
        content: 'second version',
      );

      expect(p.basename(saved1), 'SampleFilm.zh.ass');
      expect(p.basename(saved2), 'SampleFilm.zh-1.ass');
      // Original file remains untouched (non-overwrite guarantee).
      expect(await File(saved1).readAsString(), contains('OnlineZippedSub'));
      expect(await File(saved2).readAsString(), 'second version');
    });
  });

  group('5. VideoPlayerSettings DPAPI & Fail-Closed Backup Sanitization', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v26_sec_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('encrypts OpenSubtitles API key with DPAPI and strips player secrets on backup',
        () async {
      final exeDir = p.join(tempRoot.path, 'app');
      final dataDir = p.join(tempRoot.path, 'data');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );

      final dbFile = File(resolver.databaseFilePath);
      await dbFile.parent.create(recursive: true);
      final db = AppDatabase(NativeDatabase(dbFile));
      final repo = DriftSettingsRepository(db);

      const openSubSecret = 'os_live_secret_token_987654321';
      const danmakuHeaderSecret = 'Bearer super_secret_danmaku_jwt_123';

      await repo.saveSettings(
        AppSettings(
          videoPlayerSettings: VideoPlayerSettings(
            openSubtitlesApiKey: openSubSecret,
            customSubtitleApiUrl: 'https://example.invalid/subs?q={query}',
            danmakuSources: [
              const DanmakuSourceConfig(
                id: 'dm1',
                name: 'Private Danmaku',
                apiType: DanmakuApiType.dandanplay,
                baseUrl: 'https://danmaku.example.invalid',
                customHeaders: {
                  'Authorization': danmakuHeaderSecret,
                  'Accept-Language': 'zh-CN',
                },
              ),
            ],
          ),
        ),
      );

      // Transparent round-trip read decrypts key.
      final loaded = await repo.loadSettings();
      expect(loaded.videoPlayerSettings.openSubtitlesApiKey, openSubSecret);

      // On Windows, raw stored value uses DPAPI envelope, never plaintext.
      if (Platform.isWindows) {
        final prefRow = await db
            .customSelect(
              "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
            )
            .getSingle();
        final rawJson = prefRow.read<String>('value_json');
        expect(rawJson, isNot(contains(openSubSecret)));
        expect(rawJson, contains(SecretCipher.dpapiPrefix));
      }

      await db.close();

      // Export backup ZIP and verify both OpenSubtitles key & Authorization header are purged.
      final zipPath = p.join(tempRoot.path, 'backup.zip');
      await resolver.exportBackupZip(zipPath);

      final archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
      final dbEntry = archive.findFile('db/medianook.sqlite');
      expect(dbEntry, isNotNull);
      final exportedBytes = dbEntry!.content as List<int>;
      final exportedRaw = latin1.decode(exportedBytes);
      expect(exportedRaw, isNot(contains(openSubSecret)));
      expect(exportedRaw, isNot(contains(danmakuHeaderSecret)));
      expect(exportedRaw, isNot(contains(SecretCipher.dpapiPrefix)));

      // Non-sensitive fields & Accept-Language header remain intact.
      final inspectDbPath = p.join(tempRoot.path, 'inspect.sqlite');
      await File(inspectDbPath).writeAsBytes(exportedBytes);
      final rawDb = sq.sqlite3.open(inspectDbPath);
      try {
        final rows = rawDb.select(
          "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
        );
        final decoded =
            jsonDecode(rows.first['value_json'] as String) as Map<String, dynamic>;
        final vp = decoded['videoPlayerSettings'] as Map<String, dynamic>;
        expect(vp['openSubtitlesApiKey'], isEmpty);
        expect(vp['customSubtitleApiUrl'], 'https://example.invalid/subs?q={query}');
        final src = (vp['danmakuSources'] as List).first as Map<String, dynamic>;
        final headers = src['customHeaders'] as Map<String, dynamic>;
        expect(headers.containsKey('Authorization'), isFalse);
        expect(headers['Accept-Language'], 'zh-CN');
      } finally {
        rawDb.close();
      }
    });
  });

  group('6. VideoPlayerPage Resume Extraction & HUD Widget Interactions', () {
    test('extractResumePosition validates chapter match and [5s, 95%] bounds', () {
      ReadingProgress makeProgress(int posMs, int durMs, {String? chapterUuid}) =>
          ReadingProgress(
            uuid: 'prog-1',
            mediaItemUuid: 'vid-1',
            chapterUuid: chapterUuid,
            pageIndex: 0,
            totalPages: 1,
            scrollFraction: durMs > 0 ? posMs / durMs : 0,
            progressRatio: durMs > 0 ? posMs / durMs : 0,
            locatorJson: jsonEncode({'positionMs': posMs, 'durationMs': durMs}),
            lastReadAt: DateTime.utc(2026, 1, 1),
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          );

      // Valid midpoint
      expect(
        VideoPlayerPage.extractResumePosition(
          makeProgress(120000, 600000, chapterUuid: 'ch-1'),
          chapterUuid: 'ch-1',
        ),
        const Duration(minutes: 2),
      );
      // Too early (< 5s)
      expect(
        VideoPlayerPage.extractResumePosition(makeProgress(3000, 600000)),
        isNull,
      );
      // Near completion (> 95%)
      expect(
        VideoPlayerPage.extractResumePosition(makeProgress(585000, 600000)),
        isNull,
      );
      // Different chapter
      expect(
        VideoPlayerPage.extractResumePosition(
          makeProgress(120000, 600000, chapterUuid: 'ch-1'),
          chapterUuid: 'ch-2',
        ),
        isNull,
      );
    });

    testWidgets('renders VideoPlayerPage HUD and applies custom speed preset',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final now = DateTime.utc(2026, 1, 1);
      final entry = MediaItemWithProgress(
        item: MediaItem(
          uuid: 'video-test-1',
          sourceUuid: 'src-1',
          mediaType: MediaType.video,
          subType: MediaSubType.videoCollection,
          title: 'SeriesAlpha',
          relativePath: 'SeriesAlpha',
          fileSize: 1024 * 1024 * 500,
          fileModifiedAt: now,
          unitCount: 2,
          createdAt: now,
          updatedAt: now,
        ),
        sourceRootPath: 'C:/SampleVideos',
      );
      const playlist = [
        VideoPlaylistItem(
          title: '第01集 序幕',
          relativePath: 'SeriesAlpha/E01.mkv',
          chapterUuid: 'ch-1',
          badge: 'S01E01',
        ),
        VideoPlaylistItem(
          title: '第02集 旅程',
          relativePath: 'SeriesAlpha/E02.mkv',
          chapterUuid: 'ch-2',
          badge: 'S01E02',
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      // Pre-load settings so AsyncData is immediately available.
      await container.read(appSettingsProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: VideoPlayerPage(
              entry: entry,
              playlist: playlist,
              initialIndex: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Core HUD elements render cleanly.
      expect(find.textContaining('SeriesAlpha'), findsWidgets);
      final speed = find.byKey(const Key('vp_quick_speed'));
      final comments = find.byKey(const Key('vp_quick_danmaku'));
      final settings = find.byKey(const Key('video_player_settings_btn'));
      expect(speed, findsOneWidget);
      expect(find.text('字幕'), findsNothing);
      expect(find.byKey(const Key('vp_settings_subtitles')), findsNothing);
      await tester.tap(comments);
      await tester.pumpAndSettle();
      expect(container.read(appSettingsProvider).requireValue.videoPlayerSettings.danmakuEnabled, isFalse);
      expect(find.text('弹幕设置与弹幕源'), findsNothing);
      await tester.tap(comments);
      await tester.pumpAndSettle();
      expect(container.read(appSettingsProvider).requireValue.videoPlayerSettings.danmakuEnabled, isTrue);
      await tester.tap(speed);
      await tester.pumpAndSettle();
      expect(find.text('正常'), findsOneWidget);
      await tester.tap(find.byKey(const Key('vp_rate_1.5')));
      await tester.pumpAndSettle();
      expect(find.text('播放速度'), findsNothing);
      expect(find.text('倍速 1.5x'), findsOneWidget);
      await tester.tap(speed);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_speed_configure')));
      await tester.pumpAndSettle();
      expect(find.text('自定义倍速'), findsOneWidget);

      await tester.enterText(find.byType(TextBox).first, '1.35');
      await tester.tap(find.text('应用'));
      await tester.pumpAndSettle();
      expect(find.text('1.35x'), findsWidgets);

      await tester.tap(find.text('+ 存预设'));
      await tester.pumpAndSettle();
      final updatedSettings = container.read(appSettingsProvider).asData?.value;
      expect(
        updatedSettings?.videoPlayerSettings.customSpeedPresets,
        contains(1.35),
      );

      await tester.tap(speed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_rate_1.35')), findsOneWidget);
      await tester.tap(find.byKey(const Key('vp_rate_1.0')));
      await tester.pumpAndSettle();
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_settings_episodes')), findsNothing);
      await tester.tap(find.byKey(const Key('vp_settings_danmaku')));
      await tester.pumpAndSettle();
      expect(find.text('弹幕设置与弹幕源'), findsOneWidget);

      await tester.tap(find.byKey(const Key('vp_settings_subtitles')));
      await tester.pumpAndSettle();
      expect(find.text('字幕与音轨'), findsOneWidget);
      final original = find.byKey(const Key('vp_sub_style_original'));
      final scaled = find.byKey(const Key('vp_sub_style_scaled'));
      final custom = find.byKey(const Key('vp_sub_style_custom'));
      VideoPlayerSettings current() =>
          container.read(appSettingsProvider).requireValue.videoPlayerSettings;
      expect(current().subtitleStyleMode, SubtitleStyleMode.original);
      await tester.ensureVisible(scaled);
      await tester.tap(scaled);
      await tester.pumpAndSettle();
      expect(current().subtitleStyleMode, SubtitleStyleMode.scaled);
      expect(find.text('整体缩放'), findsOneWidget);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      expect(current().subtitleStyleMode, SubtitleStyleMode.custom);
      expect(find.text('黑色描边'), findsOneWidget);
      await tester.ensureVisible(find.text('楷体'));
      await tester.tap(find.text('楷体'));
      await tester.pumpAndSettle();
      expect(current().subtitleFont, 'KaiTi');
      await tester.ensureVisible(original);
      await tester.tap(original);
      await tester.pumpAndSettle();
      expect(current().subtitleStyleMode, SubtitleStyleMode.original);
      expect(find.text('黑色描边'), findsNothing);

      await tester.tap(find.byKey(const Key('vp_quick_episodes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_episode_panel')), findsOneWidget);
      expect(find.byKey(const Key('vp_settings_subtitles')), findsNothing);
      expect(find.text('第02集 旅程'), findsOneWidget);

      // Dispose cleanly so no HUD/OSD timer remains pending.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  });

  group('7. Per-episode progress, resume resolution & error classification', () {
    testWidgets('manual interaction cancels queued auto-advance during save or delay',
        (tester) async {
      final auto = EpisodeAutoAdvance();
      var advances = 0;
      var notices = 0;
      Future<void> finish(Future<void> save) => auto.complete(
        save: () => save,
        canAdvance: () => true,
        showNotice: () => notices++,
        advance: () async { advances++; },
      );
      final pending = Completer<void>();
      final first = finish(pending.future);
      auto.cancel();
      pending.complete();
      await first;
      expect(notices, 0);
      final second = finish(Future.value());
      await tester.pump();
      expect(notices, 1);
      auto.cancel();
      await tester.pump(const Duration(seconds: 1));
      await second;
      expect(advances, 0);
      final last = finish(Future.value());
      await finish(Future.value());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await last;
      expect(advances, 1);
    });

    test('resume honors a newer same-episode work record including completion', () {
      ReadingProgress record(int position, int updated) {
        final time = DateTime.fromMillisecondsSinceEpoch(updated);
        return ReadingProgress(
          uuid: 'progress',
          mediaItemUuid: 'item',
          chapterUuid: 'ep',
          lastReadAt: time,
          createdAt: time,
          updatedAt: time,
          locatorJson: jsonEncode({'positionMs': position, 'durationMs': 100000}),
        );
      }

      Duration? resume(int position) => VideoPlayerPage.resolveEpisodeResume(
        workProgress: record(position, 2),
        chapterProgress: record(10000, 1),
        chapterUuid: 'ep',
      );
      expect(resume(42000), const Duration(seconds: 42));
      expect(resume(100000), isNull);
    });

    test('resolveEpisodeResume prefers chapter progress and keeps work-level fallback', () {
      ReadingProgress makeProgress(
        String uuid,
        int posMs,
        int durMs, {
        String? chapterUuid,
      }) =>
          ReadingProgress(
            uuid: uuid,
            mediaItemUuid: 'vid-1',
            chapterUuid: chapterUuid,
            pageIndex: 0,
            totalPages: 2,
            scrollFraction: durMs > 0 ? posMs / durMs : 0,
            progressRatio: durMs > 0 ? posMs / durMs : 0,
            locatorJson: jsonEncode({'positionMs': posMs, 'durationMs': durMs}),
            lastReadAt: DateTime.utc(2026, 1, 1),
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          );

      final workEp2 = makeProgress('work', 180000, 600000, chapterUuid: 'ch-2');
      final chapterEp1 = makeProgress('ch', 120000, 600000, chapterUuid: 'ch-1');

      expect(
        VideoPlayerPage.resolveEpisodeResume(
          workProgress: workEp2,
          chapterProgress: chapterEp1,
          chapterUuid: 'ch-1',
        ),
        const Duration(minutes: 2),
      );
      expect(
        VideoPlayerPage.resolveEpisodeResume(
          workProgress: workEp2,
          chapterProgress: null,
          chapterUuid: 'ch-1',
        ),
        isNull,
      );
      expect(
        VideoPlayerPage.resolveEpisodeResume(
          workProgress: workEp2,
          chapterProgress: null,
          chapterUuid: 'ch-2',
        ),
        const Duration(minutes: 3),
      );
    });

    test('single videos resume from the original checkpoint without a chapter ID', () {
      final now = DateTime.utc(2026);
      final single = ReadingProgress(
        uuid: 'old',
        mediaItemUuid: 'video',
        totalPages: 1,
        locatorJson: '{"positionMs":25000,"durationMs":60000}',
        createdAt: now,
        updatedAt: now,
        lastReadAt: now,
      );
      expect(
        VideoPlayerPage.resolveEpisodeResume(workProgress: single, chapterUuid: 'file'),
        const Duration(seconds: 25),
      );
    });

    test('isLikelyFileAccessError classifies missing-file vs decode errors', () {
      expect(
        VideoPlayerPage.isLikelyFileAccessError(
          'No such file or directory: E01.mkv',
        ),
        isTrue,
      );
      expect(
        VideoPlayerPage.isLikelyFileAccessError(
          'The system cannot find the path specified',
        ),
        isTrue,
      );
      expect(
        VideoPlayerPage.isLikelyFileAccessError(
          'Failed to open codec: unsupported format',
        ),
        isFalse,
      );
    });

    test('chapter progress is stored per episode and does not overwrite siblings',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftReadingProgressRepository(db);
      const itemUuid = 'video-series-alpha';

      await repo.saveProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-1',
        pageIndex: 0,
        totalPages: 2,
        scrollFraction: 0.25,
        progressRatio: 0.125,
        locatorJson: jsonEncode({'positionMs': 60000, 'durationMs': 240000}),
      );
      await repo.saveChapterProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-1',
        pageIndex: 0,
        totalPages: 2,
        scrollFraction: 0.25,
        progressRatio: 0.25,
        locatorJson: jsonEncode({'positionMs': 60000, 'durationMs': 240000}),
      );
      await repo.saveProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-2',
        pageIndex: 1,
        totalPages: 2,
        scrollFraction: 0.5,
        progressRatio: 0.75,
        locatorJson: jsonEncode({'positionMs': 150000, 'durationMs': 300000}),
      );
      await repo.saveChapterProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-2',
        pageIndex: 1,
        totalPages: 2,
        scrollFraction: 0.5,
        progressRatio: 0.5,
        locatorJson: jsonEncode({'positionMs': 150000, 'durationMs': 300000}),
      );

      final work = await repo.getProgress(itemUuid);
      expect(work, isNotNull);
      expect(work!.chapterUuid, 'ch-2');
      expect(work.pageIndex, 1);

      final ep1 = await repo.getChapterProgress(itemUuid, 'ch-1');
      final ep2 = await repo.getChapterProgress(itemUuid, 'ch-2');
      expect(ep1, isNotNull);
      expect(ep2, isNotNull);
      expect(jsonDecode(ep1!.locatorJson!)['positionMs'], 60000);
      expect(jsonDecode(ep2!.locatorJson!)['positionMs'], 150000);
      expect(
        VideoPlayerPage.resolveEpisodeResume(
          workProgress: work,
          chapterProgress: ep1,
          chapterUuid: 'ch-1',
        ),
        const Duration(minutes: 1),
      );
    });

    test('schema v9 backfills chapter progress from work-level rows', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      expect(db.schemaVersion, greaterThanOrEqualTo(9));

      final now = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;
      await db.into(db.readingProgressTable).insert(
            ReadingProgressTableCompanion.insert(
              uuid: 'work-progress-1',
              mediaItemUuid: 'video-series-beta',
              chapterUuid: const Value('ch-9'),
              pageIndex: const Value(2),
              totalPages: const Value(10),
              scrollFraction: const Value(0.4),
              progressRatio: const Value(0.24),
              locatorJson: Value(
                jsonEncode({'positionMs': 90000, 'durationMs': 225000}),
              ),
              lastReadAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      const backfillSql = r'''
        INSERT INTO chapter_reading_progress (
          uuid, media_item_uuid, chapter_uuid, page_index, total_pages,
          scroll_fraction, progress_ratio, locator_json, last_read_at,
          created_at, updated_at, is_deleted
        )
        SELECT
          uuid || '-ep',
          media_item_uuid,
          chapter_uuid,
          page_index,
          total_pages,
          scroll_fraction,
          progress_ratio,
          locator_json,
          last_read_at,
          created_at,
          updated_at,
          is_deleted
        FROM reading_progress
        WHERE chapter_uuid IS NOT NULL
          AND TRIM(chapter_uuid) != ''
          AND NOT EXISTS (
            SELECT 1 FROM chapter_reading_progress c
            WHERE c.media_item_uuid = reading_progress.media_item_uuid
              AND c.chapter_uuid = reading_progress.chapter_uuid
          )
      ''';
      await db.customStatement(backfillSql);

      final repo = DriftReadingProgressRepository(db);
      final chapter = await repo.getChapterProgress('video-series-beta', 'ch-9');
      expect(chapter, isNotNull);
      expect(chapter!.pageIndex, 2);
      expect(jsonDecode(chapter.locatorJson!)['positionMs'], 90000);
    });

    test('clearing recent history soft-deletes work and chapter progress',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final progress = DriftReadingProgressRepository(db);
      final library = DriftMediaLibraryRepository(db);
      const itemUuid = 'video-series-gamma';

      await progress.saveChapterProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-1',
        pageIndex: 0,
        totalPages: 1,
        scrollFraction: 0.3,
        progressRatio: 0.3,
        locatorJson: jsonEncode({'positionMs': 30000, 'durationMs': 100000}),
      );
      await progress.saveProgress(
        mediaItemUuid: itemUuid,
        chapterUuid: 'ch-1',
        pageIndex: 0,
        totalPages: 1,
        scrollFraction: 0.3,
        progressRatio: 0.3,
        locatorJson: jsonEncode({'positionMs': 30000, 'durationMs': 100000}),
      );

      await library.clearRecentHistory(mediaItemUuid: itemUuid);
      expect(await progress.getProgress(itemUuid), isNull);
      expect(await progress.getChapterProgress(itemUuid, 'ch-1'), isNull);
    });
  });

}
