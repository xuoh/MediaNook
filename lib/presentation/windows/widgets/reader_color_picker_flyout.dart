import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/reader_settings.dart';
import '../theme/app_icons.dart';
import 'acrylic_overlay_panel.dart';
import 'modern_ui.dart';
import 'reader_workbench_shell.dart';

/// Full-spectrum HSV color picker & custom theme manager flyout for readers:
/// - Built-in presets + user-saved custom themes (apply / delete)
/// - Interactive 2D Saturation-Value square + 360° Hue rainbow bar + `#RRGGBB` input
/// - Supports picking arbitrary Background Color AND optional Foreground Text Color
/// - One-click "保存为新主题" (Save as New Theme) persisted to SQLite preferences
class ReaderColorThemeFlyout extends ConsumerStatefulWidget {
  const ReaderColorThemeFlyout({
    super.key,
    required this.palette,
  });

  final ReaderWorkbenchPalette palette;

  @override
  ConsumerState<ReaderColorThemeFlyout> createState() =>
      _ReaderColorThemeFlyoutState();
}

class _ReaderColorThemeFlyoutState
    extends ConsumerState<ReaderColorThemeFlyout> {
  bool _editingForeground = false;
  late HSVColor _hsv;
  final TextEditingController _hexController = TextEditingController();
  final TextEditingController _themeNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final s = ref.read(appSettingsProvider).asData?.value.reflowSettings ??
        const ReflowReaderSettings();
    final initialBg = s.customBackgroundArgb != null
        ? Color(s.customBackgroundArgb!)
        : ReaderWorkbenchPalette.forPreset(s.themePreset).paperBg;
    _hsv = HSVColor.fromColor(initialBg);
    _hexController.text = _colorToHex(initialBg);
  }

  @override
  void dispose() {
    _hexController.dispose();
    _themeNameController.dispose();
    super.dispose();
  }

  static String _colorToHex(Color c) {
    final r = (c.r * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${(r + g + b).toUpperCase()}';
  }

  static Color? _tryParseHex(String raw) {
    var clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 3) {
      clean = '${clean[0]}${clean[0]}${clean[1]}${clean[1]}${clean[2]}${clean[2]}';
    }
    if (clean.length != 6) return null;
    final val = int.tryParse('FF$clean', radix: 16);
    if (val == null) return null;
    return Color(val);
  }

  void _syncHsvFromTarget(ReflowReaderSettings s, ReaderWorkbenchPalette p) {
    final targetColor = _editingForeground
        ? (s.customForegroundArgb != null
            ? Color(s.customForegroundArgb!)
            : p.proseForeground)
        : (s.customBackgroundArgb != null
            ? Color(s.customBackgroundArgb!)
            : p.paperBg);
    _hsv = HSVColor.fromColor(targetColor);
    _hexController.text = _colorToHex(targetColor);
  }

  void _applyPickedColor(HSVColor nextHsv, ReflowReaderSettings current) {
    final color = nextHsv.toColor();
    setState(() {
      _hsv = nextHsv;
      _hexController.text = _colorToHex(color);
    });

    final argb = color.toARGB32();
    final baseBg = current.customBackgroundArgb ??
        ReaderWorkbenchPalette.forPreset(current.themePreset).paperBg.toARGB32();

    final updated = _editingForeground
        ? current.copyWith(
            customBackgroundArgb: baseBg,
            customForegroundArgb: argb,
            activeCustomThemeId: null,
          )
        : current.copyWith(
            customBackgroundArgb: argb,
            activeCustomThemeId: null,
          );
    ref.read(appSettingsProvider.notifier).updateReflowSettings(updated);
  }

  void _saveAsNewTheme(ReflowReaderSettings current, bool isZh) {
    final rawName = _themeNameController.text.trim();
    final bgArgb = current.customBackgroundArgb ??
        ReaderWorkbenchPalette.forPreset(current.themePreset).paperBg.toARGB32();
    final hexLabel = _colorToHex(Color(bgArgb));
    final name = rawName.isEmpty
        ? AppLocalizations.of(context).customThemeDefaultName(hexLabel)
        : rawName;

    final newTheme = CustomReaderTheme(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      backgroundArgb: bgArgb,
      foregroundArgb: current.customForegroundArgb,
    );

    final updated = current.copyWith(
      customBackgroundArgb: newTheme.backgroundArgb,
      customForegroundArgb: newTheme.foregroundArgb,
      activeCustomThemeId: newTheme.id,
      savedCustomThemes: [...current.savedCustomThemes, newTheme],
    );
    ref.read(appSettingsProvider.notifier).updateReflowSettings(updated);
    _themeNameController.clear();
  }

  void _deleteSavedTheme(ReflowReaderSettings current, String id) {
    final remaining =
        current.savedCustomThemes.where((t) => t.id != id).toList();
    final clearActive = current.activeCustomThemeId == id;
    final updated = current.copyWith(
      savedCustomThemes: remaining,
      activeCustomThemeId: clearActive ? null : current.activeCustomThemeId,
    );
    ref.read(appSettingsProvider.notifier).updateReflowSettings(updated);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';
    final s = ref.watch(appSettingsProvider).asData?.value.reflowSettings ??
        const ReflowReaderSettings();
    final p = ReaderWorkbenchPalette.fromSettings(s);

    return AcrylicOverlayPanel(
      darkOverride: p.isDark,
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 336,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ---- Header + Live Sample ----
              Row(
                children: [
                  Text(
                    AppLocalizations.of(context).backgroundCustomThemes,
                    style: TextStyle(
                      color: p.foreground,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.paperBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      AppLocalizations.of(context).aaPreview,
                      style: TextStyle(
                        color: p.proseForeground,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ---- Built-in Presets ----
              Text(
                AppLocalizations.of(context).presets,
                style: TextStyle(color: p.muted, fontSize: 11.5),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _PresetChip(
                    label: l10n.themeLight,
                    bg: const Color(0xFFFFFFFF),
                    fg: const Color(0xFF1E293B),
                    selected: s.customBackgroundArgb == null &&
                        s.themePreset == ReaderThemePreset.light,
                    accent: p.accent,
                    onTap: () {
                      final next = s.selectBuiltInPreset(ReaderThemePreset.light);
                      ref
                          .read(appSettingsProvider.notifier)
                          .updateReflowSettings(next);
                      setState(() {
                        _editingForeground = false;
                        _hsv = HSVColor.fromColor(const Color(0xFFFFFFFF));
                        _hexController.text = '#FFFFFF';
                      });
                    },
                  ),
                  _PresetChip(
                    label: l10n.themeSepia,
                    bg: const Color(0xFFF8F2E2),
                    fg: const Color(0xFF3A2E21),
                    selected: s.customBackgroundArgb == null &&
                        s.themePreset == ReaderThemePreset.sepia,
                    accent: p.accent,
                    onTap: () {
                      final next = s.selectBuiltInPreset(ReaderThemePreset.sepia);
                      ref
                          .read(appSettingsProvider.notifier)
                          .updateReflowSettings(next);
                      setState(() {
                        _editingForeground = false;
                        _hsv = HSVColor.fromColor(const Color(0xFFF8F2E2));
                        _hexController.text = '#F8F2E2';
                      });
                    },
                  ),
                  _PresetChip(
                    label: AppLocalizations.of(context).eyeGreen,
                    bg: const Color(0xFFC7EDCC),
                    fg: const Color(0xFF1F3324),
                    selected: s.activeCustomThemeId == null &&
                        s.customBackgroundArgb == 0xFFC7EDCC,
                    accent: p.accent,
                    onTap: () {
                      final next = s.copyWith(
                        customBackgroundArgb: 0xFFC7EDCC,
                        customForegroundArgb: null,
                        activeCustomThemeId: null,
                      );
                      ref
                          .read(appSettingsProvider.notifier)
                          .updateReflowSettings(next);
                      setState(() {
                        _editingForeground = false;
                        _hsv = HSVColor.fromColor(const Color(0xFFC7EDCC));
                        _hexController.text = '#C7EDCC';
                      });
                    },
                  ),
                  _PresetChip(
                    label: l10n.themeDarkGray,
                    bg: const Color(0xFF1E2332),
                    fg: const Color(0xFFE2E8F0),
                    selected: s.customBackgroundArgb == null &&
                        s.themePreset == ReaderThemePreset.darkGray,
                    accent: p.accent,
                    onTap: () {
                      final next =
                          s.selectBuiltInPreset(ReaderThemePreset.darkGray);
                      ref
                          .read(appSettingsProvider.notifier)
                          .updateReflowSettings(next);
                      setState(() {
                        _editingForeground = false;
                        _hsv = HSVColor.fromColor(const Color(0xFF1E2332));
                        _hexController.text = '#1E2332';
                      });
                    },
                  ),
                  _PresetChip(
                    label: l10n.themePureBlack,
                    bg: const Color(0xFF0B0D12),
                    fg: const Color(0xFFD1D5DB),
                    selected: s.customBackgroundArgb == null &&
                        s.themePreset == ReaderThemePreset.pureBlack,
                    accent: p.accent,
                    onTap: () {
                      final next =
                          s.selectBuiltInPreset(ReaderThemePreset.pureBlack);
                      ref
                          .read(appSettingsProvider.notifier)
                          .updateReflowSettings(next);
                      setState(() {
                        _editingForeground = false;
                        _hsv = HSVColor.fromColor(const Color(0xFF0B0D12));
                        _hexController.text = '#0B0D12';
                      });
                    },
                  ),
                ],
              ),

              // ---- Saved User Custom Themes ----
              if (s.savedCustomThemes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).savedCustomThemes,
                  style: TextStyle(color: p.muted, fontSize: 11.5),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final ct in s.savedCustomThemes)
                      _SavedCustomThemeChip(
                        theme: ct,
                        selected: s.activeCustomThemeId == ct.id,
                        accent: p.accent,
                        onSelect: () {
                          final next = s.selectCustomTheme(ct);
                          ref
                              .read(appSettingsProvider.notifier)
                              .updateReflowSettings(next);
                          setState(() {
                            _editingForeground = false;
                            _hsv = HSVColor.fromColor(Color(ct.backgroundArgb));
                            _hexController.text =
                                _colorToHex(Color(ct.backgroundArgb));
                          });
                        },
                        onDelete: () => _deleteSavedTheme(s, ct.id),
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 14),
              Container(height: 1, color: p.border),
              const SizedBox(height: 12),

              // ---- Custom Color Picker Target Switch (Background vs Text) ----
              Row(
                children: [
                  _TargetSwitchPill(
                    label: AppLocalizations.of(context).background,
                    selected: !_editingForeground,
                    palette: p,
                    onTap: () {
                      setState(() {
                        _editingForeground = false;
                        _syncHsvFromTarget(s, p);
                      });
                    },
                  ),
                  const SizedBox(width: 6),
                  _TargetSwitchPill(
                    label: AppLocalizations.of(context).textColor,
                    selected: _editingForeground,
                    palette: p,
                    onTap: () {
                      setState(() {
                        _editingForeground = true;
                        _syncHsvFromTarget(s, p);
                      });
                    },
                  ),
                  const Spacer(),
                  if (s.customForegroundArgb != null)
                    HoverButton(
                      onPressed: () {
                        final next = s.copyWith(customForegroundArgb: null);
                        ref
                            .read(appSettingsProvider.notifier)
                            .updateReflowSettings(next);
                      },
                      builder: (context, states) => Text(
                        AppLocalizations.of(context).autoText,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.5,
                          decoration: states.isHovered
                              ? TextDecoration.underline
                              : TextDecoration.none,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // ---- 2D Saturation-Value Canvas ----
              _SaturationValueCanvas(
                hsv: _hsv,
                onChanged: (next) => _applyPickedColor(next, s),
              ),
              const SizedBox(height: 10),

              // ---- 360° Hue Rainbow Slider ----
              _HueSliderBar(
                hue: _hsv.hue,
                onChanged: (nextHue) =>
                    _applyPickedColor(_hsv.withHue(nextHue), s),
              ),
              const SizedBox(height: 10),

              // ---- Hex Input Row ----
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _hsv.toColor(),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.border),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextBox(
                      controller: _hexController,
                      placeholder: '#FFFFFF',
                      unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      decoration: WidgetStateProperty.resolveWith((states) {
                        return BoxDecoration(
                          color: p.isDark ? p.sidebarBg : p.paperBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: states.isFocused ? p.accent : p.border,
                          ),
                        );
                      }),
                      style: TextStyle(
                        color: p.foreground,
                        fontSize: 12.5,
                        fontFamily: 'Consolas',
                      ),
                      onSubmitted: (raw) {
                        final parsed = _tryParseHex(raw);
                        if (parsed != null) {
                          _applyPickedColor(HSVColor.fromColor(parsed), s);
                        }
                      },
                      onChanged: (raw) {
                        final parsed = _tryParseHex(raw);
                        if (parsed != null) {
                          final nextHsv = HSVColor.fromColor(parsed);
                          setState(() => _hsv = nextHsv);
                          final argb = parsed.toARGB32();
                          final baseBg = s.customBackgroundArgb ?? p.paperBg.toARGB32();
                          ref
                              .read(appSettingsProvider.notifier)
                              .updateReflowSettings(
                                _editingForeground
                                    ? s.copyWith(
                                        customBackgroundArgb: baseBg,
                                        customForegroundArgb: argb,
                                        activeCustomThemeId: null,
                                      )
                                    : s.copyWith(
                                        customBackgroundArgb: argb,
                                        activeCustomThemeId: null,
                                      ),
                              );
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // ---- Save as New Theme Row ----
              Row(
                children: [
                  Expanded(
                    child: TextBox(
                      controller: _themeNameController,
                      placeholder:
                          AppLocalizations.of(context).newThemeName,
                      unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      decoration: WidgetStateProperty.resolveWith((states) {
                        return BoxDecoration(
                          color: p.isDark ? p.sidebarBg : p.paperBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: states.isFocused ? p.accent : p.border,
                          ),
                        );
                      }),
                      style: TextStyle(color: p.foreground, fontSize: 12),
                      onSubmitted: (_) => _saveAsNewTheme(s, isZh),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ModernPillButton(
                    label: AppLocalizations.of(context).saveTheme,
                    compact: true,
                    variant: ModernButtonVariant.primary,
                    onPressed: () => _saveAsNewTheme(s, isZh),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetSwitchPill extends StatelessWidget {
  const _TargetSwitchPill({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? palette.activeItemBg : palette.statsCardBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? palette.accent : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? palette.accent : palette.foreground,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.bg,
    required this.fg,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color fg;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? accent : Colors.grey.withValues(alpha: 0.38),
            width: selected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SavedCustomThemeChip extends StatelessWidget {
  const _SavedCustomThemeChip({
    required this.theme,
    required this.selected,
    required this.accent,
    required this.onSelect,
    required this.onDelete,
  });

  final CustomReaderTheme theme;
  final bool selected;
  final Color accent;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bg = Color(theme.backgroundArgb);
    final fg = theme.foregroundArgb != null
        ? Color(theme.foregroundArgb!)
        : (bg.computeLuminance() < 0.42
            ? const Color(0xFFE2E8F0)
            : const Color(0xFF1E293B));

    return GestureDetector(
      onTap: onSelect,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 4, 5, 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? accent : Colors.grey.withValues(alpha: 0.4),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                theme.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  AppIcons.close,
                  size: 11,
                  color: fg.withValues(alpha: 0.72),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaturationValueCanvas extends StatelessWidget {
  const _SaturationValueCanvas({
    required this.hsv,
    required this.onChanged,
  });

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  void _updateAt(Offset local, Size size) {
    final s = (local.dx / size.width).clamp(0.0, 1.0);
    final v = (1.0 - (local.dy / size.height)).clamp(0.0, 1.0);
    onChanged(hsv.withSaturation(s).withValue(v));
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 126,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, 126);
          return GestureDetector(
            onPanDown: (d) => _updateAt(d.localPosition, size),
            onPanUpdate: (d) => _updateAt(d.localPosition, size),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CustomPaint(
                size: size,
                painter: _SvBoxPainter(hsv: hsv),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SvBoxPainter extends CustomPainter {
  const _SvBoxPainter({required this.hsv});
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pureHue = HSVColor.fromAHSV(1.0, hsv.hue, 1.0, 1.0).toColor();

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [const Color(0xFFFFFFFF), pureHue],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xFF000000)],
        ).createShader(rect),
    );

    final thumbPos = Offset(
      hsv.saturation * size.width,
      (1.0 - hsv.value) * size.height,
    );
    canvas.drawCircle(
      thumbPos,
      7,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawCircle(
      thumbPos,
      5,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SvBoxPainter oldDelegate) =>
      oldDelegate.hsv != hsv;
}

class _HueSliderBar extends StatelessWidget {
  const _HueSliderBar({
    required this.hue,
    required this.onChanged,
  });

  final double hue;
  final ValueChanged<double> onChanged;

  static const List<Color> _hueStops = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          void update(Offset local) {
            final nextHue = ((local.dx / w).clamp(0.0, 1.0)) * 360.0;
            onChanged(nextHue);
          }

          final thumbX = ((hue / 360.0).clamp(0.0, 1.0)) * w;
          return GestureDetector(
            onPanDown: (d) => update(d.localPosition),
            onPanUpdate: (d) => update(d.localPosition),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: const LinearGradient(colors: _hueStops),
                  ),
                ),
                Positioned(
                  left: (thumbX - 7).clamp(0.0, w - 14),
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
