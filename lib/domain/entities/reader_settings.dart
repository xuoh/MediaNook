import '../../core/constants/app_info.dart';
import 'ai_assistant_entities.dart';
import 'audio_player_entities.dart';
import 'media_enums.dart';
import 'online_source_entities.dart';
import 'video_player_entities.dart';

export 'ai_assistant_entities.dart';
export 'audio_player_entities.dart';
export 'video_player_entities.dart';

const Object _unset = Object();

/// User-defined custom reader color theme created via the full-spectrum color picker.
class CustomReaderTheme {
  const CustomReaderTheme({
    required this.id,
    required this.name,
    required this.backgroundArgb,
    this.foregroundArgb,
  });

  final String id;
  final String name;
  final int backgroundArgb;

  /// Optional custom prose/UI ink color. When null, automatically computed
  /// from [backgroundArgb] relative luminance for crisp contrast.
  final int? foregroundArgb;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bg': backgroundArgb,
        if (foregroundArgb != null) 'fg': foregroundArgb,
      };

  factory CustomReaderTheme.fromJson(Map<String, dynamic> json) {
    return CustomReaderTheme(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '自定义主题',
      backgroundArgb: (json['bg'] as num?)?.toInt() ?? 0xFFFFFFFF,
      foregroundArgb: (json['fg'] as num?)?.toInt(),
    );
  }
}

class ComicReaderSettings {
  const ComicReaderSettings({
    this.readingMode = ComicReadingMode.singlePage,
    this.direction = ComicReadingDirection.rtl,
    this.fitMode = ComicFitMode.contain,
    this.separateCoverPage = true,
    this.autoSingleWideSpread = true,
  });

  final ComicReadingMode readingMode;
  final ComicReadingDirection direction;
  final ComicFitMode fitMode;
  final bool separateCoverPage;
  final bool autoSingleWideSpread;

  ComicReaderSettings copyWith({
    ComicReadingMode? readingMode,
    ComicReadingDirection? direction,
    ComicFitMode? fitMode,
    bool? separateCoverPage,
    bool? autoSingleWideSpread,
  }) {
    return ComicReaderSettings(
      readingMode: readingMode ?? this.readingMode,
      direction: direction ?? this.direction,
      fitMode: fitMode ?? this.fitMode,
      separateCoverPage: separateCoverPage ?? this.separateCoverPage,
      autoSingleWideSpread: autoSingleWideSpread ?? this.autoSingleWideSpread,
    );
  }

  Map<String, dynamic> toJson() => {
        'readingMode': readingMode.value,
        'direction': direction.value,
        'fitMode': fitMode.value,
        'separateCoverPage': separateCoverPage,
        'autoSingleWideSpread': autoSingleWideSpread,
      };

  factory ComicReaderSettings.fromJson(Map<String, dynamic> json) {
    return ComicReaderSettings(
      readingMode:
          ComicReadingMode.fromValue(json['readingMode'] as String? ?? 'single'),
      direction:
          ComicReadingDirection.fromValue(json['direction'] as String? ?? 'rtl'),
      fitMode: ComicFitMode.fromValue(json['fitMode'] as String? ?? 'contain'),
      separateCoverPage: json['separateCoverPage'] as bool? ?? true,
      autoSingleWideSpread: json['autoSingleWideSpread'] as bool? ?? true,
    );
  }
}

class ReflowReaderSettings {
  const ReflowReaderSettings({
    this.mode = BookReflowMode.singlePage,
    this.fontFamily = 'Microsoft YaHei UI',
    this.fontSize = 18.0,
    this.lineHeight = 1.8,
    this.letterSpacing = 0.3,
    this.paragraphSpacing = 16.0,
    this.maxColumnWidth = 780.0,
    this.themePreset = ReaderThemePreset.light,
    this.customBackgroundArgb,
    this.customForegroundArgb,
    this.activeCustomThemeId,
    this.savedCustomThemes = const [],
    this.autoHidePanels = true,
  });

  final BookReflowMode mode;
  final String fontFamily;
  final double fontSize;
  final double lineHeight;
  final double letterSpacing;
  final double paragraphSpacing;
  final double maxColumnWidth;
  final ReaderThemePreset themePreset;

  /// Arbitrary ARGB background color chosen in the color picker (overrides [themePreset] when non-null).
  final int? customBackgroundArgb;

  /// Optional ARGB text color chosen in the color picker.
  final int? customForegroundArgb;

  /// ID of the currently active [CustomReaderTheme], if any.
  final String? activeCustomThemeId;

  /// User-saved custom color themes.
  final List<CustomReaderTheme> savedCustomThemes;

  /// Whether Left TOC, Right Inspector, and Bottom Progress Pill auto-hide
  /// and reveal automatically when moving the mouse near screen edges.
  final bool autoHidePanels;

  ReflowReaderSettings copyWith({
    BookReflowMode? mode,
    String? fontFamily,
    double? fontSize,
    double? lineHeight,
    double? letterSpacing,
    double? paragraphSpacing,
    double? maxColumnWidth,
    ReaderThemePreset? themePreset,
    Object? customBackgroundArgb = _unset,
    Object? customForegroundArgb = _unset,
    Object? activeCustomThemeId = _unset,
    List<CustomReaderTheme>? savedCustomThemes,
    bool? autoHidePanels,
  }) {
    return ReflowReaderSettings(
      mode: mode ?? this.mode,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      maxColumnWidth: maxColumnWidth ?? this.maxColumnWidth,
      themePreset: themePreset ?? this.themePreset,
      customBackgroundArgb: identical(customBackgroundArgb, _unset)
          ? this.customBackgroundArgb
          : customBackgroundArgb as int?,
      customForegroundArgb: identical(customForegroundArgb, _unset)
          ? this.customForegroundArgb
          : customForegroundArgb as int?,
      activeCustomThemeId: identical(activeCustomThemeId, _unset)
          ? this.activeCustomThemeId
          : activeCustomThemeId as String?,
      savedCustomThemes: savedCustomThemes ?? this.savedCustomThemes,
      autoHidePanels: autoHidePanels ?? this.autoHidePanels,
    );
  }

  /// Selects a built-in preset and clears any active custom color override.
  ReflowReaderSettings selectBuiltInPreset(ReaderThemePreset preset) {
    return copyWith(
      themePreset: preset,
      customBackgroundArgb: null,
      customForegroundArgb: null,
      activeCustomThemeId: null,
    );
  }

  /// Selects a saved [CustomReaderTheme].
  ReflowReaderSettings selectCustomTheme(CustomReaderTheme theme) {
    return copyWith(
      customBackgroundArgb: theme.backgroundArgb,
      customForegroundArgb: theme.foregroundArgb,
      activeCustomThemeId: theme.id,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.value,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'letterSpacing': letterSpacing,
        'paragraphSpacing': paragraphSpacing,
        'maxColumnWidth': maxColumnWidth,
        'themePreset': themePreset.value,
        if (customBackgroundArgb != null) 'customBg': customBackgroundArgb,
        if (customForegroundArgb != null) 'customFg': customForegroundArgb,
        if (activeCustomThemeId != null) 'activeCustomId': activeCustomThemeId,
        if (savedCustomThemes.isNotEmpty)
          'savedThemes': savedCustomThemes.map((t) => t.toJson()).toList(),
        'autoHidePanels': autoHidePanels,
      };

  factory ReflowReaderSettings.fromJson(Map<String, dynamic> json) {
    final rawSaved = json['savedThemes'];
    final parsedThemes = <CustomReaderTheme>[];
    if (rawSaved is List) {
      for (final e in rawSaved) {
        if (e is Map<String, dynamic>) {
          parsedThemes.add(CustomReaderTheme.fromJson(e));
        }
      }
    }

    return ReflowReaderSettings(
      mode: BookReflowMode.fromValue(json['mode'] as String? ?? 'single'),
      fontFamily: json['fontFamily'] as String? ?? 'Microsoft YaHei UI',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 18.0,
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 1.8,
      letterSpacing: (json['letterSpacing'] as num?)?.toDouble() ?? 0.3,
      paragraphSpacing: (json['paragraphSpacing'] as num?)?.toDouble() ?? 16.0,
      maxColumnWidth: (json['maxColumnWidth'] as num?)?.toDouble() ?? 780.0,
      themePreset:
          ReaderThemePreset.fromValue(json['themePreset'] as String? ?? 'light'),
      customBackgroundArgb: (json['customBg'] as num?)?.toInt(),
      customForegroundArgb: (json['customFg'] as num?)?.toInt(),
      activeCustomThemeId: json['activeCustomId'] as String?,
      savedCustomThemes: parsedThemes,
      autoHidePanels: json['autoHidePanels'] as bool? ?? true,
    );
  }
}

class PdfReaderSettings {
  const PdfReaderSettings({
    this.layoutMode = PdfLayoutMode.continuous,
  });

  final PdfLayoutMode layoutMode;

  PdfReaderSettings copyWith({PdfLayoutMode? layoutMode}) =>
      PdfReaderSettings(layoutMode: layoutMode ?? this.layoutMode);

  Map<String, dynamic> toJson() => {'layoutMode': layoutMode.value};

  factory PdfReaderSettings.fromJson(Map<String, dynamic> json) {
    return PdfReaderSettings(
      layoutMode:
          PdfLayoutMode.fromValue(json['layoutMode'] as String? ?? 'continuous'),
    );
  }
}

/// Preferred metadata scraping source for the Video Poster Wall.
enum VideoScraperSource {
  auto('auto'),
  tmdb('tmdb'),
  bangumi('bangumi');

  const VideoScraperSource(this.value);
  final String value;

  static VideoScraperSource fromValue(String value) =>
      VideoScraperSource.values.firstWhere(
        (e) => e.value == value,
        orElse: () => VideoScraperSource.auto,
      );
}

/// Configuration for TMDB + Bangumi dual-source video metadata scraping and
/// optional Kodi/Jellyfin `.nfo` + `poster.jpg` sidecar export.
class VideoScraperSettings {
  const VideoScraperSettings({
    this.tmdbApiKey = '',
    this.preferredSource = VideoScraperSource.auto,
    this.tmdbApiBaseUrl = '',
    this.tmdbImageBaseUrl = '',
    this.httpProxy = '',
    this.language = 'zh-CN',
    this.exportNfoAndPoster = false,
  });

  /// Accepts either a 32-char TMDB v3 API Key or a v4 Read Access Token (`eyJ...`).
  final String tmdbApiKey;
  final VideoScraperSource preferredSource;

  /// Optional mirror/proxy base URL (empty -> `https://api.themoviedb.org/3`).
  final String tmdbApiBaseUrl;

  /// Optional image mirror base URL (empty -> `https://image.tmdb.org/t/p`).
  final String tmdbImageBaseUrl;

  /// Optional HTTP proxy (e.g. `http://127.0.0.1:7890` or `127.0.0.1:7890`).
  final String httpProxy;
  final String language;

  /// When `true`, writes standard `.nfo` + `poster.jpg` (+ `fanart.jpg`) into
  /// the video's folder alongside caching in MediaNook.
  final bool exportNfoAndPoster;

  bool get hasTmdbKey => tmdbApiKey.trim().isNotEmpty;

  String get effectiveTmdbApiBase =>
      tmdbApiBaseUrl.trim().isEmpty
          ? 'https://api.themoviedb.org/3'
          : tmdbApiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  String get effectiveTmdbImageBase =>
      tmdbImageBaseUrl.trim().isEmpty
          ? 'https://image.tmdb.org/t/p'
          : tmdbImageBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  VideoScraperSettings copyWith({
    String? tmdbApiKey,
    VideoScraperSource? preferredSource,
    String? tmdbApiBaseUrl,
    String? tmdbImageBaseUrl,
    String? httpProxy,
    String? language,
    bool? exportNfoAndPoster,
  }) {
    return VideoScraperSettings(
      tmdbApiKey: tmdbApiKey ?? this.tmdbApiKey,
      preferredSource: preferredSource ?? this.preferredSource,
      tmdbApiBaseUrl: tmdbApiBaseUrl ?? this.tmdbApiBaseUrl,
      tmdbImageBaseUrl: tmdbImageBaseUrl ?? this.tmdbImageBaseUrl,
      httpProxy: httpProxy ?? this.httpProxy,
      language: language ?? this.language,
      exportNfoAndPoster: exportNfoAndPoster ?? this.exportNfoAndPoster,
    );
  }

  Map<String, dynamic> toJson() => {
        'tmdbApiKey': tmdbApiKey,
        'preferredSource': preferredSource.value,
        'tmdbApiBaseUrl': tmdbApiBaseUrl,
        'tmdbImageBaseUrl': tmdbImageBaseUrl,
        'httpProxy': httpProxy,
        'language': language,
        'exportNfoAndPoster': exportNfoAndPoster,
      };

  factory VideoScraperSettings.fromJson(Map<String, dynamic> json) {
    return VideoScraperSettings(
      tmdbApiKey: json['tmdbApiKey'] as String? ?? '',
      preferredSource: VideoScraperSource.fromValue(
        json['preferredSource'] as String? ?? 'auto',
      ),
      tmdbApiBaseUrl: json['tmdbApiBaseUrl'] as String? ?? '',
      tmdbImageBaseUrl: json['tmdbImageBaseUrl'] as String? ?? '',
      httpProxy: json['httpProxy'] as String? ?? '',
      language: json['language'] as String? ?? 'zh-CN',
      exportNfoAndPoster: json['exportNfoAndPoster'] as bool? ?? false,
    );
  }
}

/// Settings governing custom JSON online rule execution (sandboxed QuickJS
/// runtime + Windows system proxy auto-follow).
class OnlineSourceSettings {
  const OnlineSourceSettings({
    this.enableJsSandbox = true,
    this.allowJsNetwork = true,
    this.followSystemProxy = true,
    this.jsTimeoutMs = 3000,
    this.preferredAudioQuality = OnlineAudioQuality.auto,
    this.enableLxMusicResolver = true,
  });

  /// Enables isolated QuickJS execution for Legado `@js:` / `<js>` / `{{expr}}`
  /// rules and symmetric crypto shims (zero filesystem/OS APIs).
  final bool enableJsSandbox;

  /// Allows sandboxed JS rules to call `java.ajax` / `java.get` / `java.post`
  /// on public HTTP(S) hosts (strictly blocking loopback & private IPs).
  final bool allowJsNetwork;

  /// When manual `httpProxy` is left blank, automatically reads Windows system
  /// proxy settings for online sources, video scraper, danmaku, and subtitles.
  final bool followSystemProxy;

  /// Per-script execution timeout in milliseconds (clamped 1000..15000).
  final int jsTimeoutMs;

  /// Preferred playback audio quality for online music engines (MusicFree &
  /// LX Music custom source resolvers).
  final OnlineAudioQuality preferredAudioQuality;

  /// Automatically invokes enabled LX Music (`.js`) custom sources for
  /// lossless/high-quality stream upgrade and cross-source playback fallback.
  final bool enableLxMusicResolver;

  OnlineSourceSettings copyWith({
    bool? enableJsSandbox,
    bool? allowJsNetwork,
    bool? followSystemProxy,
    int? jsTimeoutMs,
    OnlineAudioQuality? preferredAudioQuality,
    bool? enableLxMusicResolver,
  }) {
    return OnlineSourceSettings(
      enableJsSandbox: enableJsSandbox ?? this.enableJsSandbox,
      allowJsNetwork: allowJsNetwork ?? this.allowJsNetwork,
      followSystemProxy: followSystemProxy ?? this.followSystemProxy,
      jsTimeoutMs: (jsTimeoutMs ?? this.jsTimeoutMs).clamp(1000, 15000),
      preferredAudioQuality:
          preferredAudioQuality ?? this.preferredAudioQuality,
      enableLxMusicResolver:
          enableLxMusicResolver ?? this.enableLxMusicResolver,
    );
  }

  Map<String, dynamic> toJson() => {
        'enableJsSandbox': enableJsSandbox,
        'allowJsNetwork': allowJsNetwork,
        'followSystemProxy': followSystemProxy,
        'jsTimeoutMs': jsTimeoutMs,
        'preferredAudioQuality': preferredAudioQuality.value,
        'enableLxMusicResolver': enableLxMusicResolver,
      };

  factory OnlineSourceSettings.fromJson(Map<String, dynamic> json) {
    return OnlineSourceSettings(
      enableJsSandbox: json['enableJsSandbox'] as bool? ?? true,
      allowJsNetwork: json['allowJsNetwork'] as bool? ?? true,
      followSystemProxy: json['followSystemProxy'] as bool? ?? true,
      jsTimeoutMs:
          ((json['jsTimeoutMs'] as num?)?.toInt() ?? 3000).clamp(1000, 15000),
      preferredAudioQuality: OnlineAudioQuality.fromValue(
        json['preferredAudioQuality'] as String?,
      ),
      enableLxMusicResolver: json['enableLxMusicResolver'] as bool? ?? true,
    );
  }
}

/// Persistent configuration for standard WebDAV cloud sync (Nutstore, Nextcloud,
/// Alist, Synology, etc.). Password is encrypted at rest via Windows DPAPI and
/// stripped during Fail-Closed backup exports.
class WebDavSyncSettings {
  const WebDavSyncSettings({
    this.enabled = false,
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.remoteDir = '/MediaNook',
    this.autoSyncOnStartup = false,
    this.lastSyncedAtMs = 0,
    this.lastSyncSummary = '',
  });

  final bool enabled;
  final String serverUrl;
  final String username;
  final String password;
  final String remoteDir;
  final bool autoSyncOnStartup;
  final int lastSyncedAtMs;
  final String lastSyncSummary;

  bool get isConfigured =>
      serverUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  WebDavSyncSettings copyWith({
    bool? enabled,
    String? serverUrl,
    String? username,
    String? password,
    String? remoteDir,
    bool? autoSyncOnStartup,
    int? lastSyncedAtMs,
    String? lastSyncSummary,
  }) =>
      WebDavSyncSettings(
        enabled: enabled ?? this.enabled,
        serverUrl: serverUrl ?? this.serverUrl,
        username: username ?? this.username,
        password: password ?? this.password,
        remoteDir: remoteDir ?? this.remoteDir,
        autoSyncOnStartup: autoSyncOnStartup ?? this.autoSyncOnStartup,
        lastSyncedAtMs: lastSyncedAtMs ?? this.lastSyncedAtMs,
        lastSyncSummary: lastSyncSummary ?? this.lastSyncSummary,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'serverUrl': serverUrl.trim(),
        'username': username.trim(),
        'password': password,
        'remoteDir': remoteDir.trim().isEmpty ? '/MediaNook' : remoteDir.trim(),
        'autoSyncOnStartup': autoSyncOnStartup,
        if (lastSyncedAtMs > 0) 'lastSyncedAtMs': lastSyncedAtMs,
        if (lastSyncSummary.isNotEmpty) 'lastSyncSummary': lastSyncSummary,
      };

  factory WebDavSyncSettings.fromJson(Map<String, dynamic> json) =>
      WebDavSyncSettings(
        enabled: json['enabled'] as bool? ?? false,
        serverUrl: json['serverUrl'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        remoteDir: (json['remoteDir'] as String?)?.trim().isNotEmpty == true
            ? (json['remoteDir'] as String).trim()
            : '/MediaNook',
        autoSyncOnStartup: json['autoSyncOnStartup'] as bool? ?? false,
        lastSyncedAtMs: (json['lastSyncedAtMs'] as num?)?.toInt() ?? 0,
        lastSyncSummary: json['lastSyncSummary'] as String? ?? '',
      );
}

/// Policy applied when the user clicks the main window close button (`×` / `Alt+F4`).
enum WindowCloseBehavior {
  exit('exit'),
  trayWhenPlaying('tray_when_playing'),
  alwaysTray('always_tray');

  const WindowCloseBehavior(this.value);
  final String value;

  static WindowCloseBehavior fromValue(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    return WindowCloseBehavior.values.firstWhere(
      (e) => e.value == v,
      orElse: () => WindowCloseBehavior.trayWhenPlaying,
    );
  }
}

class AppSettings {
  /// Monotonically incremented when scanner metadata/chapter extraction gains
  /// new persistent fields so existing libraries auto-backfill once on startup.
  static const int currentMetadataSyncVersion = 3;

  const AppSettings({
    this.themePreference = AppThemePreference.system,
    this.localePreference = AppLocalePreference.zh,
    this.customVideoPlayerPath = '',
    this.autoWatchSources = true,
    this.windowCloseBehavior = WindowCloseBehavior.trayWhenPlaying,
    this.updateCheckSource = kAppRepositorySlug,
    this.coverCacheMaxSizeMb = 0,
    this.sidebarExpanded = true,
    this.sidebarWidth = 218.0,
    this.sidebarCollectionsExpanded = true,
    this.metadataSyncVersion = 0,
    this.comicSettings = const ComicReaderSettings(),
    this.reflowSettings = const ReflowReaderSettings(),
    this.pdfSettings = const PdfReaderSettings(),
    this.videoScraperSettings = const VideoScraperSettings(),
    this.videoPlayerSettings = const VideoPlayerSettings(),
    this.audioPlayerSettings = const AudioPlayerSettings(),
    this.onlineSourceSettings = const OnlineSourceSettings(),
    this.webDavSyncSettings = const WebDavSyncSettings(),
    this.aiAssistantSettings = const AiAssistantSettings(),
  });

  final AppThemePreference themePreference;
  final AppLocalePreference localePreference;
  final String customVideoPlayerPath;
  final bool autoWatchSources;
  final WindowCloseBehavior windowCloseBehavior;
  final String updateCheckSource;

  /// `0` means unlimited; positive values cap cover cache size in MB (LRU eviction).
  final int coverCacheMaxSizeMb;
  final bool sidebarExpanded;
  final double sidebarWidth;
  final bool sidebarCollectionsExpanded;
  final int metadataSyncVersion;
  final ComicReaderSettings comicSettings;
  final ReflowReaderSettings reflowSettings;
  final PdfReaderSettings pdfSettings;
  final VideoScraperSettings videoScraperSettings;
  final VideoPlayerSettings videoPlayerSettings;
  final AudioPlayerSettings audioPlayerSettings;
  final OnlineSourceSettings onlineSourceSettings;
  final WebDavSyncSettings webDavSyncSettings;
  final AiAssistantSettings aiAssistantSettings;

  AppSettings copyWith({
    AppThemePreference? themePreference,
    AppLocalePreference? localePreference,
    String? customVideoPlayerPath,
    bool? autoWatchSources,
    WindowCloseBehavior? windowCloseBehavior,
    String? updateCheckSource,
    int? coverCacheMaxSizeMb,
    bool? sidebarExpanded,
    double? sidebarWidth,
    bool? sidebarCollectionsExpanded,
    int? metadataSyncVersion,
    ComicReaderSettings? comicSettings,
    ReflowReaderSettings? reflowSettings,
    PdfReaderSettings? pdfSettings,
    VideoScraperSettings? videoScraperSettings,
    VideoPlayerSettings? videoPlayerSettings,
    AudioPlayerSettings? audioPlayerSettings,
    OnlineSourceSettings? onlineSourceSettings,
    WebDavSyncSettings? webDavSyncSettings,
    AiAssistantSettings? aiAssistantSettings,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      localePreference: localePreference ?? this.localePreference,
      customVideoPlayerPath:
          customVideoPlayerPath ?? this.customVideoPlayerPath,
      autoWatchSources: autoWatchSources ?? this.autoWatchSources,
      windowCloseBehavior: windowCloseBehavior ?? this.windowCloseBehavior,
      updateCheckSource: updateCheckSource ?? this.updateCheckSource,
      coverCacheMaxSizeMb: coverCacheMaxSizeMb ?? this.coverCacheMaxSizeMb,
      sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      sidebarCollectionsExpanded:
          sidebarCollectionsExpanded ?? this.sidebarCollectionsExpanded,
      metadataSyncVersion: metadataSyncVersion ?? this.metadataSyncVersion,
      comicSettings: comicSettings ?? this.comicSettings,
      reflowSettings: reflowSettings ?? this.reflowSettings,
      pdfSettings: pdfSettings ?? this.pdfSettings,
      videoScraperSettings: videoScraperSettings ?? this.videoScraperSettings,
      videoPlayerSettings: videoPlayerSettings ?? this.videoPlayerSettings,
      audioPlayerSettings: audioPlayerSettings ?? this.audioPlayerSettings,
      onlineSourceSettings: onlineSourceSettings ?? this.onlineSourceSettings,
      webDavSyncSettings: webDavSyncSettings ?? this.webDavSyncSettings,
      aiAssistantSettings: aiAssistantSettings ?? this.aiAssistantSettings,
    );
  }
}
