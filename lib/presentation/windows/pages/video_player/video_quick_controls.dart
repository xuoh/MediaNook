part of 'video_player_page.dart';

enum _QuickPanel { speed, volume }

const _actionSize = 40.0;
const _actionInset = 20.0;
const _actionBottom = 14.0;

/// Same hit area for each icon. The accent and indicator only appear for
/// selected controls. Tooltips and semantics retain the full command name.
class _PlayerAction extends StatelessWidget {
  const _PlayerAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.showTip = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;
  final bool showTip;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accentOnDark;
    final button = Semantics(
      label: showTip ? null : label,
      button: true,
      selected: active,
      child: HoverButton(
        onPressed: onPressed,
        builder: (context, states) {
          final over = states.contains(WidgetState.hovered);
          final focused = states.contains(WidgetState.focused);
          return AnimatedContainer(
            duration: AppDurations.fast,
            width: _actionSize,
            height: _actionSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: focused ? accent : Colors.transparent),
              color: states.contains(WidgetState.pressed)
                  ? const Color(0x42FFFFFF)
                  : over
                  ? const Color(0x23FFFFFF)
                  : Colors.transparent,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 21, color: active ? accent : Colors.white),
                if (active)
                  Positioned(
                    bottom: 3,
                    child: Container(
                      height: 2,
                      width: 12,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: AppRadii.fullAll,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
    if (!showTip) return button;
    return Tooltip(
      message: label,
      style: const TooltipThemeData(
        preferBelow: false,
        waitDuration: Duration(milliseconds: 300),
      ),
      child: button,
    );
  }
}

class _FloatingSurface extends StatelessWidget {
  const _FloatingSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF515181E),
        border: Border.all(color: const Color(0x29FFFFFF)),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 24,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Reuse the user's saved presets, including an unsaved current speed.
/// A clipped list is scrollable on short windows and opens on the current row.
class _SpeedMenu extends StatefulWidget {
  const _SpeedMenu({
    super.key,
    required this.values,
    required this.rate,
    required this.choose,
    required this.configure,
  });
  final List<double> values;
  final double rate;
  final ValueChanged<double> choose;
  final VoidCallback configure;

  @override
  State<_SpeedMenu> createState() => _SpeedMenuState();
}

class _SpeedMenuState extends State<_SpeedMenu> {
  final _scroll = ScrollController();
  static const _row = 35.0;
  int? _cursor;

  bool handleKey(LogicalKeyboardKey key, {required bool repeat}) {
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (!repeat) {
        widget.choose(_cursor == null ? widget.rate : widget.values[_cursor!]);
      }
      return true;
    }
    if (key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown) {
      return false;
    }
    final next =
        ((_cursor ?? widget.values.indexOf(widget.rate)) +
                (key == LogicalKeyboardKey.arrowDown ? 1 : -1))
            .clamp(0, widget.values.length - 1);
    setState(() => _cursor = next);
    if (_scroll.hasClients) {
      final pos = _scroll.position;
      _scroll.jumpTo(
        ((next + .5) * _row - pos.viewportDimension / 2).clamp(
          0.0,
          pos.maxScrollExtent,
        ),
      );
    }
    return true;
  }

  @override
  void didUpdateWidget(_SpeedMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rate != oldWidget.rate ||
        widget.values.length != oldWidget.values.length) {
      _cursor = null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final at = widget.values.indexOf(widget.rate);
      final position = _scroll.position;
      _scroll.jumpTo(
        ((at + .5) * _row - position.viewportDimension / 2).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final accent = context.palette.accentOnDark;
    return _FloatingSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 3, 3, 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.vpQuickSpeed,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _CinemaIconBtn(
                  key: const Key('vp_speed_configure'),
                  icon: AppIcons.settings,
                  tooltip: l.vpDrawerSpeedTitle,
                  onPressed: widget.configure,
                ),
              ],
            ),
          ),
          Container(height: 1, color: const Color(0x22FFFFFF)),
          Flexible(
            child: ListView.builder(
              controller: _scroll,
              shrinkWrap: true,
              itemExtent: _row,
              padding: const EdgeInsets.all(5),
              itemCount: widget.values.length,
              itemBuilder: (context, index) {
                final value = widget.values[index];
                final selected = value == widget.rate;
                final label = value == 1
                    ? l.vpNormalSpeed
                    : _VideoPlayerPageState._formatSpeed(value);
                return Semantics(
                  selected: selected,
                  button: true,
                  child: HoverButton(
                    key: ValueKey('vp_rate_$value'),
                    onPressed: () => widget.choose(value),
                    builder: (context, states) {
                      final hover =
                          _cursor == index ||
                          states.contains(WidgetState.hovered) ||
                          states.contains(WidgetState.focused);
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 1),
                        decoration: BoxDecoration(
                          color: hover
                              ? const Color(0x23FFFFFF)
                              : selected
                              ? accent.withValues(alpha: .12)
                              : Colors.transparent,
                          borderRadius: AppRadii.smAll,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 34,
                              child: selected
                                  ? Icon(
                                      AppIcons.check,
                                      size: 16,
                                      color: accent,
                                    )
                                  : null,
                            ),
                            Text(
                              label,
                              style: TextStyle(
                                color: selected ? accent : Colors.white,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
