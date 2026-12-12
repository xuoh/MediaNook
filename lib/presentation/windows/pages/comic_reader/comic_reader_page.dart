import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../../../../application/book_reader/bookmarks_provider.dart';
import '../../../../application/book_reader/media_reader_opener.dart';
import '../../../../application/comic_reader/double_page_layout.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/online/online_chapter_cache.dart';
import '../../../../application/online/online_reader_adapters.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/stats/media_activity_tracker.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/natural_sort.dart';
import '../../../../data/parsers/comic_content_provider.dart';
import '../../../../domain/datasources/desktop_host_service.dart';
import '../../../../domain/entities/media_chapter.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../../../domain/entities/reading_progress.dart';
import '../../../../domain/repositories/repositories.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/acrylic_overlay_panel.dart';
import '../../widgets/anchored_list.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/page_jump_dialog.dart';
import '../../widgets/reader_color_picker_flyout.dart';
import '../../widgets/reader_workbench_shell.dart';

/// Multi-tab host so users can open multiple comics simultaneously in top tabs.
class _ComicWorkspaceHost extends ConsumerStatefulWidget {
  const _ComicWorkspaceHost({
    required this.initialEntry,
    required this.initialChapters,
    this.bookmarkPage,
    required this.initialChapterIndex,
  });

  final MediaItemWithProgress initialEntry;
  final List<MediaChapter> initialChapters;
  final int? bookmarkPage;
  final int initialChapterIndex;

  @override
  ConsumerState<_ComicWorkspaceHost> createState() =>
      _ComicWorkspaceHostState();
}

class _ComicWorkspaceHostState extends ConsumerState<_ComicWorkspaceHost> {
  late final List<
      ({
        MediaItemWithProgress entry,
        List<MediaChapter> chapters,
        int initialChapterIndex,
      })> _openTabs = [
    (
      entry: widget.initialEntry,
      chapters: widget.initialChapters,
      initialChapterIndex: widget.initialChapterIndex,
    ),
  ];
  int _activeIndex = 0;

  final FlyoutController _addComicFlyout = FlyoutController();
  final TextEditingController _filterController = TextEditingController();

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void dispose() {
    _addComicFlyout.dispose();
    _filterController.dispose();
    PaintingBinding.instance.imageCache.clear();
    super.dispose();
  }

  Future<void> _openOrActivateComic(MediaItemWithProgress comic) async {
    final existingIdx =
        _openTabs.indexWhere((t) => t.entry.item.uuid == comic.item.uuid);
    if (existingIdx >= 0) {
      setState(() => _activeIndex = existingIdx);
      return;
    }
    final chapters = await ref
        .read(mediaLibraryRepositoryProvider)
        .getChaptersForItem(comic.item.uuid);
    if (!mounted || chapters.isEmpty) return;
    setState(() {
      _openTabs.add(
        (entry: comic, chapters: chapters, initialChapterIndex: 0),
      );
      _activeIndex = _openTabs.length - 1;
    });
  }

  void _closeTabById(String uuid) {
    if (_openTabs.length <= 1) {
      _exitWorkspace();
      return;
    }
    final idx = _openTabs.indexWhere((t) => t.entry.item.uuid == uuid);
    if (idx < 0) return;
    setState(() {
      _openTabs.removeAt(idx);
      if (_activeIndex >= _openTabs.length) {
        _activeIndex = _openTabs.length - 1;
      } else if (_activeIndex > idx) {
        _activeIndex -= 1;
      }
    });
  }

  void _exitWorkspace() {
    if (!_isWidgetTest) {
      final win = WindowManager.instance.getCurrent();
      if (win != null && win.isFullScreen) {
        win.isFullScreen = false;
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _showAddComicFlyout(ReaderWorkbenchPalette palette, bool isZh) {
    _filterController.clear();
    showReaderDropdownFlyout<void>(
      controller: _addComicFlyout,
      placement: FlyoutPlacementMode.bottomLeft,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setFlyoutState) => Consumer(
          builder: (context, ref, _) {
            final allComics =
                ref.watch(libraryItemsProvider(MediaType.comic)).asData?.value ??
                    const <MediaItemWithProgress>[];
            final q = _filterController.text.trim().toLowerCase();
            final filtered = q.isEmpty
                ? allComics
                : allComics
                    .where((c) => c.item.title.toLowerCase().contains(q))
                    .toList();

            return AcrylicOverlayPanel(
              darkOverride: palette.isDark,
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: 300,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        AppLocalizations.of(context).openComicInNewTab,
                        style: TextStyle(
                          color: palette.foreground,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextBox(
                        controller: _filterController,
                        placeholder:
                            AppLocalizations.of(context).filterComics,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: modernInputDecoration(context.palette),
                        onChanged: (_) => setFlyoutState(() {}),
                      ),
                      const SizedBox(height: 8),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: Text(
                              AppLocalizations.of(context).noMatchingComics,
                              style: TextStyle(
                                color: palette.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (context, idx) {
                              final c = filtered[idx];
                              final alreadyOpen = _openTabs.any(
                                (t) => t.entry.item.uuid == c.item.uuid,
                              );
                              return ListTile(
                                leading: Icon(
                                  AppIcons.comic,
                                  size: 15,
                                  color: alreadyOpen
                                      ? palette.accent
                                      : palette.muted,
                                ),
                                title: Text(
                                  c.item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.foreground,
                                    fontSize: 12.5,
                                  ),
                                ),
                                trailing: alreadyOpen
                                    ? Text(
                                        AppLocalizations.of(context).uiOpen,
                                        style: TextStyle(
                                          color: palette.accent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      )
                                    : Icon(
                                        AppIcons.add,
                                        size: 14,
                                        color: palette.muted,
                                      ),
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  _openOrActivateComic(c);
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';
    final tabs = [
      for (final t in _openTabs)
        ReaderTabItem(
          id: t.entry.item.uuid,
          title: t.entry.item.title,
          icon: AppIcons.comic,
        ),
    ];
    final tabConfig = ReaderTabBarConfig(
      tabs: tabs,
      activeTabId: _openTabs[_activeIndex].entry.item.uuid,
      onSelectTab: (uuid) {
        final idx = _openTabs.indexWhere((t) => t.entry.item.uuid == uuid);
        if (idx >= 0) setState(() => _activeIndex = idx);
      },
      onCloseTab: _closeTabById,
      onExitWorkspace: _exitWorkspace,
      onDetachTab: (uuid) => unawaited(() async {
        final launched =
            await ref.read(desktopHostServiceProvider).openDetachedWindow(
                  DetachedWindowLaunchSpec(
                    role: DetachedWindowRole.reader,
                    itemUuid: uuid,
                  ),
                );
        if (!mounted || !launched) return;
        _closeTabById(uuid);
      }()),
      addTabButtonBuilder: (palette) => FlyoutTarget(
        controller: _addComicFlyout,
        child: ReaderToolbarIconButton(
          icon: AppIcons.add,
          iconSize: 13,
          palette: palette,
          tooltip: AppLocalizations.of(context).openComicInNewTab2,
          onPressed: () => _showAddComicFlyout(palette, isZh),
        ),
      ),
    );

    return IndexedStack(
      index: _activeIndex,
      children: [
        for (var i = 0; i < _openTabs.length; i++)
          ComicReaderPage(
            key: ValueKey('comic-tab-${_openTabs[i].entry.item.uuid}'),
            entry: _openTabs[i].entry,
            chapters: _openTabs[i].chapters,
            initialChapterIndex: _openTabs[i].initialChapterIndex,
            bookmarkPage:
                _openTabs[i].entry.item.uuid == widget.initialEntry.item.uuid
                ? widget.bookmarkPage
                : null,
            tabBarConfig: tabConfig,
            isActiveTab: i == _activeIndex,
          ),
      ],
    );
  }
}

/// Unified Sky-Glass Desktop Workbench Comic Reader:
/// - Multi-tab comic support (open new comics in tabs via `+`)
/// - Direct Ribbon toolbar (zero nested gear button) with Mode, Direction, Fit,
///   Cover-Offset & Wide-Spread pills, Set-as-Default, Zoom, Custom Color Picker, Focus, Fullscreen
/// - Auto-hiding Left Chapters, Right Stats, and Modern Floating Progress Pill
class ComicReaderPage extends ConsumerStatefulWidget {
  const ComicReaderPage({
    super.key,
    required this.entry,
    required this.chapters,
    required this.initialChapterIndex,
    this.tabBarConfig,
    this.isActiveTab = true,
    this.onlineDetail,
    this.initialOnlinePageIndex = 0,
    this.bookmarkPage,
    this.initialOnlineScrollFraction = 0.0,
  });

  /// Opens an online comic directly inside the exact same Sky-Glass desktop
  /// [ComicReaderPage] workbench as local CBZ / ZIP / folder / PDF comics.
  factory ComicReaderPage.online({
    Key? key,
    required OnlineWorkDetail detail,
    int initialChapterIndex = 0,
    int initialPageIndex = 0,
    double initialScrollFraction = 0.0,
  }) {
    return ComicReaderPage(
      key: key,
      entry: buildSyntheticOnlineMediaEntry(detail),
      chapters: buildSyntheticOnlineChapters(detail),
      initialChapterIndex: initialChapterIndex,
      onlineDetail: detail,
      initialOnlinePageIndex: initialPageIndex,
      initialOnlineScrollFraction: initialScrollFraction,
    );
  }

  final MediaItemWithProgress entry;
  final List<MediaChapter> chapters;
  final int initialChapterIndex;
  final ReaderTabBarConfig? tabBarConfig;
  final bool isActiveTab;
  final OnlineWorkDetail? onlineDetail;
  final int initialOnlinePageIndex;
  final int? bookmarkPage;
  final double initialOnlineScrollFraction;

  @override
  ConsumerState<ComicReaderPage> createState() => _ComicReaderPageState();
}

enum _ComicInspectorTab { bookmarks, stats }

class _ComicReaderPageState extends ConsumerState<ComicReaderPage>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  final AnchoredListController _webtoonController = AnchoredListController();
  final ScrollController _singlePageScrollController = ScrollController();
  final ScrollController _tocScrollController = ScrollController();
  int _lastSyncedTocChapter = -1;
  bool _leftTocVisible = false;
  final TransformationController _pagedViewerController =
      TransformationController();
  Size _lastPagedViewportSize = Size.zero;
  double? _singlePageScrollTarget;
  int _singlePageScrollToken = 0;

  final FlyoutController _directionFlyout = FlyoutController();
  final FlyoutController _fitFlyout = FlyoutController();
  final FlyoutController _colorThemeFlyout = FlyoutController();
  final FlyoutController _autoScrollFlyout = FlyoutController();

  late final Ticker _autoScrollTicker = createTicker(_onAutoScrollTick);
  bool _autoScrolling = false;
  double _autoScrollSpeedPxPerSec = 70.0;
  Duration _lastAutoScrollElapsed = Duration.zero;

  ComicChapterSession? _session;
  ComicReaderSettings? _perItemSettings;
  MediaItemWithProgress? _nextSiblingVolume;

  int _chapterIndex = 0;
  int _currentPage = 0;
  double _zoom = 1.0;

  bool _loading = true;
  String? _error;
  bool _pinLeftSidebar = false;
  bool _pinRightSidebar = false;
  _ComicInspectorTab _rightTab = _ComicInspectorTab.bookmarks;
  bool _immersiveMode = false;
  bool _isFullscreen = false;

  int _cumulativeReadSeconds = 0;
  Timer? _readingClockTimer;
  Timer? _progressDebounce;

  ReadingProgressRepository? _progressRepo;
  OnlineReadingProgressRepository? _onlineProgressRepo;
  String? _onlineFirstPageCoverUrl;
  ComicReaderSettings _cachedGlobalComicSettings = const ComicReaderSettings();

  bool get _isOnlineMode => widget.onlineDetail != null;
  bool get _isHostedTab => widget.tabBarConfig != null || _isOnlineMode;
  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  ComicReaderSettings get _effectiveSettings =>
      _perItemSettings ?? _cachedGlobalComicSettings;

  MediaActivityTracker? _activityTracker;
  int _activitySessionToken = 0;

  void _syncActivitySession() {
    final tracker = _activityTracker;
    if (tracker == null) return;
    final active = _isHostedTab && widget.isActiveTab && !_loading && _error == null;
    if (active && _activitySessionToken == 0) {
      _activitySessionToken = tracker.startReadingSession(MediaType.comic);
    } else if (!active && _activitySessionToken != 0) {
      tracker.endSession(_activitySessionToken);
      _activitySessionToken = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    if (!_isHostedTab) return;
    _activityTracker = ref.read(mediaActivityTrackerProvider);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _progressRepo =
        _isOnlineMode ? null : ref.read(readingProgressRepositoryProvider);
    _onlineProgressRepo = _isOnlineMode
        ? ref.read(onlineReadingProgressRepositoryProvider)
        : null;
    _cachedGlobalComicSettings =
        ref.read(appSettingsProvider).asData?.value.comicSettings ??
            const ComicReaderSettings();
    _chapterIndex = widget.initialChapterIndex
        .clamp(0, widget.chapters.isEmpty ? 0 : widget.chapters.length - 1);
    _initSession().then((_) {
      if (mounted) _syncActivitySession();
    });
    if (!_isWidgetTest) {
      _readingClockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!mounted || !widget.isActiveTab || _loading || _error != null) {
          return;
        }
        setState(() => _cumulativeReadSeconds += 15);
      });
    }
  }

  @override
  void didUpdateWidget(covariant ComicReaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isHostedTab && oldWidget.isActiveTab && !widget.isActiveTab) {
      _stopAutoScroll();
      _syncActivitySession();
    }
    if (_isHostedTab && !oldWidget.isActiveTab && widget.isActiveTab) {
      _syncActivitySession();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  void _startAutoScroll() {
    if (_effectiveSettings.readingMode != ComicReadingMode.webtoon) return;
    if (_autoScrolling) return;
    _lastAutoScrollElapsed = Duration.zero;
    if (!_autoScrollTicker.isActive) {
      _autoScrollTicker.start();
    }
    if (mounted) setState(() => _autoScrolling = true);
  }

  void _stopAutoScroll() {
    if (_autoScrollTicker.isActive) {
      _autoScrollTicker.stop();
    }
    if (_autoScrolling && mounted) {
      setState(() => _autoScrolling = false);
    } else {
      _autoScrolling = false;
    }
  }

  void _toggleAutoScroll() {
    if (_autoScrolling) {
      _stopAutoScroll();
    } else {
      _startAutoScroll();
    }
  }

  void _onAutoScrollTick(Duration elapsed) {
    if (!mounted ||
        !widget.isActiveTab ||
        _loading ||
        _error != null ||
        _effectiveSettings.readingMode != ComicReadingMode.webtoon) {
      _stopAutoScroll();
      return;
    }
    final dtMicros = (elapsed - _lastAutoScrollElapsed).inMicroseconds;
    _lastAutoScrollElapsed = elapsed;
    final dt = (dtMicros > 0 ? dtMicros / 1e6 : 0.016).clamp(0.001, 0.05);
    final advanced =
        _webtoonController.scrollByContinuous(_autoScrollSpeedPxPerSec * dt);
    if (!advanced) {
      _stopAutoScroll();
    }
  }

  void _nudgeDoublePageSpread() {
    final settings = _effectiveSettings;
    if (settings.readingMode != ComicReadingMode.doublePage) return;
    _updateItemComicSettings(
      settings.copyWith(separateCoverPage: !settings.separateCoverPage),
    );
    _showToast(AppLocalizations.of(context).comicNudgeSpreadToast);
  }

  Future<void> _addBookmark() async {
    final totalPages = _session?.pageCount ?? 0;
    if (totalPages <= 0 || widget.chapters.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final chapter = widget.chapters[_chapterIndex];
    final pageOneBased = _currentPage + 1;
    final bmTitle = widget.chapters.length > 1
        ? chapter.title
        : l10n.pdfPageNumber(pageOneBased);

    await ref.read(bookmarkRepositoryProvider).addBookmark(
          mediaItemUuid: widget.entry.item.uuid,
          chapterUuid: chapter.uuid,
          title: bmTitle,
          excerpt: l10n.pdfPageOfTotal(pageOneBased, totalPages),
          pageIndex: _currentPage.clamp(0, totalPages - 1),
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.readerAddBookmark,
      message: '$bmTitle (P.$pageOneBased)',
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleCurrentBookmark() async {
    final totalPages = _session?.pageCount ?? 0;
    if (totalPages <= 0 || widget.chapters.isEmpty) return;
    final currentChapterUuid = widget.chapters[_chapterIndex].uuid;
    final bookmarks =
        ref.read(bookBookmarksProvider(widget.entry.item.uuid)).asData?.value ??
            const <BookBookmark>[];
    final existing = bookmarks
        .where(
          (bm) =>
              bm.pageIndex == _currentPage &&
              (bm.chapterUuid == null || bm.chapterUuid == currentChapterUuid),
        )
        .firstOrNull;
    if (existing != null) {
      await ref
          .read(bookmarkRepositoryProvider)
          .softDeleteBookmark(existing.uuid);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: l10n.deleteBookmark,
        message: '${existing.title} (P.${existing.pageIndex + 1})',
        severity: ModernToastSeverity.info,
        duration: const Duration(seconds: 2),
      );
    } else {
      await _addBookmark();
    }
  }

  Future<void> _jumpToBookmark(BookBookmark bm) async {
    var targetChapterIdx = bm.chapterUuid == null
        ? _chapterIndex
        : widget.chapters.indexWhere((c) => c.uuid == bm.chapterUuid);
    // Resilient fallback for online chapters (`online-ch::<idx>::<url>`) if
    // chapter indices shifted after new chapters were released.
    if (targetChapterIdx < 0 &&
        bm.chapterUuid != null &&
        bm.chapterUuid!.startsWith('online-ch::')) {
      final parts = bm.chapterUuid!.split('::');
      if (parts.length >= 3) {
        final chapterUrl = parts.sublist(2).join('::');
        targetChapterIdx =
            widget.chapters.indexWhere((c) => c.relativePath == chapterUrl);
      }
    }
    if (targetChapterIdx >= 0 && targetChapterIdx != _chapterIndex) {
      await _loadChapter(targetChapterIdx, initialPage: bm.pageIndex);
    } else {
      _jumpToPage(bm.pageIndex);
    }
  }

  void _showAutoScrollSpeedFlyout(ReaderWorkbenchPalette palette) {
    final l10n = AppLocalizations.of(context);
    showReaderDropdownFlyout<void>(
      controller: _autoScrollFlyout,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setFlyoutState) => AcrylicOverlayPanel(
          darkOverride: palette.isDark,
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: 248,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      l10n.autoScrollSpeedTitle,
                      style: TextStyle(
                        color: palette.foreground,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_autoScrollSpeedPxPerSec.round()} px/s',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Slider(
                  value: _autoScrollSpeedPxPerSec.clamp(20.0, 260.0),
                  min: 20.0,
                  max: 260.0,
                  divisions: 24,
                  onChanged: (v) {
                    setState(() => _autoScrollSpeedPxPerSec = v);
                    setFlyoutState(() {});
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in [
                      (label: l10n.autoScrollSlow, speed: 35.0),
                      (label: l10n.autoScrollMedium, speed: 70.0),
                      (label: l10n.autoScrollFast, speed: 120.0),
                      (label: l10n.autoScrollTurbo, speed: 200.0),
                    ])
                      GestureDetector(
                        onTap: () {
                          setState(
                            () => _autoScrollSpeedPxPerSec = preset.speed,
                          );
                          setFlyoutState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: (_autoScrollSpeedPxPerSec - preset.speed)
                                        .abs() <
                                    5
                                ? palette.activeItemBg
                                : palette.statsCardBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: (_autoScrollSpeedPxPerSec - preset.speed)
                                          .abs() <
                                      5
                                  ? palette.accent
                                  : palette.border,
                            ),
                          ),
                          child: Text(
                            preset.label,
                            style: TextStyle(
                              color: (_autoScrollSpeedPxPerSec - preset.speed)
                                          .abs() <
                                      5
                                  ? palette.accent
                                  : palette.foreground,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _initSession() async {
    if (!_isWidgetTest) {
      _isFullscreen =
          WindowManager.instance.getCurrent()?.isFullScreen ?? false;
    }
    final globalDefault = _cachedGlobalComicSettings;

    if (_isOnlineMode) {
      _perItemSettings = globalDefault;
      await _loadChapter(
        _chapterIndex,
        initialPage: widget.initialOnlinePageIndex,
      );
      return;
    }

    final savedProgress =
        await _progressRepo?.getProgress(widget.entry.item.uuid);

    var restoredPrefs = globalDefault;
    var targetPage = 0;
    if (savedProgress != null) {
      if (savedProgress.locatorJson != null &&
          savedProgress.locatorJson!.isNotEmpty) {
        try {
          final map =
              jsonDecode(savedProgress.locatorJson!) as Map<String, dynamic>;
          final prefsMap = map['comicPrefs'];
          if (prefsMap is Map<String, dynamic>) {
            restoredPrefs = ComicReaderSettings.fromJson(prefsMap);
          }
          _cumulativeReadSeconds =
              ((map['readSeconds'] as num?)?.toInt() ?? 0).clamp(0, 99999999);
        } catch (_) {}
      }
      if (widget.chapters.isNotEmpty &&
          savedProgress.chapterUuid == widget.chapters[_chapterIndex].uuid) {
        targetPage = savedProgress.pageIndex;
      }
    }
    _perItemSettings = restoredPrefs;

    unawaited(_resolveNextSiblingVolume());
    await _loadChapter(
      _chapterIndex,
      initialPage: widget.bookmarkPage ?? targetPage,
    );
  }

  Future<void> _resolveNextSiblingVolume() async {
    if (widget.chapters.length > 1) return;
    try {
      final allComics = await ref
          .read(mediaLibraryRepositoryProvider)
          .watchItemsByType(MediaType.comic)
          .first;
      if (!mounted) return;
      final myItem = widget.entry.item;
      final myParent =
          p.posix.dirname(myItem.relativePath.replaceAll('\\', '/'));

      final siblings = sortedNaturally(
        allComics.where((e) {
          if (e.item.sourceUuid != myItem.sourceUuid) return false;
          final parent =
              p.posix.dirname(e.item.relativePath.replaceAll('\\', '/'));
          return parent.toLowerCase() == myParent.toLowerCase();
        }),
        (e) => e.item.title,
      );

      final myIdx = siblings.indexWhere((e) => e.item.uuid == myItem.uuid);
      if (myIdx >= 0 && myIdx + 1 < siblings.length) {
        setState(() {
          _nextSiblingVolume = siblings[myIdx + 1];
        });
      }
    } catch (_) {}
  }

  Future<void> _openNextSiblingVolume() async {
    final nextVol = _nextSiblingVolume;
    if (nextVol == null) return;
    final outerNav = Navigator.of(context);
    await _persistProgressNow();
    final chapters = await ref
        .read(mediaLibraryRepositoryProvider)
        .getChaptersForItem(nextVol.item.uuid);
    await ref
        .read(mediaLibraryRepositoryProvider)
        .touchLastOpened(nextVol.item.uuid, DateTime.now().toUtc());
    if (!mounted || chapters.isEmpty) return;

    await outerNav.pushReplacement(
      FluentPageRoute<void>(
        builder: (_) => ComicReaderPage(
          entry: nextVol,
          chapters: chapters,
          initialChapterIndex: 0,
        ),
      ),
    );
  }

  Future<void> _loadChapter(int index, {int initialPage = 0}) async {
    _stopAutoScroll();
    if (widget.chapters.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'No chapters found';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _chapterIndex = index;
      _zoom = 1.0;
    });
    _pagedViewerController.value = Matrix4.identity();

    final oldSession = _session;
    _session = null;
    await oldSession?.close();

    try {
      final ComicChapterSession session;
      if (_isOnlineMode) {
        final detail = widget.onlineDetail!;
        final onlineChapter = detail.chapters[index];
        final proxy = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings
            .httpProxy;
        final cache = ref.read(onlineChapterCacheProvider);
        final pages = await cache.getOrFetchComicChapter(
          source: detail.source,
          chapter: onlineChapter,
          httpProxy: proxy,
        );
        if (!mounted) return;
        if (pages.imageUrls.isEmpty) {
          setState(() {
            _loading = false;
            _error = AppLocalizations.of(context).odComicEmptyImages;
          });
          return;
        }
        _onlineFirstPageCoverUrl = pages.imageUrls.first;
        final mergedHeaders = <String, String>{
          'Referer': onlineChapter.url,
          ...detail.source.headers,
          ...pages.headers,
        };
        session = ComicChapterSession.custom(
          pageNames: [
            for (var i = 0; i < pages.imageUrls.length; i++) 'P.${i + 1}',
          ],
          sourceRoot: detail.source.normalizedBaseUrl,
          pageLoader: (pageIdx) async {
            final imgUrl = pages.imageUrls[pageIdx];
            final bytes = await cache.getOrFetchComicImage(
              url: imgUrl,
              offlineOnly: detail.isOffline,
              headers: mergedHeaders,
              httpProxy: proxy,
            );
            if (bytes == null || bytes.isEmpty) {
              throw StateError('Failed to load image #${pageIdx + 1}');
            }
            return bytes;
          },
        );

        // Silently warm up next chapter's page list + opening 3 images.
        final nextIdx = index + 1;
        if (nextIdx < detail.chapters.length) {
          final nextCh = detail.chapters[nextIdx];
          unawaited(
            cache.prefetchComicChapter(
              source: detail.source,
              chapter: nextCh,
              httpProxy: proxy,
              warmOpeningImages: 3,
            ),
          );
        }
      } else {
        final ch = widget.chapters[index];
        final isSelfLooseVolume =
            widget.entry.item.subType == MediaSubType.comicSeries &&
                ch.containerType == ChapterContainerType.folder &&
                ch.relativePath == widget.entry.item.relativePath;

        session = await ref.read(mediaReaderOpenerProvider).openComicChapter(
              sourceRoot: widget.entry.sourceRootPath,
              chapter: ch,
              excludeArtwork: isSelfLooseVolume,
            );
      }
      if (!mounted) {
        await session.close();
        return;
      }

      final clampedPage = session.pageCount == 0
          ? 0
          : initialPage.clamp(0, session.pageCount - 1);

      setState(() {
        _session = session;
        _currentPage = clampedPage;
        _loading = false;
      });
      _resetSinglePageScroll();

      _prefetchAndProbe(clampedPage);
      _scheduleSaveProgress();
      if (widget.isActiveTab) {
        _focusNode.requestFocus();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _prefetchAndProbe(int page) async {
    final session = _session;
    if (session == null) return;
    session.prefetchAround(page, radius: 3);
    final beforeWide = session.getCachedDimensions(page)?.isWideSpread;
    await session.ensurePageDimensions(page);
    if (page + 1 < session.pageCount) {
      await session.ensurePageDimensions(page + 1);
    }
    final afterWide = session.getCachedDimensions(page)?.isWideSpread;
    if (mounted && beforeWide != afterWide) {
      setState(() {});
    }
  }

  void _onWebtoonTopIndexChanged(int topPage) {
    final session = _session;
    if (session == null || session.pageCount == 0) return;
    final clamped = topPage.clamp(0, session.pageCount - 1);
    if (clamped != _currentPage) {
      setState(() => _currentPage = clamped);
      _prefetchAndProbe(clamped);
      final frac = session.pageCount <= 1
          ? 1.0
          : (clamped / (session.pageCount - 1)).clamp(0.0, 1.0);
      _scheduleSaveProgress(scrollFraction: frac);
    }
  }

  void _scheduleSaveProgress({double scrollFraction = 0.0}) {
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(milliseconds: 350), () {
      _persistProgressNow(scrollFraction: scrollFraction);
    });
  }

  Future<void> _persistProgressNow({double scrollFraction = 0.0}) async {
    final session = _session;
    if (session == null || widget.chapters.isEmpty) return;
    final chapter = widget.chapters[_chapterIndex];
    final totalChapters = widget.chapters.length;
    final pageRatio = session.pageCount <= 1
        ? 1.0
        : (_currentPage / (session.pageCount - 1)).clamp(0.0, 1.0);
    final overallRatio = totalChapters <= 1
        ? pageRatio
        : ((_chapterIndex + pageRatio) / totalChapters).clamp(0.0, 1.0);
    final locatorStr = jsonEncode({
      'comicPrefs': _effectiveSettings.toJson(),
      if (_cumulativeReadSeconds > 0) 'readSeconds': _cumulativeReadSeconds,
    });

    if (_isOnlineMode) {
      final detail = widget.onlineDetail!;
      final onlineRepo = _onlineProgressRepo;
      if (onlineRepo == null || detail.chapters.isEmpty) return;
      final idx = _chapterIndex.clamp(0, detail.chapters.length - 1);
      final onlineCh = detail.chapters[idx];
      final effectiveCover =
          (detail.coverUrl != null && detail.coverUrl!.trim().isNotEmpty)
              ? detail.coverUrl
              : _onlineFirstPageCoverUrl;
      try {
        await onlineRepo.saveProgress(
          sourceUuid: detail.source.uuid,
          workKey: detail.detailUrl,
          mediaType: MediaType.comic,
          workTitle: detail.title,
          coverUrl: effectiveCover,
          author: detail.author,
          chapterKey: onlineCh.url,
          chapterTitle: onlineCh.title,
          chapterIndex: detail.originalIndex(idx),
          pageIndex: _currentPage,
          totalPages: session.pageCount,
          scrollFraction: scrollFraction,
          progressRatio: detail.isOffline
              ? (detail.originalIndex(idx) + pageRatio) / detail.totalChapters
              : overallRatio,
          locatorJson: locatorStr,
        );
      } catch (_) {}
      return;
    }

    final repo = _progressRepo;
    if (repo == null) return;
    await repo.saveProgress(
      mediaItemUuid: widget.entry.item.uuid,
      chapterUuid: chapter.uuid,
      pageIndex: _currentPage,
      totalPages: session.pageCount,
      scrollFraction: scrollFraction,
      progressRatio: overallRatio,
      locatorJson: locatorStr,
    );
  }

  List<ComicSpread> _buildDoubleSpreads(ComicReaderSettings settings) {
    final session = _session;
    if (session == null) return const [];
    return ComicSpreadLayout.buildSpreads(
      pageCount: session.pageCount,
      separateCoverPage: settings.separateCoverPage,
      autoSingleWideSpread: settings.autoSingleWideSpread,
      isRtl: settings.direction == ComicReadingDirection.rtl,
      isWidePage: (idx) =>
          session.getCachedDimensions(idx)?.isWideSpread ?? false,
    );
  }

  bool _isOnFinalView(ComicReaderSettings settings) {
    final session = _session;
    if (session == null || session.pageCount == 0) return false;
    if (settings.readingMode == ComicReadingMode.doublePage) {
      final spreads = _buildDoubleSpreads(settings);
      if (spreads.isEmpty) return false;
      final idx =
          ComicSpreadLayout.findSpreadIndexForPage(spreads, _currentPage);
      return idx >= spreads.length - 1;
    }
    return _currentPage >= session.pageCount - 1;
  }

  void _goNext(ComicReaderSettings settings) {
    final session = _session;
    if (session == null || session.pageCount == 0) return;

    if (settings.readingMode == ComicReadingMode.webtoon) {
      if (_webtoonController.isAtEnd) {
        _advanceAtEndOfChapter();
      } else {
        _webtoonController.scrollByViewport(0.82);
      }
      return;
    }

    if (settings.readingMode == ComicReadingMode.doublePage) {
      final spreads = _buildDoubleSpreads(settings);
      final curSpreadIdx =
          ComicSpreadLayout.findSpreadIndexForPage(spreads, _currentPage);
      if (curSpreadIdx + 1 < spreads.length) {
        _jumpToPage(spreads[curSpreadIdx + 1].primaryPageIndex);
      } else {
        _advanceAtEndOfChapter();
      }
      return;
    }

    if (_currentPage + 1 < session.pageCount) {
      _jumpToPage(_currentPage + 1);
    } else {
      _advanceAtEndOfChapter();
    }
  }

  void _goPrevious(ComicReaderSettings settings) {
    final session = _session;
    if (session == null || session.pageCount == 0) return;

    if (settings.readingMode == ComicReadingMode.webtoon) {
      if (_webtoonController.isAtStart) {
        _goPrevChapter(jumpToEnd: true);
      } else {
        _webtoonController.scrollByViewport(-0.82);
      }
      return;
    }

    if (settings.readingMode == ComicReadingMode.doublePage) {
      final spreads = _buildDoubleSpreads(settings);
      final curSpreadIdx =
          ComicSpreadLayout.findSpreadIndexForPage(spreads, _currentPage);
      if (curSpreadIdx > 0) {
        _jumpToPage(spreads[curSpreadIdx - 1].primaryPageIndex);
      } else {
        _goPrevChapter(jumpToEnd: true);
      }
      return;
    }

    if (_currentPage > 0) {
      _jumpToPage(_currentPage - 1);
    } else {
      _goPrevChapter(jumpToEnd: true);
    }
  }

  void _setZoom(double nextZoom) {
    final clamped = nextZoom.clamp(0.5, 3.5);
    if ((clamped - _zoom).abs() < 0.0001) return;
    setState(() => _zoom = clamped);
    _syncPagedViewerTransform();
  }

  void _syncPagedViewerTransform() {
    if ((_zoom - 1.0).abs() < 0.001 || _lastPagedViewportSize.isEmpty) {
      _pagedViewerController.value = Matrix4.identity();
      return;
    }
    final dx = (1.0 - _zoom) * _lastPagedViewportSize.width * 0.5;
    final dy = (1.0 - _zoom) * _lastPagedViewportSize.height * 0.5;
    _pagedViewerController.value = Matrix4.diagonal3Values(_zoom, _zoom, 1.0)
      ..setTranslationRaw(dx, dy, 0.0);
  }

  void _resetSinglePageScroll() {
    _singlePageScrollTarget = null;
    _singlePageScrollToken++;
    if (_singlePageScrollController.hasClients) {
      _singlePageScrollController.jumpTo(0);
    }
    _syncPagedViewerTransform();
  }

  void _jumpToPage(int page, {bool syncWebtoonAnchor = true}) {
    final session = _session;
    if (session == null || session.pageCount == 0) return;
    final clamped = page.clamp(0, session.pageCount - 1);
    setState(() => _currentPage = clamped);
    _resetSinglePageScroll();
    if (syncWebtoonAnchor &&
        _effectiveSettings.readingMode == ComicReadingMode.webtoon) {
      _webtoonController.jumpTo(clamped);
    }
    _prefetchAndProbe(clamped);
    _scheduleSaveProgress();
  }

  Future<void> _advanceAtEndOfChapter() async {
    if (_chapterIndex + 1 < widget.chapters.length) {
      await _goNextChapter();
    } else if (_nextSiblingVolume != null) {
      await _openNextSiblingVolume();
    } else {
      _showToast(AppLocalizations.of(context).readerLastChapterHint);
    }
  }

  Future<void> _goNextChapter() async {
    if (_chapterIndex + 1 < widget.chapters.length) {
      await _persistProgressNow();
      await _loadChapter(_chapterIndex + 1, initialPage: 0);
    } else {
      _showToast(AppLocalizations.of(context).readerLastChapterHint);
    }
  }

  Future<void> _goPrevChapter({bool jumpToEnd = false}) async {
    if (_chapterIndex > 0) {
      await _persistProgressNow();
      await _loadChapter(
        _chapterIndex - 1,
        initialPage: jumpToEnd ? 999999 : 0,
      );
    } else {
      _showToast(AppLocalizations.of(context).readerFirstChapterHint);
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    showModernToast(
      context,
      title: message,
      severity: ModernToastSeverity.info,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    if (!_isWidgetTest) {
      final win = WindowManager.instance.getCurrent();
      if (win != null) win.isFullScreen = next;
    }
    if (mounted) setState(() => _isFullscreen = next);
  }

  Future<void> _closeCurrentOrExit() async {
    if (_isFullscreen) {
      if (!_isWidgetTest) {
        final win = WindowManager.instance.getCurrent();
        if (win != null) win.isFullScreen = false;
      }
      if (mounted) setState(() => _isFullscreen = false);
      return;
    }
    await _persistProgressNow();
    if (!mounted) return;
    if (widget.tabBarConfig != null) {
      widget.tabBarConfig!.onCloseTab(widget.entry.item.uuid);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _scrollSinglePageBy(double delta, {required Duration duration}) {
    if (!_singlePageScrollController.hasClients) return;
    final pos = _singlePageScrollController.position;
    final base = _singlePageScrollTarget ?? pos.pixels;
    final target =
        (base + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _singlePageScrollTarget = target;
    final token = ++_singlePageScrollToken;
    _singlePageScrollController
        .animateTo(
          target,
          duration: duration,
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
      if (_singlePageScrollToken == token) {
        _singlePageScrollTarget = null;
      }
    });
  }

  void _scrollVerticalStep(
    ComicReaderSettings settings, {
    required bool forward,
    required bool isPageStep,
    required bool isRepeat,
  }) {
    if (settings.readingMode == ComicReadingMode.webtoon) {
      if (forward) {
        if (_webtoonController.isAtEnd) {
          if (!isRepeat) _advanceAtEndOfChapter();
        } else if (isPageStep) {
          _webtoonController.scrollByViewport(
            0.82,
            duration: const Duration(milliseconds: 200),
          );
        } else {
          _webtoonController.scrollBy(
            isRepeat ? 140.0 : 180.0,
            duration: Duration(milliseconds: isRepeat ? 90 : 150),
          );
        }
      } else {
        if (_webtoonController.isAtStart) {
          if (!isRepeat) _goPrevChapter(jumpToEnd: true);
        } else if (isPageStep) {
          _webtoonController.scrollByViewport(
            -0.82,
            duration: const Duration(milliseconds: 200),
          );
        } else {
          _webtoonController.scrollBy(
            isRepeat ? -140.0 : -180.0,
            duration: Duration(milliseconds: isRepeat ? 90 : 150),
          );
        }
      }
      return;
    }

    // In single-page fitWidth / original mode, scroll tall pages vertically
    // first, and only turn to the next/previous page once at the edge.
    if (settings.readingMode == ComicReadingMode.singlePage &&
        (settings.fitMode == ComicFitMode.fitWidth ||
            settings.fitMode == ComicFitMode.original) &&
        _singlePageScrollController.hasClients) {
      final pos = _singlePageScrollController.position;
      if (pos.maxScrollExtent > 4) {
        final effectivePos = _singlePageScrollTarget ?? pos.pixels;
        if (forward && effectivePos < pos.maxScrollExtent - 4) {
          final delta = isPageStep
              ? pos.viewportDimension * 0.82
              : (isRepeat ? 140.0 : 180.0);
          _scrollSinglePageBy(
            delta,
            duration: Duration(
              milliseconds: isPageStep ? 200 : (isRepeat ? 90 : 150),
            ),
          );
          return;
        }
        if (!forward && effectivePos > pos.minScrollExtent + 4) {
          final delta = isPageStep
              ? -(pos.viewportDimension * 0.82)
              : -(isRepeat ? 140.0 : 180.0);
          _scrollSinglePageBy(
            delta,
            duration: Duration(
              milliseconds: isPageStep ? 200 : (isRepeat ? 90 : 150),
            ),
          );
          return;
        }
        if (isRepeat) return;
      }
    }

    if (forward) {
      _goNext(settings);
    } else {
      _goPrevious(settings);
    }
  }

  bool _isEditableTextFocused() {
    final primaryCtx = FocusManager.instance.primaryFocus?.context;
    if (primaryCtx == null) return false;
    return primaryCtx.widget is EditableText ||
        primaryCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !widget.isActiveTab) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (_directionFlyout.isOpen ||
        _fitFlyout.isOpen ||
        _colorThemeFlyout.isOpen ||
        _autoScrollFlyout.isOpen) {
      return false;
    }
    if (_isEditableTextFocused()) return false;

    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) {
      return false;
    }
    if (HardwareKeyboard.instance.isAltPressed) {
      return false;
    }

    final settings = _effectiveSettings;
    final isRtl = settings.direction == ComicReadingDirection.rtl &&
        settings.readingMode != ComicReadingMode.webtoon;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      if (isRepeat) return true;
      if (_immersiveMode) {
        setState(() => _immersiveMode = false);
      } else {
        _closeCurrentOrExit();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.f11) {
      if (isRepeat) return true;
      _toggleFullscreen();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      isRtl ? _goPrevious(settings) : _goNext(settings);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      isRtl ? _goNext(settings) : _goPrevious(settings);
      return true;
    }
    if (key == LogicalKeyboardKey.space) {
      final keys = HardwareKeyboard.instance.logicalKeysPressed;
      final shiftHeld = keys.contains(LogicalKeyboardKey.shiftLeft) ||
          keys.contains(LogicalKeyboardKey.shiftRight);
      _scrollVerticalStep(
        settings,
        forward: !shiftHeld,
        isPageStep: true,
        isRepeat: isRepeat,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.pageDown) {
      _scrollVerticalStep(
        settings,
        forward: true,
        isPageStep: true,
        isRepeat: isRepeat,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      _scrollVerticalStep(
        settings,
        forward: false,
        isPageStep: true,
        isRepeat: isRepeat,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _scrollVerticalStep(
        settings,
        forward: true,
        isPageStep: false,
        isRepeat: isRepeat,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _scrollVerticalStep(
        settings,
        forward: false,
        isPageStep: false,
        isRepeat: isRepeat,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      _setZoom(_zoom + 0.15);
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _setZoom(_zoom - 0.15);
      return true;
    }
    if (key == LogicalKeyboardKey.digit0) {
      _setZoom(1.0);
      return true;
    }
    if (key == LogicalKeyboardKey.keyA &&
        !isRepeat &&
        settings.readingMode == ComicReadingMode.webtoon) {
      _toggleAutoScroll();
      return true;
    }
    if (key == LogicalKeyboardKey.keyO &&
        !isRepeat &&
        settings.readingMode == ComicReadingMode.doublePage) {
      _nudgeDoublePageSpread();
      return true;
    }
    if (key == LogicalKeyboardKey.keyB && !isRepeat) {
      _toggleCurrentBookmark();
      return true;
    }
    return false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!widget.isActiveTab || event is! PointerScrollEvent) return;
    final ctrlHeld = HardwareKeyboard.instance.isControlPressed;

    if (ctrlHeld) {
      if (event.scrollDelta.dy == 0) return;
      final delta = event.scrollDelta.dy < 0 ? 0.12 : -0.12;
      _setZoom(_zoom + delta);
      return;
    }

    final settings = _effectiveSettings;
    if (settings.readingMode == ComicReadingMode.webtoon) {
      if (_autoScrolling) _stopAutoScroll();
      return;
    }
    if (settings.readingMode == ComicReadingMode.singlePage &&
        (settings.fitMode == ComicFitMode.fitWidth ||
            settings.fitMode == ComicFitMode.original) &&
        _singlePageScrollController.hasClients) {
      final pos = _singlePageScrollController.position;
      if (pos.maxScrollExtent > 4) {
        final down = event.scrollDelta.dy > 0;
        if ((down && pos.pixels < pos.maxScrollExtent - 4) ||
            (!down && pos.pixels > pos.minScrollExtent + 4)) {
          return;
        }
      }
    }
    if (event.scrollDelta.dy > 0) {
      _goNext(settings);
    } else if (event.scrollDelta.dy < 0) {
      _goPrevious(settings);
    }
  }

  void _updateItemComicSettings(ComicReaderSettings next) {
    if (next.readingMode != ComicReadingMode.webtoon && _autoScrolling) {
      _stopAutoScroll();
    }
    setState(() {
      _perItemSettings = next;
    });
    _scheduleSaveProgress();
  }

  void _showDirectionFlyout(ReaderWorkbenchPalette palette) {
    final l10n = AppLocalizations.of(context);
    showReaderDropdownFlyout<void>(
      controller: _directionFlyout,
      builder: (ctx) => AcrylicOverlayPanel(
        darkOverride: palette.isDark,
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 190,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in [
                (dir: ComicReadingDirection.rtl, label: l10n.readerDirectionRtl),
                (dir: ComicReadingDirection.ltr, label: l10n.readerDirectionLtr),
              ])
                ListTile.selectable(
                  selected: _effectiveSettings.direction == item.dir,
                  title: Text(
                    item.label,
                    style: TextStyle(color: palette.foreground, fontSize: 12.5),
                  ),
                  onPressed: () {
                    _updateItemComicSettings(
                      _effectiveSettings.copyWith(direction: item.dir),
                    );
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFitFlyout(ReaderWorkbenchPalette palette) {
    final l10n = AppLocalizations.of(context);
    showReaderDropdownFlyout<void>(
      controller: _fitFlyout,
      builder: (ctx) => AcrylicOverlayPanel(
        darkOverride: palette.isDark,
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 180,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in [
                (fit: ComicFitMode.contain, label: l10n.readerFitContain),
                (fit: ComicFitMode.fitWidth, label: l10n.readerFitWidth),
                (fit: ComicFitMode.fitHeight, label: l10n.readerFitHeight),
                (fit: ComicFitMode.original, label: l10n.readerFitOriginal),
              ])
                ListTile.selectable(
                  selected: _effectiveSettings.fitMode == item.fit,
                  title: Text(
                    item.label,
                    style: TextStyle(color: palette.foreground, fontSize: 12.5),
                  ),
                  onPressed: () {
                    _updateItemComicSettings(
                      _effectiveSettings.copyWith(fitMode: item.fit),
                    );
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_activitySessionToken != 0) {
      _activityTracker?.endSession(_activitySessionToken);
      _activitySessionToken = 0;
    }
    if (_isHostedTab) {
      HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
      _readingClockTimer?.cancel();
      _progressDebounce?.cancel();
      _persistProgressNow();
      _session?.close();
    }
    _autoScrollTicker.dispose();
    _autoScrollFlyout.dispose();
    _directionFlyout.dispose();
    _fitFlyout.dispose();
    _colorThemeFlyout.dispose();
    _singlePageScrollController.dispose();
    _tocScrollController.dispose();
    _pagedViewerController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isHostedTab) {
      return _ComicWorkspaceHost(
        initialEntry: widget.entry,
        initialChapters: widget.chapters,
        bookmarkPage: widget.bookmarkPage,
        initialChapterIndex: widget.initialChapterIndex,
      );
    }

    final l10n = AppLocalizations.of(context);
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';

    final appSettings =
        ref.watch(appSettingsProvider).asData?.value ?? const AppSettings();
    _cachedGlobalComicSettings = appSettings.comicSettings;
    final reflowThemeSettings = appSettings.reflowSettings;
    final palette = ReaderWorkbenchPalette.fromSettings(reflowThemeSettings);

    final settings = _effectiveSettings;
    final totalPages = _session?.pageCount ?? 0;
    // Bookmarks (chapter + page markers) work identically for BOTH local and
    // online comics, keyed by `widget.entry.item.uuid` (distinct from online-only Favorites).
    final bookmarks =
        ref.watch(bookBookmarksProvider(widget.entry.item.uuid)).asData?.value ??
            const <BookBookmark>[];
    final currentChapterUuid =
        widget.chapters.isNotEmpty ? widget.chapters[_chapterIndex].uuid : null;
    final hasCurrentPageBookmark = bookmarks.any(
      (bm) =>
          bm.pageIndex == _currentPage &&
          (bm.chapterUuid == null || bm.chapterUuid == currentChapterUuid),
    );
    final effectiveTabBarConfig = widget.tabBarConfig ??
        (_isOnlineMode
            ? ReaderTabBarConfig(
                tabs: [
                  ReaderTabItem(
                    id: widget.entry.item.uuid,
                    title: widget.entry.item.title,
                    icon: AppIcons.globe,
                  ),
                ],
                activeTabId: widget.entry.item.uuid,
                onSelectTab: (_) {},
                onCloseTab: (_) => _closeCurrentOrExit(),
                onExitWorkspace: _closeCurrentOrExit,
              )
            : null);
    final hasNextContinuation =
        _chapterIndex + 1 < widget.chapters.length || _nextSiblingVolume != null;
    final showPagedEndPrompt = !_loading &&
        _error == null &&
        settings.readingMode != ComicReadingMode.webtoon &&
        hasNextContinuation &&
        _isOnFinalView(settings);

    final totalChapters = widget.chapters.length;
    final pageRatio = totalPages <= 1
        ? 1.0
        : (_currentPage / (totalPages - 1)).clamp(0.0, 1.0);
    final overallRatio = totalChapters <= 1
        ? pageRatio
        : ((_chapterIndex + pageRatio) / totalChapters).clamp(0.0, 1.0);
    final pctText = '${(overallRatio * 100).toStringAsFixed(1)}%';

    return Focus(
      focusNode: _focusNode,
      autofocus: widget.isActiveTab,
      child: ReaderWorkbenchShell(
          palette: palette,
          documentTitle: widget.entry.item.title,
          tabBarConfig: effectiveTabBarConfig,
          onExitReader: _closeCurrentOrExit,
          immersiveMode: _immersiveMode,
          onExitImmersiveMode: () => setState(() => _immersiveMode = false),
          isFullscreen: _isFullscreen,
          onToggleFullscreen: _toggleFullscreen,
          autoHidePanels: reflowThemeSettings.autoHidePanels,
          pinLeftSidebar: _pinLeftSidebar,
          pinRightSidebar: _pinRightSidebar,
          onUnpinLeftSidebar: () => setState(() => _pinLeftSidebar = false),
          onUnpinRightSidebar: () => setState(() => _pinRightSidebar = false),
          onLeftSidebarVisibilityChanged: (visible) {
            _leftTocVisible = visible;
            if (visible) {
              _lastSyncedTocChapter = -1;
              if (mounted) setState(() {});
            }
          },
          showFloatingAudio: widget.isActiveTab,
          ribbonLeading: [
            ReaderToolbarIconButton(
              icon: AppIcons.back,
              palette: palette,
              tooltip: l10n.readerPrevChapter,
              onPressed: _chapterIndex > 0 ? _goPrevChapter : null,
            ),
            ReaderToolbarIconButton(
              icon: AppIcons.forward,
              palette: palette,
              tooltip: l10n.readerNextChapter,
              onPressed: _chapterIndex + 1 < widget.chapters.length
                  ? _goNextChapter
                  : null,
            ),
            ReaderToolbarIconButton(
              key: const Key('comic_toolbar_bookmark_btn'),
              icon: hasCurrentPageBookmark
                  ? AppIcons.bookmarkFilled
                  : AppIcons.bookmark,
              palette: palette,
              active: hasCurrentPageBookmark,
              tooltip: hasCurrentPageBookmark
                  ? l10n.deleteBookmark
                  : l10n.readerAddBookmark,
              onPressed: _loading || totalPages == 0
                  ? null
                  : _toggleCurrentBookmark,
            ),
            ReaderRibbonDivider(palette: palette),
            ReaderToolbarIconButton(
              icon: AppIcons.panelLeft,
              palette: palette,
              active: _pinLeftSidebar,
              tooltip: AppLocalizations.of(context).pinAutoHideChapters,
              onPressed: () =>
                  setState(() => _pinLeftSidebar = !_pinLeftSidebar),
            ),
            ReaderToolbarIconButton(
              icon: AppIcons.panelRight,
              palette: palette,
              active: _pinRightSidebar,
              tooltip: AppLocalizations.of(context).pinUnpinInspector,
              onPressed: () =>
                  setState(() => _pinRightSidebar = !_pinRightSidebar),
            ),
          ],
          ribbonCenter: [
            if (settings.readingMode != ComicReadingMode.webtoon)
              ReaderToolbarDropdownChip(
                leadingIcon: AppIcons.swap,
                label: settings.direction == ComicReadingDirection.rtl
                    ? l10n.readerDirectionRtl
                    : l10n.readerDirectionLtr,
                palette: palette,
                controller: _directionFlyout,
                onPressed: () => _showDirectionFlyout(palette),
              ),
            ReaderToolbarDropdownChip(
              leadingIcon: AppIcons.scaleFit,
              label: switch (settings.fitMode) {
                ComicFitMode.contain => l10n.readerFitContain,
                ComicFitMode.fitWidth => l10n.readerFitWidth,
                ComicFitMode.fitHeight => l10n.readerFitHeight,
                ComicFitMode.original => l10n.readerFitOriginal,
              },
              palette: palette,
              controller: _fitFlyout,
              onPressed: () => _showFitFlyout(palette),
            ),
            if (settings.readingMode == ComicReadingMode.doublePage) ...[
              ReaderToolbarToggleChip(
                label: l10n.comicNudgeSpreadLabel,
                active: false,
                palette: palette,
                tooltip: l10n.comicNudgeSpreadTooltip,
                onTap: _nudgeDoublePageSpread,
              ),
              ReaderToolbarToggleChip(
                label: AppLocalizations.of(context).soloCover,
                active: settings.separateCoverPage,
                palette: palette,
                tooltip: l10n.readerCoverOffset,
                onTap: () => _updateItemComicSettings(
                  settings.copyWith(
                    separateCoverPage: !settings.separateCoverPage,
                  ),
                ),
              ),
              ReaderToolbarToggleChip(
                label: AppLocalizations.of(context).soloWide,
                active: settings.autoSingleWideSpread,
                palette: palette,
                tooltip: l10n.readerWideSpreadSingle,
                onTap: () => _updateItemComicSettings(
                  settings.copyWith(
                    autoSingleWideSpread: !settings.autoSingleWideSpread,
                  ),
                ),
              ),
            ],
            if (settings.readingMode == ComicReadingMode.webtoon) ...[
              ReaderToolbarToggleChip(
                label: l10n.autoScrollLabel,
                active: _autoScrolling,
                palette: palette,
                tooltip: l10n.autoScrollTooltip,
                onTap: _toggleAutoScroll,
              ),
              ReaderToolbarDropdownChip(
                leadingIcon: AppIcons.speed,
                label: '${_autoScrollSpeedPxPerSec.round()}',
                palette: palette,
                controller: _autoScrollFlyout,
                tooltip: l10n.autoScrollSpeedTitle,
                onPressed: () => _showAutoScrollSpeedFlyout(palette),
              ),
            ],
            ReaderToolbarToggleChip(
              label: AppLocalizations.of(context).saveDefault,
              active: false,
              palette: palette,
              tooltip: AppLocalizations.of(context).saveCurrentComicSettingsAsGlobal,
              onTap: () {
                ref
                    .read(appSettingsProvider.notifier)
                    .updateComicSettings(settings);
                _showToast(
                  AppLocalizations.of(context).savedAsGlobalDefaultComicSettings,
                );
              },
            ),
            ReaderRibbonDivider(palette: palette),
            ReaderToolbarIconButton(
              icon: AppIcons.subtract,
              iconSize: 13.5,
              palette: palette,
              tooltip: AppLocalizations.of(context).zoomOut3,
              onPressed: () => _setZoom(_zoom - 0.15),
            ),
            HoverButton(
              onPressed: () => _setZoom(1.0),
              builder: (context, states) => AnimatedContainer(
                duration: AppDurations.fast,
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: states.isHovered ? palette.hoverBg : Colors.transparent,
                  borderRadius: AppRadii.smAll,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${(_zoom * 100).round()}%',
                  style: TextStyle(
                    color: palette.foreground,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            ReaderToolbarIconButton(
              icon: AppIcons.add,
              iconSize: 13.5,
              palette: palette,
              tooltip: AppLocalizations.of(context).zoomIn3,
              onPressed: () => _setZoom(_zoom + 0.15),
            ),
            ReaderToolbarDropdownChip(
              leadingSwatchColor: palette.paperBg,
              label: AppLocalizations.of(context).theme,
              palette: palette,
              controller: _colorThemeFlyout,
              tooltip: AppLocalizations.of(context).customColorPickerThemes,
              onPressed: () => showReaderDropdownFlyout<void>(
                controller: _colorThemeFlyout,
                placement: FlyoutPlacementMode.bottomRight,
                builder: (_) => ReaderColorThemeFlyout(palette: palette),
              ),
            ),
          ],
          ribbonTrailing: [
            ReaderToolbarIconButton(
              icon: AppIcons.singleColumn,
              palette: palette,
              active: settings.readingMode == ComicReadingMode.singlePage,
              tooltip: l10n.readerModeSingle,
              onPressed: () => _updateItemComicSettings(
                settings.copyWith(readingMode: ComicReadingMode.singlePage),
              ),
            ),
            ReaderToolbarIconButton(
              icon: AppIcons.twoColumn,
              palette: palette,
              active: settings.readingMode == ComicReadingMode.doublePage,
              tooltip: l10n.readerModeDouble,
              onPressed: () => _updateItemComicSettings(
                settings.copyWith(readingMode: ComicReadingMode.doublePage),
              ),
            ),
            ReaderToolbarIconButton(
              icon: AppIcons.continuousScroll,
              palette: palette,
              active: settings.readingMode == ComicReadingMode.webtoon,
              tooltip: l10n.readerModeWebtoon,
              onPressed: () => _updateItemComicSettings(
                settings.copyWith(readingMode: ComicReadingMode.webtoon),
              ),
            ),
            ReaderRibbonDivider(palette: palette),
            ReaderToolbarIconButton(
              icon: AppIcons.pageFit,
              palette: palette,
              active: _immersiveMode,
              tooltip: AppLocalizations.of(context).focusCanvasEsc,
              onPressed: () => setState(() => _immersiveMode = !_immersiveMode),
            ),
            ReaderToolbarIconButton(
              icon: _isFullscreen
                  ? AppIcons.fullScreenExit
                  : AppIcons.fullScreen,
              palette: palette,
              active: _isFullscreen,
              tooltip: _isFullscreen
                  ? l10n.readerExitFullscreen
                  : l10n.readerFullscreen,
              onPressed: _toggleFullscreen,
            ),
            ReaderToolbarIconButton(
              icon: palette.isDark ? AppIcons.lightTheme : AppIcons.darkTheme,
              palette: palette,
              tooltip: AppLocalizations.of(context).toggleDayNight,
              onPressed: () => ref
                  .read(appSettingsProvider.notifier)
                  .updateReflowSettings(
                    reflowThemeSettings.selectBuiltInPreset(
                      palette.isDark
                          ? ReaderThemePreset.light
                          : ReaderThemePreset.darkGray,
                    ),
                  ),
            ),
          ],
          leftSidebar: _buildLeftChaptersSidebar(l10n, palette, totalPages, isZh),
          rightSidebar: _buildRightInspectorSidebar(
            l10n,
            palette,
            totalPages,
            pctText,
            isZh,
            bookmarks,
          ),
          canvas: ColoredBox(
            color: palette.paperBg,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _loading
                      ? const Center(child: ProgressRing())
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.errorLoadContent(_error!),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: palette.foreground),
                                    ),
                                    if (_isOnlineMode) ...[
                                      const SizedBox(height: 14),
                                      ModernPillButton(
                                        icon: AppIcons.refresh,
                                        label: l10n.retry,
                                        variant: ModernButtonVariant.primary,
                                        onPressed: () =>
                                            _loadChapter(_chapterIndex),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            )
                          : Listener(
                              onPointerSignal: _handlePointerSignal,
                              child: _buildViewport(settings, palette, isZh),
                            ),
                ),
                if (showPagedEndPrompt)
                  Positioned(
                    right: 24,
                    bottom: 72,
                    child: _buildNextContinuationCard(isZh, compact: true),
                  ),
              ],
            ),
          ),
          floatingBottomBar: _loading || _error != null
              ? null
              : ModernFloatingProgressPill(
                  palette: palette,
                  currentStepOneBased: totalPages == 0 ? 1 : _currentPage + 1,
                  totalSteps: math.max(1, totalPages),
                  progressPercentText: pctText,
                  onPrev: () => _goPrevious(settings),
                  onNext: () => _goNext(settings),
                  onStepChanged: (oneBased) => _jumpToPage(oneBased - 1),
                  onTapPageJump: totalPages > 1
                      ? () async {
                          final target = await showPageJumpDialog(
                            context,
                            currentPage: _currentPage + 1,
                            totalPages: totalPages,
                          );
                          if (target != null && mounted) {
                            _jumpToPage(target - 1);
                          }
                        }
                      : null,
                ),
        ),
      );
  }

  Widget _buildLeftChaptersSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    int totalPages,
    bool isZh,
  ) {
    if ((_leftTocVisible || _pinLeftSidebar) &&
        widget.chapters.isNotEmpty &&
        _chapterIndex != _lastSyncedTocChapter) {
      final shouldAnimate = _lastSyncedTocChapter >= 0;
      _lastSyncedTocChapter = _chapterIndex;
      final targetIdx = _chapterIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          scrollReaderTocToIndex(
            _tocScrollController,
            targetIdx,
            animate: shouldAnimate,
          );
        }
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
          child: Row(
            children: [
              Text(
                l10n.readerChapters,
                style: TextStyle(
                  color: palette.foreground,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
              const Spacer(),
              if (widget.chapters.isNotEmpty)
                ReaderToolbarIconButton(
                  key: const Key('comic_toc_locate_current_btn'),
                  icon: AppIcons.target,
                  iconSize: 13.5,
                  palette: palette,
                  tooltip: isZh ? '定位当前章节' : 'Jump to current chapter',
                  onPressed: () => scrollReaderTocToIndex(
                    _tocScrollController,
                    _chapterIndex,
                    animate: true,
                  ),
                ),
              ReaderToolbarIconButton(
                icon: _pinLeftSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13.5,
                palette: palette,
                active: _pinLeftSidebar,
                tooltip: AppLocalizations.of(context).pinUnpinChapters,
                onPressed: () =>
                    setState(() => _pinLeftSidebar = !_pinLeftSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('comic_toc_list_view'),
            controller: _tocScrollController,
            primary: false,
            itemExtent: ReaderTocItemTile.itemExtent,
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: widget.chapters.length,
            itemBuilder: (context, idx) {
              final ch = widget.chapters[idx];
              return ReaderTocItemTile(
                title: ch.title,
                palette: palette,
                selected: idx == _chapterIndex,
                trailingText: ch.pageCount > 0 ? '${ch.pageCount}P' : null,
                onTap: () => _loadChapter(idx, initialPage: 0),
              );
            },
          ),
        ),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.sidebarFooterBg,
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(AppIcons.comic, size: 14, color: palette.muted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  totalPages == 0
                      ? '-'
                      : l10n.comicChapterFooterStatus(
                          _currentPage + 1,
                          totalPages,
                          widget.chapters.length,
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightInspectorSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    int totalPages,
    String pctText,
    bool isZh,
    List<BookBookmark> bookmarks,
  ) {
    final currentChapterUuid =
        widget.chapters.isNotEmpty ? widget.chapters[_chapterIndex].uuid : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              _ComicTabButton(
                icon: AppIcons.bookmark,
                label: l10n.readerBookmarks,
                active: _rightTab == _ComicInspectorTab.bookmarks,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _ComicInspectorTab.bookmarks),
              ),
              _ComicTabButton(
                icon: AppIcons.stats,
                label: l10n.stats,
                active: _rightTab == _ComicInspectorTab.stats,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _ComicInspectorTab.stats),
              ),
              ReaderToolbarIconButton(
                icon: _pinRightSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13,
                palette: palette,
                active: _pinRightSidebar,
                tooltip: l10n.pinUnpinInspector,
                onPressed: () =>
                    setState(() => _pinRightSidebar = !_pinRightSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: _rightTab == _ComicInspectorTab.bookmarks
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            l10n.myBookmarks,
                            style: TextStyle(
                              color: palette.foreground,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          HoverButton(
                            onPressed: _loading || totalPages == 0
                                ? null
                                : _addBookmark,
                            builder: (context, states) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: states.isHovered
                                    ? palette.activeItemBg
                                    : palette.statsCardBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: palette.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    AppIcons.add,
                                    size: 12.5,
                                    color: palette.foreground,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l10n.add,
                                    style: TextStyle(
                                      color: palette.foreground,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: bookmarks.isEmpty
                            ? Center(
                                child: Text(
                                  l10n.readerNoBookmarks,
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                primary: false,
                                itemCount: bookmarks.length,
                                itemBuilder: (context, idx) {
                                  final bm = bookmarks[idx];
                                  final pageNum = bm.pageIndex + 1;
                                  final timeStr = formatRelativeBookmarkTime(
                                    bm.createdAt,
                                    l10n,
                                  );
                                  final isCurrent =
                                      bm.pageIndex == _currentPage &&
                                          (bm.chapterUuid == null ||
                                              bm.chapterUuid ==
                                                  currentChapterUuid);
                                  return ReaderBookmarkTile(
                                    palette: palette,
                                    title: bm.title,
                                    metaSubtitle:
                                        l10n.pdfBookmarkMeta(pageNum, timeStr),
                                    highlighted: isCurrent,
                                    onDelete: () => ref
                                        .read(bookmarkRepositoryProvider)
                                        .softDeleteBookmark(bm.uuid),
                                    onTap: () => _jumpToBookmark(bm),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                )
              : ListView(
                  primary: false,
                  padding: const EdgeInsets.all(14),
                  children: [
                    ReaderStatsSummaryCard(
                      palette: palette,
                      isZh: isZh,
                      readDurationText:
                          formatReadDuration(_cumulativeReadSeconds, l10n),
                      progressPercentText: pctText,
                      speedText: totalPages > 0
                          ? '${_currentPage + 1} / $totalPages P'
                          : '-',
                      bookmarkCountText:
                          l10n.bookmarksCountShort(bookmarks.length),
                    ),
                    if (widget.chapters.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: palette.statsCardBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: palette.border.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.currentChapter,
                              style: TextStyle(
                                color: palette.muted,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.chapters[_chapterIndex].title,
                              style: TextStyle(
                                color: palette.foreground,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildNextContinuationCard(bool isZh, {required bool compact}) {
    final hasNextChapter = _chapterIndex + 1 < widget.chapters.length;
    final nextTitle = hasNextChapter
        ? widget.chapters[_chapterIndex + 1].title
        : (_nextSiblingVolume?.item.title ?? '');
    if (nextTitle.isEmpty) return const SizedBox.shrink();

    final labelPrefix = hasNextChapter
        ? (AppLocalizations.of(context).nextChapter)
        : (AppLocalizations.of(context).nextVolume);
    final action = hasNextChapter ? _goNextChapter : _openNextSiblingVolume;

    if (compact) {
      return AcrylicOverlayPanel(
        darkOverride: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                '$labelPrefix：$nextTitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 10),
            ModernPillButton(
              label: AppLocalizations.of(context).continueReading,
              icon: AppIcons.forward,
              compact: true,
              variant: ModernButtonVariant.primary,
              onPressed: action,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      child: Center(
        child: AcrylicOverlayPanel(
          darkOverride: true,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppLocalizations.of(context).endOfChapter,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Text(
                      '$labelPrefix：$nextTitle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),
              ModernPillButton(
                label: AppLocalizations.of(context).readNext,
                icon: AppIcons.forward,
                variant: ModernButtonVariant.primary,
                onPressed: action,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewport(
    ComicReaderSettings settings,
    ReaderWorkbenchPalette palette,
    bool isZh,
  ) {
    final session = _session;
    if (session == null || session.pageCount == 0) {
      return Center(
        child: Text(
          'Empty chapter',
          style: TextStyle(color: palette.foreground),
        ),
      );
    }

    if (settings.readingMode == ComicReadingMode.webtoon) {
      final hasContinuation =
          _chapterIndex + 1 < widget.chapters.length || _nextSiblingVolume != null;
      return ColoredBox(
        color: palette.deskBg,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Keep the webtoon reading container centered with >= 32px clearance
            // from the window's right edge so its scrollbar sits inside the
            // reading area and never collides with the right inspector trigger.
            final maxSheetW = math.max(320.0, constraints.maxWidth - 64.0);
            final desiredSheetW = switch (settings.fitMode) {
              ComicFitMode.fitWidth => maxSheetW,
              ComicFitMode.original => maxSheetW,
              _ => (960.0 * _zoom).clamp(320.0, maxSheetW),
            };

            return GestureDetector(
              onTap: () {
                _focusNode.requestFocus();
                if (_immersiveMode) {
                  setState(() => _immersiveMode = false);
                }
              },
              child: Center(
                child: Container(
                  width: desiredSheetW,
                  height: constraints.maxHeight,
                  decoration: BoxDecoration(
                    color: palette.paperBg,
                    border: Border.symmetric(
                      vertical: BorderSide(color: palette.border, width: 1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: palette.isDark ? 0.24 : 0.045),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: AnchoredList(
                    key: ValueKey(
                      'webtoon-${widget.entry.item.uuid}-$_chapterIndex',
                    ),
                    controller: _webtoonController,
                    initialIndex: _currentPage,
                    itemCount: session.pageCount,
                    onTopIndexChanged: _onWebtoonTopIndexChanged,
                    onUserScroll: _stopAutoScroll,
                    padding: const EdgeInsets.only(bottom: 72),
                    footer: hasContinuation
                        ? _buildNextContinuationCard(isZh, compact: false)
                        : null,
                    itemBuilder: (context, index) {
                      final imgWidth = settings.fitMode == ComicFitMode.original
                          ? null
                          : math.max(240.0, desiredSheetW - 2.0);
                      return Center(
                        child: _ComicPageImage(
                          session: session,
                          pageIndex: index,
                          width: imgWidth,
                          fit: BoxFit.fitWidth,
                          capDecodeToViewport:
                              settings.fitMode != ComicFitMode.original &&
                                  _zoom <= 1.6,
                          fallbackLogicalWidth: imgWidth ?? desiredSheetW,
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    final isRtl = settings.direction == ComicReadingDirection.rtl;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (_lastPagedViewportSize != constraints.biggest) {
          _lastPagedViewportSize = constraints.biggest;
          if ((_zoom - 1.0).abs() >= 0.001) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _syncPagedViewerTransform();
            });
          }
        }
        Widget pageCanvas;
        final capDecode =
            settings.fitMode != ComicFitMode.original && _zoom <= 1.6;

        if (settings.readingMode == ComicReadingMode.doublePage) {
          final spreads = _buildDoubleSpreads(settings);
          final spreadIdx =
              ComicSpreadLayout.findSpreadIndexForPage(spreads, _currentPage);
          final spread = spreads[spreadIdx];
          if (spread.isSingle) {
            pageCanvas = _buildSingleFittedPage(
              session,
              spread.singlePageIndex,
              settings.fitMode,
              constraints,
              capDecode: capDecode,
            );
          } else {
            final halfWidth =
                (constraints.maxWidth * 0.5 * _zoom).clamp(240.0, 2400.0);
            pageCanvas = Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _ComicPageImage(
                        session: session,
                        pageIndex: spread.leftPageIndex!,
                        fit: BoxFit.contain,
                        capDecodeToViewport: capDecode,
                        fallbackLogicalWidth: halfWidth,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _ComicPageImage(
                        session: session,
                        pageIndex: spread.rightPageIndex!,
                        fit: BoxFit.contain,
                        capDecodeToViewport: capDecode,
                        fallbackLogicalWidth: halfWidth,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }
        } else {
          pageCanvas = _buildSingleFittedPage(
            session,
            _currentPage,
            settings.fitMode,
            constraints,
            capDecode: capDecode,
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            _focusNode.requestFocus();
            final ratio = details.localPosition.dx / constraints.maxWidth;
            if (ratio < 0.28) {
              isRtl ? _goNext(settings) : _goPrevious(settings);
            } else if (ratio > 0.72) {
              isRtl ? _goPrevious(settings) : _goNext(settings);
            } else if (_immersiveMode) {
              setState(() => _immersiveMode = false);
            }
          },
          child: InteractiveViewer(
            key: const Key('comic_paged_interactive_viewer'),
            transformationController: _pagedViewerController,
            scaleEnabled: false,
            panEnabled: _zoom > 1.0,
            minScale: 0.5,
            maxScale: 3.5,
            child: SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: pageCanvas,
            ),
          ),
        );
      },
    );
  }

  Widget _buildSingleFittedPage(
    ComicChapterSession session,
    int pageIndex,
    ComicFitMode fitMode,
    BoxConstraints constraints, {
    required bool capDecode,
  }) {
    return switch (fitMode) {
      ComicFitMode.contain => Center(
          child: _ComicPageImage(
            session: session,
            pageIndex: pageIndex,
            fit: BoxFit.contain,
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            capDecodeToViewport: capDecode,
            fallbackLogicalWidth: constraints.maxWidth * _zoom,
          ),
        ),
      ComicFitMode.fitWidth => SingleChildScrollView(
          controller: _singlePageScrollController,
          child: Center(
            child: _ComicPageImage(
              session: session,
              pageIndex: pageIndex,
              fit: BoxFit.fitWidth,
              width: constraints.maxWidth,
              capDecodeToViewport: capDecode,
              fallbackLogicalWidth: constraints.maxWidth * _zoom,
            ),
          ),
        ),
      ComicFitMode.fitHeight => DesktopHorizontalScrollView(
          showNavArrows: false,
          showEdgeFade: false,
          child: Center(
            child: _ComicPageImage(
              session: session,
              pageIndex: pageIndex,
              fit: BoxFit.fitHeight,
              height: constraints.maxHeight,
              capDecodeToViewport: capDecode,
              fallbackLogicalWidth: constraints.maxWidth * _zoom,
            ),
          ),
        ),
      ComicFitMode.original => SingleChildScrollView(
          controller: _singlePageScrollController,
          child: DesktopHorizontalScrollView(
            showNavArrows: false,
            showEdgeFade: false,
            child: _ComicPageImage(
              session: session,
              pageIndex: pageIndex,
              fit: BoxFit.none,
              capDecodeToViewport: false,
              fallbackLogicalWidth: constraints.maxWidth * _zoom,
            ),
          ),
        ),
    };
  }
}

class _ComicTabButton extends StatelessWidget {
  const _ComicTabButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? palette.accent : palette.muted;
    return Expanded(
      child: HoverButton(
        onPressed: onTap,
        builder: (context, states) => Container(
          height: double.infinity,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? palette.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComicPageImage extends StatefulWidget {
  const _ComicPageImage({
    required this.session,
    required this.pageIndex,
    required this.fit,
    this.width,
    this.height,
    this.capDecodeToViewport = true,
    this.fallbackLogicalWidth = 1200,
  });

  final ComicChapterSession session;
  final int pageIndex;
  final BoxFit fit;
  final double? width;
  final double? height;
  final bool capDecodeToViewport;
  final double fallbackLogicalWidth;

  @override
  State<_ComicPageImage> createState() => _ComicPageImageState();
}

class _ComicPageImageState extends State<_ComicPageImage> {
  Future<Uint8List>? _future;

  @override
  void initState() {
    super.initState();
    if (!widget.session.isPdf) {
      _future = widget.session.loadPageBytes(widget.pageIndex);
    }
  }

  @override
  void didUpdateWidget(covariant _ComicPageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.pageIndex != widget.pageIndex) {
      _future = widget.session.isPdf
          ? null
          : widget.session.loadPageBytes(widget.pageIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final rawPixelWidth =
        ((widget.width ?? widget.fallbackLogicalWidth) * dpr).round();
    final cappedWidth = rawPixelWidth.clamp(360, 2600);

    final dims = widget.session.getCachedDimensions(widget.pageIndex);
    final placeholderW = widget.width ?? 360.0;
    final placeholderH = widget.height ??
        (dims != null && dims.width > 0
            ? (placeholderW * dims.height / dims.width).clamp(160.0, 2400.0)
            : 480.0);

    if (widget.session.isPdf) {
      final provider = widget.session.buildPdfPageProvider(
        widget.pageIndex,
        targetPixelWidth: widget.capDecodeToViewport ? cappedWidth : 2400,
      );
      if (provider == null) return const SizedBox.shrink();
      return Image(
        image: provider,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return SizedBox(
            width: placeholderW,
            height: placeholderH,
            child: const Center(child: ProgressRing()),
          );
        },
      );
    }

    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return SizedBox(
            width: placeholderW,
            height: placeholderH,
            child: const Center(child: ProgressRing()),
          );
        }
        final bytes = snap.data!;
        if (bytes.isEmpty) {
          return const SizedBox.shrink();
        }
        final ImageProvider provider = ResizeImage.resizeIfNeeded(
          widget.capDecodeToViewport ? cappedWidth : null,
          null,
          MemoryImage(bytes),
        );
        return Image(
          image: provider,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );
      },
    );
  }
}
