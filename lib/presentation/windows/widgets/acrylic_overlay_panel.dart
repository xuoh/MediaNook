import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';

/// Frosted Windows 11 Acrylic floating panel used by immersive readers for
/// toolbars, chapter/TOC drawers, bookmarks, and layout/typography flyouts.
class AcrylicOverlayPanel extends StatelessWidget {
  const AcrylicOverlayPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.padding = EdgeInsets.zero,
    this.sigma = 18.0,
    this.darkOverride,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double sigma;
  final bool? darkOverride;

  @override
  Widget build(BuildContext context) {
    final isDark =
        darkOverride ?? FluentTheme.of(context).brightness == Brightness.dark;
    final tint = isDark
        ? const Color(0xFF191C24).withValues(alpha: 0.88)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.92);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: borderRadius,
              border: Border.all(color: borderColor, width: 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
