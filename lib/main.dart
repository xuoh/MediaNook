import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:system_theme/system_theme.dart';
import 'package:window_manager/window_manager.dart';

import 'application/providers/app_providers.dart';
import 'core/constants/app_info.dart';
import 'data/database/app_database.dart';
import 'data/datasources/local/windows_desktop_host_service.dart';
import 'data/storage/app_file_logger.dart';
import 'data/storage/storage_path_resolver.dart';
import 'domain/datasources/desktop_host_service.dart';
import 'presentation/windows/shell/window_geometry_guard.dart';
import 'presentation/windows/windows_app.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Resolve custom or default data storage directory & saved window bounds
  final storageResolver = await StoragePathResolver.initialize();

  // Initialize rotating crash/diagnostic logger before anything else can fail.
  final appLogger = AppFileLogger(
    dataDirectoryPath: storageResolver.currentDataDirectoryPath,
  );
  unawaited(appLogger.write('INFO', 'Startup', 'MediaNook v$kAppVersion started'));

  final previousFlutterOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    unawaited(
      appLogger.write(
        'ERROR',
        'FlutterError',
        details.exceptionAsString(),
        details.stack,
      ),
    );
    previousFlutterOnError?.call(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(
      appLogger.write('FATAL', 'PlatformDispatcher', '$error', stack),
    );
    return false;
  };

  final detachedSpec = DetachedWindowLaunchSpec.tryParse(args);
  final desktopHost = WindowsDesktopHostService(
    initialLaunchArgs: detachedSpec == null
        ? List<String>.unmodifiable(args)
        : const <String>[],
    logger: appLogger,
  );

  // Initialize MediaKit (libmpv) engine for built-in video/audio playback
  MediaKit.ensureInitialized();

  // Initialize pdfrx engine
  pdfrxFlutterInitialize();

  // Load Windows system accent color
  await SystemTheme.accentColor.load();

  final savedBounds = await storageResolver.loadWindowBounds(
    windowKey: detachedSpec?.role.value,
  );
  final defaultSize = detachedSpec?.role == DetachedWindowRole.player
      ? const Size(1120, 680)
      : (detachedSpec?.role == DetachedWindowRole.reader
          ? const Size(920, 860)
          : const Size(1280, 820));
  final minSize = detachedSpec != null
      ? const Size(540, 420)
      : const Size(920, 620);
  final primaryView = PlatformDispatcher.instance.views.firstOrNull;
  final logicalScreenW = primaryView != null
      ? (primaryView.display.size.width / primaryView.display.devicePixelRatio)
      : 1920.0;
  final logicalScreenH = primaryView != null
      ? (primaryView.display.size.height / primaryView.display.devicePixelRatio)
      : 1080.0;
  final initSize = savedBounds != null
      ? sanitizeRestoredWindowSize(
          savedWidth: savedBounds.width,
          savedHeight: savedBounds.height,
          defaultSize: defaultSize,
          logicalScreenWidth: logicalScreenW,
          logicalScreenHeight: logicalScreenH,
          minWidth: minSize.width,
          minHeight: minSize.height,
        )
      : defaultSize;
  lastNormalWindowSize.value = initSize;

  // Initialize Windows 11 Acrylic/Mica & frameless window management
  await acrylic.Window.initialize();

  final win = WindowManager.instance.getCurrent();
  if (win != null) {
    win
      ..title = detachedSpec != null ? 'MediaNook Window' : 'MediaNook'
      ..titleBarStyle = TitleBarStyle.hidden
      ..isWindowControlButtonsVisible = false
      ..minimumSize = minSize.toNative();

    if (detachedSpec != null &&
        detachedSpec.side != DetachedWindowSide.normal) {
      // Side-by-side split reading: tile cleanly onto left or right half.
      final halfW = (logicalScreenW / 2.0).clamp(560.0, 1920.0);
      final workH = (logicalScreenH - 48.0).clamp(520.0, 2100.0);
      final leftX = detachedSpec.side == DetachedWindowSide.leftHalf
          ? 0.0
          : halfW;
      win.bounds = Rect.fromLTWH(leftX, 0, halfW, workH).toNative();
    } else {
      win
        ..setSize(initSize.toNative(), false)
        ..center();
      if (savedBounds?.isMaximized ?? false) {
        win.maximize();
      }
    }
    win
      ..show()
      ..focus();
  }
  await acrylic.Window.hideWindowControls();

  final database = AppDatabase.openFile(storageResolver.databaseFilePath);
  storageResolver.attachBeforeMigrateHook(database.checkpointWal);

  runApp(
    ProviderScope(
      overrides: [
        storageModeServiceProvider.overrideWithValue(storageResolver),
        coverStorageProvider.overrideWithValue(storageResolver),
        appDatabaseProvider.overrideWithValue(database),
        desktopHostServiceProvider.overrideWithValue(desktopHost),
      ],
      child: WindowsMediaNookApp(detachedSpec: detachedSpec),
    ),
  );
}
