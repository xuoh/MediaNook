import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';

/// Controller driving an [AnchoredList] from outside.
class AnchoredListController {
  _AnchoredListState? _state;

  /// Index of the item currently visible at the top of the viewport.
  int get topIndex => _state?._top ?? 0;

  /// True when the viewport is scrolled within [tolerance] px of the very top.
  bool get isAtStart {
    final s = _state;
    if (s == null || !s._scroll.hasClients) return true;
    if (s.widget.itemCount <= 0) return true;
    if (s._top > 0 || !s._mounted.containsKey(0)) return false;
    final pos = s._scroll.position;
    if (!pos.minScrollExtent.isFinite) return false;
    return pos.pixels <= pos.minScrollExtent + 8;
  }

  /// True when the viewport is scrolled within [tolerance] px of the very end.
  bool get isAtEnd {
    final s = _state;
    if (s == null || !s._scroll.hasClients) return false;
    if (s.widget.itemCount <= 0) return true;
    if (!s._mounted.containsKey(s.widget.itemCount - 1)) return false;
    final pos = s._scroll.position;
    if (!pos.maxScrollExtent.isFinite) return false;
    return pos.pixels + 12 >= pos.maxScrollExtent;
  }

  /// Immediately anchors the viewport at [index] without measuring prior items.
  void jumpTo(int index) => _state?._jumpTo(index);

  /// Scrolls vertically by [delta] logical pixels.
  void scrollBy(
    double delta, {
    bool animate = true,
    Duration duration = const Duration(milliseconds: 180),
  }) =>
      _state?._scrollBy(delta, animate, duration: duration);

  /// Immediately advances scroll offset by [delta] logical pixels for
  /// vsync-driven auto-scroll. Returns `false` once the end of the list is reached.
  bool scrollByContinuous(double delta) =>
      _state?._scrollByContinuous(delta) ?? false;

  /// Scrolls vertically by [fraction] of the viewport height.
  void scrollByViewport(
    double fraction, {
    bool animate = true,
    Duration duration = const Duration(milliseconds: 200),
  }) {
    final state = _state;
    if (state == null || !state._scroll.hasClients) return;
    state._scrollBy(
      state._scroll.position.viewportDimension * fraction,
      animate,
      duration: duration,
    );
  }

  void jumpToStart() => _state?._jumpTo(0);

  void jumpToEnd() {
    final state = _state;
    if (state != null && state.widget.itemCount > 0) {
      state._jumpTo(state.widget.itemCount - 1);
    }
  }
}

/// A vertical scroll view of variable-height items (such as Webtoon strips)
/// that can open or jump directly to any [initialIndex] without measuring
/// preceding items, growing in both directions from a center sliver key.
class AnchoredList extends StatefulWidget {
  const AnchoredList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.initialIndex = 0,
    this.controller,
    this.onTopIndexChanged,
    this.onUserScroll,
    this.header,
    this.footer,
    this.padding = EdgeInsets.zero,
    this.physics,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final int initialIndex;
  final AnchoredListController? controller;
  final ValueChanged<int>? onTopIndexChanged;
  final VoidCallback? onUserScroll;
  final Widget? header;
  final Widget? footer;
  final EdgeInsets padding;
  final ScrollPhysics? physics;

  @override
  State<AnchoredList> createState() => _AnchoredListState();
}

class _AnchoredListState extends State<AnchoredList> {
  final ScrollController _scroll = ScrollController();
  final Map<int, BuildContext> _mounted = {};
  late int _anchor;
  late int _top;
  int _generation = 0;
  bool _checkScheduled = false;
  double? _pendingScrollTarget;
  int _scrollAnimToken = 0;

  int _clamp(int index) => index.clamp(0, math.max(0, widget.itemCount - 1));

  @override
  void initState() {
    super.initState();
    _anchor = _clamp(widget.initialIndex);
    _top = _anchor;
    widget.controller?._state = this;
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(AnchoredList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._state = null;
      widget.controller?._state = this;
    }
    if (_anchor >= widget.itemCount) {
      _anchor = _clamp(_anchor);
      _generation++;
      _scheduleCheck();
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) {
      widget.controller?._state = null;
    }
    _scroll.dispose();
    super.dispose();
  }

  void _jumpTo(int index) {
    if (widget.itemCount <= 0) return;
    final target = _clamp(index);
    _pendingScrollTarget = null;
    _scrollAnimToken++;
    setState(() {
      _anchor = target;
      _generation++;
    });
    _setTop(target);
    _scheduleCheck();
  }

  void _scrollBy(
    double delta,
    bool animate, {
    Duration duration = const Duration(milliseconds: 180),
  }) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final base = _pendingScrollTarget ?? position.pixels;
    var target = base + delta;

    // In a centered bidirectional CustomScrollView, minScrollExtent /
    // maxScrollExtent are only authoritative once the true first / last item
    // has been laid out. Only clamp against a bound when that edge is known,
    // so PageUp/ArrowUp from a middle anchor can expand upward smoothly.
    if (delta < 0 &&
        _mounted.containsKey(0) &&
        position.minScrollExtent.isFinite) {
      target = math.max(target, position.minScrollExtent);
    } else if (delta > 0 &&
        widget.itemCount > 0 &&
        _mounted.containsKey(widget.itemCount - 1) &&
        position.maxScrollExtent.isFinite) {
      target = math.min(target, position.maxScrollExtent);
    }

    if (animate) {
      _pendingScrollTarget = target;
      final token = ++_scrollAnimToken;
      _scroll
          .animateTo(
            target,
            duration: duration,
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
        if (_scrollAnimToken == token) {
          _pendingScrollTarget = null;
        }
      });
    } else {
      _pendingScrollTarget = null;
      _scrollAnimToken++;
      _scroll.jumpTo(target);
    }
  }

  bool _scrollByContinuous(double delta) {
    if (!_scroll.hasClients || widget.itemCount <= 0) return false;
    final position = _scroll.position;
    final lastMounted = _mounted.containsKey(widget.itemCount - 1);
    var target = position.pixels + delta;
    if (delta > 0 && lastMounted && position.maxScrollExtent.isFinite) {
      if (position.pixels >= position.maxScrollExtent - 0.5) {
        return false;
      }
      target = math.min(target, position.maxScrollExtent);
    } else if (delta < 0 &&
        _mounted.containsKey(0) &&
        position.minScrollExtent.isFinite) {
      if (position.pixels <= position.minScrollExtent + 0.5) {
        return false;
      }
      target = math.max(target, position.minScrollExtent);
    }
    _pendingScrollTarget = null;
    _scrollAnimToken++;
    _scroll.jumpTo(target);
    return true;
  }

  void _setTop(int index) {
    if (index == _top) return;
    _top = index;
    widget.onTopIndexChanged?.call(index);
  }

  void _scheduleCheck() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (mounted) _findTop();
    });
  }

  void _findTop() {
    final viewport = context.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final edge = widget.padding.top + 1.0;
    int? top;
    _mounted.forEach((index, element) {
      final box = element.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final bottom =
          box.localToGlobal(Offset.zero, ancestor: viewport).dy +
              box.size.height;
      if (bottom > edge && (top == null || index < top!)) {
        top = index;
      }
    });
    if (top != null) _setTop(top!);
  }

  Widget _item(BuildContext context, int index) => _ItemProbe(
        key: ValueKey(index),
        index: index,
        registry: _mounted,
        child: widget.itemBuilder(context, index),
      );

  @override
  Widget build(BuildContext context) {
    final count = widget.itemCount;
    final header = widget.header;
    final footer = widget.footer;
    final before = _anchor;
    final after = math.max(0, count - _anchor);
    final centerKey = ValueKey('anchor-$_generation');

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _pendingScrollTarget = null;
            _scrollAnimToken++;
            widget.onUserScroll?.call();
          }
          _scheduleCheck();
        }
        return false;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) _scheduleCheck();
          return false;
        },
        child: CustomScrollView(
          key: ValueKey(_generation),
          controller: _scroll,
          physics: widget.physics,
          center: centerKey,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                top: widget.padding.top,
                left: widget.padding.left,
                right: widget.padding.right,
              ),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) =>
                      i < before ? _item(context, before - 1 - i) : header,
                  childCount: before + (header == null ? 0 : 1),
                ),
              ),
            ),
            SliverPadding(
              key: centerKey,
              padding: EdgeInsets.only(
                bottom: widget.padding.bottom,
                left: widget.padding.left,
                right: widget.padding.right,
              ),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) =>
                      i < after ? _item(context, _anchor + i) : footer,
                  childCount: after + (footer == null ? 0 : 1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemProbe extends StatefulWidget {
  const _ItemProbe({
    super.key,
    required this.index,
    required this.registry,
    required this.child,
  });

  final int index;
  final Map<int, BuildContext> registry;
  final Widget child;

  @override
  State<_ItemProbe> createState() => _ItemProbeState();
}

class _ItemProbeState extends State<_ItemProbe> {
  @override
  void initState() {
    super.initState();
    widget.registry[widget.index] = context;
  }

  @override
  void didUpdateWidget(covariant _ItemProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      if (widget.registry[oldWidget.index] == context) {
        widget.registry.remove(oldWidget.index);
      }
      widget.registry[widget.index] = context;
    }
  }

  @override
  void dispose() {
    if (widget.registry[widget.index] == context) {
      widget.registry.remove(widget.index);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
