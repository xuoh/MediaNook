import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/core/utils/video_episode_fractions.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/video_player_entities.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_timeline.dart';

Future<void> player(
  WidgetTester tester, {
  int current = 0,
  int count = 2,
}) async {
  tester.view.physicalSize = const Size(1200, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  final container = ProviderContainer(
    overrides: [appDatabaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);
  await container.read(appSettingsProvider.future);
  if (count == 60) {
    final repo = DriftReadingProgressRepository(db);
    await repo.saveChapterProgress(
      mediaItemUuid: 'series',
      chapterUuid: 'ch53',
      pageIndex: 53,
      totalPages: 60,
      scrollFraction: .6,
      progressRatio: .6,
    );
    await repo.saveChapterProgress(
      mediaItemUuid: 'series',
      chapterUuid: 'ch55',
      pageIndex: 55,
      totalPages: 60,
      scrollFraction: 1,
      progressRatio: 1,
    );
  }
  final now = DateTime.utc(2026);
  final entry = MediaItemWithProgress(
    item: MediaItem(
      uuid: 'series',
      sourceUuid: 'source',
      mediaType: MediaType.video,
      subType: MediaSubType.videoCollection,
      title: 'Series',
      relativePath: 'Series',
      fileSize: 1,
      fileModifiedAt: now,
      unitCount: count,
      createdAt: now,
      updatedAt: now,
    ),
    sourceRootPath: 'C:/MissingSampleMedia',
  );
  final list = List.generate(count, (i) {
    final n = i % 30 + 1;
    return VideoPlaylistItem(
      title: 'Chapter $i',
      relativePath: 'series/$i.mp4',
      chapterUuid: 'ch$i',
      season: 1 + i ~/ 30,
      episode: n,
      badge: 'S${1 + i ~/ 30}E$n',
    );
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: FluentApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: VideoPlayerPage(
          entry: entry,
          playlist: list,
          initialIndex: current,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets(
    'quick controls expose tips, dismiss on Escape and keep the saved presets',
    (tester) async {
      await player(tester);
      final speed = find.byKey(const Key('vp_quick_speed'));
      expect(find.byTooltip('倍速 1.0x'), findsOneWidget);
      expect(find.byTooltip('关闭弹幕 (D)'), findsOneWidget);
      expect(find.byTooltip('选集 (1/2)'), findsOneWidget);
      expect(find.text('字幕'), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(10, 10));
      await mouse.moveTo(tester.getCenter(speed));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('倍速 1.0x'), findsOneWidget);
      await mouse.moveTo(const Offset(110, 200));
      await tester.pumpAndSettle();
      await tester.tap(speed);
      await tester.pumpAndSettle();
      expect(find.text('播放速度'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('播放速度'), findsNothing);
      await tester.tap(speed);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(100, 140));
      await tester.pumpAndSettle();
      expect(find.text('播放速度'), findsNothing);
      await tester.tap(speed);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byTooltip('倍速 1.25x'), findsOneWidget);
      await tester.tap(find.byKey(const Key('vp_quick_danmaku')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('开启弹幕 (D)'), findsOneWidget);
      expect(find.byKey(const Key('vp_settings_danmaku')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pumpAndSettle();
      expect(find.byTooltip('关闭弹幕 (D)'), findsOneWidget);
      await mouse.removePointer();
      await close(tester);
    },
  );

  testWidgets(
    'volume flyout bridges the icon gap, supports vertical dragging and hides on leave',
    (tester) async {
      await player(tester);
      final volume = find.byKey(const Key('vp_quick_volume'));
      final slider = find.byKey(const Key('vp_volume_slider'));
      expect(slider, findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(10, 10));
      final trigger = tester.getCenter(volume);
      await mouse.moveTo(trigger);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(slider).vertical, isTrue);
      expect(tester.getBottomLeft(slider).dy, lessThan(trigger.dy));
      await mouse.moveTo(trigger - const Offset(0, 22));
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.moveTo(tester.getCenter(slider));
      await tester.pump(const Duration(milliseconds: 250));
      expect(slider, findsOneWidget);
      await mouse.down(tester.getCenter(slider));
      await mouse.moveBy(const Offset(0, 25));
      await mouse.up();
      await tester.pumpAndSettle();
      final saved = tester.widget<Slider>(slider).value;
      expect(saved, inExclusiveRange(0, 80));
      await mouse.moveTo(trigger);
      await mouse.down(trigger);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(slider).value, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(slider).value, closeTo(saved, .1));
      await mouse.moveTo(const Offset(100, 100));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(slider, findsNothing);
      await mouse.removePointer();
      await close(tester);
    },
  );

  testWidgets(
    'narrow player keeps all quick actions and the episode picker usable',
    (tester) async {
      await player(tester, count: 60, current: 55);
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_quick_episodes')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('vp_episode_55')).hitTestable(),
        findsOneWidget,
      );
      expect(find.byKey(const Key('vp_settings_speed')), findsNothing);
      await tester.tap(find.byKey(const Key('vp_episode_close')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(428, 240);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_quick_speed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_rate_1.0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_quick_episodes')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('vp_episode_55')).hitTestable(),
        findsOneWidget,
      );
      await close(tester);
    },
  );

  testWidgets(
    'portrait video keeps normal and mini controls inside the window',
    (tester) async {
      await player(tester);
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('video_player_pip_btn')));
      tester.view.physicalSize = const Size(320, 569);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  testWidgets(
    'timeline previews on hover, commits final coordinates once, and cancels without seeking',
    (tester) async {
      final commits = <double>[];
      var canceled = 0;
      final key = GlobalKey<VideoTimelineState>();
      await tester.pumpWidget(
        FluentApp(
          home: Center(
            child: SizedBox(
              width: 400,
              child: VideoTimeline(
                key: key,
                progress: .1,
                buffered: .2,
                duration: const Duration(seconds: 100),
                label: (d) => '${d.inSeconds} seconds',
                onPreview: (_) {},
                onCommit: commits.add,
                onCancel: () => canceled++,
              ),
            ),
          ),
        ),
      );
      final finder = find.byKey(const Key('vp_timeline'));
      final start = tester.getTopLeft(finder) + const Offset(0, 11);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: start);
      await mouse.moveTo(start + const Offset(80, 0));
      await tester.pump();
      expect(find.text('20 seconds'), findsOneWidget);
      await mouse.down(start + const Offset(80, 0));
      await tester.pump(const Duration(milliseconds: 450));
      await mouse.moveTo(start + const Offset(240, 0));
      await tester.pump();
      expect(find.text('60 seconds'), findsOneWidget);
      expect(commits, isEmpty);
      await mouse.moveTo(start + const Offset(320, 0));
      await mouse.up();
      expect(commits, [.8]);
      await mouse.down(start + const Offset(110, 0));
      key.currentState!.cancel();
      await mouse.up();
      await mouse.down(start + const Offset(120, 0));
      await mouse.cancel();
      expect(canceled, 2);
      expect(commits, [.8]);
      await mouse.removePointer();
      await tester.tapAt(start + const Offset(80, 0));
      expect(commits, [.8, .2]);
      await close(tester);
    },
  );

  testWidgets(
    'arrows step one second, repeat and honor modifiers without firing control shortcuts',
    (tester) async {
      await player(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      for (final key in [
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.keyF,
        LogicalKeyboardKey.arrowRight,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.byKey(const Key('vp_osd')), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.textContaining('+1 秒  ·  00:01'), findsOneWidget);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.textContaining('+1 秒  ·  00:02'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(find.textContaining('+30 秒  ·  00:32'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(find.textContaining('-1 秒  ·  00:31'), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets(
    'space and mouse hold use 3x temporarily and restore a non-default rate',
    (tester) async {
      await player(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('临时 3 倍速'), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.text('倍速 1.25x'), findsOneWidget);
      final pointer = await tester.startGesture(
        const Offset(360, 310),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('临时 3 倍速'), findsOneWidget);
      await pointer.up();
      await tester.pump();
      expect(find.text('倍速 1.25x'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.textContaining('临时 3 倍速'), findsNothing);
      await close(tester);
    },
  );

  testWidgets(
    'episode drawer locates current, switches seasons and searches titles or numbers',
    (tester) async {
      await player(tester, current: 54, count: 60);
      await tester.tap(find.byKey(const Key('vp_quick_episodes')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('vp_episode_54')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('已看完'), findsOneWidget);
      final layout = find.byKey(const Key('vp_episode_layout'));
      await tester.tap(layout);
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOneWidget);
      expect(
        find.byKey(const Key('vp_episode_54')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('第 1 季'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_episode_0')), findsOneWidget);
      final search = find.byKey(const Key('vp_episode_search'));
      await tester.enterText(search, '05');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_episode_4')), findsOneWidget);
      expect(find.byKey(const Key('vp_episode_34')), findsOneWidget);
      await tester.enterText(search, 'Chapter 54');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_episode_54')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(find.byKey(const Key('vp_osd')), findsNothing);
      await tester.enterText(search, 'not found');
      await tester.pump();
      expect(find.text('未找到符合条件的分集'), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets(
    'temporary rate cancels on focus loss or a canceled mouse gesture',
    (tester) async {
      await player(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('临时 3 倍速'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.textContaining('临时 3 倍速'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      final mouse = await tester.startGesture(
        const Offset(350, 320),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('临时 3 倍速'), findsOneWidget);
      await mouse.cancel();
      await tester.pump();
      expect(find.textContaining('临时 3 倍速'), findsNothing);
      await close(tester);
    },
  );

  testWidgets('immediate next waits for checkpoint and respects cancellation', (
    tester,
  ) async {
    final controller = EpisodeAutoAdvance();
    var advances = 0;
    final save = Completer<void>();
    Future<void> play() => controller.complete(
      save: () => save.future,
      canAdvance: () => true,
      showNotice: () => fail('No delay on explicit advance'),
      advance: () async {
        advances++;
      },
      immediate: true,
    );
    final pending = play();
    controller.cancel();
    save.complete();
    await pending;
    expect(advances, 0);
    await play();
    expect(advances, 1);
  });

  test(
    'next episode countdown follows media time and existing outro settings',
    () {
      int? seconds(int position, [int outro = 0]) => episodeCountdown(
        config: VideoSkipConfig(outroSeconds: outro),
        position: Duration(milliseconds: position),
        duration: const Duration(seconds: 100),
      );
      expect(seconds(89999), isNull);
      expect(seconds(90000), 10);
      expect(seconds(99999), 1);
      expect(seconds(100000), 0);
      expect(seconds(74500, 20), 6);
      expect(seconds(90000, 20), isNull);
    },
  );

  test('online episode fractions survive changing episodes and reset on history removal', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = DriftOnlineReadingProgressRepository(db);
    Future<void> save(String chapter, int pos) => repo.saveProgress(
      sourceUuid: 'src',
      workKey: 'work',
      mediaType: MediaType.video,
      chapterKey: chapter,
      durationMs: 100000,
      positionMs: pos,
      locatorJson: '{"positionMs":$pos}',
    );
    await save('chapter-a', 99000);
    await save('chapter-b', 42000);
    Future<Map<String, double>> read() async => VideoEpisodeFractions.read(
      (await repo.getProgress(sourceUuid: 'src', workKey: 'work'))?.locatorJson,
    );
    expect(await read(), {
      VideoEpisodeFractions.key('chapter-a'): .99,
      VideoEpisodeFractions.key('chapter-b'): .42,
    });
    await repo.clearProgress(sourceUuid: 'src', workKey: 'work');
    await save('chapter-b', 5000);
    expect(await read(), {VideoEpisodeFractions.key('chapter-b'): .05});
  });

  test(
    'playback error details strip addresses and sensitive request fields',
    () {
      final detail = VideoPlayerPage.errorDetails(
        'HTTP 403 https://example.invalid/stream?token=secret\nAuthorization: Bearer private',
      );
      expect(detail, contains('HTTP 403'));
      expect(detail, isNot(contains('secret')));
      expect(detail, isNot(contains('private')));
    },
  );
}
