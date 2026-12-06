import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/audio_player/audio_playback_controller.dart';
import '../../../application/book_reader/tts_playback_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/media_enums.dart';
import '../pages/online/online_cover_image.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'reader_workbench_shell.dart';

/// Session-persistent layout preferences for [ReaderFloatingAudioWidget] so
/// dragged position and Orb/Card mode stay consistent across reader tabs and
/// when switching between Book and Comic readers.
class ReaderFloatingAudioPrefs {
  const ReaderFloatingAudioPrefs({
    this.collapsedToOrb = false,
    this.normalizedX,
    this.normalizedY,
  });

  final bool collapsedToOrb;

  /// Horizontal anchor fraction in `[0.0, 1.0]` within the draggable range.
  /// `null` places the widget near the bottom-right corner.
  final double? normalizedX;

  /// Vertical anchor fraction in `[0.0, 1.0]` within the draggable range.
  /// `null` places the widget just above the floating bottom progress bar.
  final double? normalizedY;

  ReaderFloatingAudioPrefs copyWith({
    bool? collapsedToOrb,
    double? normalizedX,
    double? normalizedY,
  }) {
    return ReaderFloatingAudioPrefs(
      collapsedToOrb: collapsedToOrb ?? this.collapsedToOrb,
      normalizedX: normalizedX ?? this.normalizedX,
      normalizedY: normalizedY ?? this.normalizedY,
    );
  }
}

class ReaderFloatingAudioPrefsNotifier
    extends Notifier<ReaderFloatingAudioPrefs> {
  @override
  ReaderFloatingAudioPrefs build() => const ReaderFloatingAudioPrefs();

  void toggleCollapsed() {
    state = state.copyWith(collapsedToOrb: !state.collapsedToOrb);
  }

  void setCollapsed(bool collapsed) {
    if (state.collapsedToOrb == collapsed) return;
    state = state.copyWith(collapsedToOrb: collapsed);
  }

  void setNormalizedPosition(double nx, double ny) {
    state = state.copyWith(
      normalizedX: nx.clamp(0.0, 1.0),
      normalizedY: ny.clamp(0.0, 1.0),
    );
  }
}

final readerFloatingAudioPrefsProvider = NotifierProvider<
    ReaderFloatingAudioPrefsNotifier, ReaderFloatingAudioPrefs>(
  ReaderFloatingAudioPrefsNotifier.new,
);

/// Compact, draggable Sky-Glass floating audio companion rendered inside Book
/// and Comic readers whenever background audio playback is active.
///
/// Supports two smoothly switchable layouts:
/// - **Compact Capsule**: rotating circular cover orb + live synced lyrics (or
///   title/artist fallback) + Previous / Play-Pause / Next controls + collapse.
/// - **Floating Orb**: minimal `50×50` rotating vinyl disc + subtle live lyric
///   whisper pill, click to expand.
///
/// Hovering over EITHER layout and scrolling the mouse wheel adjusts playback
/// volume smoothly while strictly consuming the pointer signal so the book or
/// comic viewport underneath never scrolls or turns pages.
class ReaderFloatingAudioWidget extends ConsumerStatefulWidget {
  const ReaderFloatingAudioWidget({
    super.key,
    required this.palette,
    required this.viewportSize,
  });

  final ReaderWorkbenchPalette palette;
  final Size viewportSize;

  static const double expandedWidth = 362.0;
  static const double expandedHeight = 62.0;
  static const double orbDiameter = 50.0;
  static const double _edgePadding = 16.0;
  static const double _defaultBottomClearance = 76.0;

  /// Pure helper computing the next clamped playback volume (`0.0..100.0`) from
  /// a vertical mouse wheel delta (`dy < 0` scrolls up -> louder; `dy > 0`
  /// scrolls down -> quieter).
  static double computeNextWheelVolume(
    double currentVolume,
    double scrollDeltaY, {
    double step = 5.0,
  }) {
    if (scrollDeltaY == 0) return currentVolume.clamp(0.0, 100.0);
    final delta = scrollDeltaY < 0 ? step : -step;
    return (currentVolume + delta).clamp(0.0, 100.0);
  }

  @override
  ConsumerState<ReaderFloatingAudioWidget> createState() =>
      _ReaderFloatingAudioWidgetState();
}

class _ReaderFloatingAudioWidgetState
    extends ConsumerState<ReaderFloatingAudioWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;
  bool _hovered = false;
  bool _showVolumeBadge = false;
  Timer? _volumeBadgeTimer;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
  }

  @override
  void dispose() {
    _volumeBadgeTimer?.cancel();
    _spinController.dispose();
    super.dispose();
  }

  void _syncSpinAnimation(bool isPlaying) {
    if (_isWidgetTest) return;
    if (isPlaying) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else if (_spinController.isAnimating) {
      _spinController.stop();
    }
  }

  void _handleWheelVolume(double scrollDeltaY) {
    final audioState = ref.read(audioPlaybackProvider);
    final speechState = ref.read(ttsPlaybackProvider);
    final useSpeech = speechState.entry != null &&
        (speechState.focus || !audioState.hasActiveTrack);
    if (useSpeech) {
      final nextVol = ReaderFloatingAudioWidget.computeNextWheelVolume(
        speechState.volume,
        scrollDeltaY,
      );
      unawaited(ref.read(ttsPlaybackProvider.notifier).setVolume(nextVol));
    } else {
      if (!audioState.hasActiveTrack) return;
      final baseVol = audioState.isMuted ? 0.0 : audioState.volume;
      final nextVol = ReaderFloatingAudioWidget.computeNextWheelVolume(
        baseVol,
        scrollDeltaY,
      );
      unawaited(ref.read(audioPlaybackProvider.notifier).setVolume(nextVol));
    }
    _volumeBadgeTimer?.cancel();
    if (mounted) {
      setState(() => _showVolumeBadge = true);
    }
    _volumeBadgeTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _showVolumeBadge = false);
    });
  }

  Widget _buildCoverDisc({
    required bool isPlaying,
    required String? coverCacheKey,
    required String? coverUrl,
    required Map<String, String> httpHeaders,
    required MediaType mediaType,
    required IconData fallbackIcon,
    required ReaderWorkbenchPalette palette,
    required double size,
  }) {
    final coverBytes = coverCacheKey != null
        ? ref.watch(coverBytesProvider(coverCacheKey)).asData?.value
        : null;
    final hasOnlineCover = coverUrl != null && coverUrl.trim().isNotEmpty;

    final innerArt = coverBytes != null && coverBytes.isNotEmpty
        ? Image.memory(
            coverBytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          )
        : hasOnlineCover
            ? OnlineCoverImage(
                url: coverUrl,
                headers: httpHeaders,
                mediaType: mediaType,
                iconSize: size * 0.44,
              )
            : Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      palette.accent.withValues(alpha: 0.85),
                      palette.accent.withValues(alpha: 0.45),
                    ],
                  ),
                ),
                child: Icon(
                  fallbackIcon,
                  size: size * 0.46,
                  color: Colors.white,
                ),
              );

    return RotationTransition(
      turns: _spinController,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isPlaying
                ? palette.accent.withValues(alpha: 0.85)
                : palette.border,
            width: isPlaying ? 1.8 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: (isPlaying ? palette.accent : Colors.black)
                  .withValues(alpha: palette.isDark ? 0.34 : 0.18),
              blurRadius: 10,
            ),
          ],
        ),
        child: ClipOval(child: innerArt),
      ),
    );
  }

  Widget _buildVolumePill(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    int pct,
  ) {
    return Container(
      key: const Key('reader_audio_volume_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: palette.isDark ? 0.24 : 0.14),
        borderRadius: AppRadii.fullAll,
        border: Border.all(
          color: palette.accent.withValues(alpha: 0.42),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            pct == 0 ? AppIcons.volumeMute : AppIcons.volume,
            size: 11,
            color: palette.accent,
          ),
          const SizedBox(width: 3),
          Text(
            l10n.readerAudioVolumeBadge(pct),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: palette.accent,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioState = ref.watch(audioPlaybackProvider);
    final speechState = ref.watch(ttsPlaybackProvider);
    final useSpeech = speechState.entry != null &&
        (speechState.focus || !audioState.hasActiveTrack);
    if (!useSpeech && !audioState.hasActiveTrack) {
      _syncSpinAnimation(false);
      return const SizedBox.shrink();
    }

    final isPlaying = useSpeech ? speechState.playing : audioState.isPlaying;
    _syncSpinAnimation(isPlaying);

    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(readerFloatingAudioPrefsProvider);
    final prefsCtrl = ref.read(readerFloatingAudioPrefsProvider.notifier);
    final audioCtrl = ref.read(audioPlaybackProvider.notifier);
    final speechCtrl = ref.read(ttsPlaybackProvider.notifier);
    final palette = widget.palette;

    final String primaryLine;
    final String secondaryLine;
    final String whisperText;
    final bool hasWhisperDetail;
    final int volumePct;
    final String? coverCacheKey;
    final String? coverUrl;
    final Map<String, String> httpHeaders;
    final MediaType discMediaType;
    final IconData fallbackIcon;
    final VoidCallback? onPrev;
    final VoidCallback onTogglePlayPause;
    final VoidCallback? onNext;
    final VoidCallback onClose;
    final String prevTooltip;
    final String playPauseTooltip;
    final String nextTooltip;
    final String closeTooltip;

    if (useSpeech) {
      final entry = speechState.entry!;
      final spoken = speechState.chunk?.original.trim() ?? '';
      primaryLine = spoken.isNotEmpty ? spoken : entry.item.title;
      final chapterMeta = speechState.chapterTitle.trim().isNotEmpty
          ? '${entry.item.title} · ${speechState.chapterTitle.trim()}'
          : entry.item.title;
      secondaryLine =
          speechState.error != null ? l10n.ttsFailure : chapterMeta;
      whisperText = spoken.isNotEmpty ? spoken : entry.item.title;
      hasWhisperDetail = spoken.isNotEmpty;
      volumePct = speechState.volume.round().clamp(0, 100);
      coverCacheKey = entry.item.coverCacheKey;
      coverUrl = speechState.online?.coverUrl;
      httpHeaders = const {};
      discMediaType = MediaType.book;
      fallbackIcon = AppIcons.book;
      onPrev = () => unawaited(speechCtrl.skip(-1));
      onTogglePlayPause = () => unawaited(speechCtrl.toggle());
      onNext = () => unawaited(speechCtrl.skip(1));
      onClose = () => unawaited(speechCtrl.stop());
      prevTooltip = l10n.ttsPrevious;
      playPauseTooltip = l10n.ttsToggle;
      nextTooltip = l10n.ttsNext;
      closeTooltip = l10n.ttsStop;
    } else {
      final track = audioState.currentTrack!;
      final lyricLine = audioState.currentLyricLine;
      final lyricText = lyricLine?.text.trim() ?? '';
      final lyricTrans = lyricLine?.translation?.trim() ?? '';
      final hasLyric = lyricText.isNotEmpty;
      final trackArtist = (track.artist ?? '').trim();
      primaryLine = hasLyric ? lyricText : track.title;
      secondaryLine = hasLyric
          ? (lyricTrans.isNotEmpty
              ? lyricTrans
              : (trackArtist.isNotEmpty
                  ? '${track.title} · $trackArtist'
                  : track.title))
          : (trackArtist.isNotEmpty ? trackArtist : l10n.readerAudioNoLyrics);
      whisperText = hasLyric ? lyricText : track.title;
      hasWhisperDetail = hasLyric;
      volumePct =
          audioState.isMuted ? 0 : audioState.volume.round().clamp(0, 100);
      coverCacheKey = track.coverCacheKey;
      coverUrl = track.coverUrl;
      httpHeaders = track.httpHeaders;
      discMediaType = MediaType.audio;
      fallbackIcon = AppIcons.audioFilled;
      onPrev = audioState.hasPrevious
          ? () => unawaited(audioCtrl.previousTrack())
          : null;
      onTogglePlayPause = () => unawaited(audioCtrl.togglePlayPause());
      onNext =
          audioState.hasNext ? () => unawaited(audioCtrl.nextTrack()) : null;
      onClose = () => unawaited(audioCtrl.stopAndClear());
      prevTooltip = l10n.audioPreviousTrack;
      playPauseTooltip = audioState.isPlaying ? l10n.audioPause : l10n.audioPlay;
      nextTooltip = l10n.audioNextTrack;
      closeTooltip = l10n.audioStopAndClose;
    }

    final collapsed = prefs.collapsedToOrb;
    final showOrbWhisper =
        collapsed && (_showVolumeBadge || hasWhisperDetail || _hovered);
    final widgetW = collapsed
        ? (showOrbWhisper ? 236.0 : ReaderFloatingAudioWidget.orbDiameter)
        : ReaderFloatingAudioWidget.expandedWidth;
    final widgetH = collapsed
        ? ReaderFloatingAudioWidget.orbDiameter
        : ReaderFloatingAudioWidget.expandedHeight;

    final pad = ReaderFloatingAudioWidget._edgePadding;
    final maxLeft = math.max(pad, widget.viewportSize.width - widgetW - pad);
    final maxTop = math.max(pad, widget.viewportSize.height - widgetH - pad);
    final dragSpanX = math.max(1.0, maxLeft - pad);
    final dragSpanY = math.max(1.0, maxTop - pad);

    final defaultLeft = maxLeft;
    final defaultTop = (widget.viewportSize.height -
            widgetH -
            ReaderFloatingAudioWidget._defaultBottomClearance)
        .clamp(pad, maxTop);

    final left = prefs.normalizedX != null
        ? (pad + prefs.normalizedX! * dragSpanX).clamp(pad, maxLeft)
        : defaultLeft;
    final top = prefs.normalizedY != null
        ? (pad + prefs.normalizedY! * dragSpanY).clamp(pad, maxTop)
        : defaultTop;

    final glassBg = palette.sidebarBg.withValues(
      alpha: palette.isDark ? 0.88 : 0.92,
    );
    final glassBorder = _hovered
        ? palette.accent.withValues(alpha: 0.45)
        : palette.border.withValues(alpha: 0.9);

    final Widget surface = collapsed
        ? _buildCollapsedOrb(
            l10n: l10n,
            palette: palette,
            isPlaying: isPlaying,
            volumePct: volumePct,
            discWidget: _buildCoverDisc(
              isPlaying: isPlaying,
              coverCacheKey: coverCacheKey,
              coverUrl: coverUrl,
              httpHeaders: httpHeaders,
              mediaType: discMediaType,
              fallbackIcon: fallbackIcon,
              palette: palette,
              size: ReaderFloatingAudioWidget.orbDiameter - 4,
            ),
            prefsCtrl: prefsCtrl,
            whisperText: whisperText,
            glassBg: glassBg,
            glassBorder: glassBorder,
            showWhisper: showOrbWhisper,
          )
        : _buildExpandedCapsule(
            l10n: l10n,
            palette: palette,
            isPlaying: isPlaying,
            volumePct: volumePct,
            discWidget: _buildCoverDisc(
              isPlaying: isPlaying,
              coverCacheKey: coverCacheKey,
              coverUrl: coverUrl,
              httpHeaders: httpHeaders,
              mediaType: discMediaType,
              fallbackIcon: fallbackIcon,
              palette: palette,
              size: 40,
            ),
            prefsCtrl: prefsCtrl,
            primaryLine: primaryLine,
            secondaryLine: secondaryLine,
            onPrev: onPrev,
            onTogglePlayPause: onTogglePlayPause,
            onNext: onNext,
            onClose: onClose,
            prevTooltip: prevTooltip,
            playPauseTooltip: playPauseTooltip,
            nextTooltip: nextTooltip,
            closeTooltip: closeTooltip,
            glassBg: glassBg,
            glassBorder: glassBorder,
          );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: left,
          top: top,
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Listener(
              key: const Key('reader_floating_audio_wheel_zone'),
              behavior: HitTestBehavior.opaque,
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  GestureBinding.instance.pointerSignalResolver.register(
                    event,
                    (_) => _handleWheelVolume(event.scrollDelta.dy),
                  );
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  final nextLeft =
                      (left + details.delta.dx).clamp(pad, maxLeft);
                  final nextTop = (top + details.delta.dy).clamp(pad, maxTop);
                  prefsCtrl.setNormalizedPosition(
                    (nextLeft - pad) / dragSpanX,
                    (nextTop - pad) / dragSpanY,
                  );
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(collapsed ? 28 : 16),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: surface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCollapsedOrb({
    required AppLocalizations l10n,
    required ReaderWorkbenchPalette palette,
    required bool isPlaying,
    required int volumePct,
    required Widget discWidget,
    required ReaderFloatingAudioPrefsNotifier prefsCtrl,
    required String whisperText,
    required Color glassBg,
    required Color glassBorder,
    required bool showWhisper,
  }) {
    final orbButton = Tooltip(
      message: l10n.readerAudioExpandTooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const Key('reader_audio_orb_btn'),
          onTap: () => prefsCtrl.setCollapsed(false),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              discWidget,
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.sidebarBg, width: 1.5),
                  ),
                  child: Icon(
                    isPlaying ? AppIcons.pause : AppIcons.play,
                    size: 10,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!showWhisper) {
      return SizedBox(
        key: const Key('reader_floating_audio_root'),
        width: ReaderFloatingAudioWidget.orbDiameter,
        height: ReaderFloatingAudioWidget.orbDiameter,
        child: Center(child: orbButton),
      );
    }

    return Container(
      key: const Key('reader_floating_audio_root'),
      height: ReaderFloatingAudioWidget.orbDiameter,
      width: 236,
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: glassBg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: glassBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.38 : 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _showVolumeBadge
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: _buildVolumePill(l10n, palette, volumePct),
                  )
                : Text(
                    whisperText,
                    key: const Key('reader_audio_orb_lyric_pill'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: palette.foreground,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          orbButton,
        ],
      ),
    );
  }

  Widget _buildExpandedCapsule({
    required AppLocalizations l10n,
    required ReaderWorkbenchPalette palette,
    required bool isPlaying,
    required int volumePct,
    required Widget discWidget,
    required ReaderFloatingAudioPrefsNotifier prefsCtrl,
    required String primaryLine,
    required String secondaryLine,
    required VoidCallback? onPrev,
    required VoidCallback onTogglePlayPause,
    required VoidCallback? onNext,
    required VoidCallback onClose,
    required String prevTooltip,
    required String playPauseTooltip,
    required String nextTooltip,
    required String closeTooltip,
    required Color glassBg,
    required Color glassBorder,
  }) {
    return Container(
      key: const Key('reader_floating_audio_root'),
      width: ReaderFloatingAudioWidget.expandedWidth,
      height: ReaderFloatingAudioWidget.expandedHeight,
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: glassBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: glassBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.42 : 0.14),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Tooltip(
            message: l10n.readerAudioCollapseOrbTooltip,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => prefsCtrl.setCollapsed(true),
                child: discWidget,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  primaryLine,
                  key: const Key('reader_audio_lyric_text'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.foreground,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                if (_showVolumeBadge)
                  _buildVolumePill(l10n, palette, volumePct)
                else
                  Text(
                    secondaryLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: palette.muted,
                      height: 1.2,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _MiniAudioIconBtn(
            key: const Key('reader_audio_prev_btn'),
            icon: AppIcons.skipPrev,
            tooltip: prevTooltip,
            palette: palette,
            onPressed: onPrev,
          ),
          const SizedBox(width: 2),
          _MiniAudioPlayBtn(
            key: const Key('reader_audio_play_pause_btn'),
            isPlaying: isPlaying,
            tooltip: playPauseTooltip,
            palette: palette,
            onPressed: onTogglePlayPause,
          ),
          const SizedBox(width: 2),
          _MiniAudioIconBtn(
            key: const Key('reader_audio_next_btn'),
            icon: AppIcons.skipNext,
            tooltip: nextTooltip,
            palette: palette,
            onPressed: onNext,
          ),
          const SizedBox(width: 2),
          _MiniAudioIconBtn(
            key: const Key('reader_audio_toggle_compact_btn'),
            icon: AppIcons.chevronDown,
            tooltip: l10n.readerAudioCollapseOrbTooltip,
            palette: palette,
            iconSize: 12.5,
            onPressed: () => prefsCtrl.setCollapsed(true),
          ),
          const SizedBox(width: 2),
          _MiniAudioIconBtn(
            key: const Key('reader_audio_close_btn'),
            icon: AppIcons.close,
            tooltip: closeTooltip,
            palette: palette,
            iconSize: 12.5,
            dangerHover: true,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _MiniAudioIconBtn extends StatefulWidget {
  const _MiniAudioIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.onPressed,
    this.iconSize = 14,
    this.dangerHover = false,
  });

  final IconData icon;
  final String tooltip;
  final ReaderWorkbenchPalette palette;
  final VoidCallback? onPressed;
  final double iconSize;
  final bool dangerHover;

  @override
  State<_MiniAudioIconBtn> createState() => _MiniAudioIconBtnState();
}

class _MiniAudioIconBtnState extends State<_MiniAudioIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final p = widget.palette;
    final isDanger = enabled && _hovered && widget.dangerHover;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: isDanger
                  ? const Color(0xFFE11D48).withValues(alpha: 0.16)
                  : (enabled && _hovered ? p.hoverBg : Colors.transparent),
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: isDanger
                  ? const Color(0xFFE11D48)
                  : (enabled
                      ? p.foreground
                      : p.muted.withValues(alpha: 0.42)),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniAudioPlayBtn extends StatefulWidget {
  const _MiniAudioPlayBtn({
    super.key,
    required this.isPlaying,
    required this.tooltip,
    required this.palette,
    required this.onPressed,
  });

  final bool isPlaying;
  final String tooltip;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onPressed;

  @override
  State<_MiniAudioPlayBtn> createState() => _MiniAudioPlayBtnState();
}

class _MiniAudioPlayBtnState extends State<_MiniAudioPlayBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered
                  ? p.accent.withValues(alpha: 0.90)
                  : p.accent,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: p.accent.withValues(alpha: 0.30),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Icon(
              widget.isPlaying ? AppIcons.pause : AppIcons.play,
              size: 14,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
