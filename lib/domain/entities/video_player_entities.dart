/// Display lane mode for a single danmaku comment.
enum DanmakuMode {
  scroll('scroll'),
  top('top'),
  bottom('bottom');

  const DanmakuMode(this.value);
  final String value;

  static DanmakuMode fromValue(String value) =>
      DanmakuMode.values.firstWhere(
        (e) => e.value == value,
        orElse: () => DanmakuMode.scroll,
      );
}

/// Protocol flavor for a user-configured custom danmaku source.
enum DanmakuApiType {
  /// DandanPlay v2 compatible API (`POST /api/v2/match`,
  /// `GET /api/v2/search/episodes`, `GET /api/v2/comment/{id}`).
  dandanplay('dandanplay'),

  /// Custom HTTP JSON/XML endpoint using `{query}` / `{id}` URL templates.
  genericApi('generic_api'),

  /// Direct XML / ASS / JSON danmaku URL template (`{title}`, `{episode}`).
  directUrl('direct_url');

  const DanmakuApiType(this.value);
  final String value;

  static DanmakuApiType fromValue(String value) =>
      DanmakuApiType.values.firstWhere(
        (e) => e.value == value,
        orElse: () => DanmakuApiType.dandanplay,
      );
}

/// A single time-stamped danmaku comment rendered over video playback.
class DanmakuComment {
  const DanmakuComment({
    required this.timeSec,
    required this.text,
    this.mode = DanmakuMode.scroll,
    this.colorArgb = 0xFFFFFFFF,
    this.fontSize = 25.0,
    this.sourceName,
  });

  final double timeSec;
  final String text;
  final DanmakuMode mode;
  final int colorArgb;
  final double fontSize;
  final String? sourceName;
}

/// User-configured custom danmaku source server or URL template.
class DanmakuSourceConfig {
  const DanmakuSourceConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiType = DanmakuApiType.dandanplay,
    this.enabled = true,
    this.searchPath = '',
    this.commentPath = '',
    this.customHeaders = const {},
  });

  final String id;
  final String name;
  final String baseUrl;
  final DanmakuApiType apiType;
  final bool enabled;

  /// Optional override path/template for episode search (used by [genericApi]).
  final String searchPath;

  /// Optional override path/template for comment fetching (used by [genericApi]).
  final String commentPath;

  /// Optional custom HTTP headers (e.g. `Authorization`, `X-AppId`).
  final Map<String, String> customHeaders;

  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  /// Normalized server root for DandanPlay v2 endpoints; tolerates users
  /// pasting a URL that already ends with `/api/v2`.
  String get dandanPlayBaseUrl =>
      normalizedBaseUrl.replaceFirst(RegExp(r'/api/v2$', caseSensitive: false), '');

  DanmakuSourceConfig copyWith({
    String? name,
    String? baseUrl,
    DanmakuApiType? apiType,
    bool? enabled,
    String? searchPath,
    String? commentPath,
    Map<String, String>? customHeaders,
  }) {
    return DanmakuSourceConfig(
      id: id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiType: apiType ?? this.apiType,
      enabled: enabled ?? this.enabled,
      searchPath: searchPath ?? this.searchPath,
      commentPath: commentPath ?? this.commentPath,
      customHeaders: customHeaders ?? this.customHeaders,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'apiType': apiType.value,
        'enabled': enabled,
        if (searchPath.isNotEmpty) 'searchPath': searchPath,
        if (commentPath.isNotEmpty) 'commentPath': commentPath,
        if (customHeaders.isNotEmpty) 'customHeaders': customHeaders,
      };

  factory DanmakuSourceConfig.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['customHeaders'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) {
        if (k is String && v is String && k.trim().isNotEmpty) {
          headers[k.trim()] = v;
        }
      });
    }
    return DanmakuSourceConfig(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Custom Danmaku',
      baseUrl: json['baseUrl'] as String? ?? '',
      apiType: DanmakuApiType.fromValue(
        json['apiType'] as String? ?? 'dandanplay',
      ),
      enabled: json['enabled'] as bool? ?? true,
      searchPath: json['searchPath'] as String? ?? '',
      commentPath: json['commentPath'] as String? ?? '',
      customHeaders: headers,
    );
  }
}

/// An episode match returned by an online danmaku source.
class DanmakuMatchCandidate {
  const DanmakuMatchCandidate({
    required this.episodeId,
    required this.animeTitle,
    required this.episodeTitle,
    required this.sourceId,
    required this.sourceName,
    this.commentUrl,
    this.shiftSec = 0.0,
    this.isDirectMatch = false,
  });

  final String episodeId;
  final String animeTitle;
  final String episodeTitle;
  final String sourceId;
  final String sourceName;
  final String? commentUrl;
  final double shiftSec;

  /// `true` when returned by an authoritative direct-match endpoint (such as
  /// DandanPlay `POST /api/v2/match`), as opposed to a broad keyword search.
  final bool isDirectMatch;
}

final RegExp _danmakuSxxExxHint = RegExp(
  r'(?:^|[\s._\-])S\d{1,2}E(\d{1,4})(?:$|[\s._\-])',
  caseSensitive: false,
);
final RegExp _danmakuExplicitEpHint = RegExp(
  r'(?:第\s*(\d{1,4})\s*[集话話期回]|(?:^|[\s._\-])EP?\s*(\d{1,4})(?:$|[\s._\-]))',
  caseSensitive: false,
);

/// Extracts an explicit episode number hint from a video or episode title.
int? extractDanmakuEpisodeNumber(String title) {
  final se = _danmakuSxxExxHint.firstMatch(title);
  if (se != null) return int.tryParse(se.group(1) ?? '');
  final ep = _danmakuExplicitEpHint.firstMatch(title);
  if (ep != null) return int.tryParse(ep.group(1) ?? ep.group(2) ?? '');
  return null;
}

/// Stable-ranks [candidates] so direct matches and episodes matching the
/// currently playing episode number appear first in picker lists.
List<DanmakuMatchCandidate> rankDanmakuCandidatesForTitle(
  List<DanmakuMatchCandidate> candidates,
  String videoTitle,
) {
  if (candidates.length <= 1) return candidates;
  final targetEp = extractDanmakuEpisodeNumber(videoTitle);
  final direct = <DanmakuMatchCandidate>[];
  final epHits = <DanmakuMatchCandidate>[];
  final others = <DanmakuMatchCandidate>[];

  for (final cand in candidates) {
    if (cand.isDirectMatch) {
      direct.add(cand);
    } else if (targetEp != null &&
        extractDanmakuEpisodeNumber(cand.episodeTitle) == targetEp) {
      epHits.add(cand);
    } else {
      others.add(cand);
    }
  }
  return [...direct, ...epHits, ...others];
}

/// Metadata describing an auto-discovered or user-selected local subtitle file.
class LocalSubtitleFile {
  const LocalSubtitleFile({
    required this.nativePath,
    required this.fileName,
    required this.displayLabel,
    required this.format,
    this.languageHint,
    this.isExactStemMatch = false,
  });

  final String nativePath;
  final String fileName;
  final String displayLabel;
  final String format;
  final String? languageHint;
  final bool isExactStemMatch;
}

/// Online subtitle search result ready to preview, load directly, or save beside
/// the local video file.
class OnlineSubtitleCandidate {
  const OnlineSubtitleCandidate({
    required this.id,
    required this.title,
    required this.language,
    required this.format,
    required this.provider,
    this.downloadUrl = '',
    this.fileId,
    this.downloadCount,
    this.rating,
    this.releaseName,
  });

  final String id;
  final String title;
  final String language;
  final String format;

  /// `'opensubtitles'` or `'custom'`.
  final String provider;
  final String downloadUrl;

  /// OpenSubtitles v1 numeric `file_id` used for `/api/v1/download`.
  final int? fileId;
  final int? downloadCount;
  final double? rating;
  final String? releaseName;
}

/// Downloaded online subtitle payload.
class DownloadedSubtitlePayload {
  const DownloadedSubtitlePayload({
    required this.content,
    required this.format,
    required this.suggestedFileName,
  });

  final String content;
  final String format;
  final String suggestedFileName;
}

/// Per-series / per-work intro & outro skip offsets (in seconds).
class VideoSkipConfig {
  const VideoSkipConfig({
    this.introSeconds = 0,
    this.outroSeconds = 0,
  });

  final int introSeconds;
  final int outroSeconds;

  bool get hasIntro => introSeconds > 0;
  bool get hasOutro => outroSeconds > 0;
  bool get isEmpty => introSeconds <= 0 && outroSeconds <= 0;

  VideoSkipConfig copyWith({int? introSeconds, int? outroSeconds}) =>
      VideoSkipConfig(
        introSeconds: (introSeconds ?? this.introSeconds).clamp(0, 600),
        outroSeconds: (outroSeconds ?? this.outroSeconds).clamp(0, 600),
      );

  Map<String, dynamic> toJson() => {
        'intro': introSeconds,
        'outro': outroSeconds,
      };

  factory VideoSkipConfig.fromJson(Map<String, dynamic> json) =>
      VideoSkipConfig(
        introSeconds: ((json['intro'] as num?)?.toInt() ?? 0).clamp(0, 600),
        outroSeconds: ((json['outro'] as num?)?.toInt() ?? 0).clamp(0, 600),
      );

  @override
  bool operator ==(Object other) =>
      other is VideoSkipConfig &&
      other.introSeconds == introSeconds &&
      other.outroSeconds == outroSeconds;

  @override
  int get hashCode => Object.hash(introSeconds, outroSeconds);
}

enum VideoSkipTrigger { none, skipIntro, skipOutroToNext }

/// Pure testable decision helper determining whether the current playback
/// position should auto-skip the intro or advance past the outro.
VideoSkipTrigger evaluateVideoSkipTiming({
  required VideoSkipConfig config,
  required Duration position,
  required Duration duration,
  required bool appliedIntroSkip,
  required bool appliedOutroSkip,
  required bool hasSavedResumeBeyondIntro,
  required bool hasNextEpisode,
  required bool autoPlayNextEpisode,
}) {
  final totalSec = duration.inSeconds;
  if (totalSec <= 20) return VideoSkipTrigger.none;

  if (!appliedIntroSkip &&
      !hasSavedResumeBeyondIntro &&
      config.hasIntro &&
      config.introSeconds + 15 < totalSec &&
      position.inSeconds < config.introSeconds) {
    return VideoSkipTrigger.skipIntro;
  }

  if (!appliedOutroSkip &&
      hasNextEpisode &&
      autoPlayNextEpisode &&
      config.hasOutro &&
      totalSec > config.introSeconds + config.outroSeconds + 15 &&
      position.inSeconds >= totalSec - config.outroSeconds) {
    return VideoSkipTrigger.skipOutroToNext;
  }

  return VideoSkipTrigger.none;
}

/// Countdown is tied to media time, including an enabled outro boundary.
int? episodeCountdown({
  required VideoSkipConfig config,
  required Duration position,
  required Duration duration,
}) {
  if (duration.inSeconds < 2 || position <= Duration.zero) return null;
  final skipOutro = config.hasOutro &&
      duration.inSeconds > 20 &&
      duration.inSeconds > config.introSeconds + config.outroSeconds + 15;
  final end = skipOutro
      ? Duration(seconds: duration.inSeconds - config.outroSeconds)
      : duration;
  final ms = (end - position).inMilliseconds;
  if (ms > 10000 || ms < -1500) return null;
  return ms <= 0 ? 0 : (ms / 1000).ceil();
}

enum SubtitleStyleMode { original, scaled, custom }

/// Persistent preferences for the built-in `media_kit` video player, danmaku
/// engine, custom speeds, hardware decode, per-work skip intro/outro, and
/// online subtitle search.
class VideoPlayerSettings {
  static const List<double> defaultSpeedPresets = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
    2.5,
    3.0,
  ];

  static const Set<String> validHwdecModes = {'auto', 'auto-safe', 'no'};
  static const int _maxSkipEntries = 500;

  static String normalizeHwdecMode(String raw) {
    final trimmed = raw.trim().toLowerCase();
    return validHwdecModes.contains(trimmed) ? trimmed : 'auto';
  }

  const VideoPlayerSettings({
    this.useBuiltInPlayer = true,
    this.defaultPlaybackRate = 1.0,
    this.customSpeedPresets = defaultSpeedPresets,
    this.volume = 100.0,
    this.autoPlayNextEpisode = true,
    this.rememberPlaybackProgress = true,
    this.danmakuEnabled = true,
    this.danmakuHeatmapEnabled = true,
    this.danmakuOpacity = 0.85,
    this.danmakuFontSize = 22.0,
    this.danmakuAreaFraction = 0.75,
    this.danmakuSpeedSeconds = 9.0,
    this.danmakuHideTop = false,
    this.danmakuHideBottom = false,
    this.danmakuBlockKeywords = const [],
    this.danmakuSources = const [],
    this.openSubtitlesApiKey = '',
    this.customSubtitleApiUrl = '',
    this.subtitleStyleMode = SubtitleStyleMode.original,
    this.subtitleScale = 1.0,
    this.subtitleFont = 'Microsoft YaHei UI',
    this.subtitleColor = 0xFFFFFF,
    this.subtitleOutline = 2.0,
    this.subtitleFontSize = 36.0,
    this.subtitleBottomPadding = 28.0,
    this.aspectRatioMode = 'auto',
    this.hwdecMode = 'auto',
    this.screenshotDirectory = '',
    this.skipIntroOutroByWork = const {},
    this.filterHlsAds = true,
    this.pipWidth = 420.0,
    this.pipHeight = 236.0,
  });

  final bool useBuiltInPlayer;
  final double defaultPlaybackRate;
  final List<double> customSpeedPresets;
  final double volume;
  final bool autoPlayNextEpisode;
  final bool rememberPlaybackProgress;

  // Danmaku appearance & sources
  final bool danmakuEnabled;
  final bool danmakuHeatmapEnabled;
  final double danmakuOpacity;
  final double danmakuFontSize;
  final double danmakuAreaFraction;
  final double danmakuSpeedSeconds;
  final bool danmakuHideTop;
  final bool danmakuHideBottom;
  final List<String> danmakuBlockKeywords;
  final List<DanmakuSourceConfig> danmakuSources;

  // Subtitle search & styling
  final String openSubtitlesApiKey;
  final String customSubtitleApiUrl;
  final SubtitleStyleMode subtitleStyleMode;
  final double subtitleScale;
  final String subtitleFont;
  final int subtitleColor;
  final double subtitleOutline;
  final double subtitleFontSize;
  final double subtitleBottomPadding;
  final String aspectRatioMode;

  // Hardware/software decoding, screenshot directory & per-work skip rules
  final String hwdecMode;
  final String screenshotDirectory;
  final Map<String, VideoSkipConfig> skipIntroOutroByWork;
  final bool filterHlsAds;
  final double pipWidth;
  final double pipHeight;

  bool get hasOpenSubtitlesKey => openSubtitlesApiKey.trim().isNotEmpty;
  bool get hasCustomSubtitleApi => customSubtitleApiUrl.trim().isNotEmpty;
  List<DanmakuSourceConfig> get enabledDanmakuSources =>
      danmakuSources.where((s) => s.enabled && s.baseUrl.trim().isNotEmpty).toList();

  VideoSkipConfig skipConfigForWork(String workKey) =>
      skipIntroOutroByWork[workKey] ?? const VideoSkipConfig();

  VideoPlayerSettings withWorkSkipConfig(
    String workKey,
    VideoSkipConfig config,
  ) {
    final trimmedKey = workKey.trim();
    if (trimmedKey.isEmpty) return this;
    final next = Map<String, VideoSkipConfig>.from(skipIntroOutroByWork);
    next.remove(trimmedKey);
    if (!config.isEmpty) {
      next[trimmedKey] = config;
      while (next.length > _maxSkipEntries) {
        next.remove(next.keys.first);
      }
    }
    return copyWith(skipIntroOutroByWork: next);
  }

  VideoPlayerSettings copyWith({
    bool? useBuiltInPlayer,
    double? defaultPlaybackRate,
    List<double>? customSpeedPresets,
    double? volume,
    bool? autoPlayNextEpisode,
    bool? rememberPlaybackProgress,
    bool? danmakuEnabled,
    bool? danmakuHeatmapEnabled,
    double? danmakuOpacity,
    double? danmakuFontSize,
    double? danmakuAreaFraction,
    double? danmakuSpeedSeconds,
    bool? danmakuHideTop,
    bool? danmakuHideBottom,
    List<String>? danmakuBlockKeywords,
    List<DanmakuSourceConfig>? danmakuSources,
    String? openSubtitlesApiKey,
    String? customSubtitleApiUrl,
    SubtitleStyleMode? subtitleStyleMode,
    double? subtitleScale,
    String? subtitleFont,
    int? subtitleColor,
    double? subtitleOutline,
    double? subtitleFontSize,
    double? subtitleBottomPadding,
    String? aspectRatioMode,
    String? hwdecMode,
    String? screenshotDirectory,
    Map<String, VideoSkipConfig>? skipIntroOutroByWork,
    bool? filterHlsAds,
    double? pipWidth,
    double? pipHeight,
  }) {
    return VideoPlayerSettings(
      useBuiltInPlayer: useBuiltInPlayer ?? this.useBuiltInPlayer,
      defaultPlaybackRate:
          (defaultPlaybackRate ?? this.defaultPlaybackRate).clamp(0.25, 4.0),
      customSpeedPresets: customSpeedPresets ?? this.customSpeedPresets,
      volume: (volume ?? this.volume).clamp(0.0, 100.0),
      autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
      rememberPlaybackProgress:
          rememberPlaybackProgress ?? this.rememberPlaybackProgress,
      danmakuEnabled: danmakuEnabled ?? this.danmakuEnabled,
      danmakuHeatmapEnabled:
          danmakuHeatmapEnabled ?? this.danmakuHeatmapEnabled,
      danmakuOpacity:
          (danmakuOpacity ?? this.danmakuOpacity).clamp(0.2, 1.0),
      danmakuFontSize:
          (danmakuFontSize ?? this.danmakuFontSize).clamp(14.0, 38.0),
      danmakuAreaFraction:
          (danmakuAreaFraction ?? this.danmakuAreaFraction).clamp(0.25, 1.0),
      danmakuSpeedSeconds:
          (danmakuSpeedSeconds ?? this.danmakuSpeedSeconds).clamp(4.0, 18.0),
      danmakuHideTop: danmakuHideTop ?? this.danmakuHideTop,
      danmakuHideBottom: danmakuHideBottom ?? this.danmakuHideBottom,
      danmakuBlockKeywords: danmakuBlockKeywords ?? this.danmakuBlockKeywords,
      danmakuSources: danmakuSources ?? this.danmakuSources,
      openSubtitlesApiKey: openSubtitlesApiKey ?? this.openSubtitlesApiKey,
      customSubtitleApiUrl: customSubtitleApiUrl ?? this.customSubtitleApiUrl,
      subtitleStyleMode: subtitleStyleMode ?? this.subtitleStyleMode,
      subtitleScale: (subtitleScale ?? this.subtitleScale).clamp(0.5, 2.0),
      subtitleFont: subtitleFont?.trim().isNotEmpty == true
          ? subtitleFont!.trim()
          : this.subtitleFont,
      subtitleColor: (subtitleColor ?? this.subtitleColor) & 0xFFFFFF,
      subtitleOutline: (subtitleOutline ?? this.subtitleOutline).clamp(0.0, 8.0),
      subtitleFontSize:
          (subtitleFontSize ?? this.subtitleFontSize).clamp(18.0, 64.0),
      subtitleBottomPadding:
          (subtitleBottomPadding ?? this.subtitleBottomPadding)
              .clamp(8.0, 120.0),
      aspectRatioMode: aspectRatioMode ?? this.aspectRatioMode,
      hwdecMode: normalizeHwdecMode(hwdecMode ?? this.hwdecMode),
      screenshotDirectory: screenshotDirectory ?? this.screenshotDirectory,
      skipIntroOutroByWork:
          skipIntroOutroByWork ?? this.skipIntroOutroByWork,
      filterHlsAds: filterHlsAds ?? this.filterHlsAds,
      pipWidth: (pipWidth ?? this.pipWidth).clamp(320.0, 960.0),
      pipHeight: (pipHeight ?? this.pipHeight).clamp(180.0, 540.0),
    );
  }

  Map<String, dynamic> toJson() => {
        'useBuiltInPlayer': useBuiltInPlayer,
        'defaultPlaybackRate': defaultPlaybackRate,
        'customSpeedPresets': customSpeedPresets,
        'volume': volume,
        'autoPlayNextEpisode': autoPlayNextEpisode,
        'rememberPlaybackProgress': rememberPlaybackProgress,
        'danmakuEnabled': danmakuEnabled,
        'danmakuHeatmapEnabled': danmakuHeatmapEnabled,
        'danmakuOpacity': danmakuOpacity,
        'danmakuFontSize': danmakuFontSize,
        'danmakuAreaFraction': danmakuAreaFraction,
        'danmakuSpeedSeconds': danmakuSpeedSeconds,
        'danmakuHideTop': danmakuHideTop,
        'danmakuHideBottom': danmakuHideBottom,
        'danmakuBlockKeywords': danmakuBlockKeywords,
        'danmakuSources': danmakuSources.map((s) => s.toJson()).toList(),
        'openSubtitlesApiKey': openSubtitlesApiKey,
        'customSubtitleApiUrl': customSubtitleApiUrl,
        'subtitleStyleMode': subtitleStyleMode.name,
        'subtitleScale': subtitleScale,
        'subtitleFont': subtitleFont,
        'subtitleColor': subtitleColor,
        'subtitleOutline': subtitleOutline,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBottomPadding': subtitleBottomPadding,
        'aspectRatioMode': aspectRatioMode,
        'hwdecMode': normalizeHwdecMode(hwdecMode),
        if (screenshotDirectory.trim().isNotEmpty)
          'screenshotDirectory': screenshotDirectory.trim(),
        if (skipIntroOutroByWork.isNotEmpty)
          'skipIntroOutroByWork': {
            for (final e in skipIntroOutroByWork.entries)
              if (!e.value.isEmpty) e.key: e.value.toJson(),
          },
        'filterHlsAds': filterHlsAds,
        'pipWidth': pipWidth,
        'pipHeight': pipHeight,
      };

  factory VideoPlayerSettings.fromJson(Map<String, dynamic> json) {
    final rawPresets = json['customSpeedPresets'];
    final presets = <double>[];
    if (rawPresets is List) {
      for (final v in rawPresets) {
        if (v is num) {
          final clamped = double.parse(v.toDouble().clamp(0.25, 4.0).toStringAsFixed(2));
          if (!presets.contains(clamped)) presets.add(clamped);
        }
      }
      presets.sort();
    }

    final rawKeywords = json['danmakuBlockKeywords'];
    final keywords = rawKeywords is List
        ? rawKeywords
            .whereType<String>()
            .map((k) => k.trim())
            .where((k) => k.isNotEmpty)
            .toList()
        : const <String>[];

    final rawSources = json['danmakuSources'];
    final sources = <DanmakuSourceConfig>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        if (item is Map<String, dynamic>) {
          final parsed = DanmakuSourceConfig.fromJson(item);
          if (parsed.baseUrl.trim().isNotEmpty) sources.add(parsed);
        }
      }
    }

    final skipMap = <String, VideoSkipConfig>{};
    final rawSkips = json['skipIntroOutroByWork'];
    if (rawSkips is Map) {
      rawSkips.forEach((k, v) {
        if (k is String && k.trim().isNotEmpty && v is Map) {
          final cfg = VideoSkipConfig.fromJson(Map<String, dynamic>.from(v));
          if (!cfg.isEmpty) skipMap[k.trim()] = cfg;
        }
      });
    }

    return VideoPlayerSettings(
      useBuiltInPlayer: json['useBuiltInPlayer'] as bool? ?? true,
      defaultPlaybackRate:
          ((json['defaultPlaybackRate'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.25, 4.0),
      customSpeedPresets: presets.isNotEmpty ? presets : defaultSpeedPresets,
      volume: ((json['volume'] as num?)?.toDouble() ?? 100.0).clamp(0.0, 100.0),
      autoPlayNextEpisode: json['autoPlayNextEpisode'] as bool? ?? true,
      rememberPlaybackProgress:
          json['rememberPlaybackProgress'] as bool? ?? true,
      danmakuEnabled: json['danmakuEnabled'] as bool? ?? true,
      danmakuHeatmapEnabled: json['danmakuHeatmapEnabled'] as bool? ?? true,
      danmakuOpacity:
          ((json['danmakuOpacity'] as num?)?.toDouble() ?? 0.85)
              .clamp(0.2, 1.0),
      danmakuFontSize:
          ((json['danmakuFontSize'] as num?)?.toDouble() ?? 22.0)
              .clamp(14.0, 38.0),
      danmakuAreaFraction:
          ((json['danmakuAreaFraction'] as num?)?.toDouble() ?? 0.75)
              .clamp(0.25, 1.0),
      danmakuSpeedSeconds:
          ((json['danmakuSpeedSeconds'] as num?)?.toDouble() ?? 9.0)
              .clamp(4.0, 18.0),
      danmakuHideTop: json['danmakuHideTop'] as bool? ?? false,
      danmakuHideBottom: json['danmakuHideBottom'] as bool? ?? false,
      danmakuBlockKeywords: keywords,
      danmakuSources: sources,
      openSubtitlesApiKey: json['openSubtitlesApiKey'] as String? ?? '',
      customSubtitleApiUrl: json['customSubtitleApiUrl'] as String? ?? '',
      subtitleStyleMode: SubtitleStyleMode.values.firstWhere(
        (mode) => mode.name == json['subtitleStyleMode'],
        orElse: () => SubtitleStyleMode.original,
      ),
      subtitleScale:
          ((json['subtitleScale'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
      subtitleFont: switch (json['subtitleFont']) {
        final String font when font.trim().isNotEmpty => font.trim(),
        _ => 'Microsoft YaHei UI',
      },
      subtitleColor: ((json['subtitleColor'] as int?) ?? 0xFFFFFF) & 0xFFFFFF,
      subtitleOutline:
          ((json['subtitleOutline'] as num?)?.toDouble() ?? 2.0).clamp(0.0, 8.0),
      subtitleFontSize:
          ((json['subtitleFontSize'] as num?)?.toDouble() ?? 36.0)
              .clamp(18.0, 64.0),
      subtitleBottomPadding:
          ((json['subtitleBottomPadding'] as num?)?.toDouble() ?? 28.0)
              .clamp(8.0, 120.0),
      aspectRatioMode: json['aspectRatioMode'] as String? ?? 'auto',
      hwdecMode: normalizeHwdecMode(json['hwdecMode'] as String? ?? 'auto'),
      screenshotDirectory: json['screenshotDirectory'] as String? ?? '',
      skipIntroOutroByWork: skipMap,
      filterHlsAds: json['filterHlsAds'] as bool? ?? true,
      pipWidth: ((json['pipWidth'] as num?)?.toDouble() ?? 420.0)
          .clamp(320.0, 960.0),
      pipHeight: ((json['pipHeight'] as num?)?.toDouble() ?? 236.0)
          .clamp(180.0, 540.0),
    );
  }
}
