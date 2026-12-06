import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_localizations.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// Shared desktop scroll behavior enabling mouse click-and-drag scrolling
/// alongside touch and trackpad gestures across horizontal shelves and strips.
class DesktopHorizontalScrollBehavior extends FluentScrollBehavior {
  const DesktopHorizontalScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.unknown,
      };
}

/// Unified Windows desktop horizontal scroll container supporting:
/// - Mouse click-and-drag scrolling (`DesktopHorizontalScrollBehavior`)
/// - Native horizontal wheel / trackpad & `Shift + Wheel` (plus optional direct
///   wheel scrolling for standalone chip/pill bars via [wheelWithoutShift])
/// - Subtle left/right edge fade gradients when overflow exists
/// - Auto-hiding floating circular `<` / `>` step scroll buttons tuned for both
///   standard Sky-Glass surfaces and dark cinema overlays ([darkSurface])
class DesktopHorizontalScrollView extends StatefulWidget {
  const DesktopHorizontalScrollView({
    super.key,
    required Widget this.child,
    this.controller,
    this.padding,
    this.height,
    this.showNavArrows = true,
    this.showEdgeFade = true,
    this.fadeColor,
    this.darkSurface = false,
    this.arrowSize = 32,
    this.arrowInset = 8,
    this.fadeWidth = 44,
    this.minStep = 240,
    this.wheelWithoutShift = false,
    this.scrollKey,
    this.leftArrowKey,
    this.rightArrowKey,
  })  : itemCount = null,
        itemBuilder = null,
        separatorBuilder = null;

  const DesktopHorizontalScrollView.builder({
    super.key,
    required int this.itemCount,
    required IndexedWidgetBuilder this.itemBuilder,
    this.separatorBuilder,
    this.controller,
    this.padding,
    this.height,
    this.showNavArrows = true,
    this.showEdgeFade = true,
    this.fadeColor,
    this.darkSurface = false,
    this.arrowSize = 36,
    this.arrowInset = 12,
    this.fadeWidth = 56,
    this.minStep = 320,
    this.wheelWithoutShift = false,
    this.scrollKey,
    this.leftArrowKey,
    this.rightArrowKey,
  }) : child = null;

  final Widget? child;
  final int? itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final bool showNavArrows;
  final bool showEdgeFade;
  final Color? fadeColor;
  final bool darkSurface;
  final double arrowSize;
  final double arrowInset;
  final double fadeWidth;
  final double minStep;
  final bool wheelWithoutShift;
  final Key? scrollKey;
  final Key? leftArrowKey;
  final Key? rightArrowKey;

  @override
  State<DesktopHorizontalScrollView> createState() =>
      _DesktopHorizontalScrollViewState();
}

class _DesktopHorizontalScrollViewState
    extends State<DesktopHorizontalScrollView> {
  ScrollController? _ownedController;
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  ScrollController get _scrollCtrl =>
      widget.controller ?? (_ownedController ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_syncScrollEdges);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollEdges());
  }

  @override
  void didUpdateWidget(covariant DesktopHorizontalScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownedController)
          ?.removeListener(_syncScrollEdges);
      if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      }
      _scrollCtrl.addListener(_syncScrollEdges);
    }
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.child != widget.child) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollEdges());
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_syncScrollEdges);
    _ownedController?.dispose();
    super.dispose();
  }

  void _syncScrollEdges() {
    if (!mounted || !_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final nextLeft = pos.pixels > 2.0;
    final nextRight = pos.maxScrollExtent - pos.pixels > 2.0;
    if (nextLeft != _canScrollLeft || nextRight != _canScrollRight) {
      setState(() {
        _canScrollLeft = nextLeft;
        _canScrollRight = nextRight;
      });
    }
  }

  void _scrollByStep(int direction) {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final step = math.max(widget.minStep, pos.viewportDimension * 0.72);
    final target = (pos.pixels + step * direction).clamp(
      0.0,
      pos.maxScrollExtent,
    );
    _scrollCtrl.animateTo(
      target,
      duration: AppDurations.slow,
      curve: AppDurations.curve,
    );
  }

  void _handlePointerSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent || !_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.maxScrollExtent <= 0) return;

    double delta = 0;
    if (signal.scrollDelta.dx.abs() > 0.01) {
      delta = signal.scrollDelta.dx;
    } else if (signal.scrollDelta.dy.abs() > 0.01 &&
        (widget.wheelWithoutShift ||
            HardwareKeyboard.instance.isShiftPressed)) {
      delta = signal.scrollDelta.dy;
    }
    if (delta == 0) return;

    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    if ((target - pos.pixels).abs() > 0.5) {
      _scrollCtrl.jumpTo(target);
    }
  }

  Widget _buildScrollable() {
    if (widget.itemBuilder != null && widget.itemCount != null) {
      if (widget.separatorBuilder != null) {
        return ListView.separated(
          key: widget.scrollKey,
          controller: _scrollCtrl,
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          itemCount: widget.itemCount!,
          separatorBuilder: widget.separatorBuilder!,
          itemBuilder: widget.itemBuilder!,
        );
      }
      return ListView.builder(
        key: widget.scrollKey,
        controller: _scrollCtrl,
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        itemCount: widget.itemCount!,
        itemBuilder: widget.itemBuilder!,
      );
    }

    return SingleChildScrollView(
      key: widget.scrollKey,
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: widget.child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final effectiveFadeColor = widget.fadeColor ??
        (widget.darkSurface ? const Color(0xFF0E121B) : pal.canvas);

    final scrollable = Listener(
      onPointerSignal: _handlePointerSignal,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          _syncScrollEdges();
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _syncScrollEdges();
            return false;
          },
          child: ScrollConfiguration(
            behavior: const DesktopHorizontalScrollBehavior(),
            child: _buildScrollable(),
          ),
        ),
      ),
    );

    Widget content;
    if (!widget.showNavArrows && !widget.showEdgeFade) {
      content = scrollable;
    } else {
      content = Stack(
        children: [
          scrollable,
          if (widget.showEdgeFade && _canScrollLeft)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: widget.fadeWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        effectiveFadeColor.withValues(alpha: 0.92),
                        effectiveFadeColor.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.showNavArrows && _canScrollLeft)
            Positioned(
              left: widget.arrowInset,
              top: 0,
              bottom: 0,
              child: Center(
                child: _DesktopScrollArrowButton(
                  key: widget.leftArrowKey,
                  icon: AppIcons.chevronLeft,
                  tooltip: l10n.scrollLeft,
                  size: widget.arrowSize,
                  darkSurface: widget.darkSurface,
                  onPressed: () => _scrollByStep(-1),
                ),
              ),
            ),
          if (widget.showEdgeFade && _canScrollRight)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: widget.fadeWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        effectiveFadeColor.withValues(alpha: 0.92),
                        effectiveFadeColor.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.showNavArrows && _canScrollRight)
            Positioned(
              right: widget.arrowInset,
              top: 0,
              bottom: 0,
              child: Center(
                child: _DesktopScrollArrowButton(
                  key: widget.rightArrowKey,
                  icon: AppIcons.chevronRight,
                  tooltip: l10n.scrollRight,
                  size: widget.arrowSize,
                  darkSurface: widget.darkSurface,
                  onPressed: () => _scrollByStep(1),
                ),
              ),
            ),
        ],
      );
    }

    if (widget.height != null) {
      return SizedBox(height: widget.height, child: content);
    }
    return content;
  }
}

class _DesktopScrollArrowButton extends StatefulWidget {
  const _DesktopScrollArrowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.darkSurface,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final bool darkSurface;
  final VoidCallback onPressed;

  @override
  State<_DesktopScrollArrowButton> createState() =>
      _DesktopScrollArrowButtonState();
}

class _DesktopScrollArrowButtonState extends State<_DesktopScrollArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final bg = widget.darkSurface
        ? (_hovered ? const Color(0xF0222938) : const Color(0xD9151923))
        : (_hovered ? pal.surface3 : pal.elevatedSurface);
    final border = widget.darkSurface
        ? (_hovered
            ? pal.accentOnDark.withValues(alpha: 0.65)
            : Colors.white.withValues(alpha: 0.18))
        : (_hovered
            ? pal.accent.withValues(alpha: 0.45)
            : pal.borderHover);
    final iconColor = widget.darkSurface
        ? (_hovered ? pal.accentGlowOnDark : Colors.white)
        : (_hovered ? pal.accentText : pal.textPrimary);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: border),
              boxShadow: pal.restingShadow(),
            ),
            child: Icon(
              widget.icon,
              size: math.max(13, widget.size * 0.45),
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}
