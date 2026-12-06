import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/ai/ai_assistant_controller.dart';
import '../../../core/l10n/app_localizations.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'ai_assistant_drawer.dart';

/// Tracks how many [ReaderWorkbenchShell] instances (Book / PDF / Comic readers)
/// are currently mounted with their own native top-bar AI Assistant trigger,
/// so [GlobalAiAssistantHost] never renders a duplicate floating button on top.
final ValueNotifier<int> activeReaderAiTriggerCount = ValueNotifier<int>(0);

/// Lightweight [NavigatorObserver] tracking whether any route is currently
/// pushed above the root shell (e.g. readers, video player, detail pages).
class AiRouteDepthObserver extends NavigatorObserver {
  final ValueNotifier<int> pushedDepth = ValueNotifier<int>(0);

  void _sync() {
    final canPop = navigator?.canPop() ?? false;
    final next = canPop ? 1 : 0;
    if (pushedDepth.value != next) {
      pushedDepth.value = next;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _sync();
  }
}

/// Application-wide AI Copilot host placed inside `FluentApp.builder`:
/// - Registers global `Ctrl+Shift+A` shortcut across EVERY page & reader.
/// - Renders the collapsible right-side [AiAssistantDrawer] below the 54px
///   top caption bar on EVERY page without disturbing reading/playback state.
/// - Renders a discreet Sky-Glass floating AI button on pushed pages that do
///   not mount their own top-bar AI trigger (e.g. Video Player, Audio Now
///   Playing, Online Detail, Collection views, Detached Player).
class GlobalAiAssistantHost extends ConsumerStatefulWidget {
  const GlobalAiAssistantHost({
    super.key,
    required this.navigatorKey,
    required this.routeObserver,
    required this.isDetachedWindow,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final AiRouteDepthObserver routeObserver;
  final bool isDetachedWindow;
  final Widget child;

  @override
  ConsumerState<GlobalAiAssistantHost> createState() =>
      _GlobalAiAssistantHostState();
}

class _GlobalAiAssistantHostState extends ConsumerState<GlobalAiAssistantHost> {
  bool _visibilityRebuildScheduled = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalShortcut);
    widget.routeObserver.pushedDepth.addListener(_onTriggerVisibilityChanged);
    activeReaderAiTriggerCount.addListener(_onTriggerVisibilityChanged);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalShortcut);
    widget.routeObserver.pushedDepth.removeListener(_onTriggerVisibilityChanged);
    activeReaderAiTriggerCount.removeListener(_onTriggerVisibilityChanged);
    super.dispose();
  }

  void _onTriggerVisibilityChanged() {
    if (!mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      setState(() {});
      return;
    }
    if (_visibilityRebuildScheduled) return;
    _visibilityRebuildScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityRebuildScheduled = false;
      if (mounted) setState(() {});
    });
  }

  bool _handleGlobalShortcut(KeyEvent event) {
    if (!mounted) return false;
    if (event is! KeyDownEvent) return false;
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final ctrlHeld = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    final shiftHeld = keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
    if (ctrlHeld && shiftHeld && event.logicalKey == LogicalKeyboardKey.keyA) {
      ref.read(aiAssistantProvider.notifier).toggleDrawer();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final aiDrawerOpen = ref.watch(
      aiAssistantProvider.select((s) => s.isDrawerOpen),
    );
    final hasPushedRoute =
        widget.isDetachedWindow || widget.routeObserver.pushedDepth.value > 0;
    final hasInlineReaderTrigger = activeReaderAiTriggerCount.value > 0;
    final showFloatingTrigger =
        !aiDrawerOpen && hasPushedRoute && !hasInlineReaderTrigger;

    return Stack(
      children: [
        widget.child,
        if (aiDrawerOpen)
          Positioned(
            top: 54,
            right: 0,
            bottom: 0,
            width: AiAssistantDrawer.panelWidth,
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder: (_) => AiAssistantDrawer(
                    dialogContextResolver: () =>
                        widget.navigatorKey.currentContext,
                  ),
                ),
              ],
            ),
          ),
        if (showFloatingTrigger)
          Positioned(
            right: 18,
            bottom: 84,
            child: _GlobalFloatingAiPill(
              onTap: () => ref.read(aiAssistantProvider.notifier).openDrawer(),
            ),
          ),
      ],
    );
  }
}

class _GlobalFloatingAiPill extends StatefulWidget {
  const _GlobalFloatingAiPill({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_GlobalFloatingAiPill> createState() => _GlobalFloatingAiPillState();
}

class _GlobalFloatingAiPillState extends State<_GlobalFloatingAiPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final l10n = AppLocalizations.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const Key('global_ai_floating_btn'),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: EdgeInsets.symmetric(
            horizontal: _hovered ? 12 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: _hovered
                ? pal.accent
                : pal.elevatedSurface.withValues(alpha: 0.92),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: _hovered
                  ? pal.accent
                  : pal.accent.withValues(alpha: pal.isDark ? 0.42 : 0.30),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: pal.isDark ? 0.35 : 0.14),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                AppIcons.botFilled,
                size: 16,
                color: _hovered ? Colors.white : pal.accent,
              ),
              if (_hovered) ...[
                const SizedBox(width: 6),
                Text(
                  l10n.aiAssistantTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
