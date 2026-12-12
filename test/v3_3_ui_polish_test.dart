import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/library/home_dashboard_provider.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_mini_player_bar.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_now_playing_page.dart';
import 'package:media_nook/presentation/windows/pages/home/home_page.dart';
import 'package:media_nook/presentation/windows/pages/settings/settings_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/widgets/modern_ui.dart';

void main() {
  group('v3.3.0 UI Polish, Unified Controls & Player Settings Tests', () {
    testWidgets(
      'ModernDropdownPill hugs compact option widths instead of stretching to 360px',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var value = 'zh';
        await tester.pumpWidget(
          FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ModernDropdownPill<String>(
                  value: value,
                  compact: true,
                  onChanged: (v) => value = v,
                  options: const [
                    ModernOption(value: 'system', label: '跟随系统'),
                    ModernOption(value: 'zh', label: '简体中文'),
                    ModernOption(value: 'en', label: 'English'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('简体中文'));
        await tester.pumpAndSettle();

        final menuFinder = find.byKey(const Key('modern_dropdown_menu'));
        expect(menuFinder, findsOneWidget);
        final menuSize = tester.getSize(menuFinder);
        // Should remain sleek and compact instead of stretching to 360px.
        expect(menuSize.width, greaterThanOrEqualTo(116));
        expect(menuSize.width, lessThan(200));

        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(value, 'en');
      },
    );

    testWidgets(
      'showModernToast pins close button cleanly to the right edge (never floating in center)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (ctx) => Center(
                child: ModernPillButton(
                  label: 'TRIGGER_TOAST',
                  onPressed: () => showModernToast(
                    ctx,
                    title: '加入播放队列',
                    message: '已加入播放队列',
                    severity: ModernToastSeverity.success,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('TRIGGER_TOAST'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));

        final cardFinder = find.byKey(const Key('modern_toast_card'));
        final closeFinder = find.byKey(const Key('modern_toast_close_button'));
        expect(cardFinder, findsOneWidget);
        expect(closeFinder, findsOneWidget);

        final cardRect = tester.getRect(cardFinder);
        final closeRect = tester.getRect(closeFinder);

        // Close button must sit right beside the card's trailing edge (10px pad + 1px border).
        expect(cardRect.right - closeRect.right, lessThanOrEqualTo(14.0));
        expect(closeRect.center.dx, greaterThan(cardRect.center.dx + 40));

        await tester.tap(closeFinder);
        await tester.pumpAndSettle();
        expect(cardFinder, findsNothing);

        // Ensure auto-dismiss timer was cleanly cancelled on tap.
        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'SettingsPage uses interactive cover cache slider, unified storage buttons, and moves auto-play-next to player',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        late Directory tempDir;
        late StoragePathResolver resolver;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('mn_v33_set_');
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
          ],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SettingsPage(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('媒体库'), findsNothing);
        expect(find.text('自动监听媒体源目录变动'), findsNothing);

        // Video settings are grouped under their own tab.
        await tester.tap(find.text('视频播放'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('默认使用内置视频播放器'), findsOneWidget);
        expect(find.text('字幕与弹幕'), findsOneWidget);
        expect(find.text('剧集播完自动连播下一集'), findsNothing);

        // Storage tab: interactive cover cache slider & unified subtle buttons.
        await tester.tap(find.text('存储与同步'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final sliderFinder =
            find.byKey(const Key('settings_cover_cache_limit_slider'));
        expect(sliderFinder, findsOneWidget);
        expect(
          find.byKey(const Key('settings_cover_cache_limit_badge')),
          findsOneWidget,
        );

        // Verify all ModernPillButton instances in Storage section avoid mixed primary/ghost variants.
        final storageButtons = tester
            .widgetList<ModernPillButton>(find.byType(ModernPillButton))
            .toList();
        expect(storageButtons, isNotEmpty);
        for (final btn in storageButtons) {
          expect(
            btn.variant,
            isIn([ModernButtonVariant.subtle, ModernButtonVariant.subtleDanger]),
          );
        }

        // Slide toward left to set a finite MB cache cap and confirm persistence.
        final sliderRect = tester.getRect(sliderFinder);
        await tester.runAsync(() async {
          await tester.tapAt(
            Offset(
              sliderRect.left + sliderRect.width * 0.22,
              sliderRect.center.dy,
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final updatedMb =
            container.read(appSettingsProvider).asData?.value.coverCacheMaxSizeMb;
        expect(updatedMb, isNotNull);
        expect(updatedMb!, greaterThan(0));
        final clean = find.text('清理在线缓存');
        await tester.ensureVisible(clean);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(clean);
          await Future<void>.delayed(const Duration(milliseconds: 120));
        });
        await tester.pumpAndSettle();
        final confirm = find.byKey(const Key('confirm_cache_clear'));
        expect(tester.widget<ModernPillButton>(confirm).onPressed, isNull);
        await tester.tap(find.byKey(const Key('clear_cache_video')));
        await tester.pumpAndSettle();
        expect(tester.widget<ModernPillButton>(confirm).onPressed, isNotNull);
        await tester.tap(find.text('取消').last);
        await tester.pumpAndSettle();
        expect(confirm, findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'VideoPlayerPage redesigned Settings drawer hosts auto-play-next toggle & aspect ratio selector',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        final now = DateTime.utc(2026, 2, 1);
        final entry = MediaItemWithProgress(
          item: MediaItem(
            uuid: 'vid-v33-1',
            sourceUuid: 'src-v33',
            mediaType: MediaType.video,
            subType: MediaSubType.videoCollection,
            title: 'SeriesBeta',
            relativePath: 'SeriesBeta',
            fileSize: 1024 * 1024 * 120,
            fileModifiedAt: now,
            unitCount: 2,
            createdAt: now,
            updatedAt: now,
          ),
          sourceRootPath: 'C:/SampleVideos',
        );
        const playlist = [
          VideoPlaylistItem(
            title: '第01集 初遇',
            relativePath: 'SeriesBeta/E01.mkv',
            chapterUuid: 'ep-1',
            badge: 'E01',
          ),
          VideoPlaylistItem(
            title: '第02集 同行',
            relativePath: 'SeriesBeta/E02.mkv',
            chapterUuid: 'ep-2',
            badge: 'E02',
          ),
        ];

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

        // Open redesigned Settings center inside player.
        final settingsBtn = find.byKey(const Key('video_player_settings_btn'));
        expect(settingsBtn, findsOneWidget);
        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();

        expect(find.text('播放设置'), findsOneWidget);
        expect(find.text('剧集播完自动连播下一集'), findsOneWidget);
        expect(find.text('画面比例'), findsOneWidget);

        // Toggle auto-play-next inside VideoPlayerPage and confirm persistence.
        final autoNextToggle =
            find.byKey(const Key('video_player_auto_play_next_toggle'));
        expect(autoNextToggle, findsOneWidget);
        expect(
          container
              .read(appSettingsProvider)
              .asData
              ?.value
              .videoPlayerSettings
              .autoPlayNextEpisode,
          isTrue,
        );

        await tester.tap(autoNextToggle);
        await tester.pumpAndSettle();
        expect(
          container
              .read(appSettingsProvider)
              .asData
              ?.value
              .videoPlayerSettings
              .autoPlayNextEpisode,
          isFalse,
        );

        // Select 16:9 aspect ratio inside settings card.
        final aspect169 = find.text('16:9');
        await tester.ensureVisible(aspect169);
        await tester.pumpAndSettle();
        await tester.tap(aspect169);
        await tester.pumpAndSettle();
        expect(
          container
              .read(appSettingsProvider)
              .asData
              ?.value
              .videoPlayerSettings
              .aspectRatioMode,
          '16:9',
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'AudioMiniPlayerBar renders spacious controls without overflow and expands progress track + thumb circle on hover',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1240, 240));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        await tester.runAsync(() async {
          await container.read(audioPlaybackProvider.notifier).playTrackList(
            const [
              AudioQueueTrack(
                mediaItemUuid: 'audio-v33-1',
                sourceRootPath: '',
                relativePath: '',
                title: '示例迷你播放条曲目',
                artist: '示例艺术家',
                albumTitle: '示例专辑',
                trackNumber: 1,
                durationSec: 240,
              ),
            ],
          );
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Align(
                alignment: Alignment.bottomCenter,
                child: AudioMiniPlayerBar(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final scrubberFinder =
            find.byKey(const Key('mini_player_progress_scrubber'));
        final trackFinder = find.byKey(const Key('mini_player_progress_track'));
        final thumbFinder = find.byKey(const Key('mini_player_progress_thumb'));
        expect(scrubberFinder, findsOneWidget);
        expect(trackFinder, findsOneWidget);
        expect(thumbFinder, findsOneWidget);

        // Before hover: thin 3px track and hidden (scale 0) circular thumb.
        expect(tester.getSize(trackFinder).height, closeTo(3.0, 0.2));
        expect(
          tester.widget<AnimatedScale>(thumbFinder).scale,
          closeTo(0.0, 0.01),
        );

        // Hover over the top scrubber: track rises to 6.5px and thumb circle appears at scale 1.0.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(scrubberFinder));
        await tester.pumpAndSettle();

        expect(tester.getSize(trackFinder).height, closeTo(6.5, 0.2));
        expect(
          tester.widget<AnimatedScale>(thumbFinder).scale,
          closeTo(1.0, 0.01),
        );

        // Also verify narrower desktop width (920px) stays overflow-free.
        await tester.binding.setSurfaceSize(const Size(920, 240));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'HomePage Continue shelf supports horizontal arrow buttons, mouse drag scrolling, and View More navigation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime.utc(2026, 3, 1);
        final items = List.generate(
          6,
          (i) => MediaItemWithProgress(
            sourceRootPath: 'C:/SampleLibrary',
            item: MediaItem(
              uuid: 'home-cont-$i',
              sourceUuid: 'src-home',
              mediaType: MediaType.book,
              subType: MediaSubType.epub,
              title: '示例续读作品 #${i + 1}',
              relativePath: 'book_$i.epub',
              fileSize: 2048,
              fileModifiedAt: now,
              lastOpenedAt: now.subtract(Duration(minutes: i)),
              createdAt: now,
              updatedAt: now,
            ),
          ),
        );

        final dashboard = HomeDashboardData(
          bookCount: items.length,
          comicCount: 0,
          videoCount: 0,
          audioCount: 0,
          recentlyAdded: items,
          recentlyRead: items,
          allItems: items,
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

        var navigatedToRecent = false;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomePage(
                onNavigateToBooks: () {},
                onNavigateToComics: () {},
                onNavigateToVideos: () {},
                onNavigateToAudios: () {},
                onNavigateToRecent: () => navigatedToRecent = true,
                onNavigateToSources: () {},
                onOpenItem: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // View More button navigates to Recent page.
        final viewMoreBtn = find.byKey(const Key('home_continue_view_more'));
        expect(viewMoreBtn, findsOneWidget);
        await tester.tap(viewMoreBtn);
        await tester.pumpAndSettle();
        expect(navigatedToRecent, isTrue);

        // Right scroll arrow is visible initially; left arrow is hidden at offset 0.
        final rightArrow = find.byKey(const Key('home_continue_scroll_right'));
        final leftArrow = find.byKey(const Key('home_continue_scroll_left'));
        expect(rightArrow, findsOneWidget);
        expect(leftArrow, findsNothing);

        final listFinder = find.byKey(const Key('home_continue_list'));
        final initialOffset =
            tester.widget<ListView>(listFinder).controller!.offset;
        expect(initialOffset, closeTo(0.0, 0.5));

        // Tap right arrow -> scrolls smoothly right and reveals left arrow.
        await tester.tap(rightArrow);
        await tester.pumpAndSettle();
        final afterRight =
            tester.widget<ListView>(listFinder).controller!.offset;
        expect(afterRight, greaterThan(200.0));
        expect(leftArrow, findsOneWidget);

        // Tap left arrow -> scrolls back toward start.
        await tester.tap(leftArrow);
        await tester.pumpAndSettle();
        final afterLeft =
            tester.widget<ListView>(listFinder).controller!.offset;
        expect(afterLeft, lessThan(afterRight));

        // Direct mouse drag horizontally also scrolls the strip.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        final dragStart = tester.getCenter(listFinder);
        await mouse.down(dragStart);
        await tester.pump();
        for (var step = 0; step < 6; step++) {
          await mouse.moveBy(const Offset(-45, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await mouse.up();
        await tester.pumpAndSettle();
        expect(
          tester.widget<ListView>(listFinder).controller!.offset,
          greaterThan(50.0),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'AudioMiniPlayerBar and AudioNowPlayingPage fully localize all controls & labels when locale is English',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await tester.runAsync(() => container.read(appSettingsProvider.future));

        await tester.runAsync(() async {
          await container.read(audioPlaybackProvider.notifier).playTrackList(
            const [
              AudioQueueTrack(
                mediaItemUuid: 'audio-en-1',
                sourceRootPath: '',
                relativePath: '',
                title: 'Sample Track EN',
                trackNumber: 1,
                durationSec: 180,
              ),
            ],
          );
        });

        // 1. Mini-player bar under English locale
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Align(
                alignment: Alignment.bottomCenter,
                child: AudioMiniPlayerBar(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Local Audio'), findsOneWidget);
        expect(find.byTooltip('Rewind 15s'), findsOneWidget);
        expect(find.byTooltip('Forward 30s'), findsOneWidget);
        expect(find.byTooltip('Previous Track'), findsOneWidget);
        expect(find.byTooltip('Next Track'), findsOneWidget);
        expect(find.byTooltip('Repeat All'), findsOneWidget);
        expect(find.byTooltip('Shuffle (Off)'), findsOneWidget);
        expect(find.byTooltip('Mute'), findsOneWidget);
        expect(find.byTooltip('Lyrics & Now Playing'), findsOneWidget);
        expect(find.byTooltip('Queue (1)'), findsOneWidget);
        expect(find.byTooltip('Stop and close mini-player'), findsOneWidget);

        // Zero Chinese leakage on English mini-player
        expect(find.byTooltip('快退 15 秒'), findsNothing);
        expect(find.byTooltip('列表循环'), findsNothing);
        expect(find.text('本地音频'), findsNothing);

        // 2. Now Playing page under English locale
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FluentApp(
              locale: Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AudioNowPlayingPage(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.text('Playback Speed · 1.0x'), findsOneWidget);
        expect(find.text('Sleep Timer'), findsOneWidget);
        expect(find.text('Off'), findsOneWidget);
        expect(find.text('15 min'), findsOneWidget);
        expect(find.text('End of Track'), findsOneWidget);
        expect(find.text('Lyrics'), findsOneWidget);
        expect(find.text('Queue (1)'), findsOneWidget);
        expect(
          find.text('No lyrics file or embedded lyrics found'),
          findsOneWidget,
        );
        expect(find.byTooltip('Rewind 15s'), findsOneWidget);
        expect(find.byTooltip('Repeat All'), findsOneWidget);

        // Zero Chinese leakage on English Now Playing page
        expect(find.text('定时关闭'), findsNothing);
        expect(find.text('播完本曲'), findsNothing);
        expect(find.text('播放队列 (1)'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
