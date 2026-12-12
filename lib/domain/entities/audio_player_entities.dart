import 'dart:typed_data';

/// Playback loop policy for the global audio player queue.
enum AudioLoopMode {
  off('off'),
  all('all'),
  one('one');

  const AudioLoopMode(this.value);
  final String value;

  static AudioLoopMode fromValue(String raw) => AudioLoopMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AudioLoopMode.all,
      );
}

/// Pure-Dart metadata extracted from local audio tags (ID3v2/v1, FLAC Vorbis
/// Comment, MP4/M4A/M4B atoms, OGG/Opus tags, or WAV INFO chunks).
class AudioTagMetadata {
  const AudioTagMetadata({
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.genre,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.durationSec,
    this.comment,
    this.lyricsText,
    this.embeddedCoverBytes,
  });

  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final int? durationSec;
  final String? comment;
  final String? lyricsText;
  final Uint8List? embeddedCoverBytes;

  bool get hasAnyMetadata =>
      (title != null && title!.trim().isNotEmpty) ||
      (artist != null && artist!.trim().isNotEmpty) ||
      (album != null && album!.trim().isNotEmpty) ||
      (albumArtist != null && albumArtist!.trim().isNotEmpty) ||
      (genre != null && genre!.trim().isNotEmpty) ||
      year != null ||
      trackNumber != null ||
      discNumber != null ||
      (durationSec != null && durationSec! > 0) ||
      (comment != null && comment!.trim().isNotEmpty);
}

/// A single line inside a parsed `.lrc` or plain lyrics document.
class LrcLyricLine {
  const LrcLyricLine({
    required this.timestamp,
    required this.text,
    this.translation,
  });

  final Duration timestamp;
  final String text;
  final String? translation;
}

/// Parsed lyrics document (either time-synced `.lrc` or unsynced plain lines).
class ParsedLyrics {
  const ParsedLyrics({
    required this.lines,
    required this.isSynced,
    this.sourceLabel,
  });

  final List<LrcLyricLine> lines;
  final bool isSynced;
  final String? sourceLabel;

  bool get isEmpty => lines.isEmpty;
  bool get isNotEmpty => lines.isNotEmpty;

  /// Binary-searches the active lyric line index for [position].
  /// Returns `-1` if [isSynced] is false or [position] precedes the first line.
  int activeIndexAt(Duration position) {
    if (!isSynced || lines.isEmpty) return -1;
    final posMs = position.inMilliseconds;
    if (posMs < lines.first.timestamp.inMilliseconds) return -1;
    var lo = 0;
    var hi = lines.length - 1;
    var ans = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].timestamp.inMilliseconds <= posMs) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }
}

/// One playable audio track inside the global background playback queue
/// (supports both local disk files and custom-rule online streams).
class AudioQueueTrack {
  const AudioQueueTrack({
    required this.mediaItemUuid,
    required this.sourceRootPath,
    required this.relativePath,
    required this.title,
    this.chapterUuid,
    this.artist,
    this.albumTitle,
    this.coverCacheKey,
    this.coverUrl,
    this.durationSec,
    this.trackNumber,
    this.discNumber,
    this.isLongAudio = false,
    this.streamUrl,
    this.httpHeaders = const {},
    this.onlineSourceUuid,
    this.onlineChapterUrl,
    this.onlineWorkKey,
    this.offlineTotalChapters,
  });

  final String mediaItemUuid;
  final String? chapterUuid;
  final String sourceRootPath;
  final String relativePath;
  final String title;
  final String? artist;
  final String? albumTitle;
  final String? coverCacheKey;
  final String? coverUrl;
  final int? durationSec;
  final int? trackNumber;
  final int? discNumber;

  /// True for audiobooks / podcasts / multi-track albums where exact resume
  /// position matters even across short sessions.
  final bool isLongAudio;

  /// Optional direct remote stream URL (`http://` / `https://`) for online audio.
  final String? streamUrl;

  /// Custom HTTP headers forwarded to `media_kit` for authenticated online streams.
  final Map<String, String> httpHeaders;

  /// When non-null, stream URL & optional online lyrics are lazily resolved via
  /// `OnlineSourceService.resolveStream` on track start.
  final String? onlineSourceUuid;
  final String? onlineChapterUrl;
  /// Stable work identity (typically the online detail URL) used to persist
  /// independent online playback progress.
  final String? onlineWorkKey;
  final int? offlineTotalChapters;

  bool get isOnline =>
      (streamUrl != null && streamUrl!.trim().isNotEmpty) ||
      (onlineSourceUuid != null && onlineSourceUuid!.isNotEmpty);

  String get uniqueKey =>
      '$mediaItemUuid::${chapterUuid ?? onlineChapterUrl ?? streamUrl ?? relativePath.toLowerCase()}';
}

/// Builds the `libmpv` `af` audio-filter string for the 5-band parametric
/// equalizer, returning an empty string (`''`) when all bands are flat (`0 dB`)
/// for bit-perfect bypass.
String buildMpvEqualizerFilter({
  required String preset,
  required List<double> gainsDb,
}) {
  final effectiveGains = AudioPlayerSettings.gainsForPreset(
    preset,
    customGains: gainsDb,
  );
  final filters = <String>[];
  for (var i = 0; i < AudioPlayerSettings.eqBandFrequenciesHz.length; i++) {
    final g = effectiveGains[i];
    if (g.abs() < 0.05) continue;
    final freq = AudioPlayerSettings.eqBandFrequenciesHz[i];
    filters.add('equalizer=f=$freq:t=q:w=1:g=${g.toStringAsFixed(1)}');
  }
  if (filters.isEmpty) return '';
  return 'lavfi=[${filters.join(',')}]';
}

/// Persistent preferences for the global local audio / audiobook player.
class AudioPlayerSettings {
  const AudioPlayerSettings({
    this.defaultPlaybackRate = 1.0,
    this.customSpeedPresets = defaultSpeedPresets,
    this.volume = 100.0,
    this.loopMode = AudioLoopMode.all,
    this.shuffleEnabled = false,
    this.rememberPlaybackProgress = true,
    this.autoResumeMinDurationSec = 180,
    this.showMiniPlayerLyrics = true,
    this.eqPreset = 'flat',
    this.eqBandGainsDb = defaultEqGains,
    this.replayGainMode = 'no',
  });

  static const List<double> defaultSpeedPresets = [
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];

  static const List<int> eqBandFrequenciesHz = [60, 230, 910, 3600, 14000];
  static const List<String> eqBandLabels = [
    '60Hz',
    '230Hz',
    '910Hz',
    '3.6kHz',
    '14kHz',
  ];
  static const List<double> defaultEqGains = [0.0, 0.0, 0.0, 0.0, 0.0];

  static const Map<String, List<double>> eqPresetCurves = {
    'flat': [0.0, 0.0, 0.0, 0.0, 0.0],
    'bass_boost': [5.5, 3.0, 0.0, -0.5, 0.5],
    'vocal': [-1.5, 0.5, 3.5, 2.5, 0.5],
    'treble': [0.0, 0.0, 0.5, 3.5, 5.0],
    'rock': [4.0, 1.5, -1.0, 2.5, 4.0],
    'classical': [3.0, 1.5, 0.0, 2.0, 3.5],
  };

  static const List<String> eqPresetIds = [
    'flat',
    'bass_boost',
    'vocal',
    'treble',
    'rock',
    'classical',
    'custom',
  ];

  static String normalizeEqPreset(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    return eqPresetIds.contains(v) ? v : 'flat';
  }

  static List<double> normalizeEqGains(List<num>? raw) {
    if (raw == null || raw.isEmpty) {
      return List<double>.of(defaultEqGains);
    }
    return List<double>.generate(eqBandFrequenciesHz.length, (i) {
      final v = i < raw.length ? raw[i].toDouble() : 0.0;
      if (!v.isFinite) return 0.0;
      return double.parse(v.clamp(-12.0, 12.0).toStringAsFixed(1));
    });
  }

  static List<double> gainsForPreset(
    String preset, {
    List<double>? customGains,
  }) {
    final norm = normalizeEqPreset(preset);
    if (norm == 'custom') {
      return normalizeEqGains(customGains);
    }
    return List<double>.of(eqPresetCurves[norm] ?? defaultEqGains);
  }

  static String normalizeReplayGainMode(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    return switch (v) {
      'track' => 'track',
      'album' => 'album',
      _ => 'no',
    };
  }

  final double defaultPlaybackRate;
  final List<double> customSpeedPresets;
  final double volume;
  final AudioLoopMode loopMode;
  final bool shuffleEnabled;
  final bool rememberPlaybackProgress;

  /// Tracks longer than this threshold (in seconds, default 3 min) or
  /// multi-track albums/audiobooks automatically resume at their saved offset.
  final int autoResumeMinDurationSec;
  final bool showMiniPlayerLyrics;
  final String eqPreset;
  final List<double> eqBandGainsDb;
  final String replayGainMode;

  AudioPlayerSettings copyWith({
    double? defaultPlaybackRate,
    List<double>? customSpeedPresets,
    double? volume,
    AudioLoopMode? loopMode,
    bool? shuffleEnabled,
    bool? rememberPlaybackProgress,
    int? autoResumeMinDurationSec,
    bool? showMiniPlayerLyrics,
    String? eqPreset,
    List<double>? eqBandGainsDb,
    String? replayGainMode,
  }) {
    final nextPreset = normalizeEqPreset(eqPreset ?? this.eqPreset);
    final nextGains = eqBandGainsDb != null
        ? normalizeEqGains(eqBandGainsDb)
        : (eqPreset != null
            ? gainsForPreset(nextPreset, customGains: this.eqBandGainsDb)
            : normalizeEqGains(this.eqBandGainsDb));
    return AudioPlayerSettings(
      defaultPlaybackRate:
          (defaultPlaybackRate ?? this.defaultPlaybackRate).clamp(0.5, 3.0),
      customSpeedPresets: customSpeedPresets ?? this.customSpeedPresets,
      volume: (volume ?? this.volume).clamp(0.0, 100.0),
      loopMode: loopMode ?? this.loopMode,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      rememberPlaybackProgress:
          rememberPlaybackProgress ?? this.rememberPlaybackProgress,
      autoResumeMinDurationSec:
          (autoResumeMinDurationSec ?? this.autoResumeMinDurationSec)
              .clamp(0, 7200),
      showMiniPlayerLyrics:
          showMiniPlayerLyrics ?? this.showMiniPlayerLyrics,
      eqPreset: nextPreset,
      eqBandGainsDb: List<double>.unmodifiable(nextGains),
      replayGainMode:
          normalizeReplayGainMode(replayGainMode ?? this.replayGainMode),
    );
  }

  Map<String, dynamic> toJson() => {
        'defaultPlaybackRate': defaultPlaybackRate,
        'customSpeedPresets': customSpeedPresets,
        'volume': volume,
        'loopMode': loopMode.value,
        'shuffleEnabled': shuffleEnabled,
        'rememberPlaybackProgress': rememberPlaybackProgress,
        'autoResumeMinDurationSec': autoResumeMinDurationSec,
        'showMiniPlayerLyrics': showMiniPlayerLyrics,
        'eqPreset': eqPreset,
        'eqBandGainsDb': eqBandGainsDb,
        'replayGainMode': replayGainMode,
      };

  factory AudioPlayerSettings.fromJson(Map<String, dynamic> json) {
    final rawPresets = json['customSpeedPresets'];
    final presets = rawPresets is List
        ? rawPresets
            .whereType<num>()
            .map((e) => double.parse(e.toDouble().clamp(0.5, 3.0).toStringAsFixed(2)))
            .toSet()
            .toList()
        : List<double>.of(defaultSpeedPresets);
    presets.sort();
    final eqPreset = normalizeEqPreset(json['eqPreset'] as String?);
    final rawEqGains = json['eqBandGainsDb'] is List
        ? (json['eqBandGainsDb'] as List).whereType<num>().toList()
        : null;
    final eqGains = eqPreset == 'custom'
        ? normalizeEqGains(rawEqGains)
        : gainsForPreset(eqPreset);
    return AudioPlayerSettings(
      defaultPlaybackRate:
          ((json['defaultPlaybackRate'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.5, 3.0),
      customSpeedPresets: presets.isEmpty ? defaultSpeedPresets : presets,
      volume: ((json['volume'] as num?)?.toDouble() ?? 100.0).clamp(0.0, 100.0),
      loopMode: AudioLoopMode.fromValue(json['loopMode'] as String? ?? 'all'),
      shuffleEnabled: json['shuffleEnabled'] as bool? ?? false,
      rememberPlaybackProgress:
          json['rememberPlaybackProgress'] as bool? ?? true,
      autoResumeMinDurationSec:
          ((json['autoResumeMinDurationSec'] as num?)?.toInt() ?? 180)
              .clamp(0, 7200),
      showMiniPlayerLyrics: json['showMiniPlayerLyrics'] as bool? ?? true,
      eqPreset: eqPreset,
      eqBandGainsDb: List<double>.unmodifiable(eqGains),
      replayGainMode:
          normalizeReplayGainMode(json['replayGainMode'] as String?),
    );
  }
}
