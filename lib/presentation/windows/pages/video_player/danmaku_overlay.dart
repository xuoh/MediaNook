import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../../../domain/entities/video_player_entities.dart';

/// Active rendered danmaku item occupying a screen lane.
class ActiveDanmakuItem {
  ActiveDanmakuItem({
    required this.comment,
    required this.spawnTimeSec,
    required this.durationSec,
    required this.lane,
    required this.textWidth,
  });

  final DanmakuComment comment;
  final double spawnTimeSec;
  final double durationSec;
  final int lane;
  final double textWidth;

  double xAt(double nowSec, double canvasWidth) {
    if (comment.mode != DanmakuMode.scroll) {
      return (canvasWidth - textWidth) / 2;
    }
    final progress = (nowSec - spawnTimeSec) / durationSec;
    return canvasWidth - progress * (canvasWidth + textWidth);
  }

  bool isExpired(double nowSec) => nowSec - spawnTimeSec >= durationSec;
}

/// Pure lane-allocation & timeline scheduling engine for danmaku playback.
/// Separated from widgets so collision avoidance, seeking, and keyword blocking
/// can be deterministically unit-tested.
class DanmakuTimelineEngine {
  DanmakuTimelineEngine({
    List<DanmakuComment> comments = const [],
  }) : _comments = _ensureSortedCopy(comments);

  static const double _fixedDurationSec = 4.2;

  static List<DanmakuComment> _ensureSortedCopy(List<DanmakuComment> source) {
    if (source.length <= 1) return List<DanmakuComment>.of(source);
    var sorted = true;
    for (var i = 1; i < source.length; i++) {
      if (source[i].timeSec < source[i - 1].timeSec) {
        sorted = false;
        break;
      }
    }
    if (sorted) return source;
    final copy = List<DanmakuComment>.of(source)
      ..sort((a, b) => a.timeSec.compareTo(b.timeSec));
    return copy;
  }

  List<DanmakuComment> _comments;
  int _cursor = 0;
  double _lastTimeSec = -1.0;
  final List<ActiveDanmakuItem> _active = [];

  List<DanmakuComment> get comments => _comments;
  List<ActiveDanmakuItem> get activeItems => List.unmodifiable(_active);
  List<ActiveDanmakuItem> get _activeInternal => _active;

  void setComments(List<DanmakuComment> next, {double currentTimeSec = 0.0}) {
    _comments = _ensureSortedCopy(next);
    seekTo(currentTimeSec);
  }

  void clearActive() {
    _active.clear();
  }

  /// Resets timeline cursor to [timeSec] using binary search and clears
  /// in-flight items cleanly.
  void seekTo(double timeSec) {
    _active.clear();
    _lastTimeSec = timeSec;
    var lo = 0;
    var hi = _comments.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_comments[mid].timeSec < timeSec) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    _cursor = lo;
  }

  /// Advances the timeline to [nowSec] (shifted video time), spawning due
  /// comments into non-overlapping lanes and pruning expired ones.
  void advance({
    required double nowSec,
    required double canvasWidth,
    required double canvasHeight,
    required VideoPlayerSettings settings,
    required double Function(DanmakuComment comment) measureWidth,
  }) {
    if (canvasWidth <= 0 || canvasHeight <= 0) return;

    // Detect initial tick, backwards seek, or large forward jump (> 2.5s).
    if (_lastTimeSec < 0) {
      seekTo(nowSec <= 0.5 ? 0.0 : nowSec);
    } else if (nowSec < _lastTimeSec - 0.3 || nowSec - _lastTimeSec > 2.5) {
      seekTo(nowSec);
    }
    _lastTimeSec = nowSec;

    // Prune expired items.
    _active.removeWhere((item) => item.isExpired(nowSec));

    if (!settings.danmakuEnabled || _comments.isEmpty) return;

    final laneHeight = settings.danmakuFontSize * 1.42;
    final usableHeight = (canvasHeight * settings.danmakuAreaFraction)
        .clamp(laneHeight, canvasHeight);
    final maxLanes = math.max(1, (usableHeight / laneHeight).floor());
    final blockLower = settings.danmakuBlockKeywords
        .map((k) => k.trim().toLowerCase())
        .where((k) => k.isNotEmpty)
        .toList();

    // Limit simultaneous spawns per frame to keep rendering smooth in dense scenes.
    var spawnedThisTick = 0;
    while (_cursor < _comments.length && _comments[_cursor].timeSec <= nowSec) {
      final comment = _comments[_cursor++];
      if (nowSec - comment.timeSec > 1.2) continue;
      if (settings.danmakuHideTop && comment.mode == DanmakuMode.top) continue;
      if (settings.danmakuHideBottom && comment.mode == DanmakuMode.bottom) {
        continue;
      }
      if (blockLower.isNotEmpty) {
        final lowerText = comment.text.toLowerCase();
        if (blockLower.any(lowerText.contains)) continue;
      }
      if (_active.length >= 160 || spawnedThisTick >= 18) continue;

      final width = measureWidth(comment);
      final duration = comment.mode == DanmakuMode.scroll
          ? settings.danmakuSpeedSeconds
          : _fixedDurationSec;
      final lane = _pickLane(
        mode: comment.mode,
        nowSec: nowSec,
        canvasWidth: canvasWidth,
        newWidth: width,
        newDuration: duration,
        maxLanes: maxLanes,
      );
      if (lane == null) continue;

      _active.add(
        ActiveDanmakuItem(
          comment: comment,
          spawnTimeSec: comment.timeSec,
          durationSec: duration,
          lane: lane,
          textWidth: width,
        ),
      );
      spawnedThisTick++;
    }
  }

  int? _pickLane({
    required DanmakuMode mode,
    required double nowSec,
    required double canvasWidth,
    required double newWidth,
    required double newDuration,
    required int maxLanes,
  }) {
    if (mode == DanmakuMode.top || mode == DanmakuMode.bottom) {
      final occupied = <int>{
        for (final item in _active)
          if (item.comment.mode == mode) item.lane,
      };
      for (var lane = 0; lane < maxLanes; lane++) {
        if (!occupied.contains(lane)) return lane;
      }
      return null;
    }

    // Scroll lane collision check: ensure tail of previous item cleared the
    // right edge AND the new (possibly faster) item will not catch up to it.
    const minGapPx = 28.0;
    final newSpeed = (canvasWidth + newWidth) / newDuration;

    for (var lane = 0; lane < maxLanes; lane++) {
      var free = true;
      for (final existing in _active) {
        if (existing.comment.mode != DanmakuMode.scroll ||
            existing.lane != lane) {
          continue;
        }
        final existingX = existing.xAt(nowSec, canvasWidth);
        final existingRight = existingX + existing.textWidth;
        if (existingRight + minGapPx > canvasWidth) {
          free = false;
          break;
        }
        final existingRemaining =
            existing.durationSec - (nowSec - existing.spawnTimeSec);
        final existingSpeed =
            (canvasWidth + existing.textWidth) / existing.durationSec;
        if (newSpeed > existingSpeed && existingRemaining > 0) {
          final catchUpDist = (newSpeed - existingSpeed) * existingRemaining;
          final currentGap = canvasWidth - existingRight;
          if (catchUpDist + minGapPx > currentGap) {
            free = false;
            break;
          }
        }
      }
      if (free) return lane;
    }
    return null;
  }
}

/// High-FPS `CustomPainter` danmaku canvas layered transparently over video
/// playback (`IgnorePointer` so pointer clicks reach the video underneath).
class DanmakuOverlay extends StatefulWidget {
  const DanmakuOverlay({
    super.key,
    required this.comments,
    required this.positionListenable,
    required this.isPlaying,
    required this.playbackRate,
    required this.settings,
    this.timeOffsetSec = 0.0,
  });

  final List<DanmakuComment> comments;
  final ValueListenable<Duration> positionListenable;
  final bool isPlaying;
  final double playbackRate;
  final VideoPlayerSettings settings;
  final double timeOffsetSec;

  @override
  State<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

class _DanmakuOverlayState extends State<DanmakuOverlay>
    with SingleTickerProviderStateMixin {
  late final DanmakuTimelineEngine _engine = DanmakuTimelineEngine(
    comments: widget.comments,
  );
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<int> _paintVersion = ValueNotifier<int>(0);
  final Map<String, double> _widthCache = <String, double>{};
  final Map<ActiveDanmakuItem, _CachedDanmakuPainters> _painterCache =
      <ActiveDanmakuItem, _CachedDanmakuPainters>{};

  Size _lastSize = Size.zero;
  double _smoothClockSec = 0.0;
  Duration _lastTickElapsed = Duration.zero;
  double _lastStreamPosSec = 0.0;

  void _clearPainterCache() {
    for (final cached in _painterCache.values) {
      cached.dispose();
    }
    _painterCache.clear();
  }

  void _prunePainterCache() {
    if (_painterCache.isEmpty) return;
    final active = _engine._activeInternal;
    if (active.isEmpty) {
      _clearPainterCache();
      return;
    }
    final activeSet = active.toSet();
    _painterCache.removeWhere((item, cached) {
      if (activeSet.contains(item)) return false;
      cached.dispose();
      return true;
    });
  }

  @override
  void initState() {
    super.initState();
    _syncStreamPos();
    widget.positionListenable.addListener(_syncStreamPos);
    _syncTickerState();
  }

  @override
  void didUpdateWidget(covariant DanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      oldWidget.positionListenable.removeListener(_syncStreamPos);
      widget.positionListenable.addListener(_syncStreamPos);
      _syncStreamPos();
    }
    if (!identical(oldWidget.comments, widget.comments)) {
      _widthCache.clear();
      _clearPainterCache();
      _engine.setComments(
        widget.comments,
        currentTimeSec: _smoothClockSec + widget.timeOffsetSec,
      );
      _paintVersion.value++;
    }
    if (oldWidget.settings.danmakuFontSize != widget.settings.danmakuFontSize) {
      _widthCache.clear();
      _clearPainterCache();
    } else if ((oldWidget.settings.danmakuOpacity -
                widget.settings.danmakuOpacity)
            .abs() >
        0.001) {
      _clearPainterCache();
    }
    if (!widget.settings.danmakuEnabled) {
      _clearPainterCache();
      _engine.clearActive();
      _paintVersion.value++;
    }
    if (oldWidget.timeOffsetSec != widget.timeOffsetSec) {
      _clearPainterCache();
      _engine.seekTo(_smoothClockSec + widget.timeOffsetSec);
      _paintVersion.value++;
    }
    _syncTickerState();
  }

  void _syncStreamPos() {
    final nextSec = widget.positionListenable.value.inMilliseconds / 1000.0;
    if ((nextSec - _smoothClockSec).abs() > 0.45 || !widget.isPlaying) {
      _smoothClockSec = nextSec;
    }
    _lastStreamPosSec = nextSec;
  }

  void _syncTickerState() {
    final shouldTick = widget.isPlaying &&
        widget.settings.danmakuEnabled &&
        widget.comments.isNotEmpty;
    if (shouldTick) {
      if (!_ticker.isActive) {
        _lastTickElapsed = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    if (_lastTickElapsed == Duration.zero) {
      _lastTickElapsed = elapsed;
      return;
    }
    final dt = (elapsed - _lastTickElapsed).inMicroseconds / 1e6;
    _lastTickElapsed = elapsed;
    if (dt <= 0 || dt > 0.25) return;

    _smoothClockSec += dt * widget.playbackRate;
    // Gently pull smooth clock toward libmpv's stream clock to prevent drift.
    final drift = _lastStreamPosSec - _smoothClockSec;
    if (drift.abs() > 0.6) {
      _smoothClockSec = _lastStreamPosSec;
    } else if (drift.abs() > 0.08) {
      _smoothClockSec += drift * 0.15;
    }

    if (_lastSize.width > 0 && _lastSize.height > 0) {
      _engine.advance(
        nowSec: _smoothClockSec + widget.timeOffsetSec,
        canvasWidth: _lastSize.width,
        canvasHeight: _lastSize.height,
        settings: widget.settings,
        measureWidth: _measureCommentWidth,
      );
      _prunePainterCache();
      _paintVersion.value++;
    }
  }

  double _measureCommentWidth(DanmakuComment comment) {
    final key = '${widget.settings.danmakuFontSize.round()}:${comment.text}';
    final cached = _widthCache[key];
    if (cached != null) return cached;
    if (_widthCache.length > 600) _widthCache.clear();
    final tp = TextPainter(
      text: TextSpan(
        text: comment.text,
        style: TextStyle(
          fontSize: widget.settings.danmakuFontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Microsoft YaHei UI',
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = tp.width + 8.0;
    tp.dispose();
    _widthCache[key] = w;
    return w;
  }

  @override
  void dispose() {
    widget.positionListenable.removeListener(_syncStreamPos);
    _clearPainterCache();
    _ticker.dispose();
    _paintVersion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.settings.danmakuEnabled || widget.comments.isEmpty) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _lastSize = constraints.biggest;
          return RepaintBoundary(
            child: CustomPaint(
              size: constraints.biggest,
              painter: _DanmakuPainter(
                repaint: _paintVersion,
                engine: _engine,
                painterCache: _painterCache,
                clockGetter: () => _smoothClockSec + widget.timeOffsetSec,
                settings: widget.settings,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CachedDanmakuPainters {
  _CachedDanmakuPainters({
    required this.stroke,
    required this.fill,
  });

  final TextPainter stroke;
  final TextPainter fill;

  void dispose() {
    stroke.dispose();
    fill.dispose();
  }
}

class _DanmakuPainter extends CustomPainter {
  _DanmakuPainter({
    required super.repaint,
    required this.engine,
    required this.painterCache,
    required this.clockGetter,
    required this.settings,
  });

  final DanmakuTimelineEngine engine;
  final Map<ActiveDanmakuItem, _CachedDanmakuPainters> painterCache;
  final double Function() clockGetter;
  final VideoPlayerSettings settings;

  _CachedDanmakuPainters _obtainPainters(
    ActiveDanmakuItem item,
    double fontSize,
    double opacity,
  ) {
    final existing = painterCache[item];
    if (existing != null) return existing;

    final baseColor = Color(item.comment.colorArgb).withValues(alpha: opacity);
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black.withValues(alpha: opacity * 0.85);

    final strokeTp = TextPainter(
      text: TextSpan(
        text: item.comment.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Microsoft YaHei UI',
          foreground: strokePaint,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final fillTp = TextPainter(
      text: TextSpan(
        text: item.comment.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Microsoft YaHei UI',
          color: baseColor,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final created = _CachedDanmakuPainters(stroke: strokeTp, fill: fillTp);
    painterCache[item] = created;
    return created;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final active = engine._activeInternal;
    if (active.isEmpty || size.isEmpty) return;

    final nowSec = clockGetter();
    final fontSize = settings.danmakuFontSize;
    final laneHeight = fontSize * 1.42;
    final opacity = settings.danmakuOpacity.clamp(0.15, 1.0);

    for (final item in active) {
      final x = item.xAt(nowSec, size.width);
      if (x > size.width || x + item.textWidth < 0) continue;

      final double y;
      if (item.comment.mode == DanmakuMode.bottom) {
        y = size.height - 56.0 - (item.lane + 1) * laneHeight;
      } else {
        y = 14.0 + item.lane * laneHeight;
      }
      if (y < 0 || y + laneHeight > size.height) continue;

      final painters = _obtainPainters(item, fontSize, opacity);
      final pos = Offset(x, y);
      painters.stroke.paint(canvas, pos);
      painters.fill.paint(canvas, pos);
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) => true;
}

/// Precomputed danmaku density histogram along the video timeline for rendering
/// a smooth heatmap curve above the seek bar.
class DanmakuHeatmapData {
  const DanmakuHeatmapData({
    required this.counts,
    required this.normalized,
    required this.maxCount,
    required this.totalCount,
    required this.bucketDurationSec,
  });

  final List<int> counts;
  final List<double> normalized;
  final int maxCount;
  final int totalCount;
  final double bucketDurationSec;

  bool get isEmpty => counts.isEmpty || totalCount <= 0;

  int bucketIndexForRatio(double ratio) {
    if (counts.isEmpty) return 0;
    return (ratio.clamp(0.0, 1.0) * (counts.length - 1)).round();
  }

  int countAtRatio(double ratio) {
    if (counts.isEmpty) return 0;
    return counts[bucketIndexForRatio(ratio)];
  }
}

/// Pure-Dart density curve builder for timeline danmaku heatmaps.
abstract final class DanmakuHeatmapBuilder {
  static DanmakuHeatmapData build({
    required List<DanmakuComment> comments,
    required double durationSec,
    double timeOffsetSec = 0.0,
    int bucketCount = 96,
  }) {
    if (comments.isEmpty || durationSec <= 0.0 || bucketCount <= 0) {
      return const DanmakuHeatmapData(
        counts: [],
        normalized: [],
        maxCount: 0,
        totalCount: 0,
        bucketDurationSec: 0.0,
      );
    }

    final counts = List<int>.filled(bucketCount, 0);
    var total = 0;
    for (final c in comments) {
      final t = c.timeSec + timeOffsetSec;
      if (t < 0 || t > durationSec) continue;
      final idx = ((t / durationSec) * bucketCount).floor().clamp(0, bucketCount - 1);
      counts[idx]++;
      total++;
    }

    if (total == 0) {
      return DanmakuHeatmapData(
        counts: counts,
        normalized: List<double>.filled(bucketCount, 0.0),
        maxCount: 0,
        totalCount: 0,
        bucketDurationSec: durationSec / bucketCount,
      );
    }

    var maxCount = 1;
    for (final c in counts) {
      if (c > maxCount) maxCount = c;
    }

    // Apply light 3-tap smoothing so isolated spikes form an organic curve
    // while keeping peak heights faithfully scaled.
    final rawNorm = [for (final c in counts) c / maxCount];
    final smoothed = List<double>.filled(bucketCount, 0.0);
    var maxSmooth = 0.0;
    for (var i = 0; i < bucketCount; i++) {
      final prev = i > 0 ? rawNorm[i - 1] : rawNorm[i];
      final cur = rawNorm[i];
      final next = i + 1 < bucketCount ? rawNorm[i + 1] : rawNorm[i];
      final val = prev * 0.2 + cur * 0.6 + next * 0.2;
      smoothed[i] = val;
      if (val > maxSmooth) maxSmooth = val;
    }
    if (maxSmooth > 0) {
      for (var i = 0; i < bucketCount; i++) {
        smoothed[i] = (smoothed[i] / maxSmooth).clamp(0.0, 1.0);
      }
    }

    return DanmakuHeatmapData(
      counts: List.unmodifiable(counts),
      normalized: List.unmodifiable(smoothed),
      maxCount: maxCount,
      totalCount: total,
      bucketDurationSec: durationSec / bucketCount,
    );
  }
}

/// Interactive smooth-curve danmaku density heatmap rendered directly above the
/// video progress bar, showing hover time + danmaku count and supporting click-to-seek.
class DanmakuHeatmapBar extends StatefulWidget {
  const DanmakuHeatmapBar({
    super.key,
    required this.data,
    required this.progress,
    required this.duration,
    required this.accentColor,
    required this.tooltipBuilder,
    required this.onSeekRatio,
  });

  final DanmakuHeatmapData data;
  final double progress;
  final Duration duration;
  final Color accentColor;
  final String Function(Duration time, int count) tooltipBuilder;
  final ValueChanged<double> onSeekRatio;

  @override
  State<DanmakuHeatmapBar> createState() => _DanmakuHeatmapBarState();
}

class _DanmakuHeatmapBarState extends State<DanmakuHeatmapBar> {
  double? _hoverRatio;

  @override
  Widget build(BuildContext context) {
    if (widget.data.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final hoverRatio = _hoverRatio;
        String? hoverText;
        double tooltipCenterX = 0;
        if (hoverRatio != null && w > 0) {
          final hoveredTime = Duration(
            milliseconds:
                (widget.duration.inMilliseconds * hoverRatio).round(),
          );
          final count = widget.data.countAtRatio(hoverRatio);
          hoverText = widget.tooltipBuilder(hoveredTime, count);
          tooltipCenterX = (w * hoverRatio).clamp(64.0, math.max(64.0, w - 64.0));
        }

        return SizedBox(
          height: 30,
          width: w,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onHover: (e) {
                    if (w <= 0) return;
                    setState(() {
                      _hoverRatio = (e.localPosition.dx / w).clamp(0.0, 1.0);
                    });
                  },
                  onExit: (_) => setState(() => _hoverRatio = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) {
                      if (w <= 0) return;
                      widget.onSeekRatio(
                        (d.localPosition.dx / w).clamp(0.0, 1.0),
                      );
                    },
                    child: CustomPaint(
                      painter: _DanmakuHeatmapPainter(
                        normalized: widget.data.normalized,
                        progress: widget.progress.clamp(0.0, 1.0),
                        hoverRatio: hoverRatio,
                        accentColor: widget.accentColor,
                      ),
                    ),
                  ),
                ),
              ),
              if (hoverText != null)
                Positioned(
                  left: tooltipCenterX - 72,
                  top: -26,
                  width: 144,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xE00C111C),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: widget.accentColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          hoverText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DanmakuHeatmapPainter extends CustomPainter {
  _DanmakuHeatmapPainter({
    required this.normalized,
    required this.progress,
    required this.hoverRatio,
    required this.accentColor,
  });

  final List<double> normalized;
  final double progress;
  final double? hoverRatio;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (normalized.length < 2 || size.width <= 0 || size.height <= 0) return;

    final n = normalized.length;
    final topPad = 3.0;
    final usableH = math.max(1.0, size.height - topPad);

    Offset pt(int i) {
      final x = (i / (n - 1)) * size.width;
      // Give non-zero buckets a minimum 2px baseline so sparse regions remain legible.
      final v = normalized[i];
      final h = v <= 0 ? 0.0 : math.max(2.0, v * usableH);
      return Offset(x, size.height - h);
    }

    final strokePath = Path();
    final first = pt(0);
    strokePath.moveTo(first.dx, first.dy);
    for (var i = 1; i < n; i++) {
      final prev = pt(i - 1);
      final cur = pt(i);
      final midX = (prev.dx + cur.dx) * 0.5;
      strokePath.cubicTo(midX, prev.dy, midX, cur.dy, cur.dx, cur.dy);
    }

    final fillPath = Path.from(strokePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final splitX = size.width * progress;

    // 1. Unplayed portion (subtle frosted white mountain curve).
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(splitX, 0, size.width, size.height));
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x52FFFFFF), Color(0x0DFFFFFF)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      strokePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = const Color(0x70FFFFFF),
    );
    canvas.restore();

    // 2. Played portion (vibrant accent gradient curve).
    if (splitX > 0.5) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, splitX, size.height));
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accentColor.withValues(alpha: 0.62),
              accentColor.withValues(alpha: 0.12),
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
      canvas.drawPath(
        strokePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.45
          ..color = accentColor.withValues(alpha: 0.95),
      );
      canvas.restore();
    }

    // 3. Hover guide line + marker dot.
    if (hoverRatio != null) {
      final hx = size.width * hoverRatio!;
      final idx = (hoverRatio! * (n - 1)).round().clamp(0, n - 1);
      final marker = pt(idx);
      canvas.drawLine(
        Offset(hx, 0),
        Offset(hx, size.height),
        Paint()
          ..color = const Color(0x88FFFFFF)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        marker,
        3.2,
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawCircle(
        marker,
        2.0,
        Paint()..color = accentColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuHeatmapPainter oldDelegate) {
    return oldDelegate.normalized != normalized ||
        (oldDelegate.progress - progress).abs() > 0.001 ||
        oldDelegate.hoverRatio != hoverRatio ||
        oldDelegate.accentColor != accentColor;
  }
}
