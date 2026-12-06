import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../../core/l10n/app_localizations.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'acrylic_overlay_panel.dart';
import 'reader_workbench_shell.dart';

/// Computes the top-left offset for placing a floating selection action bar of
/// [barSize] inside a reader viewport of [viewportSize], anchored directly near
/// [selectionBounds] (or [fallbackAnchor] when render bounds are unavailable).
///
/// Prefers placing the bar horizontally centered directly above
/// [selectionBounds], flips below when too close to the top edge, falls back
/// near [fallbackAnchor] for tall multi-paragraph selections spanning the whole
/// viewport, and always clamps cleanly inside [edgePadding].
Offset computeSelectionToolbarOffset({
  required Size viewportSize,
  required Size barSize,
  Rect? selectionBounds,
  Offset? fallbackAnchor,
  double gap = 10.0,
  double edgePadding = 12.0,
}) {
  final maxLeft =
      math.max(edgePadding, viewportSize.width - barSize.width - edgePadding);
  final maxTop =
      math.max(edgePadding, viewportSize.height - barSize.height - edgePadding);

  double desiredLeft;
  double desiredTop;

  if (selectionBounds != null &&
      !selectionBounds.isEmpty &&
      selectionBounds.left.isFinite &&
      selectionBounds.top.isFinite &&
      selectionBounds.right.isFinite &&
      selectionBounds.bottom.isFinite) {
    desiredLeft = selectionBounds.center.dx - barSize.width / 2;
    final aboveTop = selectionBounds.top - barSize.height - gap;
    final belowTop = selectionBounds.bottom + gap;
    if (aboveTop >= edgePadding) {
      desiredTop = aboveTop;
    } else if (belowTop <= maxTop) {
      desiredTop = belowTop;
    } else if (fallbackAnchor != null) {
      desiredLeft = fallbackAnchor.dx - barSize.width / 2;
      final fbAbove = fallbackAnchor.dy - barSize.height - gap;
      desiredTop = fbAbove >= edgePadding ? fbAbove : fallbackAnchor.dy + gap;
    } else {
      desiredTop = edgePadding;
    }
  } else if (fallbackAnchor != null) {
    desiredLeft = fallbackAnchor.dx - barSize.width / 2;
    final aboveTop = fallbackAnchor.dy - barSize.height - gap;
    desiredTop = aboveTop >= edgePadding ? aboveTop : fallbackAnchor.dy + gap;
  } else {
    desiredLeft = (viewportSize.width - barSize.width) / 2;
    desiredTop = edgePadding;
  }

  return Offset(
    desiredLeft.clamp(edgePadding, maxLeft).toDouble(),
    desiredTop.clamp(edgePadding, maxTop).toDouble(),
  );
}

/// Positions a floating [ReaderSelectionActionBar] directly next to the active
/// text selection using its exact measured dimensions without blocking pointer
/// hit-testing on the rest of the reader canvas.
class AnchoredSelectionToolbar extends StatelessWidget {
  const AnchoredSelectionToolbar({
    super.key,
    required this.child,
    this.selectionBounds,
    this.fallbackAnchor,
    this.gap = 10.0,
    this.edgePadding = 12.0,
  });

  final Widget child;
  final Rect? selectionBounds;
  final Offset? fallbackAnchor;
  final double gap;
  final double edgePadding;

  @override
  Widget build(BuildContext context) {
    return CustomSingleChildLayout(
      delegate: _AnchoredSelectionToolbarDelegate(
        selectionBounds: selectionBounds,
        fallbackAnchor: fallbackAnchor,
        gap: gap,
        edgePadding: edgePadding,
      ),
      child: child,
    );
  }
}

class _AnchoredSelectionToolbarDelegate extends SingleChildLayoutDelegate {
  const _AnchoredSelectionToolbarDelegate({
    required this.selectionBounds,
    required this.fallbackAnchor,
    required this.gap,
    required this.edgePadding,
  });

  final Rect? selectionBounds;
  final Offset? fallbackAnchor;
  final double gap;
  final double edgePadding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(constraints.biggest);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    return computeSelectionToolbarOffset(
      viewportSize: size,
      barSize: childSize,
      selectionBounds: selectionBounds,
      fallbackAnchor: fallbackAnchor,
      gap: gap,
      edgePadding: edgePadding,
    );
  }

  @override
  bool shouldRelayout(covariant _AnchoredSelectionToolbarDelegate oldDelegate) {
    return selectionBounds != oldDelegate.selectionBounds ||
        fallbackAnchor != oldDelegate.fallbackAnchor ||
        gap != oldDelegate.gap ||
        edgePadding != oldDelegate.edgePadding;
  }
}

/// Compact frosted action pill displayed when the user selects prose in a book
/// reader (Copy, Highlight/Remove Highlight, Search in Book, Bookmark Excerpt).
class ReaderSelectionActionBar extends StatelessWidget {
  const ReaderSelectionActionBar({
    super.key,
    required this.palette,
    required this.onCopy,
    this.isHighlighted = false,
    this.onToggleHighlight,
    this.onSearch,
    this.onSpeak,
    this.onBookmark,
    this.onSelectAll,
    this.onClear,
  });

  final ReaderWorkbenchPalette palette;
  final VoidCallback onCopy;
  final bool isHighlighted;
  final VoidCallback? onToggleHighlight;
  final VoidCallback? onSearch;
  final VoidCallback? onSpeak;
  final VoidCallback? onBookmark;
  final VoidCallback? onSelectAll;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AcrylicOverlayPanel(
      darkOverride: palette.isDark,
      borderRadius: AppRadii.fullAll,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SelectionPillAction(
            icon: AppIcons.copy,
            label: l10n.readerCopyText,
            palette: palette,
            onPressed: onCopy,
          ),
          if (onToggleHighlight != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionPillAction(
              icon: AppIcons.highlight,
              label: isHighlighted
                  ? l10n.readerRemoveHighlight
                  : l10n.readerHighlightText,
              palette: palette,
              accented: isHighlighted,
              onPressed: onToggleHighlight!,
            ),
          ],
          if (onSearch != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionPillAction(
              icon: AppIcons.search,
              label: l10n.readerSearchSelected,
              palette: palette,
              onPressed: onSearch!,
            ),
          ],
          if (onSpeak != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionPillAction(
              icon: AppIcons.volume,
              label: l10n.ttsFromHere,
              palette: palette,
              onPressed: onSpeak!,
            ),
          ],
          if (onBookmark != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionPillAction(
              icon: AppIcons.bookmark,
              label: l10n.readerBookmarkSelected,
              palette: palette,
              onPressed: onBookmark!,
            ),
          ],
          if (onSelectAll != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionPillAction(
              icon: AppIcons.checkboxMultiple,
              label: l10n.readerSelectAll,
              palette: palette,
              onPressed: onSelectAll!,
            ),
          ],
          if (onClear != null) ...[
            _SelectionDivider(palette: palette),
            _SelectionIconClose(palette: palette, onPressed: onClear!),
          ],
        ],
      ),
    );
  }
}

class _SelectionDivider extends StatelessWidget {
  const _SelectionDivider({required this.palette});
  final ReaderWorkbenchPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 14,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: palette.border,
    );
  }
}

class _SelectionPillAction extends StatefulWidget {
  const _SelectionPillAction({
    required this.icon,
    required this.label,
    required this.palette,
    required this.onPressed,
    this.accented = false,
  });

  final IconData icon;
  final String label;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onPressed;
  final bool accented;

  @override
  State<_SelectionPillAction> createState() => _SelectionPillActionState();
}

class _SelectionPillActionState extends State<_SelectionPillAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.accented
        ? widget.palette.accent
        : widget.palette.foreground;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.palette.hoverBg
                : (widget.accented
                    ? widget.palette.activeItemBg
                    : Colors.transparent),
            borderRadius: AppRadii.fullAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 13.5, color: fg),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionIconClose extends StatefulWidget {
  const _SelectionIconClose({
    required this.palette,
    required this.onPressed,
  });

  final ReaderWorkbenchPalette palette;
  final VoidCallback onPressed;

  @override
  State<_SelectionIconClose> createState() => _SelectionIconCloseState();
}

class _SelectionIconCloseState extends State<_SelectionIconClose> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _hovered ? widget.palette.hoverBg : Colors.transparent,
            borderRadius: AppRadii.fullAll,
          ),
          alignment: Alignment.center,
          child: Icon(AppIcons.close, size: 12.5, color: widget.palette.muted),
        ),
      ),
    );
  }
}
