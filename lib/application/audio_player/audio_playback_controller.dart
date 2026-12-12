import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/media_constants.dart';
import '../../core/utils/natural_sort.dart';
import '../../data/parsers/lrc_parser.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_source_adapters.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reader_settings.dart';
import '../../domain/entities/reading_progress.dart';
import '../online/source_health.dart';
import '../providers/app_providers.dart';
import '../stats/media_activity_tracker.dart';

const Object _unsetObj = Object();

/// Immutable snapshot of the global background audio / audiobook player.
class AudioPlaybackState {
  const AudioPlaybackState({
    this.queue = const [],
    this.currentIndex = -1,
    this.isPlaying = false,
    this.isBuffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.volume = 100.0,
    this.isMuted = false,
    this.playbackRate = 1.0,
    this.loopMode = AudioLoopMode.all,
    this.shuffleEnabled = false,
    this.currentLyrics,
    this.lyricOffsetSec = 0.0,
    this.eqPreset = 'flat',
    this.eqBandGainsDb = AudioPlayerSettings.defaultEqGains,
    this.replayGainMode = 'no',
    this.sleepTimerRemaining,
    this.stopAfterCurrentTrack = false,
    this.audioQualityBadge,
    this.audioQualityDetails,
    this.isLosslessQuality = false,
    this.errorMessage,
  });

  final List<AudioQueueTrack> queue;
  final int currentIndex;
  final bool isPlaying;
  final bool isBuffering;
  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final double volume;
  final bool isMuted;
  final double playbackRate;
  final AudioLoopMode loopMode;
  final bool shuffleEnabled;
  final ParsedLyrics? currentLyrics;
  final double lyricOffsetSec;
  final String eqPreset;
  final List<double> eqBandGainsDb;
  final String replayGainMode;
  final Duration? sleepTimerRemaining;
  final bool stopAfterCurrentTrack;
  final String? audioQualityBadge;
  final String? audioQualityDetails;
  final bool isLosslessQuality;
  final String? errorMessage;

  AudioQueueTrack? get currentTrack =>
      (currentIndex >= 0 && currentIndex < queue.length)
          ? queue[currentIndex]
          : null;

  bool get hasActiveTrack => currentTrack != null;

  bool get hasNext =>
      queue.length > 1 &&
      (shuffleEnabled ||
          loopMode == AudioLoopMode.all ||
          currentIndex + 1 < queue.length);

  bool get hasPrevious =>
      queue.length > 1 &&
      (shuffleEnabled || loopMode == AudioLoopMode.all || currentIndex > 0);

  double get progressRatio {
    final durMs = duration.inMilliseconds;
    if (durMs <= 0) return 0.0;
    return (position.inMilliseconds / durMs).clamp(0.0, 1.0);
  }

  double get bufferedRatio {
    final durMs = duration.inMilliseconds;
    if (durMs <= 0) return 0.0;
    return (bufferedPosition.inMilliseconds / durMs).clamp(0.0, 1.0);
  }

  int get activeLyricIndex {
    if (currentLyrics == null) return -1;
    final shiftedMs =
        position.inMilliseconds + (lyricOffsetSec * 1000).round();
    return currentLyrics!.activeIndexAt(
      Duration(milliseconds: math.max(0, shiftedMs)),
    );
  }

  LrcLyricLine? get currentLyricLine {
    final idx = activeLyricIndex;
    if (currentLyrics == null || idx < 0 || idx >= currentLyrics!.lines.length) {
      return null;
    }
    return currentLyrics!.lines[idx];
  }

  AudioPlaybackState copyWith({
    List<AudioQueueTrack>? queue,
    int? currentIndex,
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    double? volume,
    bool? isMuted,
    double? playbackRate,
    AudioLoopMode? loopMode,
    bool? shuffleEnabled,
    Object? currentLyrics = _unsetObj,
    double? lyricOffsetSec,
    String? eqPreset,
    List<double>? eqBandGainsDb,
    String? replayGainMode,
    Object? sleepTimerRemaining = _unsetObj,
    bool? stopAfterCurrentTrack,
    Object? audioQualityBadge = _unsetObj,
    Object? audioQualityDetails = _unsetObj,
    bool? isLosslessQuality,
    Object? errorMessage = _unsetObj,
  }) {
    return AudioPlaybackState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      playbackRate: playbackRate ?? this.playbackRate,
      loopMode: loopMode ?? this.loopMode,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      currentLyrics: identical(currentLyrics, _unsetObj)
          ? this.currentLyrics
          : currentLyrics as ParsedLyrics?,
      lyricOffsetSec: lyricOffsetSec ?? this.lyricOffsetSec,
      eqPreset: eqPreset ?? this.eqPreset,
      eqBandGainsDb: eqBandGainsDb ?? this.eqBandGainsDb,
      replayGainMode: replayGainMode ?? this.replayGainMode,
      sleepTimerRemaining: identical(sleepTimerRemaining, _unsetObj)
          ? this.sleepTimerRemaining
          : sleepTimerRemaining as Duration?,
      stopAfterCurrentTrack:
          stopAfterCurrentTrack ?? this.stopAfterCurrentTrack,
      audioQualityBadge: identical(audioQualityBadge, _unsetObj)
          ? this.audioQualityBadge
          : audioQualityBadge as String?,
      audioQualityDetails: identical(audioQualityDetails, _unsetObj)
          ? this.audioQualityDetails
          : audioQualityDetails as String?,
      isLosslessQuality: isLosslessQuality ?? this.isLosslessQuality,
      errorMessage: identical(errorMessage, _unsetObj)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Global singleton audio / audiobook playback controller powered by `media_kit`
/// (`libmpv`) that keeps playback alive across all navigation tabs and powers
/// the persistent bottom mini-player bar, full Now Playing / `.lrc` lyrics
/// screen, queue drawer, sleep timer, and long-audio resume persistence.
class AudioPlaybackController extends Notifier<AudioPlaybackState> {
  Player? _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _progressTimer;
  Timer? _sleepTicker;
  final math.Random _rng = math.Random();
  double _lastNonZeroVolume = 100.0;
  bool _hydratedFromSettings = false;
  bool _volumeTouched = false;
  bool _rateTouched = false;
  bool _loopTouched = false;
  bool _shuffleTouched = false;
  bool _eqTouched = false;
  bool _replayGainTouched = false;
  Duration? _pendingInitialSeek;
  bool _handlingComplete = false;
  final _observation = PlaybackObservation();
  HealthRecorder _health() => ref.read(healthRecorderProvider);
  int _lyricLoadGeneration = 0;
  Future<void> _lyricLoadFuture = Future<void>.value();
  MediaActivityTracker? _activityTracker;
  int _activityPlaybackToken = 0;

  // Live audio quality metadata (combined from resolver hint + libmpv decoder).
  String? _currentResolvedQuality;
  bool _currentResolvedByLx = false;
  String? _currentMediaLocator;
  String? _liveAudioCodec;
  int? _liveSampleRate;
  String? _liveSampleFormat;
  double? _liveAudioBitrate;

  /// Formats a concise Sky-Glass quality pill label + full technical tooltip
  /// from online resolver tags, real-time decoder parameters, and path/URL hints.
  static ({String? badge, String? details, bool isLossless}) formatAudioQuality({
    String? resolvedQuality,
    bool resolvedByLx = false,
    String? mediaLocator,
    String? codec,
    int? sampleRate,
    String? sampleFormat,
    double? bitrateBps,
  }) {
    final qLow = (resolvedQuality ?? '').trim().toLowerCase();
    final codecClean = _normalizeCodecLabel(codec, mediaLocator);
    final kbps = (bitrateBps != null && bitrateBps > 0)
        ? (bitrateBps / 1000).round()
        : null;
    final sampleKhz = (sampleRate != null && sampleRate > 0)
        ? _formatSampleRateKhz(sampleRate)
        : null;

    final fmtLow = (sampleFormat ?? '').toLowerCase();
    final is24Bit = fmtLow.contains('24') ||
        fmtLow.contains('32') ||
        fmtLow.contains('s32') ||
        qLow == 'flac24bit' ||
        qLow == 'hires' ||
        qLow == 'master';
    final isLosslessCodec = const {
      'FLAC',
      'ALAC',
      'WAV',
      'APE',
      'DSD',
      'PCM',
      'WV',
    }.contains(codecClean);
    final isLossless = isLosslessCodec ||
        qLow == 'flac' ||
        qLow == 'flac24bit' ||
        qLow == 'hires' ||
        qLow == 'master' ||
        qLow == 'super' ||
        qLow == 'ape' ||
        qLow == 'wav' ||
        (kbps != null && kbps >= 650);
    final isHiRes = qLow == 'flac24bit' ||
        qLow == 'hires' ||
        qLow == 'master' ||
        (isLossless && ((sampleRate != null && sampleRate >= 88200) || is24Bit));

    String? coreLabel;
    if (isHiRes) {
      coreLabel = 'Hi-Res';
    } else if (isLossless) {
      coreLabel = (codecClean != null && isLosslessCodec) ? codecClean : 'FLAC';
    } else if (qLow == '320k' || qLow == 'high' || qLow == 'hq') {
      coreLabel = codecClean != null ? '$codecClean 320k' : 'HQ 320k';
    } else if (qLow == '192k') {
      coreLabel = codecClean != null ? '$codecClean 192k' : '192k';
    } else if (qLow == '128k' || qLow == 'standard' || qLow == 'low') {
      coreLabel = codecClean != null ? '$codecClean 128k' : '128k';
    } else if (kbps != null && kbps > 0) {
      final tier = kbps >= 280 ? '320k' : '${kbps}k';
      coreLabel = codecClean != null ? '$codecClean $tier' : tier;
    } else if (codecClean != null) {
      coreLabel = codecClean;
    }

    final badge = coreLabel == null
        ? null
        : (resolvedByLx ? 'LX · $coreLabel' : coreLabel);

    final detailParts = <String>[
      ?codecClean,
      ?sampleKhz,
      if (kbps != null && kbps > 0) '$kbps kbps',
      if (qLow.isNotEmpty &&
          (codecClean == null || !qLow.contains(codecClean.toLowerCase())))
        qLow.toUpperCase(),
      if (resolvedByLx) 'LX',
    ];
    final details = detailParts.isEmpty ? badge : detailParts.join(' · ');
    return (badge: badge, details: details, isLossless: isLossless);
  }

  static String? _normalizeCodecLabel(String? rawCodec, String? locator) {
    final c = (rawCodec ?? '').trim().toLowerCase();
    if (c.isNotEmpty) {
      if (c.contains('flac')) return 'FLAC';
      if (c.contains('alac')) return 'ALAC';
      if (c.contains('ape')) return 'APE';
      if (c.contains('dsd')) return 'DSD';
      if (c.contains('pcm')) return 'WAV';
      if (c.contains('wavpack')) return 'WV';
      if (c.contains('opus')) return 'OPUS';
      if (c.contains('vorbis')) return 'OGG';
      if (c.contains('aac')) return 'AAC';
      if (c.contains('mp3') || c.contains('mpeg')) return 'MP3';
      if (c.contains('wma')) return 'WMA';
    }
    final loc = (locator ?? '').trim().toLowerCase();
    if (loc.isNotEmpty) {
      final cleanPath = loc.split('?').first.split('#').first;
      if (cleanPath.endsWith('.flac')) return 'FLAC';
      if (cleanPath.endsWith('.alac')) return 'ALAC';
      if (cleanPath.endsWith('.wav')) return 'WAV';
      if (cleanPath.endsWith('.ape')) return 'APE';
      if (cleanPath.endsWith('.dsf') || cleanPath.endsWith('.dff')) return 'DSD';
      if (cleanPath.endsWith('.m4a') || cleanPath.endsWith('.aac')) return 'AAC';
      if (cleanPath.endsWith('.opus')) return 'OPUS';
      if (cleanPath.endsWith('.ogg')) return 'OGG';
      if (cleanPath.endsWith('.mp3')) return 'MP3';
      if (cleanPath.endsWith('.wma')) return 'WMA';
    }
    return null;
  }

  static String _formatSampleRateKhz(int hz) {
    final khz = hz / 1000.0;
    if ((khz - khz.roundToDouble()).abs() < 0.05) {
      return '${khz.round()} kHz';
    }
    return '${khz.toStringAsFixed(1)} kHz';
  }

  void _syncAudioQualityState() {
    final formatted = formatAudioQuality(
      resolvedQuality: _currentResolvedQuality,
      resolvedByLx: _currentResolvedByLx,
      mediaLocator: _currentMediaLocator,
      codec: _liveAudioCodec,
      sampleRate: _liveSampleRate,
      sampleFormat: _liveSampleFormat,
      bitrateBps: _liveAudioBitrate,
    );
    if (state.audioQualityBadge != formatted.badge ||
        state.audioQualityDetails != formatted.details ||
        state.isLosslessQuality != formatted.isLossless) {
      state = state.copyWith(
        audioQualityBadge: formatted.badge,
        audioQualityDetails: formatted.details,
        isLosslessQuality: formatted.isLossless,
      );
    }
  }

  bool get _isWidgetTest {
    try {
      return WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return true;
    }
  }

  AudioPlayerSettings get _audioSettings =>
      ref.read(appSettingsProvider).asData?.value.audioPlayerSettings ??
      const AudioPlayerSettings();

  @override
  AudioPlaybackState build() {
    final loadedInitial = ref.read(appSettingsProvider).asData?.value.audioPlayerSettings;
    final init = loadedInitial ?? const AudioPlayerSettings();
    _hydratedFromSettings = loadedInitial != null;
    _lastNonZeroVolume = init.volume > 0 ? init.volume : 100.0;
    ref.listen<AsyncValue<AppSettings>>(
      appSettingsProvider,
      (_, next) {
        final loaded = next.asData?.value.audioPlayerSettings;
        if (loaded == null || _hydratedFromSettings) return;
        _hydratedFromSettings = true;
        final nextVol =
            _volumeTouched ? state.volume : loaded.volume.clamp(0.0, 100.0);
        final nextMuted =
            _volumeTouched ? state.isMuted : nextVol <= 0.01;
        final nextRate = _rateTouched
            ? state.playbackRate
            : loaded.defaultPlaybackRate;
        final nextLoop = _loopTouched ? state.loopMode : loaded.loopMode;
        final nextShuffle =
            _shuffleTouched ? state.shuffleEnabled : loaded.shuffleEnabled;
        final nextEqPreset =
            _eqTouched ? state.eqPreset : loaded.eqPreset;
        final nextEqGains =
            _eqTouched ? state.eqBandGainsDb : loaded.eqBandGainsDb;
        final nextReplayGain =
            _replayGainTouched ? state.replayGainMode : loaded.replayGainMode;
        if (!_volumeTouched && nextVol > 0) {
          _lastNonZeroVolume = nextVol;
        }
        state = state.copyWith(
          volume: nextVol,
          isMuted: nextMuted,
          playbackRate: nextRate,
          loopMode: nextLoop,
          shuffleEnabled: nextShuffle,
          eqPreset: nextEqPreset,
          eqBandGainsDb: nextEqGains,
          replayGainMode: nextReplayGain,
        );
        if (!_volumeTouched && _player != null) {
          unawaited(_player!.setVolume(nextMuted ? 0.0 : nextVol));
        }
        if (!_rateTouched && _player != null) {
          unawaited(_player!.setRate(nextRate));
        }
        if ((!_eqTouched || !_replayGainTouched) && _player != null) {
          unawaited(_applyAudioFiltersToNative());
        }
      },
    );
    _activityTracker = ref.read(mediaActivityTrackerProvider);
    listenSelf((prev, next) {
      final tracker = _activityTracker;
      if (tracker == null) return;
      final active = next.isPlaying && next.hasActiveTrack && !next.isBuffering;
      if (active && _activityPlaybackToken == 0) {
        _activityPlaybackToken = tracker.startPlaybackSession(MediaType.audio);
      } else if (!active && _activityPlaybackToken != 0) {
        tracker.endSession(_activityPlaybackToken);
        _activityPlaybackToken = 0;
      }
    });
    ref.onDispose(_disposeResources);
    return AudioPlaybackState(
      volume: init.volume,
      isMuted: init.volume <= 0.01,
      playbackRate: init.defaultPlaybackRate,
      loopMode: init.loopMode,
      shuffleEnabled: init.shuffleEnabled,
      eqPreset: init.eqPreset,
      eqBandGainsDb: init.eqBandGainsDb,
      replayGainMode: init.replayGainMode,
    );
  }

  void _disposeResources() {
    if (_activityPlaybackToken != 0) {
      _activityTracker?.endSession(_activityPlaybackToken);
      _activityPlaybackToken = 0;
    }
    _progressTimer?.cancel();
    _sleepTicker?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    unawaited(_player?.dispose());
    _player = null;
  }

  void _ensurePlayerInitialized() {
    if (_isWidgetTest || _player != null) return;
    final player = Player(
      configuration: const PlayerConfiguration(
        title: 'MediaNook Audio',
        vo: 'null', // Audio-only pipeline: zero GPU video output overhead.
      ),
    );
    _player = player;
    unawaited(player.setVolume(state.isMuted ? 0.0 : state.volume));
    unawaited(player.setRate(state.playbackRate));
    if (player.platform case final NativePlayer native) {
      unawaited(native.setProperty('vid', 'no'));
      unawaited(native.setProperty('cache-on-disk', 'no'));
      unawaited(native.setProperty('network-timeout', '20'));
      unawaited(native.setProperty('tls-verify', 'no'));
      unawaited(
        native.setProperty(
          'user-agent',
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36',
        ),
      );
      unawaited(_applyAudioFiltersToNative());
    }
    _subs.addAll([
      player.stream.error.listen((err) {
        final msg = err.trim();
        if (msg.isEmpty) return;
        final low = msg.toLowerCase();
        // Ignore harmless libmpv informational messages while surfacing true
        // open/decode/network failures so audiobooks never fail silently.
        final isFatal = low.contains('failed to open') ||
            low.contains('failed to recognize file format') ||
            low.contains('error opening') ||
            low.contains('no audio') ||
            low.contains('could not open') ||
            low.contains('403') ||
            low.contains('404') ||
            low.contains('timeout') ||
            low.contains('invalid data');
        if (!isFatal) return;
        _observation.finish(false, _health);
        String detail = msg;
        final proxyUrl = _activeProxyUrl;
        if (proxyUrl != null) {
          try {
            final upstreamErr = ref
                .read(hlsStreamProxyServiceProvider)
                .getLastErrorForProxyUrl(proxyUrl);
            if (upstreamErr != null && upstreamErr.trim().isNotEmpty) {
              detail = upstreamErr.trim();
            }
          } catch (_) {}
        }
        state = state.copyWith(
          isPlaying: false,
          isBuffering: false,
          errorMessage: '音频播放失败：$detail',
        );
      }),
      player.stream.playing.listen((playing) {
        state = state.copyWith(isPlaying: playing);
        if (!playing) {
          unawaited(_persistCurrentProgress());
        }
      }),
      player.stream.buffering.listen((buf) {
        if (state.isBuffering != buf) {
          state = state.copyWith(isBuffering: buf);
        }
      }),
      player.stream.buffer.listen((buffered) {
        if (state.bufferedPosition != buffered) {
          state = state.copyWith(bufferedPosition: buffered);
        }
      }),
      player.stream.audioParams.listen((params) {
        if (params.sampleRate != _liveSampleRate ||
            params.format != _liveSampleFormat) {
          _liveSampleRate = params.sampleRate;
          _liveSampleFormat = params.format;
          _syncAudioQualityState();
        }
      }),
      player.stream.audioBitrate.listen((bitrate) {
        if (bitrate != null && bitrate > 0 && bitrate != _liveAudioBitrate) {
          _liveAudioBitrate = bitrate;
          _syncAudioQualityState();
        }
      }),
      player.stream.track.listen((track) {
        final codec = track.audio.codec;
        if (codec != null && codec.isNotEmpty && codec != _liveAudioCodec) {
          _liveAudioCodec = codec;
          _syncAudioQualityState();
        }
      }),
      player.stream.position.listen((pos) {
        _observation.position(pos, _health);
        state = state.copyWith(position: pos);
      }),
      player.stream.duration.listen((dur) {
        state = state.copyWith(duration: dur);
        final pending = _pendingInitialSeek;
        if (pending != null && dur > Duration.zero) {
          _pendingInitialSeek = null;
          if (pending.inMilliseconds < dur.inMilliseconds * 0.96) {
            unawaited(player.seek(pending));
            state = state.copyWith(position: pending);
          }
        }
      }),
      player.stream.completed.listen((completed) {
        if (completed && !_handlingComplete) {
          unawaited(_onTrackCompleted());
        }
      }),
    ]);

    _progressTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (state.isPlaying) {
          unawaited(_persistCurrentProgress());
        }
      },
    );
  }

  /// Extracts a saved resume timestamp from [progress] if it matches
  /// [chapterUuid] (or standalone track) and falls within `[5s, 95%]`.
  static Duration? extractResumePosition(
    ReadingProgress? progress, {
    String? chapterUuid,
  }) {
    if (progress == null || progress.locatorJson == null) return null;
    if (chapterUuid != null &&
        progress.chapterUuid != null &&
        progress.chapterUuid != chapterUuid) {
      return null;
    }
    try {
      final map = jsonDecode(progress.locatorJson!) as Map<String, dynamic>;
      final posMs = (map['positionMs'] as num?)?.toInt() ?? 0;
      final durMs = (map['durationMs'] as num?)?.toInt() ?? 0;
      if (posMs < 5000) return null;
      if (durMs > 0 && posMs > durMs * 0.95) return null;
      return Duration(milliseconds: posMs);
    } catch (_) {
      return null;
    }
  }

  /// Builds queue tracks for a [MediaItemWithProgress] (either single track or
  /// multi-track album/audiobook) from its chapters.
  static List<AudioQueueTrack> buildTracksForItem(
    MediaItemWithProgress entry,
    List<MediaChapter> chapters,
  ) {
    final item = entry.item;
    final isAlbum =
        item.subType == MediaSubType.audioAlbum && chapters.isNotEmpty;
    if (isAlbum) {
      return [
        for (var i = 0; i < chapters.length; i++)
          AudioQueueTrack(
            mediaItemUuid: item.uuid,
            chapterUuid: chapters[i].uuid,
            sourceRootPath: entry.sourceRootPath,
            relativePath: chapters[i].relativePath,
            title: chapters[i].title,
            artist: (chapters[i].summary != null &&
                    chapters[i].summary!.trim().isNotEmpty)
                ? chapters[i].summary!.trim()
                : item.author,
            albumTitle: item.title,
            coverCacheKey: chapters[i].coverCacheKey ?? item.coverCacheKey,
            durationSec: chapters[i].pageCount > 0 ? chapters[i].pageCount : null,
            trackNumber: chapters[i].episodeNumber ?? (i + 1),
            discNumber: chapters[i].seasonNumber,
            isLongAudio: true,
          ),
      ];
    }

    final singleChapter = chapters.isNotEmpty ? chapters.first : null;
    final durSec = item.unitCount > 0
        ? item.unitCount
        : (singleChapter != null && singleChapter.pageCount > 0
            ? singleChapter.pageCount
            : null);
    return [
      AudioQueueTrack(
        mediaItemUuid: item.uuid,
        chapterUuid: singleChapter?.uuid,
        sourceRootPath: entry.sourceRootPath,
        relativePath: singleChapter?.relativePath ?? item.relativePath,
        title: item.title,
        artist: item.author,
        albumTitle: item.originalTitle,
        coverCacheKey: item.coverCacheKey,
        durationSec: durSec,
        trackNumber: singleChapter?.episodeNumber,
        discNumber: singleChapter?.seasonNumber,
        isLongAudio: (durSec ?? 0) >= 600,
      ),
    ];
  }

  Future<List<MediaChapter>> _resolveChaptersForEntry(
    MediaItemWithProgress entry,
  ) async {
    var chapters = await ref
        .read(mediaLibraryRepositoryProvider)
        .getChaptersForItem(entry.item.uuid);
    // Defensive fallback: if an audiobook/album directory has no indexed
    // chapters in DB yet, scan its folder entries on the fly so playback works
    // instead of attempting to open a directory path in libmpv.
    if (chapters.isEmpty &&
        entry.item.subType == MediaSubType.audioAlbum &&
        entry.sourceRootPath.trim().isNotEmpty &&
        !_isWidgetTest) {
      try {
        final fs = ref.read(mediaFileSourceProvider);
        final listed = await fs.listDirectory(
          entry.sourceRootPath,
          entry.item.relativePath,
          recursive: true,
        );
        final audioFiles = sortedNaturally(
          listed.where(
            (e) =>
                !e.isDirectory &&
                MediaConstants.isAudioExtension(p.extension(e.name)),
          ),
          (e) => e.relativePath,
        );
        if (audioFiles.isNotEmpty) {
          chapters = [
            for (var i = 0; i < audioFiles.length; i++)
              MediaChapter(
                uuid: '${entry.item.uuid}::fallback::$i',
                mediaItemUuid: entry.item.uuid,
                title: p.basenameWithoutExtension(audioFiles[i].name),
                relativePath: audioFiles[i].relativePath,
                containerType: ChapterContainerType.audioFile,
                sortIndex: i,
                pageCount: 0,
                fileSize: audioFiles[i].size,
                fileModifiedAt: audioFiles[i].modifiedAt,
                episodeNumber: i + 1,
                createdAt: audioFiles[i].modifiedAt,
                updatedAt: audioFiles[i].modifiedAt,
              ),
          ];
        }
      } catch (_) {}
    }
    return chapters;
  }

  /// Opens and plays a [MediaItemWithProgress] (single audio or album/audiobook).
  Future<void> playItem(
    MediaItemWithProgress entry, {
    int? startChapterIndex,
    bool forceResume = false,
    bool shuffle = false,
  }) async {
    final chapters = await _resolveChaptersForEntry(entry);
    final tracks = buildTracksForItem(entry, chapters);
    if (tracks.isEmpty) return;

    var startIdx = startChapterIndex ?? 0;
    Duration? resumePos;
    final settings = _audioSettings;
    if (settings.rememberPlaybackProgress &&
        (startChapterIndex == null || forceResume)) {
      final saved = await ref
          .read(readingProgressRepositoryProvider)
          .getProgress(entry.item.uuid);
      if (saved != null) {
        if (startChapterIndex == null && saved.chapterUuid != null) {
          final savedIdx =
              tracks.indexWhere((t) => t.chapterUuid == saved.chapterUuid);
          if (savedIdx >= 0) startIdx = savedIdx;
        }
        final target = tracks[startIdx.clamp(0, tracks.length - 1)];
        final qualifiesForAutoResume = forceResume ||
            target.isLongAudio ||
            (target.durationSec ?? 0) >= settings.autoResumeMinDurationSec;
        if (qualifiesForAutoResume) {
          resumePos = extractResumePosition(
            saved,
            chapterUuid: target.chapterUuid,
          );
        }
      }
    }

    if (shuffle && tracks.length > 1) {
      state = state.copyWith(shuffleEnabled: true);
      startIdx = _rng.nextInt(tracks.length);
      resumePos = null;
    }

    await playTrackList(
      tracks,
      initialIndex: startIdx,
      initialPosition: resumePos,
      autoResume: false,
    );
  }

  /// Flattens and queues all tracks across multiple local audio [entries]
  /// (both standalone tracks and multi-track albums/audiobooks) and immediately
  /// starts playback from the beginning (or a random track when [shuffle] is
  /// true). Returns the total number of queued tracks.
  Future<int> playItems(
    List<MediaItemWithProgress> entries, {
    bool shuffle = false,
  }) async {
    if (entries.isEmpty) return 0;
    final seenUuids = <String>{};
    final allTracks = <AudioQueueTrack>[];
    for (final entry in entries) {
      if (!seenUuids.add(entry.item.uuid)) continue;
      final chapters = await _resolveChaptersForEntry(entry);
      allTracks.addAll(buildTracksForItem(entry, chapters));
    }
    if (allTracks.isEmpty) return 0;

    var startIdx = 0;
    if (shuffle && allTracks.length > 1) {
      state = state.copyWith(shuffleEnabled: true);
      startIdx = _rng.nextInt(allTracks.length);
    }

    await playTrackList(
      allTracks,
      initialIndex: startIdx,
      autoResume: false,
    );
    return allTracks.length;
  }

  /// Replaces the playback queue with [tracks] and starts playing [initialIndex].
  Future<void> playTrackList(
    List<AudioQueueTrack> tracks, {
    int initialIndex = 0,
    Duration? initialPosition,
    bool autoResume = true,
  }) async {
    if (tracks.isEmpty) return;
    if (state.hasActiveTrack) {
      await _persistCurrentProgress();
    }
    var safeIdx = initialIndex.clamp(0, tracks.length - 1);
    var resolvedPos = initialPosition;

    if (resolvedPos == null && autoResume) {
      final settings = _audioSettings;
      final target = tracks[safeIdx];
      final qualifies = target.isLongAudio ||
          (target.durationSec ?? 0) >= settings.autoResumeMinDurationSec ||
          target.isOnline;
      if (settings.rememberPlaybackProgress && qualifies) {
        if (target.isOnline) {
          final sourceUuid = target.onlineSourceUuid ?? '';
          final workKey = (target.onlineWorkKey ?? '').trim();
          if (sourceUuid.isNotEmpty && workKey.isNotEmpty) {
            final saved = await ref
                .read(onlineReadingProgressRepositoryProvider)
                .getProgress(sourceUuid: sourceUuid, workKey: workKey);
            if (saved != null) {
              // Honor the caller's initialIndex (e.g. a tapped track). Only
              // restore the timestamp when it belongs to that same track.
              final starting = tracks[safeIdx];
              final sameTrack =
                  (starting.onlineChapterUrl ?? '') == saved.chapterKey ||
                  starting.title == saved.chapterTitle;
              if (sameTrack && saved.positionMs > 0) {
                resolvedPos = Duration(milliseconds: saved.positionMs);
              }
            }
          }
        } else {
          final saved = await ref
              .read(readingProgressRepositoryProvider)
              .getProgress(target.mediaItemUuid);
          resolvedPos = extractResumePosition(
            saved,
            chapterUuid: target.chapterUuid,
          );
        }
      }
    }

    state = state.copyWith(
      queue: List<AudioQueueTrack>.unmodifiable(tracks),
      currentIndex: safeIdx,
    );
    await _loadCurrentTrack(initialPosition: resolvedPos);
  }

  /// Appends [tracks] to the active queue (or inserts immediately after current
  /// track when [playNext] is true). Starts playback immediately if queue is empty.
  Future<void> enqueueTracks(
    List<AudioQueueTrack> tracks, {
    bool playNext = false,
  }) async {
    if (tracks.isEmpty) return;
    if (!state.hasActiveTrack) {
      await playTrackList(tracks);
      return;
    }
    final nextQueue = List<AudioQueueTrack>.of(state.queue);
    if (playNext) {
      final insertAt = (state.currentIndex + 1).clamp(0, nextQueue.length);
      nextQueue.insertAll(insertAt, tracks);
    } else {
      nextQueue.addAll(tracks);
    }
    state = state.copyWith(queue: List<AudioQueueTrack>.unmodifiable(nextQueue));
  }

  Future<void> _loadCurrentTrack({Duration? initialPosition}) async {
    final track = state.currentTrack;
    if (track == null) return;
    _handlingComplete = false;
    _pendingInitialSeek = initialPosition;

    final gen = ++_lyricLoadGeneration;
    _observation.begin(null);
    _currentResolvedQuality = null;
    _currentResolvedByLx = false;
    _activeProxyUrl = null;
    _currentMediaLocator = track.isOnline ? track.streamUrl : track.relativePath;
    _liveAudioCodec = null;
    _liveSampleRate = null;
    _liveSampleFormat = null;
    _liveAudioBitrate = null;
    final initialQuality = track.isOnline
        ? (badge: null, details: null, isLossless: false)
        : formatAudioQuality(mediaLocator: track.relativePath);
    final estimatedDur = (track.durationSec != null && track.durationSec! > 0)
        ? Duration(seconds: track.durationSec!)
        : Duration.zero;
    state = state.copyWith(
      position: initialPosition ?? Duration.zero,
      duration: estimatedDur,
      bufferedPosition: Duration.zero,
      isPlaying: true,
      isBuffering: track.isOnline,
      currentLyrics: null,
      lyricOffsetSec: 0.0,
      audioQualityBadge: initialQuality.badge,
      audioQualityDetails: initialQuality.details,
      isLosslessQuality: initialQuality.isLossless,
      errorMessage: null,
    );

    if (track.isOnline) {
      await _loadOnlineTrack(track, gen);
      return;
    }

    unawaited(
      ref
          .read(mediaLibraryRepositoryProvider)
          .touchLastOpened(track.mediaItemUuid, DateTime.now()),
    );

    final nativePath = ref
        .read(mediaFileSourceProvider)
        .resolveNativePath(track.sourceRootPath, track.relativePath);

    // Load sidecar `.lrc` or embedded lyrics asynchronously.
    _lyricLoadFuture = _loadLyricsFor(nativePath, gen);
    unawaited(_lyricLoadFuture);

    if (!_isWidgetTest) {
      // Verify the resolved local audio target actually exists and is a file
      // (catches moved/disconnected drives or folder paths clearly).
      if (track.sourceRootPath.trim().isNotEmpty) {
        try {
          final st = await ref
              .read(mediaFileSourceProvider)
              .stat(track.sourceRootPath, track.relativePath);
          if (gen != _lyricLoadGeneration) return;
          if (!st.exists) {
            state = state.copyWith(
              isPlaying: false,
              isBuffering: false,
              errorMessage: '本地音频文件不存在或路径已变更，请重新扫描媒体源',
            );
            return;
          }
          if (st.isDirectory) {
            state = state.copyWith(
              isPlaying: false,
              isBuffering: false,
              errorMessage: '目标路径为文件夹而非音频文件，请重新扫描该有声书目录',
            );
            return;
          }
        } catch (_) {}
      }
      try {
        _ensurePlayerInitialized();
        final player = _player;
        if (player != null) {
          if (player.platform case final NativePlayer native) {
            await native.setProperty('http-proxy', '');
          }
          await player.setVolume(state.isMuted ? 0.0 : state.volume);
          await player.setRate(state.playbackRate);
          await player.open(Media(nativePath), play: true);
          await player.setRate(state.playbackRate);
          await player.setVolume(state.isMuted ? 0.0 : state.volume);
        }
      } catch (e) {
        if (gen != _lyricLoadGeneration) return;
        state = state.copyWith(
          isPlaying: false,
          isBuffering: false,
          errorMessage: '本地音频打开失败：$e',
        );
      }
    }
  }

  static Map<String, String> _sanitizeHttpHeaders(Map<String, String> raw) {
    final cleaned = <String, String>{};
    raw.forEach((k, v) {
      final ck = k.replaceAll(RegExp(r'[\r\n]'), '').trim();
      final cv = v.replaceAll(RegExp(r'[\r\n]'), '').trim();
      if (ck.isNotEmpty && cv.isNotEmpty) {
        cleaned[ck] = cv;
      }
    });
    if (!cleaned.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      cleaned['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';
    }
    if (!cleaned.keys.any((k) => k.toLowerCase() == 'accept')) {
      cleaned['Accept'] = '*/*';
    }
    return cleaned;
  }

  Future<void> _loadOnlineTrack(AudioQueueTrack track, int generation) async {
    final settings = ref.read(appSettingsProvider).asData?.value;
    final httpProxy = settings?.videoScraperSettings.httpProxy;
    final onlineCfg =
        settings?.onlineSourceSettings ?? const OnlineSourceSettings();
    final preferredQuality = onlineCfg.preferredAudioQuality;
    final followSystemProxy = onlineCfg.followSystemProxy;

    var resolvedUrl = track.streamUrl?.trim() ?? '';
    var resolvedHeaders = Map<String, String>.from(track.httpHeaders);
    String? lyricsTextOrUrl;
    String? resolvedQuality;
    var resolvedByLx = false;
    var isHlsStream = false;
    var isLocalCachedFile = false;
    OnlineRuleSource? primarySource;
    Object? primaryError;

    if (track.onlineSourceUuid != null &&
        track.onlineSourceUuid!.isNotEmpty &&
        track.onlineChapterUrl != null &&
        track.onlineChapterUrl!.isNotEmpty) {
      try {
        final offlineHit = await ref
            .read(onlineOfflineCacheServiceProvider)
            .readCachedMediaStream(
              sourceUuid: track.onlineSourceUuid!,
              chapterUrl: track.onlineChapterUrl!,
              mediaType: MediaType.audio,
            );
        if (generation != _lyricLoadGeneration) return;
        if (offlineHit != null && offlineHit.localPath.isNotEmpty) {
          resolvedUrl = offlineHit.localPath;
          resolvedHeaders = const {};
          lyricsTextOrUrl = offlineHit.lyrics;
          isHlsStream = offlineHit.isHlsPlaylist;
          isLocalCachedFile = true;
        }
      } catch (_) {}

      if (!isLocalCachedFile && resolvedUrl.isNotEmpty &&
          track.offlineTotalChapters == null) {
        _observation.begin(track.onlineSourceUuid);
      }
      if (resolvedUrl.isEmpty && track.offlineTotalChapters == null) {
        try {
          primarySource = await ref
              .read(onlineSourceRepositoryProvider)
              .getByUuid(track.onlineSourceUuid!);
          if (generation != _lyricLoadGeneration) return;
          if (primarySource != null && primarySource.enabled) {
            _observation.begin(primarySource.uuid);
            final stream = await ref
                .read(onlineSourceServiceProvider)
                .resolveStream(
                  source: primarySource,
                  chapter: OnlineChapter(
                    index: track.trackNumber ?? 0,
                    title: track.title,
                    url: track.onlineChapterUrl!,
                  ),
                  preferredAudioQuality: preferredQuality,
                  httpProxy: httpProxy,
                );
            if (generation != _lyricLoadGeneration) return;
            resolvedUrl = stream.streamUrl;
            resolvedHeaders = {...resolvedHeaders, ...stream.headers};
            lyricsTextOrUrl = stream.lyricsTextOrUrl;
            resolvedQuality = stream.resolvedQuality;
            resolvedByLx = stream.resolvedByLx;
            isHlsStream = stream.isHlsStream;
          }
        } catch (e) {
          if (generation != _lyricLoadGeneration) return;
          primaryError = e;
        }
      }

      // Cross-source LX Music (.js) lossless upgrade & playback fallback.
      final canUseLx =
          onlineCfg.enableLxMusicResolver &&
          onlineCfg.enableJsSandbox &&
          primarySource != null &&
          primarySource.enabled &&
          (primarySource.engineType == OnlineSourceEngineType.musicFree ||
              primarySource.engineType == OnlineSourceEngineType.rule);
      final wantsLosslessUpgrade =
          preferredQuality == OnlineAudioQuality.flac ||
              preferredQuality == OnlineAudioQuality.flac24bit;
      if (canUseLx && (resolvedUrl.isEmpty || wantsLosslessUpgrade)) {
        String? resolvedBy;
        final lxStream = await _tryResolveWithLxMusic(
          primarySource: primarySource,
          track: track,
          preferredQuality: preferredQuality,
          httpProxy: httpProxy,
          generation: generation,
          onResolved: (uuid) => resolvedBy = uuid,
        );
        if (generation != _lyricLoadGeneration) return;
        if (lxStream != null && lxStream.streamUrl.trim().isNotEmpty) {
          if (resolvedUrl.isEmpty) _observation.finish(false, _health);
          _observation.begin(resolvedBy);
          resolvedUrl = lxStream.streamUrl.trim();
          resolvedHeaders = {...resolvedHeaders, ...lxStream.headers};
          resolvedQuality = lxStream.resolvedQuality ?? resolvedQuality;
          resolvedByLx = true;
          isHlsStream = lxStream.isHlsStream;
          if (lyricsTextOrUrl == null || lyricsTextOrUrl.trim().isEmpty) {
            lyricsTextOrUrl = lxStream.lyricsTextOrUrl;
          }
          primaryError = null;
        }
      }
    }

    if (generation != _lyricLoadGeneration) return;
    if (resolvedUrl.isEmpty) {
      _observation.finish(false, _health);
      state = state.copyWith(
        isPlaying: false,
        isBuffering: false,
        errorMessage: primaryError != null
            ? '在线音频解析失败：$primaryError'
            : '未解析到可播放的在线音频流地址',
      );
      return;
    }
    _lastResolvedOnlineStreamUrl = resolvedUrl;
    _currentResolvedQuality = resolvedQuality;
    _currentResolvedByLx = resolvedByLx;
    _currentMediaLocator = resolvedUrl;
    _syncAudioQualityState();

    final cleanHeaders = isLocalCachedFile
        ? const <String, String>{}
        : _sanitizeHttpHeaders(resolvedHeaders);

    if (lyricsTextOrUrl != null &&
        lyricsTextOrUrl.trim().isNotEmpty &&
        (track.offlineTotalChapters == null ||
            !lyricsTextOrUrl.trim().startsWith(RegExp(r'https?://')))) {
      _lyricLoadFuture = _loadOnlineLyrics(
        lyricsTextOrUrl.trim(),
        cleanHeaders,
        httpProxy,
        generation,
      );
      unawaited(_lyricLoadFuture);
    }

    if (_isWidgetTest) {
      state = state.copyWith(isBuffering: false);
      return;
    }

    try {
      var playbackUrl = resolvedUrl;
      var playbackHeaders = cleanHeaders;
      String? directProxy;

      if (!isLocalCachedFile &&
          (playbackUrl.startsWith('http://') ||
              playbackUrl.startsWith('https://'))) {
        try {
          final proxySvc = ref.read(hlsStreamProxyServiceProvider);
          if (isHlsStream || proxySvc.isHlsUrl(playbackUrl)) {
            playbackUrl = await proxySvc.registerHlsStream(
              upstreamUrl: playbackUrl,
              headers: cleanHeaders,
              manualProxy: httpProxy,
              followSystemProxy: followSystemProxy,
            );
            if (generation != _lyricLoadGeneration) return;
            _activeProxyUrl = playbackUrl;
            playbackHeaders = const {};
          } else {
            directProxy = proxySvc.resolveDirectProxyUrl(
              targetUrl: playbackUrl,
              manualProxy: httpProxy,
              followSystemProxy: followSystemProxy,
            );
          }
        } catch (_) {}
      }

      _ensurePlayerInitialized();
      final player = _player;
      if (player != null) {
        if (player.platform case final NativePlayer native) {
          await native.setProperty('http-proxy', directProxy ?? '');
        }
        await player.setVolume(state.isMuted ? 0.0 : state.volume);
        await player.setRate(state.playbackRate);
        _observation.opening();
        await player.open(
          Media(playbackUrl, httpHeaders: playbackHeaders),
          play: true,
        );
        await player.setRate(state.playbackRate);
        await player.setVolume(state.isMuted ? 0.0 : state.volume);
      }
      if (generation == _lyricLoadGeneration) {
        state = state.copyWith(isBuffering: false);
      }
    } catch (e) {
      if (generation != _lyricLoadGeneration) return;
      _observation.finish(false, _health);
      state = state.copyWith(
        isPlaying: false,
        isBuffering: false,
        errorMessage: '在线音频打开失败：$e',
      );
    }
  }

  String? _activeProxyUrl;
  String? _lastResolvedOnlineStreamUrl;

  /// Latest resolved online audio stream URL (exposed for tests & diagnostics).
  String? get lastResolvedOnlineStreamUrl => _lastResolvedOnlineStreamUrl;

  /// Re-resolves the active online audio track at [targetQuality] and seamlessly
  /// seeks back to the current playback position without dropping queue state.
  ///
  /// When [persistDefault] is true, [targetQuality] is also saved into
  /// `OnlineSourceSettings.preferredAudioQuality` for subsequent tracks.
  Future<({
    bool switched,
    bool singleFixedRate,
    String? resolvedBadge,
    String? error,
  })> switchOnlineAudioQuality(
    OnlineAudioQuality targetQuality, {
    bool persistDefault = true,
  }) async {
    final track = state.currentTrack;
    if (track == null || !track.isOnline) {
      return (
        switched: false,
        singleFixedRate: false,
        resolvedBadge: state.audioQualityBadge,
        error: null,
      );
    }

    final settings = ref.read(appSettingsProvider).asData?.value;
    final onlineCfg =
        settings?.onlineSourceSettings ?? const OnlineSourceSettings();
    final httpProxy = settings?.videoScraperSettings.httpProxy;
    final followSystemProxy = onlineCfg.followSystemProxy;

    if (persistDefault && onlineCfg.preferredAudioQuality != targetQuality) {
      unawaited(
        ref.read(appSettingsProvider.notifier).updateOnlineSourceSettings(
              onlineCfg.copyWith(preferredAudioQuality: targetQuality),
            ),
      );
    }

    final sourceUuid = track.onlineSourceUuid?.trim() ?? '';
    final chapterUrl = track.onlineChapterUrl?.trim() ?? '';
    if (track.offlineTotalChapters != null ||
        sourceUuid.isEmpty ||
        chapterUrl.isEmpty) {
      return (
        switched: false,
        singleFixedRate: true,
        resolvedBadge: state.audioQualityBadge,
        error: null,
      );
    }

    final savedPos = state.position;
    final wasPlaying = state.isPlaying;
    final prevUrl = _lastResolvedOnlineStreamUrl;
    final gen = ++_lyricLoadGeneration;
    _observation.begin(null);

    String resolvedUrl = '';
    var resolvedHeaders = Map<String, String>.from(track.httpHeaders);
    String? resolvedQuality;
    var resolvedByLx = false;
    var isHlsStream = false;
    OnlineRuleSource? primarySource;
    Object? resolveErr;

    try {
      primarySource = await ref
          .read(onlineSourceRepositoryProvider)
          .getByUuid(sourceUuid);
      if (gen != _lyricLoadGeneration) {
        return (
          switched: false,
          singleFixedRate: false,
          resolvedBadge: state.audioQualityBadge,
          error: null,
        );
      }
      if (primarySource != null && primarySource.enabled) {
        final stream = await ref
            .read(onlineSourceServiceProvider)
            .resolveStream(
              source: primarySource,
              chapter: OnlineChapter(
                index: track.trackNumber ?? 0,
                title: track.title,
                url: chapterUrl,
              ),
              preferredAudioQuality: targetQuality,
              httpProxy: httpProxy,
            );
        if (gen != _lyricLoadGeneration) {
          return (
            switched: false,
            singleFixedRate: false,
            resolvedBadge: state.audioQualityBadge,
            error: null,
          );
        }
        resolvedUrl = stream.streamUrl.trim();
        resolvedHeaders = {...resolvedHeaders, ...stream.headers};
        resolvedQuality = stream.resolvedQuality;
        resolvedByLx = stream.resolvedByLx;
        isHlsStream = stream.isHlsStream;
      }
    } catch (e) {
      resolveErr = e;
    }

    final canUseLx =
        onlineCfg.enableLxMusicResolver &&
        onlineCfg.enableJsSandbox &&
        primarySource != null &&
        primarySource.enabled &&
        (primarySource.engineType == OnlineSourceEngineType.musicFree ||
            primarySource.engineType == OnlineSourceEngineType.rule);
    final wantsLxUpgrade = targetQuality == OnlineAudioQuality.flac ||
        targetQuality == OnlineAudioQuality.flac24bit ||
        targetQuality == OnlineAudioQuality.auto ||
        (primarySource?.engineType == OnlineSourceEngineType.rule &&
            targetQuality == OnlineAudioQuality.k320);

    if (canUseLx && (resolvedUrl.isEmpty || wantsLxUpgrade)) {
      final lxStream = await _tryResolveWithLxMusic(
        primarySource: primarySource,
        track: track,
        preferredQuality: targetQuality,
        httpProxy: httpProxy,
        generation: gen,
      );
      if (gen != _lyricLoadGeneration) {
        return (
          switched: false,
          singleFixedRate: false,
          resolvedBadge: state.audioQualityBadge,
          error: null,
        );
      }
      if (lxStream != null && lxStream.streamUrl.trim().isNotEmpty) {
        resolvedUrl = lxStream.streamUrl.trim();
        resolvedHeaders = {...resolvedHeaders, ...lxStream.headers};
        resolvedQuality = lxStream.resolvedQuality ?? resolvedQuality;
        resolvedByLx = true;
        isHlsStream = lxStream.isHlsStream;
        resolveErr = null;
      }
    }

    if (resolvedUrl.isEmpty) {
      return (
        switched: false,
        singleFixedRate: false,
        resolvedBadge: state.audioQualityBadge,
        error: resolveErr != null ? '$resolveErr' : null,
      );
    }

    // If a plain fixed-link rule source returned the exact same URL without LX
    // multi-bitrate resolution, inform the user honestly.
    final isSingleRateRule = primarySource != null &&
        primarySource.engineType != OnlineSourceEngineType.musicFree &&
        primarySource.engineType != OnlineSourceEngineType.lxMusic &&
        !resolvedByLx &&
        prevUrl != null &&
        prevUrl == resolvedUrl &&
        resolvedQuality == null;
    if (isSingleRateRule) {
      return (
        switched: false,
        singleFixedRate: true,
        resolvedBadge: state.audioQualityBadge,
        error: null,
      );
    }

    _lastResolvedOnlineStreamUrl = resolvedUrl;
    _currentResolvedQuality = resolvedQuality ?? targetQuality.value;
    _currentResolvedByLx = resolvedByLx;
    _currentMediaLocator = resolvedUrl;
    _liveAudioCodec = null;
    _liveSampleRate = null;
    _liveSampleFormat = null;
    _liveAudioBitrate = null;
    _syncAudioQualityState();

    if (_isWidgetTest) {
      state = state.copyWith(
        position: savedPos,
        isPlaying: wasPlaying,
        isBuffering: false,
        errorMessage: null,
      );
      return (
        switched: true,
        singleFixedRate: false,
        resolvedBadge: state.audioQualityBadge,
        error: null,
      );
    }

    try {
      final cleanHeaders = _sanitizeHttpHeaders(resolvedHeaders);
      var playbackUrl = resolvedUrl;
      var playbackHeaders = cleanHeaders;
      String? directProxy;
      if (playbackUrl.startsWith('http://') ||
          playbackUrl.startsWith('https://')) {
        try {
          final proxySvc = ref.read(hlsStreamProxyServiceProvider);
          if (isHlsStream || proxySvc.isHlsUrl(playbackUrl)) {
            playbackUrl = await proxySvc.registerHlsStream(
              upstreamUrl: playbackUrl,
              headers: cleanHeaders,
              manualProxy: httpProxy,
              followSystemProxy: followSystemProxy,
            );
            if (gen != _lyricLoadGeneration) {
              return (
                switched: false,
                singleFixedRate: false,
                resolvedBadge: state.audioQualityBadge,
                error: null,
              );
            }
            _activeProxyUrl = playbackUrl;
            playbackHeaders = const {};
          } else {
            directProxy = proxySvc.resolveDirectProxyUrl(
              targetUrl: playbackUrl,
              manualProxy: httpProxy,
              followSystemProxy: followSystemProxy,
            );
          }
        } catch (_) {}
      }

      _pendingInitialSeek =
          savedPos > const Duration(seconds: 1) ? savedPos : null;
      _ensurePlayerInitialized();
      final player = _player;
      if (player != null) {
        if (player.platform case final NativePlayer native) {
          await native.setProperty('http-proxy', directProxy ?? '');
        }
        await player.open(
          Media(playbackUrl, httpHeaders: playbackHeaders),
          play: wasPlaying,
        );
        await player.setRate(state.playbackRate);
        await player.setVolume(state.isMuted ? 0.0 : state.volume);
      }
      return (
        switched: true,
        singleFixedRate: false,
        resolvedBadge: state.audioQualityBadge,
        error: null,
      );
    } catch (e) {
      return (
        switched: false,
        singleFixedRate: false,
        resolvedBadge: state.audioQualityBadge,
        error: '$e',
      );
    }
  }

  Future<OnlineResolvedStream?> _tryResolveWithLxMusic({
    required OnlineRuleSource primarySource,
    required AudioQueueTrack track,
    required OnlineAudioQuality preferredQuality,
    required String? httpProxy,
    required int generation,
    void Function(String uuid)? onResolved,
  }) async {
    try {
      final audioSources = await ref
          .read(onlineSourceRepositoryProvider)
          .getActiveSources(mediaType: MediaType.audio);
      if (generation != _lyricLoadGeneration) return null;
      final lxSources = audioSources
          .where(
            (s) =>
                s.enabled &&
                s.engineType == OnlineSourceEngineType.lxMusic &&
                s.scriptCode.trim().isNotEmpty,
          )
          .toList(growable: false);
      if (lxSources.isEmpty) return null;

      final decoded = OnlineSourceAdapters.decodeMusicFreeItemPayload(
        track.onlineChapterUrl ?? '',
      );
      final artistText = track.artist?.trim() ?? '';
      final albumText = track.albumTitle?.trim() ?? '';
      final musicInfo = <String, dynamic>{
        ...?decoded,
        if ((decoded?['name'] ?? '').toString().trim().isEmpty)
          'name': track.title,
        if ((decoded?['singer'] ?? '').toString().trim().isEmpty &&
            artistText.isNotEmpty)
          'singer': artistText,
        if ((decoded?['albumName'] ?? '').toString().trim().isEmpty &&
            albumText.isNotEmpty)
          'albumName': albumText,
      };
      final platformHint = (decoded?['platform'] ??
              primarySource.engineConfig['platform'] ??
              primarySource.name)
          .toString();

      final svc = ref.read(onlineSourceServiceProvider);
      for (final lxSource in lxSources) {
        if (generation != _lyricLoadGeneration) return null;
        try {
          final stream = await svc.resolveWithLxMusic(
            source: lxSource,
            platformHint: platformHint,
            musicInfo: musicInfo,
            preferredAudioQuality: preferredQuality,
            httpProxy: httpProxy,
          );
          if (stream.streamUrl.trim().isNotEmpty) {
            onResolved?.call(lxSource.uuid);
            return stream;
          }
        } catch (_) {
          // Try next enabled LX Music custom source.
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _loadOnlineLyrics(
    String textOrUrl,
    Map<String, String> headers,
    String? httpProxy,
    int generation,
  ) async {
    try {
      String? raw = textOrUrl;
      if (textOrUrl.startsWith('http://') || textOrUrl.startsWith('https://')) {
        raw = await ref.read(onlineSourceServiceProvider).fetchText(
              url: textOrUrl,
              headers: headers,
              httpProxy: httpProxy,
            );
      }
      if (generation != _lyricLoadGeneration || raw == null || raw.trim().isEmpty) {
        return;
      }
      final parsed = LrcParser.parse(raw, sourceLabel: '在线歌词');
      if (parsed != null && generation == _lyricLoadGeneration) {
        state = state.copyWith(currentLyrics: parsed);
      }
    } catch (_) {}
  }

  Future<void> _loadLyricsFor(String nativePath, int generation) async {
    try {
      final parsed = await ref
          .read(audioMetadataServiceProvider)
          .loadLyricsForTrack(nativePath);
      if (generation != _lyricLoadGeneration) return;
      state = state.copyWith(currentLyrics: parsed);
    } catch (_) {}
  }

  Future<void> togglePlayPause() async {
    if (!state.hasActiveTrack) return;
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (!state.hasActiveTrack) return;
    if (_player != null) {
      await _player!.play();
    } else {
      state = state.copyWith(isPlaying: true);
    }
  }

  Future<void> pause() async {
    if (!state.hasActiveTrack) return;
    if (_player != null) {
      await _player!.pause();
    } else {
      state = state.copyWith(isPlaying: false);
    }
    await _persistCurrentProgress();
  }

  Future<void> stopAndClear() async {
    if (state.hasActiveTrack) {
      await _persistCurrentProgress();
    }
    _cancelSleepTimerInternal();
    _lyricLoadGeneration++;
    if (_player != null) {
      await _player!.stop();
    }
    _currentResolvedQuality = null;
    _currentResolvedByLx = false;
    _currentMediaLocator = null;
    _liveAudioCodec = null;
    _liveSampleRate = null;
    _liveSampleFormat = null;
    _liveAudioBitrate = null;
    state = state.copyWith(
      queue: const [],
      currentIndex: -1,
      isPlaying: false,
      isBuffering: false,
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      currentLyrics: null,
      sleepTimerRemaining: null,
      stopAfterCurrentTrack: false,
      audioQualityBadge: null,
      audioQualityDetails: null,
      isLosslessQuality: false,
      errorMessage: null,
    );
  }

  Future<void> seek(Duration target) async {
    if (!state.hasActiveTrack) return;
    final dur = state.duration;
    final maxMs = dur > Duration.zero ? dur.inMilliseconds : target.inMilliseconds;
    final clampedMs = target.inMilliseconds.clamp(0, math.max(0, maxMs)).toInt();
    final clamped = Duration(milliseconds: clampedMs);
    state = state.copyWith(position: clamped);
    if (_player != null) {
      await _player!.seek(clamped);
    }
  }

  Future<void> seekBy(Duration delta) => seek(state.position + delta);

  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    if (state.hasActiveTrack) {
      await _persistCurrentProgress();
    }
    state = state.copyWith(currentIndex: index);
    await _loadCurrentTrack();
  }

  Future<void> removeQueueIndex(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final nextQueue = List<AudioQueueTrack>.of(state.queue)..removeAt(index);
    if (nextQueue.isEmpty) {
      await stopAndClear();
      return;
    }
    if (index == state.currentIndex) {
      final nextIdx = index.clamp(0, nextQueue.length - 1);
      state = state.copyWith(
        queue: List<AudioQueueTrack>.unmodifiable(nextQueue),
        currentIndex: nextIdx,
      );
      await _loadCurrentTrack();
    } else {
      final adjustedIdx =
          index < state.currentIndex ? state.currentIndex - 1 : state.currentIndex;
      state = state.copyWith(
        queue: List<AudioQueueTrack>.unmodifiable(nextQueue),
        currentIndex: adjustedIdx,
      );
    }
  }

  Future<void> nextTrack({bool fromAutoComplete = false}) async {
    final len = state.queue.length;
    if (len == 0) return;

    if (fromAutoComplete && state.stopAfterCurrentTrack) {
      state = state.copyWith(
        isPlaying: false,
        stopAfterCurrentTrack: false,
        sleepTimerRemaining: null,
      );
      await _persistCurrentProgress(completed: true);
      return;
    }

    if (fromAutoComplete && state.loopMode == AudioLoopMode.one) {
      await seek(Duration.zero);
      await play();
      return;
    }

    int? nextIdx;
    if (state.shuffleEnabled && len > 1) {
      var candidate = _rng.nextInt(len);
      if (candidate == state.currentIndex) {
        candidate = (candidate + 1) % len;
      }
      nextIdx = candidate;
    } else if (state.currentIndex + 1 < len) {
      nextIdx = state.currentIndex + 1;
    } else if (state.loopMode == AudioLoopMode.all) {
      nextIdx = 0;
    }

    if (nextIdx == null) {
      await _persistCurrentProgress(completed: fromAutoComplete);
      state = state.copyWith(isPlaying: false);
      return;
    }

    await _persistCurrentProgress(completed: fromAutoComplete);
    state = state.copyWith(currentIndex: nextIdx);
    await _loadCurrentTrack();
  }

  Future<void> previousTrack() async {
    final len = state.queue.length;
    if (len == 0) return;
    if (state.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    int prevIdx;
    if (state.shuffleEnabled && len > 1) {
      prevIdx = _rng.nextInt(len);
      if (prevIdx == state.currentIndex) {
        prevIdx = (prevIdx - 1 + len) % len;
      }
    } else if (state.currentIndex > 0) {
      prevIdx = state.currentIndex - 1;
    } else if (state.loopMode == AudioLoopMode.all) {
      prevIdx = len - 1;
    } else {
      await seek(Duration.zero);
      return;
    }

    await _persistCurrentProgress();
    state = state.copyWith(currentIndex: prevIdx);
    await _loadCurrentTrack();
  }

  Future<void> _onTrackCompleted() async {
    _handlingComplete = true;
    try {
      await nextTrack(fromAutoComplete: true);
    } finally {
      _handlingComplete = false;
    }
  }

  /// Exposed for deterministic unit testing of track completion transitions
  /// (loop-one, sleep stop-after-current, loop-all, queue end).
  Future<void> simulateTrackCompletedForTest() => _onTrackCompleted();

  /// Awaits any in-flight async `.lrc` / embedded lyrics disk read.
  Future<void> waitForLyricsLoad() => _lyricLoadFuture;

  Future<void> setPlaybackRate(
    double rate, {
    bool persistDefault = false,
  }) async {
    _rateTouched = true;
    final clamped = double.parse(rate.clamp(0.5, 3.0).toStringAsFixed(2));
    state = state.copyWith(playbackRate: clamped);
    if (_player != null) {
      await _player!.setRate(clamped);
    }
    if (persistDefault) {
      final cur = _audioSettings;
      await ref
          .read(appSettingsProvider.notifier)
          .updateAudioPlayerSettings(cur.copyWith(defaultPlaybackRate: clamped));
    }
  }

  Future<void> addCustomSpeedPreset(double rate) async {
    final clamped = double.parse(rate.clamp(0.5, 3.0).toStringAsFixed(2));
    final cur = _audioSettings;
    final next = {...cur.customSpeedPresets, clamped}.toList()..sort();
    await ref
        .read(appSettingsProvider.notifier)
        .updateAudioPlayerSettings(cur.copyWith(customSpeedPresets: next));
  }

  Future<void> removeCustomSpeedPreset(double rate) async {
    final cur = _audioSettings;
    final next = cur.customSpeedPresets
        .where((s) => (s - rate).abs() > 0.005)
        .toList();
    if (next.isEmpty) return;
    await ref
        .read(appSettingsProvider.notifier)
        .updateAudioPlayerSettings(cur.copyWith(customSpeedPresets: next));
  }

  Future<void> _applyAudioFiltersToNative() async {
    if (_player?.platform case final NativePlayer native) {
      final af = buildMpvEqualizerFilter(
        preset: state.eqPreset,
        gainsDb: state.eqBandGainsDb,
      );
      final rg = AudioPlayerSettings.normalizeReplayGainMode(
        state.replayGainMode,
      );
      try {
        await native.setProperty('af', af);
        await native.setProperty('replaygain', rg);
      } catch (_) {}
    }
  }

  /// Applies a 5-band EQ preset (or custom gains), pushes the `lavfi` filter
  /// live to `libmpv`, and persists to `AudioPlayerSettings`.
  Future<void> setEqualizer({
    required String preset,
    List<double>? bandGainsDb,
  }) async {
    _eqTouched = true;
    final normPreset = AudioPlayerSettings.normalizeEqPreset(preset);
    final gains = List<double>.unmodifiable(
      AudioPlayerSettings.gainsForPreset(
        normPreset,
        customGains: bandGainsDb ?? state.eqBandGainsDb,
      ),
    );
    state = state.copyWith(eqPreset: normPreset, eqBandGainsDb: gains);
    await _applyAudioFiltersToNative();
    final cur = _audioSettings;
    unawaited(
      ref.read(appSettingsProvider.notifier).updateAudioPlayerSettings(
            cur.copyWith(eqPreset: normPreset, eqBandGainsDb: gains),
          ),
    );
  }

  /// Adjusts a single EQ band (`0..4`) in dB (`-12.0..+12.0`) and switches the
  /// preset to `custom`.
  Future<void> setEqBandGain(int bandIndex, double gainDb) async {
    if (bandIndex < 0 ||
        bandIndex >= AudioPlayerSettings.eqBandFrequenciesHz.length) {
      return;
    }
    final next = List<double>.of(state.eqBandGainsDb);
    next[bandIndex] =
        double.parse(gainDb.clamp(-12.0, 12.0).toStringAsFixed(1));
    await setEqualizer(preset: 'custom', bandGainsDb: next);
  }

  /// Updates ReplayGain loudness normalization (`no` / `track` / `album`) live
  /// in `libmpv` and persists to `AudioPlayerSettings`.
  Future<void> setReplayGainMode(String mode) async {
    _replayGainTouched = true;
    final norm = AudioPlayerSettings.normalizeReplayGainMode(mode);
    state = state.copyWith(replayGainMode: norm);
    await _applyAudioFiltersToNative();
    final cur = _audioSettings;
    unawaited(
      ref.read(appSettingsProvider.notifier).updateAudioPlayerSettings(
            cur.copyWith(replayGainMode: norm),
          ),
    );
  }

  /// Adjusts live `.lrc` lyric timing offset (`-30.0s .. +30.0s`) for the
  /// currently playing track. Positive values advance lyrics earlier.
  void setLyricOffset(double offsetSec) {
    final clamped = offsetSec.clamp(-30.0, 30.0);
    final rounded = clamped.abs() < 0.05
        ? 0.0
        : double.parse(clamped.toStringAsFixed(1));
    state = state.copyWith(lyricOffsetSec: rounded);
  }

  void shiftLyricOffset(double deltaSec) =>
      setLyricOffset(state.lyricOffsetSec + deltaSec);

  Future<void> setVolume(double volume) async {
    _volumeTouched = true;
    final clamped = volume.clamp(0.0, 100.0);
    if (clamped > 0) _lastNonZeroVolume = clamped;
    state = state.copyWith(
      volume: clamped,
      isMuted: clamped <= 0.01,
    );
    if (_player != null) {
      await _player!.setVolume(clamped);
    }
    final cur = _audioSettings;
    unawaited(
      ref
          .read(appSettingsProvider.notifier)
          .updateAudioPlayerSettings(cur.copyWith(volume: clamped)),
    );
  }

  Future<void> toggleMute() async {
    _volumeTouched = true;
    if (state.isMuted || state.volume <= 0.01) {
      await setVolume(_lastNonZeroVolume > 0 ? _lastNonZeroVolume : 100.0);
    } else {
      state = state.copyWith(isMuted: true);
      if (_player != null) {
        await _player!.setVolume(0.0);
      }
    }
  }

  Future<void> cycleLoopMode() async {
    _loopTouched = true;
    final next = switch (state.loopMode) {
      AudioLoopMode.all => AudioLoopMode.one,
      AudioLoopMode.one => AudioLoopMode.off,
      AudioLoopMode.off => AudioLoopMode.all,
    };
    state = state.copyWith(loopMode: next);
    final cur = _audioSettings;
    await ref
        .read(appSettingsProvider.notifier)
        .updateAudioPlayerSettings(cur.copyWith(loopMode: next));
  }

  Future<void> toggleShuffle() async {
    _shuffleTouched = true;
    final next = !state.shuffleEnabled;
    state = state.copyWith(shuffleEnabled: next);
    final cur = _audioSettings;
    await ref
        .read(appSettingsProvider.notifier)
        .updateAudioPlayerSettings(cur.copyWith(shuffleEnabled: next));
  }

  /// Sets a sleep countdown timer (or "stop after current track" mode).
  /// Pass `null` and `stopAfterCurrent: false` to cancel any active sleep timer.
  void setSleepTimer(
    Duration? duration, {
    bool stopAfterCurrent = false,
  }) {
    _cancelSleepTimerInternal();
    if (stopAfterCurrent) {
      state = state.copyWith(
        sleepTimerRemaining: null,
        stopAfterCurrentTrack: true,
      );
      return;
    }
    if (duration == null || duration <= Duration.zero) {
      state = state.copyWith(
        sleepTimerRemaining: null,
        stopAfterCurrentTrack: false,
      );
      return;
    }
    state = state.copyWith(
      sleepTimerRemaining: duration,
      stopAfterCurrentTrack: false,
    );
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final rem = state.sleepTimerRemaining;
      if (rem == null) {
        _cancelSleepTimerInternal();
        return;
      }
      final next = rem - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        _cancelSleepTimerInternal();
        state = state.copyWith(sleepTimerRemaining: null);
        unawaited(pause());
      } else {
        state = state.copyWith(sleepTimerRemaining: next);
      }
    });
  }

  void _cancelSleepTimerInternal() {
    _sleepTicker?.cancel();
    _sleepTicker = null;
  }

  /// Persists current audio track & timestamp to `reading_progress` for
  /// audiobook / podcast / album resume and the Home "Continue" shelf.
  Future<void> persistProgressNow({bool completed = false}) =>
      _persistCurrentProgress(completed: completed);

  Future<void> _persistCurrentProgress({bool completed = false}) async {
    final track = state.currentTrack;
    if (track == null) return;
    if (!_audioSettings.rememberPlaybackProgress) return;

    final dur = state.duration > Duration.zero
        ? state.duration
        : (track.durationSec != null && track.durationSec! > 0
            ? Duration(seconds: track.durationSec!)
            : Duration.zero);
    final pos = completed ? dur : state.position;
    if (pos <= Duration.zero && dur <= Duration.zero) return;

    // Count tracks belonging to the same MediaItem for accurate album progress.
    final sameItemTracks = [
      for (final t in state.queue)
        if (t.mediaItemUuid == track.mediaItemUuid) t,
    ];
    final localIdx = math.max(
      0,
      track.offlineTotalChapters != null
          ? (track.trackNumber ?? 1) - 1
          : sameItemTracks.indexWhere((t) => t.uniqueKey == track.uniqueKey),
    );
    final totalCount = math.max(
      1,
      track.offlineTotalChapters ?? sameItemTracks.length,
    );

    final trackRatio = dur.inMilliseconds > 0
        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final overallRatio = totalCount > 1
        ? ((localIdx + trackRatio) / totalCount).clamp(0.0, 1.0)
        : trackRatio;

    final locator = jsonEncode({
      'positionMs': pos.inMilliseconds,
      'durationMs': dur.inMilliseconds,
      'trackTitle': track.title,
    });

    if (track.isOnline) {
      final sourceUuid = track.onlineSourceUuid ?? '';
      final workKey = (track.onlineWorkKey ?? '').trim();
      if (sourceUuid.isEmpty || workKey.isEmpty) return;
      await ref.read(onlineReadingProgressRepositoryProvider).saveProgress(
            sourceUuid: sourceUuid,
            workKey: workKey,
            mediaType: MediaType.audio,
            workTitle: track.albumTitle ?? '',
            coverUrl: track.coverUrl,
            author: track.artist,
            chapterKey: track.onlineChapterUrl ?? track.uniqueKey,
            chapterTitle: track.title,
            chapterIndex: localIdx,
            pageIndex: localIdx,
            totalPages: totalCount,
            scrollFraction: trackRatio,
            progressRatio: overallRatio,
            positionMs: pos.inMilliseconds,
            durationMs: dur.inMilliseconds,
            locatorJson: locator,
          );
      return;
    }

    await ref.read(readingProgressRepositoryProvider).saveProgress(
          mediaItemUuid: track.mediaItemUuid,
          chapterUuid: track.chapterUuid,
          pageIndex: localIdx,
          totalPages: totalCount,
          scrollFraction: trackRatio,
          progressRatio: overallRatio,
          locatorJson: locator,
        );
  }
}

final audioPlaybackProvider =
    NotifierProvider<AudioPlaybackController, AudioPlaybackState>(
  AudioPlaybackController.new,
);
