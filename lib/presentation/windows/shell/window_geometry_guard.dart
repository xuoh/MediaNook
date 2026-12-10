import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

/// Tracks whether the current window is in compact video Picture-in-Picture
/// (PiP) mode so main/detached window bounds persistence never overwrites the
/// user's normal desktop restore size with compact PiP dimensions.
final ValueNotifier<bool> activeVideoPipMode = ValueNotifier<bool>(false);

/// Holds the latest verified non-maximized, non-PiP logical window size for the
/// active process so PiP exit and maximize/restore cycles always know the true
/// normal restore dimensions.
final ValueNotifier<Size?> lastNormalWindowSize = ValueNotifier<Size?>(null);

/// Sanitizes a persisted window size on startup so historical configs that
/// accidentally saved maximized screen dimensions (e.g. `1920x1040`) are
/// automatically repaired back to a comfortable normal restore size before
/// optional `win.maximize()` is applied.
Size sanitizeRestoredWindowSize({
  required double savedWidth,
  required double savedHeight,
  required Size defaultSize,
  required double logicalScreenWidth,
  required double logicalScreenHeight,
  double minWidth = 920.0,
  double minHeight = 620.0,
}) {
  final safeScreenW = math.max(minWidth + 40.0, logicalScreenWidth);
  final safeScreenH = math.max(minHeight + 40.0, logicalScreenHeight);

  final looksMaximized =
      savedWidth >= safeScreenW * 0.92 && savedHeight >= safeScreenH * 0.90;
  if (looksMaximized) {
    final fallbackW = math
        .min(defaultSize.width, safeScreenW * 0.80)
        .clamp(minWidth, safeScreenW * 0.90);
    final fallbackH = math
        .min(defaultSize.height, safeScreenH * 0.82)
        .clamp(minHeight, safeScreenH * 0.88);
    return Size(fallbackW.toDouble(), fallbackH.toDouble());
  }

  final maxNormalW = math.max(minWidth, safeScreenW * 0.94);
  final maxNormalH = math.max(minHeight, safeScreenH * 0.92);
  return Size(
    savedWidth.clamp(minWidth, maxNormalW).toDouble(),
    savedHeight.clamp(minHeight, maxNormalH).toDouble(),
  );
}

/// Returns `true` only when [size] represents a genuine user-resized normal
/// (non-maximized, non-minimized, non-fullscreen, non-PiP) desktop window size
/// that is safe to persist as the restore target.
bool isPersistableNormalWindowSize({
  required Size size,
  required bool isMaximized,
  required bool isMinimized,
  required bool isFullScreen,
  required bool isPip,
  required double logicalScreenWidth,
  required double logicalScreenHeight,
  double minWidth = 920.0,
  double minHeight = 620.0,
}) {
  if (isMaximized || isMinimized || isFullScreen || isPip) return false;
  if (size.width < minWidth || size.height < minHeight) return false;
  if (logicalScreenWidth > 0 &&
      logicalScreenHeight > 0 &&
      size.width >= logicalScreenWidth * 0.96 &&
      size.height >= logicalScreenHeight * 0.94) {
    return false;
  }
  return true;
}
