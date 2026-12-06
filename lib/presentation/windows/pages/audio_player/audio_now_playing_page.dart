import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/audio_player_entities.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import '../online/online_cover_image.dart';
import 'audio_mini_player_bar.dart';

/// Full-viewport immersive Now Playing page featuring:
/// - Blurred cover atmospheric canvas
/// - Large album art, track/artist/album metadata, scrubber & `-15s`/`+30s`
///   audiobook skip controls
/// - Custom speed presets (`0.5x–3.0x`) + sleep timer (`15/30/45/60m` & stop
///   after current track)
/// - Interactive right panel switching between synced `.lrc` lyrics (click any
///   line to seek!) and the live playback queue
class AudioNowPlayingPage extends ConsumerStatefulWidget {
  const AudioNowPlayingPage({
    super.key,
    this.initialRightTab = 0,
  });

  /// `0` = Lyrics, `1` = Queue
  final int initialRightTab;

  @override
  ConsumerState<AudioNowPlayingPage> createState() =>
      _AudioNowPlayingPageState();
}

class _AudioNowPlayingPageState extends ConsumerState<AudioNowPlayingPage> {
  late int _rightTab;
  final ScrollController _lyricsScrollCtrl = ScrollController();
  int _lastScrolledLyricIndex = -1;
  bool _scrubbing = false;
  bool _progressHovered = false;
  double _scrubRatio = 0.0;
  double? _hoverRatio;

  @override
  void initState() {
    super.initState();
    _rightTab = widget.initialRightTab;
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _lyricsScrollCtrl.dispose();
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (HardwareKeyboard.instance.isAltPressed) return false;
    final ctrl = ref.read(audioPlaybackProvider.notifier);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      unawaited(ctrl.togglePlayPause());
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(ctrl.seekBy(const Duration(seconds: -15)));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(ctrl.seekBy(const Duration(seconds: 30)));
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (mounted) Navigator.of(context).pop();
      return true;
    }
    return false;
  }

  void _scrollLyricsToActive(int activeIdx) {
    if (activeIdx < 0 || activeIdx == _lastScrolledLyricIndex) return;
    _lastScrolledLyricIndex = activeIdx;
    if (!_lyricsScrollCtrl.hasClients) return;
    const estLineExtent = 54.0;
    final viewport = _lyricsScrollCtrl.position.viewportDimension;
    final target = (activeIdx * estLineExtent - viewport * 0.34).clamp(
      0.0,
      _lyricsScrollCtrl.position.maxScrollExtent,
    );
    _lyricsScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  String _eqPresetLabel(String preset, AppLocalizations l10n) =>
      switch (AudioPlayerSettings.normalizeEqPreset(preset)) {
        'bass_boost' => l10n.audioEqPresetBass,
        'vocal' => l10n.audioEqPresetVocal,
        'treble' => l10n.audioEqPresetTreble,
        'rock' => l10n.audioEqPresetRock,
        'classical' => l10n.audioEqPresetClassical,
        'custom' => l10n.audioEqPresetCustom,
        _ => l10n.audioEqPresetFlat,
      };

  String _replayGainLabel(String mode, AppLocalizations l10n) =>
      switch (AudioPlayerSettings.normalizeReplayGainMode(mode)) {
        'track' => l10n.audioReplayGainTrack,
        'album' => l10n.audioReplayGainAlbum,
        _ => l10n.audioReplayGainOff,
      };

  static String _formatSignedSec(double sec) {
    final clean = sec.abs() < 0.05 ? 0.0 : sec;
    final sign = clean > 0 ? '+' : '';
    return '$sign${clean.toStringAsFixed(1)}s';
  }

  static String _formatSignedDb(double db) {
    final clean = db.abs() < 0.05 ? 0.0 : db;
    final sign = clean > 0 ? '+' : '';
    return '$sign${clean.toStringAsFixed(1)} dB';
  }

  Future<void> _showEqualizerDialog(BuildContext context) async {
    await showModernModalDialog<void>(
      context: context,
      builder: (dialogCtx) => Consumer(
        builder: (context, ref, _) {
          final l10n = AppLocalizations.of(context);
          final pal = context.palette;
          final state = ref.watch(audioPlaybackProvider);
          final ctrl = ref.read(audioPlaybackProvider.notifier);
          final gains = AudioPlayerSettings.normalizeEqGains(
            state.eqBandGainsDb,
          );
          final isFlat = state.eqPreset == 'flat' &&
              gains.every((g) => g.abs() < 0.05);

          return ModernModalDialog(
            maxWidth: 520,
            icon: AppIcons.stats,
            title: l10n.audioEqTitle,
            subtitle: l10n.audioEqSubtitle,
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        l10n.audioEqPresetLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (!isFlat)
                        ModernPillButton(
                          key: const Key('audio_eq_reset_btn'),
                          label: l10n.audioEqResetBtn,
                          compact: true,
                          onPressed: () =>
                              unawaited(ctrl.setEqualizer(preset: 'flat')),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final presetId in AudioPlayerSettings.eqPresetIds)
                        _EqModalChip(
                          key: Key('audio_eq_preset_$presetId'),
                          label: _eqPresetLabel(presetId, l10n),
                          selected: state.eqPreset == presetId,
                          onTap: () => unawaited(
                            ctrl.setEqualizer(preset: presetId),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: pal.surface2.withValues(alpha: 0.7),
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(color: pal.borderSubtle),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0;
                            i < AudioPlayerSettings.eqBandLabels.length;
                            i++) ...[
                          Row(
                            children: [
                              SizedBox(
                                width: 52,
                                child: Text(
                                  AudioPlayerSettings.eqBandLabels[i],
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: pal.textSecondary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  key: Key('audio_eq_band_slider_$i'),
                                  value: gains[i].clamp(-12.0, 12.0),
                                  min: -12.0,
                                  max: 12.0,
                                  divisions: 48,
                                  onChanged: (v) =>
                                      unawaited(ctrl.setEqBandGain(i, v)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 64,
                                child: Text(
                                  _formatSignedDb(gains[i]),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: gains[i].abs() >= 0.05
                                        ? pal.accent
                                        : pal.textTertiary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (i < AudioPlayerSettings.eqBandLabels.length - 1)
                            const SizedBox(height: 4),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.audioReplayGainLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in const ['no', 'track', 'album'])
                        _EqModalChip(
                          key: Key('audio_replaygain_$mode'),
                          label: _replayGainLabel(mode, l10n),
                          selected: state.replayGainMode == mode,
                          onTap: () => unawaited(ctrl.setReplayGainMode(mode)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              ModernPillButton(
                label: l10n.close,
                variant: ModernButtonVariant.primary,
                onPressed: () => Navigator.of(dialogCtx).pop(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildNowPlayingScrubber({
    required AppPalette pal,
    required AudioPlaybackState state,
    required AudioPlaybackController ctrl,
    required double ratio,
    required int durMs,
  }) {
    final active = _progressHovered || _scrubbing;
    final clampedRatio = ratio.clamp(0.0, 1.0);
    final bufferedRatio = state.bufferedRatio.clamp(0.0, 1.0);
    const thumbSize = 14.0;
    const thumbRadius = thumbSize / 2;

    return SizedBox(
      height: 28,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = math.max(1.0, constraints.maxWidth);
          void seekToDx(double dx) {
            setState(() => _scrubRatio = (dx / w).clamp(0.0, 1.0));
          }

          final previewRatio =
              _scrubbing ? _scrubRatio : (_hoverRatio ?? clampedRatio);
          final previewTime = Duration(
            milliseconds: (durMs * previewRatio.clamp(0.0, 1.0)).round(),
          );
          final thumbLeft = (w * clampedRatio - thumbRadius)
              .clamp(0.0, math.max(0.0, w - thumbSize))
              .toDouble();
          final tooltipLeft = (w * previewRatio.clamp(0.0, 1.0) - 24.0)
              .clamp(0.0, math.max(0.0, w - 52.0))
              .toDouble();
          final trackHeight = active ? 6.0 : 4.0;

          return MouseRegion(
            key: const Key('now_playing_progress_scrubber'),
            cursor: SystemMouseCursors.click,
            onEnter: (e) => setState(() {
              _progressHovered = true;
              _hoverRatio = (e.localPosition.dx / w).clamp(0.0, 1.0);
            }),
            onHover: (e) {
              final f = (e.localPosition.dx / w).clamp(0.0, 1.0);
              if (_hoverRatio == null || (f - _hoverRatio!).abs() > 0.002) {
                setState(() => _hoverRatio = f);
              }
            },
            onExit: (_) => setState(() {
              _progressHovered = false;
              _hoverRatio = null;
            }),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                final f = (d.localPosition.dx / w).clamp(0.0, 1.0);
                ctrl.seek(Duration(milliseconds: (durMs * f).round()));
              },
              onHorizontalDragStart: (d) => setState(() {
                _scrubbing = true;
                _scrubRatio = (d.localPosition.dx / w).clamp(0.0, 1.0);
              }),
              onHorizontalDragUpdate: (d) => seekToDx(d.localPosition.dx),
              onHorizontalDragEnd: (_) {
                final target = Duration(
                  milliseconds: (durMs * _scrubRatio).round(),
                );
                setState(() => _scrubbing = false);
                ctrl.seek(target);
              },
              onHorizontalDragCancel: () => setState(() => _scrubbing = false),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerLeft,
                children: [
                  // Base track
                  AnimatedContainer(
                    duration: AppDurations.fast,
                    height: trackHeight,
                    width: w,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: AppRadii.fullAll,
                    ),
                  ),
                  // Buffered cache track
                  if (bufferedRatio > 0.001)
                    AnimatedContainer(
                      key: const Key('now_playing_buffer_track'),
                      duration: AppDurations.fast,
                      height: trackHeight,
                      width: w * bufferedRatio,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.36),
                        borderRadius: AppRadii.fullAll,
                      ),
                    ),
                  // Played fill track
                  AnimatedContainer(
                    duration: _scrubbing ? Duration.zero : AppDurations.fast,
                    height: trackHeight,
                    width: w * clampedRatio,
                    decoration: BoxDecoration(
                      color: pal.accentOnDark,
                      borderRadius: AppRadii.fullAll,
                      boxShadow: active
                          ? [
                              BoxShadow(
                                color: pal.accentOnDark.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  // Thumb
                  Positioned(
                    left: thumbLeft,
                    child: AnimatedScale(
                      scale: active ? (_scrubbing ? 1.18 : 1.0) : 0.72,
                      duration: AppDurations.fast,
                      child: Container(
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: pal.accentOnDark,
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Hover / scrub time preview pill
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
                            color: const Color(0xEE141925),
                            borderRadius: AppRadii.xsAll,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Text(
                            formatAudioDuration(previewTime),
                            style: const TextStyle(
                              color: Colors.white,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(audioPlaybackProvider);
    final ctrl = ref.read(audioPlaybackProvider.notifier);
    final audioSettings =
        ref.watch(appSettingsProvider).asData?.value.audioPlayerSettings ??
            const AudioPlayerSettings();
    final track = state.currentTrack;

    if (track == null) {
      return ColoredBox(
        color: const Color(0xFF0E1320),
        child: Column(
          children: [
            CustomTitleBar(
              title: l10n.audioNowPlayingTitle,
              forceDark: true,
              leading: IconButton(
                icon: const Icon(AppIcons.back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  l10n.audioQueueEmpty,
                  style: const TextStyle(
                    color: Color(0xAAFFFFFF),
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final coverBytes = track.coverCacheKey != null
        ? ref.watch(coverBytesProvider(track.coverCacheKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;

    final activeLyricIdx = state.activeLyricIndex;
    if (_rightTab == 0 && activeLyricIdx >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollLyricsToActive(activeLyricIdx);
      });
    }

    final durMs = math.max(1, state.duration.inMilliseconds);
    final ratio = _scrubbing ? _scrubRatio : state.progressRatio;
    final displayPos = _scrubbing
        ? Duration(milliseconds: (durMs * _scrubRatio).round())
        : state.position;

    final loopIcon = switch (state.loopMode) {
      AudioLoopMode.all => AppIcons.repeatAll,
      AudioLoopMode.one => AppIcons.repeatOne,
      AudioLoopMode.off => AppIcons.repeatOff,
    };
    final loopLabel = switch (state.loopMode) {
      AudioLoopMode.all => l10n.audioLoopAll,
      AudioLoopMode.one => l10n.audioLoopOne,
      AudioLoopMode.off => l10n.audioLoopOff,
    };

    return ColoredBox(
      color: const Color(0xFF0D121F),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
              child: Transform.scale(
                scale: 1.15,
                child: Image.memory(
                  coverBytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xC20E1422),
                  Color(0xE80C111E),
                  Color(0xF8090D18),
                ],
              ),
            ),
          ),
          Column(
            children: [
              CustomTitleBar(
                title: track.albumTitle?.isNotEmpty == true
                    ? '${track.title} · ${track.albumTitle}'
                    : track.title,
                forceDark: true,
                backgroundColor: const Color(0x3D0B101C),
                leading: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: IconButton(
                    icon: const Icon(
                      AppIcons.back,
                      size: 17,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(40, 20, 40, 28),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ---- Left Column: Vertically Balanced Artwork + Transport + Volume + Speed/Sleep ----
                      Expanded(
                        flex: 5,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final coverSize = math
                                .min(
                                  constraints.maxWidth * 0.74,
                                  (constraints.maxHeight * 0.42)
                                      .clamp(210.0, 340.0),
                                )
                                .clamp(200.0, 340.0);
                            final deckMaxW = math
                                .min(constraints.maxWidth, 460.0)
                                .clamp(300.0, 460.0);
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: coverSize,
                                      height: coverSize,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(22),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.2),
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.5),
                                            blurRadius: 42,
                                            offset: const Offset(0, 20),
                                          ),
                                        ],
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: hasCover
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
                                                  iconSize: 82,
                                                )
                                              : Container(
                                                  color:
                                                      const Color(0xFF1A2338),
                                                  alignment: Alignment.center,
                                                  child: const Icon(
                                                    AppIcons.audioFilled,
                                                    size: 82,
                                                    color: Color(0x88FFFFFF),
                                                  ),
                                                ),
                                    ),
                                    const SizedBox(height: 26),
                                    ConstrainedBox(
                                      constraints:
                                          BoxConstraints(maxWidth: deckMaxW),
                                      child: Column(
                                        children: [
                                          Text(
                                            track.title,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 23,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.35,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            [
                                              if (track.artist != null &&
                                                  track.artist!
                                                      .trim()
                                                      .isNotEmpty)
                                                track.artist!.trim(),
                                              if (track.albumTitle != null &&
                                                  track.albumTitle!
                                                      .trim()
                                                      .isNotEmpty)
                                                track.albumTitle!.trim(),
                                            ].join(' · '),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.7),
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          if (state.audioQualityBadge != null &&
                                              state.audioQualityBadge!
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            Tooltip(
                                              message: l10n.audioQualityTooltip(
                                                state.audioQualityDetails ??
                                                    state.audioQualityBadge!,
                                              ),
                                              child: Container(
                                                key: const Key(
                                                  'now_playing_quality_badge',
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 3.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: state.isLosslessQuality
                                                      ? context.palette
                                                          .accentOnDark
                                                          .withValues(
                                                          alpha: 0.22,
                                                        )
                                                      : Colors.white.withValues(
                                                          alpha: 0.12,
                                                        ),
                                                  borderRadius:
                                                      AppRadii.fullAll,
                                                  border: Border.all(
                                                    color: state
                                                            .isLosslessQuality
                                                        ? context.palette
                                                            .accentGlowOnDark
                                                            .withValues(
                                                            alpha: 0.52,
                                                          )
                                                        : Colors.white
                                                            .withValues(
                                                            alpha: 0.22,
                                                          ),
                                                  ),
                                                ),
                                                child: Text(
                                                  state.audioQualityDetails !=
                                                              null &&
                                                          state
                                                              .audioQualityDetails!
                                                              .isNotEmpty
                                                      ? state
                                                          .audioQualityDetails!
                                                      : state
                                                          .audioQualityBadge!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: state
                                                            .isLosslessQuality
                                                        ? context.palette
                                                            .accentGlowOnDark
                                                        : Colors.white
                                                            .withValues(
                                                            alpha: 0.88,
                                                          ),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.25,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    // Buffered Progress Scrubber + timestamps
                                    ConstrainedBox(
                                      constraints:
                                          BoxConstraints(maxWidth: deckMaxW),
                                      child: Column(
                                        children: [
                                          _buildNowPlayingScrubber(
                                            pal: context.palette,
                                            state: state,
                                            ctrl: ctrl,
                                            ratio: ratio.clamp(0.0, 1.0),
                                            durMs: durMs,
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Text(
                                                formatAudioDuration(displayPos),
                                                style: const TextStyle(
                                                  color: Color(0xB3FFFFFF),
                                                  fontSize: 12,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                              if (state.bufferedRatio >
                                                      ratio.clamp(0.0, 1.0) +
                                                          0.01 &&
                                                  state.duration >
                                                      Duration.zero) ...[
                                                const SizedBox(width: 8),
                                                Text(
                                                  l10n.audioBufferedLabel(
                                                    (state.bufferedRatio * 100)
                                                        .round(),
                                                  ),
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.5),
                                                    fontSize: 11,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              const Spacer(),
                                              Text(
                                                formatAudioDuration(
                                                  state.duration,
                                                ),
                                                style: const TextStyle(
                                                  color: Color(0xB3FFFFFF),
                                                  fontSize: 12,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    // Main Transport Row
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        _DarkRoundBtn(
                                          icon: AppIcons.shuffle,
                                          tooltip: l10n.audioShuffle,
                                          active: state.shuffleEnabled,
                                          onPressed: ctrl.toggleShuffle,
                                        ),
                                        const SizedBox(width: 8),
                                        _DarkRoundBtn(
                                          icon: AppIcons.rewind,
                                          tooltip: l10n.audioRewind15s,
                                          onPressed: () => ctrl.seekBy(
                                            const Duration(seconds: -15),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _DarkRoundBtn(
                                          icon: AppIcons.skipPrev,
                                          tooltip: l10n.audioPreviousTrack,
                                          size: 40,
                                          iconSize: 20,
                                          onPressed: ctrl.previousTrack,
                                        ),
                                        const SizedBox(width: 14),
                                        Tooltip(
                                          message: state.isPlaying
                                              ? l10n.audioPause
                                              : l10n.audioPlay,
                                          child: MouseRegion(
                                            cursor: SystemMouseCursors.click,
                                            child: GestureDetector(
                                              onTap: ctrl.togglePlayPause,
                                              child: Container(
                                                width: 58,
                                                height: 58,
                                                decoration: BoxDecoration(
                                                  color: context.palette.accent,
                                                  borderRadius:
                                                      AppRadii.fullAll,
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: context
                                                          .palette.accent
                                                          .withValues(
                                                        alpha: 0.42,
                                                      ),
                                                      blurRadius: 20,
                                                      offset:
                                                          const Offset(0, 6),
                                                    ),
                                                  ],
                                                ),
                                                alignment: Alignment.center,
                                                child: Icon(
                                                  state.isPlaying
                                                      ? AppIcons.pause
                                                      : AppIcons.play,
                                                  size: 27,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        _DarkRoundBtn(
                                          icon: AppIcons.skipNext,
                                          tooltip: l10n.audioNextTrack,
                                          size: 40,
                                          iconSize: 20,
                                          onPressed: ctrl.nextTrack,
                                        ),
                                        const SizedBox(width: 8),
                                        _DarkRoundBtn(
                                          icon: AppIcons.fastForward,
                                          tooltip: l10n.audioForward30s,
                                          onPressed: () => ctrl.seekBy(
                                            const Duration(seconds: 30),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _DarkRoundBtn(
                                          icon: loopIcon,
                                          tooltip: loopLabel,
                                          active: state.loopMode !=
                                              AudioLoopMode.off,
                                          onPressed: ctrl.cycleLoopMode,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    // Integrated Volume Bar
                                    ConstrainedBox(
                                      constraints:
                                          BoxConstraints(maxWidth: deckMaxW),
                                      child: Row(
                                        children: [
                                          _DarkRoundBtn(
                                            icon: state.isMuted ||
                                                    state.volume <= 0.01
                                                ? AppIcons.volumeMute
                                                : AppIcons.volume,
                                            tooltip: state.isMuted
                                                ? l10n.audioUnmute
                                                : l10n.audioMute,
                                            size: 32,
                                            iconSize: 16,
                                            onPressed: ctrl.toggleMute,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Slider(
                                              value: state.isMuted
                                                  ? 0.0
                                                  : state.volume,
                                              min: 0,
                                              max: 100,
                                              onChanged: ctrl.setVolume,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          SizedBox(
                                            width: 38,
                                            child: Text(
                                              '${(state.isMuted ? 0 : state.volume).round()}%',
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                color: Color(0x99FFFFFF),
                                                fontSize: 11.5,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    // Speed Presets & Sleep Timer Frosted Deck
                                    ConstrainedBox(
                                      constraints:
                                          BoxConstraints(maxWidth: deckMaxW),
                                      child: Container(
                                        padding: const EdgeInsets.all(15),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.065),
                                          borderRadius: AppRadii.mdAll,
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.12),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(
                                                  AppIcons.speed,
                                                  size: 14,
                                                  color: Color(0xB3FFFFFF),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  l10n.audioPlaybackSpeed(
                                                    formatAudioSpeed(
                                                      state.playbackRate,
                                                    ),
                                                  ),
                                                  style: const TextStyle(
                                                    color: Color(0xDDFFFFFF),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const Spacer(),
                                                if ((state.playbackRate - 1.0)
                                                        .abs() >
                                                    0.01)
                                                  MouseRegion(
                                                    cursor: SystemMouseCursors
                                                        .click,
                                                    child: GestureDetector(
                                                      onTap: () =>
                                                          ctrl.setPlaybackRate(
                                                        state.playbackRate,
                                                        persistDefault: true,
                                                      ),
                                                      child: Text(
                                                        l10n.audioSetDefaultSpeed,
                                                        style: TextStyle(
                                                          color: context.palette
                                                              .accentOnDark,
                                                          fontSize: 11.5,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                for (final spd in audioSettings
                                                    .customSpeedPresets)
                                                  _DarkChip(
                                                    label:
                                                        formatAudioSpeed(spd),
                                                    selected:
                                                        (state.playbackRate -
                                                                    spd)
                                                                .abs() <
                                                            0.02,
                                                    onTap: () => ctrl
                                                        .setPlaybackRate(spd),
                                                  ),
                                              ],
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                              child: Container(
                                                height: 1,
                                                color: Colors.white
                                                    .withValues(alpha: 0.08),
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                const Icon(
                                                  AppIcons.sleepTimer,
                                                  size: 14,
                                                  color: Color(0xB3FFFFFF),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  state.stopAfterCurrentTrack
                                                      ? l10n
                                                          .audioSleepTimerAfterTrack
                                                      : (state.sleepTimerRemaining !=
                                                              null
                                                          ? l10n.audioSleepTimerRemaining(
                                                              formatAudioDuration(
                                                                state
                                                                    .sleepTimerRemaining!,
                                                              ),
                                                            )
                                                          : l10n
                                                              .audioSleepTimer),
                                                  style: const TextStyle(
                                                    color: Color(0xDDFFFFFF),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                _DarkChip(
                                                  label: l10n.audioSleepOff,
                                                  selected: !state
                                                          .stopAfterCurrentTrack &&
                                                      state.sleepTimerRemaining ==
                                                          null,
                                                  onTap: () =>
                                                      ctrl.setSleepTimer(null),
                                                ),
                                                for (final mins in const [
                                                  15,
                                                  30,
                                                  45,
                                                  60,
                                                ])
                                                  _DarkChip(
                                                    label:
                                                        l10n.audioSleepMinutes(
                                                      mins,
                                                    ),
                                                    selected: false,
                                                    onTap: () =>
                                                        ctrl.setSleepTimer(
                                                      Duration(minutes: mins),
                                                    ),
                                                  ),
                                                _DarkChip(
                                                  label: l10n
                                                      .audioSleepAfterCurrentTrack,
                                                  selected: state
                                                      .stopAfterCurrentTrack,
                                                  onTap: () =>
                                                      ctrl.setSleepTimer(
                                                    null,
                                                    stopAfterCurrent: true,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                              child: Container(
                                                height: 1,
                                                color: Colors.white
                                                    .withValues(alpha: 0.08),
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                const Icon(
                                                  AppIcons.stats,
                                                  size: 14,
                                                  color: Color(0xB3FFFFFF),
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    '${_eqPresetLabel(state.eqPreset, l10n)}'
                                                    '${state.replayGainMode != 'no' ? ' · RG ${_replayGainLabel(state.replayGainMode, l10n)}' : ''}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Color(0xCCFFFFFF),
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                _DarkChip(
                                                  key: const Key(
                                                    'audio_now_playing_eq_btn',
                                                  ),
                                                  label: l10n.audioEqBtn,
                                                  selected:
                                                      state.eqPreset != 'flat' ||
                                                          state.replayGainMode !=
                                                              'no',
                                                  onTap: () => unawaited(
                                                    _showEqualizerDialog(
                                                      context,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 32),

                      // ---- Right Column: Synced `.lrc` Lyrics / Playback Queue ----
                      Expanded(
                        flex: 6,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.055),
                            borderRadius: AppRadii.lgAll,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.11),
                            ),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(18, 14, 18, 12),
                                child: Row(
                                  children: [
                                    _DarkChip(
                                      label: state.currentLyrics?.sourceLabel !=
                                              null
                                          ? l10n.audioLyricsTabWithSource(
                                              state.currentLyrics!
                                                          .sourceLabel ==
                                                      '内嵌歌词'
                                                  ? l10n.audioEmbeddedLyrics
                                                  : state.currentLyrics!
                                                      .sourceLabel!,
                                            )
                                          : l10n.audioLyricsTab,
                                      selected: _rightTab == 0,
                                      onTap: () =>
                                          setState(() => _rightTab = 0),
                                    ),
                                    const SizedBox(width: 8),
                                    _DarkChip(
                                      label:
                                          l10n.audioQueueCount(state.queue.length),
                                      selected: _rightTab == 1,
                                      onTap: () =>
                                          setState(() => _rightTab = 1),
                                    ),
                                    const Spacer(),
                                    if (_rightTab == 0 &&
                                        state.currentLyrics?.isSynced == true)
                                      Container(
                                        key: const Key(
                                          'audio_lyric_offset_bar',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.08),
                                          borderRadius: AppRadii.fullAll,
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.14),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                key: const Key(
                                                  'audio_lyric_offset_minus_btn',
                                                ),
                                                onTap: () =>
                                                    ctrl.shiftLyricOffset(-0.5),
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  child: Text(
                                                    '-0.5s',
                                                    style: TextStyle(
                                                      color: Color(0xDDFFFFFF),
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                key: const Key(
                                                  'audio_lyric_offset_reset_btn',
                                                ),
                                                onTap: () =>
                                                    ctrl.setLyricOffset(0.0),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  child: Text(
                                                    '${l10n.audioLyricOffsetLabel} ${_formatSignedSec(state.lyricOffsetSec)}',
                                                    style: TextStyle(
                                                      color: state.lyricOffsetSec
                                                                  .abs() >=
                                                              0.05
                                                          ? context.palette
                                                              .accentOnDark
                                                          : const Color(
                                                              0xB3FFFFFF,
                                                            ),
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontFeatures: const [
                                                        FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                key: const Key(
                                                  'audio_lyric_offset_plus_btn',
                                                ),
                                                onTap: () =>
                                                    ctrl.shiftLyricOffset(0.5),
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  child: Text(
                                                    '+0.5s',
                                                    style: TextStyle(
                                                      color: Color(0xDDFFFFFF),
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_rightTab == 1 &&
                                        state.queue.isNotEmpty)
                                      MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: GestureDetector(
                                          onTap: ctrl.stopAndClear,
                                          child: Text(
                                            l10n.audioClearQueue,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.65),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.09),
                              ),
                              Expanded(
                                child: _rightTab == 0
                                    ? _buildLyricsView(
                                        state,
                                        ctrl,
                                        activeLyricIdx,
                                      )
                                    : _buildQueueView(state, ctrl),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLyricsView(
    AudioPlaybackState state,
    AudioPlaybackController ctrl,
    int activeIdx,
  ) {
    final l10n = AppLocalizations.of(context);
    final lyrics = state.currentLyrics;
    if (lyrics == null || lyrics.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.lyrics,
              size: 40,
              color: Colors.white.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.audioNoLyricsTitle,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.audioNoLyricsHint,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.42),
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      controller: _lyricsScrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
      itemCount: lyrics.lines.length,
      itemBuilder: (context, index) {
        final line = lyrics.lines[index];
        final isActive = lyrics.isSynced && index == activeIdx;
        return MouseRegion(
          cursor: lyrics.isSynced
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: GestureDetector(
            onTap: lyrics.isSynced
                ? () {
                    final targetMs = math.max(
                      0,
                      line.timestamp.inMilliseconds -
                          (state.lyricOffsetSec * 1000).round(),
                    );
                    ctrl.seek(Duration(milliseconds: targetMs));
                  }
                : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              margin: const EdgeInsets.only(bottom: 4),
              decoration: BoxDecoration(
                color: isActive
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: AppRadii.smAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.text,
                    style: TextStyle(
                      color: isActive
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.54),
                      fontSize: isActive ? 17.5 : 14.5,
                      fontWeight:
                          isActive ? FontWeight.w700 : FontWeight.w400,
                      height: 1.45,
                    ),
                  ),
                  if (line.translation != null &&
                      line.translation!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      line.translation!,
                      style: TextStyle(
                        color: isActive
                            ? context.palette.accentGlowOnDark
                            : Colors.white.withValues(alpha: 0.38),
                        fontSize: 12.5,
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

  Widget _buildQueueView(
    AudioPlaybackState state,
    AudioPlaybackController ctrl,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      itemCount: state.queue.length,
      itemBuilder: (context, index) {
        final item = state.queue[index];
        final active = index == state.currentIndex;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => ctrl.jumpToQueueIndex(index),
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: active
                    ? context.palette.accent.withValues(alpha: 0.22)
                    : Colors.transparent,
                borderRadius: AppRadii.smAll,
                border: active
                    ? Border.all(
                        color:
                            context.palette.accentOnDark.withValues(alpha: 0.42),
                      )
                    : null,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: active
                        ? Icon(
                            AppIcons.audioFilled,
                            size: 14,
                            color: context.palette.accentOnDark,
                          )
                        : Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 12,
                            ),
                          ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active
                                ? context.palette.accentGlowOnDark
                                : Colors.white,
                            fontSize: 13.5,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        if (item.artist != null && item.artist!.isNotEmpty)
                          Text(
                            item.artist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (item.durationSec != null && item.durationSec! > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      formatAudioDuration(Duration(seconds: item.durationSec!)),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(
                      AppIcons.close,
                      size: 13,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    onPressed: () => ctrl.removeQueueIndex(index),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DarkRoundBtn extends StatelessWidget {
  const _DarkRoundBtn({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.size = 36,
    this.iconSize = 17,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: active
                  ? pal.accent.withValues(alpha: 0.24)
                  : Colors.white.withValues(alpha: 0.08),
              borderRadius: AppRadii.fullAll,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: iconSize,
              color: active ? pal.accentGlowOnDark : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _DarkChip extends StatelessWidget {
  const _DarkChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? pal.accent.withValues(alpha: 0.26)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: selected
                  ? pal.accentOnDark.withValues(alpha: 0.68)
                  : Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xCCFFFFFF),
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _EqModalChip extends StatelessWidget {
  const _EqModalChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return HoverButton(
      onPressed: onTap,
      builder: (context, states) {
        final hovered = states.isHovered;
        return AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? pal.accent
                : (hovered ? pal.surface3 : pal.surface2),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: selected ? pal.accent : pal.borderSubtle,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : pal.textPrimary,
            ),
          ),
        );
      },
    );
  }
}
