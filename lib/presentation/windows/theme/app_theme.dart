import 'package:fluent_ui/fluent_ui.dart';

/// Strict 5-tier border-radius scale for MediaNook v2.0.
abstract final class AppRadii {
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double full = 999;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get fullAll => BorderRadius.circular(full);
}

/// 4px-grid spacing tokens.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// Unified motion tokens.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
  static const Curve curve = Curves.easeOutCubic;
}

/// Semantic color & surface palette tuned for Windows 11 Mica translucency
/// with soft modern elevation layers (no harsh Win10 borders).
class AppPalette {
  const AppPalette({
    required this.isDark,
    required this.accent,
    required this.accentOnDark,
    required this.accentGlowOnDark,
    required this.canvas,
    required this.sidebar,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.elevatedSurface,
    required this.borderSubtle,
    required this.borderHover,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accentSoft,
    required this.accentText,
    required this.danger,
    required this.success,
    required this.warning,
  });

  final bool isDark;
  final Color accent;

  /// High-contrast accent hue lifted for permanently dark cinema / blurred
  /// media backdrops (video player, audio now-playing, collection heroes),
  /// faithful to the active system accent color in both light and dark modes.
  final Color accentOnDark;

  /// Extra-bright tinted highlight foreground on dark overlays (active queue
  /// row title, active round icon button foreground, lyric highlight).
  final Color accentGlowOnDark;

  /// Main content area fill (gently translucent to let Win11 Mica glow through).
  final Color canvas;

  /// Sidebar surface (slightly more translucent for authentic Mica depth).
  final Color sidebar;

  /// Card / group background.
  final Color surface1;

  /// Interactive input / pill / control fill.
  final Color surface2;

  /// Hover / active pill fill.
  final Color surface3;

  /// Floating dialogs, popovers, command palette.
  final Color elevatedSurface;

  /// Hairline subtle stroke (4–6% alpha).
  final Color borderSubtle;

  /// Hovered hairline stroke (10–14% alpha).
  final Color borderHover;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  /// Soft tinted pill fill derived from accent color.
  final Color accentSoft;

  /// High-contrast accent foreground text/icon color.
  final Color accentText;

  final Color danger;
  final Color success;
  final Color warning;

  factory AppPalette.of(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rawAccent = theme.accentColor.defaultBrushFor(theme.brightness);
    // Keep system accent vibrant and hue-faithful in dark mode without drifting
    // non-blue system accents toward hardcoded blue.
    final accent = isDark
        ? Color.lerp(rawAccent, Colors.white, 0.16)!
        : rawAccent;
    final darkBaseAccent = theme.accentColor.defaultBrushFor(Brightness.dark);
    final accentOnDark = Color.lerp(darkBaseAccent, Colors.white, 0.24)!;
    final accentGlowOnDark = Color.lerp(darkBaseAccent, Colors.white, 0.46)!;

    if (isDark) {
      return AppPalette(
        isDark: true,
        accent: accent,
        accentOnDark: accentOnDark,
        accentGlowOnDark: accentGlowOnDark,
        canvas: const Color(0xE8111319),
        sidebar: const Color(0xCF0D0F14),
        surface1: const Color(0xFF191C24),
        surface2: const Color(0xFF212531),
        surface3: const Color(0xFF2B3040),
        elevatedSurface: const Color(0xF51B1F2A),
        borderSubtle: Colors.white.withValues(alpha: 0.06),
        borderHover: Colors.white.withValues(alpha: 0.13),
        textPrimary: const Color(0xFFF2F4F8),
        textSecondary: const Color(0xFF9BA3B8),
        textTertiary: const Color(0xFF69728A),
        accentSoft: accent.withValues(alpha: 0.16),
        accentText: Color.lerp(accent, Colors.white, 0.25)!,
        danger: const Color(0xFFEF5350),
        success: const Color(0xFF4ADE80),
        warning: const Color(0xFFFBBF24),
      );
    }

    return AppPalette(
      isDark: false,
      accent: accent,
      accentOnDark: accentOnDark,
      accentGlowOnDark: accentGlowOnDark,
      canvas: const Color(0xEBF7F8FB),
      sidebar: const Color(0xD4EEF1F7),
      surface1: const Color(0xF2FFFFFF),
      surface2: const Color(0xFFEEF1F7),
      surface3: const Color(0xFFE3E8F2),
      elevatedSurface: const Color(0xFAFFFFFF),
      borderSubtle: Colors.black.withValues(alpha: 0.055),
      borderHover: Colors.black.withValues(alpha: 0.11),
      textPrimary: const Color(0xFF141824),
      textSecondary: const Color(0xFF5D667B),
      textTertiary: const Color(0xFF8C95AA),
      accentSoft: accent.withValues(alpha: 0.11),
      accentText: accent,
      danger: const Color(0xFFDC2626),
      success: const Color(0xFF16A34A),
      warning: const Color(0xFFD97706),
    );
  }

  /// Soft resting card shadow (subtle, never harsh black).
  List<BoxShadow> restingShadow({Color? tint}) {
    final base = tint ?? (isDark ? Colors.black : const Color(0xFF1A2540));
    return [
      BoxShadow(
        color: base.withValues(alpha: isDark ? 0.30 : 0.07),
        blurRadius: isDark ? 16 : 12,
        offset: const Offset(0, 4),
        spreadRadius: -2,
      ),
    ];
  }

  /// Elevated hover shadow with optional tinted bloom.
  List<BoxShadow> hoverShadow({Color? tint}) {
    final base = tint ?? (isDark ? Colors.black : const Color(0xFF1A2540));
    return [
      BoxShadow(
        color: base.withValues(alpha: isDark ? 0.45 : 0.14),
        blurRadius: isDark ? 26 : 22,
        offset: const Offset(0, 10),
        spreadRadius: -4,
      ),
      if (tint != null)
        BoxShadow(
          color: tint.withValues(alpha: isDark ? 0.18 : 0.10),
          blurRadius: 18,
          offset: const Offset(0, 4),
        ),
    ];
  }

  /// Floating popup / modal shadow.
  List<BoxShadow> overlayShadow() {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.14),
        blurRadius: 36,
        offset: const Offset(0, 14),
        spreadRadius: -6,
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
        blurRadius: 8,
        offset: const Offset(0, 2),
      ),
    ];
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => AppPalette.of(this);
}
