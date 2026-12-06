import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/audio_player/system_media_coordinator.dart';
import '../../../domain/datasources/system_media_control_service.dart';

/// Root desktop ergonomic listener that unifies:
/// - Mouse side buttons (`kBackMouseButton` / `kForwardMouseButton`)
/// - `Alt + ←` / `Alt + →` and `BrowserBack` / `BrowserForward` keys
/// - Hardware multimedia keys (`MediaPlayPause`, `MediaPlay`, `MediaPause`,
///   `MediaStop`, `MediaTrackNext`, `MediaTrackPrevious`)
/// - Global background audio shortcuts (`Ctrl + Alt + Space` / `←` / `→`)
///
/// Works seamlessly alongside native Win32 `WM_APPCOMMAND` & Windows 11 SMTC
/// commands via [SystemMediaCoordinator]'s built-in duplicate suppression.
class DesktopShortcutsScope extends ConsumerStatefulWidget {
  const DesktopShortcutsScope({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.onRootBack,
    this.onRootForward,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final bool Function()? onRootBack;
  final bool Function()? onRootForward;

  @override
  ConsumerState<DesktopShortcutsScope> createState() =>
      _DesktopShortcutsScopeState();
}

class _DesktopShortcutsScopeState extends ConsumerState<DesktopShortcutsScope> {
  SystemMediaCoordinator? _coordinator;
  late final DesktopNavigationDelegate _navDelegate;

  @override
  void initState() {
    super.initState();
    _navDelegate = DesktopNavigationDelegate(
      onBack: _performNavigateBack,
      onForward: _performNavigateForward,
    );
    _coordinator = ref.read(systemMediaCoordinatorProvider);
    _coordinator!.setNavigationDelegate(_navDelegate);
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _coordinator?.setNavigationDelegate(null);
    super.dispose();
  }

  bool _performNavigateBack() {
    if (!mounted) return false;
    final nav = widget.navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      unawaited(nav.maybePop());
      return true;
    }
    return widget.onRootBack?.call() ?? false;
  }

  bool _performNavigateForward() {
    if (!mounted) return false;
    final nav = widget.navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      return false;
    }
    return widget.onRootForward?.call() ?? false;
  }

  void _handlePointerDown(PointerDownEvent event) {
    final coordinator = _coordinator;
    if (coordinator == null) return;
    if ((event.buttons & kBackMouseButton) != 0) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.navigateBack));
    } else if ((event.buttons & kForwardMouseButton) != 0) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.navigateForward));
    }
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    final coordinator = _coordinator;
    if (coordinator == null) return false;

    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final altHeld = keys.contains(LogicalKeyboardKey.altLeft) ||
        keys.contains(LogicalKeyboardKey.altRight);
    final ctrlHeld = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);

    // 1. Hardware multimedia keys (always active across all tabs & readers)
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.playPause));
      return true;
    }
    if (key == LogicalKeyboardKey.mediaPlay) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.play));
      return true;
    }
    if (key == LogicalKeyboardKey.mediaPause) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.pause));
      return true;
    }
    if (key == LogicalKeyboardKey.mediaStop) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.stop));
      return true;
    }
    if (key == LogicalKeyboardKey.mediaTrackNext) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.next));
      return true;
    }
    if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.previous));
      return true;
    }

    // 2. Global background audio keyboard shortcuts: Ctrl + Alt + Space / ← / →
    if (ctrlHeld && altHeld) {
      if (key == LogicalKeyboardKey.space) {
        unawaited(coordinator.dispatchCommand(SystemMediaCommand.playPause));
        return true;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        unawaited(coordinator.dispatchCommand(SystemMediaCommand.next));
        return true;
      }
      if (key == LogicalKeyboardKey.arrowLeft) {
        unawaited(coordinator.dispatchCommand(SystemMediaCommand.previous));
        return true;
      }
    }

    // 3. Browser Back / Forward keys & Alt+← / Alt+→
    if (key == LogicalKeyboardKey.browserBack ||
        (altHeld && !ctrlHeld && key == LogicalKeyboardKey.arrowLeft)) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.navigateBack));
      return true;
    }
    if (key == LogicalKeyboardKey.browserForward ||
        (altHeld && !ctrlHeld && key == LogicalKeyboardKey.arrowRight)) {
      unawaited(coordinator.dispatchCommand(SystemMediaCommand.navigateForward));
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Keep coordinator alive and listening to AudioPlaybackController + SMTC.
    ref.watch(systemMediaCoordinatorProvider);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      child: widget.child,
    );
  }
}
