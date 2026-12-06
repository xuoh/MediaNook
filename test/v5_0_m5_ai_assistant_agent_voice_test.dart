import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/ai/ai_assistant_controller.dart';
import 'package:media_nook/application/ai/ai_context_provider.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/stats/annual_report_provider.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/http_ai_chat_client.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/local_online_offline_cache.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/ai_assistant_service.dart';
import 'package:media_nook/domain/datasources/book_speech.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/widgets/ai_assistant_drawer.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

class _ScriptedAiChatService implements AiChatService {
  _ScriptedAiChatService({
    required this.onChat,
    this.transcript = '请总结我当前媒体库',
  });

  final Stream<AiStreamDelta> Function(
    List<AiChatTurnMessage> messages,
    int callIndex,
  ) onChat;
  final String transcript;
  int chatCallCount = 0;

  @override
  Stream<AiStreamDelta> streamChatCompletion({
    required AiModelProfile profile,
    required List<AiChatTurnMessage> messages,
    required List<Map<String, dynamic>> tools,
    String? httpProxy,
    bool followSystemProxy = true,
    bool Function()? isCancelled,
  }) {
    final idx = chatCallCount++;
    return onChat(messages, idx);
  }

  @override
  Future<List<String>> fetchModels({
    required String baseUrl,
    required String apiKey,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async =>
      [for (var i = 1; i <= 25; i++) 'model-${i.toString().padLeft(2, '0')}'];

  @override
  Future<AiModelTestResult> testModelConnection({
    required AiModelProfile profile,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async =>
      const AiModelTestResult(ok: true, latencyMs: 42, replyPreview: 'OK');

  @override
  Future<String> transcribeAudio({
    required AiAsrConfig asr,
    required AiModelProfile? fallbackProfile,
    required Uint8List wavBytes,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async =>
      transcript;
}

class _FakeSpeechBackend implements BookSpeechBackend {
  final List<String> synthesizedTexts = <String>[];

  @override
  Future<List<String>> voices() async => const ['SystemDefault'];

  @override
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  ) async {
    synthesizedTexts.add(text);
    return buildPcm16WavBytes(Uint8List(640));
  }
}

class _FakeSpeechOutput implements BookSpeechOutput {
  final StreamController<bool> _done = StreamController<bool>.broadcast();
  final StreamController<String> _err = StreamController<String>.broadcast();
  int playCount = 0;
  int stopCount = 0;

  @override
  Stream<bool> get completed => _done.stream;

  @override
  Stream<String> get errors => _err.stream;

  @override
  Future<void> open(Uint8List bytes) async {}

  @override
  Future<void> play() async {
    playCount++;
    scheduleMicrotask(() {
      if (!_done.isClosed) _done.add(true);
    });
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> setRate(double rate) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> dispose() async {
    await _done.close();
    await _err.close();
  }
}

void main() {
  group('v5.0 M5: Pure AI & Voice Utilities', () {
    test('buildPcm16WavBytes builds valid 16kHz mono RIFF WAV container', () {
      final pcm = Uint8List.fromList(List<int>.generate(320, (i) => i & 0xFF));
      final wav = buildPcm16WavBytes(pcm);
      expect(wav.length, 44 + 320);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
      expect(ascii.decode(wav.sublist(12, 16)), 'fmt ');
      expect(ascii.decode(wav.sublist(36, 40)), 'data');
      final bd = ByteData.sublistView(wav);
      expect(bd.getUint16(20, Endian.little), 1); // PCM
      expect(bd.getUint16(22, Endian.little), 1); // Mono
      expect(bd.getUint32(24, Endian.little), 16000);
      expect(bd.getUint32(40, Endian.little), 320);
    });

    test('resolveOpenAiCompatibleUri normalizes endpoints cleanly', () {
      expect(
        resolveOpenAiCompatibleUri(
          'https://api.deepseek.com',
          '/chat/completions',
        ).toString(),
        'https://api.deepseek.com/v1/chat/completions',
      );
      expect(
        resolveOpenAiCompatibleUri(
          'https://api.openai.com/v1/',
          '/models',
        ).toString(),
        'https://api.openai.com/v1/models',
      );
      expect(
        resolveOpenAiCompatibleUri(
          'http://127.0.0.1:11434/v1/chat/completions',
          '/chat/completions',
        ).toString(),
        'http://127.0.0.1:11434/v1/chat/completions',
      );
    });

    test('extractCompleteSpeechSentence splits CJK and English sentences', () {
      final r1 = extractCompleteSpeechSentence(
        '这是第一句完整的测试回复。接下来是第二句内容',
      );
      expect(r1, isNotNull);
      expect(r1!.sentence, '这是第一句完整的测试回复。');
      expect(r1.remaining, '接下来是第二句内容');

      final r2 = extractCompleteSpeechSentence('Too short');
      expect(r2, isNull);
    });
  });

  group('v5.0 M5: Live Loopback HTTP SSE, Tool Calls & ASR Client', () {
    test('HttpAiChatClient streams SSE text, tool_calls, fetches models & transcribes WAV', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      String? capturedAuth;
      String? capturedAsrContentType;
      var capturedAsrHasRiff = false;

      server.listen((HttpRequest req) async {
        capturedAuth = req.headers.value(HttpHeaders.authorizationHeader);
        if (req.uri.path == '/v1/models') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'data': [
                {'id': 'model-beta'},
                {'id': 'model-alpha'},
              ],
            }),
          );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/chat/completions') {
          final reqBody = await utf8.decoder.bind(req).join();
          final decodedReq = jsonDecode(reqBody) as Map<String, dynamic>;
          if (decodedReq['stream'] == false) {
            req.response.headers.contentType = ContentType.json;
            req.response.add(
              utf8.encode(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'role': 'assistant', 'content': 'OK'},
                    },
                  ],
                }),
              ),
            );
            await req.response.close();
            return;
          }
          req.response.headers.set(
            'content-type',
            'text/event-stream; charset=utf-8',
          );
          req.response.add(
            utf8.encode(
              'data: ${jsonEncode({"choices": [{"delta": {"content": "你好，"}}]})}\n\n',
            ),
          );
          req.response.add(
            utf8.encode(
              'data: ${jsonEncode({"choices": [{"delta": {"content": "正在检索！"}}]})}\n\n',
            ),
          );
          final chunk1 = jsonEncode({
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'id': 'tc_1',
                      'function': {
                        'name': 'search_local_library',
                        'arguments': '{"query":',
                      },
                    },
                  ],
                },
              },
            ],
          });
          final chunk2 = jsonEncode({
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'function': {'arguments': '"示例"}'},
                    },
                  ],
                },
              },
            ],
          });
          req.response.add(utf8.encode('data: $chunk1\n\n'));
          req.response.add(utf8.encode('data: $chunk2\n\n'));
          req.response.add(utf8.encode('data: [DONE]\n\n'));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/audio/transcriptions') {
          capturedAsrContentType = req.headers.contentType?.toString();
          final bodyBytes = await req.fold<BytesBuilder>(
            BytesBuilder(),
            (b, chunk) => b..add(chunk),
          );
          final rawStr = latin1.decode(bodyBytes.takeBytes());
          capturedAsrHasRiff = rawStr.contains('RIFF') &&
              rawStr.contains('whisper-1') &&
              rawStr.contains('recording.wav');
          req.response.headers.contentType = ContentType.json;
          req.response.add(utf8.encode(jsonEncode({'text': '打开我的统计报告'})));
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final client = const HttpAiChatClient();
      final base = 'http://127.0.0.1:${server.port}/v1';

      final models = await client.fetchModels(
        baseUrl: base,
        apiKey: 'sk-test-token',
      );
      expect(models, ['model-alpha', 'model-beta']);
      expect(capturedAuth, 'Bearer sk-test-token');

      final profile = AiModelProfile(
        id: 'local',
        name: 'Local',
        baseUrl: base,
        apiKey: 'sk-test-token',
        model: 'model-alpha',
      );
      final textBuf = StringBuffer();
      var toolCalls = const <AiToolCall>[];
      await for (final delta in client.streamChatCompletion(
        profile: profile,
        messages: const [AiChatTurnMessage(role: 'user', content: '查一下示例')],
        tools: const [],
      )) {
        textBuf.write(delta.textDelta);
        if (delta.isDone) toolCalls = delta.toolCalls;
      }
      expect(textBuf.toString(), '你好，正在检索！');
      expect(toolCalls, hasLength(1));
      expect(toolCalls.first.id, 'tc_1');
      expect(toolCalls.first.name, 'search_local_library');
      expect(toolCalls.first.parsedArguments['query'], '示例');

      final ping = await client.testModelConnection(profile: profile);
      expect(ping.ok, isTrue);
      expect(ping.replyPreview, 'OK');
      expect(ping.latencyMs, greaterThanOrEqualTo(0));

      final transcript = await client.transcribeAudio(
        asr: const AiAsrConfig(enabled: true, model: 'whisper-1', language: 'zh'),
        fallbackProfile: profile,
        wavBytes: buildPcm16WavBytes(Uint8List(1600)),
      );
      expect(transcript, '打开我的统计报告');
      expect(capturedAsrContentType, contains('multipart/form-data'));
      expect(capturedAsrHasRiff, isTrue);
    });
  });

  group('v5.0 M5: DPAPI Secret Encryption & Fail-Closed Backup Sanitization', () {
    test('AI LLM, ASR, and TTS keys are encrypted at rest and stripped from backups', () async {
      final tempDir = await Directory.systemTemp.createTemp('medianook_ai_sec_');
      addTearDown(() async {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      });

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tempDir.path, 'exe'),
        defaultDataDir: p.join(tempDir.path, 'data'),
      );
      final db = AppDatabase.openFile(resolver.databaseFilePath);
      addTearDown(db.close);
      resolver.attachBeforeMigrateHook(db.checkpointWal);

      const secretLlm = 'sk-llm-super-secret-987654';
      const secretAsr = 'sk-asr-super-secret-555666';
      const secretTts = 'sk-tts-super-secret-111222';

      final repo = DriftSettingsRepository(db);
      await repo.saveSettings(
        AppSettings(
          aiAssistantSettings: const AiAssistantSettings(
            profiles: [
              AiModelProfile(
                id: 'p1',
                name: 'Cloud',
                baseUrl: 'https://api.example.com/v1',
                apiKey: secretLlm,
                model: 'test-model',
              ),
            ],
            activeProfileId: 'p1',
            asr: AiAsrConfig(enabled: true, apiKey: secretAsr),
            voiceReply: AiVoiceReplyConfig(
              useBookSpeechTts: false,
              overrideApiKey: secretTts,
            ),
          ),
        ),
      );

      // Verify raw DB stores DPAPI-protected values (not plaintext) on Windows
      final rawPref = await (db.select(db.appPreferencesTable)
            ..where((t) => t.key.equals('app_settings_v1')))
          .getSingle();
      if (Platform.isWindows) {
        expect(rawPref.valueJson, isNot(contains(secretLlm)));
        expect(rawPref.valueJson, isNot(contains(secretAsr)));
        expect(rawPref.valueJson, isNot(contains(secretTts)));
        expect(rawPref.valueJson, contains(SecretCipher.dpapiPrefix));
      }

      // Verify loadSettings decrypts faithfully
      final reloaded = await repo.loadSettings();
      expect(reloaded.aiAssistantSettings.activeProfile.apiKey, secretLlm);
      expect(reloaded.aiAssistantSettings.asr.apiKey, secretAsr);
      expect(reloaded.aiAssistantSettings.voiceReply.overrideApiKey, secretTts);

      // Verify Fail-Closed backup export strips ALL AI/ASR/TTS keys completely
      final backupZip = p.join(tempDir.path, 'backup.zip');
      await resolver.exportBackupZip(backupZip);
      final archive = ZipDecoder().decodeBytes(await File(backupZip).readAsBytes());
      final dbEntry = archive.firstWhere((e) => e.name == 'db/medianook.sqlite');
      final exportedBytes = dbEntry.content as List<int>;
      final exportedRaw = latin1.decode(exportedBytes);
      expect(exportedRaw, isNot(contains(secretLlm)));
      expect(exportedRaw, isNot(contains(secretAsr)));
      expect(exportedRaw, isNot(contains(secretTts)));
      expect(exportedRaw, isNot(contains(SecretCipher.dpapiPrefix)));

      final inspectDbPath = p.join(tempDir.path, 'inspect.sqlite');
      await File(inspectDbPath).writeAsBytes(exportedBytes, flush: true);
      final sqDb = sq.sqlite3.open(inspectDbPath);
      try {
        final rows = sqDb.select(
          "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
        );
        final decoded =
            jsonDecode(rows.first['value_json'] as String) as Map<String, dynamic>;
        final ai = decoded['aiAssistantSettings'] as Map<String, dynamic>;
        expect((ai['profiles'] as List).first['apiKey'], '');
        expect((ai['asr'] as Map)['apiKey'], '');
        expect((ai['voiceReply'] as Map)['overrideApiKey'], '');
      } finally {
        sqDb.close();
      }
    });
  });

  group('v5.0 M5: Full-App Agent Tool Loop, Safety Confirmation & Voice', () {
    test('safe tools auto-execute, high-risk tools require confirmation, and voice replies work', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final cacheDir = Directory.systemTemp.createTempSync('medianook_ai_wt_');
      addTearDown(() {
        try {
          cacheDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final src = await DriftMediaSourceRepository(db).addSource(
        name: 'Books',
        rootPath: 'X:/Books',
        mediaType: MediaType.book,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'book-a',
              sourceUuid: src.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例科幻长篇',
              relativePath: 'book_a.epub',
              author: const Value('示例作者'),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'book-b',
              sourceUuid: src.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例历史札记',
              relativePath: 'book_b.epub',
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final speechBackend = _FakeSpeechBackend();
      final speechOutput = _FakeSpeechOutput();

      final fakeAi = _ScriptedAiChatService(
        transcript: '帮我整理示例科幻长篇',
        onChat: (messages, idx) async* {
          if (idx == 0) {
            // Round 1: invoke safe tools (search + update + set annual commentary)
            yield AiStreamDelta(
              toolCalls: [
                AiToolCall(
                  id: 'c1',
                  name: 'update_item_organization',
                  argumentsJson: jsonEncode({
                    'mediaItemUuid': 'book-a',
                    'shelfStatus': 'completed',
                    'userRating': 5,
                    'addTags': ['必读经典'],
                  }),
                ),
                AiToolCall(
                  id: 'c2',
                  name: 'set_annual_ai_commentary',
                  argumentsJson: jsonEncode({
                    'commentary': '今年你完成了高质量的科幻深度阅读！',
                  }),
                ),
              ],
              isDone: true,
            );
          } else if (idx == 1) {
            // Round 2: final spoken response
            yield const AiStreamDelta(
              textDelta: '已为你将示例科幻长篇标记为已读并评为五星。同时更新了年度评语！',
            );
            yield const AiStreamDelta(isDone: true);
          } else if (idx == 2) {
            // Turn 2: high-risk batch update
            yield AiStreamDelta(
              toolCalls: [
                AiToolCall(
                  id: 'c3',
                  name: 'batch_update_items',
                  argumentsJson: jsonEncode({
                    'mediaItemUuids': ['book-a', 'book-b'],
                    'addTag': '年度精选',
                  }),
                ),
              ],
              isDone: true,
            );
          } else if (idx == 3) {
            yield const AiStreamDelta(textDelta: '批量打标完成！');
            yield const AiStreamDelta(isDone: true);
          } else if (idx == 4) {
            // Turn 3: high-risk exclude (will be rejected!)
            yield AiStreamDelta(
              toolCalls: [
                AiToolCall(
                  id: 'c4',
                  name: 'exclude_item_from_index',
                  argumentsJson: jsonEncode({'mediaItemUuid': 'book-b'}),
                ),
              ],
              isDone: true,
            );
          } else {
            yield const AiStreamDelta(textDelta: '好的，已取消移除。');
            yield const AiStreamDelta(isDone: true);
          }
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          aiChatServiceProvider.overrideWithValue(fakeAi),
          audioRecorderServiceProvider.overrideWithValue(
            NoopAudioRecorderService(),
          ),
          systemSpeechProvider.overrideWithValue(speechBackend),
          speechOutputProvider.overrideWithValue(() => speechOutput),
        ],
      );
      addTearDown(container.dispose);

      // Enable auto-speak voice replies & configure profile
      await container.read(appSettingsProvider.notifier).updateAiAssistantSettings(
            const AiAssistantSettings(
              asr: AiAsrConfig(enabled: true, autoSendAfterTranscribe: true),
              voiceReply: AiVoiceReplyConfig(
                autoSpeakReplies: true,
                useBookSpeechTts: true,
              ),
            ),
          );

      // 1. Voice-to-Voice pipeline + safe tool auto-execution
      final ctrl = container.read(aiAssistantProvider.notifier);
      await ctrl.startVoiceInput();
      expect(container.read(aiAssistantProvider).isRecording, isTrue);
      await ctrl.stopVoiceInputAndTranscribe();

      // Wait briefly for sequential sentence TTS playback
      await Future<void>.delayed(const Duration(milliseconds: 60));

      final itemA = await container
          .read(mediaLibraryRepositoryProvider)
          .getItemByUuid('book-a');
      expect(itemA!.item.shelfStatus, ShelfStatus.completed);
      expect(itemA.item.userRating, 5);
      expect(itemA.item.tags, contains('必读经典'));
      expect(
        container.read(aiAnnualCommentaryProvider),
        '今年你完成了高质量的科幻深度阅读！',
      );
      expect(speechBackend.synthesizedTexts, isNotEmpty);
      expect(speechOutput.playCount, greaterThanOrEqualTo(1));

      // Verify SQLite conversation persistence & history reload
      final convUuid =
          container.read(aiAssistantProvider).activeConversationUuid!;
      final savedMsgs = await container
          .read(libraryOrganizationRepositoryProvider)
          .getAiMessages(convUuid);
      expect(savedMsgs.length, greaterThanOrEqualTo(4));

      // 2. High-risk tool pauses and executes ONLY after approveConfirmation
      await ctrl.sendMessage('给两本书都加上年度精选标签');
      final pausedState = container.read(aiAssistantProvider);
      expect(pausedState.pendingConfirmation, isNotNull);
      expect(pausedState.pendingConfirmation!.toolCall.name, 'batch_update_items');

      // Item B does NOT have the tag before confirmation
      final bBefore = await container
          .read(mediaLibraryRepositoryProvider)
          .getItemByUuid('book-b');
      expect(bBefore!.item.tags, isNot(contains('年度精选')));

      await ctrl.approveConfirmation();
      final bAfter = await container
          .read(mediaLibraryRepositoryProvider)
          .getItemByUuid('book-b');
      expect(bAfter!.item.tags, contains('年度精选'));
      expect(container.read(aiAssistantProvider).pendingConfirmation, isNull);

      // 3. High-risk tool cancelled safely via rejectConfirmation
      await ctrl.sendMessage('把示例历史札记移出索引');
      expect(
        container.read(aiAssistantProvider).pendingConfirmation?.toolCall.name,
        'exclude_item_from_index',
      );
      await ctrl.rejectConfirmation();
      final bStillPresent = await container
          .read(mediaLibraryRepositoryProvider)
          .getItemByUuid('book-b');
      expect(bStillPresent, isNotNull);
      expect(
        container.read(aiAssistantProvider).messages.last.content,
        contains('已取消移除'),
      );
    });
  });

  group('v5.0 M5: AiAssistantDrawer & Settings Widget Test', () {
    testWidgets('renders drawer, context pill, confirmation card & opens settings modal', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final cacheDir = Directory.systemTemp.createTempSync('medianook_ai_wt_');
      addTearDown(() {
        try {
          cacheDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final fakeAi = _ScriptedAiChatService(
        onChat: (_, idx) async* {
          if (idx == 0) {
            yield AiStreamDelta(
              toolCalls: [
                AiToolCall(
                  id: 'w1',
                  name: 'clear_offline_cache',
                  argumentsJson: jsonEncode({'scope': 'all'}),
                ),
              ],
              isDone: true,
            );
          } else {
            yield const AiStreamDelta(textDelta: '缓存已安全处理。');
            yield const AiStreamDelta(isDone: true);
          }
        },
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          onlineOfflineCacheServiceProvider.overrideWithValue(
            LocalOnlineOfflineCache(dataDirectoryPath: cacheDir.path),
          ),
          aiChatServiceProvider.overrideWithValue(fakeAi),
          audioRecorderServiceProvider.overrideWithValue(
            NoopAudioRecorderService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(aiActiveContextProvider.notifier).setActiveWork(
            mediaItemUuid: 'demo-1',
            mediaType: MediaType.book,
            title: '示例文学名著',
            chapterTitle: '第一章 序幕',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: NavigationView(
              content: Align(
                alignment: Alignment.centerRight,
                child: AiAssistantDrawer(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('ai_assistant_drawer')), findsOneWidget);
      expect(find.textContaining('示例文学名著'), findsOneWidget);
      expect(find.byKey(const Key('ai_voice_record_btn')), findsOneWidget);

      // Submit message triggering high-risk confirmation card
      await tester.enterText(
        find.byKey(const Key('ai_chat_input_box')),
        '清空离线缓存',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('ai_send_btn')));
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('ai_confirmation_card')), findsOneWidget);
      expect(find.byKey(const Key('ai_confirm_reject_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ai_confirm_reject_btn')));
      for (var i = 0; i < 6; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('ai_confirmation_card')), findsNothing);
      expect(find.textContaining('缓存已安全处理'), findsOneWidget);

      // Open 3-tab AI Settings dialog and test full model fetch + Test Model button
      await tester.tap(find.byKey(const Key('ai_settings_open_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('ai_settings_tab_segment')), findsOneWidget);
      expect(find.byKey(const Key('ai_settings_save_btn')), findsOneWidget);

      final fetchBtn = find.byKey(const Key('ai_fetch_models_btn'));
      await tester.ensureVisible(fetchBtn);
      await tester.pump();
      await tester.tap(fetchBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final filterInput = find.byKey(const Key('ai_models_filter_input'));
      expect(filterInput, findsOneWidget);
      await tester.ensureVisible(filterInput);
      await tester.pump();
      await tester.enterText(filterInput, '25');
      await tester.pump();
      expect(find.text('model-25'), findsOneWidget);

      final testBtn = find.byKey(const Key('ai_test_model_btn'));
      await tester.ensureVisible(testBtn);
      await tester.pump();
      await tester.tap(testBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const Key('ai_test_model_result_banner')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
