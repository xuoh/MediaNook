import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/audio_player/audio_playback_controller.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// Unified Sky-Glass rounded decoration for `TextBox` inputs across the entire
/// app. Pair with `unfocusedColor: Colors.transparent` and
/// `highlightColor: Colors.transparent` to suppress legacy Win10 bottom strokes.
WidgetStateProperty<BoxDecoration> modernInputDecoration(
  AppPalette pal, {
  BorderRadius? borderRadius,
}) {
  return WidgetStateProperty.resolveWith((states) {
    final focused = states.isFocused;
    final hovered = states.isHovered;
    return BoxDecoration(
      color: focused ? pal.surface1 : pal.surface2,
      borderRadius: borderRadius ?? AppRadii.smAll,
      border: Border.all(
        color: focused
            ? pal.accent.withValues(alpha: 0.68)
            : (hovered ? pal.borderHover : pal.borderSubtle),
        width: focused ? 1.25 : 1.0,
      ),
    );
  });
}

/// Visual variant for [ModernPillButton].
enum ModernButtonVariant { primary, subtle, ghost, danger, subtleDanger }

/// Sleek, pill-shaped action button replacing boxy Win10 `Button` / `FilledButton`.
class ModernPillButton extends StatefulWidget {
  const ModernPillButton({
    super.key,
    required this.onPressed,
    this.label,
    this.icon,
    this.trailing,
    this.variant = ModernButtonVariant.subtle,
    this.compact = false,
    this.loading = false,
    this.tooltip,
    this.radius,
  });

  final VoidCallback? onPressed;
  final String? label;
  final IconData? icon;
  final Widget? trailing;
  final ModernButtonVariant variant;
  final bool compact;
  final bool loading;
  final String? tooltip;
  final double? radius;

  @override
  State<ModernPillButton> createState() => _ModernPillButtonState();
}

class _ModernPillButtonState extends State<ModernPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onPressed != null && !widget.loading;

    Color bg;
    Color fg;
    Color border;

    switch (widget.variant) {
      case ModernButtonVariant.primary:
        bg = enabled
            ? (_pressed
                ? Color.lerp(p.accent, Colors.black, 0.14)!
                : _hovered
                    ? Color.lerp(p.accent, Colors.white, 0.08)!
                    : p.accent)
            : p.surface2;
        fg = enabled ? Colors.white : p.textTertiary;
        border = Colors.transparent;
      case ModernButtonVariant.subtle:
        bg = enabled
            ? (_pressed
                ? p.surface3
                : _hovered
                    ? p.surface3
                    : p.surface2)
            : p.surface2.withValues(alpha: 0.55);
        fg = enabled ? p.textPrimary : p.textTertiary;
        border = _hovered && enabled ? p.borderHover : p.borderSubtle;
      case ModernButtonVariant.ghost:
        bg = enabled
            ? (_pressed
                ? p.surface3
                : _hovered
                    ? p.surface2
                    : Colors.transparent)
            : Colors.transparent;
        fg = enabled ? p.textPrimary : p.textTertiary;
        border = Colors.transparent;
      case ModernButtonVariant.danger:
        bg = enabled
            ? (_pressed
                ? Color.lerp(p.danger, Colors.black, 0.22)!
                : _hovered
                    ? Color.lerp(p.danger, Colors.black, 0.10)!
                    : p.danger)
            : p.surface2;
        fg = enabled ? Colors.white : p.textTertiary;
        border = Colors.transparent;
      case ModernButtonVariant.subtleDanger:
        bg = enabled
            ? (_pressed
                ? p.danger.withValues(alpha: p.isDark ? 0.24 : 0.16)
                : _hovered
                    ? p.danger.withValues(alpha: p.isDark ? 0.18 : 0.12)
                    : p.danger.withValues(alpha: p.isDark ? 0.12 : 0.07))
            : p.surface2.withValues(alpha: 0.55);
        fg = enabled ? p.danger : p.textTertiary;
        border = enabled
            ? p.danger.withValues(alpha: _hovered ? 0.36 : 0.22)
            : p.borderSubtle;
    }

    final hPad = widget.label == null
        ? (widget.compact ? 8.0 : 10.0)
        : (widget.compact ? 12.0 : 16.0);
    final vPad = widget.compact ? 6.0 : 8.5;
    final effectiveRadius = widget.radius ?? AppRadii.full;

    Widget content = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppDurations.curve,
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(effectiveRadius),
              border: Border.all(color: border, width: 1),
              boxShadow: widget.variant == ModernButtonVariant.primary &&
                      enabled &&
                      _hovered
                  ? [
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.28),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.loading) ...[
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: ProgressRing(
                      strokeWidth: 2,
                      activeColor: fg,
                    ),
                  ),
                  if (widget.label != null) const SizedBox(width: 7),
                ] else if (widget.icon != null) ...[
                  Icon(widget.icon, size: widget.compact ? 15 : 16, color: fg),
                  if (widget.label != null) const SizedBox(width: 6),
                ],
                if (widget.label != null)
                  Text(
                    widget.label!,
                    style: TextStyle(
                      fontSize: widget.compact ? 12.5 : 13,
                      fontWeight: widget.variant == ModernButtonVariant.primary
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: fg,
                      height: 1.15,
                    ),
                  ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 5),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }
    return content;
  }
}

/// Circular / rounded icon-only modern button.
class ModernIconButton extends StatefulWidget {
  const ModernIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 34,
    this.iconSize = 17,
    this.subtleBackground = false,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool subtleBackground;
  final bool active;
  final Color? color;

  @override
  State<ModernIconButton> createState() => _ModernIconButtonState();
}

class _ModernIconButtonState extends State<ModernIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onPressed != null;

    final bg = widget.active
        ? p.accentSoft
        : _hovered && enabled
            ? p.surface3
            : widget.subtleBackground
                ? p.surface2
                : Colors.transparent;
    final fg = widget.color ??
        (widget.active
            ? p.accentText
            : enabled
                ? (_hovered ? p.textPrimary : p.textSecondary)
                : p.textTertiary);

    Widget btn = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: widget.subtleBackground
                ? Border.all(
                    color: _hovered ? p.borderHover : p.borderSubtle,
                  )
                : null,
          ),
          child: Icon(widget.icon, size: widget.iconSize, color: fg),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      btn = Tooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}

/// Option entry for [ModernSegmentedControl] and [ModernDropdownPill].
class ModernOption<T> {
  const ModernOption({
    required this.value,
    required this.label,
    this.icon,
    this.iconColor,
    this.tooltip,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final String? tooltip;
}

/// Apple / Linear-inspired pill segmented control replacing boxy toggle rows
/// and small ComboBoxes.
class ModernSegmentedControl<T> extends StatelessWidget {
  const ModernSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.compact = false,
    this.iconOnly = false,
  });

  final List<ModernOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool compact;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: AppRadii.fullAll,
        border: Border.all(color: p.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final opt in options)
            _SegmentedItem<T>(
              option: opt,
              selected: opt.value == value,
              compact: compact,
              iconOnly: iconOnly,
              onTap: () => onChanged(opt.value),
            ),
        ],
      ),
    );
  }
}

class _SegmentedItem<T> extends StatefulWidget {
  const _SegmentedItem({
    required this.option,
    required this.selected,
    required this.compact,
    required this.iconOnly,
    required this.onTap,
  });

  final ModernOption<T> option;
  final bool selected;
  final bool compact;
  final bool iconOnly;
  final VoidCallback onTap;

  @override
  State<_SegmentedItem<T>> createState() => _SegmentedItemState<T>();
}

class _SegmentedItemState<T> extends State<_SegmentedItem<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selectedBg = p.isDark ? p.surface3 : Colors.white;
    final fg = widget.selected
        ? p.textPrimary
        : (_hovered ? p.textPrimary : p.textSecondary);

    Widget child = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          padding: EdgeInsets.symmetric(
            horizontal: widget.iconOnly
                ? (widget.compact ? 8 : 10)
                : (widget.compact ? 11 : 14),
            vertical: widget.compact ? 5 : 6.5,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? selectedBg
                : (_hovered ? p.surface3.withValues(alpha: 0.45) : Colors.transparent),
            borderRadius: AppRadii.fullAll,
            boxShadow: widget.selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: p.isDark ? 0.24 : 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.option.icon != null)
                Icon(
                  widget.option.icon,
                  size: widget.compact ? 14 : 15.5,
                  color: widget.selected ? p.accentText : fg,
                ),
              if (widget.option.icon != null && !widget.iconOnly)
                const SizedBox(width: 5),
              if (!widget.iconOnly)
                Text(
                  widget.option.label,
                  style: TextStyle(
                    fontSize: widget.compact ? 12 : 12.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                    height: 1.15,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final tip = widget.option.tooltip ?? (widget.iconOnly ? widget.option.label : null);
    if (tip != null && tip.isNotEmpty) {
      child = Tooltip(message: tip, child: child);
    }
    return child;
  }
}

/// Sleek frosted pill dropdown replacing Win10 boxy `ComboBox`.
class ModernDropdownPill<T> extends StatefulWidget {
  const ModernDropdownPill({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.leadingIcon,
    this.compact = false,
    this.minWidth,
    this.maxWidth,
    this.expand = false,
    this.searchable = false,
    this.searchPlaceholder,
    this.emptySearchLabel,
  });

  final T value;
  final List<ModernOption<T>> options;
  final ValueChanged<T> onChanged;
  final IconData? leadingIcon;
  final bool compact;
  final double? minWidth;
  final double? maxWidth;
  final bool expand;
  final bool searchable;
  final String? searchPlaceholder;
  final String? emptySearchLabel;

  @override
  State<ModernDropdownPill<T>> createState() => _ModernDropdownPillState<T>();
}

class _ModernDropdownPillState<T> extends State<ModernDropdownPill<T>> {
  final FlyoutController _flyout = FlyoutController();
  bool _hovered = false;

  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  double _computeMenuWidth(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDir = Directionality.of(context);
    double widestOption = 0;
    for (final opt in widget.options) {
      final painter = TextPainter(
        text: TextSpan(
          text: opt.label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        maxLines: 1,
        textDirection: textDir,
        textScaler: textScaler,
      )..layout();
      final rowExtra = (opt.icon != null ? 23.0 : 0.0) + 20.0 + 24.0;
      widestOption = math.max(widestOption, painter.width + rowExtra);
    }

    final triggerBox = context.findRenderObject() as RenderBox?;
    final triggerW = (triggerBox != null && triggerBox.hasSize)
        ? triggerBox.size.width
        : 0.0;

    final floorW = math.max(
      (widget.minWidth ?? 116.0).clamp(104.0, 440.0),
      triggerW,
    );
    final maxCap = math.max(widget.maxWidth ?? 300.0, floorW);
    final natural = widestOption + 20.0; // container pad (10) + border (2) + cushion (8)
    return natural.clamp(floorW, maxCap).toDouble();
  }

  FlyoutPlacementMode _resolvePreferredPlacement(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return FlyoutPlacementMode.bottomLeft;
    final screenW = MediaQuery.sizeOf(context).width;
    final centerX = box.localToGlobal(Offset(box.size.width / 2, 0)).dx;
    return centerX > screenW * 0.55
        ? FlyoutPlacementMode.bottomRight
        : FlyoutPlacementMode.bottomLeft;
  }

  void _openMenu() {
    if (widget.options.isEmpty) return;
    final menuWidth = _computeMenuWidth(context);
    final preferredMode = _resolvePreferredPlacement(context);

    _flyout.showFlyout(
      autoModeConfiguration: FlyoutAutoConfiguration(
        preferredMode: preferredMode,
      ),
      barrierColor: Colors.transparent,
      builder: (ctx) {
        if (widget.searchable) {
          return _SearchableDropdownMenu<T>(
            width: math.max(menuWidth, 240.0),
            value: widget.value,
            options: widget.options,
            searchPlaceholder: widget.searchPlaceholder ?? 'Search...',
            emptySearchLabel: widget.emptySearchLabel ?? 'No match',
            onSelect: (v) {
              Navigator.of(ctx).pop();
              widget.onChanged(v);
            },
          );
        }
        final p = ctx.palette;
        return Container(
          key: const Key('modern_dropdown_menu'),
          width: menuWidth,
          constraints: const BoxConstraints(maxHeight: 320),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: p.elevatedSurface,
            borderRadius: AppRadii.mdAll,
            border: Border.all(color: p.borderHover),
            boxShadow: p.overlayShadow(),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final opt in widget.options)
                  _ModernDropdownRow<T>(
                    option: opt,
                    selected: opt.value == widget.value,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      widget.onChanged(opt.value);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = widget.options.cast<ModernOption<T>?>().firstWhere(
          (o) => o?.value == widget.value,
          orElse: () => widget.options.isEmpty ? null : widget.options.first,
        );
    final leadingIcon = current?.icon ?? widget.leadingIcon;
    final leadingIconColor = current?.iconColor ?? p.textSecondary;

    return FlyoutTarget(
      controller: _flyout,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: _openMenu,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppDurations.curve,
            width: widget.expand ? double.infinity : null,
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 11 : 13,
              vertical: widget.compact ? 6 : 7.5,
            ),
            decoration: BoxDecoration(
              color: _hovered ? p.surface3 : p.surface2,
              borderRadius: AppRadii.fullAll,
              border: Border.all(
                color: _hovered ? p.borderHover : p.borderSubtle,
              ),
            ),
            child: Row(
              mainAxisSize:
                  widget.expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (leadingIcon != null) ...[
                  Icon(
                    leadingIcon,
                    size: 14.5,
                    color: leadingIconColor,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  fit: widget.expand ? FlexFit.tight : FlexFit.loose,
                  child: Text(
                    current?.label ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: widget.compact ? 12.5 : 13,
                      fontWeight: FontWeight.w500,
                      color: p.textPrimary,
                      height: 1.15,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  AppIcons.chevronDown,
                  size: 13.5,
                  color: p.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchableDropdownMenu<T> extends StatefulWidget {
  const _SearchableDropdownMenu({
    required this.width,
    required this.value,
    required this.options,
    required this.searchPlaceholder,
    required this.emptySearchLabel,
    required this.onSelect,
  });

  final double width;
  final T value;
  final List<ModernOption<T>> options;
  final String searchPlaceholder;
  final String emptySearchLabel;
  final ValueChanged<T> onSelect;

  @override
  State<_SearchableDropdownMenu<T>> createState() =>
      _SearchableDropdownMenuState<T>();
}

class _SearchableDropdownMenuState<T> extends State<_SearchableDropdownMenu<T>> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final query = _searchCtrl.text.trim().toLowerCase();
    final matched = query.isEmpty
        ? widget.options
        : widget.options
            .where(
              (o) =>
                  o.label.toLowerCase().contains(query) ||
                  (o.tooltip?.toLowerCase().contains(query) ?? false),
            )
            .toList(growable: false);

    return Container(
      key: const Key('modern_dropdown_menu'),
      width: widget.width,
      constraints: const BoxConstraints(maxHeight: 360),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: p.elevatedSurface,
        borderRadius: AppRadii.mdAll,
        border: Border.all(color: p.borderHover),
        boxShadow: p.overlayShadow(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: TextBox(
              key: const Key('modern_dropdown_search_input'),
              controller: _searchCtrl,
              maxLines: 1,
              placeholder: widget.searchPlaceholder,
              placeholderStyle: TextStyle(fontSize: 12, color: p.textTertiary),
              style: TextStyle(fontSize: 12.5, color: p.textPrimary),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              unfocusedColor: Colors.transparent,
              highlightColor: Colors.transparent,
              decoration: WidgetStateProperty.resolveWith((states) {
                return BoxDecoration(
                  color: states.isFocused ? p.surface1 : p.surface2,
                  borderRadius: AppRadii.smAll,
                  border: Border.all(
                    color: states.isFocused
                        ? p.accent.withValues(alpha: 0.5)
                        : p.borderSubtle,
                  ),
                );
              }),
              prefix: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(AppIcons.search, size: 13, color: p.textTertiary),
              ),
              suffix: query.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: ModernIconButton(
                        icon: AppIcons.close,
                        size: 22,
                        iconSize: 11,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                      ),
                    )
                  : null,
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 5),
          Flexible(
            child: matched.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        widget.emptySearchLabel,
                        style: TextStyle(fontSize: 12, color: p.textTertiary),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final opt in matched)
                          _ModernDropdownRow<T>(
                            option: opt,
                            selected: opt.value == widget.value,
                            onTap: () => widget.onSelect(opt.value),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ModernDropdownRow<T> extends StatefulWidget {
  const _ModernDropdownRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final ModernOption<T> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ModernDropdownRow<T>> createState() => _ModernDropdownRowState<T>();
}

class _ModernDropdownRowState<T> extends State<_ModernDropdownRow<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.surface2 : Colors.transparent),
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            children: [
              if (widget.option.icon != null) ...[
                Icon(
                  widget.option.icon,
                  size: 15,
                  color: widget.selected
                      ? p.accentText
                      : (widget.option.iconColor ?? p.textSecondary),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  widget.option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w400,
                    color: widget.selected ? p.accentText : p.textPrimary,
                  ),
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 8),
                Icon(AppIcons.check, size: 14, color: p.accentText),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Editorial section heading (`20px w700`) with optional badge & trailing link.
class ModernSectionHeader extends StatelessWidget {
  const ModernSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.count,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final int? count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                      letterSpacing: -0.35,
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: AppRadii.fullAll,
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Clean centered 16px-radius frosted modal card replacing Win10 `ContentDialog`.
/// Never stretches single-line text fields vertically and clips blur flush to the border.
class ModernModalDialog extends StatelessWidget {
  const ModernModalDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.content,
    this.actions = const [],
    this.maxWidth = 400,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const modalRadius = BorderRadius.all(Radius.circular(16));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: MediaQuery.sizeOf(context).height * 0.84,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: modalRadius,
              boxShadow: p.overlayShadow(),
            ),
            child: ClipRRect(
              borderRadius: modalRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color: p.elevatedSurface,
                    borderRadius: modalRadius,
                    border: Border.all(color: p.borderHover),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 14, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (icon != null) ...[
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: p.accentSoft,
                                  borderRadius: AppRadii.smAll,
                                ),
                                child:
                                    Icon(icon, size: 16, color: p.accentText),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.textPrimary,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  if (subtitle != null &&
                                      subtitle!.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            ModernIconButton(
                              icon: AppIcons.close,
                              size: 28,
                              iconSize: 14,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),

                      // Body (shrink-wraps tightly; scrolls only when exceeding maxHeight)
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                          child: content,
                        ),
                      ),

                      // Right-aligned pill action row
                      if (actions.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: p.borderSubtle),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              for (var i = 0; i < actions.length; i++) ...[
                                if (i > 0) const SizedBox(width: 8),
                                actions[i],
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a [ModernModalDialog] with smooth fade + scale entrance and dimmed scrim.
Future<T?> showModernModalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.42),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, anim, secAnim) => builder(ctx),
    transitionBuilder: (ctx, anim, secAnim, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum ModernToastSeverity { info, success, warning, error }

OverlayEntry? _activeToastEntry;
Timer? _activeToastTimer;

/// Displays a sleek bottom-right floating glass Toast notification (3.2s auto-dismiss).
void showModernToast(
  BuildContext context, {
  required String title,
  String? message,
  ModernToastSeverity severity = ModernToastSeverity.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(milliseconds: 3200),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  _activeToastTimer?.cancel();
  _activeToastEntry?.remove();
  _activeToastEntry = null;

  late OverlayEntry entry;
  void dismiss() {
    _activeToastTimer?.cancel();
    if (_activeToastEntry == entry) {
      entry.remove();
      _activeToastEntry = null;
    }
  }

  entry = OverlayEntry(
    builder: (ctx) => _ModernToastOverlay(
      title: title,
      message: message,
      severity: severity,
      actionLabel: actionLabel,
      onAction: onAction,
      onDismiss: dismiss,
    ),
  );

  _activeToastEntry = entry;
  overlay.insert(entry);
  _activeToastTimer = Timer(duration, dismiss);
}

class _ModernToastOverlay extends StatefulWidget {
  const _ModernToastOverlay({
    required this.title,
    this.message,
    required this.severity,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
  });

  final String title;
  final String? message;
  final ModernToastSeverity severity;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  State<_ModernToastOverlay> createState() => _ModernToastOverlayState();
}

class _ModernToastOverlayState extends State<_ModernToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (IconData icon, Color tint) = switch (widget.severity) {
      ModernToastSeverity.success => (AppIcons.checkCircle, p.success),
      ModernToastSeverity.warning => (AppIcons.warning, p.warning),
      ModernToastSeverity.error => (AppIcons.warning, p.danger),
      ModernToastSeverity.info => (AppIcons.info, p.accent),
    };

    final curved = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);

    final toastBody = SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.28),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: curved,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadii.mdAll,
            boxShadow: p.overlayShadow(),
          ),
          child: ClipRRect(
            borderRadius: AppRadii.mdAll,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 236,
                  maxWidth: 380,
                ),
                child: IntrinsicWidth(
                  child: Container(
                    key: const Key('modern_toast_card'),
                    padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                    decoration: BoxDecoration(
                      color: p.elevatedSurface,
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(color: p.borderHover),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: tint.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 15, color: tint),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: p.textPrimary,
                                ),
                              ),
                              if (widget.message != null &&
                                  widget.message!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  widget.message!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.actionLabel != null &&
                            widget.onAction != null) ...[
                          const SizedBox(width: 10),
                          ModernPillButton(
                            label: widget.actionLabel,
                            compact: true,
                            variant: ModernButtonVariant.subtle,
                            onPressed: () {
                              widget.onAction!();
                              widget.onDismiss();
                            },
                          ),
                        ],
                        const SizedBox(width: 10),
                        _ToastCloseButton(onPressed: widget.onDismiss),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    var hasProviderScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasProviderScope = true;
    } catch (_) {
      hasProviderScope = false;
    }

    if (!hasProviderScope) {
      return Positioned(
        right: 24,
        bottom: 24,
        child: toastBody,
      );
    }

    return Consumer(
      child: toastBody,
      builder: (ctx, ref, child) {
        final hasMiniPlayer = ref.watch(
          audioPlaybackProvider.select((s) => s.hasActiveTrack),
        );
        return AnimatedPositioned(
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          right: 24,
          bottom: hasMiniPlayer ? 92 : 24,
          child: child!,
        );
      },
    );
  }
}

class _ToastCloseButton extends StatefulWidget {
  const _ToastCloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_ToastCloseButton> createState() => _ToastCloseButtonState();
}

class _ToastCloseButtonState extends State<_ToastCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const Key('modern_toast_close_button'),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hovered ? p.surface3 : Colors.transparent,
            borderRadius: AppRadii.fullAll,
          ),
          child: Icon(
            AppIcons.close,
            size: 12.5,
            color: _hovered ? p.textPrimary : p.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// Subtle animated shimmer placeholder replacing raw `ProgressRing` during loads.
class ModernSkeletonBox extends StatefulWidget {
  const ModernSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = AppRadii.md,
  });

  final double? width;
  final double? height;
  final double radius;

  @override
  State<ModernSkeletonBox> createState() => _ModernSkeletonBoxState();
}

class _ModernSkeletonBoxState extends State<ModernSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final color = Color.lerp(
          p.surface2,
          p.surface3,
          Curves.easeInOut.transform(_ctrl.value),
        );
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

/// Shimmering poster grid skeleton used when loading Home or Library pages.
class ModernPosterGridSkeleton extends StatelessWidget {
  const ModernPosterGridSkeleton({
    super.key,
    this.count = 10,
    this.padding = const EdgeInsets.fromLTRB(32, 8, 32, 32),
  });

  final int count;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / 192).floor().clamp(2, 7);
        return GridView.builder(
          padding: padding,
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: count,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 22,
            crossAxisSpacing: 18,
            childAspectRatio: 0.59,
          ),
          itemBuilder: (context, _) => const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ModernSkeletonBox(radius: AppRadii.md)),
              SizedBox(height: 10),
              ModernSkeletonBox(width: 118, height: 13, radius: AppRadii.xs),
              SizedBox(height: 6),
              ModernSkeletonBox(width: 72, height: 11, radius: AppRadii.xs),
            ],
          ),
        );
      },
    );
  }
}

/// Official MediaNook rounded app icon backed by `assets/icons/app_icon.png`,
/// with subtle hairline border and crisp fallback.
class AppBrandIcon extends StatelessWidget {
  const AppBrandIcon({
    super.key,
    this.size = 28,
    this.withShadow = false,
  });

  final double size;
  final bool withShadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular((size * 0.24).clamp(5.0, 14.0));
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all((size * 0.06).clamp(1.0, 4.0)),
      decoration: BoxDecoration(
        color: p.isDark ? const Color(0xFF182234) : const Color(0xFFFFFFFF),
        borderRadius: radius,
        border: Border.all(
          color: p.isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.08),
          width: 0.8,
        ),
        boxShadow: withShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.30 : 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          'assets/icons/app_icon.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => ColoredBox(
            color: p.accent,
            child: Center(
              child: Icon(
                AppIcons.collectionFilled,
                size: size * 0.55,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
