import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import '../../../application/ai/ai_assistant_controller.dart';
import '../../../core/l10n/app_localizations.dart';

import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/reader_settings.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'global_ai_assistant_host.dart';
import 'modern_ui.dart';
import 'reader_floating_audio_widget.dart';

/// Descriptor for a single open document tab in the top reader tab bar.
class ReaderTabItem {
  const ReaderTabItem({
    required this.id,
    required this.title,
    this.icon = AppIcons.book,
  });

  final String id;
  final String title;
  final IconData icon;
}

/// Multi-tab host callbacks passed down to each tab's [ReaderWorkbenchShell].
class ReaderTabBarConfig {
  const ReaderTabBarConfig({
    required this.tabs,
    required this.activeTabId,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onExitWorkspace,
    this.onDetachTab,
    this.addTabButtonBuilder,
  });

  final List<ReaderTabItem> tabs;
  final String activeTabId;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onExitWorkspace;

  /// Optional Chrome/Edge-style tear-off callback invoked when the user drags
  /// a tab out of the tab strip or picks "Open in Independent Window".
  final ValueChanged<String>? onDetachTab;
  final Widget Function(ReaderWorkbenchPalette palette)? addTabButtonBuilder;
}

/// Unified color tokens for the Sky-Glass desktop reader workbench, supporting
/// both built-in presets AND arbitrary custom colors via HSL derivation.
class ReaderWorkbenchPalette {
  const ReaderWorkbenchPalette({
    required this.topTabBarBg,
    required this.ribbonBg,
    required this.sidebarBg,
    required this.sidebarFooterBg,
    required this.deskBg,
    required this.paperBg,
    required this.statsCardBg,
    required this.border,
    required this.foreground,
    required this.proseForeground,
    required this.muted,
    required this.accent,
    required this.activeItemBg,
    required this.hoverBg,
    required this.isDark,
  });

  final Color topTabBarBg;
  final Color ribbonBg;
  final Color sidebarBg;
  final Color sidebarFooterBg;

  /// Outer reading viewport backdrop distinct from the centered [paperBg] sheet.
  final Color deskBg;
  final Color paperBg;
  final Color statsCardBg;
  final Color border;
  final Color foreground;
  final Color proseForeground;
  final Color muted;
  final Color accent;
  final Color activeItemBg;
  final Color hoverBg;
  final bool isDark;

  static ReaderWorkbenchPalette fromSettings(ReflowReaderSettings settings) {
    if (settings.customBackgroundArgb != null) {
      return fromCustomColors(
        Color(settings.customBackgroundArgb!),
        customProseForeground: settings.customForegroundArgb != null
            ? Color(settings.customForegroundArgb!)
            : null,
      );
    }
    return forPreset(settings.themePreset);
  }

  /// Harmoniously derives all reader chrome surfaces from any arbitrary [paper] color.
  static ReaderWorkbenchPalette fromCustomColors(
    Color paper, {
    Color? customProseForeground,
  }) {
    final lum = paper.computeLuminance();
    final isDark = lum < 0.36;
    final hsl = HSLColor.fromColor(paper);

    Color shiftLightness(double delta) {
      return hsl
          .withLightness((hsl.lightness + delta).clamp(0.03, 0.98))
          .toColor();
    }

    final uiFg = isDark ? const Color(0xFFE5EAF2) : const Color(0xFF1E293B);
    final proseFg = customProseForeground ??
        (isDark ? const Color(0xFFD8DEE9) : const Color(0xFF1F2329));
    final muted = isDark
        ? uiFg.withValues(alpha: 0.64)
        : uiFg.withValues(alpha: 0.58);
    final accent = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);

    return ReaderWorkbenchPalette(
      topTabBarBg: shiftLightness(isDark ? -0.045 : -0.055),
      ribbonBg: shiftLightness(isDark ? 0.02 : 0.015),
      sidebarBg: shiftLightness(isDark ? -0.015 : -0.02),
      sidebarFooterBg: shiftLightness(isDark ? -0.035 : -0.04),
      deskBg: shiftLightness(isDark ? -0.04 : -0.045),
      paperBg: paper,
      statsCardBg: shiftLightness(isDark ? 0.04 : -0.045),
      border: isDark
          ? Colors.white.withValues(alpha: 0.10)
          : Colors.black.withValues(alpha: 0.09),
      foreground: uiFg,
      proseForeground: proseFg,
      muted: muted,
      accent: accent,
      activeItemBg: accent.withValues(alpha: isDark ? 0.22 : 0.13),
      hoverBg: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.045),
      isDark: isDark,
    );
  }

  static ReaderWorkbenchPalette forPreset(ReaderThemePreset preset) {
    return switch (preset) {
      ReaderThemePreset.light => const ReaderWorkbenchPalette(
          topTabBarBg: Color(0xFFEDF2FB),
          ribbonBg: Color(0xFFFFFFFF),
          sidebarBg: Color(0xFFF8FAFE),
          sidebarFooterBg: Color(0xFFF2F6FC),
          deskBg: Color(0xFFF0F4FA),
          paperBg: Color(0xFFFFFFFF),
          statsCardBg: Color(0xFFF0F4FA),
          border: Color(0xFFE2E8F2),
          foreground: Color(0xFF1E293B),
          proseForeground: Color(0xFF1F2329),
          muted: Color(0xFF64748B),
          accent: Color(0xFF2563EB),
          activeItemBg: Color(0xFFE6F0FF),
          hoverBg: Color(0xFFF1F5FB),
          isDark: false,
        ),
      ReaderThemePreset.sepia => const ReaderWorkbenchPalette(
          topTabBarBg: Color(0xFFEBE3CE),
          ribbonBg: Color(0xFFF7F1E1),
          sidebarBg: Color(0xFFF3ECDA),
          sidebarFooterBg: Color(0xFFECE4CF),
          deskBg: Color(0xFFECE3CD),
          paperBg: Color(0xFFFBF6E8),
          statsCardBg: Color(0xFFEAE2CC),
          border: Color(0xFFDDD2B6),
          foreground: Color(0xFF3A2E21),
          proseForeground: Color(0xFF362A1E),
          muted: Color(0xFF7B6852),
          accent: Color(0xFF2563EB),
          activeItemBg: Color(0xFFE0E8F5),
          hoverBg: Color(0xFFEBE3CE),
          isDark: false,
        ),
      ReaderThemePreset.darkGray => const ReaderWorkbenchPalette(
          topTabBarBg: Color(0xFF141824),
          ribbonBg: Color(0xFF1B2030),
          sidebarBg: Color(0xFF171C29),
          sidebarFooterBg: Color(0xFF141824),
          deskBg: Color(0xFF131722),
          paperBg: Color(0xFF1E2332),
          statsCardBg: Color(0xFF22283A),
          border: Color(0xFF2A3145),
          foreground: Color(0xFFE2E8F0),
          proseForeground: Color(0xFFD8DEE9),
          muted: Color(0xFF94A3B8),
          accent: Color(0xFF60A5FA),
          activeItemBg: Color(0xFF233252),
          hoverBg: Color(0xFF232A3C),
          isDark: true,
        ),
      ReaderThemePreset.pureBlack => const ReaderWorkbenchPalette(
          topTabBarBg: Color(0xFF0A0C10),
          ribbonBg: Color(0xFF10131A),
          sidebarBg: Color(0xFF0D1017),
          sidebarFooterBg: Color(0xFF0A0C10),
          deskBg: Color(0xFF050608),
          paperBg: Color(0xFF0E1117),
          statsCardBg: Color(0xFF151924),
          border: Color(0xFF222836),
          foreground: Color(0xFFD1D5DB),
          proseForeground: Color(0xFFC8CCD2),
          muted: Color(0xFF7C8594),
          accent: Color(0xFF60A5FA),
          activeItemBg: Color(0xFF1B2945),
          hoverBg: Color(0xFF171B26),
          isDark: true,
        ),
    };
  }
}

/// Desktop reader workbench shell featuring:
/// 1. Multi-tab top bar (open multiple books side-by-side without replacing) + frameless window controls
/// 2. Direct Ribbon toolbar (zero nested settings button)
/// 3. Auto-hide / edge-hover reveal for Left TOC sidebar, Right Inspector sidebar,
///    and Modern Floating Capsule Progress Bar (plus optional pinning)
class ReaderWorkbenchShell extends StatefulWidget {
  const ReaderWorkbenchShell({
    super.key,
    required this.palette,
    required this.documentTitle,
    required this.onExitReader,
    required this.ribbonLeading,
    required this.ribbonCenter,
    required this.ribbonTrailing,
    required this.canvas,
    this.tabBarConfig,
    this.floatingBottomBar,
    this.dockedBottomBar,
    this.leftSidebar,
    this.rightSidebar,
    this.autoHidePanels = true,
    this.pinLeftSidebar = false,
    this.pinRightSidebar = false,
    this.onUnpinLeftSidebar,
    this.onUnpinRightSidebar,
    this.onLeftSidebarVisibilityChanged,
    this.keepRightSidebarOpenWhenFocused = false,
    this.immersiveMode = false,
    this.onExitImmersiveMode,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.tabTrailingAction,
    this.leftSidebarWidth = 252.0,
    this.rightSidebarWidth = 292.0,
    this.showFloatingAudio = true,
  });

  final ReaderWorkbenchPalette palette;
  final String documentTitle;
  final VoidCallback onExitReader;
  final ReaderTabBarConfig? tabBarConfig;

  final List<Widget> ribbonLeading;
  final List<Widget> ribbonCenter;
  final List<Widget> ribbonTrailing;

  final Widget canvas;
  final Widget? floatingBottomBar;
  final Widget? dockedBottomBar;
  final Widget? leftSidebar;
  final Widget? rightSidebar;

  /// When true, unpinned sidebars & bottom progress pill hide automatically and
  /// slide out smoothly when moving the mouse near the left / right / bottom edges.
  final bool autoHidePanels;
  final bool pinLeftSidebar;
  final bool pinRightSidebar;
  final VoidCallback? onUnpinLeftSidebar;
  final VoidCallback? onUnpinRightSidebar;
  final ValueChanged<bool>? onLeftSidebarVisibilityChanged;
  final bool keepRightSidebarOpenWhenFocused;

  final bool immersiveMode;
  final VoidCallback? onExitImmersiveMode;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final Widget? tabTrailingAction;
  final double leftSidebarWidth;
  final double rightSidebarWidth;
  final bool showFloatingAudio;

  @override
  State<ReaderWorkbenchShell> createState() => _ReaderWorkbenchShellState();
}

class _ReaderWorkbenchShellState extends State<ReaderWorkbenchShell> {
  bool _isMaximized = false;
  bool _hoveringTopEdge = false;

  bool _hoverLeftRevealed = false;
  bool _hoverRightRevealed = false;
  bool _hoverBottomRevealed = false;
  bool _scrubbingBottomBar = false;
  bool _lastReportedLeftVisible = false;

  Timer? _hideLeftTimer;
  Timer? _hideRightTimer;
  Timer? _hideBottomTimer;

  ListenerId? _windowListenerId;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    activeReaderAiTriggerCount.value++;
    if (!_isWidgetTest) {
      _isMaximized = WindowManager.instance.getCurrent()?.isMaximized ?? false;
      _windowListenerId = WindowManager.instance.addListener((event) {
        if (!mounted) return;
        if (event is WindowMaximizedEvent) {
          setState(() => _isMaximized = true);
        } else if (event is WindowRestoredEvent || event is WindowResizedEvent) {
          final max = WindowManager.instance.getCurrent()?.isMaximized ?? false;
          if (max != _isMaximized) {
            setState(() => _isMaximized = max);
          }
        }
      });
    }
  }

  @override
  void dispose() {
    if (activeReaderAiTriggerCount.value > 0) {
      activeReaderAiTriggerCount.value--;
    }
    _hideLeftTimer?.cancel();
    _hideRightTimer?.cancel();
    _hideBottomTimer?.cancel();
    if (_windowListenerId != null) {
      WindowManager.instance.removeListener(_windowListenerId!);
    }
    super.dispose();
  }

  void _toggleMaximize() {
    if (_isWidgetTest) return;
    final win = WindowManager.instance.getCurrent();
    if (win == null) return;
    if (win.isMaximized) {
      win.unmaximize();
    } else {
      win.maximize();
    }
    setState(() => _isMaximized = win.isMaximized);
  }

  void _cancelLeftHideTimer() {
    _hideLeftTimer?.cancel();
    _hideLeftTimer = null;
  }

  void _cancelRightHideTimer() {
    _hideRightTimer?.cancel();
    _hideRightTimer = null;
  }

  void _cancelBottomHideTimer() {
    _hideBottomTimer?.cancel();
    _hideBottomTimer = null;
  }

  void _handleBodyHover(Offset local, Size bodySize) {
    if (widget.immersiveMode) {
      final nearTop = local.dy < 58;
      if (nearTop != _hoveringTopEdge) {
        setState(() => _hoveringTopEdge = nearTop);
      }
    }

    // ---- Left Sidebar Edge Trigger ----
    if (widget.leftSidebar != null && !widget.pinLeftSidebar) {
      final triggerZone = _hoverLeftRevealed ? widget.leftSidebarWidth + 12 : 24.0;
      if (local.dx <= triggerZone) {
        _cancelLeftHideTimer();
        if (!_hoverLeftRevealed) {
          setState(() => _hoverLeftRevealed = true);
        }
      } else if (_hoverLeftRevealed) {
        _hideLeftTimer ??= Timer(const Duration(milliseconds: 160), () {
          _hideLeftTimer = null;
          if (mounted) setState(() => _hoverLeftRevealed = false);
        });
      }
    }

    // ---- Right Sidebar Edge Trigger ----
    if (widget.rightSidebar != null && !widget.pinRightSidebar) {
      final triggerDist =
          _hoverRightRevealed ? widget.rightSidebarWidth + 12 : 24.0;
      if (local.dx >= bodySize.width - triggerDist ||
          widget.keepRightSidebarOpenWhenFocused) {
        _cancelRightHideTimer();
        if (!_hoverRightRevealed) {
          setState(() => _hoverRightRevealed = true);
        }
      } else if (_hoverRightRevealed) {
        _hideRightTimer ??= Timer(const Duration(milliseconds: 160), () {
          _hideRightTimer = null;
          if (mounted && !widget.keepRightSidebarOpenWhenFocused) {
            setState(() => _hoverRightRevealed = false);
          }
        });
      }
    }

    // ---- Bottom Floating Progress Pill Edge Trigger ----
    if (widget.floatingBottomBar != null) {
      final inBottomZone = local.dy >= bodySize.height - 84;
      if (inBottomZone || _scrubbingBottomBar) {
        _cancelBottomHideTimer();
        if (!_hoverBottomRevealed) {
          setState(() => _hoverBottomRevealed = true);
        }
      } else if (_hoverBottomRevealed) {
        _hideBottomTimer ??= Timer(const Duration(milliseconds: 200), () {
          _hideBottomTimer = null;
          if (mounted && !_scrubbingBottomBar) {
            setState(() => _hoverBottomRevealed = false);
          }
        });
      }
    }
  }

  void _handleBodyExit() {
    if (!widget.autoHidePanels) return;
    if (_hoverLeftRevealed) {
      _cancelLeftHideTimer();
      _hideLeftTimer = Timer(const Duration(milliseconds: 180), () {
        _hideLeftTimer = null;
        if (mounted) setState(() => _hoverLeftRevealed = false);
      });
    }
    if (_hoverRightRevealed && !widget.keepRightSidebarOpenWhenFocused) {
      _cancelRightHideTimer();
      _hideRightTimer = Timer(const Duration(milliseconds: 180), () {
        _hideRightTimer = null;
        if (mounted && !widget.keepRightSidebarOpenWhenFocused) {
          setState(() => _hoverRightRevealed = false);
        }
      });
    }
    if (_hoverBottomRevealed && !_scrubbingBottomBar) {
      _cancelBottomHideTimer();
      _hideBottomTimer = Timer(const Duration(milliseconds: 180), () {
        _hideBottomTimer = null;
        if (mounted && !_scrubbingBottomBar) {
          setState(() => _hoverBottomRevealed = false);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';

    return ColoredBox(
      color: p.deskBg,
      child: Column(
        children: [
          if (!widget.immersiveMode) _buildTopTabBar(p, isZh),
          if (!widget.immersiveMode) _buildRibbonToolbar(p),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bodySize =
                    Size(constraints.maxWidth, constraints.maxHeight);
                final width = constraints.maxWidth;

                final dockLeft = !widget.immersiveMode &&
                    widget.leftSidebar != null &&
                    widget.pinLeftSidebar &&
                    width >= 900;
                final showFloatingLeft = widget.leftSidebar != null &&
                    !dockLeft &&
                    ((widget.pinLeftSidebar && !widget.immersiveMode) ||
                        _hoverLeftRevealed);
                final isLeftVisible = dockLeft || showFloatingLeft;
                if (isLeftVisible != _lastReportedLeftVisible) {
                  _lastReportedLeftVisible = isLeftVisible;
                  final cb = widget.onLeftSidebarVisibilityChanged;
                  if (cb != null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) cb(isLeftVisible);
                    });
                  }
                }

                final dockRight = !widget.immersiveMode &&
                    widget.rightSidebar != null &&
                    widget.pinRightSidebar &&
                    width >= 1080;
                final showFloatingRight = widget.rightSidebar != null &&
                    !dockRight &&
                    ((widget.pinRightSidebar && !widget.immersiveMode) ||
                        _hoverRightRevealed ||
                        widget.keepRightSidebarOpenWhenFocused);

                final showBottomPill = widget.floatingBottomBar != null &&
                    (!widget.autoHidePanels && !widget.immersiveMode ||
                        _hoverBottomRevealed ||
                        _scrubbingBottomBar);

                return MouseRegion(
                  onHover: (e) => _handleBodyHover(e.localPosition, bodySize),
                  onExit: (_) => _handleBodyExit(),
                  child: Stack(
                    children: [
                      // ---- Main Docked Row ----
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (dockLeft)
                            Container(
                              width: widget.leftSidebarWidth,
                              decoration: BoxDecoration(
                                color: p.sidebarBg,
                                border: Border(
                                  right: BorderSide(color: p.border, width: 1),
                                ),
                              ),
                              child: widget.leftSidebar,
                            ),
                          Expanded(child: widget.canvas),
                          if (dockRight)
                            Container(
                              width: widget.rightSidebarWidth,
                              decoration: BoxDecoration(
                                color: p.sidebarBg,
                                border: Border(
                                  left: BorderSide(color: p.border, width: 1),
                                ),
                              ),
                              child: _RightSidebarDecoratedHost(
                                palette: p,
                                child: widget.rightSidebar!,
                              ),
                            ),
                        ],
                      ),

                      // ---- Subtle Edge Sensor Indicators when hidden ----
                      if (widget.leftSidebar != null &&
                          !dockLeft &&
                          !showFloatingLeft &&
                          !widget.immersiveMode)
                        Positioned(
                          left: 3,
                          top: (bodySize.height - 48) / 2,
                          child: IgnorePointer(
                            child: Container(
                              width: 3.5,
                              height: 48,
                              decoration: BoxDecoration(
                                color: p.muted.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      if (widget.rightSidebar != null &&
                          !dockRight &&
                          !showFloatingRight &&
                          !widget.immersiveMode)
                        Positioned(
                          right: 3,
                          top: (bodySize.height - 48) / 2,
                          child: IgnorePointer(
                            child: Container(
                              width: 3.5,
                              height: 48,
                              decoration: BoxDecoration(
                                color: p.muted.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),

                      // ---- Auto-Revealing Left TOC Sidebar ----
                      if (widget.leftSidebar != null && !dockLeft)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 210),
                          curve: Curves.easeOutCubic,
                          top: 0,
                          bottom: 0,
                          left: showFloatingLeft
                              ? 0
                              : -(widget.leftSidebarWidth + 24),
                          width: widget.leftSidebarWidth,
                          child: ExcludeFocus(
                            excluding: !showFloatingLeft,
                            child: IgnorePointer(
                              ignoring: !showFloatingLeft,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.sidebarBg,
                                  border: Border(
                                    right: BorderSide(color: p.border, width: 1),
                                  ),
                                  boxShadow: showFloatingLeft
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: p.isDark ? 0.36 : 0.10,
                                            ),
                                            blurRadius: 20,
                                            offset: const Offset(4, 0),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: widget.leftSidebar,
                              ),
                            ),
                          ),
                        ),

                      // ---- Auto-Revealing Right Inspector Sidebar ----
                      if (widget.rightSidebar != null && !dockRight)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 210),
                          curve: Curves.easeOutCubic,
                          top: 0,
                          bottom: 0,
                          right: showFloatingRight
                              ? 0
                              : -(widget.rightSidebarWidth + 24),
                          width: widget.rightSidebarWidth,
                          child: ExcludeFocus(
                            excluding: !showFloatingRight,
                            child: IgnorePointer(
                              ignoring: !showFloatingRight,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.sidebarBg,
                                  border: Border(
                                    left: BorderSide(color: p.border, width: 1),
                                  ),
                                  boxShadow: showFloatingRight
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: p.isDark ? 0.36 : 0.10,
                                            ),
                                            blurRadius: 20,
                                            offset: const Offset(-4, 0),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: _RightSidebarDecoratedHost(
                                  palette: p,
                                  child: widget.rightSidebar!,
                                ),
                              ),
                            ),
                          ),
                        ),

                      // ---- Modern Floating Capsule Progress Bar (Leaves Open Space!) ----
                      if (widget.floatingBottomBar != null)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          left: 24,
                          right: 24,
                          bottom: showBottomPill ? 18 : -68,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: showBottomPill ? 1.0 : 0.0,
                            child: IgnorePointer(
                              ignoring: !showBottomPill,
                              child: Center(
                                child: Listener(
                                  onPointerDown: (_) =>
                                      setState(() => _scrubbingBottomBar = true),
                                  onPointerUp: (_) => setState(
                                    () => _scrubbingBottomBar = false,
                                  ),
                                  onPointerCancel: (_) => setState(
                                    () => _scrubbingBottomBar = false,
                                  ),
                                  child: widget.floatingBottomBar,
                                ),
                              ),
                            ),
                          ),
                        ),

                      // ---- Immersive Focus Mode Top Hover Control Capsule ----
                      if (widget.immersiveMode)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          top: _hoveringTopEdge ? 12 : -52,
                          left: 0,
                          right: 0,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 160),
                            opacity: _hoveringTopEdge ? 1.0 : 0.0,
                            child: IgnorePointer(
                              ignoring: !_hoveringTopEdge,
                              child: Center(
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.ribbonBg.withValues(alpha: 0.96),
                                    borderRadius: AppRadii.fullAll,
                                    border: Border.all(color: p.border),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: p.isDark ? 0.36 : 0.12,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (widget.onToggleFullscreen != null) ...[
                                        ReaderToolbarLabeledButton(
                                          icon: widget.isFullscreen
                                              ? AppIcons.fullScreenExit
                                              : AppIcons.fullScreen,
                                          label: widget.isFullscreen
                                              ? (AppLocalizations.of(context).exitFullscreen)
                                              : (AppLocalizations.of(context).fullscreen),
                                          active: widget.isFullscreen,
                                          palette: p,
                                          onPressed: widget.onToggleFullscreen!,
                                        ),
                                        ReaderRibbonDivider(palette: p),
                                      ],
                                      if (widget.onExitImmersiveMode != null)
                                        ReaderToolbarLabeledButton(
                                          icon: AppIcons.close,
                                          label: AppLocalizations.of(context).exitFocusEsc,
                                          palette: p,
                                          onPressed:
                                              widget.onExitImmersiveMode!,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                      // ---- Draggable Mini Audio Companion (when audio is active) ----
                      if (widget.showFloatingAudio)
                        Positioned.fill(
                          child: ReaderFloatingAudioWidget(
                            palette: p,
                            viewportSize: bodySize,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (widget.dockedBottomBar != null)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.border, width: 1)),
              ),
              child: widget.dockedBottomBar!,
            ),
        ],
      ),
    );
  }

  Widget _buildTopTabBar(ReaderWorkbenchPalette p, bool isZh) {
    final tabCfg = widget.tabBarConfig;
    final tabs = tabCfg?.tabs ??
        [ReaderTabItem(id: 'single', title: widget.documentTitle)];
    final activeId = tabCfg?.activeTabId ?? 'single';

    return Container(
      height: 38,
      color: p.topTabBarBg,
      child: Row(
        children: [
          // Brand Home Button -> Exits Reader Workspace back to Main Library
          Tooltip(
            message: AppLocalizations.of(context).backToLibrary,
            child: HoverButton(
              onPressed: tabCfg?.onExitWorkspace ?? widget.onExitReader,
              builder: (context, states) {
                return Container(
                  height: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  color: states.isHovered ? p.hoverBg : Colors.transparent,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppBrandIcon(size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'MediaNook',
                        style: TextStyle(
                          color: p.foreground,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Multi-Document Tab Strip + `+` Add Book Button
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final tab in tabs)
                      _DocumentTabChip(
                        tab: tab,
                        active: tab.id == activeId,
                        palette: p,
                        isZh: isZh,
                        onSelect: () => tabCfg?.onSelectTab(tab.id),
                        onDetach: tabCfg?.onDetachTab != null
                            ? () => tabCfg!.onDetachTab!(tab.id)
                            : null,
                        onClose: () {
                          if (tabCfg != null) {
                            tabCfg.onCloseTab(tab.id);
                          } else {
                            widget.onExitReader();
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),

          if (tabCfg?.addTabButtonBuilder != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 4),
              child: tabCfg!.addTabButtonBuilder!(p),
            )
          else if (widget.tabTrailingAction != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 4),
              child: widget.tabTrailingAction!,
            ),

          // Drag-to-move window blank area
          Expanded(
            child: DragToMoveArea(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onDoubleTap: _toggleMaximize,
                child: const SizedBox.expand(),
              ),
            ),
          ),

          // Reader Top-Bar AI Assistant Trigger
          Consumer(
            builder: (ctx, ref, _) {
              final aiOpen = ref.watch(
                aiAssistantProvider.select((s) => s.isDrawerOpen),
              );
              final l10n = AppLocalizations.of(ctx);
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: l10n.aiAssistantTooltip,
                  child: HoverButton(
                    key: const Key('reader_ai_assistant_btn'),
                    onPressed: () =>
                        ref.read(aiAssistantProvider.notifier).toggleDrawer(),
                    builder: (_, states) => AnimatedContainer(
                      duration: AppDurations.fast,
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: aiOpen
                            ? p.accent
                            : (states.isHovered ? p.hoverBg : p.activeItemBg),
                        borderRadius: AppRadii.fullAll,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            aiOpen ? AppIcons.botFilled : AppIcons.bot,
                            size: 13.5,
                            color: aiOpen ? Colors.white : p.accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            l10n.aiAssistantTitle,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: aiOpen ? Colors.white : p.foreground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          // Frameless Window Caption Buttons
          _ReaderWindowCaptionButton(
            icon: FluentIcons.chrome_minimize,
            foreground: p.foreground,
            isDark: p.isDark,
            onPressed: () {
              if (!_isWidgetTest) {
                WindowManager.instance.getCurrent()?.minimize();
              }
            },
          ),
          _ReaderWindowCaptionButton(
            icon: _isMaximized
                ? FluentIcons.chrome_restore
                : FluentIcons.checkbox,
            foreground: p.foreground,
            isDark: p.isDark,
            onPressed: _toggleMaximize,
          ),
          _ReaderWindowCaptionButton(
            icon: FluentIcons.chrome_close,
            foreground: p.foreground,
            isDark: p.isDark,
            isClose: true,
            onPressed: () {
              if (!_isWidgetTest) {
                WindowManager.instance.getCurrent()?.close();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRibbonToolbar(ReaderWorkbenchPalette p) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: p.ribbonBg,
        border: Border(
          bottom: BorderSide(color: p.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          for (final w in widget.ribbonLeading) w,
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.ribbonCenter,
                ),
              ),
            ),
          ),
          if (widget.ribbonTrailing.isNotEmpty) ...[
            ReaderRibbonDivider(palette: p),
            for (final w in widget.ribbonTrailing) w,
          ],
        ],
      ),
    );
  }
}

class _DocumentTabChip extends StatefulWidget {
  const _DocumentTabChip({
    required this.tab,
    required this.active,
    required this.palette,
    required this.isZh,
    required this.onSelect,
    required this.onClose,
    this.onDetach,
  });

  final ReaderTabItem tab;
  final bool active;
  final ReaderWorkbenchPalette palette;
  final bool isZh;
  final VoidCallback onSelect;
  final VoidCallback onClose;
  final VoidCallback? onDetach;

  @override
  State<_DocumentTabChip> createState() => _DocumentTabChipState();
}

class _DocumentTabChipState extends State<_DocumentTabChip> {
  static const double _detachThresholdPx = 36.0;

  final FlyoutController _tabMenuCtrl = FlyoutController();
  OverlayEntry? _dragGhostEntry;
  Offset? _dragStartGlobal;
  Offset? _dragCurrentGlobal;
  bool _readyToDetach = false;

  @override
  void dispose() {
    _removeDragGhost();
    _tabMenuCtrl.dispose();
    super.dispose();
  }

  void _removeDragGhost() {
    _dragGhostEntry?.remove();
    _dragGhostEntry = null;
  }

  void _updateDragGhost() {
    final pos = _dragCurrentGlobal;
    if (pos == null) return;
    if (_dragGhostEntry != null) {
      _dragGhostEntry!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final l10n = AppLocalizations.of(context);
    final pal = widget.palette;
    _dragGhostEntry = OverlayEntry(
      builder: (_) {
        final cur = _dragCurrentGlobal ?? pos;
        final ready = _readyToDetach;
        return Positioned(
          left: (cur.dx - 90).clamp(8.0, 4000.0),
          top: (cur.dy - 18).clamp(8.0, 4000.0),
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 260),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: pal.ribbonBg.withValues(alpha: 0.96),
                borderRadius: AppRadii.smAll,
                border: Border.all(
                  color: ready ? pal.accent : pal.border,
                  width: ready ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.tab.icon, size: 13, color: pal.accent),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.tab.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: pal.foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (ready) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          AppIcons.windowMultiple,
                          size: 12,
                          color: pal.accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          l10n.detachTabDragHint,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: pal.accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_dragGhostEntry!);
  }

  void _onPanStart(DragStartDetails details) {
    if (widget.onDetach == null) return;
    _dragStartGlobal = details.globalPosition;
    _dragCurrentGlobal = details.globalPosition;
    _readyToDetach = false;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (widget.onDetach == null || _dragStartGlobal == null) return;
    _dragCurrentGlobal = details.globalPosition;
    final dy = (details.globalPosition.dy - _dragStartGlobal!.dy).abs();
    final nextReady = dy >= _detachThresholdPx;
    if (nextReady != _readyToDetach) {
      setState(() => _readyToDetach = nextReady);
    }
    if (dy > 12) {
      _updateDragGhost();
    }
  }

  void _onPanEnd(DragEndDetails details) {
    final shouldDetach = _readyToDetach;
    _removeDragGhost();
    _dragStartGlobal = null;
    _dragCurrentGlobal = null;
    if (_readyToDetach) {
      setState(() => _readyToDetach = false);
    }
    if (shouldDetach) {
      widget.onDetach?.call();
    }
  }

  void _onPanCancel() {
    _removeDragGhost();
    _dragStartGlobal = null;
    _dragCurrentGlobal = null;
    if (_readyToDetach) {
      setState(() => _readyToDetach = false);
    }
  }

  void _showTabContextMenu(Offset globalPos) {
    if (widget.onDetach == null) return;
    final l10n = AppLocalizations.of(context);
    _tabMenuCtrl.showFlyout<void>(
      position: globalPos,
      builder: (ctx) => MenuFlyout(
        items: [
          MenuFlyoutItem(
            leading: const Icon(AppIcons.windowMultiple, size: 14),
            text: Text(l10n.detachTabToNewWindow),
            onPressed: () {
              Flyout.of(ctx).close();
              widget.onDetach?.call();
            },
          ),
          MenuFlyoutItem(
            leading: const Icon(AppIcons.close, size: 14),
            text: Text(l10n.closeTab),
            onPressed: () {
              Flyout.of(ctx).close();
              widget.onClose();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final active = widget.active;
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 3),
      child: FlyoutTarget(
        controller: _tabMenuCtrl,
        child: GestureDetector(
          key: Key('reader_doc_tab_${widget.tab.id}'),
          onPanStart: widget.onDetach != null ? _onPanStart : null,
          onPanUpdate: widget.onDetach != null ? _onPanUpdate : null,
          onPanEnd: widget.onDetach != null ? _onPanEnd : null,
          onPanCancel: widget.onDetach != null ? _onPanCancel : null,
          onSecondaryTapUp: widget.onDetach != null
              ? (d) => _showTabContextMenu(d.globalPosition)
              : null,
          child: HoverButton(
            onPressed: widget.onSelect,
            builder: (context, states) {
              final bg = active
                  ? palette.ribbonBg
                  : (states.isHovered ? palette.hoverBg : Colors.transparent);
              return Opacity(
                opacity: _readyToDetach ? 0.45 : 1.0,
                child: Container(
                  height: 32,
                  constraints: const BoxConstraints(minWidth: 118, maxWidth: 230),
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      topRight: Radius.circular(8),
                    ),
                    border: active
                        ? Border(
                            top: BorderSide(color: palette.border, width: 1),
                            left: BorderSide(color: palette.border, width: 1),
                            right: BorderSide(color: palette.border, width: 1),
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.tab.icon,
                        size: 11.5,
                        color: active ? palette.accent : palette.muted,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.tab.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active ? palette.foreground : palette.muted,
                            fontSize: 12.5,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: AppLocalizations.of(context).closeTab,
                        child: HoverButton(
                          onPressed: widget.onClose,
                          builder: (context, closeStates) => AnimatedContainer(
                            duration: AppDurations.fast,
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: closeStates.isHovered
                                  ? palette.muted.withValues(alpha: 0.18)
                                  : Colors.transparent,
                              borderRadius: AppRadii.xsAll,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              AppIcons.close,
                              size: 11,
                              color: palette.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Scrolls a reader TOC [ListView] with fixed [ReaderTocItemTile.itemExtent]
/// so that [activeIndex] sits comfortably around the upper-middle (~35%) of the
/// sidebar viewport.
void scrollReaderTocToIndex(
  ScrollController controller,
  int activeIndex, {
  bool animate = false,
  double verticalPadding = 4.0,
}) {
  if (activeIndex < 0 || !controller.hasClients) return;
  final pos = controller.position;
  if (!pos.hasViewportDimension) return;
  final itemTop = verticalPadding + activeIndex * ReaderTocItemTile.itemExtent;
  final target = (itemTop - pos.viewportDimension * 0.35)
      .clamp(0.0, pos.maxScrollExtent);
  if ((pos.pixels - target).abs() < 2.0) return;
  if (animate) {
    controller.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  } else {
    controller.jumpTo(target);
  }
}

/// Modern floating capsule progress bar with generous open breathing room on left/right:
/// - Prev/Next step buttons
/// - Percentage pill badge
/// - Custom slim interactive rounded scrubber track
/// - Clickable page-jump pill (`current / total`)
class ModernFloatingProgressPill extends StatefulWidget {
  const ModernFloatingProgressPill({
    super.key,
    required this.palette,
    required this.currentStepOneBased,
    required this.totalSteps,
    required this.onStepChanged,
    this.progressPercentText,
    this.onPrev,
    this.onNext,
    this.onTapPageJump,
  });

  final ReaderWorkbenchPalette palette;
  final int currentStepOneBased;
  final int totalSteps;
  final ValueChanged<int> onStepChanged;
  final String? progressPercentText;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onTapPageJump;

  @override
  State<ModernFloatingProgressPill> createState() =>
      _ModernFloatingProgressPillState();
}

class _ModernFloatingProgressPillState
    extends State<ModernFloatingProgressPill> {
  bool _hoveringTrack = false;
  bool _draggingTrack = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final total = math.max(1, widget.totalSteps);
    final cur = widget.currentStepOneBased.clamp(1, total);
    final fraction = total <= 1 ? 1.0 : ((cur - 1) / (total - 1)).clamp(0.0, 1.0);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: p.ribbonBg.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.38 : 0.10),
              blurRadius: 22,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            if (widget.onPrev != null)
              _PillCircleButton(
                icon: AppIcons.chevronLeft,
                palette: p,
                onPressed: widget.onPrev,
              ),
            if (widget.progressPercentText != null) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.activeItemBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  widget.progressPercentText!,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 12),

            // Sleek Custom Slim Scrubber Track
            Expanded(
              child: MouseRegion(
                cursor: total > 1
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onEnter: (_) => setState(() => _hoveringTrack = true),
                onExit: (_) => setState(() => _hoveringTrack = false),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = math.max(1.0, constraints.maxWidth);
                    void scrubAt(double dx) {
                      if (total <= 1) return;
                      final ratio = (dx / w).clamp(0.0, 1.0);
                      final target = (ratio * (total - 1)).round() + 1;
                      if (target != cur) {
                        widget.onStepChanged(target);
                      }
                    }

                    final activeThumb = _hoveringTrack || _draggingTrack;
                    final trackH = activeThumb ? 7.0 : 5.0;
                    final fillW = (fraction * w).clamp(0.0, w);

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => scrubAt(d.localPosition.dx),
                      onHorizontalDragStart: (d) {
                        setState(() => _draggingTrack = true);
                        scrubAt(d.localPosition.dx);
                      },
                      onHorizontalDragUpdate: (d) =>
                          scrubAt(d.localPosition.dx),
                      onHorizontalDragEnd: (_) =>
                          setState(() => _draggingTrack = false),
                      onHorizontalDragCancel: () =>
                          setState(() => _draggingTrack = false),
                      child: SizedBox(
                        height: 28,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.centerLeft,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              width: w,
                              height: trackH,
                              decoration: BoxDecoration(
                                color: p.muted.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(trackH),
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 80),
                              width: fillW,
                              height: trackH,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    p.accent.withValues(alpha: 0.82),
                                    p.accent,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(trackH),
                              ),
                            ),
                            if (total > 1)
                              Positioned(
                                left: (fillW - (activeThumb ? 7 : 5))
                                    .clamp(0.0, math.max(0.0, w - (activeThumb ? 14 : 10))),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 120),
                                  width: activeThumb ? 14 : 10,
                                  height: activeThumb ? 14 : 10,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: p.accent,
                                      width: activeThumb ? 3 : 2.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: p.accent.withValues(alpha: 0.30),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            const SizedBox(width: 12),
            HoverButton(
              onPressed: widget.onTapPageJump,
              builder: (context, states) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: states.isHovered ? p.hoverBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$cur / $total',
                  style: TextStyle(
                    color: states.isHovered ? p.accent : p.foreground,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (widget.onNext != null) ...[
              const SizedBox(width: 2),
              _PillCircleButton(
                icon: AppIcons.chevronRight,
                palette: p,
                onPressed: widget.onNext,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PillCircleButton extends StatelessWidget {
  const _PillCircleButton({
    required this.icon,
    required this.palette,
    this.onPressed,
  });

  final IconData icon;
  final ReaderWorkbenchPalette palette;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) => AnimatedContainer(
        duration: AppDurations.fast,
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: states.isHovered ? palette.hoverBg : Colors.transparent,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 14,
          color: onPressed == null
              ? palette.muted.withValues(alpha: 0.35)
              : palette.foreground,
        ),
      ),
    );
  }
}

class ReaderRibbonDivider extends StatelessWidget {
  const ReaderRibbonDivider({super.key, required this.palette});

  final ReaderWorkbenchPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 7),
      color: palette.border,
    );
  }
}

/// Clean icon button used in the reader ribbon toolbar & sidebar headers.
class ReaderToolbarIconButton extends StatelessWidget {
  const ReaderToolbarIconButton({
    super.key,
    required this.icon,
    required this.palette,
    required this.onPressed,
    this.tooltip,
    this.active = false,
    this.iconSize = 14.0,
  });

  final IconData icon;
  final ReaderWorkbenchPalette palette;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool active;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final Color bg;
        if (active) {
          bg = palette.activeItemBg;
        } else if (enabled && states.isHovered) {
          bg = palette.hoverBg;
        } else {
          bg = Colors.transparent;
        }

        final Color fg;
        if (!enabled) {
          fg = palette.muted.withValues(alpha: 0.4);
        } else if (active) {
          fg = palette.accent;
        } else {
          fg = palette.foreground.withValues(alpha: 0.85);
        }

        return AnimatedContainer(
          duration: AppDurations.fast,
          width: 32,
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.smAll,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize + 1.5, color: fg),
        );
      },
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Labeled dropdown chip in the reader ribbon (e.g. `Aa 字体 ▾`, `🎨 主题 ▾`).
class ReaderToolbarDropdownChip extends StatelessWidget {
  const ReaderToolbarDropdownChip({
    super.key,
    required this.label,
    required this.palette,
    required this.controller,
    required this.onPressed,
    this.leadingText,
    this.leadingIcon,
    this.leadingSwatchColor,
    this.tooltip,
    this.active = false,
  });

  final String label;
  final String? leadingText;
  final IconData? leadingIcon;
  final Color? leadingSwatchColor;
  final String? tooltip;
  final bool active;
  final ReaderWorkbenchPalette palette;
  final FlyoutController controller;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = active
        ? palette.accent
        : (enabled
            ? palette.foreground.withValues(alpha: 0.9)
            : palette.muted.withValues(alpha: 0.5));
    final iconColor = active
        ? palette.accent
        : (enabled ? palette.muted : palette.muted.withValues(alpha: 0.45));

    final chip = FlyoutTarget(
      controller: controller,
      child: HoverButton(
        onPressed: onPressed,
        builder: (context, states) {
          final bg = active
              ? palette.activeItemBg
              : (enabled && states.isHovered
                  ? palette.hoverBg
                  : Colors.transparent);
          return AnimatedContainer(
            duration: AppDurations.fast,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            padding: const EdgeInsets.symmetric(horizontal: 9.5),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadii.smAll,
              border: active
                  ? Border.all(
                      color: palette.accent.withValues(alpha: 0.32),
                      width: 1,
                    )
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leadingSwatchColor != null) ...[
                  Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: leadingSwatchColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: palette.foreground.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ] else if (leadingText != null) ...[
                  Text(
                    leadingText!,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 5),
                ] else if (leadingIcon != null) ...[
                  Icon(leadingIcon!, size: 14.5, color: iconColor),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  AppIcons.chevronDown,
                  size: 12,
                  color: iconColor,
                ),
              ],
            ),
          );
        },
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: chip);
    }
    return chip;
  }
}

/// Compact icon + label button used inside floating reader capsules (e.g. Focus Mode fullscreen / exit controls).
class ReaderToolbarLabeledButton extends StatelessWidget {
  const ReaderToolbarLabeledButton({
    super.key,
    required this.icon,
    required this.label,
    required this.palette,
    required this.onPressed,
    this.active = false,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onPressed;
  final bool active;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final bg = active
            ? palette.activeItemBg
            : (states.isHovered ? palette.hoverBg : Colors.transparent);
        final fg = active
            ? palette.accent
            : palette.foreground.withValues(alpha: 0.88);
        return AnimatedContainer(
          duration: AppDurations.fast,
          height: 28,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.fullAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// Toggleable text/icon pill on the ribbon toolbar (e.g. `封面偏移`, `跨页独占`).
class ReaderToolbarToggleChip extends StatelessWidget {
  const ReaderToolbarToggleChip({
    super.key,
    required this.label,
    required this.active,
    required this.palette,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final bool active;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final pill = HoverButton(
      onPressed: onTap,
      builder: (context, states) => AnimatedContainer(
        duration: AppDurations.fast,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 2.5),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active
              ? palette.activeItemBg
              : (states.isHovered ? palette.hoverBg : Colors.transparent),
          borderRadius: AppRadii.fullAll,
          border: Border.all(
            color: active ? palette.accent : palette.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: active ? palette.accent : palette.foreground,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: pill);
    }
    return pill;
  }
}

/// Styled TOC list row.
class ReaderTocItemTile extends StatelessWidget {
  /// Fixed outer vertical extent (`height: 35` + `1.5` top + `1.5` bottom).
  static const double itemExtent = 38.0;

  const ReaderTocItemTile({
    super.key,
    required this.title,
    required this.palette,
    required this.selected,
    required this.onTap,
    this.depth = 0,
    this.isGroupHeader = false,
    this.isExpanded = true,
    this.onToggleExpand,
    this.trailingText,
  });

  final String title;
  final ReaderWorkbenchPalette palette;
  final bool selected;
  final VoidCallback onTap;
  final int depth;
  final bool isGroupHeader;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final leftIndent = (depth * 14.0).clamp(0.0, 42.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(8 + leftIndent, 1.5, 8, 1.5),
      child: HoverButton(
        onPressed: onTap,
        builder: (context, states) {
          final bg = selected
              ? palette.activeItemBg
              : (states.isHovered ? palette.hoverBg : Colors.transparent);
          final textColor = selected
              ? palette.accent
              : (isGroupHeader
                  ? palette.foreground
                  : palette.foreground.withValues(alpha: 0.78));

          return AnimatedContainer(
            duration: AppDurations.fast,
            height: 35,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadii.smAll,
            ),
            child: Row(
              children: [
                if (isGroupHeader) ...[
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggleExpand ?? onTap,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        isExpanded
                            ? AppIcons.chevronDown
                            : AppIcons.chevronRight,
                        size: 13,
                        color: palette.muted,
                      ),
                    ),
                  ),
                ] else if (selected) ...[
                  Container(
                    width: 3,
                    height: 14,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: 11),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: isGroupHeader ? 13 : 12.5,
                      fontWeight: selected || isGroupHeader
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                if (trailingText != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    trailingText!,
                    style: TextStyle(
                      color: selected ? palette.accent : palette.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 2x2 Reading Statistics summary card in the Right Inspector Sidebar.
class ReaderStatsSummaryCard extends StatelessWidget {
  const ReaderStatsSummaryCard({
    super.key,
    required this.palette,
    required this.readDurationText,
    required this.progressPercentText,
    required this.speedText,
    required this.bookmarkCountText,
    required this.isZh,
  });

  final ReaderWorkbenchPalette palette;
  final String readDurationText;
  final String progressPercentText;
  final String speedText;
  final String bookmarkCountText;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: palette.statsCardBg,
        borderRadius: AppRadii.mdAll,
        border: Border.all(
          color: palette.border.withValues(alpha: 0.7),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _StatMetricCell(
                    palette: palette,
                    icon: AppIcons.clock,
                    label: AppLocalizations.of(context).readTime,
                    value: readDurationText,
                  ),
                ),
                Container(width: 1, color: palette.border),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatMetricCell(
                    palette: palette,
                    icon: AppIcons.singlePage,
                    label: AppLocalizations.of(context).progress,
                    value: progressPercentText,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Container(height: 1, color: palette.border),
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _StatMetricCell(
                    palette: palette,
                    icon: AppIcons.stats,
                    label: AppLocalizations.of(context).speed,
                    value: speedText,
                  ),
                ),
                Container(width: 1, color: palette.border),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatMetricCell(
                    palette: palette,
                    icon: AppIcons.bookmark,
                    label: AppLocalizations.of(context).bookmarks,
                    value: bookmarkCountText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatMetricCell extends StatelessWidget {
  const _StatMetricCell({
    required this.palette,
    required this.icon,
    required this.label,
    required this.value,
  });

  final ReaderWorkbenchPalette palette;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 11, color: palette.muted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 11.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.foreground,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Bookmark card item inside `我的书签`.
class ReaderBookmarkTile extends StatelessWidget {
  const ReaderBookmarkTile({
    super.key,
    required this.palette,
    required this.title,
    required this.metaSubtitle,
    required this.highlighted,
    required this.onTap,
    required this.onDelete,
    this.excerpt,
  });

  final ReaderWorkbenchPalette palette;
  final String title;
  final String metaSubtitle;
  final String? excerpt;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: HoverButton(
        onPressed: onTap,
        builder: (context, states) {
          final bg = highlighted
              ? palette.activeItemBg
              : (states.isHovered ? palette.hoverBg : Colors.transparent);
          return AnimatedContainer(
            duration: AppDurations.fast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadii.smAll,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 9),
                  child: Icon(
                    highlighted ? AppIcons.bookmarkFilled : AppIcons.bookmark,
                    size: 15,
                    color: highlighted ? palette.accent : palette.muted,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: highlighted
                              ? palette.accent
                              : palette.foreground,
                          fontSize: 12.5,
                          fontWeight:
                              highlighted ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        metaSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.muted,
                          fontSize: 11,
                        ),
                      ),
                      if (excerpt != null && excerpt!.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          excerpt!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.muted.withValues(alpha: 0.85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Tooltip(
                  message: AppLocalizations.of(context).deleteBookmark,
                  child: HoverButton(
                    onPressed: onDelete,
                    builder: (context, btnStates) => AnimatedContainer(
                      duration: AppDurations.fast,
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: btnStates.isHovered
                            ? palette.muted.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: AppRadii.xsAll,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        btnStates.isHovered ? AppIcons.delete : AppIcons.more,
                        size: 14,
                        color: palette.muted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RightSidebarDecoratedHost extends StatelessWidget {
  const _RightSidebarDecoratedHost({
    required this.palette,
    required this.child,
  });

  final ReaderWorkbenchPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 116,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _MistyMountainPainter(palette: palette),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

class _MistyMountainPainter extends CustomPainter {
  const _MistyMountainPainter({required this.palette});

  final ReaderWorkbenchPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final farMountain = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.22, h * 0.42, w * 0.46, h * 0.64)
      ..quadraticBezierTo(w * 0.74, h * 0.20, w * 0.92, h * 0.44)
      ..lineTo(w, h * 0.36)
      ..lineTo(w, h)
      ..close();

    final nearMountain = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.84)
      ..quadraticBezierTo(w * 0.32, h * 0.58, w * 0.58, h * 0.76)
      ..quadraticBezierTo(w * 0.82, h * 0.46, w, h * 0.62)
      ..lineTo(w, h)
      ..close();

    final baseTint = palette.isDark
        ? palette.accent
        : const Color(0xFF94AECF);

    canvas.drawPath(
      farMountain,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            baseTint.withValues(alpha: palette.isDark ? 0.08 : 0.16),
            baseTint.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      nearMountain,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            baseTint.withValues(alpha: palette.isDark ? 0.12 : 0.22),
            baseTint.withValues(alpha: 0.04),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _MistyMountainPainter oldDelegate) =>
      oldDelegate.palette.isDark != palette.isDark;
}

class _ReaderWindowCaptionButton extends StatelessWidget {
  const _ReaderWindowCaptionButton({
    required this.icon,
    required this.foreground,
    required this.isDark,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final Color foreground;
  final bool isDark;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        Color bg = Colors.transparent;
        Color fg = foreground.withValues(alpha: 0.85);
        if (isClose) {
          if (states.isPressed) {
            bg = const Color(0xFFB3261E);
            fg = Colors.white;
          } else if (states.isHovered) {
            bg = const Color(0xFFC42B1C);
            fg = Colors.white;
          }
        } else if (states.isPressed) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.black.withValues(alpha: 0.08);
        } else if (states.isHovered) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05);
        }
        return Container(
          width: 44,
          height: double.infinity,
          color: bg,
          alignment: Alignment.center,
          child: Icon(icon, size: 9.5, color: fg),
        );
      },
    );
  }
}

/// Opens a Fluent flyout strictly below its ribbon button like a native dropdown
/// so it never covers the top toolbar.
Future<T?> showReaderDropdownFlyout<T>({
  required FlyoutController controller,
  required WidgetBuilder builder,
  FlyoutPlacementMode placement = FlyoutPlacementMode.bottomCenter,
}) {
  return controller.showFlyout<T>(
    placementMode: placement,
    additionalOffset: 6.0,
    barrierColor: Colors.transparent,
    builder: builder,
  );
}

String formatReadDuration(int totalSeconds, AppLocalizations l10n) {
  if (totalSeconds < 60) {
    return l10n.ui1Min2;
  }
  final totalMinutes = totalSeconds ~/ 60;
  final hours = totalMinutes ~/ 60;
  final mins = totalMinutes % 60;
  if (hours == 0) {
    return l10n.durationMinutes(mins);
  }
  if (mins == 0) {
    return l10n.durationHours(hours);
  }
  return l10n.durationHoursMinutes(hours, mins);
}

String formatRelativeBookmarkTime(DateTime dt, AppLocalizations l10n) {
  final local = dt.toLocal();
  final now = DateTime.now();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final hm = '$hh:$mm';

  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(local.year, local.month, local.day);
  final diffDays = today.difference(targetDay).inDays;

  if (diffDays == 0) {
    return l10n.timestampToday(hm);
  }
  if (diffDays == 1) {
    return l10n.timestampYesterday(hm);
  }
  if (diffDays == 2) {
    return l10n.timestampTwoDaysAgo(hm);
  }
  return '${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hm';
}
