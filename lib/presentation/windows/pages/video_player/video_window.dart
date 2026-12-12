import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:window_manager/window_manager.dart';

/// The native drag constraint works on client pixels. Convert frame limits
/// to client limits before computing the initial size for each video.
Size fitVideoContent(Size room, Size minimum, double ratio) {
  final height = math.max(
    math.min(room.height, room.width / ratio),
    math.max(minimum.height, minimum.width / ratio),
  );
  return Size(height * ratio, height);
}

double? videoWindowRatio(String mode, double? source) => switch (mode) {
  '16:9' => 16 / 9,
  '4:3' => 4 / 3,
  _ => source != null && source.isFinite && source > 0 ? source : null,
};

/// Owns the temporary sizing policy while a video route is on screen.
/// Keep the same native handle even if the user focuses another app.
class VideoWindow {
  VideoWindow(this.window)
    : _original = _WindowState.capture(window),
      _originalRatio = window.aspectRatio,
      _originalMinimum = window.minimumSize.toSize(),
      _originalTopmost = window.isAlwaysOnTop;

  final Window window;
  final _WindowState _original;
  final double _originalRatio;
  final Size _originalMinimum;
  final bool _originalTopmost;
  _WindowState? _beforePip;
  Size? _room;
  Size? _lastFit;
  Offset? _lastOrigin;
  Rect? _anchor;
  double? _ratio;
  bool _closed = false;

  bool get _normal =>
      !window.isMaximized && !window.isMinimized && !window.isFullScreen;

  void update(double? ratio) {
    if (_closed || ratio == null) return;
    if (_ratio != null && (_ratio! - ratio).abs() < 0.00001) return;
    _ratio = ratio;
    window.aspectRatio = ratio;
    fit();
  }

  void fit({Size? pipSize}) {
    final ratio = _ratio;
    if (_closed || !_normal) return;
    _original.rememberNormalBounds(window);
    final frame = window.bounds.toRect();
    final content = window.contentSize.toSize();
    if (frame.isEmpty || content.isEmpty) return;
    final border = Size(
      math.max(0, frame.width - content.width),
      math.max(0, frame.height - content.height),
    );
    final inPip = _beforePip != null;
    // Keep portrait video and wide cinema formats on screen. A library
    // window's minimum dimensions don't apply to a video-only surface.
    final minimum = inPip ? const Size(320, 180) : const Size(360, 240);
    window.minimumSize = Size(
      minimum.width + border.width,
      minimum.height + border.height,
    ).toNative();
    if (ratio == null) {
      if (pipSize != null) window.contentSize = pipSize.toNative();
      return;
    }
    // Reuse the available area across episode changes, unless the user
    // resized it. Otherwise switching between 4:3 and 16:9 keeps shrinking.
    final last = _lastFit;
    final origin = _lastOrigin;
    final resized =
        last == null ||
        (last.width - content.width).abs() > 1 ||
        (last.height - content.height).abs() > 1;
    if (pipSize != null || resized) _room = pipSize ?? content;
    if (pipSize != null ||
        resized ||
        origin == null ||
        (frame.topLeft - origin).distance > 1) {
      _anchor = frame;
    }
    _lastOrigin = frame.topLeft;
    final target = fitVideoContent(_room!, minimum, ratio);
    _lastFit = target;
    if ((target.width - content.width).abs() < 0.6 &&
        (target.height - content.height).abs() < 0.6) {
      return;
    }
    final outer = Size(
      target.width + border.width,
      target.height + border.height,
    );
    // Keep a stable center across aspect changes, without accumulating
    // rounding errors each time the player switches between wide and tall.
    final anchor = _anchor!;
    final topLeft = Offset(
      math.max(anchor.left, anchor.center.dx - outer.width / 2),
      math.max(anchor.top, anchor.center.dy - outer.height / 2),
    );
    _lastOrigin = topLeft;
    window.bounds = (topLeft & outer).toNative();
  }

  void enterPip(Size size) {
    if (_closed || _beforePip != null) return;
    _beforePip = _WindowState.capture(window);
    if (window.isMaximized) window.unmaximize();
    _original.rememberNormalBounds(window);
    _beforePip!.rememberNormalBounds(window);
    fit(pipSize: size);
    window.isAlwaysOnTop = true;
  }

  Size? exitPip() {
    final previous = _beforePip;
    if (previous == null) return null;
    final size = _normal ? window.contentSize.toSize() : null;
    _beforePip = null;
    window.isAlwaysOnTop = _originalTopmost;
    previous.restore(window);
    _lastFit = null;
    fit();
    return size;
  }

  void restore() {
    if (_closed) return;
    _closed = true;
    window.aspectRatio = _originalRatio;
    window.minimumSize = _originalMinimum.toNative();
    if (_beforePip != null) window.isAlwaysOnTop = _originalTopmost;
    _original.restore(window);
  }
}

class _WindowState {
  _WindowState.capture(Window window) : maximized = window.isMaximized {
    rememberNormalBounds(window);
  }

  final bool maximized;
  Rect? _bounds;

  void rememberNormalBounds(Window window) {
    if (!window.isMaximized && !window.isMinimized && !window.isFullScreen) {
      _bounds ??= window.bounds.toRect();
    }
  }

  void restore(Window window) {
    if (window.isFullScreen) window.isFullScreen = false;
    if (window.isMaximized && (!maximized || _bounds != null)) {
      window.unmaximize();
    }
    if (_bounds case final bounds?) window.bounds = bounds.toNative();
    if (maximized && !window.isMaximized) window.maximize();
  }
}
