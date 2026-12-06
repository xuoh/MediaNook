import 'package:fluent_ui/fluent_ui.dart';

import '../theme/app_theme.dart';

/// Shared Mica-friendly desktop surface background used across [MainShell] and
/// pushed detail pages. Gently translucent so Windows 11 Mica softly tints the
/// window while keeping crisp modern typography and zero DWM caption ghosting.
class SkyGlassBackground extends StatelessWidget {
  const SkyGlassBackground({
    super.key,
    required this.child,
    this.opaque = true,
  });

  final Widget child;

  /// When true, renders a fully opaque base (useful for pages with custom
  /// full-bleed artwork or tests).
  final bool opaque;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final topColor = opaque ? p.canvas.withValues(alpha: 1.0) : p.canvas;
    final bottomColor = p.isDark
        ? (opaque ? const Color(0xFF0E1016) : const Color(0xEC0E1016))
        : (opaque ? const Color(0xFFF4F6FA) : const Color(0xEEF4F6FA));

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.55, 1.0],
          colors: [
            topColor,
            Color.lerp(topColor, bottomColor, 0.45)!,
            bottomColor,
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Shared tonal surface decoration for Settings cards, Source rows, and list
/// items — crisp 14px radius, subtle hairline border, zero boxy drop shadows.
BoxDecoration skyGlassCardDecoration({
  required bool isDark,
  bool hovered = false,
  Color? accentColor,
  double radius = AppRadii.md,
}) {
  return BoxDecoration(
    color: isDark
        ? (hovered ? const Color(0xFF212531) : const Color(0xFF191C24))
        : (hovered ? const Color(0xFFFFFFFF) : const Color(0xF2FFFFFF)),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: hovered && accentColor != null
          ? accentColor.withValues(alpha: 0.45)
          : (isDark
              ? Colors.white.withValues(alpha: hovered ? 0.11 : 0.06)
              : Colors.black.withValues(alpha: hovered ? 0.10 : 0.055)),
      width: 1,
    ),
    boxShadow: !isDark && hovered
        ? [
            BoxShadow(
              color: const Color(0xFF1A2540).withValues(alpha: 0.07),
              blurRadius: 16,
              offset: const Offset(0, 4),
              spreadRadius: -2,
            ),
          ]
        : null,
  );
}
