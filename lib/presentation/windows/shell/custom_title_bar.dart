import 'package:fluent_ui/fluent_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../widgets/modern_ui.dart';

/// Frameless Windows 11 custom title bar with drag region and native-style
/// Minimize / Maximize-Restore / Close buttons built purely with `fluent_ui`.
class CustomTitleBar extends StatefulWidget {
  const CustomTitleBar({
    super.key,
    required this.title,
    this.leading,
    this.center,
    this.actions,
    this.height = 40.0,
    this.backgroundColor,
    this.forceDark = false,
  });

  final String title;
  final Widget? leading;
  final Widget? center;
  final List<Widget>? actions;
  final double height;
  final Color? backgroundColor;
  final bool forceDark;

  @override
  State<CustomTitleBar> createState() => _CustomTitleBarState();
}

class _CustomTitleBarState extends State<CustomTitleBar> {
  bool _isMaximized = false;
  ListenerId? _listenerId;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (_isWidgetTest) return;
    _isMaximized = WindowManager.instance.getCurrent()?.isMaximized ?? false;
    _listenerId = WindowManager.instance.addListener((event) {
      if (!mounted) return;
      if (event is WindowMaximizedEvent) {
        setState(() => _isMaximized = true);
      } else if (event is WindowRestoredEvent || event is WindowResizedEvent) {
        final max = WindowManager.instance.getCurrent()?.isMaximized ?? false;
        if (max != _isMaximized) {
          setState(() => _isMaximized = max);
        }
      }
    });
  }

  @override
  void dispose() {
    if (_listenerId != null) {
      WindowManager.instance.removeListener(_listenerId!);
    }
    super.dispose();
  }

  void _toggleMaximize() {
    if (_isWidgetTest) return;
    final win = WindowManager.instance.getCurrent();
    if (win == null) return;
    if (win.isMaximized) {
      win.unmaximize();
    } else {
      win.maximize();
    }
    setState(() => _isMaximized = win.isMaximized);
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = widget.forceDark || theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF1A1A1A);

    return Container(
      height: widget.height,
      color: widget.backgroundColor ?? Colors.transparent,
      child: Row(
        children: [
          if (widget.leading != null) widget.leading!,
          Expanded(
            child: DragToMoveArea(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onDoubleTap: _toggleMaximize,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      if (widget.leading == null) ...[
                        const AppBrandIcon(size: 20),
                        const SizedBox(width: 10),
                      ],
                      Text(
                        widget.title,
                        style: theme.typography.caption?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: fg.withValues(alpha: 0.9),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.center != null) ...[
                        const SizedBox(width: 16),
                        Expanded(child: widget.center!),
                      ] else
                        const Spacer(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.actions != null) ...widget.actions!,
          _WindowCaptionButton(
            icon: FluentIcons.chrome_minimize,
            foreground: fg,
            isDark: isDark,
            onPressed: () => WindowManager.instance.getCurrent()?.minimize(),
          ),
          _WindowCaptionButton(
            icon: _isMaximized
                ? FluentIcons.chrome_restore
                : FluentIcons.checkbox,
            foreground: fg,
            isDark: isDark,
            onPressed: _toggleMaximize,
          ),
          _WindowCaptionButton(
            icon: FluentIcons.chrome_close,
            foreground: fg,
            isDark: isDark,
            isClose: true,
            onPressed: () => WindowManager.instance.getCurrent()?.close(),
          ),
        ],
      ),
    );
  }
}

class _WindowCaptionButton extends StatelessWidget {
  const _WindowCaptionButton({
    required this.icon,
    required this.foreground,
    required this.isDark,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final Color foreground;
  final bool isDark;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final hovered = states.isHovered;
        final pressed = states.isPressed;
        Color bg = Colors.transparent;
        Color fg = foreground;
        if (isClose) {
          if (pressed) {
            bg = const Color(0xFFB3261E);
            fg = Colors.white;
          } else if (hovered) {
            bg = const Color(0xFFC42B1C);
            fg = Colors.white;
          }
        } else if (pressed) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08);
        } else if (hovered) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05);
        }
        return Container(
          width: 46,
          height: double.infinity,
          color: bg,
          alignment: Alignment.center,
          child: Icon(icon, size: 10, color: fg),
        );
      },
    );
  }
}
