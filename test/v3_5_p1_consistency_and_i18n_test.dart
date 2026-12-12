import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:media_nook/application/library/home_dashboard_provider.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/presentation/windows/pages/home/home_page.dart';
import 'package:media_nook/presentation/windows/pages/home/recent_page.dart';
import 'package:media_nook/presentation/windows/pages/online/online_discover_page.dart';
import 'package:media_nook/presentation/windows/pages/settings/settings_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/theme/app_theme.dart';
import 'package:media_nook/presentation/windows/widgets/command_palette_dialog.dart';
import 'package:media_nook/presentation/windows/widgets/desktop_horizontal_scroll.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';

final _cjkRegex = RegExp(r'[\u4e00-\u9fff]');

List<String> _findStrayChineseTexts(WidgetTester tester) {
  final hits = <String>[];
  for (final element in find.byType(Text).evaluate()) {
    final widget = element.widget as Text;
    final raw = widget.data ?? widget.textSpan?.toPlainText() ?? '';
    if (_cjkRegex.hasMatch(raw)) {
      hits.add(raw);
    }
  }
  return hits;
}

MediaItemWithProgress _sampleItem({
  required String id,
  required MediaType type,
  required MediaSubType subType,
  required String title,
  required DateTime createdAt,
  DateTime? lastOpenedAt,
}) {
  return MediaItemWithProgress(
    sourceRootPath: 'C:/SampleLibrary',
    item: MediaItem(
      uuid: id,
      sourceUuid: 'src-sample',
      mediaType: type,
      subType: subType,
      title: title,
      relativePath: '$id.bin',
      fileSize: 4096,
      fileModifiedAt: createdAt,
      lastOpenedAt: lastOpenedAt,
      createdAt: createdAt,
      updatedAt: createdAt,
    ),
  );
}

void main() {
  group('v3.5.0 P1: Desktop Horizontal Scroll, Recently Added, Tokens & Full i18n', () {
    testWidgets(
      'DesktopHorizontalScrollView supports arrow buttons, dark surface mode, and mouse-drag scrolling',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(640, 240));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          FluentApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Center(
              child: DesktopHorizontalScrollView.builder(
                height: 120,
                darkSurface: true,
                minStep: 220,
                scrollKey: const Key('test_hscroll_list'),
                leftArrowKey: const Key('test_hscroll_left'),
                rightArrowKey: const Key('test_hscroll_right'),
                itemCount: 10,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => Container(
                  width: 160,
                  height: 100,
                  alignment: Alignment.center,
                  color: const Color(0xFF222836),
                  child: Text('Card $i'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('test_hscroll_right')), findsOneWidget);
        expect(find.byKey(const Key('test_hscroll_left')), findsNothing);

        await tester.tap(find.byKey(const Key('test_hscroll_right')));
        await tester.pumpAndSettle();

        final listFinder = find.byKey(const Key('test_hscroll_list'));
        final afterClick =
            tester.widget<ListView>(listFinder).controller!.offset;
        expect(afterClick, greaterThan(150.0));
        expect(find.byKey(const Key('test_hscroll_left')), findsOneWidget);

        // Mouse drag horizontally moves the offset further.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.down(tester.getCenter(listFinder));
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          await mouse.moveBy(const Offset(-40, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await mouse.up();
        await tester.pumpAndSettle();

        final afterDrag =
            tester.widget<ListView>(listFinder).controller!.offset;
        expect(afterDrag, greaterThan(afterClick + 50.0));
      },
    );

    testWidgets(
      'Home Recently Added View More routes to RecentPage Recently Added tab (and falls back to newest item media type including Audio)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final base = DateTime.utc(2026, 4, 1);
        final books = List.generate(
          4,
          (i) => _sampleItem(
            id: 'bk-$i',
            type: MediaType.book,
            subType: MediaSubType.epub,
            title: 'Alpha Book ${i + 1}',
            createdAt: base.add(Duration(minutes: i)),
          ),
        );
        final newestAudio = _sampleItem(
          id: 'aud-latest',
          type: MediaType.audio,
          subType: MediaSubType.audioAlbum,
          title: 'Delta Album Latest',
          createdAt: base.add(const Duration(hours: 2)),
        );
        final all = [newestAudio, ...books.reversed];
        final dashboard = HomeDashboardData(
          bookCount: books.length,
          comicCount: 0,
          videoCount: 0,
          audioCount: 1,
          recentlyAdded: all,
          allRecentlyAdded: all,
          recentlyRead: const [],
          allItems: all,
        );

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            homeDashboardProvider.overrideWithValue(AsyncData(dashboard)),
          ],
        );
        addTearDown(container.dispose);

        // 1. With onNavigateToRecentAdded wired -> triggers dedicated callback.
        var wentToRecentAdded = false;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomePage(
                onNavigateToBooks: () {},
                onNavigateToComics: () {},
                onNavigateToVideos: () {},
                onNavigateToAudios: () {},
                onNavigateToRecentAdded: () => wentToRecentAdded = true,
                onNavigateToSources: () {},
                onOpenItem: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('home_recent_added_view_more')));
        await tester.pumpAndSettle();
        expect(wentToRecentAdded, isTrue);

        // 2. Without onNavigateToRecentAdded -> falls back to newest item's media type (Audio), NOT largest library (Books).
        var wentToBooks = false;
        var wentToAudios = false;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomePage(
                onNavigateToBooks: () => wentToBooks = true,
                onNavigateToComics: () {},
                onNavigateToVideos: () {},
                onNavigateToAudios: () => wentToAudios = true,
                onNavigateToSources: () {},
                onOpenItem: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('home_recent_added_view_more')));
        await tester.pumpAndSettle();
        expect(wentToAudios, isTrue);
        expect(wentToBooks, isFalse);

        // 3. RecentPage in Recently Added scope displays all media types and filters cleanly.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: RecentPage(
                initialScope: RecentPageScope.recentlyAdded,
                onOpenItem: (_) {},
                onGoToHome: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('recent_added_grid')), findsOneWidget);
        expect(find.text('Delta Album Latest'), findsOneWidget);
        expect(find.text('Alpha Book 4'), findsOneWidget);

        // Filter to Audio only -> books hidden, audio remains.
        await tester.tap(find.text('Audio (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Delta Album Latest'), findsOneWidget);
        expect(find.text('Alpha Book 4'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'AppPalette accent tokens stay faithful to non-blue Windows system accent colors in dark & light themes',
      (tester) async {
        late AppPalette lightPalette;
        late AppPalette darkPalette;

        final greenAccent = AccentColor.swatch(const <String, Color>{
          'darkest': Color(0xFF065F46),
          'darker': Color(0xFF047857),
          'dark': Color(0xFF059669),
          'normal': Color(0xFF10B981),
          'light': Color(0xFF34D399),
          'lighter': Color(0xFF6EE7B7),
          'lightest': Color(0xFFA7F3D0),
        });

        await tester.pumpWidget(
          FluentApp(
            themeMode: ThemeMode.light,
            theme: FluentThemeData(
              brightness: Brightness.light,
              accentColor: greenAccent,
            ),
            home: Builder(
              builder: (ctx) {
                lightPalette = ctx.palette;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        await tester.pump();

        await tester.pumpWidget(
          FluentApp(
            themeMode: ThemeMode.dark,
            darkTheme: FluentThemeData(
              brightness: Brightness.dark,
              accentColor: greenAccent,
            ),
            home: Builder(
              builder: (ctx) {
                darkPalette = ctx.palette;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        await tester.pump();

        // Green channel must stay dominant over blue across all accent tokens.
        expect(lightPalette.accent.g, greaterThan(lightPalette.accent.b));
        expect(darkPalette.accent.g, greaterThan(darkPalette.accent.b));
        expect(
          lightPalette.accentOnDark.g,
          greaterThan(lightPalette.accentOnDark.b),
        );
        expect(
          darkPalette.accentGlowOnDark.g,
          greaterThan(darkPalette.accentGlowOnDark.b),
        );
      },
    );

    testWidgets(
      'VideoPlayerPage error overlay uses ModernPillButton (zero legacy FilledButton/Button) and Settings/Video/Online/CommandPalette have zero stray Chinese in English locale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 840));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        late Directory tempDir;
        late StoragePathResolver resolver;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('mn_v35_p1_');
          resolver = await StoragePathResolver.initializeForTesting(
            executableDir: p.join(tempDir.path, 'app'),
            defaultDataDir: p.join(tempDir.path, 'data'),
          );
        });
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            storageModeServiceProvider.overrideWithValue(resolver),
            coverStorageProvider.overrideWithValue(resolver),
            coverCacheSizeBytesProvider.overrideWith((_) async => 0),
            onlineSourcesStreamProvider(null).overrideWith(
              (ref) => Stream.value(const <OnlineRuleSource>[]),
            ),
          ],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        // 1. SettingsPage (Library & Media category) in English -> zero stray Chinese.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final l10nEn = await AppLocalizations.delegate.load(const Locale('en'));
        await tester.tap(find.text(l10nEn.settingsTabOnline));
        await tester.pumpAndSettle();
        expect(_findStrayChineseTexts(tester), isEmpty);
        expect(
          find.text(l10nEn.stOnlineJsSandboxTitle),
          findsOneWidget,
        );

        // 2. OnlineDiscoverPage in English -> zero stray Chinese.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: OnlineDiscoverPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(_findStrayChineseTexts(tester), isEmpty);
        expect(find.text(l10nEn.odEmptyFirstSourceTitle), findsOneWidget);

        // 3. VideoPlayerPage (Settings Center tabs + missing-file error overlay) in English -> zero legacy FilledButton/Button & zero stray Chinese.
        final now = DateTime.utc(2026, 4, 1);
        final videoEntry = _sampleItem(
          id: 'vid-err-1',
          type: MediaType.video,
          subType: MediaSubType.videoCollection,
          title: 'Gamma Series',
          createdAt: now,
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: VideoPlayerPage(
                entry: videoEntry,
                playlist: const [
                  VideoPlaylistItem(
                    title: 'Episode 1',
                    relativePath: 'non_existent_ep1.mp4',
                  ),
                  VideoPlaylistItem(
                    title: 'Episode 2',
                    relativePath: 'non_existent_ep2.mp4',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open Settings Center drawer and verify English localization across Settings & Episodes tabs.
        await tester.tap(find.byKey(const Key('video_player_settings_btn')));
        await tester.pumpAndSettle();
        expect(find.text(l10nEn.vpDrawerSettingsTitle), findsOneWidget);
        expect(find.text(l10nEn.vpAutoNextTitle), findsOneWidget);
        expect(_findStrayChineseTexts(tester), isEmpty);

        // Open Episodes drawer and tap Episode 2 to trigger missing-file error overlay.
        await tester.tap(find.text(l10nEn.vpEpisodesLabelCount(1, 2)));
        await tester.pumpAndSettle();
        expect(_findStrayChineseTexts(tester), isEmpty);

        await tester.tap(find.text('Episode 2'));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(Button), findsNothing);
        expect(find.byKey(const Key('video_playback_retry_btn')), findsOneWidget);
        expect(find.byKey(const Key('vp_failure_folder')), findsOneWidget);
        await tester.tap(find.byKey(const Key('vp_failure_details')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('vp_diagnostic_text')), findsOneWidget);
        expect(_findStrayChineseTexts(tester), isEmpty);

        // 4. CommandPaletteDialog in English -> zero stray Chinese.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (ctx) => Center(
                  child: ModernPillButton(
                    label: 'OPEN_PALETTE',
                    onPressed: () => showCommandPalette(
                      context: ctx,
                      items: [videoEntry],
                      collections: const [],
                      actions: const [],
                      onOpenItem: (_) {},
                      onOpenCollection: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OPEN_PALETTE'));
        await tester.pumpAndSettle();

        expect(find.text(l10nEn.cpSubTypeVideoCollection), findsOneWidget);
        expect(find.text(l10nEn.cpHintSwitchTab), findsOneWidget);
        expect(_findStrayChineseTexts(tester), isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
}
