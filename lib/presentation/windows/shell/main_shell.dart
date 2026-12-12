import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m
    show Material, MaterialType, ReorderableListView;
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../../../application/ai/ai_assistant_controller.dart';
import '../../../application/ai/ai_context_provider.dart';
import '../../../application/audio_player/audio_playback_controller.dart';
import '../../../application/book_reader/tts_playback_controller.dart';
import '../../../application/library/book_collections_controller.dart';
import '../../../application/library/continue_history.dart';
import '../../../application/library/home_dashboard_provider.dart';
import '../../../application/library/library_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../application/online/download_center.dart';
import '../../../application/online/online_download_controller.dart';
import '../pages/online/download_center_page.dart';
import '../../../application/sources/sources_controller.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/utils/path_exclusion.dart';
import '../../../domain/datasources/desktop_host_service.dart';
import '../../../domain/datasources/folder_drop_service.dart';
import '../../../domain/entities/book_collection.dart';
import '../../../domain/entities/media_chapter.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/reader_settings.dart';
import '../../../domain/entities/reading_progress.dart';
import '../../../domain/entities/online_source_entities.dart';
import '../../../domain/entities/online_reading_progress.dart';
import '../pages/audio_player/audio_mini_player_bar.dart';
import '../pages/book_reader/pdf_reader_page.dart';
import '../pages/book_reader/reflow_reader_page.dart';
import '../pages/comic_reader/comic_reader_page.dart';
import '../pages/home/annual_report_page.dart';
import '../pages/home/home_page.dart';
import '../pages/home/recent_page.dart';
import '../pages/library/audio_album_page.dart';
import '../pages/library/book_collection_page.dart';
import '../pages/library/comic_detail_page.dart';
import '../pages/library/media_library_page.dart';
import '../pages/library/sources_page.dart';
import '../pages/library/video_collection_page.dart';
import '../pages/online/online_discover_page.dart';
import '../pages/online/online_detail_page.dart';
import '../pages/settings/settings_page.dart';
import '../pages/video_player/video_player_page.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/command_palette_dialog.dart';
import '../widgets/modern_ui.dart';
import '../widgets/scan_feedback_helper.dart';
import '../widgets/sky_glass_background.dart';
import 'window_geometry_guard.dart';

enum _NavTab {
  home,
  books,
  comics,
  videos,
  audios,
  collection,
  online,
  downloads,
  recent,
  stats,
  sources,
  settings,
}

typedef _CollectionLocation = ({String uuid, String title});

class _TabHistoryEntry {
  const _TabHistoryEntry({
    required this.tab,
    required this.onlineType,
    required this.recentScope,
    required this.collection,
  });

  final _NavTab tab;
  final MediaType? onlineType;
  final RecentPageScope recentScope;
  final _CollectionLocation? collection;
}

const List<Color> _collectionDotPalette = [
  Color(0xFF4F7CFF),
  Color(0xFFEC4899),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFF8B5CF6),
];

/// Primary Windows 11 v2.0 Mica shell:
/// - Translucent Mica-tinted left sidebar with paired regular/filled icons,
///   pinned Collections shortcuts, subtle bottom scan indicator, & drag resize
/// - Integrated top bar with centered floating `Ctrl+K` Command Palette trigger
///   and refined Windows 11 window caption controls
/// - Smooth `AnimatedSwitcher` tab transitions
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => MainShellState();
}

class MainShellState extends ConsumerState<MainShell> {
  static const double _compactWidth = 66.0;
  static const double _minExpandedWidth = 176.0;
  static const double _maxExpandedWidth = 280.0;
  static const double _collapseThreshold = 116.0;
  static const int _maxTabHistory = 32;

  _NavTab _activeTab = _NavTab.home;
  _CollectionLocation? _activeCollection;
  MediaType? _onlineInitialType;
  RecentPageScope _recentInitialScope = RecentPageScope.localRead;
  final List<_TabHistoryEntry> _tabBackStack = [];
  final List<_TabHistoryEntry> _tabForwardStack = [];
  bool _paneExpanded = true;
  bool _collectionsExpanded = true;
  double _expandedWidth = 218.0;
  double _dragAccumulatedWidth = 218.0;
  bool _sidebarHydrated = false;
  List<String>? _optimisticCollectionOrder;
  bool _metadataBackfillScheduled = false;
  bool _draggingDivider = false;
  bool _hoveringDivider = false;

  bool _isMaximized = false;
  ListenerId? _windowListenerId;
  StreamSubscription<DroppedPathsEvent>? _dropSub;
  StreamSubscription<List<String>>? _launchFilesSub;
  StreamSubscription<DesktopTrayAction>? _trayActionSub;
  bool _showingDropDialog = false;
  bool _showingCommandPalette = false;
  bool _openingContinueItem = false;
  bool _ranAutoWebDavSync = false;
  bool _handledInitialLaunchArgs = false;
  bool _forceExiting = false;
  String? _lastTraySignature;
  Timer? _boundsSaveDebounce;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _ensureNativeCaptionHidden() {
    if (_isWidgetTest) return;
    final win = WindowManager.instance.getCurrent();
    if (win != null) {
      win.titleBarStyle = TitleBarStyle.hidden;
      win.isWindowControlButtonsVisible = false;
    }
    unawaited(acrylic.Window.hideWindowControls().catchError((_) {}));
  }

  void _scheduleSaveWindowBounds() {
    if (_isWidgetTest || activeVideoPipMode.value) return;
    _boundsSaveDebounce?.cancel();
    _boundsSaveDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted || activeVideoPipMode.value) return;
      final win = WindowManager.instance.getCurrent();
      if (win == null) return;
      final isMax = win.isMaximized;
      final isMin = win.isMinimized;
      final isFs = win.isFullScreen;
      if (isMin || isFs) return;

      final view = View.maybeOf(context);
      final screenW = view != null
          ? (view.display.size.width / view.display.devicePixelRatio)
          : 1920.0;
      final screenH = view != null
          ? (view.display.size.height / view.display.devicePixelRatio)
          : 1080.0;

      final curSize = Size(win.size.width.toDouble(), win.size.height.toDouble());
      if (isPersistableNormalWindowSize(
        size: curSize,
        isMaximized: isMax,
        isMinimized: isMin,
        isFullScreen: isFs,
        isPip: activeVideoPipMode.value,
        logicalScreenWidth: screenW,
        logicalScreenHeight: screenH,
      )) {
        lastNormalWindowSize.value = curSize;
      }

      // When maximized, preserve the last verified normal window dimensions
      // instead of saving maximized screen dimensions as the restore target.
      final saveSize = lastNormalWindowSize.value ?? const Size(1280, 820);
      ref.read(storageModeServiceProvider).saveWindowBounds(
            width: saveSize.width,
            height: saveSize.height,
            isMaximized: isMax,
          );
    });
  }

  Future<void> _openCommandPalette() async {
    if (!mounted || _showingCommandPalette) return;
    _showingCommandPalette = true;
    try {
      final l10n = AppLocalizations.of(context);
      final dashboard = ref.read(homeDashboardProvider).asData?.value;
      final collections = (ref.read(bookCollectionsProvider).asData?.value ??
              const <BookCollectionWithItems>[])
          .where((c) => c.items.isNotEmpty)
          .toList();
      final currentTheme =
          ref.read(appSettingsProvider).asData?.value.themePreference ??
              AppThemePreference.system;
      final isCurrentlyDark =
          FluentTheme.of(context).brightness == Brightness.dark;

      await showCommandPalette(
        context: context,
        items: dashboard?.allItems ?? const [],
        collections: collections,
        onOpenItem: _openMediaItem,
        onOpenBookmark: _openBookmark,
        onOpenCollection: _openCollection,
        actions: [
          CommandPaletteAction(
            id: 'scan_all',
            label: l10n.commandPaletteActionScan,
            icon: AppIcons.refresh,
            onExecute: () async {
              final res =
                  await ref.read(scanControllerProvider.notifier).scanAll();
              if (!mounted || res == null) return;
              showScanResultToast(context, res);
            },
          ),
          CommandPaletteAction(
            id: 'toggle_theme',
            label: l10n.commandPaletteActionToggleTheme,
            icon: isCurrentlyDark ? AppIcons.lightTheme : AppIcons.darkTheme,
            onExecute: () {
              final next = currentTheme == AppThemePreference.dark ||
                      (currentTheme == AppThemePreference.system &&
                          isCurrentlyDark)
                  ? AppThemePreference.light
                  : AppThemePreference.dark;
              ref.read(appSettingsProvider.notifier).setTheme(next);
            },
          ),
          CommandPaletteAction(
            id: 'go_online',
            label: l10n.commandPaletteActionGoOnline,
            icon: AppIcons.globe,
            onExecute: () => _openOnlineDiscover(),
          ),
          CommandPaletteAction(
            id: 'toggle_ai_assistant',
            label: l10n.aiAssistantTitle,
            icon: AppIcons.botFilled,
            onExecute: () =>
                ref.read(aiAssistantProvider.notifier).toggleDrawer(),
          ),
          CommandPaletteAction(
            id: 'go_stats',
            label: l10n.navStats,
            icon: AppIcons.stats,
            onExecute: () => _selectTab(_NavTab.stats),
          ),
          CommandPaletteAction(
            id: 'go_sources',
            label: l10n.commandPaletteActionGoSources,
            icon: AppIcons.sources,
            onExecute: () => _selectTab(_NavTab.sources),
          ),
          CommandPaletteAction(
            id: 'go_settings',
            label: l10n.commandPaletteActionGoSettings,
            icon: AppIcons.settings,
            onExecute: () => _selectTab(_NavTab.settings),
          ),
        ],
      );
    } finally {
      _showingCommandPalette = false;
    }
  }

  bool _handleShellHardwareKey(KeyEvent event) {
    if (!mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (event is! KeyDownEvent) return false;
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final ctrlHeld = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    if (ctrlHeld && event.logicalKey == LogicalKeyboardKey.keyK) {
      _openCommandPalette();
      return true;
    }
    return false;
  }

  void _hydrateSidebarFromSettings(AppSettings settings) {
    if (_sidebarHydrated) return;
    _sidebarHydrated = true;
    _paneExpanded = settings.sidebarExpanded;
    _collectionsExpanded = settings.sidebarCollectionsExpanded;
    _expandedWidth =
        settings.sidebarWidth.clamp(_minExpandedWidth, _maxExpandedWidth);
    _dragAccumulatedWidth = _expandedWidth;
  }

  void _toggleCollectionsExpanded() {
    final next = !_collectionsExpanded;
    setState(() {
      _sidebarHydrated = true;
      _collectionsExpanded = next;
    });
    unawaited(
      ref
          .read(appSettingsProvider.notifier)
          .setSidebarCollectionsExpanded(next),
    );
  }

  List<BookCollectionWithItems> _resolveDisplayedCollections(
    List<BookCollectionWithItems> raw,
  ) {
    final optimistic = _optimisticCollectionOrder;
    if (optimistic == null || raw.isEmpty) return raw;
    final byId = {for (final c in raw) c.collection.uuid: c};
    // Clear optimistic buffer once stream catches up or membership changes.
    final rawIds = raw.map((c) => c.collection.uuid).toList();
    if (rawIds.length == optimistic.length) {
      var identicalOrder = true;
      for (var i = 0; i < rawIds.length; i++) {
        if (rawIds[i] != optimistic[i]) {
          identicalOrder = false;
          break;
        }
      }
      if (identicalOrder) {
        _optimisticCollectionOrder = null;
        return raw;
      }
    }
    final ordered = <BookCollectionWithItems>[];
    for (final id in optimistic) {
      final hit = byId.remove(id);
      if (hit != null) ordered.add(hit);
    }
    ordered.addAll(byId.values);
    return ordered;
  }

  Future<void> _applyCollectionOrder(List<String> orderedUuids) async {
    if (orderedUuids.isEmpty) return;
    setState(() => _optimisticCollectionOrder = List<String>.of(orderedUuids));
    await ref
        .read(bookCollectionRepositoryProvider)
        .reorderCollections(orderedUuids);
  }

  void _onReorderSidebarCollections(
    List<BookCollectionWithItems> displayed,
    int oldIndex,
    int newIndex,
  ) {
    if (oldIndex < 0 || oldIndex >= displayed.length) return;
    final targetIndex = newIndex.clamp(0, displayed.length - 1);
    if (targetIndex == oldIndex) return;
    final nextIds = displayed.map((c) => c.collection.uuid).toList();
    final moved = nextIds.removeAt(oldIndex);
    nextIds.insert(targetIndex, moved);
    unawaited(_applyCollectionOrder(nextIds));
  }

  void _moveSidebarCollection(
    List<BookCollectionWithItems> displayed,
    int fromIndex,
    int toIndex,
  ) {
    if (fromIndex < 0 ||
        fromIndex >= displayed.length ||
        toIndex < 0 ||
        toIndex >= displayed.length ||
        fromIndex == toIndex) {
      return;
    }
    final nextIds = displayed.map((c) => c.collection.uuid).toList();
    final moved = nextIds.removeAt(fromIndex);
    nextIds.insert(toIndex, moved);
    unawaited(_applyCollectionOrder(nextIds));
  }

  @override
  void initState() {
    super.initState();
    final initialSettings = ref.read(appSettingsProvider).asData?.value;
    if (initialSettings != null) {
      _hydrateSidebarFromSettings(initialSettings);
    }
    HardwareKeyboard.instance.addHandler(_handleShellHardwareKey);
    final desktopHost = ref.read(desktopHostServiceProvider);
    _launchFilesSub = desktopHost.externalLaunchFiles.listen(
      (paths) => unawaited(_handleExternalLaunchPaths(paths)),
    );
    _trayActionSub = desktopHost.trayActions.listen(
      (action) => unawaited(_handleTrayAction(action)),
    );
    if (desktopHost.initialLaunchArgs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _handledInitialLaunchArgs) return;
        _handledInitialLaunchArgs = true;
        unawaited(_handleExternalLaunchPaths(desktopHost.initialLaunchArgs));
      });
    }
    if (!_isWidgetTest) {
      _dropSub = ref
          .read(folderDropServiceProvider)
          .onDropped
          .listen(_handleDroppedPaths);
      _isMaximized = WindowManager.instance.getCurrent()?.isMaximized ?? false;
      _windowListenerId = WindowManager.instance.addListener((event) {
        if (!mounted) return;
        if (event is WindowCloseRequestedEvent) {
          if (_forceExiting || !event.request.isCancelable) return;
          if (_shouldMinimizeToTrayOnClose()) {
            event.request.cancel();
            unawaited(ref.read(desktopHostServiceProvider).hideToTray());
            return;
          }
          return;
        }
        if (event is WindowMaximizedEvent) {
          setState(() => _isMaximized = true);
          _ensureNativeCaptionHidden();
          _scheduleSaveWindowBounds();
        } else if (event is WindowRestoredEvent || event is WindowResizedEvent) {
          final max = WindowManager.instance.getCurrent()?.isMaximized ?? false;
          if (max != _isMaximized) {
            setState(() => _isMaximized = max);
          }
          if (event is WindowRestoredEvent) {
            _ensureNativeCaptionHidden();
          }
          _scheduleSaveWindowBounds();
        }
      });
      unawaited(_maybeRunStartupWebDavSync());
    }
  }

  bool _shouldMinimizeToTrayOnClose() {
    final settings = ref.read(appSettingsProvider).asData?.value;
    final behavior =
        settings?.windowCloseBehavior ?? WindowCloseBehavior.trayWhenPlaying;
    switch (behavior) {
      case WindowCloseBehavior.exit:
        return false;
      case WindowCloseBehavior.alwaysTray:
        return true;
      case WindowCloseBehavior.trayWhenPlaying:
        final audioPlaying = ref.read(audioPlaybackProvider).isPlaying;
        final ttsPlaying = ref.read(ttsPlaybackProvider).playing;
        return audioPlaying || ttsPlaying;
    }
  }

  void _syncTrayStateIfNeeded(
    AppLocalizations l10n,
    AppSettings? settings,
    AudioPlaybackState audioState,
    TtsPlaybackState ttsState,
  ) {
    final behavior =
        settings?.windowCloseBehavior ?? WindowCloseBehavior.trayWhenPlaying;
    final isPlaying = audioState.isPlaying || ttsState.playing;
    final visible = behavior == WindowCloseBehavior.alwaysTray ||
        (behavior == WindowCloseBehavior.trayWhenPlaying && isPlaying);
    final activeTitle = ttsState.playing
        ? (ttsState.entry?.item.title ?? '')
        : (audioState.isPlaying ? (audioState.currentTrack?.title ?? '') : '');
    final tooltip = activeTitle.trim().isNotEmpty
        ? 'MediaNook · ${activeTitle.trim()}'
        : 'MediaNook';
    final labels = DesktopTrayLabels(
      showWindow: l10n.trayShowWindow,
      playPause: l10n.trayPlayPause,
      previous: l10n.trayPrevious,
      next: l10n.trayNext,
      exit: l10n.trayExit,
    );
    final sig =
        '$visible|$isPlaying|$tooltip|${labels.showWindow}|${labels.exit}';
    if (sig == _lastTraySignature) return;
    _lastTraySignature = sig;
    unawaited(
      ref.read(desktopHostServiceProvider).updateTrayState(
            visible: visible,
            tooltip: tooltip,
            isPlaying: isPlaying,
            labels: labels,
          ),
    );
  }

  Future<void> _handleTrayAction(DesktopTrayAction action) async {
    if (!mounted) return;
    final desktopHost = ref.read(desktopHostServiceProvider);
    switch (action) {
      case DesktopTrayAction.showWindow:
        await desktopHost.restoreFromTray();
        _ensureNativeCaptionHidden();
      case DesktopTrayAction.playPause:
        final tts = ref.read(ttsPlaybackProvider);
        if (tts.entry != null) {
          await ref.read(ttsPlaybackProvider.notifier).toggle();
        } else {
          await ref.read(audioPlaybackProvider.notifier).togglePlayPause();
        }
      case DesktopTrayAction.previous:
        final tts = ref.read(ttsPlaybackProvider);
        if (tts.entry != null) {
          await ref.read(ttsPlaybackProvider.notifier).skip(-1);
        } else {
          await ref.read(audioPlaybackProvider.notifier).previousTrack();
        }
      case DesktopTrayAction.next:
        final tts = ref.read(ttsPlaybackProvider);
        if (tts.entry != null) {
          await ref.read(ttsPlaybackProvider.notifier).skip(1);
        } else {
          await ref.read(audioPlaybackProvider.notifier).nextTrack();
        }
      case DesktopTrayAction.exit:
        _forceExiting = true;
        try {
          await ref.read(audioPlaybackProvider.notifier).pause();
          await ref.read(ttsPlaybackProvider.notifier).pause();
        } catch (_) {}
        await desktopHost.exitApplication();
    }
  }

  Future<void> _handleExternalLaunchPaths(List<String> rawPaths) async {
    if (!mounted || rawPaths.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final fileSource = ref.read(mediaFileSourceProvider);
    final folderPaths = <String>[];
    final directFiles = <({String rawPath, DirectLaunchClassification cls})>[];
    final unsupported = <String>[];

    for (final raw in rawPaths) {
      final cleaned = raw.trim().replaceAll('"', '');
      if (cleaned.isEmpty || cleaned.startsWith('-')) continue;
      final dir = p.dirname(cleaned);
      final name = p.basename(cleaned);
      final st = await fileSource.stat(dir, name);
      if (!st.exists) {
        if (mounted) {
          showModernToast(
            context,
            title: l10n.cliOpenUnsupportedTitle,
            message: l10n.cliOpenFileMissingMsg(cleaned),
            severity: ModernToastSeverity.warning,
          );
        }
        continue;
      }
      if (st.isDirectory) {
        folderPaths.add(cleaned);
        continue;
      }
      final cls = classifyDirectLaunchFile(cleaned);
      if (cls == null) {
        unsupported.add(name);
      } else {
        directFiles.add((rawPath: cleaned, cls: cls));
      }
    }

    if (!mounted) return;

    if (folderPaths.isNotEmpty && directFiles.isEmpty) {
      await _handleDroppedPaths(DroppedPathsEvent(folders: folderPaths));
      return;
    }

    if (directFiles.isEmpty) {
      if (unsupported.isNotEmpty) {
        showModernToast(
          context,
          title: l10n.cliOpenUnsupportedTitle,
          message: l10n.cliOpenUnsupportedMsg(unsupported.first),
          severity: ModernToastSeverity.warning,
        );
      }
      return;
    }

    // Multiple audio files passed together play as a single direct queue.
    if (directFiles.length > 1 &&
        directFiles.every((f) => f.cls.mediaType == MediaType.audio)) {
      final tracks = [
        for (var i = 0; i < directFiles.length; i++)
          AudioQueueTrack(
            mediaItemUuid:
                'direct::${directFiles[i].rawPath.toLowerCase().replaceAll('\\', '/')}',
            sourceRootPath: directFiles[i].cls.sourceRoot,
            relativePath: directFiles[i].cls.relativePath,
            title: directFiles[i].cls.title,
            trackNumber: i + 1,
          ),
      ];
      await ref.read(audioPlaybackProvider.notifier).playTrackList(
            tracks,
            initialIndex: 0,
            autoResume: false,
          );
      return;
    }

    final first = directFiles.first;
    final normTarget =
        p.normalize(first.rawPath).toLowerCase().replaceAll('\\', '/');

    // Reuse existing indexed library entry when available so progress & bookmarks carry over.
    final allItems =
        ref.read(homeDashboardProvider).asData?.value.allItems ?? const [];
    for (final existing in allItems) {
      final full = p
          .normalize(
            fileSource.resolveNativePath(
              existing.sourceRootPath,
              existing.item.relativePath,
            ),
          )
          .toLowerCase()
          .replaceAll('\\', '/');
      if (full == normTarget) {
        await _openMediaItem(existing);
        return;
      }
    }

    final cls = first.cls;
    final now = DateTime.now().toUtc();
    final directUuid = 'direct::$normTarget';
    final directEntry = MediaItemWithProgress(
      sourceRootPath: cls.sourceRoot,
      item: MediaItem(
        uuid: directUuid,
        sourceUuid: 'direct_launch',
        mediaType: cls.mediaType,
        subType: cls.subType,
        title: cls.title,
        relativePath: cls.relativePath,
        fileSize: 0,
        fileModifiedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    if (!mounted) return;
    switch (cls.mediaType) {
      case MediaType.book:
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => cls.subType == MediaSubType.pdf
                ? PdfReaderPage(entry: directEntry)
                : ReflowReaderPage(entry: directEntry),
          ),
        );
      case MediaType.comic:
        final containerType = switch (cls.extension) {
          '.cbz' => ChapterContainerType.cbz,
          '.zip' => ChapterContainerType.zip,
          '.cbr' => ChapterContainerType.cbr,
          '.rar' => ChapterContainerType.rar,
          '.cb7' => ChapterContainerType.cb7,
          '.7z' => ChapterContainerType.sevenZ,
          '.pdf' => ChapterContainerType.pdf,
          _ => ChapterContainerType.cbz,
        };
        final chapter = MediaChapter(
          uuid: '$directUuid::ch0',
          mediaItemUuid: directUuid,
          title: cls.title,
          relativePath: cls.relativePath,
          containerType: containerType,
          sortIndex: 0,
          fileSize: 0,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        );
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => ComicReaderPage(
              entry: directEntry,
              chapters: [chapter],
              initialChapterIndex: 0,
            ),
          ),
        );
      case MediaType.video:
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => VideoPlayerPage(
              entry: directEntry,
              playlist: [
                VideoPlaylistItem(
                  title: cls.title,
                  relativePath: cls.relativePath,
                ),
              ],
            ),
          ),
        );
      case MediaType.audio:
        await ref.read(audioPlaybackProvider.notifier).playTrackList(
          [
            AudioQueueTrack(
              mediaItemUuid: directUuid,
              sourceRootPath: cls.sourceRoot,
              relativePath: cls.relativePath,
              title: cls.title,
            ),
          ],
          initialIndex: 0,
          autoResume: false,
        );
    }
  }

  Future<void> _maybeRunStartupWebDavSync() async {
    if (_ranAutoWebDavSync || _isWidgetTest) return;
    _ranAutoWebDavSync = true;
    try {
      final settings = await ref.read(appSettingsProvider.future);
      if (!mounted) return;
      final dav = settings.webDavSyncSettings;
      if (!dav.enabled || !dav.autoSyncOnStartup || !dav.isConfigured) return;
      final res = await ref.read(webDavSyncServiceProvider).syncNow(
            dav,
            httpProxy: settings.videoScraperSettings.httpProxy,
            followSystemProxy: settings.onlineSourceSettings.followSystemProxy,
          );
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      await ref.read(appSettingsProvider.notifier).updateWebDavSyncSettings(
            dav.copyWith(
              lastSyncedAtMs: res.syncedAt.millisecondsSinceEpoch,
              lastSyncSummary: [
                l10n.webDavSyncSuccess(
                  res.appliedFromRemote,
                  res.pushedToRemote,
                ),
                if (res.unresolved > 0) l10n.webDavUnresolved(res.unresolved),
              ].join(' '),
            ),
          );
    } catch (_) {
      // Background startup sync is strictly best-effort and never blocks launch.
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleShellHardwareKey);
    _dropSub?.cancel();
    _launchFilesSub?.cancel();
    _trayActionSub?.cancel();
    _boundsSaveDebounce?.cancel();
    if (_windowListenerId != null) {
      WindowManager.instance.removeListener(_windowListenerId!);
    }
    super.dispose();
  }

  Future<void> _handleDroppedPaths(DroppedPathsEvent event) async {
    if (!mounted || _showingDropDialog) return;
    final l10n = AppLocalizations.of(context);
    if (!event.hasImportablePaths) {
      if (event.hadNonFolderPaths) {
        showModernToast(
          context,
          title: l10n.addSource,
          message: l10n.dropSourceUnsupported,
          severity: ModernToastSeverity.warning,
        );
      }
      return;
    }

    _showingDropDialog = true;
    try {
      final tabPreferredType = switch (_activeTab) {
        _NavTab.books => MediaType.book,
        _NavTab.videos => MediaType.video,
        _NavTab.comics => MediaType.comic,
        _NavTab.audios => MediaType.audio,
        _ => MediaType.book,
      };
      final hasFolders = event.folders.isNotEmpty;
      final hasFiles = event.files.isNotEmpty;
      final hasPdfFile = event.files.any(
        (f) => isAmbiguousSingleFileExtension(p.extension(f)),
      );

      // Infer default media type cleanly from dropped files (or active tab for folders).
      MediaType initialType = tabPreferredType;
      if (!hasFolders && hasFiles) {
        final inferred = event.files
            .map(
              (f) => inferMediaTypeForExtension(
                p.extension(f),
                pdfPreferredType: tabPreferredType == MediaType.comic
                    ? MediaType.comic
                    : MediaType.book,
              ),
            )
            .whereType<MediaType>()
            .toSet();
        if (inferred.length == 1) {
          initialType = inferred.single;
        }
      }
      var selectedType = initialType;
      var pdfChoice = tabPreferredType == MediaType.comic
          ? MediaType.comic
          : MediaType.book;

      final firstFolder = hasFolders ? event.folders.first : null;
      final nameController = TextEditingController(
        text: firstFolder != null ? p.basename(firstFolder) : '',
      );

      final previewLines = <String>[
        if (hasFolders)
          event.folders.length == 1
              ? event.folders.first
              : '${event.folders.first} (+${event.folders.length - 1})',
        if (hasFiles)
          event.files.length == 1
              ? p.basename(event.files.first)
              : '${p.basename(event.files.first)} (+${event.files.length - 1})',
      ];
      final dialogTitle = hasFolders && hasFiles
          ? l10n.dropMixedDialogTitle
          : (hasFolders
              ? l10n.dropSourceDialogTitle
              : l10n.dropFilesDialogTitle);
      final dialogSubtitle =
          hasFolders ? l10n.dropSourceFolderHint : l10n.dropFilesHint;

      final confirmed = await showModernModalDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlgState) {
            final pal = ctx.palette;
            return ModernModalDialog(
              title: dialogTitle,
              subtitle: dialogSubtitle,
              icon: hasFolders ? AppIcons.folderAdd : AppIcons.document,
              maxWidth: 460,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: pal.surface2,
                      borderRadius: AppRadii.smAll,
                      border: Border.all(color: pal.borderSubtle),
                    ),
                    child: Text(
                      previewLines.join('\n'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                    ),
                  ),
                  if (hasFolders) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.sourceType,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ModernSegmentedControl<MediaType>(
                      value: selectedType,
                      onChanged: (v) => setDlgState(() => selectedType = v),
                      options: [
                        ModernOption(
                          value: MediaType.comic,
                          label: l10n.mediaTypeComic,
                          icon: AppIcons.comic,
                        ),
                        ModernOption(
                          value: MediaType.book,
                          label: l10n.mediaTypeBook,
                          icon: AppIcons.book,
                        ),
                        ModernOption(
                          value: MediaType.video,
                          label: l10n.mediaTypeVideo,
                          icon: AppIcons.video,
                        ),
                        ModernOption(
                          value: MediaType.audio,
                          label: l10n.mediaTypeAudio,
                          icon: AppIcons.audio,
                        ),
                      ],
                    ),
                  ],
                  if (hasFiles && hasPdfFile) ...[
                    const SizedBox(height: 14),
                    Text(
                      l10n.importFilesPdfChoiceHint,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ModernSegmentedControl<MediaType>(
                      value: pdfChoice,
                      compact: true,
                      onChanged: (v) => setDlgState(() => pdfChoice = v),
                      options: [
                        ModernOption(
                          value: MediaType.book,
                          label: l10n.mediaTypeBook,
                          icon: AppIcons.book,
                        ),
                        ModernOption(
                          value: MediaType.comic,
                          label: l10n.mediaTypeComic,
                          icon: AppIcons.comic,
                        ),
                      ],
                    ),
                  ],
                  if (hasFolders && event.folders.length == 1 && !hasFiles) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.sourceName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 38,
                      child: TextBox(
                        controller: nameController,
                        maxLines: 1,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: modernInputDecoration(ctx.palette),
                        onSubmitted: (_) => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                ModernPillButton(
                  label: l10n.cancel,
                  variant: ModernButtonVariant.ghost,
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
                ModernPillButton(
                  label: l10n.confirm,
                  variant: ModernButtonVariant.primary,
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              ],
            );
          },
        ),
      );
      final singleName = nameController.text.trim();
      nameController.dispose();

      if (confirmed == true && mounted) {
        for (var i = 0; i < event.folders.length; i++) {
          final folder = event.folders[i];
          final name =
              (event.folders.length == 1 && !hasFiles && singleName.isNotEmpty)
                  ? singleName
                  : p.basename(folder);
          await ref.read(scanControllerProvider.notifier).addAndScanSource(
                name: name,
                rootPath: folder,
                mediaType: selectedType,
              );
        }
        if (hasFiles) {
          final res = await ref
              .read(scanControllerProvider.notifier)
              .importSingleFiles(
                filePaths: event.files,
                pdfFallbackType: pdfChoice,
              );
          if (mounted) {
            final skippedTotal =
                res.skippedCount + event.unsupportedPaths.length;
            showModernToast(
              context,
              title: l10n.importFilesBtn,
              message: skippedTotal > 0
                  ? l10n.importFilesPartialToast(res.importedCount, skippedTotal)
                  : l10n.importFilesSuccessToast(res.importedCount),
              severity: ModernToastSeverity.success,
            );
          }
        }
      }
    } finally {
      _showingDropDialog = false;
    }
  }

  _TabHistoryEntry _currentHistoryEntry() => _TabHistoryEntry(
        tab: _activeTab,
        onlineType: _onlineInitialType,
        recentScope: _recentInitialScope,
        collection: _activeTab == _NavTab.collection ? _activeCollection : null,
      );

  void _recordCurrentTabInHistory() {
    _tabBackStack.add(_currentHistoryEntry());
    if (_tabBackStack.length > _maxTabHistory) {
      _tabBackStack.removeAt(0);
    }
    _tabForwardStack.clear();
  }

  /// Navigates back to the previously visited shell tab (triggered by Mouse
  /// Back side button, `Alt+←`, or `BrowserBack` when no sub-route is open).
  bool navigateBackInHistory() {
    if (!mounted || _tabBackStack.isEmpty) return false;
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    final target = _tabBackStack.removeLast();
    _tabForwardStack.add(_currentHistoryEntry());
    if (_tabForwardStack.length > _maxTabHistory) {
      _tabForwardStack.removeAt(0);
    }
    setState(() {
      _activeTab = target.tab;
      _onlineInitialType = target.onlineType;
      _recentInitialScope = target.recentScope;
      _activeCollection = target.collection;
    });
    return true;
  }

  /// Navigates forward in shell tab history (triggered by Mouse Forward side
  /// button, `Alt+→`, or `BrowserForward`).
  bool navigateForwardInHistory() {
    if (!mounted || _tabForwardStack.isEmpty) return false;
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    final target = _tabForwardStack.removeLast();
    _tabBackStack.add(_currentHistoryEntry());
    if (_tabBackStack.length > _maxTabHistory) {
      _tabBackStack.removeAt(0);
    }
    setState(() {
      _activeTab = target.tab;
      _onlineInitialType = target.onlineType;
      _recentInitialScope = target.recentScope;
      _activeCollection = target.collection;
    });
    return true;
  }

  void _selectTab(_NavTab tab) {
    if (_activeTab == tab) return;
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    _recordCurrentTabInHistory();
    setState(() => _activeTab = tab);
    ref.read(aiActiveContextProvider.notifier).setActivePage(tab.name);
  }

  void _openOnlineDiscover([MediaType? filterType]) {
    if (_activeTab == _NavTab.online && _onlineInitialType == filterType) {
      return;
    }
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    _recordCurrentTabInHistory();
    setState(() {
      _onlineInitialType = filterType;
      _activeTab = _NavTab.online;
    });
  }

  void _openRecentTab(RecentPageScope scope) {
    if (_activeTab == _NavTab.recent && _recentInitialScope == scope) {
      return;
    }
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    _recordCurrentTabInHistory();
    setState(() {
      _recentInitialScope = scope;
      _activeTab = _NavTab.recent;
    });
  }

  void _togglePane() {
    final nextExpanded = !_paneExpanded;
    setState(() {
      _sidebarHydrated = true;
      _paneExpanded = nextExpanded;
    });
    ref
        .read(appSettingsProvider.notifier)
        .setSidebarLayout(expanded: nextExpanded, width: _expandedWidth);
  }

  void _toggleMaximize() {
    if (_isWidgetTest) return;
    final win = WindowManager.instance.getCurrent();
    if (win == null) return;
    if (win.isMaximized) {
      win.unmaximize();
    } else {
      win.maximize();
    }
    setState(() => _isMaximized = win.isMaximized);
  }

  void _onDividerDragStart(DragStartDetails details) {
    setState(() {
      _draggingDivider = true;
      _dragAccumulatedWidth = _paneExpanded ? _expandedWidth : _compactWidth;
    });
  }

  void _onDividerDragUpdate(DragUpdateDetails details) {
    _dragAccumulatedWidth += details.delta.dx;
    if (_dragAccumulatedWidth < _collapseThreshold) {
      if (_paneExpanded) setState(() => _paneExpanded = false);
    } else {
      setState(() {
        _paneExpanded = true;
        _expandedWidth =
            _dragAccumulatedWidth.clamp(_minExpandedWidth, _maxExpandedWidth);
      });
    }
  }

  void _onDividerDragEnd(DragEndDetails details) {
    setState(() {
      _sidebarHydrated = true;
      _draggingDivider = false;
    });
    ref
        .read(appSettingsProvider.notifier)
        .setSidebarLayout(expanded: _paneExpanded, width: _expandedWidth);
  }

  void _openCollection(BookCollectionWithItems col) {
    if (_activeTab == _NavTab.collection &&
        _activeCollection?.uuid == col.collection.uuid) {
      return;
    }
    if (ref.read(bookSelectionProvider).isSelecting) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    }
    _recordCurrentTabInHistory();
    setState(() {
      _activeCollection = (
        uuid: col.collection.uuid,
        title: col.collection.title,
      );
      _activeTab = _NavTab.collection;
    });
    ref.read(aiActiveContextProvider.notifier).setActivePage(_activeTab.name);
  }

  void _closeCollection() {
    if (_activeTab != _NavTab.collection) return;
    if (!navigateBackInHistory()) _selectTab(_NavTab.home);
    ref.read(aiActiveContextProvider.notifier).setActivePage(_activeTab.name);
  }

  Widget _buildThemeShortcut(
    AppLocalizations l10n,
    AppThemePreference current,
  ) {
    (String, IconData) describe(AppThemePreference mode) => switch (mode) {
      AppThemePreference.system => (l10n.themeSystem, AppIcons.desktop),
      AppThemePreference.light => (l10n.themeModeLight, AppIcons.lightTheme),
      AppThemePreference.dark => (l10n.themeModeDark, AppIcons.darkTheme),
    };

    final (label, icon) = describe(current);
    return Tooltip(
      message: l10n.sidebarThemeCycle(label),
      child: SizedBox.square(
        dimension: 36,
        child: IconButton(
          key: const Key('sidebar_theme_button'),
          icon: Icon(icon, size: 18),
          onPressed: () =>
              unawaited(ref.read(appSettingsProvider.notifier).cycleTheme()),
        ),
      ),
    );
  }

  Future<void> _openBookmark(BookmarkSearchHit hit) async {
    final note = hit.bookmark;
    final l10n = AppLocalizations.of(context);
    try {
      if (!note.mediaItemUuid.startsWith('online::')) {
        final entry = await ref
            .read(mediaLibraryRepositoryProvider)
            .getItemByUuid(note.mediaItemUuid);
        if (!mounted) return;
        if (entry == null || entry.item.isDeleted) {
          throw StateError(l10n.cpExcerptUnavailable);
        }
        await _openMediaItem(entry, bookmark: note);
        return;
      }
      final parts = note.mediaItemUuid.split('::');
      if (parts.length < 3) throw StateError(l10n.cpExcerptUnavailable);
      final source = await ref
          .read(onlineSourceRepositoryProvider)
          .getByUuid(parts[1]);
      if (!mounted) return;
      if (source == null) throw StateError(l10n.cpExcerptUnavailable);
      final url = parts.skip(2).join('::');
      final detail = await ref
          .read(onlineSourceServiceProvider)
          .fetchDetailAndToc(
            source: source,
            httpProxy: ref
                .read(appSettingsProvider)
                .asData
                ?.value
                .videoScraperSettings
                .httpProxy,
            item: OnlineSearchResult(
              sourceUuid: source.uuid,
              sourceName: source.name,
              mediaType: source.mediaType,
              title: hit.workTitle,
              detailUrl: url,
            ),
          );
      if (!mounted) return;
      final chapterKey = note.chapterUuid;
      var chapter = source.mediaType == MediaType.book ? note.pageIndex : 0;
      if (chapterKey != null && chapterKey.startsWith('online-ch::')) {
        final url = chapterKey.split('::').skip(2).join('::');
        chapter = detail.chapters.indexWhere((c) => c.url == url);
      } else if (source.mediaType == MediaType.comic &&
          detail.chapters.length > 1) {
        throw StateError(l10n.cpExcerptUnavailable);
      }
      if (chapter < 0 || chapter >= detail.chapters.length) {
        throw StateError(l10n.cpExcerptUnavailable);
      }
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => source.mediaType == MediaType.comic
              ? ComicReaderPage.online(
                  detail: detail,
                  initialChapterIndex: chapter,
                  initialPageIndex: note.pageIndex,
                )
              : ReflowReaderPage.online(
                  detail: detail,
                  initialChapterIndex: chapter,
                  initialBookmark: note,
                ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.cpExcerpts,
        message: '$error',
        severity: ModernToastSeverity.warning,
      );
    }
  }

  Future<void> _continueLocalItem(MediaItemWithProgress entry) async {
    if (_openingContinueItem) return;
    _openingContinueItem = true;
    try {
      await _openMediaItem(entry, resume: true);
    } catch (error) {
      if (!mounted) return;
      showModernToast(
        context,
        title: AppLocalizations.of(context).homeContinueResume,
        message: '$error',
        severity: ModernToastSeverity.warning,
      );
    } finally {
      _openingContinueItem = false;
    }
  }

  Future<void> _continueOnlineItem(OnlineReadingProgress progress) async {
    if (_openingContinueItem) return;
    _openingContinueItem = true;
    final originTab = _activeTab;
    final l10n = AppLocalizations.of(context);
    try {
      final finished =
          progress.mediaType == MediaType.video &&
          PlaybackClock(progress.positionMs, progress.durationMs).finished;
      OnlineWorkDetail? local;
      try {
        local = await ref
            .read(downloadCenterProvider.notifier)
            .offlineDetail(
              sourceUuid: progress.sourceUuid,
              detailUrl: progress.workKey,
              mediaType: progress.mediaType,
              progress: progress,
            );
      } catch (_) {
        // The download store is optional. The active source can still resume.
      }
      if (!mounted ||
          _activeTab != originTab ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (local != null) {
        final saved = onlineResumeChapterIndex(local, progress);
        final next = finished && progress.chapterIndex + 1 < local.totalChapters
            ? local.chapters.indexWhere(
                (c) => c.index == progress.chapterIndex + 1,
              )
            : saved;
        if (next != null && next >= 0) {
          await openOnlineChapter(
            context: context,
            ref: ref,
            detail: local,
            item: progress.toSearchResult(sourceName: ''),
            index: next,
            progress: progress,
          );
          return;
        }
      }
      final source = await ref
          .read(onlineSourceRepositoryProvider)
          .getByUuid(progress.sourceUuid);
      if (!mounted) return;
      if (source == null || !source.enabled) {
        throw StateError(l10n.homeContinueOnlineUnavailable);
      }
      final item = progress.toSearchResult(sourceName: source.name);
      final detail = await ref
          .read(onlineSourceServiceProvider)
          .fetchDetailAndToc(
            source: source,
            item: item,
            httpProxy: ref
                .read(appSettingsProvider)
                .asData
                ?.value
                .videoScraperSettings
                .httpProxy,
          );
      if (!mounted ||
          _activeTab != originTab ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final chapter = onlineResumeChapterIndex(
        detail,
        progress,
        allowStaleIndex: false,
      );
      if (chapter == null) throw StateError(l10n.homeContinueOnlineUnavailable);
      await openOnlineChapter(
        context: context,
        ref: ref,
        detail: detail,
        item: item,
        index: finished && chapter + 1 < detail.chapters.length
            ? chapter + 1
            : chapter,
        progress: progress,
      );
    } catch (error) {
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.homeContinueResume,
        message: error is StateError &&
                error.message == l10n.homeContinueOnlineUnavailable
            ? l10n.homeContinueOnlineUnavailable
            : l10n.odDetailLoadFailed('$error'),
        severity: ModernToastSeverity.warning,
      );
    } finally {
      _openingContinueItem = false;
    }
  }

  Future<void> _openMediaItem(
    MediaItemWithProgress entry, {
    BookBookmark? bookmark,
    bool resume = false,
  }) async {
    final item = entry.item;
    switch (item.mediaType) {
      case MediaType.comic:
        final chapters = await ref.read(itemChaptersProvider(item.uuid).future);
        if (!mounted) return;
        if (chapters.length <= 1 || bookmark != null || resume) {
          final progress = resume
              ? await ref
                    .read(readingProgressRepositoryProvider)
                    .getProgress(item.uuid)
              : null;
          if (!mounted) return;
          final chapterUuid = bookmark?.chapterUuid ?? progress?.chapterUuid;
          final chapter = chapterUuid == null
              ? 0
              : chapters.indexWhere((c) => c.uuid == chapterUuid);
          if (bookmark != null &&
              (chapter < 0 ||
                  chapters.isEmpty ||
                  (bookmark.chapterUuid == null && chapters.length > 1))) {
            throw StateError(AppLocalizations.of(context).cpExcerptUnavailable);
          }
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => ComicReaderPage(
                entry: entry,
                chapters: chapters,
                initialChapterIndex: chapter < 0 ? 0 : chapter,
                bookmarkPage: bookmark?.pageIndex,
              ),
            ),
          );
        } else {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => ComicDetailPage(entry: entry),
            ),
          );
        }

      case MediaType.book:
        if (item.subType == MediaSubType.pdf) {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) =>
                  PdfReaderPage(entry: entry, initialBookmark: bookmark),
            ),
          );
        } else {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) =>
                  ReflowReaderPage(entry: entry, initialBookmark: bookmark),
            ),
          );
        }

      case MediaType.video:
        if (resume) {
          await VideoCollectionPage.resume(context, ref, entry);
          return;
        }
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => VideoCollectionPage(entry: entry),
          ),
        );

      case MediaType.audio:
        if (!resume && item.subType == MediaSubType.audioAlbum) {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => AudioAlbumPage(entry: entry),
            ),
          );
        } else {
          await ref
              .read(audioPlaybackProvider.notifier)
              .playItem(entry, forceResume: resume);
        }
    }
  }

  void _handleAiUiCommand(AiUiCommand command) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    switch (command) {
      case AiNavigatePageCommand(:final page):
        switch (page) {
          case 'home':
            _selectTab(_NavTab.home);
          case 'books':
            _selectTab(_NavTab.books);
          case 'comics':
            _selectTab(_NavTab.comics);
          case 'videos':
            _selectTab(_NavTab.videos);
          case 'audio':
          case 'audios':
            _selectTab(_NavTab.audios);
          case 'online':
            _openOnlineDiscover();
          case 'stats':
            _selectTab(_NavTab.stats);
          case 'sources':
            _selectTab(_NavTab.sources);
          case 'settings':
            _selectTab(_NavTab.settings);
        }
      case AiOpenLocalItemCommand(:final entry):
        unawaited(_openMediaItem(entry));
      case AiOpenOnlineWorkCommand():
        _openOnlineDiscover();
      case AiShowToastCommand(:final message):
        showModernToast(
          context,
          title: l10n.aiAssistantTitle,
          message: message,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final scanState = ref.watch(scanControllerProvider);
    final downloading = ref.watch(onlineOfflineDownloadProvider.select(
      (jobs) => jobs.values.where((job) => job.isRunning).length,
    ));
    final savedSettings = ref.watch(appSettingsProvider).asData?.value;
    final audioState = ref.watch(audioPlaybackProvider);
    final ttsState = ref.watch(ttsPlaybackProvider);
    final aiDrawerOpen = ref.watch(
      aiAssistantProvider.select((s) => s.isDrawerOpen),
    );
    ref.listen<({int seq, AiUiCommand? command})>(
      aiUiCommandProvider,
      (prev, next) {
        if (next.command != null && next.seq != prev?.seq) {
          _handleAiUiCommand(next.command!);
        }
      },
    );
    ref.listen<AudioPlaybackState>(audioPlaybackProvider, (_, next) {
      ref.read(aiActiveContextProvider.notifier).syncAudioPlayback(
            nowPlayingTitle: next.currentTrack?.title,
            isPlayingAudio: next.isPlaying,
          );
    });
    _syncTrayStateIfNeeded(l10n, savedSettings, audioState, ttsState);
    final animateSidebar = _sidebarHydrated && !_draggingDivider;
    if (savedSettings != null && !_sidebarHydrated) {
      _hydrateSidebarFromSettings(savedSettings);
    }
    if (!_isWidgetTest &&
        !_metadataBackfillScheduled &&
        savedSettings != null &&
        savedSettings.metadataSyncVersion <
            AppSettings.currentMetadataSyncVersion) {
      _metadataBackfillScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          final sources =
              await ref.read(mediaSourceRepositoryProvider).getActiveSources();
          if (!mounted) return;
          // Version 4 only backfills video classification. Earlier versions
          // also needed book and comic metadata.
          final filter = savedSettings.metadataSyncVersion == 3
              ? MediaType.video
              : null;
          if (sources.any(
            (source) => filter == null || source.mediaType == filter,
          )) {
            final result = await ref
                .read(scanControllerProvider.notifier)
                .scanAll(filterType: filter);
            if (result == null || result.hasWarnings) return;
          }
          if (mounted) {
            await ref
                .read(appSettingsProvider.notifier)
                .setMetadataSyncVersion(AppSettings.currentMetadataSyncVersion);
          }
        } catch (_) {}
      });
    }
    final rawCollections = (ref.watch(bookCollectionsProvider).asData?.value ??
            const <BookCollectionWithItems>[])
        .where((c) => c.items.isNotEmpty)
        .toList();
    final collections = _resolveDisplayedCollections(rawCollections);
    if (!_isWidgetTest) {
      ref.watch(sourceAutoWatchLifecycleProvider);
    }

    final currentPaneWidth = _paneExpanded ? _expandedWidth : _compactWidth;

    return SkyGlassBackground(
      child: Stack(
        children: [
          Row(
            children: [
              // ---- Translucent Mica Left Sidebar ----
              AnimatedContainer(
                duration: animateSidebar ? AppDurations.normal : Duration.zero,
                curve: AppDurations.curve,
                width: currentPaneWidth,
                decoration: BoxDecoration(
                  color: pal.sidebar,
                ),
                child: Column(
                  children: [
                    // Brand Logo + Sidebar Collapse Toggle
                    SizedBox(
                      height: 58,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final showExpandedHeader =
                              _paneExpanded && constraints.maxWidth >= 142;
                          return Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: showExpandedHeader ? 16 : 10,
                            ),
                            child: Row(
                              mainAxisAlignment: showExpandedHeader
                                  ? MainAxisAlignment.start
                                  : MainAxisAlignment.center,
                              children: [
                                if (showExpandedHeader)
                                  Expanded(
                                    child: DragToMoveArea(
                                      child: Row(
                                        children: [
                                          const _BrandLogoMark(),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              l10n.appTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                                color: pal.textPrimary,
                                                letterSpacing: -0.3,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else
                                  DragToMoveArea(
                                    child: const _BrandLogoMark(),
                                  ),
                                if (showExpandedHeader)
                                  ModernIconButton(
                                    key: const Key('sidebar_toggle_button'),
                                    icon: AppIcons.panelLeft,
                                    tooltip: l10n.toggleNavigationPane,
                                    size: 30,
                                    iconSize: 16,
                                    onPressed: _togglePane,
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (!_paneExpanded)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ModernIconButton(
                          key: const Key('sidebar_toggle_button'),
                          icon: AppIcons.panelLeft,
                          tooltip: l10n.toggleNavigationPane,
                          size: 34,
                          iconSize: 17,
                          onPressed: _togglePane,
                        ),
                      ),

                    // Navigation Items + Quick Collections
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        children: [
                          _SidebarNavItem(
                            icon: AppIcons.home,
                            selectedIcon: AppIcons.homeFilled,
                            label: l10n.navHome,
                            selected: _activeTab == _NavTab.home,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.home),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.book,
                            selectedIcon: AppIcons.bookFilled,
                            label: l10n.navBooks,
                            selected: _activeTab == _NavTab.books,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.books),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.comic,
                            selectedIcon: AppIcons.comicFilled,
                            label: l10n.navComics,
                            selected: _activeTab == _NavTab.comics,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.comics),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.video,
                            selectedIcon: AppIcons.videoFilled,
                            label: l10n.navVideos,
                            selected: _activeTab == _NavTab.videos,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.videos),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.audio,
                            selectedIcon: AppIcons.audioFilled,
                            label: l10n.navAudio,
                            selected: _activeTab == _NavTab.audios,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.audios),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.globe,
                            selectedIcon: AppIcons.globeFilled,
                            label: l10n.navOnline,
                            selected: _activeTab == _NavTab.online,
                            expanded: _paneExpanded,
                            onTap: () => _openOnlineDiscover(),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.download,
                            selectedIcon: AppIcons.download,
                            label: downloading == 0 ? l10n.navDownloads : '${l10n.navDownloads} ($downloading)',
                            selected: _activeTab == _NavTab.downloads,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.downloads),
                          ),
                          const SizedBox(height: 16),
                          _SidebarNavItem(
                            icon: AppIcons.history,
                            selectedIcon: AppIcons.historyFilled,
                            label: l10n.navRecent,
                            selected: _activeTab == _NavTab.recent,
                            expanded: _paneExpanded,
                            onTap: () =>
                                _openRecentTab(RecentPageScope.localRead),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.stats,
                            selectedIcon: AppIcons.stats,
                            label: l10n.navStats,
                            selected: _activeTab == _NavTab.stats,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.stats),
                          ),
                          _SidebarNavItem(
                            icon: AppIcons.sources,
                            selectedIcon: AppIcons.sourcesFilled,
                            label: l10n.navSources,
                            selected: _activeTab == _NavTab.sources,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.sources),
                          ),

                          // Collapsible & drag-reorderable Collections shortcuts
                          if (_paneExpanded && collections.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _SidebarCollectionsHeader(
                              label: l10n.sidebarCollectionsHeader,
                              count: collections.length,
                              expanded: _collectionsExpanded,
                              tooltip: _collectionsExpanded
                                  ? l10n.sidebarCollectionsCollapse
                                  : l10n.sidebarCollectionsExpand,
                              onToggle: _toggleCollectionsExpanded,
                            ),
                            ClipRect(
                              child: AnimatedSize(
                                duration: AppDurations.fast,
                                curve: AppDurations.curve,
                                alignment: Alignment.topCenter,
                                child: _collectionsExpanded
                                    ? Builder(
                                        builder: (ctx) {
                                          final inheritedTextStyle =
                                              DefaultTextStyle.of(ctx).style;
                                          return m.Material(
                                            type: m.MaterialType.transparency,
                                            textStyle: inheritedTextStyle,
                                            child: m.ReorderableListView.builder(
                                              key: const Key(
                                                'sidebar_collections_list',
                                              ),
                                              shrinkWrap: true,
                                              physics:
                                                  const NeverScrollableScrollPhysics(),
                                              buildDefaultDragHandles: false,
                                              itemCount: collections.length,
                                              onReorderItem:
                                                  (oldIndex, newIndex) =>
                                                      _onReorderSidebarCollections(
                                                collections,
                                                oldIndex,
                                                newIndex,
                                              ),
                                              proxyDecorator:
                                                  (child, index, animation) {
                                                return m.Material(
                                                  type:
                                                      m.MaterialType.transparency,
                                                  textStyle: inheritedTextStyle,
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: pal.elevatedSurface,
                                                      borderRadius:
                                                          AppRadii.smAll,
                                                      border: Border.all(
                                                        color: pal.accent
                                                            .withValues(
                                                          alpha: 0.45,
                                                        ),
                                                      ),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black
                                                              .withValues(
                                                            alpha: 0.16,
                                                          ),
                                                          blurRadius: 12,
                                                          offset: const Offset(
                                                            0,
                                                            4,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    child: child,
                                                  ),
                                                );
                                              },
                                              itemBuilder: (context, i) {
                                                final col = collections[i];
                                                final dotColor =
                                                    _collectionDotPalette[
                                                        col.collection.uuid
                                                                .hashCode
                                                                .abs() %
                                                            _collectionDotPalette
                                                                .length];
                                                return _SidebarCollectionTile(
                                                  key: ValueKey(
                                                    'sidebar_collection_tile_${col.collection.uuid}',
                                                  ),
                                                  collectionUuid:
                                                      col.collection.uuid,
                                                  index: i,
                                                  totalCount:
                                                      collections.length,
                                                  title: col.collection.title,
                                                  count: col.items.length,
                                                  dotColor: dotColor,
                                                  selected:
                                                      _activeTab ==
                                                          _NavTab.collection &&
                                                      _activeCollection?.uuid ==
                                                          col.collection.uuid,
                                                  onTap: () =>
                                                      _openCollection(col),
                                                  onMoveToTop: i > 0
                                                      ? () =>
                                                          _moveSidebarCollection(
                                                            collections,
                                                            i,
                                                            0,
                                                          )
                                                      : null,
                                                  onMoveUp: i > 0
                                                      ? () =>
                                                          _moveSidebarCollection(
                                                            collections,
                                                            i,
                                                            i - 1,
                                                          )
                                                      : null,
                                                  onMoveDown:
                                                      i + 1 < collections.length
                                                          ? () =>
                                                              _moveSidebarCollection(
                                                                collections,
                                                                i,
                                                                i + 1,
                                                              )
                                                          : null,
                                                );
                                              },
                                            ),
                                          );
                                        },
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Subtle live scan status pill with phase & cover progress
                    if (scanState.isScanning)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: _paneExpanded ? 12 : 8,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: pal.accentSoft,
                            borderRadius: AppRadii.smAll,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: _paneExpanded
                                    ? MainAxisAlignment.start
                                    : MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: ProgressRing(
                                      strokeWidth: 2,
                                      activeColor: pal.accent,
                                    ),
                                  ),
                                  if (_paneExpanded) ...[
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        formatScanPhaseLabel(scanState, l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: pal.accentText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (_paneExpanded &&
                                  scanState.coverFraction != null) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: AppRadii.fullAll,
                                  child: Container(
                                    height: 3,
                                    color: pal.accent.withValues(alpha: 0.18),
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: scanState.coverFraction!
                                          .clamp(0.03, 1.0),
                                      child: Container(color: pal.accent),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                    // Bottom-pinned Settings
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                      child: Builder(
                        builder: (context) {
                          final settingsButton = _SidebarNavItem(
                            icon: AppIcons.settings,
                            selectedIcon: AppIcons.settingsFilled,
                            label: l10n.navSettings,
                            selected: _activeTab == _NavTab.settings,
                            expanded: _paneExpanded,
                            onTap: () => _selectTab(_NavTab.settings),
                          );
                          final theme = _buildThemeShortcut(
                            l10n,
                            savedSettings?.themePreference ??
                                AppThemePreference.system,
                          );
                          return _paneExpanded
                              ? Row(
                                  children: [
                                    Expanded(child: settingsButton),
                                    const SizedBox(width: 6),
                                    theme,
                                  ],
                                )
                              : Column(
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: settingsButton,
                                    ),
                                    const SizedBox(height: 4),
                                    theme,
                                  ],
                                );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // ---- Right Main Content Area ----
              Expanded(
                child: Column(
                  children: [
                    // Integrated Top Bar: Drag Area + Centered Command Palette Pill + Window Captions
                    SizedBox(
                      height: 54,
                      child: Row(
                        children: [
                          Expanded(
                            child: DragToMoveArea(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onDoubleTap: _toggleMaximize,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                          _CommandPaletteTrigger(
                            placeholder: l10n.globalSearchPlaceholder,
                            onTap: _openCommandPalette,
                          ),
                          Expanded(
                            child: DragToMoveArea(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onDoubleTap: _toggleMaximize,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ModernPillButton(
                              key: const Key('ai_assistant_toggle_btn'),
                              label: l10n.aiAssistantTitle,
                              icon: aiDrawerOpen
                                  ? AppIcons.botFilled
                                  : AppIcons.bot,
                              tooltip: l10n.aiAssistantTooltip,
                              compact: true,
                              variant: aiDrawerOpen
                                  ? ModernButtonVariant.primary
                                  : ModernButtonVariant.subtle,
                              onPressed: () => ref
                                  .read(aiAssistantProvider.notifier)
                                  .toggleDrawer(),
                            ),
                          ),
                          _ShellCaptionButton(
                            icon: FluentIcons.chrome_minimize,
                            isDark: pal.isDark,
                            onPressed: () {
                              if (!_isWidgetTest) {
                                WindowManager.instance.getCurrent()?.minimize();
                              }
                            },
                          ),
                          _ShellCaptionButton(
                            icon: _isMaximized
                                ? FluentIcons.chrome_restore
                                : FluentIcons.checkbox,
                            isDark: pal.isDark,
                            onPressed: _toggleMaximize,
                          ),
                          _ShellCaptionButton(
                            icon: FluentIcons.chrome_close,
                            isDark: pal.isDark,
                            isClose: true,
                            onPressed: () {
                              if (!_isWidgetTest) {
                                WindowManager.instance.getCurrent()?.close();
                              }
                            },
                          ),
                        ],
                      ),
                    ),

                    // Active Page Body with smooth animated transitions
                    // (AI Copilot Drawer is hosted globally in GlobalAiAssistantHost)
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: AppDurations.normal,
                        switchInCurve: AppDurations.curve,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) =>
                            FadeTransition(
                          opacity: animation,
                          child: child,
                        ),
                        child: KeyedSubtree(
                          key: ValueKey((
                            _activeTab,
                            _activeTab == _NavTab.collection
                                ? _activeCollection?.uuid
                                : null,
                          )),
                          child: _buildBody(),
                        ),
                      ),
                    ),

                    // Persistent Global Audio Mini-Player Bar (visible when queue active)
                    const AudioMiniPlayerBar(),
                  ],
                ),
              ),
            ],
          ),

          // ---- Draggable Sidebar Resize Handle ----
          Positioned(
            left: currentPaneWidth - 3,
            top: 0,
            bottom: 0,
            width: 7,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => _hoveringDivider = true),
              onExit: (_) => setState(() => _hoveringDivider = false),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: _onDividerDragStart,
                onHorizontalDragUpdate: _onDividerDragUpdate,
                onHorizontalDragEnd: _onDividerDragEnd,
                onDoubleTap: _togglePane,
                child: Center(
                  child: AnimatedContainer(
                    duration: AppDurations.fast,
                    width: (_hoveringDivider || _draggingDivider) ? 2.5 : 1,
                    color: (_hoveringDivider || _draggingDivider)
                        ? pal.accent.withValues(alpha: 0.72)
                        : Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    return switch (_activeTab) {
      _NavTab.home => HomePage(
          onNavigateToBooks: () => _selectTab(_NavTab.books),
          onNavigateToComics: () => _selectTab(_NavTab.comics),
          onNavigateToVideos: () => _selectTab(_NavTab.videos),
          onNavigateToAudios: () => _selectTab(_NavTab.audios),
          onNavigateToRecent: () => _openRecentTab(RecentPageScope.localRead),
          onNavigateToRecentAdded: () =>
              _openRecentTab(RecentPageScope.recentlyAdded),
          onNavigateToSources: () => _selectTab(_NavTab.sources),
          onOpenItem: _openMediaItem,
          onContinueItem: _continueLocalItem,
          onContinueOnlineItem: _continueOnlineItem,
        ),
      _NavTab.books => MediaLibraryPage(
          mediaType: MediaType.book,
          onGoToSources: () => _selectTab(_NavTab.sources),
          onOpenCollection: _openCollection,
          onOpenOnline: () => _openOnlineDiscover(MediaType.book),
        ),
      _NavTab.comics => MediaLibraryPage(
          mediaType: MediaType.comic,
          onGoToSources: () => _selectTab(_NavTab.sources),
          onOpenCollection: _openCollection,
          onOpenOnline: () => _openOnlineDiscover(MediaType.comic),
        ),
      _NavTab.videos => MediaLibraryPage(
          mediaType: MediaType.video,
          onGoToSources: () => _selectTab(_NavTab.sources),
          onOpenCollection: _openCollection,
          onOpenOnline: () => _openOnlineDiscover(MediaType.video),
        ),
      _NavTab.audios => MediaLibraryPage(
          mediaType: MediaType.audio,
          onGoToSources: () => _selectTab(_NavTab.sources),
          onOpenCollection: _openCollection,
          onOpenOnline: () => _openOnlineDiscover(MediaType.audio),
        ),
      _NavTab.collection => BookCollectionPage(
        collectionUuid: _activeCollection!.uuid,
        initialTitle: _activeCollection!.title,
        onBack: _closeCollection,
        onContinueItem: _continueLocalItem,
      ),
      _NavTab.online => OnlineDiscoverPage(
          initialMediaType: _onlineInitialType,
        ),
      _NavTab.recent => RecentPage(
          initialScope: _recentInitialScope,
          onOpenItem: _openMediaItem,
          onContinueItem: _continueLocalItem,
          onContinueOnlineItem: _continueOnlineItem,
          onGoToHome: () => _selectTab(_NavTab.home),
        ),
      _NavTab.stats => AnnualReportPage(onOpenItem: _openMediaItem),
      _NavTab.downloads => const DownloadCenterPage(),
      _NavTab.sources => const SourcesPage(),
      _NavTab.settings => const SettingsPage(),
    };
  }
}

class _BrandLogoMark extends StatelessWidget {
  const _BrandLogoMark();

  @override
  Widget build(BuildContext context) {
    return const AppBrandIcon(size: 30, withShadow: true);
  }
}

class _CommandPaletteTrigger extends StatefulWidget {
  const _CommandPaletteTrigger({
    required this.placeholder,
    required this.onTap,
  });

  final String placeholder;
  final VoidCallback onTap;

  @override
  State<_CommandPaletteTrigger> createState() => _CommandPaletteTriggerState();
}

class _CommandPaletteTriggerState extends State<_CommandPaletteTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: AppDurations.curve,
          width: 340,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: _hovered ? pal.surface3 : pal.surface2,
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: _hovered ? pal.borderHover : pal.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              Icon(AppIcons.search, size: 15, color: pal.textTertiary),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: pal.textTertiary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                decoration: BoxDecoration(
                  color: pal.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: AppRadii.xsAll,
                ),
                child: Text(
                  'Ctrl K',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textTertiary,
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

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.expanded,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final bg = widget.selected
        ? pal.accentSoft
        : (_hovered
            ? (pal.isDark
                ? Colors.white.withValues(alpha: 0.055)
                : Colors.black.withValues(alpha: 0.045))
            : Colors.transparent);
    final fg = widget.selected
        ? pal.accentText
        : (_hovered ? pal.textPrimary : pal.textSecondary);

    final item = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showLabel = widget.expanded && constraints.maxWidth >= 96;
              return AnimatedContainer(
                duration: AppDurations.fast,
                curve: AppDurations.curve,
                height: 38,
                padding: EdgeInsets.symmetric(horizontal: showLabel ? 12 : 0),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: AppRadii.smAll,
                ),
                child: showLabel
                    ? Row(
                        children: [
                          Icon(
                            widget.selected ? widget.selectedIcon : widget.icon,
                            size: 18,
                            color: fg,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fg,
                                fontSize: 13.5,
                                fontWeight: widget.selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Icon(
                          widget.selected ? widget.selectedIcon : widget.icon,
                          size: 19,
                          color: fg,
                        ),
                      ),
              );
            },
          ),
        ),
      ),
    );

    return widget.expanded ? item : Tooltip(message: widget.label, child: item);
  }
}

class _SidebarCollectionsHeader extends StatefulWidget {
  const _SidebarCollectionsHeader({
    required this.label,
    required this.count,
    required this.expanded,
    required this.tooltip,
    required this.onToggle,
  });

  final String label;
  final int count;
  final bool expanded;
  final String tooltip;
  final VoidCallback onToggle;

  @override
  State<_SidebarCollectionsHeader> createState() =>
      _SidebarCollectionsHeaderState();
}

class _SidebarCollectionsHeaderState extends State<_SidebarCollectionsHeader> {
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
          key: const Key('sidebar_collections_header'),
          onTap: widget.onToggle,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            height: 28,
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hovered
                  ? (pal.isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.035))
                  : Colors.transparent,
              borderRadius: AppRadii.smAll,
            ),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: widget.expanded ? 0.0 : -0.25,
                  duration: AppDurations.fast,
                  curve: AppDurations.curve,
                  child: Icon(
                    AppIcons.chevronDown,
                    size: 12,
                    color: _hovered ? pal.textSecondary : pal.textTertiary,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: _hovered ? pal.textSecondary : pal.textTertiary,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: pal.isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.045),
                    borderRadius: AppRadii.fullAll,
                  ),
                  child: Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textTertiary,
                    ),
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

class _SidebarCollectionTile extends StatefulWidget {
  const _SidebarCollectionTile({
    super.key,
    required this.collectionUuid,
    required this.index,
    required this.totalCount,
    required this.title,
    required this.count,
    required this.dotColor,
    required this.onTap,
    required this.selected,
    this.onMoveToTop,
    this.onMoveUp,
    this.onMoveDown,
  });

  final String collectionUuid;
  final int index;
  final int totalCount;
  final String title;
  final int count;
  final Color dotColor;
  final VoidCallback onTap;
  final bool selected;
  final VoidCallback? onMoveToTop;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  State<_SidebarCollectionTile> createState() => _SidebarCollectionTileState();
}

class _SidebarCollectionTileState extends State<_SidebarCollectionTile> {
  bool _hovered = false;
  final FlyoutController _contextFlyout = FlyoutController();

  @override
  void dispose() {
    _contextFlyout.dispose();
    super.dispose();
  }

  void _showContextMenu(TapDownDetails details) {
    if (widget.totalCount <= 1) return;
    final l10n = AppLocalizations.of(context);
    _contextFlyout.showFlyout<void>(
      position: details.globalPosition,
      builder: (ctx) => MenuFlyout(
        items: [
          if (widget.onMoveToTop != null)
            MenuFlyoutItem(
              leading: const Icon(AppIcons.expandUp, size: 14),
              text: Text(l10n.sidebarCollectionMoveTop),
              onPressed: () {
                Flyout.of(ctx).close();
                widget.onMoveToTop?.call();
              },
            ),
          if (widget.onMoveUp != null)
            MenuFlyoutItem(
              leading: const Icon(AppIcons.arrowUp, size: 14),
              text: Text(l10n.sidebarCollectionMoveUp),
              onPressed: () {
                Flyout.of(ctx).close();
                widget.onMoveUp?.call();
              },
            ),
          if (widget.onMoveDown != null)
            MenuFlyoutItem(
              leading: const Icon(AppIcons.arrowDown, size: 14),
              text: Text(l10n.sidebarCollectionMoveDown),
              onPressed: () {
                Flyout.of(ctx).close();
                widget.onMoveDown?.call();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final l10n = AppLocalizations.of(context);
    final canReorder = widget.totalCount > 1;

    final leadingHandle = SizedBox(
      width: 22,
      height: 34,
      child: Center(
        child: _hovered && canReorder
            ? Icon(
                AppIcons.dragHandle,
                size: 14,
                color: widget.dotColor,
              )
            : Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: widget.dotColor,
                  shape: BoxShape.circle,
                ),
              ),
      ),
    );

    final row = AnimatedContainer(
      duration: AppDurations.fast,
      height: 34,
      padding: const EdgeInsets.only(left: 5, right: 12),
      margin: const EdgeInsets.symmetric(vertical: 1.5),
      decoration: BoxDecoration(
        color: widget.selected
            ? pal.accentSoft
            : _hovered
            ? (pal.isDark
                ? Colors.white.withValues(alpha: 0.055)
                : Colors.black.withValues(alpha: 0.04))
            : Colors.transparent,
        borderRadius: AppRadii.smAll,
      ),
      child: Row(
        children: [
          if (canReorder)
            Tooltip(
              message: l10n.sidebarCollectionDragHint,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: ReorderableDragStartListener(
                  key: Key('sidebar_collection_drag_${widget.collectionUuid}'),
                  index: widget.index,
                  child: leadingHandle,
                ),
              ),
            )
          else
            leadingHandle,
          const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onSecondaryTapDown: _showContextMenu,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: _hovered ? pal.textPrimary : pal.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontSize: 11,
                      color: pal.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return FlyoutTarget(
      controller: _contextFlyout,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: canReorder
            ? ReorderableDelayedDragStartListener(
                index: widget.index,
                child: row,
              )
            : row,
      ),
    );
  }
}

class _ShellCaptionButton extends StatelessWidget {
  const _ShellCaptionButton({
    required this.icon,
    required this.isDark,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final bool isDark;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  Widget build(BuildContext context) {
    final defaultFg =
        isDark ? Colors.white.withValues(alpha: 0.85) : const Color(0xFF37435A);
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final hovered = states.isHovered;
        final pressed = states.isPressed;
        Color bg = Colors.transparent;
        Color fg = defaultFg;
        if (isClose) {
          if (pressed) {
            bg = const Color(0xFFB3261E);
            fg = Colors.white;
          } else if (hovered) {
            bg = const Color(0xFFC42B1C);
            fg = Colors.white;
          }
        } else if (pressed) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.08);
        } else if (hovered) {
          bg = isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05);
        }
        return Container(
          width: 46,
          height: 54,
          color: bg,
          alignment: Alignment.center,
          child: Icon(icon, size: 10, color: fg),
        );
      },
    );
  }
}
