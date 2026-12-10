import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:system_theme/system_theme.dart';
import 'package:window_manager/window_manager.dart';

import '../../application/providers/app_providers.dart';
import '../../application/stats/media_activity_tracker.dart';
import '../../core/l10n/app_localizations.dart';
import '../../domain/datasources/desktop_host_service.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/reader_settings.dart';
import 'shell/detached_window_host.dart';
import 'shell/main_shell.dart';
import 'widgets/desktop_shortcuts_scope.dart';
import 'widgets/global_ai_assistant_host.dart';

/// Root Windows 11 application built strictly on [FluentApp] with:
/// - Windows 11 Mica backdrop via `flutter_acrylic`
/// - System accent color & dark/light auto-sync via `system_theme`
/// - Built-in Chinese / English localization
class WindowsMediaNookApp extends ConsumerStatefulWidget {
  const WindowsMediaNookApp({
    super.key,
    this.detachedSpec,
  });

  final DetachedWindowLaunchSpec? detachedSpec;

  @override
  ConsumerState<WindowsMediaNookApp> createState() =>
      _WindowsMediaNookAppState();
}

class _WindowsMediaNookAppState extends ConsumerState<WindowsMediaNookApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<MainShellState> _shellKey = GlobalKey<MainShellState>();
  final AiRouteDepthObserver _aiRouteObserver = AiRouteDepthObserver();
  Brightness? _lastAppliedWindowBrightness;
  ListenerId? _activityWindowListenerId;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  bool _onActivityKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      ref.read(mediaActivityTrackerProvider).markUserInteraction();
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onActivityKeyEvent);
    if (!_isWidgetTest) {
      final win = WindowManager.instance.getCurrent();
      if (win != null) {
        ref.read(mediaActivityTrackerProvider).setWindowFocused(win.isFocused);
        _activityWindowListenerId = win.addListener((event) {
          if (!mounted) return;
          if (event is WindowFocusedEvent) {
            ref.read(mediaActivityTrackerProvider).setWindowFocused(true);
          } else if (event is WindowBlurredEvent ||
              event is WindowMinimizedEvent) {
            ref.read(mediaActivityTrackerProvider).setWindowFocused(false);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onActivityKeyEvent);
    if (_activityWindowListenerId != null) {
      WindowManager.instance
          .getCurrent()
          ?.removeListener(_activityWindowListenerId!);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final tracker = ref.read(mediaActivityTrackerProvider);
    if (state == AppLifecycleState.resumed) {
      final focused = _isWidgetTest
          ? true
          : (WindowManager.instance.getCurrent()?.isFocused ?? true);
      tracker.setWindowFocused(focused);
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      tracker.setWindowFocused(false);
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  void _syncWindowEffect(Brightness brightness) {
    if (_lastAppliedWindowBrightness == brightness) return;
    _lastAppliedWindowBrightness = brightness;
    final isDark = brightness == Brightness.dark;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final win = WindowManager.instance.getCurrent();
        if (win != null) {
          win.titleBarStyle = TitleBarStyle.hidden;
          win.isWindowControlButtonsVisible = false;
        }
        await acrylic.Window.setEffect(
          effect: acrylic.WindowEffect.mica,
          dark: isDark,
        );
        await acrylic.Window.hideWindowControls();
      } catch (_) {}
    });
  }

  static const String _uiFontFamily = 'Segoe UI Variable Text';
  static const List<String> _uiFontFallback = [
    'Microsoft YaHei UI',
    'Segoe UI Variable Display',
    'Segoe UI',
    'Microsoft YaHei',
  ];

  Typography _buildUnifiedTypography(Brightness brightness) {
    final baseColor = brightness == Brightness.dark
        ? const Color(0xFFF2F4F8)
        : const Color(0xFF141824);
    TextStyle style(
      double size, {
      FontWeight weight = FontWeight.w400,
      double? height,
      double? letterSpacing,
    }) =>
        TextStyle(
          fontFamily: _uiFontFamily,
          fontFamilyFallback: _uiFontFallback,
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: letterSpacing,
          color: baseColor,
        );

    return Typography.raw(
      caption: style(12, weight: FontWeight.w400, height: 1.35),
      body: style(13.5, weight: FontWeight.w400, height: 1.48),
      bodyStrong: style(13.5, weight: FontWeight.w600, height: 1.45),
      bodyLarge: style(15.5, weight: FontWeight.w400, height: 1.45),
      subtitle: style(18, weight: FontWeight.w700, height: 1.3, letterSpacing: -0.25),
      title: style(22, weight: FontWeight.w700, height: 1.25, letterSpacing: -0.4),
      titleLarge: style(28, weight: FontWeight.w700, height: 1.18, letterSpacing: -0.55),
      display: style(36, weight: FontWeight.w700, height: 1.12, letterSpacing: -0.7),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(appSettingsProvider).asData?.value ?? const AppSettings();

    final themeMode = switch (settings.themePreference) {
      AppThemePreference.system => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    };

    final locale = switch (settings.localePreference) {
      AppLocalePreference.system => null,
      AppLocalePreference.zh => const Locale('zh'),
      AppLocalePreference.en => const Locale('en'),
    };

    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final effectiveBrightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => platformBrightness,
    };
    _syncWindowEffect(effectiveBrightness);

    final accentColor = SystemTheme.accentColor.accent.toAccentColor();

    return FluentApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [_aiRouteObserver],
      title: 'MediaNook',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) =>
            ref.read(mediaActivityTrackerProvider).markUserInteraction(),
        onPointerHover: (_) =>
            ref.read(mediaActivityTrackerProvider).markUserInteraction(),
        onPointerMove: (_) =>
            ref.read(mediaActivityTrackerProvider).markUserInteraction(),
        onPointerSignal: (_) =>
            ref.read(mediaActivityTrackerProvider).markUserInteraction(),
        child: DesktopShortcutsScope(
          navigatorKey: _navigatorKey,
          onRootBack: () =>
              _shellKey.currentState?.navigateBackInHistory() ?? false,
          onRootForward: () =>
              _shellKey.currentState?.navigateForwardInHistory() ?? false,
          child: GlobalAiAssistantHost(
            navigatorKey: _navigatorKey,
            routeObserver: _aiRouteObserver,
            isDetachedWindow: widget.detachedSpec != null,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [
        Locale('zh'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
        FluentLocalizations.delegate,
      ],
      theme: FluentThemeData(
        brightness: Brightness.light,
        accentColor: accentColor,
        fontFamily: _uiFontFamily,
        typography: _buildUnifiedTypography(Brightness.light),
        scaffoldBackgroundColor: Colors.transparent,
        micaBackgroundColor: Colors.transparent,
        visualDensity: VisualDensity.standard,
        focusTheme: FocusThemeData(
          glowFactor: is10footScreen(context) ? 2.0 : 0.0,
        ),
      ),
      darkTheme: FluentThemeData(
        brightness: Brightness.dark,
        accentColor: accentColor,
        fontFamily: _uiFontFamily,
        typography: _buildUnifiedTypography(Brightness.dark),
        scaffoldBackgroundColor: Colors.transparent,
        micaBackgroundColor: Colors.transparent,
        visualDensity: VisualDensity.standard,
        focusTheme: FocusThemeData(
          glowFactor: is10footScreen(context) ? 2.0 : 0.0,
        ),
      ),
      home: widget.detachedSpec != null
          ? DetachedWindowHost(spec: widget.detachedSpec!)
          : MainShell(key: _shellKey),
    );
  }
}
