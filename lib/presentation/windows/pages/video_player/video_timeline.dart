import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';

import '../../theme/app_theme.dart';
import 'video_preview_frames.dart';

/// A press previews. Only the matching primary pointer's release commits.
class VideoTimeline extends StatefulWidget {
  const VideoTimeline({
    super.key,
    required this.progress,
    required this.buffered,
    required this.duration,
    required this.onPreview,
    required this.onCommit,
    required this.onCancel,
    required this.label,
    this.localPath,
    this.compact = false,
  });
  final double progress, buffered;
  final Duration duration;
  final String Function(Duration) label;
  final ValueChanged<double> onPreview, onCommit;
  final VoidCallback onCancel;
  final String? localPath;
  final bool compact;

  @override
  State<VideoTimeline> createState() => VideoTimelineState();
}

class VideoTimelineState extends State<VideoTimeline> {
  int? _pointer;
  double? _preview;
  Timer? _delay;
  VideoPreviewFrames? _frames;
  Uint8List? _image;
  int? _second;

  @override
  void didUpdateWidget(VideoTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.localPath != oldWidget.localPath ||
        widget.duration == Duration.zero) {
      _reset();
      if (widget.localPath != oldWidget.localPath) {
        unawaited(_frames?.dispose());
        _frames = null;
      }
    }
  }

  void _reset() {
    _delay?.cancel();
    _pointer = null;
    _preview = null;
    _second = null;
    _image = null;
  }

  void cancel() {
    final dragging = _pointer != null;
    setState(_reset);
    if (dragging) widget.onCancel();
  }

  @override
  void dispose() {
    _delay?.cancel();
    unawaited(_frames?.dispose());
    super.dispose();
  }

  void _point(double ratio) {
    if (widget.duration <= Duration.zero) return;
    setState(() => _preview = ratio);
    if (_pointer != null) widget.onPreview(ratio);
    final path = widget.localPath;
    if (path == null || widget.compact) return;
    final second = math.min(
      (widget.duration.inMilliseconds * ratio / 1000).floor(),
      (widget.duration.inMilliseconds - 1) ~/ 1000,
    );
    if (second == _second) return;
    _second = second;
    _image = null;
    _delay?.cancel();
    _delay = Timer(const Duration(milliseconds: 160), () async {
      final frames = _frames ??= VideoPreviewFrames(path);
      final bytes = await frames.at(Duration(seconds: second));
      if (mounted && identical(frames, _frames) && _second == second) {
        setState(() => _image = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final color = context.palette.accentOnDark;
    final height = preview == null ? 4.0 : 6.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double ratio(double x) => width <= 0 ? 0 : (x / width).clamp(0.0, 1.0);
        final bubbleWidth = math.min(width, _image == null ? 92.0 : 168.0);
        Widget track(double fraction, Color tint) => Container(
          width: width * fraction.clamp(0.0, 1.0),
          height: height,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: AppRadii.fullAll,
          ),
        );
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (e) {
            if (_pointer == null) _point(ratio(e.localPosition.dx));
          },
          onExit: (_) {
            if (_pointer == null) cancel();
          },
          child: Listener(
            key: const Key('vp_timeline'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (_pointer != null ||
                  widget.duration <= Duration.zero ||
                  e.buttons != kPrimaryButton) {
                return;
              }
              _pointer = e.pointer;
              _point(ratio(e.localPosition.dx));
            },
            onPointerMove: (e) {
              if (_pointer == e.pointer) _point(ratio(e.localPosition.dx));
            },
            onPointerCancel: (e) {
              if (e.pointer == _pointer) cancel();
            },
            onPointerUp: (e) {
              if (_pointer != e.pointer) return;
              final target = ratio(e.localPosition.dx);
              setState(_reset);
              widget.onCommit(target);
            },
            child: SizedBox(
              height: 22,
              width: width,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerLeft,
                children: [
                  track(1, const Color(0x38FFFFFF)),
                  track(widget.buffered, const Color(0x55FFFFFF)),
                  track(widget.progress, color),
                  if (preview != null) ...[
                    Positioned(
                      left: (width * widget.progress - 6).clamp(
                        0.0,
                        math.max(0.0, width - 12),
                      ),
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                        ),
                      ),
                    ),
                    Positioned(
                      left: (width * preview - 1).clamp(
                        0.0,
                        math.max(0.0, width - 2),
                      ),
                      child: Container(
                        width: 2,
                        height: 14,
                        color: Colors.white,
                      ),
                    ),
                    Positioned(
                      bottom: 26,
                      width: bubbleWidth,
                      left: (width * preview - bubbleWidth / 2).clamp(
                        0.0,
                        width - bubbleWidth,
                      ),
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xF5141820),
                            borderRadius: AppRadii.mdAll,
                            border: Border.all(color: const Color(0x47FFFFFF)),
                          ),
                          padding: const EdgeInsets.all(5),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_image case final image?)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: ClipRRect(
                                    borderRadius: AppRadii.smAll,
                                    child: Image.memory(
                                      image,
                                      width: 154,
                                      height: 86,
                                      cacheWidth: 308,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                    ),
                                  ),
                                ),
                              Text(
                                widget.label(
                                  Duration(
                                    milliseconds:
                                        (widget.duration.inMilliseconds *
                                                preview)
                                            .round(),
                                  ),
                                ),
                                key: const Key('vp_timeline_time'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
