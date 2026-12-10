import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/book_reader/tts_playback_controller.dart';
import '../book_reader/book_speech_controls.dart';
import '../book_reader/pdf_reader_page.dart';
import '../book_reader/reflow_reader_page.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/audio_player_entities.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import '../online/online_cover_image.dart';
import 'audio_now_playing_page.dart';

String formatAudioDuration(Duration d) {
  final totalSec = math.max(0, d.inSeconds);
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatAudioSpeed(double speed) {
  if ((speed - speed.roundToDouble()).abs() < 0.005) {
    return '${speed.toStringAsFixed(1)}x';
  }
  final two = speed.toStringAsFixed(2);
  return '${two.endsWith('0') ? two.substring(0, two.length - 1) : two}x';
}

/// Persistent Sky-Glass bottom mini-player bar docked across all MainShell
/// tabs whenever background audio / audiobook playback is active.
class AudioMiniPlayerBar extends ConsumerStatefulWidget {
  const AudioMiniPlayerBar({super.key});

  @override
  ConsumerState<AudioMiniPlayerBar> createState() => _AudioMiniPlayerBarState();
}

class _AudioMiniPlayerBarState extends ConsumerState<AudioMiniPlayerBar> {
  bool _scrubbing = false;
  bool _progressHovered = false;
  bool _returningToSpeech = false;
  double _scrubFraction = 0.0;
  double? _hoverFraction;

  Future<void> _returnToSpeechBook(TtsPlaybackState speech) async {
    final entry = speech.entry;
    if (entry == null || _returningToSpeech) return;
    _returningToSpeech = true;
    try {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          settings: RouteSettings(name: 'tts_reader:${entry.item.uuid}'),
          builder: (_) => speech.online == null
              ? (entry.item.subType == MediaSubType.pdf
                  ? PdfReaderPage(entry: entry)
                  : ReflowReaderPage(
                      entry: entry,
                      initialTxtEncoding: speech.encoding,
                    ))
              : ReflowReaderPage.online(
                  detail: speech.online!,
                  initialChapterIndex: speech.chunk?.anchor.chapter ?? 0,
                ),
        ),
      );
    } finally {
      _returningToSpeech = false;
    }
  }

  void _openNowPlaying({int initialTab = 0}) {
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => AudioNowPlayingPage(initialRightTab: initialTab),
      ),
    );
  }

  Widget _buildControlDivider(AppPalette pal, double hMargin) {
    return Container(
      width: 1,
      height: 16,
      margin: EdgeInsets.symmetric(horizontal: hMargin),
      color: pal.borderSubtle,
    );
  }

  Widget _buildHoverProgressScrubber({
    required AppPalette pal,
    required AudioPlaybackState state,
    required AudioPlaybackController ctrl,
    required double ratio,
    required int durMs,
  }) {
    final active = _progressHovered || _scrubbing;
    final clampedRatio = ratio.clamp(0.0, 1.0);
    final bufferedRatio = state.bufferedRatio.clamp(0.0, 1.0);
    const thumbDiameter = 13.0;
    const thumbRadius = thumbDiameter / 2;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.max(1.0, constraints.maxWidth);
        void seekAtDx(double dx) {
          final f = (dx / w).clamp(0.0, 1.0);
          setState(() => _scrubFraction = f);
        }

        final previewFraction = _scrubbing
            ? _scrubFraction
            : (_hoverFraction ?? clampedRatio);
        final previewTime = Duration(
          milliseconds: (durMs * previewFraction.clamp(0.0, 1.0)).round(),
        );
        final thumbLeft = (w * clampedRatio - thumbRadius)
            .clamp(2.0, math.max(2.0, w - thumbDiameter - 2.0))
            .toDouble();
        final tooltipLeft = (w * previewFraction.clamp(0.0, 1.0) - 24.0)
            .clamp(6.0, math.max(6.0, w - 54.0))
            .toDouble();

        return MouseRegion(
          key: const Key('mini_player_progress_scrubber'),
          cursor: SystemMouseCursors.click,
          onEnter: (e) => setState(() {
            _progressHovered = true;
            _hoverFraction = (e.localPosition.dx / w).clamp(0.0, 1.0);
          }),
          onHover: (e) {
            final f = (e.localPosition.dx / w).clamp(0.0, 1.0);
            if (_hoverFraction == null || (f - _hoverFraction!).abs() > 0.002) {
              setState(() => _hoverFraction = f);
            }
          },
          onExit: (_) => setState(() {
            _progressHovered = false;
            _hoverFraction = null;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final f = (d.localPosition.dx / w).clamp(0.0, 1.0);
              ctrl.seek(Duration(milliseconds: (durMs * f).round()));
            },
            onHorizontalDragStart: (d) {
              setState(() {
                _scrubbing = true;
                _scrubFraction = (d.localPosition.dx / w).clamp(0.0, 1.0);
              });
            },
            onHorizontalDragUpdate: (d) => seekAtDx(d.localPosition.dx),
            onHorizontalDragEnd: (_) {
              final target = Duration(
                milliseconds: (durMs * _scrubFraction).round(),
              );
              setState(() => _scrubbing = false);
              ctrl.seek(target);
            },
            onHorizontalDragCancel: () => setState(() => _scrubbing = false),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Background track anchored at bar top edge, expanding upward on hover
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: AnimatedContainer(
                    key: const Key('mini_player_progress_track'),
                    duration: AppDurations.fast,
                    curve: AppDurations.curve,
                    height: active ? 6.5 : 3.0,
                    decoration: BoxDecoration(
                      color: active
                          ? (pal.isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : Colors.black.withValues(alpha: 0.10))
                          : pal.borderSubtle,
                    ),
                  ),
                ),
                // Buffered cache progress track (sits behind played fill)
                if (bufferedRatio > clampedRatio)
                  Positioned(
                    left: 0,
                    bottom: 10,
                    child: AnimatedContainer(
                      key: const Key('mini_player_buffer_track'),
                      duration: AppDurations.fast,
                      curve: AppDurations.curve,
                      height: active ? 6.5 : 3.0,
                      width: w * bufferedRatio,
                      decoration: BoxDecoration(
                        color: pal.accent.withValues(
                          alpha: pal.isDark ? 0.34 : 0.26,
                        ),
                        borderRadius: active
                            ? const BorderRadius.horizontal(
                                right: Radius.circular(4),
                              )
                            : null,
                      ),
                    ),
                  ),
                // Filled progress track
                Positioned(
                  left: 0,
                  bottom: 10,
                  child: AnimatedContainer(
                    duration: _scrubbing ? Duration.zero : AppDurations.fast,
                    curve: AppDurations.curve,
                    height: active ? 6.5 : 3.0,
                    width: w * clampedRatio,
                    decoration: BoxDecoration(
                      color: pal.accent,
                      borderRadius: active
                          ? const BorderRadius.horizontal(
                              right: Radius.circular(4),
                            )
                          : null,
                      boxShadow: active
                          ? [
                              BoxShadow(
                                color: pal.accent.withValues(alpha: 0.38),
                                blurRadius: 8,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
                // Interactive circular scrub thumb appearing on hover / drag
                Positioned(
                  left: thumbLeft,
                  bottom: 6.75,
                  child: AnimatedOpacity(
                    opacity: active ? 1.0 : 0.0,
                    duration: AppDurations.fast,
                    child: AnimatedScale(
                      key: const Key('mini_player_progress_thumb'),
                      scale: active ? (_scrubbing ? 1.16 : 1.0) : 0.0,
                      duration: AppDurations.fast,
                      curve: Curves.easeOutBack,
                      child: Container(
                        width: thumbDiameter,
                        height: thumbDiameter,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: pal.accent,
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.24),
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Floating time preview pill above cursor while hovering / scrubbing
                if (active && state.duration > Duration.zero)
                  Positioned(
                    left: tooltipLeft,
                    top: -26,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: pal.isDark
                              ? const Color(0xEE181D29)
                              : const Color(0xEE161B26),
                          borderRadius: AppRadii.xsAll,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          formatAudioDuration(previewTime),
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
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
    final state = ref.watch(audioPlaybackProvider);
    final speech = ref.watch(ttsPlaybackProvider);
    if (speech.entry != null && (speech.focus || state.currentTrack == null)) {
      return BookSpeechControls(
        onReturn: () => _returnToSpeechBook(speech),
      );
    }
    final track = state.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final ctrl = ref.read(audioPlaybackProvider.notifier);
    final pal = context.palette;
    final audioSettings =
        ref.watch(appSettingsProvider).asData?.value.audioPlayerSettings ??
            const AudioPlayerSettings();
    final coverBytes = track.coverCacheKey != null
        ? ref.watch(coverBytesProvider(track.coverCacheKey!)).asData?.value
        : null;

    final durMs = math.max(1, state.duration.inMilliseconds);
    final ratio = _scrubbing ? _scrubFraction : state.progressRatio;
    final displayPos = _scrubbing
        ? Duration(milliseconds: (durMs * _scrubFraction).round())
        : state.position;

    final liveLyric = audioSettings.showMiniPlayerLyrics
        ? state.currentLyricLine?.text
        : null;
    final subtitleText = (liveLyric != null && liveLyric.trim().isNotEmpty)
        ? '♪ $liveLyric'
        : [
            if (track.artist != null && track.artist!.trim().isNotEmpty)
              track.artist!.trim(),
            if (track.albumTitle != null && track.albumTitle!.trim().isNotEmpty)
              track.albumTitle!.trim(),
          ].join(' · ');

    final loopIcon = switch (state.loopMode) {
      AudioLoopMode.all => AppIcons.repeatAll,
      AudioLoopMode.one => AppIcons.repeatOne,
      AudioLoopMode.off => AppIcons.repeatOff,
    };
    final loopTip = switch (state.loopMode) {
      AudioLoopMode.all => l10n.audioLoopAll,
      AudioLoopMode.one => l10n.audioLoopOne,
      AudioLoopMode.off => l10n.audioLoopOff,
    };

    final hasSleep =
        state.stopAfterCurrentTrack || state.sleepTimerRemaining != null;
    final sleepLabel = state.stopAfterCurrentTrack
        ? l10n.audioSleepAfterTrackShort
        : (state.sleepTimerRemaining != null
            ? formatAudioDuration(state.sleepTimerRemaining!)
            : null);

    return SizedBox(
      height: 78,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Main 71px frosted mini-player surface positioned below the 7px hover rise zone
          Positioned(
            left: 0,
            right: 0,
            top: 7,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                color: pal.surface1.withValues(alpha: pal.isDark ? 0.94 : 0.97),
                border: Border(
                  top: BorderSide(color: pal.borderSubtle, width: 1),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: pal.isDark ? 0.32 : 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isSpacious = constraints.maxWidth >= 1060;
                  final iconGap = isSpacious ? 6.0 : 4.0;
                  final divMargin = isSpacious ? 10.0 : 6.0;
                  final sliderW = isSpacious ? 94.0 : 76.0;

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Row(
                      children: [
                        // ---- Left: Cover + Track / Live Lyric Info ----
                        Expanded(
                          flex: 3,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _openNowPlaying(initialTab: 0),
                              child: Row(
                                children: [
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      borderRadius: AppRadii.smAll,
                                      color: pal.surface2,
                                      border:
                                          Border.all(color: pal.borderSubtle),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: coverBytes != null &&
                                            coverBytes.isNotEmpty
                                        ? Image.memory(
                                            coverBytes,
                                            fit: BoxFit.cover,
                                            gaplessPlayback: true,
                                          )
                                        : (track.coverUrl != null &&
                                                track.coverUrl!
                                                    .trim()
                                                    .isNotEmpty)
                                            ? OnlineCoverImage(
                                                url: track.coverUrl,
                                                headers: track.httpHeaders,
                                                mediaType: MediaType.audio,
                                                iconSize: 20,
                                              )
                                            : Center(
                                                child: Icon(
                                                  AppIcons.audioFilled,
                                                  size: 20,
                                                  color: pal.accent,
                                                ),
                                              ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: pal.textPrimary,
                                                ),
                                              ),
                                            ),
                                            if (track.isOnline ||
                                                (state.audioQualityBadge !=
                                                        null &&
                                                    state.audioQualityBadge!
                                                        .isNotEmpty)) ...[
                                              const SizedBox(width: 6),
                                              AudioQualityBadgeButton(
                                                badgeKey: const Key(
                                                  'mini_player_quality_badge',
                                                ),
                                                state: state,
                                                isOnlineTrack: track.isOnline,
                                                compact: true,
                                                darkSurface: false,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          state.errorMessage != null
                                              ? state.errorMessage!
                                              : (subtitleText.isNotEmpty
                                                  ? subtitleText
                                                  : (track.isOnline
                                                      ? l10n.audioSourceOnline
                                                      : l10n.audioSourceLocal)),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: state.errorMessage != null
                                                ? pal.danger
                                                : (liveLyric != null
                                                    ? pal.accent
                                                    : pal.textSecondary),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // ---- Center: Transport Controls + Time ----
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MiniIconBtn(
                              icon: AppIcons.rewind,
                              tooltip: l10n.audioRewind15s,
                              size: 32,
                              iconSize: 15,
                              onPressed: () =>
                                  ctrl.seekBy(const Duration(seconds: -15)),
                            ),
                            const SizedBox(width: 2),
                            _MiniIconBtn(
                              icon: AppIcons.skipPrev,
                              tooltip: l10n.audioPreviousTrack,
                              size: 34,
                              iconSize: 17,
                              onPressed: ctrl.previousTrack,
                            ),
                            const SizedBox(width: 6),
                            Tooltip(
                              message: state.isPlaying
                                  ? l10n.audioPause
                                  : l10n.audioPlay,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: ctrl.togglePlayPause,
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: pal.accent,
                                      borderRadius: AppRadii.fullAll,
                                      boxShadow: [
                                        BoxShadow(
                                          color: pal.accent
                                              .withValues(alpha: 0.34),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      state.isPlaying
                                          ? AppIcons.pause
                                          : AppIcons.play,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _MiniIconBtn(
                              icon: AppIcons.skipNext,
                              tooltip: l10n.audioNextTrack,
                              size: 34,
                              iconSize: 17,
                              onPressed: ctrl.nextTrack,
                            ),
                            const SizedBox(width: 2),
                            _MiniIconBtn(
                              icon: AppIcons.fastForward,
                              tooltip: l10n.audioForward30s,
                              size: 32,
                              iconSize: 15,
                              onPressed: () =>
                                  ctrl.seekBy(const Duration(seconds: 30)),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '${formatAudioDuration(displayPos)} / ${formatAudioDuration(state.duration)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: pal.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // ---- Right: Spacious Grouped Controls ----
                        Expanded(
                          flex: 5,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Group 1: Speed & Sleep Timer
                                  Tooltip(
                                    message: l10n.audioSpeedTooltip,
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        onTap: () {
                                          final presets =
                                              audioSettings.customSpeedPresets;
                                          final curIdx = presets.indexWhere(
                                            (p) =>
                                                (p - state.playbackRate).abs() <
                                                0.02,
                                          );
                                          final next = presets[
                                              (curIdx + 1) % presets.length];
                                          ctrl.setPlaybackRate(next);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: (state.playbackRate - 1.0)
                                                        .abs() >
                                                    0.01
                                                ? pal.accentSoft
                                                : pal.surface2,
                                            borderRadius: AppRadii.fullAll,
                                            border: Border.all(
                                              color: (state.playbackRate - 1.0)
                                                          .abs() >
                                                      0.01
                                                  ? pal.accent
                                                      .withValues(alpha: 0.28)
                                                  : pal.borderSubtle,
                                            ),
                                          ),
                                          child: Text(
                                            formatAudioSpeed(
                                              state.playbackRate,
                                            ),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: (state.playbackRate - 1.0)
                                                          .abs() >
                                                      0.01
                                                  ? pal.accentText
                                                  : pal.textPrimary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (hasSleep && sleepLabel != null) ...[
                                    SizedBox(width: iconGap),
                                    Tooltip(
                                      message: l10n.audioSleepActiveTooltip,
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: GestureDetector(
                                          onTap: () =>
                                              _openNowPlaying(initialTab: 0),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: pal.accentSoft,
                                              borderRadius: AppRadii.fullAll,
                                              border: Border.all(
                                                color: pal.accent
                                                    .withValues(alpha: 0.24),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  AppIcons.sleepTimer,
                                                  size: 12,
                                                  color: pal.accentText,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  sleepLabel,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: pal.accentText,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  SizedBox(width: isSpacious ? 10 : 6),

                                  // Group 2: Playback Mode (Shuffle & Repeat)
                                  _MiniIconBtn(
                                    icon: AppIcons.shuffle,
                                    tooltip: state.shuffleEnabled
                                        ? l10n.audioShuffleOn
                                        : l10n.audioShuffleOff,
                                    active: state.shuffleEnabled,
                                    onPressed: ctrl.toggleShuffle,
                                  ),
                                  SizedBox(width: iconGap),
                                  _MiniIconBtn(
                                    icon: loopIcon,
                                    tooltip: loopTip,
                                    active: state.loopMode != AudioLoopMode.off,
                                    onPressed: ctrl.cycleLoopMode,
                                  ),

                                  _buildControlDivider(pal, divMargin),

                                  // Group 3: Volume
                                  _MiniIconBtn(
                                    icon: state.isMuted || state.volume <= 0.01
                                        ? AppIcons.volumeMute
                                        : AppIcons.volume,
                                    tooltip: state.isMuted ||
                                            state.volume <= 0.01
                                        ? l10n.audioUnmute
                                        : l10n.audioMute,
                                    onPressed: ctrl.toggleMute,
                                  ),
                                  const SizedBox(width: 2),
                                  SizedBox(
                                    width: sliderW,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Slider(
                                        value:
                                            state.isMuted ? 0.0 : state.volume,
                                        min: 0,
                                        max: 100,
                                        onChanged: ctrl.setVolume,
                                      ),
                                    ),
                                  ),

                                  _buildControlDivider(pal, divMargin),

                                  // Group 4: Lyrics, Queue & Close
                                  _MiniIconBtn(
                                    icon: AppIcons.lyrics,
                                    tooltip: l10n.audioLyricsAndNowPlaying,
                                    active: state.currentLyrics != null,
                                    onPressed: () =>
                                        _openNowPlaying(initialTab: 0),
                                  ),
                                  SizedBox(width: iconGap),
                                  _MiniIconBtn(
                                    icon: AppIcons.queue,
                                    tooltip:
                                        l10n.audioQueueCount(state.queue.length),
                                    onPressed: () =>
                                        _openNowPlaying(initialTab: 1),
                                  ),
                                  SizedBox(width: isSpacious ? 8 : 5),
                                  _MiniIconBtn(
                                    icon: AppIcons.close,
                                    tooltip: l10n.audioStopAndClose,
                                    onPressed: ctrl.stopAndClear,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),

          // Interactive hover-expanding top progress scrubber with circular thumb
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 20,
            child: _buildHoverProgressScrubber(
              pal: pal,
              state: state,
              ctrl: ctrl,
              ratio: ratio,
              durMs: durMs,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniIconBtn extends StatefulWidget {
  const _MiniIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.size = 32,
    this.iconSize = 15.5,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final double size;
  final double iconSize;

  @override
  State<_MiniIconBtn> createState() => _MiniIconBtnState();
}

class _MiniIconBtnState extends State<_MiniIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final bg = widget.active
        ? (_hovered
            ? pal.accent.withValues(alpha: pal.isDark ? 0.24 : 0.17)
            : pal.accentSoft)
        : (_hovered ? pal.surface2 : Colors.transparent);
    final borderColor = widget.active
        ? pal.accent.withValues(alpha: pal.isDark ? 0.32 : 0.22)
        : (_hovered ? pal.borderSubtle : Colors.transparent);
    final fg = widget.active
        ? pal.accentText
        : (_hovered ? pal.textPrimary : pal.textSecondary);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadii.fullAll,
              border: Border.all(color: borderColor, width: 1),
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive audio quality badge shared between [AudioMiniPlayerBar] and
/// [AudioNowPlayingPage].
///
/// For local files it renders a read-only decoded format badge. For online
/// tracks it opens a Flyout allowing one-click live bitrate switching
/// (`Auto` / `Hi-Res` / `FLAC` / `320k` / `128k`) while preserving the current
/// playback timestamp.
class AudioQualityBadgeButton extends ConsumerStatefulWidget {
  const AudioQualityBadgeButton({
    super.key,
    required this.badgeKey,
    required this.state,
    required this.isOnlineTrack,
    this.compact = true,
    this.darkSurface = false,
  });

  final Key badgeKey;
  final AudioPlaybackState state;
  final bool isOnlineTrack;
  final bool compact;
  final bool darkSurface;

  @override
  ConsumerState<AudioQualityBadgeButton> createState() =>
      _AudioQualityBadgeButtonState();
}

class _AudioQualityBadgeButtonState
    extends ConsumerState<AudioQualityBadgeButton> {
  final FlyoutController _flyoutCtrl = FlyoutController();
  bool _switching = false;

  @override
  void dispose() {
    _flyoutCtrl.dispose();
    super.dispose();
  }

  String _qualityOptionLabel(OnlineAudioQuality q, AppLocalizations l10n) =>
      switch (q) {
        OnlineAudioQuality.auto => l10n.audioQualityOptionAuto,
        OnlineAudioQuality.flac24bit => l10n.audioQualityOptionHiRes,
        OnlineAudioQuality.flac => l10n.audioQualityOptionFlac,
        OnlineAudioQuality.k320 => l10n.audioQualityOption320k,
        OnlineAudioQuality.k128 => l10n.audioQualityOption128k,
      };

  Future<void> _selectQuality(OnlineAudioQuality target) async {
    if (_switching) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _switching = true);
    try {
      final res = await ref
          .read(audioPlaybackProvider.notifier)
          .switchOnlineAudioQuality(target);
      if (!mounted) return;
      if (res.switched) {
        final label =
            res.resolvedBadge ?? _qualityOptionLabel(target, l10n);
        showModernToast(
          context,
          title: l10n.audioQualityMenuTitle,
          message: l10n.audioQualitySwitchedToast(label),
          severity: ModernToastSeverity.success,
          duration: const Duration(seconds: 3),
        );
      } else if (res.singleFixedRate) {
        showModernToast(
          context,
          title: l10n.audioQualityMenuTitle,
          message: l10n.audioQualitySingleRateNotice,
          severity: ModernToastSeverity.info,
          duration: const Duration(seconds: 4),
        );
      } else if (res.error != null && res.error!.trim().isNotEmpty) {
        showModernToast(
          context,
          title: l10n.audioQualityMenuTitle,
          message: res.error!,
          severity: ModernToastSeverity.warning,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _openQualityMenu() {
    final l10n = AppLocalizations.of(context);
    final currentPref = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .onlineSourceSettings
            .preferredAudioQuality ??
        OnlineAudioQuality.auto;

    _flyoutCtrl.showFlyout<void>(
      autoModeConfiguration: FlyoutAutoConfiguration(
        preferredMode: widget.compact
            ? FlyoutPlacementMode.topCenter
            : FlyoutPlacementMode.bottomCenter,
      ),
      barrierColor: Colors.transparent,
      builder: (ctx) {
        final pal = ctx.palette;
        const options = [
          OnlineAudioQuality.auto,
          OnlineAudioQuality.flac24bit,
          OnlineAudioQuality.flac,
          OnlineAudioQuality.k320,
          OnlineAudioQuality.k128,
        ];
        return Container(
          key: const Key('audio_quality_switcher_menu'),
          width: 210,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: pal.elevatedSurface,
            borderRadius: AppRadii.mdAll,
            border: Border.all(color: pal.borderHover),
            boxShadow: pal.overlayShadow(),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Text(
                  l10n.audioQualityMenuTitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: pal.textSecondary,
                  ),
                ),
              ),
              for (final q in options) ...[
                GestureDetector(
                  key: Key('audio_quality_opt_${q.value}'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    unawaited(_selectQuality(q));
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: currentPref == q
                            ? pal.accentSoft
                            : Colors.transparent,
                        borderRadius: AppRadii.smAll,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _qualityOptionLabel(q, l10n),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: currentPref == q
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: currentPref == q
                                    ? pal.accentText
                                    : pal.textPrimary,
                              ),
                            ),
                          ),
                          if (currentPref == q)
                            Icon(
                              AppIcons.check,
                              size: 13.5,
                              color: pal.accentText,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final state = widget.state;

    final badgeText = widget.compact
        ? (state.audioQualityBadge?.trim().isNotEmpty == true
            ? state.audioQualityBadge!
            : l10n.audioQualityOptionAuto)
        : (state.audioQualityDetails?.trim().isNotEmpty == true
            ? state.audioQualityDetails!
            : (state.audioQualityBadge?.trim().isNotEmpty == true
                ? state.audioQualityBadge!
                : l10n.audioQualityOptionAuto));

    final tooltipText = widget.isOnlineTrack
        ? '${l10n.audioQualityTooltip(state.audioQualityDetails ?? badgeText)} · ${l10n.audioQualityMenuTitle}'
        : l10n.audioQualityTooltip(state.audioQualityDetails ?? badgeText);

    final bgColor = widget.darkSurface
        ? (state.isLosslessQuality
            ? pal.accentOnDark.withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.12))
        : (state.isLosslessQuality
            ? pal.accent.withValues(alpha: pal.isDark ? 0.20 : 0.11)
            : pal.surface2);

    final borderColor = widget.darkSurface
        ? (state.isLosslessQuality
            ? pal.accentGlowOnDark.withValues(alpha: 0.52)
            : Colors.white.withValues(alpha: 0.22))
        : (state.isLosslessQuality
            ? pal.accent.withValues(alpha: 0.40)
            : pal.borderSubtle);

    final textColor = widget.darkSurface
        ? (state.isLosslessQuality
            ? pal.accentGlowOnDark
            : Colors.white.withValues(alpha: 0.88))
        : (state.isLosslessQuality ? pal.accentText : pal.textSecondary);

    final pill = Tooltip(
      message: _switching ? l10n.audioQualitySwitching : tooltipText,
      child: Container(
        key: widget.badgeKey,
        padding: widget.compact
            ? const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: widget.compact ? AppRadii.xsAll : AppRadii.fullAll,
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_switching) ...[
              SizedBox(
                width: widget.compact ? 8 : 10,
                height: widget.compact ? 8 : 10,
                child: ProgressRing(
                  strokeWidth: 1.6,
                  activeColor: textColor,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                badgeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: widget.compact ? 9.5 : 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: widget.compact ? 0.2 : 0.25,
                  color: textColor,
                ),
              ),
            ),
            if (widget.isOnlineTrack && !_switching) ...[
              const SizedBox(width: 2),
              Icon(
                AppIcons.chevronDown,
                size: widget.compact ? 9 : 11,
                color: textColor,
              ),
            ],
          ],
        ),
      ),
    );

    if (!widget.isOnlineTrack) return pill;

    return FlyoutTarget(
      controller: _flyoutCtrl,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _switching ? null : _openQualityMenu,
          child: pill,
        ),
      ),
    );
  }
}
