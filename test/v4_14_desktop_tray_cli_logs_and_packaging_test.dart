import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/constants/media_constants.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/windows_desktop_host_service.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/app_file_logger.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/desktop_host_service.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/pages/settings/settings_page.dart';
import 'package:media_nook/presentation/windows/shell/main_shell.dart';
import 'package:path/path.dart' as p;

class _DirectHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}

void main() {
  group('v4.14.0 (1): Updated App Icon Assets & Packaging Scripts', () {
    test('app_icon.png is valid RGBA with transparent corners and app_icon.ico is valid multi-res ICO', () {
      final pngFile = File('assets/icons/app_icon.png');
      final icoFile = File('windows/runner/resources/app_icon.ico');
      expect(pngFile.existsSync(), isTrue);
      expect(icoFile.existsSync(), isTrue);

      final decoded = img.decodePng(pngFile.readAsBytesSync());
      expect(decoded, isNotNull);
      expect(decoded!.width, greaterThanOrEqualTo(512));
      expect(decoded.height, decoded.width);
      // Rounded-square alpha corners must be transparent
      expect(decoded.getPixel(0, 0).a, 0);
      expect(decoded.getPixel(decoded.width - 1, 0).a, 0);

      final icoBytes = icoFile.readAsBytesSync();
      expect(icoBytes.length, greaterThan(1024));
      // ICO magic: 00 00 01 00 + image count >= 5
      expect(icoBytes[0], 0);
      expect(icoBytes[1], 0);
      expect(icoBytes[2], 1);
      expect(icoBytes[3], 0);
      final imageCount = icoBytes[4] | (icoBytes[5] << 8);
      expect(imageCount, greaterThanOrEqualTo(5));
    });

    test('packaging scripts and Inno Setup manifest exist and include core runtime binaries', () {
      final iss = File('installer/medianook.iss');
      final ps1 = File('scripts/package_release.ps1');
      expect(iss.existsSync(), isTrue);
      expect(ps1.existsSync(), isTrue);

      final issText = iss.readAsStringSync();
      expect(issText, contains('app_icon.ico'));
      expect(issText, contains('MediaNook.exe'));
      expect(issText, contains('OpenWithProgids'));

      final ps1Text = ps1.readAsStringSync();
      expect(ps1Text, contains('MediaNook.exe'));
      expect(ps1Text, contains('medianook_speech.dll'));
      expect(ps1Text, contains('portable.mode'));
      expect(ps1Text, contains('SHA256SUMS.txt'));
    });
  });

  group('v4.14.0 (2): CLI / Double-Click File Classification & Direct Launch', () {
    test('classifyDirectLaunchFile recognizes books, comics, videos, audio and rejects flags/binaries', () {
      expect(MediaConstants.isImageExtension('.avif'), isTrue);

      final epub = classifyDirectLaunchFile(r'D:\Books\示例小说.epub');
      expect(epub, isNotNull);
      expect(epub!.mediaType, MediaType.book);
      expect(epub.subType, MediaSubType.epub);
      expect(epub.title, '示例小说');
      expect(epub.relativePath, '示例小说.epub');

      final pdf = classifyDirectLaunchFile(r'C:\Docs\Manual.PDF');
      expect(pdf?.mediaType, MediaType.book);
      expect(pdf?.subType, MediaSubType.pdf);

      final cb7 = classifyDirectLaunchFile(r'E:\Comics\Vol01.cb7');
      expect(cb7?.mediaType, MediaType.comic);
      expect(cb7?.subType, MediaSubType.comicSingle);

      final mkv = classifyDirectLaunchFile(r'E:\Videos\Demo01.mkv');
      expect(mkv?.mediaType, MediaType.video);
      expect(mkv?.subType, MediaSubType.videoSingle);

      final flac = classifyDirectLaunchFile(r'E:\Music\Track01.flac');
      expect(flac?.mediaType, MediaType.audio);
      expect(flac?.subType, MediaSubType.audioSingle);

      expect(classifyDirectLaunchFile('--minimized'), isNull);
      expect(classifyDirectLaunchFile(r'C:\Windows\notepad.exe'), isNull);
    });

    testWidgets('MainShell opens direct-launched audio file and responds to tray play/pause & exit', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late Directory tempDir;
      late File audioFile;
      late StoragePathResolver storage;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('mn_cli_launch_');
        audioFile = File(p.join(tempDir.path, '示例直开音轨.mp3'));
        await audioFile.writeAsBytes(const [0x49, 0x44, 0x33, 0x03, 0x00]);
        final exeDir = p.join(tempDir.path, 'app');
        final dataDir = p.join(tempDir.path, 'data');
        await Directory(exeDir).create(recursive: true);
        storage = await StoragePathResolver.initializeForTesting(
          executableDir: exeDir,
          defaultDataDir: dataDir,
        );
      });
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final host = NoopDesktopHostService();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          storageModeServiceProvider.overrideWithValue(storage),
          coverStorageProvider.overrideWithValue(storage),
          coverCacheSizeBytesProvider.overrideWith((_) async => 0),
          desktopHostServiceProvider.overrideWithValue(host),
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
            home: MainShell(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Forward a single-instance double-clicked audio file
      await tester.runAsync(() async {
        host.emitLaunchFilesForTest([audioFile.path]);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump(const Duration(milliseconds: 150));

      final audioState = container.read(audioPlaybackProvider);
      expect(audioState.hasActiveTrack, isTrue);
      expect(audioState.currentTrack?.title, '示例直开音轨');
      expect(audioState.isPlaying, isTrue);
      expect(host.lastTrayVisible, isTrue);
      expect(host.lastTrayTooltip, contains('示例直开音轨'));

      // Tray Play/Pause toggles active audio playback
      host.emitTrayActionForTest(DesktopTrayAction.playPause);
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(audioPlaybackProvider).isPlaying, isFalse);

      // Tray Exit triggers clean exitApplication()
      host.emitTrayActionForTest(DesktopTrayAction.exit);
      await tester.pump(const Duration(milliseconds: 100));
      expect(host.exited, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('v4.14.0 (3): Rotating Crash Logger, Secret Redaction & Update Check', () {
    test('sanitizeLogMessage strips tokens/keys/DPAPI and AppFileLogger rotates cleanly', () async {
      final redacted = sanitizeLogMessage(
        'Authorization: Bearer sk-live-secret12345 apiKey=mySecretKey dpapi:YWJjZGVm== Basic dXNlcjpwYXNz',
      );
      expect(redacted, isNot(contains('sk-live-secret12345')));
      expect(redacted, isNot(contains('mySecretKey')));
      expect(redacted, isNot(contains('YWJjZGVm==')));
      expect(redacted, isNot(contains('dXNlcjpwYXNz')));
      expect(redacted, contains('[REDACTED]'));

      final tempDir = await Directory.systemTemp.createTemp('mn_logger_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final logger = AppFileLogger(
        dataDirectoryPath: tempDir.path,
        maxFileBytes: 220,
      );
      await logger.write('ERROR', 'TestA', 'First error Bearer superSecretToken123');
      await logger.write('ERROR', 'TestB', 'Second error ${'x' * 180}');
      await logger.write('FATAL', 'TestC', 'Third error after rotation');

      expect(File(logger.logFilePath).existsSync(), isTrue);
      expect(File(logger.backupLogFilePath).existsSync(), isTrue);
      final tail = await logger.readTail();
      expect(tail, contains('Third error after rotation'));
      expect(tail, isNot(contains('superSecretToken123')));
    });

    test('compareSemanticVersions and live HTTP checkForUpdate parse releases accurately', () async {
      expect(compareSemanticVersions('4.13.0', 'v4.14.0'), lessThan(0));
      expect(compareSemanticVersions('4.14.0+65', '4.14.0'), 0);
      expect(compareSemanticVersions('4.14.0-beta.1', '4.14.0'), lessThan(0));
      expect(compareSemanticVersions('5.0.0', '4.99.9'), greaterThan(0));

      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'tag_name': 'v4.15.0',
              'html_url': 'https://releases.example.invalid/v4.15.0',
              'body': 'Sample release notes',
            }),
          );
          await req.response.close();
        });

        final tempDir = await Directory.systemTemp.createTemp('mn_update_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final host = WindowsDesktopHostService(
          initialLaunchArgs: const [],
          logger: AppFileLogger(dataDirectoryPath: tempDir.path),
        );
        addTearDown(host.dispose);

        final url = 'http://127.0.0.1:${server.port}/latest.json';
        final newer = await host.checkForUpdate(
          currentVersion: '4.14.0',
          source: url,
          followSystemProxy: false,
        );
        expect(newer.hasUpdate, isTrue);
        expect(newer.latestVersion, '4.15.0');
        expect(newer.releaseUrl, 'https://releases.example.invalid/v4.15.0');

        final upToDate = await host.checkForUpdate(
          currentVersion: '4.15.0',
          source: url,
          followSystemProxy: false,
        );
        expect(upToDate.hasUpdate, isFalse);
      }, _DirectHttpOverrides());
    });

    test('WindowCloseBehavior persists via DriftSettingsRepository', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftSettingsRepository(db);

      await repo.saveSettings(
        const AppSettings(
          windowCloseBehavior: WindowCloseBehavior.alwaysTray,
          updateCheckSource: 'demo-owner/MediaNook',
        ),
      );
      final loaded = await repo.loadSettings();
      expect(loaded.windowCloseBehavior, WindowCloseBehavior.alwaysTray);
      expect(loaded.updateCheckSource, 'demo-owner/MediaNook');
    });

    testWidgets('SettingsPage exposes close behavior selector and About diagnostics log viewer', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late Directory tempDir;
      late StoragePathResolver storage;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('mn_settings_p0_');
        final exeDir = p.join(tempDir.path, 'app');
        final dataDir = p.join(tempDir.path, 'data');
        await Directory(exeDir).create(recursive: true);
        storage = await StoragePathResolver.initializeForTesting(
          executableDir: exeDir,
          defaultDataDir: dataDir,
        );
      });
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final host = NoopDesktopHostService();
      await host.writeLog('ERROR', 'UnitTest', 'Sample diagnostic entry #42');

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          storageModeServiceProvider.overrideWithValue(storage),
          coverStorageProvider.overrideWithValue(storage),
          coverCacheSizeBytesProvider.overrideWith((_) async => 0),
          desktopHostServiceProvider.overrideWithValue(host),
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
      await tester.pump(const Duration(milliseconds: 250));

      // General tab: close behavior segmented control
      expect(
        find.byKey(const Key('settings_close_behavior_segment')),
        findsOneWidget,
      );
      await tester.tap(find.text('始终缩至托盘'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        container.read(appSettingsProvider).asData?.value.windowCloseBehavior,
        WindowCloseBehavior.alwaysTray,
      );

      // About tab: Diagnostics & Logs modal
      await tester.tap(find.text('关于'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byKey(const Key('settings_diagnostics_section')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('settings_view_logs_btn')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.textContaining('Sample diagnostic entry #42'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
