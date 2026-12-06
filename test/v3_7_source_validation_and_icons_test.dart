import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/online/online_source_validator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/domain/datasources/online_source_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_source_manager_dialog.dart';
import 'package:media_nook/presentation/windows/theme/app_icons.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';

class _ValidationFakeOnlineService implements OnlineSourceService {
  _ValidationFakeOnlineService({
    this.onExplore,
    this.onSearch,
  });

  final Future<List<OnlineSearchResult>> Function(OnlineRuleSource source)?
      onExplore;
  final Future<List<OnlineSearchResult>> Function(
    OnlineRuleSource source,
    String query,
  )? onSearch;

  int exploreCalls = 0;
  int searchCalls = 0;

  @override
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  }) async {
    exploreCalls++;
    if (onExplore != null) return onExplore!(source);
    return const [];
  }

  @override
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  }) async {
    searchCalls++;
    if (onSearch != null) return onSearch!(source, query);
    return const [];
  }

  @override
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  }) async =>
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
      const OnlineBookChapterContent(title: 'Chapter 1', paragraphs: ['Text']);

  @override
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async =>
      const OnlineComicChapterPages(title: 'Ch 1', imageUrls: []);

  @override
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  }) async =>
      const OnlineResolvedStream(streamUrl: 'https://example.invalid/stream');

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
      null;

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

OnlineRuleSource _makeSource({
  required String uuid,
  required String name,
  required MediaType mediaType,
  String baseUrl = 'https://example.invalid',
  String searchUrl = 'https://example.invalid/search?q={{key}}',
  String exploreUrl = '',
  String jsLib = '',
  bool enabled = true,
}) {
  return OnlineRuleSource(
    uuid: uuid,
    name: name,
    mediaType: mediaType,
    baseUrl: baseUrl,
    enabled: enabled,
    jsLib: jsLib,
    searchUrl: searchUrl,
    exploreUrl: exploreUrl,
    searchRule: const OnlineListRule(list: '.item', title: '.t', url: 'a@href'),
  );
}

OnlineSearchResult _sampleHit(OnlineRuleSource src) => OnlineSearchResult(
      sourceUuid: src.uuid,
      sourceName: src.name,
      mediaType: src.mediaType,
      title: 'Sample Item',
      detailUrl: '${src.normalizedBaseUrl}/item/1',
    );

void main() {
  group('v3.7.0: Source Dropdown Media-Type Icons', () {
    testWidgets(
      'ModernDropdownPill reflects selected option icon on trigger pill and in menu rows',
      (tester) async {
        String selected = 'all';
        await tester.pumpWidget(
          FluentApp(
            home: StatefulBuilder(
              builder: (ctx, setState) => Center(
                child: ModernDropdownPill<String>(
                  key: const Key('test_dropdown'),
                  value: selected,
                  leadingIcon: AppIcons.globe,
                  onChanged: (v) => setState(() => selected = v),
                  options: const [
                    ModernOption(
                      value: 'all',
                      label: 'All Sources',
                      icon: AppIcons.globe,
                    ),
                    ModernOption(
                      value: 'audio',
                      label: 'Sample Audio Feed',
                      icon: AppIcons.audio,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // Initial trigger shows globe icon.
        expect(
          find.descendant(
            of: find.byKey(const Key('test_dropdown')),
            matching: find.byIcon(AppIcons.globe),
          ),
          findsOneWidget,
        );

        // Open menu and verify both icons render inside flyout.
        await tester.tap(find.byKey(const Key('test_dropdown')));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('modern_dropdown_menu')),
            matching: find.byIcon(AppIcons.globe),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('modern_dropdown_menu')),
            matching: find.byIcon(AppIcons.audio),
          ),
          findsOneWidget,
        );

        // Select audio option and verify trigger pill switches to audio icon.
        await tester.tap(find.text('Sample Audio Feed'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('test_dropdown')),
            matching: find.byIcon(AppIcons.audio),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'OnlineDiscoverPage source dropdown displays matching media-type icons for all 4 source types',
      (tester) async {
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
            onlineSourceServiceProvider.overrideWithValue(
              _ValidationFakeOnlineService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final repo = container.read(onlineSourceRepositoryProvider);
        await repo.upsertSource(
          _makeSource(
            uuid: 'src-book',
            name: 'Sample Book Source',
            mediaType: MediaType.book,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'src-comic',
            name: 'Sample Comic Source',
            mediaType: MediaType.comic,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'src-video',
            name: 'Sample Video Source',
            mediaType: MediaType.video,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'src-audio',
            name: 'Sample Audio Source',
            mediaType: MediaType.audio,
          ),
        );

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
        await tester.pumpAndSettle();

        final dropdown = find.byKey(const Key('online_source_selector_dropdown'));
        expect(dropdown, findsOneWidget);

        // Open source dropdown menu.
        await tester.tap(dropdown);
        await tester.pumpAndSettle();

        final menu = find.byKey(const Key('modern_dropdown_menu'));
        expect(menu, findsOneWidget);
        expect(
          find.descendant(of: menu, matching: find.byIcon(AppIcons.globe)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: menu,
            matching: find.byIcon(onlineMediaTypeIcon(MediaType.book)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: menu,
            matching: find.byIcon(onlineMediaTypeIcon(MediaType.comic)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: menu,
            matching: find.byIcon(onlineMediaTypeIcon(MediaType.video)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: menu,
            matching: find.byIcon(onlineMediaTypeIcon(MediaType.audio)),
          ),
          findsOneWidget,
        );

        // Selecting a comic source updates the pill's leading icon to comic icon.
        await tester.tap(find.text('Sample Comic Source'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: dropdown,
            matching: find.byIcon(onlineMediaTypeIcon(MediaType.comic)),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('v3.7.0: OnlineSourceValidator Engine', () {
    test('static checks fail fast without making any network calls', () async {
      final service = _ValidationFakeOnlineService();
      final validator = OnlineSourceValidator(
        service: service,
        enableJsSandbox: false,
      );

      final unconfigured = _makeSource(
        uuid: 'u1',
        name: 'Empty Rule',
        mediaType: MediaType.book,
        searchUrl: '',
        exploreUrl: '',
      );
      final r1 = await validator.checkSource(unconfigured);
      expect(r1.isInvalid, isTrue);
      expect(r1.failureKind, OnlineSourceCheckFailureKind.unconfiguredRule);

      final androidOnly = _makeSource(
        uuid: 'u2',
        name: 'Android Native Rule',
        mediaType: MediaType.book,
        jsLib: 'android.webkit.WebView.loadUrl("x")',
      );
      final r2 = await validator.checkSource(androidOnly);
      expect(r2.isInvalid, isTrue);
      expect(r2.failureKind, OnlineSourceCheckFailureKind.incompatibleNativeApi);

      final jsDisabled = _makeSource(
        uuid: 'u3',
        name: 'JS Sandbox Rule',
        mediaType: MediaType.comic,
        searchUrl: '@js:result',
      );
      final r3 = await validator.checkSource(jsDisabled);
      expect(r3.isInvalid, isTrue);
      expect(r3.failureKind, OnlineSourceCheckFailureKind.jsSandboxDisabled);

      expect(service.exploreCalls, 0);
      expect(service.searchCalls, 0);
    });

    test(
      'prefers exploreUrl when configured, falls back to bilingual search keywords for English-only sources, and fails fast on dead hosts',
      () async {
        final service = _ValidationFakeOnlineService(
          onExplore: (src) async {
            if (src.uuid == 'exp-ok') return [_sampleHit(src)];
            if (src.uuid == 'exp-dead-host') {
              throw StateError('SocketException: Failed host lookup');
            }
            if (src.uuid == 'exp-empty-search-ok') return const [];
            return const [];
          },
          onSearch: (src, kw) async {
            if (src.uuid == 'en-only') {
              return kw == 'the' ? [_sampleHit(src)] : const [];
            }
            if (src.uuid == 'exp-empty-search-ok') {
              return [_sampleHit(src)];
            }
            if (src.uuid == 'http-500') {
              throw StateError('HTTP 500 (https://broken.invalid/search)');
            }
            return const [];
          },
        );
        final validator = OnlineSourceValidator(service: service);

        // Explore-capable source succeeds in 1 call.
        final rExp = await validator.checkSource(
          _makeSource(
            uuid: 'exp-ok',
            name: 'Explore Source',
            mediaType: MediaType.video,
            exploreUrl: 'https://example.invalid/explore',
          ),
        );
        expect(rExp.isValid, isTrue);
        expect(rExp.probeMode, 'explore');
        expect(rExp.hitCount, 1);

        // English search-only source falls back from Chinese keywords to 'the'.
        final rEn = await validator.checkSource(
          _makeSource(
            uuid: 'en-only',
            name: 'English Archive Source',
            mediaType: MediaType.book,
          ),
        );
        expect(rEn.isValid, isTrue);
        expect(rEn.probeMode, 'search');

        // Explore empty -> falls back to search and succeeds.
        final rFallback = await validator.checkSource(
          _makeSource(
            uuid: 'exp-empty-search-ok',
            name: 'Fallback Source',
            mediaType: MediaType.comic,
            exploreUrl: 'https://example.invalid/explore',
          ),
        );
        expect(rFallback.isValid, isTrue);
        expect(rFallback.probeMode, 'search');

        // Dead host on explore aborts immediately without calling search.
        final beforeSearch = service.searchCalls;
        final rDead = await validator.checkSource(
          _makeSource(
            uuid: 'exp-dead-host',
            name: 'Dead Host Source',
            mediaType: MediaType.audio,
            exploreUrl: 'https://dead.invalid/explore',
          ),
        );
        expect(rDead.isInvalid, isTrue);
        expect(rDead.failureKind, OnlineSourceCheckFailureKind.networkOrRuleError);
        expect(service.searchCalls, beforeSearch);

        // HTTP 500 on search aborts immediately after 1 search call.
        final beforeHttp500 = service.searchCalls;
        final r500 = await validator.checkSource(
          _makeSource(
            uuid: 'http-500',
            name: 'Broken 500 Source',
            mediaType: MediaType.book,
          ),
        );
        expect(r500.isInvalid, isTrue);
        expect(r500.errorDetail, contains('HTTP 500'));
        expect(service.searchCalls, beforeHttp500 + 1);
      },
    );

    test('enforces per-source timeout and supports batch cancellation', () async {
      var cancelled = false;
      final service = _ValidationFakeOnlineService(
        onSearch: (src, _) async {
          if (src.uuid == 'slow') {
            await Future<void>.delayed(const Duration(milliseconds: 250));
            return [_sampleHit(src)];
          }
          if (src.uuid == 'cancel-trigger') {
            cancelled = true;
          }
          return [_sampleHit(src)];
        },
      );

      final timeoutValidator = OnlineSourceValidator(
        service: service,
        perSourceTimeout: const Duration(milliseconds: 40),
      );
      final rSlow = await timeoutValidator.checkSource(
        _makeSource(
          uuid: 'slow',
          name: 'Slow Source',
          mediaType: MediaType.book,
        ),
      );
      expect(rSlow.isInvalid, isTrue);
      expect(rSlow.failureKind, OnlineSourceCheckFailureKind.timeout);

      // Batch cancellation halts remaining queued sources cleanly.
      final completed = <String>[];
      final batchValidator = OnlineSourceValidator(service: service);
      await batchValidator.checkBatch(
        [
          _makeSource(
            uuid: 'cancel-trigger',
            name: 'First',
            mediaType: MediaType.book,
          ),
          _makeSource(
            uuid: 'should-not-run',
            name: 'Second',
            mediaType: MediaType.book,
          ),
        ],
        maxConcurrency: 1,
        isCancelled: () => cancelled,
        onSourceCompleted: (r) => completed.add(r.sourceUuid),
      );
      expect(completed, isEmpty);
    });
  });

  group('v3.7.0: Source Manager Check & One-Click Invalid Cleanup UI', () {
    testWidgets(
      'validates all sources, persists lastError, supports disabling & one-click removal of invalid sources',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final fakeService = _ValidationFakeOnlineService(
          onExplore: (src) async {
            if (src.uuid == 'ok-comic') return [_sampleHit(src)];
            return const [];
          },
          onSearch: (src, _) async {
            if (src.uuid == 'ok-book') return [_sampleHit(src)];
            if (src.uuid == 'bad-http') {
              throw StateError('HTTP 404 (https://broken.invalid/search)');
            }
            return const [];
          },
        );

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(fakeService),
          ],
        );
        addTearDown(container.dispose);

        final repo = container.read(onlineSourceRepositoryProvider);
        await repo.upsertSource(
          _makeSource(
            uuid: 'ok-book',
            name: 'Healthy Book Source',
            mediaType: MediaType.book,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'ok-comic',
            name: 'Healthy Comic Source',
            mediaType: MediaType.comic,
            exploreUrl: 'https://example.invalid/explore',
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'bad-http',
            name: 'Broken HTTP Source',
            mediaType: MediaType.video,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'bad-empty',
            name: 'Empty Results Source',
            mediaType: MediaType.audio,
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
                    key: const Key('open_mgr_btn'),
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

        await tester.tap(find.byKey(const Key('open_mgr_btn')));
        await tester.pumpAndSettle();

        // Click "检验源"
        final validateBtn = find.byKey(const Key('online_validate_sources_btn'));
        expect(validateBtn, findsOneWidget);
        await tester.tap(validateBtn);
        await tester.pumpAndSettle();

        // Verify valid/invalid per-source badges rendered.
        expect(
          find.byKey(const Key('online_source_badge_valid_ok-book')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('online_source_badge_valid_ok-comic')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('online_source_badge_invalid_bad-http')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('online_source_badge_invalid_bad-empty')),
          findsOneWidget,
        );

        // Verify lastError persisted in Drift repository.
        final badHttpRow = await repo.getByUuid('bad-http');
        final okBookRow = await repo.getByUuid('ok-book');
        expect(badHttpRow?.lastError, contains('HTTP 404'));
        expect(okBookRow?.lastError, isNull);

        // First test "仅停用失效源": disables only the 2 invalid sources.
        await tester.tap(
          find.byKey(const Key('online_disable_invalid_sources_btn')),
        );
        await tester.pumpAndSettle();
        expect((await repo.getByUuid('bad-http'))?.enabled, isFalse);
        expect((await repo.getByUuid('bad-empty'))?.enabled, isFalse);
        expect((await repo.getByUuid('ok-book'))?.enabled, isTrue);
        expect((await repo.getByUuid('ok-comic'))?.enabled, isTrue);

        // Now click "一键移除失效源 (2)" and confirm removal.
        await tester.tap(
          find.byKey(const Key('online_remove_invalid_sources_btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('online_remove_invalid_confirm_dialog')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('online_remove_invalid_confirm_btn')),
        );
        await tester.pumpAndSettle();

        // Invalid sources are soft-deleted while healthy sources remain intact.
        final remaining = await repo.getActiveSources();
        expect(remaining.map((s) => s.uuid).toSet(), {'ok-book', 'ok-comic'});

        // Drain auto-dismiss toast timer cleanly before test teardown.
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'validation UI renders cleanly in English locale with zero stray Chinese text',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final fakeService = _ValidationFakeOnlineService(
          onSearch: (src, _) async {
            if (src.uuid == 'en-ok') return [_sampleHit(src)];
            throw StateError('HTTP 403');
          },
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            onlineSourceServiceProvider.overrideWithValue(fakeService),
          ],
        );
        addTearDown(container.dispose);

        final repo = container.read(onlineSourceRepositoryProvider);
        await repo.upsertSource(
          _makeSource(
            uuid: 'en-ok',
            name: 'Valid Source',
            mediaType: MediaType.book,
          ),
        );
        await repo.upsertSource(
          _makeSource(
            uuid: 'en-bad',
            name: 'Invalid Source',
            mediaType: MediaType.comic,
          ),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Consumer(
                builder: (ctx, ref, _) => Center(
                  child: Button(
                    key: const Key('open_mgr_en'),
                    onPressed: () => showOnlineSourceManagerDialog(
                      context: ctx,
                      ref: ref,
                      autoStartValidation: true,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_mgr_en')));
        await tester.pumpAndSettle();

        // Auto-started validation should finish with English summary + buttons.
        expect(find.byKey(const Key('online_validate_banner')), findsOneWidget);
        expect(find.text('Remove Invalid (1)'), findsOneWidget);
        expect(find.text('Disable Invalid'), findsOneWidget);

        // Verify no Chinese characters leaked into English validation banner/dialog.
        final cjkRegex = RegExp(r'[\u4E00-\u9FFF]');
        for (final widget in tester.widgetList<Text>(find.byType(Text))) {
          final txt = widget.data ?? '';
          expect(cjkRegex.hasMatch(txt), isFalse, reason: 'Unexpected CJK: $txt');
        }
      },
    );
  });
}
