import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/desktop_host_service.dart';
import 'package:media_nook/presentation/windows/shell/detached_window_host.dart';
import 'package:path/path.dart' as p;

void main() {
  group('v5.0 M4: Multi-Window Detached Reader/Player & Role Window Persistence', () {
    test('DetachedWindowLaunchSpec round-trips CLI args for reader, player, and split sides', () {
      const splitLeft = DetachedWindowLaunchSpec(
        role: DetachedWindowRole.reader,
        itemUuid: 'book-uuid-1',
        chapterIndex: 3,
        side: DetachedWindowSide.leftHalf,
      );
      final args = splitLeft.toCliArgs();
      expect(args, contains('--window-role=reader'));
      expect(args, contains('--item-uuid=book-uuid-1'));
      expect(args, contains('--chapter-index=3'));
      expect(args, contains('--side=left'));

      final parsed = DetachedWindowLaunchSpec.tryParse(args);
      expect(parsed, isNotNull);
      expect(parsed!.role, DetachedWindowRole.reader);
      expect(parsed.itemUuid, 'book-uuid-1');
      expect(parsed.chapterIndex, 3);
      expect(parsed.side, DetachedWindowSide.leftHalf);

      expect(DetachedWindowLaunchSpec.tryParse(const ['E:/a.epub']), isNull);
    });

    test('StoragePathResolver persists independent window bounds per window role', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_v5_win_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final storage = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tempDir.path, 'app'),
        defaultDataDir: p.join(tempDir.path, 'data'),
      );

      await storage.saveWindowBounds(
        width: 1400,
        height: 900,
        isMaximized: false,
      );
      await storage.saveWindowBounds(
        width: 820,
        height: 760,
        isMaximized: false,
        windowKey: 'reader',
      );
      await storage.saveWindowBounds(
        width: 1080,
        height: 620,
        isMaximized: false,
        windowKey: 'player',
      );

      final mainBounds = await storage.loadWindowBounds();
      final readerBounds = await storage.loadWindowBounds(windowKey: 'reader');
      final playerBounds = await storage.loadWindowBounds(windowKey: 'player');

      expect(mainBounds?.width, 1400);
      expect(readerBounds?.width, 820);
      expect(playerBounds?.width, 1080);
    });

    test('windows/runner/main.cpp bypasses single-instance lock for --window-role= launches', () {
      final cpp = File('windows/runner/main.cpp').readAsStringSync();
      expect(cpp, contains('IsDetachedSubWindowLaunch'));
      expect(cpp, contains('--window-role='));
      expect(cpp, contains('MediaNook Window'));
    });

    testWidgets('DetachedWindowHost handles missing item gracefully', (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DetachedWindowHost(
              spec: DetachedWindowLaunchSpec(
                role: DetachedWindowRole.reader,
                itemUuid: 'non-existent-uuid',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.textContaining('未找到目标作品'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
