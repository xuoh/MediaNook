import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/book_reader/media_reader_opener.dart';
import 'package:media_nook/application/book_reader/reflow_paginator.dart';
import 'package:media_nook/application/book_reader/reflow_typography.dart';
import 'package:media_nook/application/book_reader/tts_playback_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/core/utils/text_encoding.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/remote/http_book_speech.dart';
import 'package:media_nook/data/storage/book_speech_store.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';
import 'package:media_nook/presentation/windows/pages/book_reader/book_speech_controls.dart';
import 'package:media_nook/presentation/windows/widgets/reader_floating_audio_widget.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

void main() {
  test('speech cleanup preserves original UTF-16 offsets', () {
    final paragraph = '${List.filled(79, '长').join()}𠮷……行长。';
    final chunks = splitSpeechChapter(
      ReflowChapterContent(
        chapterIndex: 2,
        title: '',
        blocks: [
          const ReflowParagraphBlock(text: '———'),
          const ReflowParagraphBlock(text: '第 3 页'),
          ReflowParagraphBlock(text: paragraph),
        ],
      ),
      SpeechDictionary('re:长+ => 长\n行长 => 行掌'),
    );
    expect(chunks.map((part) => part.spoken), ['长', '𠮷，行掌。']);
    expect(chunks.last.anchor, (chapter: 2, block: 2, offset: 79));
    expect(chunks.last.end, paragraph.length);
    expect(chunks.map((part) => part.original).join(), paragraph);
    final partial = chunks.last.startingAt(83, SpeechDictionary('行长 => 行掌'))!;
    expect(partial.spoken, '行掌。');
    expect(partial.anchor.offset, 83);
  });

  test('builds OpenAI and Legado HTTP requests with escaped text', () {
    const text = '“好” & "别急"\n然后';
    final openAi = SpeechRequest.build(
      const SpeechProfile(
        engine: SpeechEngine.openAi,
        endpoint: 'https://speech.example/v1/audio/speech',
      ),
      text,
    );
    expect(openAi.method, 'POST');
    expect(jsonDecode(openAi.body!)['input'], text);

    final legado = SpeechRequest.build(
      const SpeechProfile(
        engine: SpeechEngine.legado,
        legado: r'{"url":"https://speech.example/tts?q={{speakText}}, {\"method\":\"POST\", \"body\":{\"text\":\"{{speakText}}\"}}"}',
      ),
      text,
    );
    expect(legado.uri.queryParameters['q'], text);
    expect(jsonDecode(legado.body!)['text'], text);
    expect(
      () => SpeechRequest.build(
        const SpeechProfile(
          engine: SpeechEngine.legado,
          legado: '{"url":"@js:test"}',
        ),
        text,
      ),
      throwsFormatException,
    );
  });

  late AppDatabase db;
  late ProviderContainer container;
  late _Output output;
  late _Synth synth;
  late TtsPlaybackController controller;

  setUp(() {
    db = AppDatabase.inMemory();
    output = _Output();
    synth = _Synth();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        audioPlaybackProvider.overrideWith(_QuietAudio.new),
        mediaReaderOpenerProvider.overrideWith(_Opener.new),
        systemSpeechProvider.overrideWithValue(synth),
        speechOutputProvider.overrideWithValue(() => output),
      ],
    );
    controller = container.read(ttsPlaybackProvider.notifier);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test(
    'prepares next chapter and reuses the buffered audio on completion',
    () async {
      await controller.start(_entry('甲'), _beginning);
      expect(synth.requests, ['甲0。', '甲1。']);
      output.finished.add(true);
      await _until(() => output.opened.length == 2);
      expect(synth.requests, ['甲0。', '甲1。']);
      expect(container.read(ttsPlaybackProvider).chunk!.anchor.chapter, 1);
      await controller.stop();
    },
  );

  test(
    'chapter-end sleep stops before opening the prefetched chapter',
    () async {
      await controller.start(_entry('甲'), _beginning);
      controller.setSleep(-1);
      output.finished.add(true);
      await _until(() => container.read(ttsPlaybackProvider).entry == null);
      expect(output.opened, hasLength(1));
    },
  );

  test('replacing a book discards its late synthesis and progress', () async {
    synth.slow = Completer<Uint8List>();
    final previous = controller.start(_entry('甲'), _beginning);
    await _until(() => synth.requests.contains('甲0。'));
    await controller.start(_entry('乙'), _beginning);
    synth.slow!.complete(Uint8List.fromList([0]));
    await previous;
    expect(synth.firstToken!.cancelled, isTrue);
    expect(output.opened, hasLength(1));
    expect(container.read(ttsPlaybackProvider).entry!.item.uuid, '乙');
    expect(await container.read(speechStoreProvider).position('甲'), isNull);
    await controller.stop();
  });

  test('chunker avoids splitting English words and keeps closing quotes', () {
    const english =
        'This narrative passage deliberately contains extraordinary polysyllabic vocabulary without punctuation until the very end of the sentence.';
    final enChunks = splitSpeechChapter(
      const ReflowChapterContent(
        chapterIndex: 0,
        title: '',
        blocks: [ReflowParagraphBlock(text: english)],
      ),
      SpeechDictionary(''),
    );
    expect(enChunks.length, greaterThanOrEqualTo(2));
    expect(enChunks.map((c) => c.original).join(), english);
    // Boundary must land on whitespace rather than slicing inside a word.
    expect(enChunks.first.original.endsWith(' '), isTrue);

    const dialogue =
        '“这是一段很长很长并且包含完整对话内容的测试语句，用来验证后引号绝对不会孤立到下一句的开头位置。”“第二句同样包含足够多的描述性文字以确保整个段落超过单句上限从而触发切分。”';
    final zhChunks = splitSpeechChapter(
      const ReflowChapterContent(
        chapterIndex: 0,
        title: '',
        blocks: [ReflowParagraphBlock(text: dialogue)],
      ),
      SpeechDictionary(''),
    );
    expect(zhChunks.map((c) => c.original).join(), dialogue);
    expect(zhChunks.first.original.endsWith('”'), isTrue);
    expect(zhChunks[1].original.startsWith('“'), isTrue);

    const longClauses =
        '第一段描写风景的文字铺垫了很长很长的一段时间，第二段继续细致地展开角色内心心理变化与周围环境细节，第三段依然刻意不放任何句号而是全部使用逗号进行自然衔接，第四段还在持续补充背景信息与动作描写，直到最后才落下句号。';
    final clauseChunks = splitSpeechChapter(
      const ReflowChapterContent(
        chapterIndex: 0,
        title: '',
        blocks: [ReflowParagraphBlock(text: longClauses)],
      ),
      SpeechDictionary(''),
    );
    expect(clauseChunks.map((c) => c.original).join(), longClauses);
    expect(clauseChunks.first.original.endsWith('，'), isTrue);
  });

  test('Legado multi-rule arrays, speed expressions, and no API key leakage', () {
    final multiJson = jsonEncode([
      {
        'name': 'Disabled Voice',
        'enabled': false,
        'url': 'https://speech.example/disabled?text={{speakText}}',
      },
      {
        'name': 'Voice Alpha',
        'enabled': true,
        'header': {'X-Version': 2},
        'url':
            'https://speech.example/alpha?q={{java.encodeURI(speakText)}}&rate={{speakSpeed * 4}}, {"method":"POST","body":{"text":"{{speakText}}","delta":"{{(speakSpeed - 50) * 2}}"}}',
      },
      {
        'name': 'Voice Beta',
        'enabled': true,
        'url': 'https://speech.example/beta?q={{speakText}}',
      },
    ]);

    final defaultReq = SpeechRequest.build(
      SpeechProfile(
        engine: SpeechEngine.legado,
        apiKey: 'sk-should-not-leak',
        legado: multiJson,
      ),
      '测试 文本',
    );
    expect(defaultReq.uri.path, '/alpha');
    expect(defaultReq.uri.queryParameters['rate'], '200');
    expect(defaultReq.headers['X-Version'], '2');
    expect(defaultReq.headers.containsKey('Authorization'), isFalse);
    expect(jsonDecode(defaultReq.body!)['delta'], '0');

    final betaReq = SpeechRequest.build(
      SpeechProfile(
        engine: SpeechEngine.legado,
        apiKey: 'sk-should-not-leak',
        legado: multiJson,
        legadoRule: 'Voice Beta',
      ),
      '你好',
    );
    expect(betaReq.uri.path, '/beta');
    expect(betaReq.headers.containsKey('Authorization'), isFalse);
  });

  test(
    'HttpBookSpeech sends Content-Length, follows redirects, and surfaces detailed errors',
    () => HttpOverrides.runWithHttpOverrides(() async {
      int? receivedContentLength;
      String? redirectAuth;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        if (req.uri.path == '/post-audio') {
          receivedContentLength = req.headers.contentLength;
          await req.drain<void>();
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType('audio', 'mpeg')
            ..add(const [0x49, 0x44, 0x33, 0x03]);
          await req.response.close();
          return;
        }
        if (req.uri.path == '/redirect') {
          await req.drain<void>();
          req.response
            ..statusCode = HttpStatus.temporaryRedirect
            ..headers.set(HttpHeaders.locationHeader, '/target');
          await req.response.close();
          return;
        }
        if (req.uri.path == '/target') {
          redirectAuth = req.headers.value(HttpHeaders.authorizationHeader);
          await req.drain<void>();
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType('audio', 'mpeg')
            ..add(const [0x49, 0x44, 0x33, 0x04]);
          await req.response.close();
          return;
        }
        if (req.uri.path == '/unauthorized') {
          await req.drain<void>();
          req.response.statusCode = HttpStatus.unauthorized;
          await req.response.close();
          return;
        }
        if (req.uri.path == '/html') {
          await req.drain<void>();
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write('<html>error</html>');
          await req.response.close();
          return;
        }
      });

      final backend = HttpBookSpeech(null);
      final baseUrl = 'http://127.0.0.1:${server.port}';

      final audio = await backend.synthesize(
        'hello',
        SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: '$baseUrl/post-audio',
          apiKey: 'secret-token',
        ),
        SpeechCancellation(),
      );
      expect(audio, [0x49, 0x44, 0x33, 0x03]);
      expect(receivedContentLength, greaterThan(0));

      final redirected = await backend.synthesize(
        'hello',
        SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: '$baseUrl/redirect',
          apiKey: 'secret-token',
        ),
        SpeechCancellation(),
      );
      expect(redirected, [0x49, 0x44, 0x33, 0x04]);
      expect(redirectAuth, 'Bearer secret-token');

      await expectLater(
        () => backend.synthesize(
          'hello',
          SpeechProfile(
            engine: SpeechEngine.openAi,
            endpoint: '$baseUrl/unauthorized',
          ),
          SpeechCancellation(),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('HTTP 401 (127.0.0.1)'),
          ),
        ),
      );

      await expectLater(
        () => backend.synthesize(
          'hello',
          SpeechProfile(
            engine: SpeechEngine.openAi,
            endpoint: '$baseUrl/html',
          ),
          SpeechCancellation(),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('text/html (127.0.0.1)'),
          ),
        ),
      );
    }, _DirectHttpOverrides()),
  );

  test('offline() preserves saved remote credentials and rules', () async {
    final failingHttp = _FailingSynth();
    final localContainer = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        audioPlaybackProvider.overrideWith(_QuietAudio.new),
        mediaReaderOpenerProvider.overrideWith(_Opener.new),
        systemSpeechProvider.overrideWithValue(synth),
        httpSpeechProvider.overrideWithValue(failingHttp),
        speechOutputProvider.overrideWithValue(() => output),
      ],
    );
    addTearDown(localContainer.dispose);

    final ctrl = localContainer.read(ttsPlaybackProvider.notifier);
    const savedProfile = SpeechProfile(
      engine: SpeechEngine.openAi,
      endpoint: 'https://speech.example/v1/audio/speech',
      model: 'tts-1-hd',
      voice: 'nova',
      apiKey: 'sk-preserve-me',
      legado: '{"name":"Demo","url":"https://speech.example/tts?q={{speakText}}"}',
      legadoRule: 'Demo',
      dictionary: '行长 => 行掌',
    );
    await ctrl.configure(savedProfile);
    await ctrl.start(_entry('甲'), _beginning);
    expect(localContainer.read(ttsPlaybackProvider).error, isNotNull);

    await ctrl.offline(autoPlay: true);
    expect(ctrl.profile.engine, SpeechEngine.system);
    expect(ctrl.profile.endpoint, savedProfile.endpoint);
    expect(ctrl.profile.model, savedProfile.model);
    expect(ctrl.profile.voice, savedProfile.voice);
    expect(ctrl.profile.apiKey, savedProfile.apiKey);
    expect(ctrl.profile.legado, savedProfile.legado);
    expect(ctrl.profile.legadoRule, savedProfile.legadoRule);
    expect(localContainer.read(ttsPlaybackProvider).error, isNull);
    expect(localContainer.read(ttsPlaybackProvider).playing, isTrue);
    await ctrl.stop();
  });

  test('setRate does not discard prefetched clips and TTS syncs book reading progress', () async {
    final now = DateTime.utc(2026).millisecondsSinceEpoch;
    await db
        .into(db.mediaSourcesTable)
        .insert(
          MediaSourcesTableCompanion.insert(
            uuid: 'books',
            name: 'Books',
            rootPath: 'C:/Books',
            mediaType: 'book',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.mediaItemsTable)
        .insert(
          MediaItemsTableCompanion.insert(
            uuid: '甲',
            sourceUuid: 'books',
            mediaType: 'book',
            subType: 'txt',
            title: '甲',
            relativePath: 'book.txt',
            fileSize: const Value(1),
            fileModifiedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await controller.start(_entry('甲'), _beginning);
    expect(synth.requests, ['甲0。', '甲1。']);

    // Changing playback speed should not trigger re-synthesis of prefetched audio.
    await controller.setRate(1.5);
    expect(synth.requests, ['甲0。', '甲1。']);

    // Advancing to chapter 1 should persist book reading progress automatically.
    output.finished.add(true);
    await _until(() => output.opened.length == 2);
    await _until(() => container.read(ttsPlaybackProvider).chunk?.anchor.chapter == 1);

    var progress = await container
        .read(readingProgressRepositoryProvider)
        .getProgress('甲');
    for (var i = 0; i < 40 && (progress == null || progress.pageIndex != 1); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      progress = await container
          .read(readingProgressRepositoryProvider)
          .getProgress('甲');
    }
    expect(progress, isNotNull);
    final savedProgress = progress!;
    expect(savedProgress.pageIndex, 1);
    expect(savedProgress.progressRatio, greaterThan(0));
    final locator = ReflowBookLocator.fromSaved(
      locatorJson: savedProgress.locatorJson,
      fallbackChapter: savedProgress.pageIndex,
    );
    expect(locator.chapterIndex, 1);
    await controller.stop();
  });

  testWidgets(
    'ReaderWorkbenchShell dockedBottomBar sits below floatingBottomBar without overlap',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        ProviderScope(
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: ReaderWorkbenchShell(
              palette: ReaderWorkbenchPalette.forPreset(ReaderThemePreset.light),
              documentTitle: '测试图书',
              onExitReader: () {},
              autoHidePanels: false,
              showFloatingAudio: false,
              ribbonLeading: const [],
              ribbonCenter: const [],
              ribbonTrailing: const [],
              canvas: const Center(child: Text('Body')),
              floatingBottomBar: Container(
                key: const Key('floating_progress_pill'),
                width: 320,
                height: 44,
                color: Colors.blue,
              ),
              dockedBottomBar: SizedBox(
                key: const Key('docked_tts_bar'),
                height: 52,
                child: Button(
                  key: const Key('docked_tts_action'),
                  onPressed: () => tapped = true,
                  child: const Text('Toggle TTS'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final floatingRect = tester.getRect(
        find.byKey(const Key('floating_progress_pill')),
      );
      final dockedRect = tester.getRect(find.byKey(const Key('docked_tts_bar')));
      expect(floatingRect.bottom, lessThanOrEqualTo(dockedRect.top));

      await tester.tap(find.byKey(const Key('docked_tts_action')));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    },
  );

  test(
    'ReflowTypography renders active TTS sentence in distinct speechHighlightBgColor over saved user highlights',
    () {
      const userYellow = Color(0x66FDE047);
      const ttsAccent = Color(0x382563EB);
      const typography = ReflowTypography(
        baseStyle: TextStyle(fontSize: 16, color: Color(0xFF1F2329)),
        quoteColor: Color(0xFF64748B),
        fontSize: 16,
        lineHeight: 1.6,
        savedHighlightBgColor: userYellow,
        speechHighlightBgColor: ttsAccent,
      );
      const block = ReflowParagraphBlock(text: '一二三四五六');
      final span = typography.spanOf(
        block,
        blockHighlightRanges: const [(start: 0, end: 6)],
        speechHighlightRange: const (start: 2, end: 5),
      );
      final textSpans = (span.children ?? const <InlineSpan>[])
          .whereType<TextSpan>()
          .toList();
      expect(textSpans.map((s) => s.text), ['一二', '三四五', '六']);
      expect(textSpans[0].style?.backgroundColor, userYellow);
      expect(textSpans[1].style?.backgroundColor, ttsAccent);
      expect(textSpans[2].style?.backgroundColor, userYellow);
    },
  );

  test(
    'BookSpeechStore persists rate/volume and preserves dictionary & voice when backup strips secrets',
    () async {
      await controller.configure(
        const SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: 'https://speech.example/v1/audio/speech',
          apiKey: 'sk-backup-strip',
          systemVoice: 'Microsoft Voice Demo',
          dictionary: '行长 => 行掌',
          replace: true,
        ),
      );
      await controller.setRate(1.5);
      await controller.setVolume(65);
      // Wait briefly for fire-and-forget playback pref persistence.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Simulate StoragePathResolver backup sanitization stripping only secrets.
      await (db.delete(db.appPreferencesTable)
            ..where((row) => row.key.equals(BookSpeechStore.profileKey)))
          .go();

      final restoredContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          audioPlaybackProvider.overrideWith(_QuietAudio.new),
          mediaReaderOpenerProvider.overrideWith(_Opener.new),
          systemSpeechProvider.overrideWithValue(synth),
          speechOutputProvider.overrideWithValue(() => output),
        ],
      );
      addTearDown(restoredContainer.dispose);

      final restoredCtrl = restoredContainer.read(ttsPlaybackProvider.notifier);
      final restoredProfile = await restoredCtrl.loadProfile();
      expect(restoredProfile.engine, SpeechEngine.system);
      expect(restoredProfile.apiKey, isEmpty);
      expect(restoredProfile.endpoint, isEmpty);
      expect(restoredProfile.systemVoice, 'Microsoft Voice Demo');
      expect(restoredProfile.dictionary, '行长 => 行掌');
      expect(restoredProfile.rate, 1.5);
      expect(restoredProfile.volume, 65.0);

      await _until(
        () =>
            restoredContainer.read(ttsPlaybackProvider).rate == 1.5 &&
            restoredContainer.read(ttsPlaybackProvider).volume == 65.0,
      );
      expect(restoredContainer.read(ttsPlaybackProvider).rate, 1.5);
      expect(restoredContainer.read(ttsPlaybackProvider).volume, 65.0);
    },
  );

  test('speechPositionProvider reports saved breakpoint only after TTS playback', () async {
    expect(await container.read(speechPositionProvider('甲').future), isNull);
    await controller.start(_entry('甲'), _beginning);
    await _until(() => output.opened.isNotEmpty);
    SpeechAnchor? anchor;
    for (var i = 0; i < 40; i++) {
      anchor = await container.read(speechPositionProvider('甲').future);
      if (anchor != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(anchor, _beginning);
    await controller.stop();
  });

  testWidgets(
    'ReaderFloatingAudioWidget renders floating TTS companion with controls, wheel volume, and Orb collapse',
    (tester) async {
      final localOutput = _Output();
      final localSynth = _Synth();
      final localStore = _MemorySpeechStore();
      final widgetContainer = ProviderContainer(
        overrides: [
          speechStoreProvider.overrideWithValue(localStore),
          audioPlaybackProvider.overrideWith(_QuietAudio.new),
          mediaReaderOpenerProvider.overrideWith(_Opener.new),
          systemSpeechProvider.overrideWithValue(localSynth),
          speechOutputProvider.overrideWithValue(() => localOutput),
        ],
      );
      addTearDown(() async {
        widgetContainer.dispose();
        await localOutput.dispose();
      });
      final localCtrl = widgetContainer.read(ttsPlaybackProvider.notifier);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: widgetContainer,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: SizedBox(
              width: 800,
              height: 600,
              child: ReaderFloatingAudioWidget(
                palette: ReaderWorkbenchPalette.forPreset(ReaderThemePreset.light),
                viewportSize: const Size(800, 600),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reader_floating_audio_root')), findsNothing);

      try {
        await localCtrl.start(_entry('甲'), _beginning);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_floating_audio_root')), findsOneWidget);
        expect(find.text('甲0。'), findsOneWidget);

        // Scroll down over the floating widget to lower TTS volume by 5%.
        final wheelCenter = tester.getCenter(
          find.byKey(const Key('reader_floating_audio_wheel_zone')),
        );
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(wheelCenter));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
        await tester.pump();
        expect(widgetContainer.read(ttsPlaybackProvider).volume, 95.0);
        expect(find.byKey(const Key('reader_audio_volume_badge')), findsOneWidget);

        // Collapse to Orb and expand back.
        await tester.tap(find.byKey(const Key('reader_audio_toggle_compact_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reader_audio_orb_btn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('reader_audio_orb_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reader_audio_play_pause_btn')), findsOneWidget);

        // Close button stops TTS playback and hides the floating companion.
        await tester.tap(find.byKey(const Key('reader_audio_close_btn')));
        await tester.pumpAndSettle();
        expect(widgetContainer.read(ttsPlaybackProvider).entry, isNull);
        expect(find.byKey(const Key('reader_floating_audio_root')), findsNothing);
      } finally {
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        await localCtrl.stop();
      }
    },
  );

  test(
    'OpenAI-compatible TTS discovery derives base URL, prioritizes TTS models, and falls back to preset voices',
    () => HttpOverrides.runWithHttpOverrides(() async {
      expect(
        SpeechRequest.deriveDiscoveryBase(
          'https://api.example.com/v1/audio/speech',
        ).toString(),
        'https://api.example.com/v1',
      );
      expect(
        SpeechRequest.deriveDiscoveryBase('https://api.example.com').toString(),
        'https://api.example.com/v1',
      );

      final sorted = SpeechRequest.parseDiscoveredModels({
        'data': [
          {'id': 'gpt-4o'},
          {'id': 'tts-1-hd'},
          {'id': 'kokoro-v1'},
        ],
      });
      expect(sorted.take(2), ['tts-1-hd', 'kokoro-v1']);
      expect(sorted.last, 'gpt-4o');

      String? seenAuth;
      var serveVoices = true;
      var unauthorized = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        seenAuth = req.headers.value(HttpHeaders.authorizationHeader);
        await req.drain<void>();
        if (unauthorized) {
          req.response.statusCode = HttpStatus.unauthorized;
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/models') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'data': [
                  {'id': 'chat-model'},
                  {'id': 'kokoro-tts'},
                ],
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/audio/voices' && serveVoices) {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'voices': [
                  {'id': 'af_bella'},
                  {'voice_id': 'zf_xiaoxiao'},
                ],
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final discovery = HttpBookSpeech(null);
      final endpoint = 'http://127.0.0.1:${server.port}/v1/audio/speech';

      final full = await discovery.discover(
        endpoint: endpoint,
        apiKey: 'sk-test-key',
      );
      expect(seenAuth, 'Bearer sk-test-key');
      expect(full.modelsFromServer, isTrue);
      expect(full.voicesFromServer, isTrue);
      expect(full.models, ['kokoro-tts', 'chat-model']);
      expect(full.voices, ['af_bella', 'zf_xiaoxiao']);

      serveVoices = false;
      final presetVoices = await discovery.discover(endpoint: endpoint);
      expect(presetVoices.modelsFromServer, isTrue);
      expect(presetVoices.voicesFromServer, isFalse);
      expect(presetVoices.voices, containsAll(['alloy', 'nova']));

      unauthorized = true;
      await expectLater(
        () => discovery.discover(endpoint: endpoint, apiKey: 'bad'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('HTTP 401 (127.0.0.1)'),
          ),
        ),
      );
    }, _DirectHttpOverrides()),
  );

  testWidgets(
    'Speech settings dialog fetches OpenAI models and voices and populates selectors',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final localStore = _MemorySpeechStore();
      final fakeDiscovery = _FakeDiscoveryService(
        const SpeechCatalog(
          models: ['kokoro-tts', 'tts-1-hd'],
          voices: ['zf_xiaoxiao', 'af_bella'],
          modelsFromServer: true,
          voicesFromServer: true,
        ),
      );
      final widgetContainer = ProviderContainer(
        overrides: [
          speechStoreProvider.overrideWithValue(localStore),
          systemSpeechProvider.overrideWithValue(synth),
          remoteSpeechDiscoveryProvider.overrideWithValue(fakeDiscovery),
          audioPlaybackProvider.overrideWith(_QuietAudio.new),
          speechOutputProvider.overrideWithValue(() => output),
        ],
      );
      addTearDown(widgetContainer.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: widgetContainer,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Builder(
              builder: (ctx) => Center(
                child: Button(
                  key: const Key('open_tts_settings_trigger'),
                  onPressed: () => showSpeechSettings(ctx),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_tts_settings_trigger')));
      await tester.pumpAndSettle();

      // Switch segmented engine to OpenAI / Fish HTTP.
      await tester.tap(find.text('OpenAI / Fish'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('tts_endpoint_input')),
        'https://speech.example/v1/audio/speech',
      );
      await tester.enterText(
        find.byKey(const Key('tts_apikey_input')),
        'sk-fetch-demo',
      );
      await tester.tap(find.byKey(const Key('tts_fetch_catalog_btn')));
      await tester.pumpAndSettle();

      expect(fakeDiscovery.lastEndpoint, 'https://speech.example/v1/audio/speech');
      expect(fakeDiscovery.lastApiKey, 'sk-fetch-demo');
      expect(find.textContaining('已拉取 2 个模型 · 2 个音色'), findsOneWidget);
      expect(find.text('kokoro-tts'), findsWidgets);
      expect(find.text('zf_xiaoxiao'), findsWidgets);

      await tester.tap(find.byKey(const Key('tts_settings_save_btn')));
      await tester.pumpAndSettle();
      final saved = await localStore.load();
      expect(saved.engine, SpeechEngine.openAi);
      expect(saved.model, 'kokoro-tts');
      expect(saved.voice, 'zf_xiaoxiao');
    },
  );

  test(
    'Fish Audio endpoint builds native /v1/tts payload, model header, and tolerates leftover OpenAI defaults',
    () {
      expect(
        SpeechRequest.isFishAudioEndpointString('https://api.fish.audio/v1/tts'),
        isTrue,
      );
      expect(
        SpeechRequest.isFishAudioEndpointString('http://127.0.0.1:8080/v1/tts'),
        isTrue,
      );
      expect(
        SpeechRequest.isFishAudioEndpointString(
          'https://api.example.com/v1/audio/speech',
        ),
        isFalse,
      );

      final explicit = SpeechRequest.build(
        const SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: 'https://api.fish.audio/v1/tts',
          model: 's3-pro',
          voice: '933563129e564b19a115bedd57b7406a',
          apiKey: 'fish-secret',
        ),
        '示例朗读正文。',
      );
      expect(explicit.uri.toString(), 'https://api.fish.audio/v1/tts');
      expect(explicit.headers['Authorization'], 'Bearer fish-secret');
      expect(explicit.headers['model'], 's3-pro');
      expect(jsonDecode(explicit.body!), {
        'text': '示例朗读正文。',
        'format': 'mp3',
        'reference_id': '933563129e564b19a115bedd57b7406a',
      });

      // Official host with root path and untouched OpenAI defaults normalizes
      // to /v1/tts and omits invalid tts-1 / alloy defaults cleanly.
      final fallback = SpeechRequest.build(
        const SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: 'https://api.fish.audio',
          model: 'tts-1',
          voice: 'alloy',
          apiKey: 'fish-secret',
        ),
        '默认音色测试。',
      );
      expect(fallback.uri.toString(), 'https://api.fish.audio/v1/tts');
      expect(fallback.headers.containsKey('model'), isFalse);
      expect(jsonDecode(fallback.body!), {
        'text': '默认音色测试。',
        'format': 'mp3',
      });

      // Self-hosted Fish Speech endpoint preserves custom reference_id.
      final selfHosted = SpeechRequest.build(
        const SpeechProfile(
          engine: SpeechEngine.openAi,
          endpoint: 'http://127.0.0.1:8080/v1/tts',
          model: 's2-pro',
          voice: 'alloy',
        ),
        '本地自建服务。',
      );
      expect(selfHosted.headers['model'], 's2-pro');
      expect(jsonDecode(selfHosted.body!), {
        'text': '本地自建服务。',
        'format': 'mp3',
        'reference_id': 'alloy',
      });
    },
  );

  test(
    'Fish Audio discovery merges personal + public /model voices, falls back to /v1/references/list, and surfaces HTTP error details',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var mode = 'cloud';
      server.listen((req) async {
        if (req.uri.path == '/v1/tts') {
          req.response
            ..statusCode = 422
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'detail': [
                  {
                    'loc': ['body', 'text'],
                    'msg': 'Field required',
                  },
                ],
              }),
            );
          await req.response.close();
          return;
        }
        if (mode == 'unauthorized') {
          req.response
            ..statusCode = HttpStatus.unauthorized
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'message': 'Invalid API key'}));
          await req.response.close();
          return;
        }
        if (mode == 'cloud' && req.uri.path == '/model') {
          final isSelf = req.uri.queryParameters['self_only'] == 'true';
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'items': isSelf
                    ? [
                        {
                          '_id': 'aaaa1111bbbb2222cccc3333dddd4444',
                          'type': 'tts',
                          'title': '旁白女声',
                        },
                        {
                          '_id': 'svc_ignored_001',
                          'type': 'svc',
                          'title': '非朗读模型',
                        },
                      ]
                    : [
                        {
                          '_id': 'aaaa1111bbbb2222cccc3333dddd4444',
                          'type': 'tts',
                          'title': '旁白女声',
                        },
                        {
                          '_id': 'eeee5555ffff6666aaaa7777bbbb8888',
                          'type': 'tts',
                          'title': '旁白女声',
                        },
                        {
                          '_id': '11112222333344445555666677778888',
                          'type': 'tts',
                          'title': '沉稳男声',
                        },
                      ],
              }),
            );
          await req.response.close();
          return;
        }
        if (mode == 'self_hosted' && req.uri.path == '/v1/references/list') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'reference_ids': ['local_narrator_a', 'local_narrator_b'],
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final client = HttpBookSpeech(null);
      final endpoint = 'http://127.0.0.1:${server.port}/v1/tts';

      final cloud = await client.discover(
        endpoint: endpoint,
        apiKey: 'fish-key',
      );
      expect(cloud.models, SpeechCatalog.fishAudioPresetModels);
      expect(cloud.modelsFromServer, isFalse);
      expect(cloud.voicesFromServer, isTrue);
      expect(cloud.voices, [
        'aaaa1111bbbb2222cccc3333dddd4444',
        'eeee5555ffff6666aaaa7777bbbb8888',
        '11112222333344445555666677778888',
      ]);
      expect(
        cloud.voiceLabels['aaaa1111bbbb2222cccc3333dddd4444'],
        '旁白女声 (aaaa11)',
      );
      expect(
        cloud.voiceLabels['eeee5555ffff6666aaaa7777bbbb8888'],
        '旁白女声 (eeee55)',
      );
      expect(
        cloud.voiceLabels['11112222333344445555666677778888'],
        '沉稳男声',
      );

      mode = 'self_hosted';
      final selfHosted = await client.discover(endpoint: endpoint);
      expect(selfHosted.voicesFromServer, isTrue);
      expect(selfHosted.voices, ['local_narrator_a', 'local_narrator_b']);

      mode = 'unauthorized';
      await expectLater(
        () => client.discover(endpoint: endpoint, apiKey: 'bad-key'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('HTTP 401 (127.0.0.1): Invalid API key'),
          ),
        ),
      );

      await expectLater(
        () => client.synthesize(
          '错误详情测试',
          SpeechProfile(
            engine: SpeechEngine.openAi,
            endpoint: endpoint,
            model: 's3-pro',
          ),
          SpeechCancellation(),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('HTTP 422 (127.0.0.1): text: Field required'),
          ),
        ),
      );
    }, _DirectHttpOverrides()),
  );

  testWidgets(
    'Speech settings dialog auto-detects Fish Audio endpoint, displays voice labels, and saves reference_id',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final localStore = _MemorySpeechStore();
      final fakeDiscovery = _FakeDiscoveryService(
        const SpeechCatalog(
          models: SpeechCatalog.fishAudioPresetModels,
          voices: [
            '933563129e564b19a115bedd57b7406a',
            '11112222333344445555666677778888',
          ],
          voiceLabels: {
            '933563129e564b19a115bedd57b7406a': '温柔旁白',
            '11112222333344445555666677778888': '沉稳解说',
          },
          modelsFromServer: false,
          voicesFromServer: true,
        ),
      );
      final widgetContainer = ProviderContainer(
        overrides: [
          speechStoreProvider.overrideWithValue(localStore),
          systemSpeechProvider.overrideWithValue(synth),
          remoteSpeechDiscoveryProvider.overrideWithValue(fakeDiscovery),
          audioPlaybackProvider.overrideWith(_QuietAudio.new),
          speechOutputProvider.overrideWithValue(() => output),
        ],
      );
      addTearDown(widgetContainer.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: widgetContainer,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Builder(
              builder: (ctx) => Center(
                child: Button(
                  key: const Key('open_fish_settings_trigger'),
                  onPressed: () => showSpeechSettings(ctx),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_fish_settings_trigger')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenAI / Fish'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('tts_endpoint_input')),
        'https://api.fish.audio/v1/tts',
      );
      await tester.pumpAndSettle();

      // Auto-detected protocol badge and Fish preset model swap immediately.
      expect(find.byKey(const Key('tts_protocol_badge')), findsOneWidget);
      expect(find.text('已自动识别：Fish Audio'), findsOneWidget);
      expect(find.text('s3-pro'), findsWidgets);

      await tester.enterText(
        find.byKey(const Key('tts_apikey_input')),
        'fish-demo-key',
      );
      await tester.tap(find.byKey(const Key('tts_fetch_catalog_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('已拉取 2 个音色'), findsOneWidget);
      expect(find.text('温柔旁白'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tts_settings_save_btn')));
      await tester.pumpAndSettle();

      final saved = await localStore.load();
      expect(saved.engine, SpeechEngine.openAi);
      expect(saved.endpoint, 'https://api.fish.audio/v1/tts');
      expect(saved.model, 's3-pro');
      expect(saved.voice, '933563129e564b19a115bedd57b7406a');
    },
  );

  test(
    'AudioPlaybackController hydrates saved music volume when appSettingsProvider resolves asynchronously',
    () async {
      final settingsRepo = container.read(settingsRepositoryProvider);
      await settingsRepo.saveSettings(
        const AppSettings(
          audioPlayerSettings: AudioPlayerSettings(volume: 42.0),
        ),
      );

      // Fresh cold container: audioPlaybackProvider is read immediately while
      // appSettingsProvider is still AsyncLoading.
      final coldContainer = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(coldContainer.dispose);

      // Access audioPlaybackProvider BEFORE appSettingsProvider resolves.
      final initialState = coldContainer.read(audioPlaybackProvider);
      expect(initialState.volume, 100.0);

      // Once appSettingsProvider finishes loading from SQLite, volume hydrates to 42.0.
      await coldContainer.read(appSettingsProvider.future);
      await _until(() => coldContainer.read(audioPlaybackProvider).volume == 42.0);
      expect(coldContainer.read(audioPlaybackProvider).volume, 42.0);

      // Changing volume persists to SQLite and survives another cold restart.
      await coldContainer.read(audioPlaybackProvider.notifier).setVolume(33.0);
      await _until(
        () =>
            coldContainer
                .read(appSettingsProvider)
                .asData
                ?.value
                .audioPlayerSettings
                .volume ==
            33.0,
      );

      final restartContainer = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(restartContainer.dispose);
      restartContainer.read(audioPlaybackProvider);
      await restartContainer.read(appSettingsProvider.future);
      await _until(
        () => restartContainer.read(audioPlaybackProvider).volume == 33.0,
      );
      expect(restartContainer.read(audioPlaybackProvider).volume, 33.0);
    },
  );

  test('tts_playback_controller keeps Clean Architecture boundary (zero data/ imports)', () {
    final source = File(
      'lib/application/book_reader/tts_playback_controller.dart',
    ).readAsStringSync();
    expect(
      RegExp(r"^\s*import\s+'[^']*data/", multiLine: true).hasMatch(source),
      isFalse,
    );
  });
}

const _beginning = (chapter: 0, block: 0, offset: 0);

Future<void> _until(bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Playback did not reach expected state');
}

MediaItemWithProgress _entry(String title) => MediaItemWithProgress(
  sourceRootPath: '',
  item: MediaItem(
    uuid: title,
    sourceUuid: 'books',
    mediaType: MediaType.book,
    subType: MediaSubType.txt,
    title: title,
    relativePath: 'book.txt',
    fileSize: 1,
    fileModifiedAt: DateTime.utc(2026),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  ),
);

class _QuietAudio extends AudioPlaybackController {
  @override
  AudioPlaybackState build() => const AudioPlaybackState();
  @override
  Future<void> pause() async {}
}

class _Opener extends MediaReaderOpener {
  const _Opener(super.ref);

  @override
  Future<ReflowBookHandle> openReflowBook(
    MediaItemWithProgress itemWithProgress, {
    TextEncoding? overrideTxtEncoding,
  }) async => _Book(itemWithProgress.item.title);
}

class _Book implements ReflowBookHandle {
  _Book(this.title);
  @override
  final String title;
  @override
  String? get author => null;
  @override
  String? get detectedEncoding => null;
  @override
  List<ReflowTocEntry> get toc => [];
  @override
  int get chapterCount => 2;
  @override
  List<int> get chapterWeights => [1, 1];
  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async =>
      ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: '$chapterIndex',
        blocks: [ReflowParagraphBlock(text: '$title$chapterIndex。')],
      );
  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) async => null;
  @override
  Future<void> close() async {}
}

class _Synth implements BookSpeechBackend {
  final requests = <String>[];
  Completer<Uint8List>? slow;
  SpeechCancellation? firstToken;
  @override
  Future<List<String>> voices() async => [];
  @override
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  ) async {
    requests.add(text);
    firstToken ??= token;
    if (text == '甲0。' && slow != null) return slow!.future;
    return Uint8List.fromList([1]);
  }
}

class _DirectHttpOverrides extends HttpOverrides {}

class _MemorySpeechStore implements BookSpeechStoreContract {
  SpeechProfile _profile = const SpeechProfile();
  final _positions = <String, List<int>>{};

  @override
  Future<SpeechProfile> load() async => _profile;

  @override
  Future<void> save(SpeechProfile value) async {
    _profile = value;
  }

  @override
  Future<void> savePlaybackPrefs({double? rate, double? volume}) async {
    _profile = _profile.copyWith(rate: rate, volume: volume);
  }

  @override
  Future<void> mark(String id, int chapter, int block, int offset) async {
    _positions[id] = [chapter, block, offset];
  }

  @override
  Future<List<int>?> position(String id) async => _positions[id];
}

class _FakeDiscoveryService implements RemoteSpeechDiscoveryService {
  _FakeDiscoveryService(this.catalog);
  final SpeechCatalog catalog;
  String? lastEndpoint;
  String? lastApiKey;

  @override
  Future<SpeechCatalog> discover({
    required String endpoint,
    String apiKey = '',
  }) async {
    lastEndpoint = endpoint;
    lastApiKey = apiKey;
    return catalog;
  }
}

class _FailingSynth implements BookSpeechBackend {
  @override
  Future<List<String>> voices() async => [];

  @override
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  ) async {
    throw StateError('HTTP 401 (speech.example)');
  }
}

class _Output implements BookSpeechOutput {
  final finished = StreamController<bool>.broadcast();
  final opened = <Uint8List>[];
  @override
  Stream<bool> get completed => finished.stream;
  @override
  Stream<String> get errors => const Stream.empty();
  @override
  Future<void> open(Uint8List bytes) async => opened.add(bytes);
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> dispose() => finished.close();
}
