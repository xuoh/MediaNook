import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m show Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../application/ai/ai_assistant_controller.dart';
import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/audio_player/system_media_coordinator.dart';
import '../../../../application/book_reader/tts_playback_controller.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/online/online_work_aggregator.dart';
import '../../../../application/online/source_health.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/stats/media_activity_tracker.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/episode_number_parser.dart';
import '../../../../core/utils/video_episode_fractions.dart';
import '../../../../domain/datasources/system_media_control_service.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../../../domain/entities/reading_progress.dart';
import '../../../../domain/repositories/repositories.dart';
import '../../shell/custom_title_bar.dart';
import '../../shell/window_geometry_guard.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/global_ai_assistant_host.dart';
import '../../widgets/modern_ui.dart';
import '../online/online_cover_image.dart';
import 'danmaku_overlay.dart';
import 'video_player_dialogs.dart';
import 'video_subtitles.dart';
import 'video_timeline.dart';
import 'video_window.dart';

part 'video_episode_panel.dart';
part 'video_quick_controls.dart';

/// Only the completion that started the delay may advance the playlist.
/// Manual navigation can also happen while the final checkpoint is saving.
class EpisodeAutoAdvance {
  int _generation = 0;
  bool _completing = false;
  bool get completing => _completing;

  void cancel() {
    _generation++;
    _completing = false;
  }

  Future<void> complete({
    required Future<void> Function() save,
    required bool Function() canAdvance,
    required void Function() showNotice,
    required Future<void> Function() advance,
    bool immediate = false,
  }) async {
    if (completing) return;
    _completing = true;
    final generation = _generation;
    await save();
    if (generation != _generation || !canAdvance()) return;
    if (!immediate) {
      showNotice();
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    if (generation == _generation && canAdvance()) await advance();
  }
}

/// A single playable entry inside [VideoPlayerPage]'s playlist (either a
/// standalone movie, one episode of a local TV/anime series, or an online
/// rule-resolved stream episode).
class VideoPlaylistItem {
  const VideoPlaylistItem({
    required this.title,
    required this.relativePath,
    this.chapterUuid,
    this.badge,
    this.season,
    this.seasonName,
    this.episode,
    this.stillKey,
    this.streamUrl,
    this.httpHeaders = const {},
    this.onlineSource,
    this.onlineChapter,
    this.onlineCoverUrl,
    this.offlineTotalChapters,
  });

  final String title;
  final String relativePath;
  final String? chapterUuid;
  final String? badge;
  final int? season;
  final String? seasonName;
  final int? episode;
  final String? stillKey;
  final String? streamUrl;
  final Map<String, String> httpHeaders;
  final OnlineRuleSource? onlineSource;
  final OnlineChapter? onlineChapter;
  final String? onlineCoverUrl;
  final int? offlineTotalChapters;

  bool get isOnline =>
      (streamUrl != null && streamUrl!.trim().isNotEmpty) ||
      (onlineSource != null && onlineChapter != null);
}

enum _PlayerDrawerTab {
  none,
  settings,
  sources,
  danmaku,
  subtitles,
  speed,
  episodes,
}

/// Full-viewport Sky-Glass built-in cinema video player powered by `media_kit`
/// (libmpv) featuring:
/// - Hardware-accelerated playback with custom auto-hiding Fluent HUD
/// - High-FPS custom-source & local XML/ASS/JSON danmaku overlay + timeline heatmap
/// - Embedded + local sidecar + online subtitle search & non-overwrite save
/// - Custom playback speed presets & arbitrary 0.25x–4.0x speed input
/// - In-player online source switching with clarity badges & live source lookup
/// - Multi-audio track switching, aspect ratio modes, episode playlist drawer,
///   playback progress persistence/resume, and one-click external player handoff
class VideoPlayerPage extends ConsumerStatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.entry,
    required this.playlist,
    this.initialIndex = 0,
    this.initialPosition,
    this.onlineAlternativeSources = const [],
    this.activeOnlineSource,
  });

  final MediaItemWithProgress entry;
  final List<VideoPlaylistItem> playlist;
  final int initialIndex;
  final Duration? initialPosition;

  /// Optional pre-aggregated online sources for this video work so users can
  /// switch sources directly inside the player HUD.
  final List<OnlineResultPair> onlineAlternativeSources;

  /// Currently active online `(source, item)` pair when launched from an online work.
  final OnlineResultPair? activeOnlineSource;

  /// Computes the true display dimensions and Display Aspect Ratio (DAR) from
  /// libmpv `VideoParams`, safely treating `rotate == null` as `0°` (working
  /// around `media_kit_video` 2.0.1's `event.rotate == 0 || 180` null bug that
  /// erroneously swaps width & height on streams lacking rotation metadata).
  static ({int width, int height, double aspectRatio})? computeDisplayGeometry({
    int? w,
    int? h,
    int? dw,
    int? dh,
    double? aspect,
    double? par,
    int? rotate,
  }) {
    final rot = ((rotate ?? 0) % 360 + 360) % 360;
    final swapped = rot == 90 || rot == 270;

    int rawW = 0;
    int rawH = 0;
    if (dw != null && dw > 0 && dh != null && dh > 0) {
      rawW = dw;
      rawH = dh;
    } else if (w != null && w > 0 && h != null && h > 0) {
      final safePar = (par != null && par.isFinite && par > 0.1 && par < 10.0)
          ? par
          : 1.0;
      rawW = (w * safePar).round();
      rawH = h;
    } else {
      return null;
    }

    final displayW = swapped ? rawH : rawW;
    final displayH = swapped ? rawW : rawH;
    if (displayW <= 0 || displayH <= 0) return null;

    double ratio;
    if (aspect != null && aspect.isFinite && aspect > 0.1 && aspect < 10.0) {
      ratio = swapped ? (1.0 / aspect) : aspect;
    } else {
      ratio = displayW / displayH;
    }
    return (width: displayW, height: displayH, aspectRatio: ratio);
  }

  /// Extracts saved resume position from [progress] if it matches [chapterUuid]
  /// (or standalone movie) and falls within `[5s, 95%]`.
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

  /// Compare only checkpoints for this episode. A newer completed or
  /// restarted position must also supersede a stale, resumable position.
  static Duration? resolveEpisodeResume({
    ReadingProgress? workProgress,
    ReadingProgress? chapterProgress,
    String? chapterUuid,
  }) {
    final sameEpisode = chapterUuid ?? chapterProgress?.chapterUuid;
    // Older standalone players only wrote a work checkpoint with no chapter.
    if (sameEpisode != null &&
        workProgress != null &&
        workProgress.chapterUuid != sameEpisode &&
        (workProgress.chapterUuid != null || workProgress.totalPages > 1)) {
      workProgress = null;
    }
    if (chapterProgress != null && chapterProgress.chapterUuid != sameEpisode) {
      chapterProgress = null;
    }
    final latest = chapterProgress == null ||
            (workProgress != null &&
                workProgress.updatedAt.isAfter(chapterProgress.updatedAt))
        ? workProgress
        : chapterProgress;
    return extractResumePosition(latest);
  }

  /// Conservative classifier for libmpv / I/O error messages.
  static bool isLikelyFileAccessError(String message) {
    final lower = message.toLowerCase();
    const needles = <String>[
      'no such file',
      'not found',
      'cannot find',
      'failed to open file',
      'failed opening',
      'i/o error',
      'io error',
      'permission denied',
      'access denied',
      'the system cannot find',
      '找不到',
      '无法打开文件',
      '无法访问',
    ];
    return needles.any(lower.contains);
  }

  static String errorDetails(String raw) {
    final text = raw
        .replaceAll(RegExp(r'https?://\S+', caseSensitive: false), '[URL]')
        .replaceAll(
          RegExp(
            r'(?:authorization|cookie|token|password|api[-_]?key)\s*[:=][^\r\n]*',
            caseSensitive: false,
          ),
          '\u2026',
        )
        .trim();
    return text.length <= 600 ? text : '${text.substring(0, 600)}\u2026';
  }

  static final RegExp _routePrefixPattern = RegExp(r'^\s*\[([^\]]+)\]\s*(.*)$');

  /// Extracts a route name and episode body from a MacCMS / TVBox / DRPY
  /// multi-route title such as `"[LineA] EP01"`.
  static ({String routeName, String episodeBody}) parseRouteTitle(String title) {
    final m = _routePrefixPattern.firstMatch(title);
    if (m == null) {
      return (routeName: '', episodeBody: title.trim());
    }
    final route = (m.group(1) ?? '').trim();
    final body = (m.group(2) ?? '').trim();
    return (routeName: route, episodeBody: body.isNotEmpty ? body : title.trim());
  }

  /// Finds all distinct same-source playback routes for the episode currently
  /// selected at [currentIndex] inside [playlist].
  ///
  /// Returns an empty list when the source has fewer than 2 distinct `[Route]`
  /// groups. Otherwise returns one entry per route, matching the same episode
  /// label / number / offset inside each route group so one dead route can be
  /// switched immediately without abandoning the whole source.
  static List<
      ({
        int playlistIndex,
        String routeName,
        String episodeLabel,
        bool isCurrent,
      })> findRouteCandidatesForEpisode(
    List<VideoPlaylistItem> playlist,
    int currentIndex,
  ) {
    if (playlist.length < 2 ||
        currentIndex < 0 ||
        currentIndex >= playlist.length) {
      return const [];
    }
    final currentParsed = parseRouteTitle(playlist[currentIndex].title);
    if (currentParsed.routeName.isEmpty) return const [];

    final routeOrder = <String>[];
    final byRoute = <String, List<({int index, String body})>>{};
    for (var i = 0; i < playlist.length; i++) {
      final p = parseRouteTitle(playlist[i].title);
      if (p.routeName.isEmpty) continue;
      if (!byRoute.containsKey(p.routeName)) {
        routeOrder.add(p.routeName);
        byRoute[p.routeName] = <({int index, String body})>[];
      }
      byRoute[p.routeName]!.add((index: i, body: p.episodeBody));
    }
    if (routeOrder.length < 2) return const [];

    String normBody(String raw) =>
        raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    int? extractEpNum(String raw) {
      final m = RegExp(r'(\d+)').firstMatch(raw);
      return m != null ? int.tryParse(m.group(1)!) : null;
    }

    final currentList = byRoute[currentParsed.routeName] ?? const [];
    final currentOffset =
        currentList.indexWhere((e) => e.index == currentIndex);
    final currentNorm = normBody(currentParsed.episodeBody);
    final currentNum = extractEpNum(currentParsed.episodeBody);

    final out = <({
      int playlistIndex,
      String routeName,
      String episodeLabel,
      bool isCurrent,
    })>[];

    for (final route in routeOrder) {
      final entries = byRoute[route]!;
      if (route == currentParsed.routeName) {
        out.add((
          playlistIndex: currentIndex,
          routeName: route,
          episodeLabel: currentParsed.episodeBody,
          isCurrent: true,
        ));
        continue;
      }

      ({int index, String body})? match;
      // 1. Exact normalized episode label match
      for (final e in entries) {
        if (normBody(e.body) == currentNorm) {
          match = e;
          break;
        }
      }
      // 2. Episode number match (e.g. 第01集 <-> EP1)
      if (match == null && currentNum != null) {
        for (final e in entries) {
          if (extractEpNum(e.body) == currentNum) {
            match = e;
            break;
          }
        }
      }
      // 3. Same 0-based position within the route group
      match ??= entries[
          (currentOffset >= 0 ? currentOffset : 0).clamp(0, entries.length - 1)];

      out.add((
        playlistIndex: match.index,
        routeName: route,
        episodeLabel: match.body,
        isCurrent: false,
      ));
    }
    return out;
  }

  /// Formats an objective diagnostic for online playback errors so HTTP 404,
  /// HTTP 403, and transport drops are distinguished cleanly without asserting
  /// unverified "firewall" blocks or local-disk-missing messages.
  static String? formatObjectiveOnlineError(String rawMessage) {
    final trimmed = rawMessage.trim();
    if (trimmed.isEmpty) return null;
    final low = trimmed.toLowerCase();
    final host = RegExp(r'https?://([^/\s:]+)').firstMatch(trimmed)?.group(1);
    final hostPart = (host != null && host.isNotEmpty) ? '$host · ' : '';
    if (RegExp(r'\b404\b').hasMatch(low) || low.contains('not found')) {
      return '当前播放地址不存在（${hostPart}HTTP 404），可尝试换线路或换同作品源';
    }
    if (RegExp(r'\b403\b').hasMatch(low) || low.contains('forbidden')) {
      return '当前播放请求被拒绝（${hostPart}HTTP 403），可尝试换线路或换同作品源';
    }
    if (low.contains('connection closed') ||
        low.contains('connection reset') ||
        low.contains('broken pipe')) {
      return '上游播放连接中断${host != null ? '（$host）' : ''}，可重试或切换线路/同作品源';
    }
    if (low.contains('timed out') || low.contains('timeout')) {
      return '上游播放请求超时${host != null ? '（$host）' : ''}，可重试、检查网络/代理或切换线路/同作品源';
    }
    return null;
  }

  @override
  ConsumerState<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends ConsumerState<VideoPlayerPage> with WidgetsBindingObserver {
  Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];

  final ValueNotifier<Duration> _positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _durationNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _bufferNotifier = ValueNotifier(Duration.zero);

  late List<VideoPlaylistItem> _playlist;
  late List<OnlineResultPair> _onlineSources;
  OnlineResultPair? _activeOnlinePair;
  final Set<int> _failedRouteIndices = <int>{};
  bool _switchingSource = false;
  bool _searchingMoreOnlineSources = false;
  bool _searchedMoreOnlineOnce = false;

  // True decoded video display geometry (fixes media_kit_video rotate==null swap
  // and aspectRatio reset stickiness).
  double? _naturalAspectRatio;
  int? _decodedVideoWidth;
  int? _decodedVideoHeight;
  int _geometryGen = 0;

  // Memoized timeline danmaku heatmap
  List<DanmakuComment>? _cachedHeatmapComments;
  int _cachedHeatmapDurationSec = -1;
  double _cachedHeatmapOffsetSec = 0.0;
  DanmakuHeatmapData _cachedHeatmapData = const DanmakuHeatmapData(
    counts: [],
    normalized: [],
    maxCount: 0,
    totalCount: 0,
    bucketDurationSec: 0.0,
  );

  late int _currentIndex;
  final _observation = PlaybackObservation();
  HealthRecorder _health() => ref.read(healthRecorderProvider);
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isMuted = false;
  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
  double _playbackRate = 1.0;
  bool _isFullscreen = false;
  bool _isMiniWindow = false;
  VideoWindow? _videoWindow;
  Timer? _windowFitTimer;
  bool _hudVisible = true;
  _QuickPanel? _quick;
  final _speedMenuKey = GlobalKey<_SpeedMenuState>();
  Timer? _volumeLeave;
  bool _draggingVolume = false;
  bool _overVolume = false;
  bool _overControls = false;
  final _timeline = GlobalKey<VideoTimelineState>();
  Timer? _spaceDelay;
  bool _spaceDown = false;
  bool _mouseBoost = false;
  bool _boosting = false;
  bool _pauseAfterBoost = false;
  Future<Map<String, double>>? _episodeFractions;
  bool _skipNextOnce = false;
  bool _showDiagnostics = false;
  String? _diagnostic;
  bool _retrying = false;
  Duration? _failurePosition;
  bool _isScrubbing = false;
  double _scrubRatio = 0.0;
  _PlayerDrawerTab _drawerTab = _PlayerDrawerTab.none;

  // Subtitle & Audio state
  VideoSubtitles? _subtitles;
  int _subtitleRequest = 0;
  List<SubtitleTrack> _embeddedSubtitles = const [];
  List<AudioTrack> _audioTracks = const [];
  SubtitleTrack _activeSubtitle = SubtitleTrack.auto();
  AudioTrack _activeAudio = AudioTrack.auto();
  List<LocalSubtitleFile> _localSubtitles = const [];
  String? _activeExternalSubLabel;
  double _subtitleDelaySec = 0.0;

  // Screenshot & Skip Intro/Outro state
  bool _capturingScreenshot = false;
  String? _lastScreenshotPath;
  bool _appliedIntroSkip = false;
  bool _appliedOutroSkip = false;

  // Danmaku state
  List<DanmakuComment> _danmakuComments = const [];
  String? _danmakuSourceLabel;
  double _danmakuOffsetSec = 0.0;
  int _danmakuLoadGen = 0;

  // Custom speed & block keyword controllers
  final TextEditingController _customSpeedCtrl = TextEditingController();
  final TextEditingController _blockKeywordCtrl = TextEditingController();

  // Timers & transient feedback banner
  Timer? _hudHideTimer;
  Timer? _progressSaveTimer;
  Timer? _osdTimer;
  String? _osdMessage;
  bool _appliedInitialSeek = false;
  final _autoAdvance = EpisodeAutoAdvance();
  bool _isClosing = false;
  bool _progressSourcesDisposed = false;
  bool _allowWindowClose = false;
  Duration? _pendingResumePos;
  Duration _lastKnownPos = Duration.zero;
  Duration _lastKnownDur = Duration.zero;
  String? _activeProxiedHlsUrl;
  bool _reportedAdFilterStats = false;
  Duration _lastStableMainPosition = Duration.zero;
  Duration? _positionBeforeUnexpectedReset;
  DateTime? _lastManualSeekAt;
  MediaActivityTracker? _activityTracker;
  int _activityPlaybackToken = 0;
  String? _playbackErrorMessage;
  Future<void> _persistChain = Future<void>.value();
  ListenerId? _windowListenerId;

  ReadingProgressRepository? _progressRepo;
  OnlineReadingProgressRepository? _onlineProgressRepo;
  MediaLibraryRepository? _libraryRepo;
  SystemMediaCoordinator? _mediaCoordinator;
  ForegroundMediaDelegate? _foregroundMediaDelegate;
  bool _rememberPlaybackProgress = true;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  VideoPlaylistItem get _currentEpisode =>
      _playlist[_currentIndex.clamp(0, _playlist.length - 1)];

  bool get _isOnlineVideo =>
      _playlist.isNotEmpty && _currentEpisode.isOnline ||
      _onlineSources.isNotEmpty;

  String _nativePathFor(VideoPlaylistItem ep) => ref
      .read(mediaFileSourceProvider)
      .resolveNativePath(widget.entry.sourceRootPath, ep.relativePath);

  VideoPlayerSettings get _playerSettings =>
      ref.read(appSettingsProvider).asData?.value.videoPlayerSettings ??
      const VideoPlayerSettings();

  String get _skipWorkKey {
    if (_isOnlineVideo) {
      final srcUuid =
          _activeOnlinePair?.source.uuid ?? widget.entry.item.sourceUuid;
      final workUrl =
          _activeOnlinePair?.item.detailUrl ?? widget.entry.item.relativePath;
      return 'online:$srcUuid:$workUrl';
    }
    return widget.entry.item.uuid;
  }

  @override
  void initState() {
    super.initState();
    _playlist = List<VideoPlaylistItem>.of(widget.playlist);
    _currentIndex =
        widget.initialIndex.clamp(0, math.max(0, _playlist.length - 1));
    _initOnlineSources();
    _progressRepo = ref.read(readingProgressRepositoryProvider);
    _onlineProgressRepo = ref.read(onlineReadingProgressRepositoryProvider);
    _libraryRepo = ref.read(mediaLibraryRepositoryProvider);

    final initSettings = _playerSettings;
    _rememberPlaybackProgress = initSettings.rememberPlaybackProgress;
    _volume = initSettings.volume;
    _lastNonZeroVolume = _volume > 0 ? _volume : 100.0;
    _playbackRate = initSettings.defaultPlaybackRate;

    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);

    _mediaCoordinator = ref.read(systemMediaCoordinatorProvider);
    _foregroundMediaDelegate = ForegroundMediaDelegate(
      onPlay: () async {
        if (!_isPlaying) await _togglePlayPause();
      },
      onPause: () async {
        if (_isPlaying) await _togglePlayPause();
      },
      onTogglePlayPause: _togglePlayPause,
      onStop: _closePlayer,
      onNext: () async {
        if (_playlist.length > 1 && _currentIndex + 1 < _playlist.length) {
          await _openEpisode(_currentIndex + 1);
        }
      },
      onPrevious: () async {
        if (_playlist.length > 1 && _currentIndex > 0) {
          await _openEpisode(_currentIndex - 1);
        }
      },
    );
    _mediaCoordinator!.registerForegroundMedia(_foregroundMediaDelegate!);
    activeReaderAiTriggerCount.value++;
    _activityTracker = ref.read(mediaActivityTrackerProvider);
    unawaited(ref.read(ttsPlaybackProvider.notifier).pause());
    _syncSystemMediaState();

    if (!_isWidgetTest) {
      // Pause any active background audio playback when entering video cinema mode.
      unawaited(ref.read(audioPlaybackProvider.notifier).pause());
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        _videoWindow = VideoWindow(window);
        activeVideoWindow.value = true;
        _isFullscreen = window.isFullScreen;
      }
      _windowListenerId =
          WindowManager.instance.addListener(_onWindowEvent);
      _initMediaKit();
    }
    _scheduleHudAutoHide();
  }

  void _initOnlineSources() {
    final out = <OnlineResultPair>[];
    final seen = <String>{};
    void add(OnlineResultPair p) {
      final k = '${p.source.uuid}::${p.item.detailUrl}';
      if (seen.add(k)) out.add(p);
    }

    if (widget.activeOnlineSource != null) {
      _activeOnlinePair = widget.activeOnlineSource;
      add(widget.activeOnlineSource!);
    } else if (_playlist.isNotEmpty && _playlist.first.onlineSource != null) {
      final src = _playlist.first.onlineSource!;
      final inferred = (
        source: src,
        item: OnlineSearchResult(
          sourceUuid: src.uuid,
          sourceName: src.name,
          mediaType: MediaType.video,
          title: widget.entry.item.title,
          detailUrl: widget.entry.item.relativePath,
          author: widget.entry.item.author,
          coverUrl: _playlist.first.onlineCoverUrl,
          summary: widget.entry.item.summary,
        ),
      );
      _activeOnlinePair = inferred;
      add(inferred);
    }

    for (final alt in widget.onlineAlternativeSources) {
      add(alt);
    }
    _onlineSources = out;
  }

  void _fitVideoWindow({bool restored = false}) {
    if (_isWidgetTest || _isClosing || !mounted) return;
    _windowFitTimer?.cancel();
    // Width, height, rotation and pixel aspect may arrive separately.
    _windowFitTimer = Timer(const Duration(milliseconds: 60), () {
      if (!mounted || _isClosing) return;
      final window = _videoWindow;
      if (window == null) return;
      window.update(videoWindowRatio(
        _playerSettings.aspectRatioMode,
        _naturalAspectRatio,
      ));
      if (restored) window.fit();
    });
  }

  void _onWindowEvent(WindowEvent event) {
    if (_videoWindow != null && event.windowId != _videoWindow!.window.id) {
      return;
    }
    if (event is WindowRestoredEvent || event is WindowExitedFullScreenEvent) {
      _fitVideoWindow(restored: true);
    }
    if (event is! WindowCloseRequestedEvent) return;
    if (_allowWindowClose) return;
    if (!event.request.isCancelable) {
      unawaited(_persistProgress());
      return;
    }
    final decision = event.request.defer();
    if (decision == null) {
      unawaited(_persistProgress());
      return;
    }
    unawaited(_flushProgressThenAcceptClose(decision));
  }

  Future<void> _flushProgressThenAcceptClose(EventDecision decision) async {
    try {
      await _persistProgress();
    } catch (_) {
      // Still let the window close; progress is best-effort on shutdown.
    } finally {
      _allowWindowClose = true;
      if (decision.isPending) {
        decision.accept();
      }
    }
  }

  static const String _defaultStreamUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  Future<void> _initMediaKit() async {
    final player = Player(
      configuration: const PlayerConfiguration(
        title: 'MediaNook',
        libass: true,
        protocolWhitelist: [
          'udp',
          'rtp',
          'tcp',
          'tls',
          'data',
          'file',
          'http',
          'https',
          'crypto',
          'httpproxy',
          'hls',
          'subfile',
        ],
      ),
    );
    final hwdecMode = VideoPlayerSettings.normalizeHwdecMode(
      _playerSettings.hwdecMode,
    );
    if (player.platform case final NativePlayer native) {
      await native.setProperty('cache-on-disk', 'no');
      await native.setProperty('network-timeout', '20');
      await native.setProperty('tls-verify', 'no');
      await native.setProperty('force-seekable', 'yes');
      await native.setProperty('hls-bitrate', 'max');
      await native.setProperty('keepaspect', 'yes');
      await native.setProperty('video-aspect-override', '-1');
      await native.setProperty('user-agent', _defaultStreamUserAgent);
      await native.setProperty('hwdec', hwdecMode);
      await native.setProperty('sub-delay', '0.0');
      if (!mounted || _isClosing) {
        await player.dispose();
        return;
      }
      _subtitles = VideoSubtitles(
        native,
        ref.read(subtitleServiceProvider).createFontSession(),
      );
      await _subtitles!.apply(_playerSettings);
      if (!mounted || _isClosing) {
        await player.dispose();
        return;
      }
    }
    final controller = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        hwdec: hwdecMode,
        enableHardwareAcceleration: hwdecMode != 'no',
      ),
    );
    _player = player;
    _videoController = controller;

    _subs.addAll([
      player.stream.videoParams.listen((params) {
        final geom = VideoPlayerPage.computeDisplayGeometry(
          w: params.w,
          h: params.h,
          dw: params.dw,
          dh: params.dh,
          aspect: params.aspect,
          par: params.par,
          rotate: params.rotate,
        );
        if (geom == null || !mounted) return;
        final gen = ++_geometryGen;
        if (_decodedVideoWidth != geom.width ||
            _decodedVideoHeight != geom.height ||
            _naturalAspectRatio == null ||
            (_naturalAspectRatio! - geom.aspectRatio).abs() > 0.002) {
          setState(() {
            _decodedVideoWidth = geom.width;
            _decodedVideoHeight = geom.height;
            _naturalAspectRatio = geom.aspectRatio;
          });
          _fitVideoWindow();
        }
        // Work around `media_kit_video` 2.0.1 swapping native texture width/height
        // when `params.rotate == null` (missing rotation metadata on HLS/MP4/MKV).
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 45), () async {
            if (!mounted || gen != _geometryGen) return;
            final vc = _videoController;
            if (vc == null) return;
            final curRect = vc.rect.value;
            final needsOrientationFix = params.rotate == null ||
                (curRect != null &&
                    curRect.width > 1 &&
                    curRect.height > 1 &&
                    ((curRect.width > curRect.height) !=
                        (geom.width > geom.height)));
            if (needsOrientationFix) {
              try {
                await vc.setSize(width: geom.width, height: geom.height);
              } catch (_) {}
            }
          }),
        );
      }),
      player.stream.width.listen((w) {
        final h = player.state.height;
        if (w != null && w > 0 && h != null && h > 0) {
          _recordDecodedResolutionIfOnline(w, h);
          if (_naturalAspectRatio == null && mounted) {
            setState(() {
              _decodedVideoWidth = w;
              _decodedVideoHeight = h;
              _naturalAspectRatio = w / h;
            });
            _fitVideoWindow();
          }
        }
      }),
      player.stream.height.listen((h) {
        final w = player.state.width;
        if (w != null && w > 0 && h != null && h > 0) {
          _recordDecodedResolutionIfOnline(w, h);
          if (_naturalAspectRatio == null && mounted) {
            setState(() {
              _decodedVideoWidth = w;
              _decodedVideoHeight = h;
              _naturalAspectRatio = w / h;
            });
            _fitVideoWindow();
          }
        }
      }),
      player.stream.playing.listen((playing) {
        if (!mounted) return;
        setState(() => _isPlaying = playing);
        _syncActivityPlayback();
        _syncSystemMediaState();
        if (playing) {
          _scheduleHudAutoHide();
        } else {
          _hudHideTimer?.cancel();
          setState(() => _hudVisible = true);
          _persistProgress();
        }
      }),
      player.stream.buffering.listen((buffering) {
        if (mounted && _isBuffering != buffering) {
          setState(() => _isBuffering = buffering);
          _syncActivityPlayback();
        }
      }),
      player.stream.position.listen((pos) {
        if (mounted) _observation.position(pos, _health);
        _lastKnownPos = pos;
        _maybeReportFilteredAds();
        _trackTimelineJumpProtection(pos);
        if (!_isScrubbing && !_progressSourcesDisposed && _playbackErrorMessage == null) {
          _positionNotifier.value = pos;
        }
        _evaluateAutoSkip(pos, _lastKnownDur);
      }),
      player.stream.duration.listen((dur) {
        _lastKnownDur = dur;
        if (!_progressSourcesDisposed) {
          _durationNotifier.value = dur;
        }
        final resume = _pendingResumePos;
        if (!_appliedInitialSeek &&
            dur > Duration.zero &&
            resume != null &&
            resume > (_retrying ? Duration.zero : const Duration(seconds: 5))) {
          if (resume.inMilliseconds < dur.inMilliseconds * (_retrying ? 1.0 : 0.95)) {
            _appliedInitialSeek = true;
            unawaited(player.seek(resume));
            if (mounted) {
              _showOsd(
                AppLocalizations.of(context)
                    .vpOsdResumed(_formatDuration(resume)),
              );
            }
          } else {
            _appliedInitialSeek = true;
          }
        }
        _evaluateAutoSkip(_lastKnownPos, dur);
      }),
      player.stream.buffer.listen((buf) {
        _bufferNotifier.value = buf;
      }),
      player.stream.tracks.listen((tracks) {
        if (!mounted) return;
        setState(() {
          _embeddedSubtitles = tracks.subtitle
              .where((t) => t.id != 'auto' && t.id != 'no')
              .toList();
          _audioTracks = tracks.audio
              .where((t) => t.id != 'auto' && t.id != 'no')
              .toList();
        });
      }),
      player.stream.track.listen((track) {
        if (!mounted) return;
        setState(() {
          _activeSubtitle = track.subtitle;
          _activeAudio = track.audio;
        });
      }),
      player.stream.completed.listen((completed) {
        if (completed && !_switchingSource && !_isClosing && mounted) {
          _onPlaybackCompleted();
        }
      }),
      player.stream.error.listen((message) {
        if (message.isEmpty || !mounted) return;
        final proxyLookup = message.contains('/hls/')
            ? message
            : (_activeProxiedHlsUrl ?? '');
        if (proxyLookup.isNotEmpty) {
          final hlsDiag = ref
              .read(hlsStreamProxyServiceProvider)
              .getLastErrorForProxyUrl(proxyLookup);
          if (hlsDiag != null && hlsDiag.isNotEmpty) {
            _setPlaybackError(
              hlsDiag,
              isFileAccess: false,
              directMessage: true,
            );
            return;
          }
        }
        if (_currentEpisode.isOnline) {
          final objective = VideoPlayerPage.formatObjectiveOnlineError(message);
          if (objective != null) {
            _setPlaybackError(
              objective,
              isFileAccess: false,
              directMessage: true,
            );
            return;
          }
          _setPlaybackError(message, isFileAccess: false);
          return;
        }
        _setPlaybackError(
          message,
          isFileAccess: VideoPlayerPage.isLikelyFileAccessError(message),
        );
      }),
    ]);

    await player.setVolume(_volume);
    await player.setRate(_playbackRate);

    _progressSaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _persistProgress(),
    );

    if (mounted) {
      setState(() {});
      await _openEpisode(_currentIndex, initialResumePos: widget.initialPosition);
    }
  }

  Future<void> _openEpisode(
    int index, {
    Duration? initialResumePos,
    bool retry = false,
  }) async {
    if (index < 0 || index >= _playlist.length) return;
    _stopHold();
    if (_isScrubbing) _timeline.currentState?.cancel();
    final completed = _autoAdvance.completing;
    _autoAdvance.cancel();
    if (index != _currentIndex && !completed) {
      await _persistProgress();
    }
    if (!mounted || _isClosing) return;
    _observation.begin(null);
    _setQuick(null);
    _currentIndex = index;
    _episodeFractions = null;
    _skipNextOnce = false;
    _retrying = retry;
    _failurePosition = null;
    _showDiagnostics = false;
    _appliedIntroSkip = false;
    _appliedOutroSkip = false;
    final subtitleRequest = ++_subtitleRequest;
    _subtitleDelaySec = 0.0;
    if (_player?.platform case final NativePlayer native) {
      unawaited(native.setProperty('sub-delay', '0.0'));
    }
    _lastKnownPos = Duration.zero;
    _lastKnownDur = Duration.zero;
    _activeProxiedHlsUrl = null;
    _geometryGen++;
    _danmakuLoadGen++;
    final danmakuLoadGen = _danmakuLoadGen;
    _windowFitTimer?.cancel();
    _naturalAspectRatio = null;
    _decodedVideoWidth = null;
    _decodedVideoHeight = null;
    if (!_progressSourcesDisposed) {
      _positionNotifier.value = Duration.zero;
      _durationNotifier.value = Duration.zero;
      _bufferNotifier.value = Duration.zero;
    }

    Duration? resumePos = initialResumePos;
    if (resumePos == null && _rememberPlaybackProgress) {
      resumePos = await _loadEpisodeResume(_playlist[_currentIndex]);
    }
    if (!mounted || _isClosing || _currentIndex != index) return;
    _pendingResumePos = resumePos;
    _appliedInitialSeek = resumePos == null;
    _reportedAdFilterStats = false;
    _lastStableMainPosition = resumePos ?? Duration.zero;
    _positionBeforeUnexpectedReset = null;
    _lastManualSeekAt = DateTime.now();

    if (mounted) {
      setState(() {
        _playbackErrorMessage = null;
        _isBuffering = true;
        _localSubtitles = const [];
        _activeExternalSubLabel = null;
        _danmakuComments = const [];
        _danmakuSourceLabel = null;
        _danmakuOffsetSec = 0.0;
      });
    }
    _syncActivityPlayback();
    _syncSystemMediaState();

    final ep = _currentEpisode;
    if (ep.isOnline) {
      await _openOnlineEpisode(ep, danmakuLoadGen: danmakuLoadGen);
      return;
    }

    unawaited(_libraryRepo?.touchLastOpened(widget.entry.item.uuid, DateTime.now()));

    final fileSource = ref.read(mediaFileSourceProvider);
    bool exists;
    try {
      exists = await fileSource.exists(
        widget.entry.sourceRootPath,
        ep.relativePath,
      );
    } catch (error) {
      _setPlaybackError('$error', isFileAccess: true);
      return;
    }
    if (!mounted || _currentEpisode != ep) return;
    if (!exists) {
      _setPlaybackError(
        '',
        isFileAccess: true,
        missingFile: true,
      );
      return;
    }

    final nativePath = fileSource.resolveNativePath(
      widget.entry.sourceRootPath,
      ep.relativePath,
    );

    if (_player != null) {
      try {
        await _subtitles?.prepareFonts(videoPath: nativePath);
        if (!mounted || _isClosing || _currentEpisode != ep) return;
        await _player!.open(Media(nativePath), play: true);
        await _player!.setRate(_playbackRate);
        await _player!.setVolume(_isMuted ? 0.0 : _volume);
      } catch (e) {
        _setPlaybackError(
          '$e',
          isFileAccess: VideoPlayerPage.isLikelyFileAccessError('$e'),
        );
        return;
      }
    }

    if (mounted && _playbackErrorMessage == null) {
      _failedRouteIndices.remove(_currentIndex);
      setState(() => _isBuffering = false);
    }

    // Auto-discover local sidecar subtitles & sidecar danmaku asynchronously,
    // falling back to silent auto-match against enabled custom danmaku sources.
    unawaited(_loadAutoSidecars(
      nativePath,
      ep: ep,
      loadGen: danmakuLoadGen,
      subtitleRequest: subtitleRequest,
    ));
  }

  Future<void> _openOnlineEpisode(
    VideoPlaylistItem ep, {
    required int danmakuLoadGen,
  }) async {
    final appSettings = ref.read(appSettingsProvider).asData?.value;
    final proxy = appSettings?.videoScraperSettings.httpProxy;
    final followSystemProxy =
        appSettings?.onlineSourceSettings.followSystemProxy ?? true;

    var resolvedUrl = ep.streamUrl?.trim() ?? '';
    var resolvedHeaders = Map<String, String>.from(ep.httpHeaders);
    var resolvedIsHls = false;
    String? subtitleUrl;
    String? danmakuUrl;

    try {
      if (ep.onlineSource != null && ep.onlineChapter != null) {
        String? offlinePath;
        try {
          final offlineHit = await ref
              .read(onlineOfflineCacheServiceProvider)
              .readCachedMediaStream(
                sourceUuid: ep.onlineSource!.uuid,
                chapterUrl: ep.onlineChapter!.url,
                mediaType: MediaType.video,
              );
          if (offlineHit != null && offlineHit.localPath.isNotEmpty) {
            offlinePath = offlineHit.localPath;
          }
        } catch (_) {
          // Offline cache lookup is strictly best-effort; fall back to network.
        }
        if (!mounted || _currentEpisode != ep) return;
        if (offlinePath != null) {
          resolvedUrl = offlinePath;
          resolvedHeaders = const {};
          resolvedIsHls = false;
        } else {
          if (ep.offlineTotalChapters != null || !ep.onlineSource!.enabled) {
            throw StateError('Offline video unavailable');
          }
          _observation.begin(ep.onlineSource!.uuid);
          final stream = await ref
              .read(onlineSourceServiceProvider)
              .resolveStream(
                source: ep.onlineSource!,
                chapter: ep.onlineChapter!,
                httpProxy: proxy,
              );
          resolvedUrl = stream.streamUrl;
          resolvedHeaders = {...resolvedHeaders, ...stream.headers};
          resolvedIsHls = stream.isHlsStream;
          subtitleUrl = stream.subtitleUrl;
          danmakuUrl = stream.danmakuUrl;
        }
      }
    } catch (e) {
      if (!mounted || _currentEpisode != ep) return;
      final objective = VideoPlayerPage.formatObjectiveOnlineError('$e');
      if (objective != null) {
        _setPlaybackError(
          objective,
          isFileAccess: false,
          directMessage: true,
        );
      } else {
        _setPlaybackError(
          AppLocalizations.of(context).vpErrOnlineStreamResolve('$e'),
          isFileAccess: false,
        );
      }
      return;
    }

    if (!mounted || _currentEpisode != ep) return;
    if (resolvedUrl.isEmpty) {
      _setPlaybackError(
        AppLocalizations.of(context).vpErrOnlineStreamEmpty,
        isFileAccess: false,
      );
      return;
    }

    if (_player != null) {
      try {
        final hlsProxy = ref.read(hlsStreamProxyServiceProvider);
        var playbackUrl = resolvedUrl;
        var playbackHeaders = resolvedHeaders;
        final isRemoteHttp = resolvedUrl.startsWith('http://') ||
            resolvedUrl.startsWith('https://');
        final useHlsProxy =
            isRemoteHttp && (resolvedIsHls || hlsProxy.isHlsUrl(resolvedUrl));

        if (useHlsProxy) {
          final filterAds = ref
                  .read(appSettingsProvider)
                  .asData
                  ?.value
                  .videoPlayerSettings
                  .filterHlsAds ??
              true;
          playbackUrl = await hlsProxy.registerHlsStream(
            upstreamUrl: resolvedUrl,
            headers: resolvedHeaders,
            manualProxy: proxy,
            followSystemProxy: followSystemProxy,
            filterAds: filterAds,
          );
          _activeProxiedHlsUrl = playbackUrl;
          playbackHeaders = const {};
          if (_player!.platform case final NativePlayer native) {
            await native.setProperty('http-proxy', '');
            try {
              await native.setProperty('rebase-start-time', 'yes');
            } catch (_) {}
          }
        } else if (_player!.platform case final NativePlayer native) {
          final directProxy = hlsProxy.resolveDirectProxyUrl(
            targetUrl: resolvedUrl,
            manualProxy: proxy,
            followSystemProxy: followSystemProxy,
          );
          await native.setProperty('http-proxy', directProxy ?? '');
        }

        await _subtitles?.prepareFonts();
        if (!mounted || _isClosing || _currentEpisode != ep) return;
        _observation.opening();
        await _player!.open(
          Media(playbackUrl, httpHeaders: playbackHeaders),
          play: true,
        );
        await _player!.setRate(_playbackRate);
        await _player!.setVolume(_isMuted ? 0.0 : _volume);
        if (subtitleUrl != null && subtitleUrl.trim().isNotEmpty) {
          final onlineSubLabel =
              mounted ? AppLocalizations.of(context).vpOnlineSubtitleLabel : '';
          await _player!.setSubtitleTrack(
            SubtitleTrack.uri(subtitleUrl.trim(), title: onlineSubLabel),
          );
          if (mounted) {
            setState(() => _activeExternalSubLabel = onlineSubLabel);
          }
        }
      } catch (e) {
        _setPlaybackError('$e', isFileAccess: false);
        return;
      }
    }

    if (mounted && _playbackErrorMessage == null) {
      _failedRouteIndices.remove(_currentIndex);
      setState(() => _isBuffering = false);
    }

    if (ep.offlineTotalChapters != null) return;
    if (danmakuUrl != null && danmakuUrl.trim().isNotEmpty) {
      unawaited(
        _loadOnlineDanmakuUrl(
          danmakuUrl.trim(),
          resolvedHeaders,
          proxy,
          ep: ep,
          loadGen: danmakuLoadGen,
        ),
      );
    } else {
      unawaited(
        _autoMatchCustomDanmaku(
          loadGen: danmakuLoadGen,
          nativePath: '',
          matchTitle: _danmakuMatchTitleFor(ep),
          proxy: proxy,
        ),
      );
    }
  }

  Future<void> _loadOnlineDanmakuUrl(
    String url,
    Map<String, String> headers,
    String? proxy, {
    required VideoPlaylistItem ep,
    required int loadGen,
  }) async {
    var loaded = false;
    try {
      final comments = await ref.read(danmakuServiceProvider).fetchDirectUrl(
            url: url,
            headers: headers,
            httpProxy: proxy,
          );
      if (!mounted || loadGen != _danmakuLoadGen || _danmakuComments.isNotEmpty) {
        return;
      }
      if (comments.isNotEmpty) {
        loaded = true;
        final l10n = AppLocalizations.of(context);
        setState(() {
          _danmakuComments = comments;
          _danmakuSourceLabel = l10n.vpOnlineDanmakuSourceLabel;
        });
        _showOsd(l10n.vpOsdOnlineDanmakuLoaded(comments.length));
      }
    } catch (_) {}
    if (!loaded && mounted && loadGen == _danmakuLoadGen) {
      await _autoMatchCustomDanmaku(
        loadGen: loadGen,
        nativePath: '',
        matchTitle: _danmakuMatchTitleFor(ep),
        proxy: proxy,
      );
    }
  }

  String _danmakuMatchTitleFor(VideoPlaylistItem ep) {
    final workTitle = widget.entry.item.title.trim();
    if (_playlist.length <= 1) return workTitle;
    final epTitle = ep.title.trim();
    if (epTitle.isEmpty || epTitle == workTitle) return workTitle;
    if (RegExp(r'^\d{1,4}$').hasMatch(epTitle)) {
      return '$workTitle 第${epTitle.padLeft(2, '0')}集';
    }
    if (workTitle.isNotEmpty && epTitle.startsWith(workTitle)) {
      return epTitle;
    }
    return workTitle.isEmpty ? epTitle : '$workTitle $epTitle';
  }

  Future<void> _autoMatchCustomDanmaku({
    required int loadGen,
    required String nativePath,
    required String matchTitle,
    String? proxy,
  }) async {
    if (!mounted || loadGen != _danmakuLoadGen || _danmakuComments.isNotEmpty) {
      return;
    }
    final appSettings = ref.read(appSettingsProvider).asData?.value;
    final settings = appSettings?.videoPlayerSettings ?? _playerSettings;
    final sources = settings.enabledDanmakuSources;
    if (!settings.danmakuEnabled || sources.isEmpty) return;

    try {
      final service = ref.read(danmakuServiceProvider);
      final matches = await service.matchVideoFile(
        nativeVideoPath: nativePath,
        fallbackTitle: matchTitle,
        sources: sources,
        httpProxy: proxy ?? appSettings?.videoScraperSettings.httpProxy,
        allowSearchFallback: false,
      );
      if (!mounted || loadGen != _danmakuLoadGen || _danmakuComments.isNotEmpty) {
        return;
      }
      final hit = matches.where((c) => c.isDirectMatch).firstOrNull;
      if (hit == null) return;
      final src = sources.where((s) => s.id == hit.sourceId).firstOrNull;
      if (src == null) return;

      final comments = await service.fetchComments(
        candidate: hit,
        source: src,
        httpProxy: proxy ?? appSettings?.videoScraperSettings.httpProxy,
      );
      if (!mounted ||
          loadGen != _danmakuLoadGen ||
          _danmakuComments.isNotEmpty ||
          comments.isEmpty) {
        return;
      }
      final l10n = AppLocalizations.of(context);
      setState(() {
        _danmakuComments = comments;
        _danmakuSourceLabel = '${hit.animeTitle} · ${hit.episodeTitle}';
        if (hit.shiftSec != 0.0) {
          _danmakuOffsetSec = hit.shiftSec.clamp(-10.0, 10.0);
        }
      });
      _showOsd(l10n.vpOsdAutoDanmakuLoaded(comments.length));
    } catch (_) {
      // Background auto-match is strictly best-effort and never blocks playback.
    }
  }


  Future<Duration?> _loadOnlineEpisodeResume(VideoPlaylistItem ep) async {
    final repo = _onlineProgressRepo;
    final sourceUuid = ep.onlineSource?.uuid ?? widget.entry.item.sourceUuid;
    final workKey =
        (_activeOnlinePair?.item.detailUrl ?? widget.entry.item.relativePath)
            .trim();
    if (repo == null || sourceUuid.isEmpty || workKey.isEmpty) return null;
    final saved = await repo.getProgress(
      sourceUuid: sourceUuid,
      workKey: workKey,
    );
    if (saved == null) return null;
    final chapterUrl = ep.onlineChapter?.url ?? '';
    if (chapterUrl.isNotEmpty &&
        saved.chapterKey.isNotEmpty &&
        saved.chapterKey != chapterUrl) {
      return null;
    }
    if (saved.positionMs <= 0) return null;
    return Duration(milliseconds: saved.positionMs);
  }

  Future<Duration?> _loadEpisodeResume(VideoPlaylistItem ep) async {
    if (ep.isOnline) {
      return _loadOnlineEpisodeResume(ep);
    }
    final repo = _progressRepo;
    final chapterUuid = ep.chapterUuid;
    if (repo == null) return null;
    ReadingProgress? chapterProgress;
    if (chapterUuid != null && chapterUuid.isNotEmpty) {
      chapterProgress = await repo.getChapterProgress(
        widget.entry.item.uuid,
        chapterUuid,
      );
    }
    final workProgress = await repo.getProgress(widget.entry.item.uuid);
    return VideoPlayerPage.resolveEpisodeResume(
      workProgress: workProgress,
      chapterProgress: chapterProgress,
      chapterUuid: chapterUuid,
    );
  }

  void _setPlaybackError(
    String detail, {
    required bool isFileAccess,
    bool missingFile = false,
    bool directMessage = false,
  }) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    _stopHold();
    _autoAdvance.cancel();
    if (_isScrubbing) _timeline.currentState?.cancel();
    _failurePosition ??= _positionNotifier.value > Duration.zero
        ? _positionNotifier.value
        : _lastStableMainPosition > Duration.zero
        ? _lastStableMainPosition
        : _pendingResumePos;
    _diagnostic = VideoPlayerPage.errorDetails(detail);
    _observation.finish(false, _health);
    final message = directMessage && _diagnostic!.isNotEmpty
        ? _diagnostic!
        : missingFile || isFileAccess
        ? l10n.videoPlaybackErrorFileMissing
        : _currentEpisode.isOnline
        ? l10n.vpRemoteFailed
        : l10n.vpOpenFailed;
    setState(() {
      _isBuffering = false;
      _isPlaying = false;
      _playbackErrorMessage = message;
      if (_playlist.isNotEmpty && _currentEpisode.isOnline) {
        _failedRouteIndices.add(_currentIndex);
      }
    });
    _syncActivityPlayback();
  }

  void _syncActivityPlayback() {
    final tracker = _activityTracker;
    if (tracker == null) return;
    final active = _isPlaying && !_isBuffering && _playbackErrorMessage == null;
    if (active && _activityPlaybackToken == 0) {
      _activityPlaybackToken = tracker.startPlaybackSession(MediaType.video);
    } else if (!active && _activityPlaybackToken != 0) {
      tracker.endSession(_activityPlaybackToken);
      _activityPlaybackToken = 0;
    }
  }

  void _recordDecodedResolutionIfOnline(int width, int height) {
    if (!mounted || _playlist.isEmpty) return;
    final ep = _currentEpisode;
    if (!ep.isOnline) return;
    final badge = OnlineMediaQualityExtractor.fromDecodedResolution(
      width,
      height,
    );
    if (badge == null) return;
    final sourceUuid =
        _activeOnlinePair?.source.uuid ?? ep.onlineSource?.uuid ?? '';
    final detailUrl =
        _activeOnlinePair?.item.detailUrl ?? widget.entry.item.relativePath;
    if (sourceUuid.isEmpty || detailUrl.isEmpty) return;
    ref.read(onlineProbedQualityCacheProvider.notifier).record(
          sourceUuid: sourceUuid,
          detailUrl: detailUrl,
          badge: badge,
        );
  }

  void _maybeReportFilteredAds() {
    if (_reportedAdFilterStats || _activeProxiedHlsUrl == null || !mounted) {
      return;
    }
    final stats = ref
        .read(hlsStreamProxyServiceProvider)
        .getAdFilterStatsForProxyUrl(_activeProxiedHlsUrl!);
    if (stats == null || !stats.hasRemovedAds) return;
    _reportedAdFilterStats = true;
    final sec = math.max(1, stats.removedDurationSec.round());
    _showOsd(
      AppLocalizations.of(context).vpOsdAdsFiltered(stats.removedBlocks, sec),
    );
  }

  void _markManualSeek(Duration target) {
    _autoAdvance.cancel();
    _lastManualSeekAt = DateTime.now();
    _lastStableMainPosition = target;
    if (_positionBeforeUnexpectedReset != null && mounted) {
      setState(() => _positionBeforeUnexpectedReset = null);
    } else {
      _positionBeforeUnexpectedReset = null;
    }
  }

  void _trackTimelineJumpProtection(Duration pos) {
    if (_isScrubbing || !_isPlaying || _isBuffering) return;
    final recentManual = _lastManualSeekAt != null &&
        DateTime.now().difference(_lastManualSeekAt!).inMilliseconds < 2500;
    if (recentManual) return;

    if (_lastStableMainPosition >= const Duration(seconds: 20) &&
        pos < const Duration(seconds: 8) &&
        (_lastStableMainPosition - pos) >= const Duration(seconds: 15)) {
      if (mounted && _positionBeforeUnexpectedReset != _lastStableMainPosition) {
        setState(() => _positionBeforeUnexpectedReset = _lastStableMainPosition);
      }
      return;
    }

    if (pos >= _lastStableMainPosition) {
      final delta = pos - _lastStableMainPosition;
      if (_lastStableMainPosition == Duration.zero ||
          delta <= const Duration(seconds: 15)) {
        _lastStableMainPosition = pos;
      }
      if (_positionBeforeUnexpectedReset != null &&
          pos >= _positionBeforeUnexpectedReset! &&
          mounted) {
        setState(() => _positionBeforeUnexpectedReset = null);
      }
    }
  }

  Future<void> _loadAutoSidecars(
    String nativePath, {
    required VideoPlaylistItem ep,
    required int loadGen,
    required int subtitleRequest,
  }) async {
    try {
      final localSubs = await ref
          .read(subtitleServiceProvider)
          .discoverLocalSubtitles(nativePath);
      if (!mounted || loadGen != _danmakuLoadGen) return;
      setState(() => _localSubtitles = localSubs);

      // Auto-load exact-match sidecar subtitle if present.
      if (_subtitleRequest == subtitleRequest &&
          localSubs.isNotEmpty &&
          localSubs.first.isExactStemMatch) {
        await _selectLocalSubtitle(localSubs.first, silent: true);
      }
    } catch (_) {}

    var loadedLocalDanmaku = false;
    try {
      final sidecarDanmaku = await ref
          .read(danmakuServiceProvider)
          .findAutoSidecarDanmaku(nativePath);
      if (!mounted || loadGen != _danmakuLoadGen) return;
      if (sidecarDanmaku != null && sidecarDanmaku.comments.isNotEmpty) {
        loadedLocalDanmaku = true;
        setState(() {
          _danmakuComments = sidecarDanmaku.comments;
          _danmakuSourceLabel = sidecarDanmaku.fileName;
        });
        _showOsd(
          AppLocalizations.of(context)
              .vpOsdLocalDanmakuLoaded(sidecarDanmaku.comments.length),
        );
      }
    } catch (_) {}

    if (!loadedLocalDanmaku && mounted && loadGen == _danmakuLoadGen) {
      await _autoMatchCustomDanmaku(
        loadGen: loadGen,
        nativePath: nativePath,
        matchTitle: _danmakuMatchTitleFor(ep),
      );
    }
  }

  void _evaluateAutoSkip(Duration pos, Duration dur) {
    if (!mounted || _autoAdvance.completing || _isScrubbing || _player == null) {
      return;
    }
    if (_playbackErrorMessage != null) return;
    final settings = _playerSettings;
    final skipCfg = settings.skipConfigForWork(_skipWorkKey);
    if (skipCfg.isEmpty) return;

    final hasSavedResumeBeyondIntro = _pendingResumePos != null &&
        _pendingResumePos!.inSeconds > skipCfg.introSeconds;
    final trigger = evaluateVideoSkipTiming(
      config: skipCfg,
      position: pos,
      duration: dur,
      appliedIntroSkip: _appliedIntroSkip,
      appliedOutroSkip: _appliedOutroSkip,
      hasSavedResumeBeyondIntro: hasSavedResumeBeyondIntro,
      hasNextEpisode: _hasConsecutiveEpisode,
      autoPlayNextEpisode: settings.autoPlayNextEpisode && !_skipNextOnce,
    );

    if (trigger == VideoSkipTrigger.skipIntro) {
      _appliedIntroSkip = true;
      _appliedInitialSeek = true;
      final target = Duration(seconds: skipCfg.introSeconds);
      unawaited(_player!.seek(target));
      _showOsd(
        AppLocalizations.of(context).vpOsdSkippedIntro(_formatDuration(target)),
      );
    } else if (trigger == VideoSkipTrigger.skipOutroToNext && _isPlaying) {
      _appliedOutroSkip = true;
      unawaited(
        _onPlaybackCompleted(
          customOsd: AppLocalizations.of(context).vpOsdSkippedOutro,
        ),
      );
    }
  }

  bool get _hasConsecutiveEpisode {
    if (_currentIndex + 1 >= _playlist.length) return false;
    if (_currentEpisode.offlineTotalChapters == null) return true;
    return _playlist[_currentIndex + 1].onlineChapter!.index ==
        _currentEpisode.onlineChapter!.index + 1;
  }

  Future<void> _onPlaybackCompleted({
    String? customOsd,
    bool immediate = false,
  }) {
    if (_isScrubbing || _playbackErrorMessage != null) return Future.value();
    _stopHold();
    final finished = _currentIndex;
    return _autoAdvance.complete(
      immediate: immediate,
      save: () => _persistProgress(completed: true),
      canAdvance: () =>
          mounted &&
          !_isClosing &&
          !_switchingSource &&
          _currentIndex == finished &&
          !_skipNextOnce &&
          _playbackErrorMessage == null &&
          _playerSettings.autoPlayNextEpisode &&
          _hasConsecutiveEpisode,
      showNotice: () => _showOsd(
        customOsd ?? AppLocalizations.of(context).vpOsdAutoNextEpisode,
      ),
      advance: () => _openEpisode(finished + 1),
    );
  }

  _PlaybackProgressSnapshot _captureProgressSnapshot({bool completed = false}) {
    final dur = _progressSourcesDisposed
        ? _lastKnownDur
        : _durationNotifier.value;
    var pos = _progressSourcesDisposed
        ? _lastKnownPos
        : _positionNotifier.value;
    if (dur > Duration.zero) {
      _lastKnownDur = dur;
    }
    if (pos > Duration.zero) {
      _lastKnownPos = pos;
    }
    if (_playbackErrorMessage != null && _failurePosition != null) {
      pos = _failurePosition!;
    }
    if (completed && dur > Duration.zero) {
      pos = dur;
    }
    final safeIndex = _currentIndex.clamp(0, math.max(0, _playlist.length - 1)).toInt();
    final ep = _playlist.isEmpty
        ? null
        : _playlist[safeIndex];
    return _PlaybackProgressSnapshot(
      position: pos,
      duration: dur,
      episodeIndex: ep?.offlineTotalChapters == null
          ? safeIndex
          : ep!.onlineChapter!.index,
      offlineTotalChapters: ep?.offlineTotalChapters,
      chapterUuid: ep?.chapterUuid,
      episodeTitle: ep?.title ?? '',
      isOnline: ep?.isOnline ?? false,
      onlineSourceUuid: ep?.onlineSource?.uuid ??
          _activeOnlinePair?.source.uuid ??
          widget.entry.item.sourceUuid,
      onlineWorkKey:
          _activeOnlinePair?.item.detailUrl ?? widget.entry.item.relativePath,
      onlineChapterKey: ep?.onlineChapter?.url,
      onlineCoverUrl: ep?.onlineCoverUrl,
    );
  }

  Future<void> _persistProgress({bool completed = false}) {
    if (_playlist.isEmpty) {
      return Future<void>.value();
    }
    final snapshot = _captureProgressSnapshot(
      completed: completed || _autoAdvance.completing,
    );
    _persistChain = _persistChain.then((_) => _persistSnapshot(snapshot));
    return _persistChain;
  }


  Future<void> _persistOnlineSnapshot(_PlaybackProgressSnapshot snapshot) async {
    final repo = _onlineProgressRepo;
    final sourceUuid = snapshot.onlineSourceUuid ?? '';
    final workKey = (snapshot.onlineWorkKey ?? '').trim();
    if (repo == null || sourceUuid.isEmpty || workKey.isEmpty) return;
    final dur = snapshot.duration;
    final pos = snapshot.position;
    if (dur <= Duration.zero && pos <= Duration.zero) return;
    final ratio = dur.inMilliseconds > 0
        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final total = snapshot.offlineTotalChapters ?? _playlist.length;
    final overallRatio = total > 1
        ? ((snapshot.episodeIndex + ratio) / total).clamp(0.0, 1.0)
        : ratio;
    try {
      await repo.saveProgress(
        sourceUuid: sourceUuid,
        workKey: workKey,
        mediaType: widget.entry.item.mediaType,
        workTitle: widget.entry.item.title,
        coverUrl: snapshot.onlineCoverUrl,
        author: widget.entry.item.author,
        chapterKey: snapshot.onlineChapterKey ?? '',
        chapterTitle: snapshot.episodeTitle,
        chapterIndex: snapshot.episodeIndex,
        pageIndex: snapshot.episodeIndex,
        totalPages: math.max(1, total),
        scrollFraction: ratio,
        progressRatio: overallRatio,
        positionMs: pos.inMilliseconds,
        durationMs: dur.inMilliseconds,
        locatorJson: jsonEncode({
          'positionMs': pos.inMilliseconds,
          'durationMs': dur.inMilliseconds,
          'episodeTitle': snapshot.episodeTitle,
        }),
      );
    } catch (_) {}
  }

  Future<void> _persistSnapshot(_PlaybackProgressSnapshot snapshot) async {
    if (!_rememberPlaybackProgress) return;
    if (snapshot.isOnline) {
      await _persistOnlineSnapshot(snapshot);
      return;
    }
    final repo = _progressRepo;
    if (repo == null) return;
    final dur = snapshot.duration;
    final pos = snapshot.position;
    if (dur <= Duration.zero && pos <= Duration.zero) return;

    final ratio = dur.inMilliseconds > 0
        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final overallRatio = _playlist.length > 1
        ? ((snapshot.episodeIndex + ratio) / _playlist.length)
            .clamp(0.0, 1.0)
        : ratio;
    final locator = jsonEncode({
      'positionMs': pos.inMilliseconds,
      'durationMs': dur.inMilliseconds,
      'episodeTitle': snapshot.episodeTitle,
    });

    try {
      await repo.saveProgress(
        mediaItemUuid: widget.entry.item.uuid,
        chapterUuid: snapshot.chapterUuid,
        pageIndex: snapshot.episodeIndex,
        totalPages: math.max(1, _playlist.length),
        scrollFraction: ratio,
        progressRatio: overallRatio,
        locatorJson: locator,
      );
      final chapterUuid = snapshot.chapterUuid;
      if (chapterUuid != null && chapterUuid.isNotEmpty) {
        await repo.saveChapterProgress(
          mediaItemUuid: widget.entry.item.uuid,
          chapterUuid: chapterUuid,
          pageIndex: snapshot.episodeIndex,
          totalPages: math.max(1, _playlist.length),
          scrollFraction: ratio,
          progressRatio: ratio,
          locatorJson: locator,
        );
      }
    } catch (_) {
      // Persistence is best-effort; never block playback or shutdown.
    }
  }

  void _showOsd(String text) {
    _osdTimer?.cancel();
    if (!mounted) return;
    setState(() => _osdMessage = text);
    _osdTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _osdMessage = null);
    });
  }

  void _revealHud() {
    if (!_hudVisible && mounted) {
      setState(() => _hudVisible = true);
    }
    _scheduleHudAutoHide();
  }

  void _scheduleHudAutoHide() {
    _hudHideTimer?.cancel();
    if (!_isPlaying ||
        _drawerTab != _PlayerDrawerTab.none ||
        _isScrubbing ||
        _quick != null ||
        _overControls) {
      return;
    }
    _hudHideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted &&
          _isPlaying &&
          _drawerTab == _PlayerDrawerTab.none &&
          !_isScrubbing) {
        setState(() => _hudVisible = false);
      }
    });
  }

  /// Immediately hides top/bottom player chrome when the pointer leaves the
  /// player surface (no 3-second delay), unless a drawer, scrubbing drag,
  /// error overlay, or overlaid route is active.
  void _hideHudImmediatelyOnExit() {
    _hudHideTimer?.cancel();
    if (!mounted ||
        !_hudVisible ||
        _quick != null ||
        _drawerTab != _PlayerDrawerTab.none ||
        _isScrubbing ||
        _playbackErrorMessage != null) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    setState(() => _hudVisible = false);
  }

  Future<void> _togglePlayPause() async {
    _autoAdvance.cancel();
    if (_player == null) {
      setState(() => _isPlaying = !_isPlaying);
      return;
    }
    await _player!.playOrPause();
  }

  Future<void> _seekBy(Duration delta) =>
      _seekTo(_positionNotifier.value + delta);

  Future<void> _seekTo(Duration raw) async {
    final duration = _durationNotifier.value;
    final from = _positionNotifier.value;
    final target = raw.isNegative
        ? Duration.zero
        : duration > Duration.zero && raw > duration
        ? duration
        : raw;
    final seconds = (target - from).inMilliseconds / 1000;
    final sign = seconds > 0 ? '+' : '';
    final jump = seconds == seconds.roundToDouble()
        ? seconds.toInt().toString()
        : seconds.toStringAsFixed(1);
    _markManualSeek(target);
    _positionNotifier.value = target;
    _lastKnownPos = target;
    _showOsd(
      AppLocalizations.of(context)
          .vpSeekNotice('$sign$jump', _formatDuration(target)),
    );
    _scheduleHudAutoHide();
    await _player?.seek(target);
  }

  Widget _buildTimeline(double progress, double buffered, Duration duration) {
    return VideoTimeline(
      key: _timeline,
      label: _formatDuration,
      progress: progress,
      buffered: buffered,
      duration: duration,
      compact: _isMiniWindow,
      localPath: _currentEpisode.isOnline || _isWidgetTest
          ? null
          : _nativePathFor(_currentEpisode),
      onPreview: (ratio) {
        if (!_isScrubbing) {
          _setQuick(null);
          _autoAdvance.cancel();
          _hudHideTimer?.cancel();
        }
        setState(() {
          _isScrubbing = true;
          _scrubRatio = ratio;
        });
      },
      onCancel: () {
        setState(() => _isScrubbing = false);
        _positionNotifier.value = _lastKnownPos;
        _scheduleHudAutoHide();
      },
      onCommit: (ratio) {
        setState(() => _isScrubbing = false);
        unawaited(
          _seekTo(
            Duration(milliseconds: (duration.inMilliseconds * ratio).round()),
          ),
        );
      },
    );
  }

  Future<void> _setSpeed(double rate, {bool persistDefault = false}) async {
    _stopHold();
    final clamped =
        double.parse(rate.clamp(0.25, 4.0).toStringAsFixed(2));
    setState(() => _playbackRate = clamped);
    await _player?.setRate(clamped);
    if (mounted) {
      _showOsd(AppLocalizations.of(context).vpOsdSpeed(_formatSpeed(clamped)));
    }
    if (persistDefault) {
      await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            _playerSettings.copyWith(defaultPlaybackRate: clamped),
          );
    }
  }

  Future<void> _addCustomSpeedPreset(double rate) async {
    final clamped =
        double.parse(rate.clamp(0.25, 4.0).toStringAsFixed(2));
    final current = _playerSettings;
    final presets = List<double>.of(current.customSpeedPresets);
    if (!presets.contains(clamped)) {
      presets
        ..add(clamped)
        ..sort();
      await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            current.copyWith(customSpeedPresets: presets),
          );
    }
    await _setSpeed(clamped);
  }

  Future<void> _setVolume(double vol) async {
    final clamped = vol.clamp(0.0, 100.0);
    setState(() {
      _volume = clamped;
      _isMuted = clamped <= 0.01;
      if (clamped > 0.01) _lastNonZeroVolume = clamped;
    });
    await _player?.setVolume(clamped);
    if (!mounted) return;
    unawaited(
      ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            _playerSettings.copyWith(volume: clamped),
          ),
    );
  }

  Future<void> _toggleMute() async {
    final l10n = AppLocalizations.of(context);
    if (_isMuted || _volume <= 0.01) {
      await _setVolume(_lastNonZeroVolume > 0 ? _lastNonZeroVolume : 100.0);
      _showOsd(l10n.vpOsdUnmuted(_volume.round()));
    } else {
      _lastNonZeroVolume = _volume;
      setState(() => _isMuted = true);
      await _player?.setVolume(0.0);
      _showOsd(l10n.vpOsdMuted);
    }
  }

  void _toggleDanmaku() {
    final next = !_playerSettings.danmakuEnabled;
    _setQuick(null);
    unawaited(ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
          _playerSettings.copyWith(danmakuEnabled: next),
        ));
    final l = AppLocalizations.of(context);
    _showOsd(next ? l.vpOsdDanmakuOn : l.vpOsdDanmakuOff);
  }

  void _setQuick(_QuickPanel? next) {
    if (!mounted || _quick == next) return;
    _volumeLeave?.cancel();
    _draggingVolume = false;
    if (next != null) _cancelInput();
    setState(() {
      _quick = next;
      if (next != null) {
        _hudVisible = true;
        _drawerTab = _PlayerDrawerTab.none;
      }
    });
    _scheduleHudAutoHide();
  }

  void _hoverVolume(bool inside) {
    _overVolume = inside;
    _volumeLeave?.cancel();
    if (inside) {
      if (_drawerTab == _PlayerDrawerTab.none && _quick != _QuickPanel.speed) {
        _setQuick(_QuickPanel.volume);
      }
    } else if (_quick == _QuickPanel.volume && !_draggingVolume) {
      // Leave time to cross the small gap between the icon and the slider.
      _volumeLeave = Timer(const Duration(milliseconds: 220), () {
        if (mounted && !_overVolume && !_draggingVolume) _setQuick(null);
      });
    }
  }

  Future<void> _toggleFullscreen() async {
    _setQuick(null);
    final next = !_isFullscreen;
    if (next && _isMiniWindow) {
      _restoreWindowStateFromMini();
      _isMiniWindow = false;
    }
    _videoWindow?.window.isFullScreen = next;
    if (!next) _fitVideoWindow(restored: true);
    if (mounted) setState(() => _isFullscreen = next);
  }

  void _restoreWindowStateFromMini() {
    if (!_isMiniWindow) return;
    final size = _videoWindow?.exitPip();
    if (size == null || !mounted || size.isEmpty) return;
    unawaited(
      ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            _playerSettings.copyWith(pipWidth: size.width, pipHeight: size.height),
          ),
    );
  }

  Future<void> _exitMiniWindow({bool showOsd = false}) async {
    if (!_isMiniWindow) return;
    _restoreWindowStateFromMini();
    if (mounted) {
      setState(() => _isMiniWindow = false);
      if (showOsd) {
        _showOsd(AppLocalizations.of(context).vpOsdPipOff);
      }
    } else {
      _isMiniWindow = false;
    }
  }

  Future<void> _toggleMiniWindow() async {
    _setQuick(null);
    if (_isMiniWindow) {
      await _exitMiniWindow(showOsd: true);
      return;
    }
    if (_isFullscreen) {
      _videoWindow?.window.isFullScreen = false;
      _isFullscreen = false;
    }
    final settings = _playerSettings;
    _videoWindow?.enterPip(Size(settings.pipWidth, settings.pipHeight));
    if (mounted) {
      setState(() {
        _isMiniWindow = true;
        _drawerTab = _PlayerDrawerTab.none;
        _hudVisible = true;
      });
      _showOsd(AppLocalizations.of(context).vpOsdPipOn);
      _scheduleHudAutoHide();
    } else {
      _isMiniWindow = true;
    }
  }

  Future<bool> _loadSubtitleText(
    int request,
    String text,
    String label, {
    String? language,
    String? path,
  }) async {
    if (!mounted || _isClosing || request != _subtitleRequest) return false;
    final ep = _currentEpisode;
    await _subtitles?.prepareFonts(
      videoPath: ep.isOnline ? null : _nativePathFor(ep),
      subtitlePath: path,
    );
    if (!mounted || _isClosing || request != _subtitleRequest) return false;
    await _player?.setSubtitleTrack(
      SubtitleTrack.data(text, title: label, language: language),
    );
    if (!mounted || _isClosing || request != _subtitleRequest) return false;
    setState(() => _activeExternalSubLabel = label);
    return true;
  }

  Future<void> _selectLocalSubtitle(
    LocalSubtitleFile sub, {
    bool silent = false,
  }) async {
    final request = ++_subtitleRequest;
    final text = await ref
        .read(subtitleServiceProvider)
        .readLocalSubtitleText(sub.nativePath);
    if (!mounted || request != _subtitleRequest) return;
    if (text == null || text.trim().isEmpty) {
      if (!silent) _showOsd(AppLocalizations.of(context).vpOsdSubReadFailed);
      return;
    }
    final loaded = await _loadSubtitleText(
      request,
      text,
      sub.displayLabel,
      language: sub.languageHint,
      path: sub.nativePath,
    );
    if (loaded && mounted && !silent) {
      _showOsd(AppLocalizations.of(context).vpOsdSubLoaded(sub.fileName));
    }
  }

  Future<void> _pickLocalSubtitleFile() async {
    final ep = _currentEpisode;
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Subtitle Files',
          extensions: ['srt', 'ass', 'ssa', 'vtt', 'sub'],
        ),
      ],
    );
    if (file == null || !mounted || ep != _currentEpisode) return;
    final request = ++_subtitleRequest;
    final l10n = AppLocalizations.of(context);
    final text = await ref
        .read(subtitleServiceProvider)
        .readLocalSubtitleText(file.path);
    if (!mounted || request != _subtitleRequest) return;
    if (text == null || text.trim().isEmpty) {
      _showOsd(l10n.vpOsdSubEmpty);
      return;
    }
    if (await _loadSubtitleText(request, text, file.name, path: file.path)) {
      _showOsd(l10n.vpOsdLocalSubLoaded(file.name));
    }
  }

  Future<void> _openOnlineSubtitleSearch() async {
    final ep = _currentEpisode;
    final res = await showOnlineSubtitleSearchDialog(
      context: context,
      ref: ref,
      nativeVideoPath: _nativePathFor(_currentEpisode),
      videoTitle: _playlist.length > 1
          ? '${widget.entry.item.title} ${_currentEpisode.title}'
          : widget.entry.item.title,
    );
    if (res == null || !mounted || ep != _currentEpisode) return;
    final request = ++_subtitleRequest;
    final loaded = await _loadSubtitleText(
      request,
      res.content,
      res.label,
      path: res.savedPath,
    );
    if (!loaded || !mounted) return;
    if (res.savedPath != null) {
      // Refresh discovered sidecar subtitles.
      final updated = await ref
          .read(subtitleServiceProvider)
          .discoverLocalSubtitles(_nativePathFor(_currentEpisode));
      if (!mounted || request != _subtitleRequest) return;
      setState(() => _localSubtitles = updated);
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    _showOsd(
      res.savedPath != null
          ? l10n.vpOsdSubSavedAndLoaded
          : l10n.vpOsdOnlineSubLoaded(res.label),
    );
  }

  Future<void> _openDanmakuLoader() async {
    final res = await showDanmakuLoaderDialog(
      context: context,
      ref: ref,
      nativeVideoPath: _nativePathFor(_currentEpisode),
      videoTitle: _danmakuMatchTitleFor(_currentEpisode),
    );
    if (res == null || !mounted) return;
    _danmakuLoadGen++;
    setState(() {
      _danmakuComments = res.comments;
      _danmakuSourceLabel = res.label;
    });
    if (!_playerSettings.danmakuEnabled) {
      await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            _playerSettings.copyWith(danmakuEnabled: true),
          );
    }
    if (!mounted) return;
    _showOsd(AppLocalizations.of(context).vpOsdDanmakuLoaded(res.comments.length));
  }

  Future<void> _applySubtitleDelay(double nextSec) async {
    final rounded = double.parse(nextSec.clamp(-60.0, 60.0).toStringAsFixed(1));
    if (mounted) {
      setState(() => _subtitleDelaySec = rounded);
    } else {
      _subtitleDelaySec = rounded;
    }
    if (_player?.platform case final NativePlayer native) {
      try {
        await native.setProperty('sub-delay', rounded.toStringAsFixed(1));
      } catch (_) {}
    }
    if (mounted) {
      _showOsd(
        AppLocalizations.of(context)
            .vpOsdSubDelay(_formatSignedSeconds(rounded)),
      );
    }
  }

  Future<void> _setHwdecMode(String mode) async {
    final normalized = VideoPlayerSettings.normalizeHwdecMode(mode);
    final l10n = AppLocalizations.of(context);
    unawaited(
      ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
            _playerSettings.copyWith(hwdecMode: normalized),
          ),
    );
    if (_player?.platform case final NativePlayer native) {
      try {
        await native.setProperty('hwdec', normalized);
      } catch (_) {}
    }
    if (mounted) {
      _showOsd(l10n.vpOsdDecodeSwitched(_hwdecLabel(normalized, l10n)));
    }
  }

  Future<void> _updateSkipConfig(VideoSkipConfig next) async {
    final l10n = AppLocalizations.of(context);
    await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
          _playerSettings.withWorkSkipConfig(_skipWorkKey, next),
        );
    if (!mounted) return;
    final introLabel = next.hasIntro
        ? _formatDuration(Duration(seconds: next.introSeconds))
        : l10n.vpSkipOff;
    final outroLabel = next.hasOutro
        ? _formatDuration(Duration(seconds: next.outroSeconds))
        : l10n.vpSkipOff;
    _showOsd(l10n.vpOsdSkipUpdated(introLabel, outroLabel));
  }

  Future<void> _captureScreenshot() async {
    if (_capturingScreenshot) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _capturingScreenshot = true);
    try {
      final bytes = await _player?.screenshot(
        format: 'image/png',
        includeLibassSubtitles: true,
      );
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        _showOsd(l10n.vpOsdScreenshotUnavailable);
        return;
      }
      final ep = _currentEpisode;
      final posText =
          _formatDuration(_positionNotifier.value).replaceAll(':', '-');
      final stem = _playlist.length > 1
          ? '${widget.entry.item.title}_${ep.title}_$posText'
          : '${widget.entry.item.title}_$posText';
      final savedPath = await ref
          .read(desktopFileExportServiceProvider)
          .saveVideoScreenshot(
            pngBytes: bytes,
            suggestedBaseName: stem,
            customDirectory: _playerSettings.screenshotDirectory,
          );
      if (!mounted) return;
      setState(() => _lastScreenshotPath = savedPath);
      final fileName = savedPath.split(RegExp(r'[/\\]')).last;
      _showOsd(l10n.vpOsdScreenshotSaved(fileName));
    } catch (e) {
      if (mounted) {
        _showOsd(l10n.vpOsdScreenshotFailed('$e'));
      }
    } finally {
      if (mounted) setState(() => _capturingScreenshot = false);
    }
  }

  Future<void> _openScreenshotFolder() async {
    final exporter = ref.read(desktopFileExportServiceProvider);
    final customDir = _playerSettings.screenshotDirectory.trim();
    final target = _lastScreenshotPath ??
        (customDir.isNotEmpty
            ? customDir
            : exporter.defaultScreenshotDirectory);
    try {
      await ref.read(externalPlayerLauncherProvider).openFolderInExplorer(
            target,
          );
    } catch (_) {}
  }

  static String _formatSignedSeconds(double sec) {
    final clean = sec.abs() < 0.05 ? 0.0 : sec;
    final sign = clean > 0 ? '+' : '';
    return '$sign${clean.toStringAsFixed(1)}';
  }

  String _hwdecLabel(String mode, AppLocalizations l10n) => switch (mode) {
        'auto-safe' => l10n.vpDecodeAutoSafe,
        'no' => l10n.vpDecodeSoftware,
        _ => l10n.vpDecodeAuto,
      };

  Future<void> _openInExternalPlayer() async {
    final ep = _currentEpisode;
    if (ep.isOnline) {
      _showOsd(AppLocalizations.of(context).vpOsdOnlineExternalUnsupported);
      return;
    }
    await _player?.pause();
    await _persistProgress();
    final nativePath = _nativePathFor(ep);
    final customPath =
        ref.read(appSettingsProvider).asData?.value.customVideoPlayerPath;
    try {
      await ref.read(externalPlayerLauncherProvider).launchVideo(
            nativePath,
            customPlayerExecutable: customPath,
          );
    } catch (e) {
      if (!mounted) return;
      showModernToast(
        context,
        title: AppLocalizations.of(context).playExternal,
        message: AppLocalizations.of(context).errorOpenExternalPlayer('$e'),
        severity: ModernToastSeverity.error,
      );
    }
  }

  bool _isEditableTextFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _setQuick(null);
      _cancelInput();
    }
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.state == ViewFocusState.unfocused &&
        event.viewId == View.of(context).viewId) {
      _setQuick(null);
      _cancelInput();
    }
  }

  void _cancelInput() {
    _stopHold();
    if (_isScrubbing) _timeline.currentState?.cancel();
  }

  void _startBoost({bool mouse = false}) {
    if (!mounted ||
        _isClosing ||
        _playbackErrorMessage != null ||
        _isScrubbing ||
        _drawerTab != _PlayerDrawerTab.none ||
        ModalRoute.of(context)?.isCurrent != true ||
        _isEditableTextFocused() ||
        _boosting) {
      return;
    }
    _mouseBoost = mouse;
    _pauseAfterBoost = !_isPlaying;
    _autoAdvance.cancel();
    _osdTimer?.cancel();
    setState(() {
      _boosting = true;
      _osdMessage = null;
    });
    unawaited(_player?.setRate(3.0));
    if (_pauseAfterBoost) unawaited(_player?.play());
  }

  void _stopHold() {
    _spaceDelay?.cancel();
    _spaceDown = false;
    _mouseBoost = false;
    if (!_boosting) return;
    setState(() => _boosting = false);
    unawaited(_player?.setRate(_playbackRate));
    if (_pauseAfterBoost) unawaited(_player?.pause());
    _pauseAfterBoost = false;
    _showOsd(
      AppLocalizations.of(context).vpOsdSpeed(_formatSpeed(_playbackRate)),
    );
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || _isClosing) return false;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final blocked =
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed;
    if (key == LogicalKeyboardKey.space && event is KeyUpEvent && _spaceDown) {
      final tap =
          !_boosting &&
          !blocked &&
          !event.synthesized &&
          !_isEditableTextFocused() &&
          ModalRoute.of(context)?.isCurrent == true;
      _stopHold();
      if (tap) unawaited(_togglePlayPause());
      return true;
    }
    if (!blocked && event is KeyDownEvent && key == LogicalKeyboardKey.escape &&
        ModalRoute.of(context)?.isCurrent == true) {
      if (_quick != null) {
        _setQuick(null);
        return true;
      }
      if (_drawerTab != _PlayerDrawerTab.none) {
        _toggleDrawer(_drawerTab);
        return true;
      }
    }
    if (blocked ||
        _isEditableTextFocused() ||
        ModalRoute.of(context)?.isCurrent != true) {
      if (_spaceDown) _stopHold();
      return false;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    if (_quick == _QuickPanel.speed &&
        (_speedMenuKey.currentState?.handleKey(key, repeat: event is KeyRepeatEvent) ?? false)) {
      return true;
    }
    if (_isScrubbing) {
      if (key == LogicalKeyboardKey.escape) _timeline.currentState?.cancel();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      final step = keyboard.isShiftPressed ? 30 : 1;
      unawaited(
        _seekBy(
          Duration(
            seconds: key == LogicalKeyboardKey.arrowRight ? step : -step,
          ),
        ),
      );
      return true;
    }
    if (event is KeyRepeatEvent) {
      return key == LogicalKeyboardKey.space && _spaceDown;
    }
    if (key == LogicalKeyboardKey.space) {
      if (!_mouseBoost && !_spaceDown) {
        _spaceDown = true;
        _spaceDelay = Timer(const Duration(milliseconds: 350), _startBoost);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      unawaited(_setVolume(_volume + 5));
      _showOsd(AppLocalizations.of(context).vpOsdVolume(_volume.round()));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(_setVolume(_volume - 5));
      _showOsd(AppLocalizations.of(context).vpOsdVolume(_volume.round()));
      return true;
    }
    if (key == LogicalKeyboardKey.keyM) {
      unawaited(_toggleMute());
      return true;
    }
    if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.f11) {
      unawaited(_toggleFullscreen());
      return true;
    }
    if (key == LogicalKeyboardKey.keyP) {
      unawaited(_toggleMiniWindow());
      return true;
    }
    if (key == LogicalKeyboardKey.keyD) {
      _toggleDanmaku();
      return true;
    }
    if (key == LogicalKeyboardKey.keyC) {
      unawaited(_setSpeed(_playbackRate + 0.25));
      return true;
    }
    if (key == LogicalKeyboardKey.keyX) {
      unawaited(_setSpeed(_playbackRate - 0.25));
      return true;
    }
    if (key == LogicalKeyboardKey.keyZ) {
      unawaited(_setSpeed(1.0));
      return true;
    }
    if (key == LogicalKeyboardKey.keyS) {
      unawaited(_captureScreenshot());
      return true;
    }
    if (key == LogicalKeyboardKey.keyG) {
      unawaited(_applySubtitleDelay(_subtitleDelaySec - 0.5));
      return true;
    }
    if (key == LogicalKeyboardKey.keyH) {
      unawaited(_applySubtitleDelay(_subtitleDelaySec + 0.5));
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_isFullscreen) {
        unawaited(_toggleFullscreen());
        return true;
      }
      if (_isMiniWindow) {
        unawaited(_exitMiniWindow(showOsd: true));
        return true;
      }
      unawaited(_closePlayer());
      return true;
    }
    return false;
  }

  Future<void> _closePlayer() async {
    if (_isClosing) return;
    _cancelInput();
    _isClosing = true;
    _autoAdvance.cancel();
    if (_isMiniWindow) {
      _restoreWindowStateFromMini();
      _isMiniWindow = false;
    }
    if (_isFullscreen) _videoWindow?.window.isFullScreen = false;
    await _persistProgress();
    if (mounted) Navigator.of(context).pop();
  }

  void _toggleDrawer(_PlayerDrawerTab tab) {
    _setQuick(null);
    _cancelInput();
    final nextTab = _drawerTab == tab ? _PlayerDrawerTab.none : tab;
    if (nextTab == _PlayerDrawerTab.episodes) _episodeFractions = null;
    setState(() {
      _drawerTab = nextTab;
      _hudVisible = true;
    });
    if (_drawerTab == _PlayerDrawerTab.none) {
      _scheduleHudAutoHide();
    } else {
      _hudHideTimer?.cancel();
      if (_drawerTab == _PlayerDrawerTab.sources &&
          _onlineSources.length <= 1 &&
          !_searchedMoreOnlineOnce) {
        unawaited(_searchMoreOnlineVideoSources());
      }
    }
  }

  (BoxFit, double?) _resolveAspectRatio(String mode) => switch (mode) {
        '16:9' => (BoxFit.contain, 16 / 9),
        '4:3' => (BoxFit.contain, 4 / 3),
        'fill' => (BoxFit.cover, _naturalAspectRatio),
        'stretch' => (BoxFit.fill, _naturalAspectRatio),
        _ => (BoxFit.contain, _naturalAspectRatio),
      };

  DanmakuHeatmapData _heatmapFor(Duration duration) {
    final durSec = duration.inSeconds;
    if (_danmakuComments.isEmpty || durSec <= 0) {
      return const DanmakuHeatmapData(
        counts: [],
        normalized: [],
        maxCount: 0,
        totalCount: 0,
        bucketDurationSec: 0.0,
      );
    }
    if (identical(_cachedHeatmapComments, _danmakuComments) &&
        _cachedHeatmapDurationSec == durSec &&
        (_cachedHeatmapOffsetSec - _danmakuOffsetSec).abs() < 0.01) {
      return _cachedHeatmapData;
    }
    _cachedHeatmapComments = _danmakuComments;
    _cachedHeatmapDurationSec = durSec;
    _cachedHeatmapOffsetSec = _danmakuOffsetSec;
    _cachedHeatmapData = DanmakuHeatmapBuilder.build(
      comments: _danmakuComments,
      durationSec: duration.inMilliseconds / 1000.0,
      timeOffsetSec: _danmakuOffsetSec,
    );
    return _cachedHeatmapData;
  }

  bool _isActiveOnlineSourcePair(OnlineResultPair p) {
    final cur = _activeOnlinePair;
    if (cur != null) {
      return cur.source.uuid == p.source.uuid &&
          cur.item.detailUrl == p.item.detailUrl;
    }
    return _playlist.isNotEmpty &&
        _playlist.first.onlineSource?.uuid == p.source.uuid;
  }

  String _localizedQualityLabel(
    OnlineQualityBadge badge,
    AppLocalizations l10n,
  ) =>
      switch (badge.code) {
        'blueray' => l10n.qualityTagBlueRay,
        'hd' => l10n.qualityTagHd,
        'sd' => l10n.qualityTagSd,
        'cam' => l10n.qualityTagCam,
        'lossless' => l10n.qualityTagLossless,
        'live' => l10n.qualityTagLive,
        _ => badge.code,
      };

  String _engineShortLabel(OnlineSourceEngineType engine) => switch (engine) {
        OnlineSourceEngineType.maccms => 'CMS',
        OnlineSourceEngineType.tvBoxRemote => 'TVBox4',
        OnlineSourceEngineType.drpyJs => 'DRPY',
        OnlineSourceEngineType.iptvLive => 'IPTV',
        OnlineSourceEngineType.jellyfin => 'Jellyfin',
        OnlineSourceEngineType.emby => 'Emby',
        _ => '',
      };

  Future<void> _searchMoreOnlineVideoSources() async {
    if (_searchingMoreOnlineSources) return;
    final allSources = await ref
        .read(onlineSourceRepositoryProvider)
        .getActiveSources(mediaType: MediaType.video);
    if (!mounted) return;
    final knownUuids = {for (final p in _onlineSources) p.source.uuid};
    final targets = allSources
        .where((s) => s.enabled && s.hasSearch && !knownUuids.contains(s.uuid))
        .toList(growable: false);
    final workTitle = widget.entry.item.title.trim();
    if (targets.isEmpty || workTitle.isEmpty) {
      setState(() => _searchedMoreOnlineOnce = true);
      return;
    }

    setState(() {
      _searchingMoreOnlineSources = true;
      _searchedMoreOnlineOnce = true;
    });

    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    final svc = ref.read(onlineSourceServiceProvider);
    var nextIdx = 0;
    const concurrency = 4;

    Future<void> worker() async {
      while (true) {
        if (!mounted) return;
        final i = nextIdx;
        if (i >= targets.length) return;
        nextIdx++;
        final src = targets[i];
        try {
          final list = await svc
              .search(
                source: src,
                query: workTitle,
                page: 1,
                httpProxy: proxy,
              )
              .timeout(const Duration(seconds: 10));
          if (!mounted) return;
          final hits = <OnlineResultPair>[];
          for (final cand in list) {
            if (OnlineWorkAggregator.matchesWork(
              mediaType: MediaType.video,
              targetTitle: workTitle,
              candidate: cand,
            )) {
              hits.add((source: src, item: cand));
            }
          }
          if (hits.isNotEmpty) {
            setState(() {
              final next = List<OnlineResultPair>.of(_onlineSources);
              for (final h in hits) {
                final exists = next.any(
                  (e) =>
                      e.source.uuid == h.source.uuid &&
                      e.item.detailUrl == h.item.detailUrl,
                );
                if (!exists) next.add(h);
              }
              _onlineSources = next;
            });
          }
        } catch (_) {}
      }
    }

    try {
      await Future.wait([
        for (var w = 0;
            w < (targets.length < concurrency ? targets.length : concurrency);
            w++)
          worker(),
      ]);
    } finally {
      if (mounted) {
        setState(() => _searchingMoreOnlineSources = false);
      }
    }
  }

  Future<void> _switchOnlineVideoSource(OnlineResultPair target) async {
    if (_switchingSource || _isActiveOnlineSourcePair(target)) return;
    _cancelInput();
    _autoAdvance.cancel();
    final l10n = AppLocalizations.of(context);
    final previousError = _playbackErrorMessage;
    final resumePos = _failurePosition ?? _positionNotifier.value;
    final prevIndex = _currentIndex;
    final prevTitle = _playlist.isNotEmpty ? _currentEpisode.title : '';

    setState(() {
      _switchingSource = true;
      _playbackErrorMessage = null;
    });

    final proxy = ref
        .read(appSettingsProvider)
        .asData
        ?.value
        .videoScraperSettings
        .httpProxy;
    try {
      final detail = await ref
          .read(onlineSourceServiceProvider)
          .fetchDetailAndToc(
            source: target.source,
            item: target.item,
            httpProxy: proxy,
          );
      if (!mounted) return;
      if (detail.chapters.isEmpty) {
        throw StateError(l10n.odTocEmptyRuleHint);
      }

      final newPlaylist = [
        for (final ch in detail.chapters)
          VideoPlaylistItem(
            title: ch.title,
            relativePath: '',
            badge: '${ch.index + 1}',
            onlineSource: target.source,
            onlineChapter: ch,
            onlineCoverUrl: detail.coverUrl ?? target.item.coverUrl,
          ),
      ];
      final targetIdx = matchOnlineEpisode(
        [for (final ch in detail.chapters) ch.title],
        prevTitle,
        prevIndex,
      );

      setState(() {
        _playlist = newPlaylist;
        _failedRouteIndices.clear();
        _activeOnlinePair = target;
        if (!_onlineSources.any(
          (p) =>
              p.source.uuid == target.source.uuid &&
              p.item.detailUrl == target.item.detailUrl,
        )) {
          _onlineSources = [..._onlineSources, target];
        }
        _currentIndex = targetIdx;
        _switchingSource = false;
        _drawerTab = _PlayerDrawerTab.none;
      });
      _showOsd(
        l10n.vpOsdSwitchedSource(
          target.source.name,
          newPlaylist[targetIdx].title,
        ),
      );
      await _openEpisode(
        targetIdx,
        initialResumePos: resumePos > Duration.zero ? resumePos : null,
        retry: previousError != null,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _switchingSource = false;
        _playbackErrorMessage = previousError;
      });
      _showOsd(l10n.vpOsdSwitchSourceFailed(VideoPlayerPage.errorDetails('$e')));
    }
  }

  static String _formatDuration(Duration d) {
    final totalSec = math.max(0, d.inSeconds);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:'
          '${m.toString().padLeft(2, '0')}:'
          '${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static String _formatSpeed(double speed) {
    if ((speed - speed.roundToDouble()).abs() < 0.005) {
      return '${speed.toStringAsFixed(1)}x';
    }
    final two = speed.toStringAsFixed(2);
    return '${two.endsWith('0') ? two.substring(0, two.length - 1) : two}x';
  }

  void _syncSystemMediaState() {
    final coordinator = _mediaCoordinator;
    if (coordinator == null || _playlist.isEmpty) return;
    final ep = _currentEpisode;
    coordinator.pushForegroundMediaState(
      SystemMediaPlaybackState(
        hasActiveMedia: true,
        isPlaying: _isPlaying,
        title: _playlist.length > 1 ? ep.title : widget.entry.item.title,
        artist: _playlist.length > 1 ? widget.entry.item.title : '',
        album: '',
        coverCacheKey: widget.entry.item.coverCacheKey,
        canNext: _currentIndex + 1 < _playlist.length,
        canPrevious: _currentIndex > 0,
        isVideo: true,
      ),
    );
  }

  @override
  void dispose() {
    _autoAdvance.cancel();
    if (_activityPlaybackToken != 0) {
      _activityTracker?.endSession(_activityPlaybackToken);
      _activityPlaybackToken = 0;
    }
    activeReaderAiTriggerCount.value =
        math.max(0, activeReaderAiTriggerCount.value - 1);
    if (_isMiniWindow) {
      _restoreWindowStateFromMini();
      _isMiniWindow = false;
    }
    _windowFitTimer?.cancel();
    _videoWindow?.restore();
    if (_videoWindow != null) activeVideoWindow.value = false;
    WidgetsBinding.instance.removeObserver(this);
    _spaceDelay?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    if (_foregroundMediaDelegate != null) {
      _mediaCoordinator?.unregisterForegroundMedia(_foregroundMediaDelegate!);
      _foregroundMediaDelegate = null;
    }
    if (_windowListenerId != null) {
      WindowManager.instance.removeListener(_windowListenerId!);
      _windowListenerId = null;
    }
    _hudHideTimer?.cancel();
    _volumeLeave?.cancel();
    _progressSaveTimer?.cancel();
    _osdTimer?.cancel();
    final snapshot = _captureProgressSnapshot();
    _progressSourcesDisposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    final player = _player;
    _player = null;
    // Capture first, then persist from the snapshot and only afterwards
    // release the player so a close/Esc cannot drop the last few seconds.
    unawaited(() async {
      try {
        await _persistChain;
        await _persistSnapshot(snapshot);
      } finally {
        try {
          await player?.dispose();
        } finally {
          await _subtitles?.dispose();
        }
      }
    }());
    _positionNotifier.dispose();
    _durationNotifier.dispose();
    _bufferNotifier.dispose();
    _customSpeedCtrl.dispose();
    _blockKeywordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(appSettingsProvider).asData?.value.videoPlayerSettings ??
            const VideoPlayerSettings();
    ref.listen(
      appSettingsProvider.select((value) => value.asData?.value.videoPlayerSettings),
      (previous, next) {
        if (next == null) return;
        unawaited(_subtitles?.apply(next));
        if (previous?.aspectRatioMode != next.aspectRatioMode) {
          _fitVideoWindow();
        }
      },
    );
    _rememberPlaybackProgress = settings.rememberPlaybackProgress;
    final (videoFit, aspectRatio) =
        _resolveAspectRatio(settings.aspectRatioMode);
    final ep = _currentEpisode;
    final titleText = _playlist.length > 1
        ? '${widget.entry.item.title} · ${ep.badge != null ? '${ep.badge} ' : ''}${ep.title}'
        : widget.entry.item.title;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_closePlayer());
      },
      child: ColoredBox(
      color: const Color(0xFF000000),
      child: MouseRegion(
        key: const Key('vp_root_mouse_region'),
        cursor: _hudVisible || _drawerTab != _PlayerDrawerTab.none
            ? SystemMouseCursors.basic
            : SystemMouseCursors.none,
        onEnter: (_) => _revealHud(),
        onHover: (_) => _revealHud(),
        onExit: (_) => _hideHudImmediatelyOnExit(),
        child: Listener(
          onPointerCancel: (_) {
            if (_mouseBoost) _stopHold();
            if (_draggingVolume) {
              _draggingVolume = false;
              _setQuick(null);
            }
          },
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent &&
                signal.scrollDelta.dy != 0 &&
                _quick != _QuickPanel.speed &&
                _drawerTab == _PlayerDrawerTab.none) {
              final delta = signal.scrollDelta.dy < 0 ? 5.0 : -5.0;
              unawaited(_setVolume(_volume + delta));
              _showOsd(
                AppLocalizations.of(context).vpOsdVolume(_volume.round()),
              );
            }
          },
          child: Stack(
            children: [
              // 1. Hardware-accelerated video surface
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('vp_video_surface'),
                  behavior: HitTestBehavior.opaque,
                  onLongPressStart: (_) => _startBoost(mouse: true),
                  onLongPressEnd: (_) {
                    if (_mouseBoost) _stopHold();
                  },
                  onLongPressCancel: () {
                    if (_mouseBoost) _stopHold();
                  },
                  onTap: () {
                    if (_quick != null) {
                      _setQuick(null);
                      return;
                    }
                    if (_drawerTab != _PlayerDrawerTab.none) {
                      setState(() => _drawerTab = _PlayerDrawerTab.none);
                      _scheduleHudAutoHide();
                      return;
                    }
                    _revealHud();
                    unawaited(_togglePlayPause());
                  },
                  onDoubleTap: () => unawaited(
                    _isMiniWindow
                        ? _exitMiniWindow(showOsd: true)
                        : _toggleFullscreen(),
                  ),
                  child: _videoController != null
                      ? m.Material(
                          type: m.MaterialType.transparency,
                          child: Video(
                            // Key changes only when transitioning from an explicit
                            // aspectRatio to null (working around media_kit_video's
                            // `copyWith(aspectRatio: null)` sticky bug).
                            key: ValueKey(
                              aspectRatio == null
                                  ? 'video_auto_null'
                                  : 'video_explicit_ar',
                            ),
                            controller: _videoController!,
                            controls: NoVideoControls,
                            fit: videoFit,
                            aspectRatio: aspectRatio,
                            fill: const Color(0xFF000000),
                          ),
                        )
                      : const Center(
                          child: Icon(
                            AppIcons.videoFilled,
                            size: 56,
                            color: Color(0x55FFFFFF),
                          ),
                        ),
                ),
              ),

              // 2. Danmaku overlay (non-blocking)
              Positioned.fill(
                child: DanmakuOverlay(
                  comments: _danmakuComments,
                  positionListenable: _positionNotifier,
                  isPlaying: _isPlaying,
                  playbackRate: _boosting ? 3.0 : _playbackRate,
                  settings: settings,
                  timeOffsetSec: _danmakuOffsetSec,
                ),
              ),

              // 3. Buffering indicator or explicit playback failure
              if (_playbackErrorMessage != null)
                Positioned.fill(
                  child: _buildPlaybackErrorOverlay(),
                )
              else if (_isBuffering)
                Center(
                  child: ProgressRing(
                    activeColor: context.palette.accentOnDark,
                  ),
                ),

              if (!_isMiniWindow && !_skipNextOnce && _drawerTab == _PlayerDrawerTab.none
                  && _hasConsecutiveEpisode && settings.autoPlayNextEpisode &&
                  !_isScrubbing && !_switchingSource && _playbackErrorMessage == null)
                Positioned(
                  right: 20,
                  bottom: _hudVisible ? 125 : 24,
                  width: math.min(330.0, MediaQuery.sizeOf(context).width - 40),
                  child: _buildUpNext(settings),
                ),

              // 4. Transient center-top OSD pill (speed, seek, volume, danmaku)
              if (_boosting || _osdMessage != null)
                Positioned(
                  top: 66,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0D1117),
                          borderRadius: AppRadii.fullAll,
                          border: Border.all(
                            color: const Color(0x33FFFFFF),
                          ),
                        ),
                        child: Text(
                          _boosting ? AppLocalizations.of(context).vpBoostActive : _osdMessage!,
                          key: const Key('vp_osd'),
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // 5. Auto-hiding Top Cinema Bar + Window Chrome (or compact PiP top bar)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  key: const Key('vp_top_hud_opacity'),
                  opacity: _hudVisible ? 1.0 : 0.0,
                  duration: AppDurations.fast,
                  child: IgnorePointer(
                    ignoring: !_hudVisible,
                    child: _isMiniWindow
                        ? _buildMiniTopBar(titleText)
                        : Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xD907090D),
                                  Color(0x6607090D),
                                  Color(0x0007090D),
                                ],
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!_isFullscreen)
                                  CustomTitleBar(
                                    title: '',
                                    forceDark: true,
                                    height: 34,
                                    leading: Padding(
                                      padding: const EdgeInsets.only(left: 10),
                                      child: _CinemaHudButton(
                                        icon: AppIcons.back,
                                        label: AppLocalizations.of(context).vpBack,
                                        onPressed: _closePlayer,
                                      ),
                                    ),
                                  ),
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    18,
                                    _isFullscreen ? 14 : 2,
                                    18,
                                    14,
                                  ),
                                  child: Row(
                                    children: [
                                      if (_isFullscreen) ...[
                                        _CinemaHudButton(
                                          icon: AppIcons.back,
                                          label: AppLocalizations.of(context).vpBack,
                                          onPressed: _closePlayer,
                                        ),
                                        const SizedBox(width: 10),
                                      ],
                                      Expanded(
                                        child: Text(
                                          titleText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFFFFFFFF),
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            shadows: [
                                              Shadow(
                                                color: Color(0xAA000000),
                                                blurRadius: 6,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      _CinemaHudButton(
                                        key: const Key('vp_ai_assistant_btn'),
                                        icon: AppIcons.botFilled,
                                        label: AppLocalizations.of(context)
                                            .aiAssistantTitle,
                                        onPressed: () => ref
                                            .read(aiAssistantProvider.notifier)
                                            .toggleDrawer(),
                                      ),
                                      const SizedBox(width: 8),
                                      _CinemaHudButton(
                                        key: const Key('video_player_pip_btn'),
                                        icon: AppIcons.pin,
                                        label: AppLocalizations.of(context)
                                            .vpPipBtn,
                                        active: _isMiniWindow,
                                        onPressed: () =>
                                            unawaited(_toggleMiniWindow()),
                                      ),
                                      const SizedBox(width: 8),
                                      _CinemaHudButton(
                                        key: const Key('video_player_screenshot_btn'),
                                        icon: AppIcons.camera,
                                        label: AppLocalizations.of(context)
                                            .vpScreenshotBtn,
                                        onPressed: () =>
                                            unawaited(_captureScreenshot()),
                                      ),
                                      const SizedBox(width: 8),
                                      _CinemaHudButton(
                                        icon: AppIcons.openExternal,
                                        label: AppLocalizations.of(context)
                                            .vpExternalPlay,
                                        onPressed: _openInExternalPlayer,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),

              if (_quick == _QuickPanel.speed)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _setQuick(null),
                  ),
                ),

              // 6. Auto-hiding Bottom Frosted Transport Controls
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  key: const Key('vp_bottom_hud_opacity'),
                  opacity: _hudVisible ? 1.0 : 0.0,
                  duration: AppDurations.fast,
                  child: IgnorePointer(
                    ignoring: !_hudVisible,
                    child: MouseRegion(
                      onEnter: (_) {
                        _overControls = true;
                        _hudHideTimer?.cancel();
                      },
                      onExit: (_) {
                        _overControls = false;
                        if (mounted) _scheduleHudAutoHide();
                      },
                      child: _isMiniWindow
                          ? _buildMiniBottomControls()
                          : _buildBottomControls(settings),
                    ),
                  ),
                ),
              ),

              if (_quick != null && !_isMiniWindow) _buildQuickPanel(settings),

              // Settings and the standalone episode picker share one position.
              if (!_isMiniWindow && _drawerTab != _PlayerDrawerTab.none)
                Positioned(
                  top: MediaQuery.sizeOf(context).height < 480 ? 8 : _isFullscreen ? 56 : 80,
                  right: 12,
                  bottom: MediaQuery.sizeOf(context).height < 440
                      ? 8
                      : MediaQuery.sizeOf(context).width < 730 ? 128 : 96,
                  width: math.min(368.0, MediaQuery.sizeOf(context).width - 24),
                  child: _drawerTab == _PlayerDrawerTab.episodes
                      ? _buildEpisodesDrawer(settings)
                      : _buildRightDrawer(settings),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Future<void> _switchToSameSourceRoute({
    required int playlistIndex,
    required String routeName,
  }) async {
    if (playlistIndex == _currentIndex ||
        playlistIndex < 0 ||
        playlistIndex >= _playlist.length) {
      return;
    }
    final resumePos =
        _failurePosition ??
        (_positionNotifier.value > Duration.zero
            ? _positionNotifier.value
            : _pendingResumePos);
    await _openEpisode(
      playlistIndex,
      initialResumePos: resumePos,
      retry: _failurePosition != null,
    );
    if (!mounted) return;
    _showOsd(AppLocalizations.of(context).vpOsdSwitchedRoute(routeName));
  }

  Widget _buildUpNext(VideoPlayerSettings settings) {
    final index = _currentIndex;
    final next = _playlist[index + 1];
    final l = AppLocalizations.of(context);
    final artwork = next.stillKey ?? widget.entry.item.coverCacheKey;
    return AnimatedBuilder(
      animation: Listenable.merge([_positionNotifier, _durationNotifier]),
      builder: (context, child) {
        final seconds = episodeCountdown(
          position: _positionNotifier.value,
          duration: _durationNotifier.value,
          config: settings.skipConfigForWork(_skipWorkKey),
        );
        if (seconds == null) return const SizedBox.shrink();
        return Container(
          key: const Key('vp_next_notice'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xED10151F),
            borderRadius: AppRadii.mdAll,
            border: Border.all(color: const Color(0x3DFFFFFF)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: AppRadii.smAll,
                    child: SizedBox(
                      width: 78,
                      height: 46,
                      child: Consumer(
                        builder: (context, ref, _) {
                          final source = next.onlineSource;
                          if (next.onlineCoverUrl != null &&
                              next.offlineTotalChapters == null &&
                              source != null &&
                              source.enabled) {
                            return OnlineCoverImage(
                              url: next.onlineCoverUrl,
                              mediaType: MediaType.video,
                              headers: {
                                'Referer': source.normalizedBaseUrl,
                                ...source.headers,
                              },
                            );
                          }
                          final bytes = artwork == null
                              ? null
                              : ref
                                    .watch(coverBytesProvider(artwork))
                                    .asData
                                    ?.value;
                          const placeholder = ColoredBox(
                            color: Color(0x22FFFFFF),
                            child: Icon(
                              AppIcons.skipNext,
                              color: Colors.white,
                              size: 24,
                            ),
                          );
                          return bytes == null
                              ? placeholder
                              : Image.memory(
                                  bytes,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => placeholder,
                                );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.vpCountdown(seconds),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.palette.accentOnDark,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          next.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _CinemaHudButton(
                      key: const Key('vp_cancel_next'),
                      label: l.vpCancelNext,
                      onPressed: () {
                        _autoAdvance.cancel();
                        setState(() => _skipNextOnce = true);
                        _showOsd(l.vpNextCancelled);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CinemaHudButton(
                      key: const Key('vp_play_next_now'),
                      label: l.vpPlayNow,
                      icon: AppIcons.play,
                      active: true,
                      onPressed: () async {
                        if (index != _currentIndex || _skipNextOnce) return;
                        _autoAdvance.cancel();
                        await _onPlaybackCompleted(immediate: true);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlaybackErrorOverlay() {
    final l10n = AppLocalizations.of(context);
    final routeCandidates = _isOnlineVideo
        ? VideoPlayerPage.findRouteCandidatesForEpisode(
            _playlist,
            _currentIndex,
          )
        : const <
            ({
              int playlistIndex,
              String routeName,
              String episodeLabel,
              bool isCurrent,
            })
          >[];
    final altRoutes = routeCandidates
        .where((r) => !r.isCurrent)
        .toList(growable: false);
    final nextRoute = altRoutes.isEmpty
        ? null
        : (altRoutes
                  .where((r) => !_failedRouteIndices.contains(r.playlistIndex))
                  .firstOrNull ??
              altRoutes.first);

    return ColoredBox(
      color: const Color(0xCC07090D),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              _isMiniWindow ? 36 : 78,
              24,
              _isMiniWindow ? 64 : 112,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  AppIcons.videoFilled,
                  size: 42,
                  color: Color(0x99FFFFFF),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.videoPlaybackErrorTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _playbackErrorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xCCFFFFFF),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (nextRoute != null)
                      ModernPillButton(
                        key: const Key('video_playback_error_switch_route_btn'),
                        icon: AppIcons.swap,
                        label: l10n.vpSwitchRouteNextBtn(nextRoute.routeName),
                        variant: ModernButtonVariant.primary,
                        onPressed: () => unawaited(
                          _switchToSameSourceRoute(
                            playlistIndex: nextRoute.playlistIndex,
                            routeName: nextRoute.routeName,
                          ),
                        ),
                      ),
                    ModernPillButton(
                      key: const Key('video_playback_retry_btn'),
                      icon: AppIcons.refresh,
                      label: l10n.videoPlaybackRetry,
                      variant: nextRoute != null
                          ? ModernButtonVariant.subtle
                          : ModernButtonVariant.primary,
                      onPressed: () => unawaited(
                        _openEpisode(
                          _currentIndex,
                          initialResumePos:
                              _failurePosition ?? _pendingResumePos,
                          retry: true,
                        ),
                      ),
                    ),
                    if (_isOnlineVideo &&
                        _currentEpisode.offlineTotalChapters == null)
                      _CinemaHudButton(
                        key: const Key(
                          'video_playback_error_switch_source_btn',
                        ),
                        icon: AppIcons.globe,
                        label: l10n.vpSwitchSameWorkSourceBtn,
                        active: true,
                        onPressed: () =>
                            _toggleDrawer(_PlayerDrawerTab.sources),
                      ),
                    if (!_currentEpisode.isOnline) ...[
                      _CinemaHudButton(
                        key: const Key('vp_failure_folder'),
                        icon: AppIcons.folderOpen,
                        label: l10n.openFolder,
                        onPressed: () async {
                          try {
                            await ref
                                .read(videoPlaybackActionsProvider)
                                .openInExplorer(
                                  widget.entry.sourceRootPath,
                                  _currentEpisode.relativePath,
                                );
                          } catch (_) {
                            if (mounted) _showOsd(l10n.vpOpenFolderFailed);
                          }
                        },
                      ),
                      _CinemaHudButton(
                        icon: AppIcons.openExternal,
                        label: l10n.videoPlaybackOpenExternal,
                        onPressed: () => unawaited(_openInExternalPlayer()),
                      ),
                    ],
                    _CinemaHudButton(
                      key: const Key('vp_failure_details'),
                      label: _showDiagnostics
                          ? l10n.vpCollapseError
                          : l10n.vpErrorDetails,
                      onPressed: () =>
                          setState(() => _showDiagnostics = !_showDiagnostics),
                    ),
                  ],
                ),
                if (_showDiagnostics) ...[
                  const SizedBox(height: 12),
                  Text(
                    [
                      if (!_currentEpisode.isOnline)
                        _currentEpisode.relativePath
                      else
                        VideoPlayerPage.errorDetails(_currentEpisode.title),
                      if (_failurePosition != null)
                        _formatDuration(_failurePosition!),
                      if (_diagnostic?.isNotEmpty == true &&
                          _diagnostic != _playbackErrorMessage)
                        _diagnostic!,
                    ].join('\n'),
                    key: const Key('vp_diagnostic_text'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xCDFFFFFF),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _aspectLabel(String mode, AppLocalizations l10n) => switch (mode) {
        '16:9' => '16:9',
        '4:3' => '4:3',
        'fill' => l10n.vpAspectFill,
        'stretch' => l10n.vpAspectStretch,
        _ => l10n.vpAspectAuto,
      };

  Widget _buildMiniTopBar(String titleText) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xE007090D),
            Color(0x6607090D),
            Color(0x0007090D),
          ],
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Icon(
            AppIcons.pinFilled,
            size: 13,
            color: context.palette.accentOnDark,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: DragToMoveArea(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _CinemaIconBtn(
            key: const Key('video_player_pip_restore_btn'),
            icon: AppIcons.fullScreen,
            tooltip: l10n.vpPipExitBtn,
            size: 28,
            iconSize: 15,
            onPressed: () => unawaited(_exitMiniWindow(showOsd: true)),
          ),
          const SizedBox(width: 2),
          _CinemaIconBtn(
            icon: AppIcons.close,
            tooltip: l10n.close,
            size: 28,
            iconSize: 15,
            onPressed: _closePlayer,
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBottomControls() {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Color(0xE607090D),
            Color(0x8807090D),
            Color(0x0007090D),
          ],
        ),
      ),
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _positionNotifier,
          _durationNotifier,
          _bufferNotifier,
        ]),
        builder: (context, _) {
          final pos = _positionNotifier.value;
          final dur = _durationNotifier.value;
          final buf = _bufferNotifier.value;
          final durMs = math.max(1, dur.inMilliseconds);
          final ratio = _isScrubbing
              ? _scrubRatio
              : (pos.inMilliseconds / durMs).clamp(0.0, 1.0);
          final bufRatio = (buf.inMilliseconds / durMs).clamp(0.0, 1.0);
          final displayPos = _isScrubbing
              ? Duration(milliseconds: (durMs * _scrubRatio).round())
              : pos;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTimeline(ratio, bufRatio, dur),
              const SizedBox(height: 4),
              Row(
                children: [
                  _CinemaIconBtn(
                    icon: _isPlaying ? AppIcons.pause : AppIcons.play,
                    tooltip:
                        _isPlaying ? l10n.vpPauseTooltip : l10n.vpPlayTooltip,
                    size: 30,
                    iconSize: 17,
                    onPressed: _togglePlayPause,
                  ),
                  const SizedBox(width: 4),
                  _CinemaIconBtn(
                    icon: _isMuted || _volume <= 0.01
                        ? AppIcons.volumeMute
                        : AppIcons.volume,
                    tooltip: l10n.vpMuteTooltip,
                    size: 28,
                    iconSize: 15,
                    onPressed: _toggleMute,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_formatDuration(displayPos)} / ${_formatDuration(dur)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xE6FFFFFF),
                        fontSize: 11.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.fullScreen,
                    label: l10n.vpPipExitBtn,
                    onPressed: () => unawaited(_exitMiniWindow(showOsd: true)),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildQuickActions(VideoPlayerSettings settings) {
    final l = AppLocalizations.of(context);
    final muted = _isMuted || _volume <= 0.01;
    final settingsOpen = _drawerTab != _PlayerDrawerTab.none &&
        _drawerTab != _PlayerDrawerTab.episodes &&
        _drawerTab != _PlayerDrawerTab.sources;
    return Align(
      alignment: Alignment.centerRight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isOnlineVideo && _currentEpisode.offlineTotalChapters == null)
              _PlayerAction(
                key: const Key('video_player_switch_source_btn'),
                icon: AppIcons.swap,
                label: _onlineSources.length > 1
                    ? l.vpSwitchSourceCountBtn(_onlineSources.length)
                    : l.vpSwitchSourceBtn,
                active: _drawerTab == _PlayerDrawerTab.sources,
                onPressed: () => _toggleDrawer(_PlayerDrawerTab.sources),
              ),
            _PlayerAction(
              key: const Key('vp_quick_speed'),
              icon: AppIcons.speed,
              label: l.vpSpeedBtnLabel(_formatSpeed(_playbackRate)),
              active: _quick == _QuickPanel.speed || _playbackRate != 1,
              showTip: _quick != _QuickPanel.speed,
              onPressed: () => _setQuick(
                _quick == _QuickPanel.speed ? null : _QuickPanel.speed,
              ),
            ),
            _PlayerAction(
              key: const Key('vp_quick_danmaku'),
              icon: settings.danmakuEnabled ? AppIcons.danmaku : AppIcons.danmakuOff,
              label: settings.danmakuEnabled ? l.vpHideComments : l.vpShowComments,
              active: settings.danmakuEnabled,
              onPressed: _toggleDanmaku,
            ),
            if (_playlist.length > 1)
              _PlayerAction(
                key: const Key('vp_quick_episodes'),
                icon: AppIcons.queue,
                label: l.vpEpisodesLabelCount(_currentIndex + 1, _playlist.length),
                active: _drawerTab == _PlayerDrawerTab.episodes,
                onPressed: () => _toggleDrawer(_PlayerDrawerTab.episodes),
              ),
            _PlayerAction(
              key: const Key('video_player_settings_btn'),
              icon: AppIcons.settings,
              label: l.vpSettingsLabel,
              active: settingsOpen,
              onPressed: () => _toggleDrawer(
                settingsOpen ? _drawerTab : _PlayerDrawerTab.settings,
              ),
            ),
            MouseRegion(
              onEnter: (_) => _hoverVolume(true),
              onExit: (_) => _hoverVolume(false),
              child: _PlayerAction(
                key: const Key('vp_quick_volume'),
                icon: muted ? AppIcons.volumeMute : AppIcons.volume,
                label: muted ? l.vpUnmute : l.vpMuteTooltip,
                active: _quick == _QuickPanel.volume,
                showTip: _quick != _QuickPanel.volume,
                onPressed: () {
                  if (_quick == _QuickPanel.speed) _setQuick(null);
                  unawaited(_toggleMute());
                },
              ),
            ),
            _PlayerAction(
              key: const Key('vp_quick_fullscreen'),
              icon: _isFullscreen ? AppIcons.fullScreenExit : AppIcons.fullScreen,
              label: _isFullscreen ? l.vpExitFullscreenTooltip : l.vpFullscreenTooltip,
              onPressed: _toggleFullscreen,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickPanel(VideoPlayerSettings settings) {
    final size = MediaQuery.sizeOf(context);
    const bottom = _actionBottom + _actionSize;
    final available = math.max(100.0, size.height - bottom - 20);
    if (_quick == _QuickPanel.speed) {
      const width = 164.0;
      final center = _actionInset + _actionSize * (_playlist.length > 1 ? 5.5 : 4.5);
      final values = <double>{1, _playbackRate, ...settings.customSpeedPresets}
          .where((rate) => rate >= .25 && rate <= 4)
          .toList()..sort();
      return Positioned(
        right: (center - width / 2).clamp(8.0, math.max(8.0, size.width - width - 8)),
        bottom: bottom + 6,
        width: width,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: available),
          child: _SpeedMenu(
            key: _speedMenuKey,
            values: values,
            rate: _playbackRate,
            choose: (rate) {
              _setQuick(null);
              unawaited(_setSpeed(rate));
            },
            configure: () => _toggleDrawer(_PlayerDrawerTab.speed),
          ),
        ),
      );
    }
    final volume = _isMuted ? 0.0 : _volume;
    return Positioned(
      right: _actionInset + 1.5 * _actionSize - 32,
      bottom: bottom,
      width: 64,
      height: math.min(194, available),
      child: MouseRegion(
        onEnter: (_) => _hoverVolume(true),
        onExit: (_) => _hoverVolume(false),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _FloatingSurface(
            child: Column(
              children: [
                const SizedBox(height: 9),
                Text(
                  AppLocalizations.of(context).vpShortcutVolume,
                  style: const TextStyle(color: Color(0xBBFFFFFF), fontSize: 11),
                ),
                Text(
                  '${volume.round()}%',
                  style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Expanded(
                  child: FluentTheme(
                    data: _cinemaDarkTheme(context),
                    child: Slider(
                      key: const Key('vp_volume_slider'),
                      vertical: true,
                      value: volume,
                      min: 0,
                      max: 100,
                      onChangeStart: (_) {
                        _volumeLeave?.cancel();
                        _draggingVolume = true;
                      },
                      onChangeEnd: (_) {
                        _draggingVolume = false;
                        if (!_overVolume) _hoverVolume(false);
                      },
                      onChanged: (v) => unawaited(_setVolume(v)),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final hasPrev = _currentIndex > 0;
    final hasNext = _currentIndex + 1 < _playlist.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(_actionInset, 22, _actionInset, _actionBottom),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Color(0xE607090D),
            Color(0x9907090D),
            Color(0x0007090D),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Progress Scrubber + Danmaku Density Heatmap
          AnimatedBuilder(
            animation: Listenable.merge([
              _positionNotifier,
              _durationNotifier,
              _bufferNotifier,
            ]),
            builder: (context, _) {
              final pos = _positionNotifier.value;
              final dur = _durationNotifier.value;
              final buf = _bufferNotifier.value;
              final durMs = math.max(1, dur.inMilliseconds);
              final ratio = _isScrubbing
                  ? _scrubRatio
                  : (pos.inMilliseconds / durMs).clamp(0.0, 1.0);
              final bufRatio = (buf.inMilliseconds / durMs).clamp(0.0, 1.0);
              final displayPos = _isScrubbing
                  ? Duration(milliseconds: (durMs * _scrubRatio).round())
                  : pos;
              final showHeatmap = settings.danmakuEnabled &&
                  settings.danmakuHeatmapEnabled &&
                  _danmakuComments.isNotEmpty &&
                  dur > Duration.zero;
              final heatmapData = showHeatmap ? _heatmapFor(dur) : null;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_positionBeforeUnexpectedReset != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
                          decoration: BoxDecoration(
                            color: const Color(0xCC0D1117),
                            borderRadius: AppRadii.fullAll,
                            border: Border.all(
                              color: context.palette.accentOnDark
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                key: const Key('vp_restore_jump_position_btn'),
                                onTap: () async {
                                  final target = _positionBeforeUnexpectedReset;
                                  if (target == null) return;
                                  await _seekTo(target);
                                },
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        AppIcons.history,
                                        size: 14,
                                        color: context.palette.accentOnDark,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        l10n.vpRestoreJumpPositionBtn(
                                          _formatDuration(
                                            _positionBeforeUnexpectedReset!,
                                          ),
                                        ),
                                        style: const TextStyle(
                                          color: Color(0xFFFFFFFF),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => setState(
                                  () => _positionBeforeUnexpectedReset = null,
                                ),
                                child: const MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Padding(
                                    padding: EdgeInsets.all(2),
                                    child: Icon(
                                      AppIcons.close,
                                      size: 12,
                                      color: Color(0xB3FFFFFF),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (heatmapData != null && !heatmapData.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: DanmakuHeatmapBar(
                        key: const Key('video_player_danmaku_heatmap'),
                        data: heatmapData,
                        progress: ratio,
                        duration: dur,
                        accentColor: context.palette.accentOnDark,
                        tooltipBuilder: (time, count) =>
                            l10n.vpDanmakuHeatmapTooltip(
                          _formatDuration(time),
                          count,
                        ),
                        onSeekRatio: (v) async {
                          final target = Duration(
                            milliseconds: (durMs * v).round(),
                          );
                          await _seekTo(target);
                        },
                      ),
                    ),
                  _buildTimeline(ratio, bufRatio, dur),
                  const SizedBox(height: 6),
                  _TransportControls(
                    primary: [
                      // Play / Pause + Episode Nav + Seek +/-10s
                      _CinemaIconBtn(
                        icon: _isPlaying ? AppIcons.pause : AppIcons.play,
                        tooltip: _isPlaying
                            ? l10n.vpPauseTooltip
                            : l10n.vpPlayTooltip,
                        size: 36,
                        iconSize: 20,
                        onPressed: _togglePlayPause,
                      ),
                      if (_playlist.length > 1) ...[
                        const SizedBox(width: 4),
                        _CinemaIconBtn(
                          icon: AppIcons.skipPrev,
                          tooltip: l10n.vpPrevEpisode,
                          onPressed:
                              hasPrev ? () => _openEpisode(_currentIndex - 1) : null,
                        ),
                        _CinemaIconBtn(
                          icon: AppIcons.skipNext,
                          tooltip: l10n.vpNextEpisode,
                          onPressed:
                              hasNext ? () => _openEpisode(_currentIndex + 1) : null,
                        ),
                      ],
                      const SizedBox(width: 4),
                      _CinemaIconBtn(
                        icon: AppIcons.rewind,
                        tooltip: l10n.vpSeekBack10,
                        onPressed: () => _seekBy(const Duration(seconds: -10)),
                      ),
                      _CinemaIconBtn(
                        icon: AppIcons.fastForward,
                        tooltip: l10n.vpSeekForward10,
                        onPressed: () => _seekBy(const Duration(seconds: 10)),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_formatDuration(displayPos)} / ${_formatDuration(dur)}',
                        style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 12.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    secondary: _buildQuickActions(settings),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  FluentThemeData _cinemaDarkTheme(BuildContext context) {
    final base = FluentTheme.of(context);
    return FluentThemeData(
      brightness: Brightness.dark,
      accentColor: base.accentColor,
      fontFamily: base.typography.body?.fontFamily,
    );
  }

  WidgetStateProperty<BoxDecoration> _cinemaInputDecoration() {
    final accentBorder = context.palette.accentOnDark.withValues(alpha: 0.67);
    return WidgetStateProperty.resolveWith((states) {
      final focused = states.isFocused;
      return BoxDecoration(
        color: focused ? const Color(0x28FFFFFF) : const Color(0x18FFFFFF),
        borderRadius: AppRadii.smAll,
        border: Border.all(
          color: focused ? accentBorder : const Color(0x2EFFFFFF),
          width: 1,
        ),
      );
    });
  }

  Widget _buildRightDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final (IconData headerIcon, String title, String subtitle) =
        switch (_drawerTab) {
      _PlayerDrawerTab.settings => (
          AppIcons.settings,
          l10n.vpDrawerSettingsTitle,
          l10n.vpDrawerSettingsSubtitle,
        ),
      _PlayerDrawerTab.sources => (
          AppIcons.swap,
          l10n.vpDrawerSourcesTitle,
          l10n.vpDrawerSourcesSubtitle(_onlineSources.length),
        ),
      _PlayerDrawerTab.danmaku => (
          AppIcons.danmaku,
          l10n.vpDrawerDanmakuTitle,
          _danmakuComments.isEmpty
              ? l10n.vpDrawerDanmakuOnlineCount(
                  settings.enabledDanmakuSources.length,
                )
              : l10n.vpDrawerDanmakuLoadedCount(_danmakuComments.length),
        ),
      _PlayerDrawerTab.subtitles => (
          AppIcons.subtitles,
          l10n.vpDrawerSubtitlesTitle,
          _activeExternalSubLabel ??
              (_embeddedSubtitles.isEmpty
                  ? l10n.vpDrawerSubtitlesSubtitleDefault
                  : l10n.vpDrawerSubtitlesTracksSummary(
                      _embeddedSubtitles.length,
                      _localSubtitles.length,
                    )),
        ),
      _PlayerDrawerTab.speed => (
          AppIcons.speed,
          l10n.vpDrawerSpeedTitle,
          l10n.vpDrawerSpeedSubtitle(_formatSpeed(_playbackRate)),
        ),
      _PlayerDrawerTab.episodes || _PlayerDrawerTab.none => (AppIcons.settings, '', ''),
    };

    final tabEntries = <(_PlayerDrawerTab tab, IconData icon, String tip)>[
      (
        _PlayerDrawerTab.settings,
        AppIcons.settings,
        l10n.vpDrawerSettingsTitle,
      ),
      if (_isOnlineVideo && _currentEpisode.offlineTotalChapters == null)
        (_PlayerDrawerTab.sources, AppIcons.swap, l10n.vpDrawerSourcesTitle),
      (_PlayerDrawerTab.speed, AppIcons.speed, l10n.vpDrawerSpeedTitle),
      (_PlayerDrawerTab.danmaku, AppIcons.danmaku, l10n.vpDrawerDanmakuTabTip),
      (
        _PlayerDrawerTab.subtitles,
        AppIcons.subtitles,
        l10n.vpDrawerSubtitlesTitle,
      ),
    ];

    const panelRadius = BorderRadius.all(Radius.circular(18));

    return FluentTheme(
      data: _cinemaDarkTheme(context),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: panelRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.52),
              blurRadius: 34,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: panelRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Container(
              key: const Key('video_player_settings_drawer'),
              decoration: BoxDecoration(
                color: const Color(0xE80D121D),
                borderRadius: panelRadius,
                border: Border.all(color: const Color(0x2BFFFFFF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: context.palette.accent.withValues(
                              alpha: 0.18,
                            ),
                            borderRadius: AppRadii.smAll,
                            border: Border.all(
                              color: context.palette.accentOnDark.withValues(
                                alpha: 0.34,
                              ),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            headerIcon,
                            size: 16,
                            color: context.palette.accentOnDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              if (subtitle.isNotEmpty) ...[
                                const SizedBox(height: 1),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0x99FFFFFF),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _CinemaIconBtn(
                          icon: AppIcons.close,
                          tooltip: l10n.close,
                          onPressed: () {
                            setState(() => _drawerTab = _PlayerDrawerTab.none);
                            _scheduleHudAutoHide();
                          },
                        ),
                      ],
                    ),
                  ),

                  // Quick Icon Tab Rail
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: AppRadii.mdAll,
                        border: Border.all(color: const Color(0x1AFFFFFF)),
                      ),
                      child: Row(
                        children: [
                          for (final item in tabEntries)
                            Expanded(
                              child: _CinemaDrawerTabPill(
                                key: ValueKey('vp_settings_${item.$1.name}'),
                                icon: item.$2,
                                tooltip: item.$3,
                                active: _drawerTab == item.$1,
                                onTap: () => setState(() {
                                  _drawerTab = item.$1;
                                  _hudVisible = true;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  Container(height: 1, color: const Color(0x1AFFFFFF)),

                  // Scrollable Panel Body
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey(_drawerTab),
                      padding: const EdgeInsets.all(14),
                      child: switch (_drawerTab) {
                        _PlayerDrawerTab.settings =>
                          _buildSettingsDrawer(settings),
                        _PlayerDrawerTab.sources =>
                          _buildSourcesDrawer(settings),
                        _PlayerDrawerTab.danmaku =>
                          _buildDanmakuDrawer(settings),
                        _PlayerDrawerTab.subtitles =>
                          _buildSubtitlesDrawer(settings),
                        _PlayerDrawerTab.speed => _buildSpeedDrawer(settings),
                        _PlayerDrawerTab.episodes || _PlayerDrawerTab.none => const SizedBox.shrink(),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(appSettingsProvider.notifier);
    final aspectOptions = <(String mode, String label)>[
      ('auto', l10n.vpAspectAuto),
      ('16:9', '16:9'),
      ('4:3', '4:3'),
      ('fill', l10n.vpAspectFill),
      ('stretch', l10n.vpAspectStretch),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Playback Behavior
        _CinemaSectionCard(
          title: l10n.vpSecBehavior,
          icon: AppIcons.play,
          child: Column(
            children: [
              _CinemaToggleRow(
                toggleKey: const Key('video_player_auto_play_next_toggle'),
                icon: AppIcons.skipNext,
                title: l10n.vpAutoNextTitle,
                subtitle: l10n.vpAutoNextSubtitle,
                checked: settings.autoPlayNextEpisode,
                onChanged: _setAutoplay,
              ),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 10),
                color: const Color(0x16FFFFFF),
              ),
              _CinemaToggleRow(
                toggleKey: const Key('video_player_remember_progress_toggle'),
                icon: AppIcons.history,
                title: l10n.vpRememberProgressTitle,
                subtitle: l10n.vpRememberProgressSubtitle,
                checked: settings.rememberPlaybackProgress,
                onChanged: (v) {
                  unawaited(
                    notifier.updateVideoPlayerSettings(
                      settings.copyWith(rememberPlaybackProgress: v),
                    ),
                  );
                  _showOsd(v ? l10n.vpOsdRememberOn : l10n.vpOsdRememberOff);
                },
              ),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 10),
                color: const Color(0x16FFFFFF),
              ),
              _CinemaToggleRow(
                toggleKey: const Key('video_player_filter_ads_toggle'),
                icon: AppIcons.shield,
                title: l10n.vpFilterAdsTitle,
                subtitle: l10n.vpFilterAdsSubtitle,
                checked: settings.filterHlsAds,
                onChanged: (v) {
                  unawaited(
                    notifier.updateVideoPlayerSettings(
                      settings.copyWith(filterHlsAds: v),
                    ),
                  );
                  _showOsd(v ? l10n.vpOsdFilterAdsOn : l10n.vpOsdFilterAdsOff);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Skip Intro / Outro (Per Title)
        Builder(
          builder: (context) {
            final skipCfg = settings.skipConfigForWork(_skipWorkKey);
            final introText = skipCfg.hasIntro
                ? _formatDuration(Duration(seconds: skipCfg.introSeconds))
                : l10n.vpSkipOff;
            final outroText = skipCfg.hasOutro
                ? _formatDuration(Duration(seconds: skipCfg.outroSeconds))
                : l10n.vpSkipOff;
            return _CinemaSectionCard(
              key: const Key('video_player_skip_section'),
              title: l10n.vpSecSkipIntroOutro,
              icon: AppIcons.fastForward,
              trailing: !skipCfg.isEmpty
                  ? _SpeedChip(
                      label: l10n.vpSkipClear,
                      active: false,
                      onTap: () => unawaited(
                        _updateSkipConfig(const VideoSkipConfig()),
                      ),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SkipOffsetControlRow(
                    rowKey: const Key('video_player_skip_intro_row'),
                    label: l10n.vpSkipIntroLabel,
                    valueText: introText,
                    active: skipCfg.hasIntro,
                    setHereLabel: l10n.vpSkipSetHere,
                    onStep: (delta) => unawaited(
                      _updateSkipConfig(
                        skipCfg.copyWith(
                          introSeconds: skipCfg.introSeconds + delta,
                        ),
                      ),
                    ),
                    onSetHere: () {
                      final curSec = _positionNotifier.value.inSeconds;
                      if (curSec > 0) {
                        unawaited(
                          _updateSkipConfig(
                            skipCfg.copyWith(introSeconds: curSec),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _SkipOffsetControlRow(
                    rowKey: const Key('video_player_skip_outro_row'),
                    label: l10n.vpSkipOutroLabel,
                    valueText: outroText,
                    active: skipCfg.hasOutro,
                    setHereLabel: l10n.vpSkipSetHere,
                    onStep: (delta) => unawaited(
                      _updateSkipConfig(
                        skipCfg.copyWith(
                          outroSeconds: skipCfg.outroSeconds + delta,
                        ),
                      ),
                    ),
                    onSetHere: () {
                      final durSec = _durationNotifier.value.inSeconds;
                      final curSec = _positionNotifier.value.inSeconds;
                      final remaining = durSec - curSec;
                      if (durSec > 0 && remaining > 0) {
                        unawaited(
                          _updateSkipConfig(
                            skipCfg.copyWith(outroSeconds: remaining),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),

        // 3. Hardware / Software Decode
        _CinemaSectionCard(
          key: const Key('video_player_hwdec_section'),
          title: l10n.vpSecDecode,
          icon: AppIcons.desktop,
          trailing: Text(
            _hwdecLabel(settings.hwdecMode, l10n),
            style: TextStyle(
              color: context.palette.accentOnDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final opt in <(String, String)>[
                    ('auto', l10n.vpDecodeAuto),
                    ('auto-safe', l10n.vpDecodeAutoSafe),
                    ('no', l10n.vpDecodeSoftware),
                  ])
                    _SpeedChip(
                      key: Key('video_player_hwdec_${opt.$1}'),
                      label: opt.$2,
                      active: settings.hwdecMode == opt.$1,
                      onTap: () => unawaited(_setHwdecMode(opt.$1)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l10n.vpDecodeHint,
                style: const TextStyle(
                  color: Color(0x88FFFFFF),
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Aspect Ratio
        _CinemaSectionCard(
          title: l10n.vpSecAspect,
          icon: AppIcons.scaleFit,
          trailing: Text(
            _aspectLabel(settings.aspectRatioMode, l10n),
            style: TextStyle(
              color: context.palette.accentOnDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final opt in aspectOptions)
                _SpeedChip(
                  label: opt.$2,
                  active: settings.aspectRatioMode == opt.$1,
                  onTap: () {
                    unawaited(
                      notifier.updateVideoPlayerSettings(
                        settings.copyWith(aspectRatioMode: opt.$1),
                      ),
                    );
                    _showOsd(l10n.vpOsdAspectChanged(opt.$2));
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Audio Track Selection
        _CinemaSectionCard(
          title: l10n.vpSecAudioTracks,
          icon: AppIcons.volume,
          child: _audioTracks.isEmpty
              ? Text(
                  l10n.vpAudioDefaultTrack,
                  style: const TextStyle(color: Color(0x88FFFFFF), fontSize: 12),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final au in _audioTracks)
                      _DrawerSelectTile(
                        label:
                            '${au.title?.trim().isNotEmpty == true ? au.title : l10n.vpAudioTrackNumber(au.id)}'
                            '${au.language?.trim().isNotEmpty == true ? ' (${au.language})' : ''}',
                        selected: _activeAudio.id == au.id,
                        onTap: () {
                          unawaited(_player?.setAudioTrack(au));
                          _showOsd(
                            l10n.vpOsdAudioSwitched(
                              au.title?.trim().isNotEmpty == true
                                  ? au.title!
                                  : '#${au.id}',
                            ),
                          );
                        },
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),

        // 4. Quick Tools & Shortcuts
        _CinemaSectionCard(
          title: l10n.vpSecQuickTools,
          icon: AppIcons.keyboard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CinemaHudButton(
                    icon: AppIcons.speed,
                    label: l10n.vpSpeedBtnLabel(_formatSpeed(_playbackRate)),
                    onPressed: () =>
                        setState(() => _drawerTab = _PlayerDrawerTab.speed),
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.pin,
                    label: l10n.vpPipBtn,
                    onPressed: () => unawaited(_toggleMiniWindow()),
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.camera,
                    label: l10n.vpScreenshotBtn,
                    onPressed: () => unawaited(_captureScreenshot()),
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.folderOpen,
                    label: l10n.vpOpenScreenshotFolderBtn,
                    onPressed: () => unawaited(_openScreenshotFolder()),
                  ),
                  if (!_currentEpisode.isOnline)
                    _CinemaHudButton(
                      icon: AppIcons.openExternal,
                      label: l10n.vpOpenExternalBtn,
                      onPressed: _openInExternalPlayer,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _CinemaShortcutChip(
                    keys: 'Space',
                    desc: l10n.vpShortcutPlayPause,
                  ),
                  _CinemaShortcutChip(
                    keys: '← / →',
                    desc: l10n.vpStepKeys,
                  ),
                  _CinemaShortcutChip(
                    keys: 'Shift + ← / →',
                    desc: l10n.vpFastStep,
                  ),
                  _CinemaShortcutChip(
                    keys: '3×',
                    desc: l10n.vpHoldBoost,
                  ),
                  _CinemaShortcutChip(
                    keys: '↑ / ↓',
                    desc: l10n.vpShortcutVolume,
                  ),
                  _CinemaShortcutChip(
                    keys: 'D',
                    desc: l10n.vpShortcutDanmaku,
                  ),
                  _CinemaShortcutChip(
                    keys: 'F',
                    desc: l10n.vpShortcutFullscreen,
                  ),
                  _CinemaShortcutChip(
                    keys: 'Z / X / C',
                    desc: l10n.vpShortcutSpeed,
                  ),
                  _CinemaShortcutChip(
                    keys: 'S',
                    desc: l10n.vpShortcutScreenshot,
                  ),
                  _CinemaShortcutChip(
                    keys: 'P',
                    desc: l10n.vpShortcutPip,
                  ),
                  _CinemaShortcutChip(
                    keys: 'G / H',
                    desc: l10n.vpShortcutSubDelay,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpeedDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CinemaSectionCard(
          title: l10n.vpSecCurrentSpeed,
          icon: AppIcons.speed,
          trailing: Text(
            _formatSpeed(_playbackRate),
            style: TextStyle(
              color: context.palette.accentOnDark,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Slider(
                value: _playbackRate.clamp(0.25, 4.0),
                min: 0.25,
                max: 4.0,
                divisions: 75,
                onChanged: (v) => _setSpeed(v),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.vpSpeedPresetsHint,
                style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in settings.customSpeedPresets)
                    _SpeedChip(
                      label: _formatSpeed(preset),
                      active: (_playbackRate - preset).abs() < 0.01,
                      removable: !VideoPlayerSettings.defaultSpeedPresets
                          .contains(preset),
                      onTap: () => _setSpeed(preset),
                      onRemove: () async {
                        final next = settings.customSpeedPresets
                            .where((p) => (p - preset).abs() > 0.005)
                            .toList();
                        await ref
                            .read(appSettingsProvider.notifier)
                            .updateVideoPlayerSettings(
                              settings.copyWith(customSpeedPresets: next),
                            );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CinemaSectionCard(
          title: l10n.vpSecCustomSpeed,
          icon: AppIcons.edit,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: TextBox(
                        controller: _customSpeedCtrl,
                        maxLines: 1,
                        unfocusedColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                        decoration: _cinemaInputDecoration(),
                        placeholder: l10n.vpCustomSpeedPlaceholder,
                        placeholderStyle: const TextStyle(
                          color: Color(0x73FFFFFF),
                          fontSize: 12.5,
                        ),
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 13,
                        ),
                        onSubmitted: (raw) {
                          final v = double.tryParse(raw.trim());
                          if (v != null && v >= 0.25 && v <= 4.0) {
                            _setSpeed(v);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _CinemaHudButton(
                    label: l10n.vpApply,
                    active: true,
                    onPressed: () {
                      final v = double.tryParse(_customSpeedCtrl.text.trim());
                      if (v != null && v >= 0.25 && v <= 4.0) {
                        _setSpeed(v);
                      } else {
                        _showOsd(l10n.vpInvalidSpeedRange);
                      }
                    },
                  ),
                  const SizedBox(width: 4),
                  _CinemaHudButton(
                    label: l10n.vpSavePresetBtn,
                    onPressed: () {
                      final v = double.tryParse(_customSpeedCtrl.text.trim());
                      if (v != null && v >= 0.25 && v <= 4.0) {
                        _addCustomSpeedPreset(v);
                        _customSpeedCtrl.clear();
                      } else {
                        _showOsd(l10n.vpInvalidSpeedRange);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: _CinemaHudButton(
                  icon: AppIcons.check,
                  label: l10n.vpSetDefaultSpeedBtn(_formatSpeed(_playbackRate)),
                  onPressed: () =>
                      _setSpeed(_playbackRate, persistDefault: true),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDanmakuDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(appSettingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CinemaSectionCard(
          title: l10n.vpSecDanmakuToggle,
          icon: AppIcons.danmaku,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CinemaToggleRow(
                icon: AppIcons.eye,
                title: l10n.vpEnableDanmakuTitle,
                subtitle: _danmakuComments.isEmpty
                    ? l10n.vpDanmakuEmptyStatus(
                        settings.enabledDanmakuSources.length,
                      )
                    : l10n.vpDanmakuLoadedStatus(
                        _danmakuComments.length,
                        _danmakuSourceLabel ?? l10n.vpUnknownSource,
                      ),
                checked: settings.danmakuEnabled,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuEnabled: v),
                ),
              ),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 10),
                color: const Color(0x16FFFFFF),
              ),
              _CinemaToggleRow(
                toggleKey: const Key('video_player_danmaku_heatmap_toggle'),
                icon: AppIcons.sparkles,
                title: l10n.vpDanmakuHeatmapToggleTitle,
                subtitle: l10n.vpDanmakuHeatmapToggleSubtitle,
                checked: settings.danmakuHeatmapEnabled,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuHeatmapEnabled: v),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CinemaHudButton(
                    icon: AppIcons.search,
                    label: l10n.vpMatchLoadDanmakuBtn,
                    active: true,
                    onPressed: _openDanmakuLoader,
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.settings,
                    label: l10n.stDanmakuManageBtn,
                    onPressed: () =>
                        showDanmakuSourcesManagerDialog(context, ref),
                  ),
                  if (_danmakuComments.isNotEmpty)
                    _CinemaHudButton(
                      icon: AppIcons.delete,
                      label: l10n.clear,
                      onPressed: () {
                        _danmakuLoadGen++;
                        setState(() {
                          _danmakuComments = const [];
                          _danmakuSourceLabel = null;
                        });
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CinemaSectionCard(
          title: l10n.vpSecAppearance,
          icon: AppIcons.palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DrawerSliderRow(
                label: l10n.vpDanmakuOffset,
                valueText:
                    '${_danmakuOffsetSec >= 0 ? '+' : ''}${_danmakuOffsetSec.toStringAsFixed(1)}s',
                value: _danmakuOffsetSec.clamp(-10.0, 10.0),
                min: -10.0,
                max: 10.0,
                divisions: 40,
                onChanged: (v) => setState(() => _danmakuOffsetSec = v),
              ),
              _DrawerSliderRow(
                label: l10n.vpDanmakuOpacity,
                valueText: '${(settings.danmakuOpacity * 100).round()}%',
                value: settings.danmakuOpacity,
                min: 0.2,
                max: 1.0,
                divisions: 16,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuOpacity: v),
                ),
              ),
              _DrawerSliderRow(
                label: l10n.vpDanmakuFontSize,
                valueText: '${settings.danmakuFontSize.round()} px',
                value: settings.danmakuFontSize,
                min: 14,
                max: 38,
                divisions: 24,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuFontSize: v),
                ),
              ),
              _DrawerSliderRow(
                label: l10n.vpDanmakuArea,
                valueText: '${(settings.danmakuAreaFraction * 100).round()}%',
                value: settings.danmakuAreaFraction,
                min: 0.25,
                max: 1.0,
                divisions: 3,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuAreaFraction: v),
                ),
              ),
              _DrawerSliderRow(
                label: l10n.vpDanmakuScrollSpeed,
                valueText: '${settings.danmakuSpeedSeconds.toStringAsFixed(1)}s',
                value: settings.danmakuSpeedSeconds,
                min: 4.0,
                max: 16.0,
                divisions: 24,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  settings.copyWith(danmakuSpeedSeconds: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CinemaSectionCard(
          title: l10n.vpSecFilters,
          icon: AppIcons.prohibited,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Checkbox(
                    checked: settings.danmakuHideTop,
                    content: Text(
                      l10n.vpBlockTop,
                      style: const TextStyle(
                        color: Color(0xDDFFFFFF),
                        fontSize: 12,
                      ),
                    ),
                    onChanged: (v) => notifier.updateVideoPlayerSettings(
                      settings.copyWith(danmakuHideTop: v ?? false),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Checkbox(
                    checked: settings.danmakuHideBottom,
                    content: Text(
                      l10n.vpBlockBottom,
                      style: const TextStyle(
                        color: Color(0xDDFFFFFF),
                        fontSize: 12,
                      ),
                    ),
                    onChanged: (v) => notifier.updateVideoPlayerSettings(
                      settings.copyWith(danmakuHideBottom: v ?? false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 32,
                      child: TextBox(
                        controller: _blockKeywordCtrl,
                        maxLines: 1,
                        unfocusedColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                        decoration: _cinemaInputDecoration(),
                        placeholder: l10n.vpBlockKeywordPlaceholder,
                        placeholderStyle: const TextStyle(
                          color: Color(0x73FFFFFF),
                          fontSize: 12,
                        ),
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 12.5,
                        ),
                        onSubmitted: (_) => _addBlockKeyword(settings),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _CinemaHudButton(
                    label: l10n.add,
                    onPressed: () => _addBlockKeyword(settings),
                  ),
                ],
              ),
              if (settings.danmakuBlockKeywords.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final kw in settings.danmakuBlockKeywords)
                      _SpeedChip(
                        label: kw,
                        active: false,
                        removable: true,
                        onTap: () {},
                        onRemove: () async {
                          final next = settings.danmakuBlockKeywords
                              .where((k) => k != kw)
                              .toList();
                          await notifier.updateVideoPlayerSettings(
                            settings.copyWith(danmakuBlockKeywords: next),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addBlockKeyword(VideoPlayerSettings settings) async {
    final kw = _blockKeywordCtrl.text.trim();
    if (kw.isEmpty) return;
    _blockKeywordCtrl.clear();
    if (settings.danmakuBlockKeywords
        .any((k) => k.toLowerCase() == kw.toLowerCase())) {
      return;
    }
    await ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings(
          settings.copyWith(
            danmakuBlockKeywords: [...settings.danmakuBlockKeywords, kw],
          ),
        );
  }

  Widget _buildSubtitleStyle(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final save = ref.read(appSettingsProvider.notifier).updateVideoPlayerSettings;
    final mode = settings.subtitleStyleMode;
    const label = TextStyle(color: Color(0xB3FFFFFF), fontSize: 12);
    final fonts = {
      'Microsoft YaHei UI': l10n.vpSubFontYaHei,
      'SimSun': l10n.vpSubFontSong,
      'SimHei': l10n.vpSubFontHei,
      'KaiTi': l10n.vpSubFontKai,
      'Arial': 'Arial',
    };
    final colors = {
      0xFFFFFF: l10n.vpSubWhite,
      0xFFDD60: l10n.vpSubGold,
      0x89F5C2: l10n.vpSubMint,
      0x8CDBFF: l10n.vpSubSky,
      0xFFAEC9: l10n.vpSubRose,
    };
    return _CinemaSectionCard(
      title: l10n.vpSecSubStyle,
      icon: AppIcons.lineSpacing,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in SubtitleStyleMode.values)
                _SpeedChip(
                  key: Key('vp_sub_style_${option.name}'),
                  label: switch (option) {
                    SubtitleStyleMode.original => l10n.vpSubOriginal,
                    SubtitleStyleMode.scaled => l10n.vpSubScaled,
                    SubtitleStyleMode.custom => l10n.vpSubCustom,
                  },
                  active: mode == option,
                  onTap: () => save(settings.copyWith(subtitleStyleMode: option)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            switch (mode) {
              SubtitleStyleMode.original => l10n.vpSubOriginalHint,
              SubtitleStyleMode.scaled => l10n.vpSubScaledHint,
              SubtitleStyleMode.custom => l10n.vpSubCustomHint,
            },
            style: label,
          ),
          if (mode == SubtitleStyleMode.scaled) ...[
            const SizedBox(height: 12),
            _DrawerSliderRow(
              label: l10n.vpSubScale,
              valueText: '${(settings.subtitleScale * 100).round()}%',
              value: settings.subtitleScale,
              min: 0.5,
              max: 2,
              divisions: 30,
              onChanged: (v) => save(settings.copyWith(subtitleScale: v)),
            ),
          ],
          if (mode == SubtitleStyleMode.custom) ...[
            const SizedBox(height: 12),
            Text(l10n.fontFamily, style: label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final font in fonts.entries)
                  _SpeedChip(
                    label: font.value,
                    active: settings.subtitleFont == font.key,
                    onTap: () => save(settings.copyWith(subtitleFont: font.key)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(l10n.vpSubColor, style: label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final color in colors.entries)
                  Tooltip(
                    message: color.value,
                    child: Semantics(
                      button: true,
                      selected: settings.subtitleColor == color.key,
                      child: GestureDetector(
                        onTap: () => save(settings.copyWith(subtitleColor: color.key)),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF000000 | color.key),
                            ),
                            child: settings.subtitleColor == color.key
                                ? const Icon(AppIcons.check, size: 18, color: Color(0xFF152030))
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _DrawerSliderRow(
              label: l10n.vpSubFontSize,
              valueText: settings.subtitleFontSize.round().toString(),
              value: settings.subtitleFontSize,
              min: 18,
              max: 64,
              divisions: 23,
              onChanged: (v) => save(settings.copyWith(subtitleFontSize: v)),
            ),
            _DrawerSliderRow(
              label: l10n.vpSubOutline,
              valueText: settings.subtitleOutline.toStringAsFixed(1),
              value: settings.subtitleOutline,
              min: 0,
              max: 8,
              divisions: 16,
              onChanged: (v) => save(settings.copyWith(subtitleOutline: v)),
            ),
            _DrawerSliderRow(
              label: l10n.vpSubBottomMargin,
              valueText: settings.subtitleBottomPadding.round().toString(),
              value: settings.subtitleBottomPadding,
              min: 8,
              max: 120,
              divisions: 28,
              onChanged: (v) => save(settings.copyWith(subtitleBottomPadding: v)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtitlesDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CinemaSectionCard(
          title: l10n.vpSecSubLoadSwitch,
          icon: AppIcons.subtitles,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CinemaHudButton(
                    icon: AppIcons.folderOpen,
                    label: l10n.vpLoadLocalSubBtn,
                    active: true,
                    onPressed: _pickLocalSubtitleFile,
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.globe,
                    label: l10n.vpSearchOnlineSubBtn,
                    active: true,
                    onPressed: _openOnlineSubtitleSearch,
                  ),
                  _CinemaHudButton(
                    icon: AppIcons.prohibited,
                    label: l10n.vpDisableSubBtn,
                    onPressed: () async {
                      ++_subtitleRequest;
                      await _player?.setSubtitleTrack(SubtitleTrack.no());
                      if (mounted) {
                        setState(() => _activeExternalSubLabel = null);
                        _showOsd(l10n.vpOsdSubDisabled);
                      }
                    },
                  ),
                ],
              ),
              if (_activeExternalSubLabel != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: context.palette.accent.withValues(alpha: 0.16),
                    borderRadius: AppRadii.smAll,
                    border: Border.all(
                      color:
                          context.palette.accentOnDark.withValues(alpha: 0.40),
                    ),
                  ),
                  child: Text(
                    l10n.vpActiveExternalSub(_activeExternalSubLabel!),
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildSubtitleStyle(settings),
        const SizedBox(height: 12),
        _CinemaSectionCard(
          title: l10n.vpSecLocalAndEmbeddedSubs,
          icon: AppIcons.document,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.vpLocalSameDirSubs,
                style: const TextStyle(
                  color: Color(0x99FFFFFF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (_localSubtitles.isEmpty)
                Text(
                  l10n.vpLocalNoSubsFound,
                  style: const TextStyle(color: Color(0x73FFFFFF), fontSize: 12),
                )
              else
                for (final sub in _localSubtitles)
                  _DrawerSelectTile(
                    label: sub.displayLabel,
                    selected: _activeExternalSubLabel == sub.displayLabel,
                    onTap: () => _selectLocalSubtitle(sub),
                  ),
              const SizedBox(height: 12),
              Text(
                l10n.vpEmbeddedSubs,
                style: const TextStyle(
                  color: Color(0x99FFFFFF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (_embeddedSubtitles.isEmpty)
                Text(
                  l10n.vpEmbeddedNoSubs,
                  style: const TextStyle(color: Color(0x73FFFFFF), fontSize: 12),
                )
              else
                for (final tr in _embeddedSubtitles)
                  _DrawerSelectTile(
                    label:
                        '${tr.title?.trim().isNotEmpty == true ? tr.title : l10n.vpSubTrackNumber(tr.id)}'
                        '${tr.language?.trim().isNotEmpty == true ? ' (${tr.language})' : ''}',
                    selected: _activeExternalSubLabel == null &&
                        _activeSubtitle.id == tr.id,
                    onTap: () async {
                      ++_subtitleRequest;
                      await _player?.setSubtitleTrack(tr);
                      if (mounted) {
                        setState(() => _activeExternalSubLabel = null);
                      }
                    },
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CinemaSectionCard(
          key: const Key('video_player_sub_delay_section'),
          title: l10n.vpSecSubDelay,
          icon: AppIcons.clock,
          trailing: Text(
            '${_formatSignedSeconds(_subtitleDelaySec)}s',
            key: const Key('video_player_sub_delay_value'),
            style: TextStyle(
              color: _subtitleDelaySec.abs() >= 0.05
                  ? context.palette.accentOnDark
                  : const Color(0x99FFFFFF),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _SpeedChip(
                    key: const Key('video_player_sub_delay_minus_05'),
                    label: '-0.5s',
                    active: false,
                    onTap: () =>
                        unawaited(_applySubtitleDelay(_subtitleDelaySec - 0.5)),
                  ),
                  _SpeedChip(
                    label: '-0.1s',
                    active: false,
                    onTap: () =>
                        unawaited(_applySubtitleDelay(_subtitleDelaySec - 0.1)),
                  ),
                  _SpeedChip(
                    key: const Key('video_player_sub_delay_reset'),
                    label: l10n.vpSubDelayReset,
                    active: _subtitleDelaySec.abs() < 0.05,
                    onTap: () => unawaited(_applySubtitleDelay(0.0)),
                  ),
                  _SpeedChip(
                    label: '+0.1s',
                    active: false,
                    onTap: () =>
                        unawaited(_applySubtitleDelay(_subtitleDelaySec + 0.1)),
                  ),
                  _SpeedChip(
                    key: const Key('video_player_sub_delay_plus_05'),
                    label: '+0.5s',
                    active: false,
                    onTap: () =>
                        unawaited(_applySubtitleDelay(_subtitleDelaySec + 0.5)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FluentTheme(
                data: _cinemaDarkTheme(context),
                child: Slider(
                  value: _subtitleDelaySec.clamp(-15.0, 15.0),
                  min: -15.0,
                  max: 15.0,
                  divisions: 60,
                  onChanged: (v) => unawaited(_applySubtitleDelay(v)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_audioTracks.length > 1) ...[
          const SizedBox(height: 12),
          _CinemaSectionCard(
            title: l10n.vpSecAudioTracks,
            icon: AppIcons.volume,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final au in _audioTracks)
                  _DrawerSelectTile(
                    label:
                        '${au.title?.trim().isNotEmpty == true ? au.title : l10n.vpAudioTrackNumber(au.id)}'
                        '${au.language?.trim().isNotEmpty == true ? ' (${au.language})' : ''}',
                    selected: _activeAudio.id == au.id,
                    onTap: () => _player?.setAudioTrack(au),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSourcesDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final liveQuality = OnlineMediaQualityExtractor.fromDecodedResolution(
      _decodedVideoWidth,
      _decodedVideoHeight,
    );
    final liveResText = (_decodedVideoWidth != null &&
            _decodedVideoHeight != null &&
            _decodedVideoWidth! > 0 &&
            _decodedVideoHeight! > 0)
        ? '$_decodedVideoWidth×$_decodedVideoHeight'
            '${liveQuality != null ? ' · ${_localizedQualityLabel(liveQuality, l10n)}' : ''}'
        : null;

    final routeCandidates = VideoPlayerPage.findRouteCandidatesForEpisode(
      _playlist,
      _currentIndex,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (liveResText != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pal.accent.withValues(alpha: 0.16),
              borderRadius: AppRadii.smAll,
              border: Border.all(
                color: pal.accentOnDark.withValues(alpha: 0.36),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  AppIcons.videoFilled,
                  size: 14,
                  color: pal.accentOnDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.vpCurrentResolutionLabel(liveResText),
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (routeCandidates.length > 1) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              l10n.vpDrawerRoutesTitle,
              style: const TextStyle(
                color: Color(0xBBFFFFFF),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Wrap(
            key: const Key('video_player_routes_section'),
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var rIdx = 0; rIdx < routeCandidates.length; rIdx++)
                Builder(
                  builder: (_) {
                    final r = routeCandidates[rIdx];
                    final failed = _failedRouteIndices.contains(r.playlistIndex);
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        key: Key('video_player_route_option_$rIdx'),
                        onTap: r.isCurrent
                            ? null
                            : () => unawaited(
                                  _switchToSameSourceRoute(
                                    playlistIndex: r.playlistIndex,
                                    routeName: r.routeName,
                                  ),
                                ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: r.isCurrent
                                ? pal.accent.withValues(alpha: 0.28)
                                : (failed
                                    ? pal.danger.withValues(alpha: 0.16)
                                    : const Color(0x16FFFFFF)),
                            borderRadius: AppRadii.fullAll,
                            border: Border.all(
                              color: r.isCurrent
                                  ? pal.accentOnDark.withValues(alpha: 0.72)
                                  : (failed
                                      ? pal.danger.withValues(alpha: 0.45)
                                      : const Color(0x28FFFFFF)),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (r.isCurrent) ...[
                                Icon(
                                  AppIcons.checkCircle,
                                  size: 12,
                                  color: pal.accentOnDark,
                                ),
                                const SizedBox(width: 4),
                              ] else if (failed) ...[
                                Icon(
                                  AppIcons.warning,
                                  size: 12,
                                  color: pal.danger,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                r.routeName,
                                style: TextStyle(
                                  color: const Color(0xFFFFFFFF),
                                  fontSize: 11.5,
                                  fontWeight: r.isCurrent
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              l10n.vpDrawerOtherSourcesTitle,
              style: const TextStyle(
                color: Color(0xBBFFFFFF),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        Row(
          children: [
            if (_searchingMoreOnlineSources || _switchingSource) ...[
              SizedBox(
                width: 14,
                height: 14,
                child: ProgressRing(
                  strokeWidth: 2,
                  activeColor: pal.accentOnDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.odSwitchSourceSearchingMore,
                  style: const TextStyle(
                    color: Color(0xCCFFFFFF),
                    fontSize: 12,
                  ),
                ),
              ),
            ] else
              _CinemaHudButton(
                key: const Key('video_player_search_more_sources_btn'),
                icon: AppIcons.search,
                label: l10n.odSwitchSourceSearchMoreBtn,
                onPressed: () => unawaited(_searchMoreOnlineVideoSources()),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _onlineSources.length; i++)
          Builder(
            builder: (_) {
              final pair = _onlineSources[i];
              final isCurrent = _isActiveOnlineSourcePair(pair);
              final extractedQuality = OnlineMediaQualityExtractor.extract(pair);
              final effectiveQuality =
                  (isCurrent ? liveQuality : null) ?? extractedQuality;
              final engineBadge = _engineShortLabel(pair.source.engineType);
              final subLine = [
                if (pair.item.latestChapter?.trim().isNotEmpty == true)
                  pair.item.latestChapter!.trim(),
                if (pair.item.category?.trim().isNotEmpty == true)
                  pair.item.category!.trim(),
              ].join(' · ');

              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: Key('video_player_source_option_$i'),
                    onTap: () => unawaited(_switchOnlineVideoSource(pair)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? pal.accent.withValues(alpha: 0.24)
                            : const Color(0x14FFFFFF),
                        borderRadius: AppRadii.smAll,
                        border: Border.all(
                          color: isCurrent
                              ? pal.accentOnDark.withValues(alpha: 0.62)
                              : const Color(0x22FFFFFF),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isCurrent
                                    ? AppIcons.checkCircle
                                    : AppIcons.globe,
                                size: 14,
                                color: isCurrent
                                    ? pal.accentOnDark
                                    : const Color(0xAAFFFFFF),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  pair.source.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: const Color(0xFFFFFFFF),
                                    fontSize: 12.5,
                                    fontWeight: isCurrent
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (effectiveQuality != null) ...[
                                const SizedBox(width: 6),
                                _CinemaQualityPill(
                                  label: _localizedQualityLabel(
                                    effectiveQuality,
                                    l10n,
                                  ),
                                  tier: effectiveQuality.tier,
                                ),
                              ],
                              if (engineBadge.isNotEmpty) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x1FFFFFFF),
                                    borderRadius: AppRadii.xsAll,
                                  ),
                                  child: Text(
                                    engineBadge,
                                    style: const TextStyle(
                                      color: Color(0xCCFFFFFF),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (subLine.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              subLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0x99FFFFFF),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  void _setAutoplay(bool value) {
    if (!value) _autoAdvance.cancel();
    _skipNextOnce = false;
    final l = AppLocalizations.of(context);
    unawaited(
      ref
          .read(appSettingsProvider.notifier)
          .updateVideoPlayerSettings(
            _playerSettings.copyWith(autoPlayNextEpisode: value),
          ),
    );
    _showOsd(value ? l.vpOsdAutoNextOn : l.vpOsdAutoNextOff);
  }

  Future<Map<String, double>> _loadVideoFractions() async {
    if (!_rememberPlaybackProgress) return const {};
    if (!_currentEpisode.isOnline) {
      return _progressRepo!.videoChapterFractions(widget.entry.item.uuid);
    }
    final saved = await _onlineProgressRepo!.getProgress(
      sourceUuid:
          _currentEpisode.onlineSource?.uuid ?? widget.entry.item.sourceUuid,
      workKey:
          _activeOnlinePair?.item.detailUrl ?? widget.entry.item.relativePath,
    );
    if (saved == null || saved.isDeleted) return const {};
    final fractions = VideoEpisodeFractions.read(saved.locatorJson);
    if (saved.chapterKey.isNotEmpty && saved.durationMs > 0) {
      fractions[VideoEpisodeFractions.key(saved.chapterKey)] =
          (saved.positionMs / saved.durationMs).clamp(0.0, 1.0);
    }
    return fractions;
  }

  Widget _buildEpisodesDrawer(VideoPlayerSettings settings) {
    final l10n = AppLocalizations.of(context);
    return _EpisodePanel(
      close: () => _toggleDrawer(_PlayerDrawerTab.episodes),
      playlist: _playlist,
      current: _currentIndex,
      position: _positionNotifier,
      duration: _durationNotifier,
      decoration: _cinemaInputDecoration(),
      fractions: _episodeFractions ??= _loadVideoFractions(),
      select: (index) {
        _toggleDrawer(_PlayerDrawerTab.episodes);
        if (index != _currentIndex) unawaited(_openEpisode(index));
      },
      autoplay: _CinemaToggleRow(
        icon: AppIcons.skipNext,
        title: l10n.vpAutoNextShortTitle,
        checked: settings.autoPlayNextEpisode,
        onChanged: _setAutoplay,
      ),
    );
  }
}

class _CinemaQualityPill extends StatelessWidget {
  const _CinemaQualityPill({
    required this.label,
    required this.tier,
  });

  final String label;
  final OnlineQualityTier tier;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final (Color bg, Color fg) = switch (tier) {
      OnlineQualityTier.premium => (
          const Color(0x38F59E0B),
          const Color(0xFFFCD34D),
        ),
      OnlineQualityTier.high => (
          pal.accent.withValues(alpha: 0.28),
          pal.accentGlowOnDark,
        ),
      OnlineQualityTier.standard => (
          const Color(0x24FFFFFF),
          const Color(0xDDFFFFFF),
        ),
      OnlineQualityTier.low => (
          const Color(0x2AEF4444),
          const Color(0xFFFCA5A5),
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.xsAll,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _TransportControls extends StatelessWidget {
  const _TransportControls({required this.primary, required this.secondary});

  final List<Widget> primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 730) {
      return Row(children: [...primary, Expanded(child: secondary)]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: primary),
        ),
        const SizedBox(height: 4),
        secondary,
      ],
    );
  }
}

class _CinemaHudButton extends StatefulWidget {
  const _CinemaHudButton({
    super.key,
    this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;

  @override
  State<_CinemaHudButton> createState() => _CinemaHudButtonState();
}

class _CinemaHudButtonState extends State<_CinemaHudButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    if (MediaQuery.sizeOf(context).width < 600 && widget.icon != null) {
      return _CinemaIconBtn(
        icon: widget.icon!,
        tooltip: widget.label,
        active: widget.active,
        onPressed: widget.onPressed,
      );
    }
    final bg = widget.active
        ? pal.accent.withValues(alpha: 0.30)
        : (_hovered ? const Color(0x33FFFFFF) : const Color(0x1FFFFFFF));
    final border = widget.active
        ? pal.accentOnDark.withValues(alpha: 0.54)
        : const Color(0x22FFFFFF);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.fullAll,
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14.5, color: const Color(0xFFFFFFFF)),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CinemaIconBtn extends StatefulWidget {
  const _CinemaIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 32,
    this.iconSize = 17,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool active;

  @override
  State<_CinemaIconBtn> createState() => _CinemaIconBtnState();
}

class _CinemaIconBtnState extends State<_CinemaIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.active
                  ? context.palette.accent.withValues(alpha: 0.30)
                  : enabled && _hovered
                      ? const Color(0x30FFFFFF)
                      : Colors.transparent,
              borderRadius: AppRadii.fullAll,
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: enabled
                  ? const Color(0xFFFFFFFF)
                  : const Color(0x55FFFFFF),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerSliderRow extends StatelessWidget {
  const _DrawerSliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
              ),
              const Spacer(),
              Text(
                valueText,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.removable = false,
    this.onRemove,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool removable;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.fromLTRB(10, 5, removable ? 6 : 10, 5),
          decoration: BoxDecoration(
            color: active ? pal.accent : const Color(0x22FFFFFF),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: active ? pal.accentOnDark : const Color(0x26FFFFFF),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (removable && onRemove != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onRemove,
                  child: const Icon(
                    AppIcons.close,
                    size: 11.5,
                    color: Color(0xCCFFFFFF),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerSelectTile extends StatefulWidget {
  const _DrawerSelectTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DrawerSelectTile> createState() => _DrawerSelectTileState();
}

class _DrawerSelectTileState extends State<_DrawerSelectTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: widget.selected
                  ? pal.accent.withValues(alpha: 0.25)
                  : (_hovered
                      ? const Color(0x20FFFFFF)
                      : const Color(0x10FFFFFF)),
              borderRadius: AppRadii.smAll,
              border: Border.all(
                color: widget.selected
                    ? pal.accentOnDark.withValues(alpha: 0.54)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: const Color(0xFFFFFFFF),
                      fontSize: 12.5,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (widget.selected)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      AppIcons.check,
                      size: 14,
                      color: pal.accentOnDark,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CinemaSectionCard extends StatelessWidget {
  const _CinemaSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0x12FFFFFF),
        borderRadius: AppRadii.mdAll,
        border: Border.all(color: const Color(0x1BFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: pal.accentOnDark),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xCCFFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 11),
          child,
        ],
      ),
    );
  }
}

class _CinemaToggleRow extends StatelessWidget {
  const _CinemaToggleRow({
    this.toggleKey,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.checked,
    required this.onChanged,
  });

  final Key? toggleKey;
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: checked
                ? pal.accent.withValues(alpha: 0.18)
                : const Color(0x14FFFFFF),
            borderRadius: AppRadii.smAll,
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 15,
            color: checked ? pal.accentOnDark : const Color(0x99FFFFFF),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: Color(0x8CFFFFFF),
                    fontSize: 11.5,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        ToggleSwitch(
          key: toggleKey,
          checked: checked,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _CinemaDrawerTabPill extends StatefulWidget {
  const _CinemaDrawerTabPill({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_CinemaDrawerTabPill> createState() => _CinemaDrawerTabPillState();
}

class _CinemaDrawerTabPillState extends State<_CinemaDrawerTabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.active
                  ? pal.accent.withValues(alpha: 0.28)
                  : (_hovered ? const Color(0x1EFFFFFF) : Colors.transparent),
              borderRadius: AppRadii.smAll,
              border: Border.all(
                color: widget.active
                    ? pal.accentOnDark.withValues(alpha: 0.54)
                    : Colors.transparent,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 15.5,
              color: widget.active
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xB3FFFFFF),
            ),
          ),
        ),
      ),
    );
  }
}

class _CinemaShortcutChip extends StatelessWidget {
  const _CinemaShortcutChip({
    required this.keys,
    required this.desc,
  });

  final String keys;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x16FFFFFF),
        borderRadius: AppRadii.xsAll,
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            keys,
            style: TextStyle(
              color: pal.accentGlowOnDark,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              desc,
              style: const TextStyle(
                color: Color(0xB3FFFFFF),
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaybackProgressSnapshot {
  const _PlaybackProgressSnapshot({
    required this.position,
    required this.duration,
    required this.episodeIndex,
    required this.chapterUuid,
    required this.episodeTitle,
    this.isOnline = false,
    this.onlineSourceUuid,
    this.onlineWorkKey,
    this.onlineChapterKey,
    this.onlineCoverUrl,
    this.offlineTotalChapters,
  });

  final Duration position;
  final Duration duration;
  final int episodeIndex;
  final String? chapterUuid;
  final String episodeTitle;
  final bool isOnline;
  final String? onlineSourceUuid;
  final String? onlineWorkKey;
  final String? onlineChapterKey;
  final String? onlineCoverUrl;
  final int? offlineTotalChapters;
}

class _SkipOffsetControlRow extends StatelessWidget {
  const _SkipOffsetControlRow({
    required this.rowKey,
    required this.label,
    required this.valueText,
    required this.active,
    required this.setHereLabel,
    required this.onStep,
    required this.onSetHere,
  });

  final Key rowKey;
  final String label;
  final String valueText;
  final bool active;
  final String setHereLabel;
  final ValueChanged<int> onStep;
  final VoidCallback onSetHere;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accentOnDark;
    return Column(
      key: rowKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xCCFFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: TextStyle(
                color: active ? accent : const Color(0x88FFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _SpeedChip(
              label: '-15s',
              active: false,
              onTap: () => onStep(-15),
            ),
            _SpeedChip(
              label: '+15s',
              active: false,
              onTap: () => onStep(15),
            ),
            _SpeedChip(
              label: setHereLabel,
              active: active,
              onTap: onSetHere,
            ),
          ],
        ),
      ],
    );
  }
}
