import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../application/ai/ai_context_provider.dart';
import '../../../../application/book_reader/bookmarks_provider.dart';
import '../../../../application/book_reader/tts_playback_controller.dart';
import '../../../../application/book_reader/media_reader_opener.dart';
import '../../../../application/book_reader/reflow_paginator.dart';
import '../../../../application/book_reader/reflow_typography.dart';
import '../../../../application/online/online_chapter_cache.dart';
import '../../../../application/online/online_reader_adapters.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/stats/media_activity_tracker.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/text_encoding.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../../../domain/entities/reading_progress.dart';
import '../../../../domain/entities/reflow_book.dart';
import '../../../../domain/repositories/repositories.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/acrylic_overlay_panel.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/page_jump_dialog.dart';
import '../../widgets/reader_color_picker_flyout.dart';
import '../../widgets/reader_selection_toolbar.dart';
import '../../widgets/reader_workbench_shell.dart';
import '../../widgets/reading_notes_export_dialog.dart';
import 'book_reader_workspace_page.dart';
import 'book_speech_controls.dart';
import 'reflow_page_view.dart';

enum _RightInspectorTab { bookmarks, stats, search }

class _BookSearchMatch {
  const _BookSearchMatch({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.blockIndex,
    required this.charOffset,
    required this.snippet,
  });

  final int chapterIndex;
  final String chapterTitle;
  final int blockIndex;
  final int charOffset;
  final String snippet;
}

/// Flattened item in the seamless multi-chapter Continuous Scroll stream.
sealed class _ScrollStreamEntry {
  const _ScrollStreamEntry();
}

final class _ScrollChapterDividerEntry extends _ScrollStreamEntry {
  const _ScrollChapterDividerEntry({
    required this.chapterIndex,
    required this.title,
  });

  final int chapterIndex;
  final String title;
}

final class _ScrollBlockEntry extends _ScrollStreamEntry {
  const _ScrollBlockEntry({
    required this.chapterIndex,
    required this.blockIndex,
    required this.block,
    required this.isFirstInChapter,
  });

  final int chapterIndex;
  final int blockIndex;
  final ReflowBlock block;
  final bool isFirstInChapter;
}

class _ScrollChapterSpan {
  const _ScrollChapterSpan({
    required this.chapterIndex,
    required this.startY,
    required this.endY,
    required this.metrics,
  });

  final int chapterIndex;
  final double startY;
  final double endY;
  final List<ScrollBlockMetric> metrics;
}

/// Sky-Glass Desktop Reflowable Book Reader for EPUB & TXT:
/// - Multi-tab book workspace (open new books in tabs via `+` without closing current)
/// - Direct Ribbon toolbar (zero nested gear button, all dropdowns strictly below buttons):
///   explicit `目录 / 书签 / 统计 / 搜索` shortcuts, Font, Size, Line Height,
///   Letter Spacing, Paragraph Spacing, Reading Width (works in Single, Double, & Scroll),
///   TXT Encoding, Full-Spectrum Color Picker & Custom Theme Saver, Mode, Focus, Fullscreen, Day/Night
/// - Distinct elevated Reading Paper Sheet floating on a soft desk backdrop
/// - Seamless multi-chapter Continuous Scroll with silky webpage-like smooth mouse-wheel gliding
/// - Auto-hiding Left TOC, Right Inspector, and Modern Floating Capsule Progress Bar
class ReflowReaderPage extends ConsumerStatefulWidget {
  const ReflowReaderPage({
    super.key,
    required this.entry,
    this.tabBarConfig,
    this.initialBookmark,
    this.isActiveTab = true,
    this.onlineDetail,
    this.initialOnlineChapterIndex = 0,
    this.initialOnlineScrollFraction = 0.0,
    this.initialOnlineLocatorJson,
    this.initialTxtEncoding,
  });

  /// Opens an online rule/OPDS/Jellyfin book directly inside the exact same
  /// Sky-Glass desktop reading workbench as local EPUB / MOBI / TXT books.
  factory ReflowReaderPage.online({
    Key? key,
    required OnlineWorkDetail detail,
    int initialChapterIndex = 0,
    double initialScrollFraction = 0.0,
    String? initialLocatorJson,
    BookBookmark? initialBookmark,
  }) {
    return ReflowReaderPage(
      key: key,
      entry: buildSyntheticOnlineMediaEntry(detail),
      onlineDetail: detail,
      initialOnlineChapterIndex: initialChapterIndex,
      initialOnlineScrollFraction: initialScrollFraction,
      initialOnlineLocatorJson: initialLocatorJson,
      initialBookmark: initialBookmark,
    );
  }

  final MediaItemWithProgress entry;
  final ReaderTabBarConfig? tabBarConfig;
  final BookBookmark? initialBookmark;
  final bool isActiveTab;
  final OnlineWorkDetail? onlineDetail;
  final int initialOnlineChapterIndex;
  final double initialOnlineScrollFraction;
  final String? initialOnlineLocatorJson;
  final TextEncoding? initialTxtEncoding;

  @override
  ConsumerState<ReflowReaderPage> createState() => _ReflowReaderPageState();
}

class _ReflowReaderPageState extends ConsumerState<ReflowReaderPage>
    with TickerProviderStateMixin {
  static const double _chapterDividerHeight = 64.0;
  static const List<({String family, String zhName, String enName})> _fontOptions = [
    (family: 'Microsoft YaHei UI', zhName: '微软雅黑', enName: 'Microsoft YaHei'),
    (family: 'SimSun', zhName: '宋体', enName: 'SimSun'),
    (family: 'KaiTi', zhName: '楷体', enName: 'KaiTi'),
    (family: 'FangSong', zhName: '仿宋', enName: 'FangSong'),
    (family: 'Segoe UI', zhName: 'Segoe UI', enName: 'Segoe UI'),
    (family: 'Georgia', zhName: 'Georgia 衬线', enName: 'Georgia Serif'),
  ];

  final FocusNode _focusNode = FocusNode();
  final FocusNode _searchInputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _tocScrollController = ScrollController();
  int _lastSyncedTocRowIndex = -1;
  bool _leftTocVisible = false;
  final TextEditingController _searchController = TextEditingController();

  final FlyoutController _fontFlyout = FlyoutController();
  final FlyoutController _fontSizeFlyout = FlyoutController();
  final FlyoutController _lineHeightFlyout = FlyoutController();
  final FlyoutController _letterSpacingFlyout = FlyoutController();
  final FlyoutController _paraSpacingFlyout = FlyoutController();
  final FlyoutController _widthFlyout = FlyoutController();
  final FlyoutController _encodingFlyout = FlyoutController();
  final FlyoutController _colorThemeFlyout = FlyoutController();
  final FlyoutController _autoScrollFlyout = FlyoutController();
  final FlyoutController _ttsFlyout = FlyoutController();

  ReflowBookHandle? _book;
  late ReflowBookImageCache _imageCache = ReflowBookImageCache(null);
  ReflowChapterContent? _chapter;

  /// Consecutively loaded chapters for seamless multi-chapter Continuous Scroll.
  final List<ReflowChapterContent> _scrollChapters = [];
  bool _loadingNextScrollChapter = false;
  String? _nextScrollChapterError;

  int _chapterIndex = 0;
  int _pageIndexInChapter = 0;

  /// Canonical layout-independent reading anchor within `_chapter`.
  int _anchorBlock = 0;
  int _anchorOffset = 0;
  int? _pendingLegacySubPage;
  bool _pendingJumpToEnd = false;
  double? _pendingFallbackScrollFraction;

  TextEncoding? _txtEncodingOverride;

  // Paged layout cache
  List<ReflowPage> _paginatedPages = const [];
  String _lastPaginationKey = '';
  int _imageSizeRevision = 0;

  // Continuous multi-chapter scroll layout cache & Ticker-driven smooth wheel state
  List<_ScrollChapterSpan> _scrollChapterSpans = const [];
  List<_ScrollStreamEntry> _cachedScrollEntries = const [];
  String _cachedScrollEntriesKey = '';
  String _lastScrollMetricsKey = '';
  bool _syncingScrollPosition = false;
  late final Ticker _smoothScrollTicker = createTicker(_onSmoothScrollTick);
  Duration _lastSmoothTickElapsed = Duration.zero;
  double? _smoothWheelTarget;
  bool _drivingSmoothScroll = false;
  late final Ticker _autoScrollTicker = createTicker(_onAutoScrollTick);
  bool _autoScrolling = false;
  double _autoScrollSpeedPxPerSec = 55.0;
  Duration _lastAutoScrollElapsed = Duration.zero;
  Timer? _scrollUiSyncThrottle;
  final ValueNotifier<int> _progressUiTick = ValueNotifier<int>(0);

  // UI Workbench state
  bool _loading = true;
  bool _followSpeech = true;
  int _chapterLoadGeneration = 0;
  String? _error;
  bool _pinLeftSidebar = false;
  bool _pinRightSidebar = false;
  bool _searchInputFocused = false;
  bool _immersiveMode = false;
  bool _isFullscreen = false;
  _RightInspectorTab _rightTab = _RightInspectorTab.bookmarks;
  final Set<int> _collapsedTocGroupIndices = <int>{};

  // Cumulative reading duration & full-text search state
  int _cumulativeReadSeconds = 0;
  Timer? _readingClockTimer;
  Timer? _saveDebounce;

  bool _searchingBook = false;
  String _lastSearchQuery = '';
  String? _activeHighlightQuery;
  List<_BookSearchMatch> _searchResults = const [];

  // Prose text selection & persistent highlight state (ValueNotifiers prevent
  // rebuilding the reading canvas & RenderParagraph fragments while dragging).
  final GlobalKey _selectionCanvasKey = GlobalKey();
  final ValueNotifier<String> _selectedTextNotifier = ValueNotifier<String>('');
  final ValueNotifier<bool> _isDraggingSelectionNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<int> _selectionAnchorTick = ValueNotifier<int>(0);
  Offset? _selectionPointerUpLocal;
  final ReflowSelectionTracker _selectionTracker = ReflowSelectionTracker();
  SelectableRegionState? _activeSelectionRegion;
  bool _togglingHighlight = false;
  Offset? _pagedPointerDownGlobalPos;
  bool _pagedPointerDownHadSelection = false;

  ReadingProgressRepository? _progressRepo;
  OnlineReadingProgressRepository? _onlineProgressRepo;
  ReflowReaderSettings _cachedReflowSettings = const ReflowReaderSettings();
  bool _nextChapterPreloaded = false;
  bool _midScrollPrefetchDone = false;

  bool get _isOnlineMode => widget.onlineDetail != null;
  bool get _isHostedTab => widget.tabBarConfig != null || _isOnlineMode;
  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  MediaActivityTracker? _activityTracker;
  int _activitySessionToken = 0;

  void _syncActivitySession() {
    final tracker = _activityTracker;
    if (tracker == null) return;
    final active = _isHostedTab && widget.isActiveTab && !_loading && _error == null;
    if (active && _activitySessionToken == 0) {
      _activitySessionToken = tracker.startReadingSession(MediaType.book);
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
    _cachedReflowSettings =
        ref.read(appSettingsProvider).asData?.value.reflowSettings ??
            const ReflowReaderSettings();
    _scrollController.addListener(_onScrollChanged);
    _searchInputFocusNode.addListener(() {
      if (mounted && _searchInputFocused != _searchInputFocusNode.hasFocus) {
        setState(() => _searchInputFocused = _searchInputFocusNode.hasFocus);
      }
    });
    _txtEncodingOverride = widget.initialTxtEncoding;
    _openBook(txtEncoding: _txtEncodingOverride).then((_) {
      if (mounted) {
        _syncActivitySession();
        if (widget.isActiveTab) _followCurrentSpeech();
      }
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
  void didUpdateWidget(covariant ReflowReaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isHostedTab && oldWidget.isActiveTab && !widget.isActiveTab) {
      _stopAutoScroll();
      _syncActivitySession();
    }
    if (_isHostedTab && !oldWidget.isActiveTab && widget.isActiveTab) {
      _syncActivitySession();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusNode.requestFocus();
        _followCurrentSpeech();
      });
    }
  }

  Future<void> _openBook({TextEncoding? txtEncoding}) async {
    try {
      if (!_isWidgetTest) {
        _isFullscreen =
            WindowManager.instance.getCurrent()?.isFullScreen ?? false;
      }

      if (_isOnlineMode) {
        final detail = widget.onlineDetail!;
        final proxy = ref
            .read(appSettingsProvider)
            .asData
            ?.value
            .videoScraperSettings
            .httpProxy;
        final onlineHandle = OnlineReflowBookHandle(
          detail: detail,
          service: ref.read(onlineSourceServiceProvider),
          cache: ref.read(onlineChapterCacheProvider),
          httpProxy: proxy,
          onPrefetchUpdated: (prefetchedIdx) {
            if (!mounted) return;
            if (prefetchedIdx == _chapterIndex + 1 && !_nextChapterPreloaded) {
              setState(() => _nextChapterPreloaded = true);
            }
          },
        );
        final oldBook = _book;
        _book = onlineHandle;
        _imageCache = ReflowBookImageCache(onlineHandle);
        await oldBook?.close();

        final initChapter = detail.chapters.isEmpty
            ? 0
            : widget.initialOnlineChapterIndex.clamp(
                0,
                detail.chapters.length - 1,
              );
        final bookmark = widget.initialBookmark;
        if (bookmark != null) {
          await _loadBookmark(bookmark, chapter: initChapter);
        } else {
          final locator = ReflowBookLocator.fromSaved(
            locatorJson: widget.initialOnlineLocatorJson,
            fallbackChapter: initChapter,
          );
          _cumulativeReadSeconds = locator.readSeconds;
          await _loadChapter(
            initChapter,
            targetBlock: locator.blockIndex,
            targetOffset: locator.charOffset,
            legacySubPage: locator.legacySubPage,
            fallbackScrollFraction:
                locator.blockIndex == 0 &&
                    locator.charOffset == 0 &&
                    widget.initialOnlineScrollFraction > 0
                ? widget.initialOnlineScrollFraction
                : null,
          );
        }
        if (widget.isActiveTab) {
          _focusNode.requestFocus();
        }
        return;
      }

      final book = await ref.read(mediaReaderOpenerProvider).openReflowBook(
            widget.entry,
            overrideTxtEncoding: txtEncoding,
          );
      if (!mounted) {
        await book.close();
        return;
      }

      final oldBook = _book;
      _book = book;
      _imageCache = ReflowBookImageCache(book);
      await oldBook?.close();

      if (txtEncoding != null && _chapter != null) {
        final targetChapter = _chapterIndex.clamp(
          0,
          book.chapterCount > 0 ? book.chapterCount - 1 : 0,
        );
        await _loadChapter(targetChapter);
        return;
      }

      final saved = await _progressRepo?.getProgress(widget.entry.item.uuid);

      var initChapter = 0;
      var targetBlock = 0;
      var targetOffset = 0;
      int? legacySubPage;
      double? fallbackScroll;

      if (saved != null) {
        final rawChapter = saved.pageIndex.clamp(
          0,
          book.chapterCount > 0 ? book.chapterCount - 1 : 0,
        );
        final loc = ReflowBookLocator.fromSaved(
          locatorJson: saved.locatorJson,
          fallbackChapter: rawChapter,
        );
        _cumulativeReadSeconds = loc.readSeconds;
        initChapter = loc.chapterIndex.clamp(
          0,
          book.chapterCount > 0 ? book.chapterCount - 1 : 0,
        );
        targetBlock = loc.blockIndex;
        targetOffset = loc.charOffset;
        legacySubPage = loc.legacySubPage;
        if (loc.blockIndex == 0 &&
            loc.charOffset == 0 &&
            saved.scrollFraction > 0) {
          fallbackScroll = saved.scrollFraction;
        }
      }

      if (widget.initialBookmark != null) {
        await _loadBookmark(widget.initialBookmark!);
      } else {
        await _loadChapter(
          initChapter,
          targetBlock: targetBlock,
          targetOffset: targetOffset,
          legacySubPage: legacySubPage,
          fallbackScrollFraction: fallbackScroll,
        );
      }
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

  Future<void> _loadBookmark(BookBookmark bookmark, {int? chapter}) {
    final loc = ReflowBookLocator.fromSaved(
      locatorJson: bookmark.locatorJson,
      fallbackChapter: bookmark.pageIndex,
    );
    return _loadChapter(
      chapter ?? loc.chapterIndex,
      targetBlock: loc.blockIndex,
      targetOffset: loc.charOffset,
      legacySubPage: loc.legacySubPage,
    );
  }

  String? _onlineBookmarkChapter(int index) {
    final detail = widget.onlineDetail;
    if (detail == null || index < 0 || index >= detail.chapters.length) {
      return null;
    }
    return 'online-ch::$index::${detail.chapters[index].url}';
  }

  Future<void> _loadChapter(
    int index, {
    int targetBlock = 0,
    int targetOffset = 0,
    String? targetAnchorId,
    int? legacySubPage,
    double? fallbackScrollFraction,
    bool jumpToEnd = false,
    bool speechFollow = false,
  }) async {
    final generation = ++_chapterLoadGeneration;
    if (!speechFollow && _chapter != null) _suspendSpeechFollow();
    _stopAutoScroll();
    final book = _book;
    if (book == null || book.chapterCount == 0) {
      setState(() {
        _loading = false;
        _chapter = const ReflowChapterContent(
          chapterIndex: 0,
          title: '',
          blocks: [],
        );
        _scrollChapters
          ..clear()
          ..add(_chapter!);
      });
      return;
    }

    final clamped = index.clamp(0, book.chapterCount - 1);
    setState(() {
      _loading = true;
      _error = null;
      _chapterIndex = clamped;
      _midScrollPrefetchDone = false;
      _nextChapterPreloaded = book is OnlineReflowBookHandle &&
          book.isNextChapterPreloaded(clamped);
    });

    final ReflowChapterContent content;
    try {
      content = await book.loadChapter(clamped);
    } catch (e) {
      if (!mounted || generation != _chapterLoadGeneration) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
      return;
    }
    if (!mounted || generation != _chapterLoadGeneration) return;

    final resolvedBlock = (targetAnchorId != null &&
            content.anchors.containsKey(targetAnchorId))
        ? content.anchors[targetAnchorId]!
        : targetBlock;

    _selectedTextNotifier.value = '';
    _selectionTracker.clear();
    setState(() {
      _chapter = content;
      _scrollChapters
        ..clear()
        ..add(content);
      _loadingNextScrollChapter = false;
      _nextScrollChapterError = null;
      _smoothWheelTarget = null;
      _loading = false;
      _error = null;
      _lastPaginationKey = '';
      _lastScrollMetricsKey = '';
      _nextChapterPreloaded = book is OnlineReflowBookHandle &&
          book.isNextChapterPreloaded(clamped);
      _anchorBlock = jumpToEnd
          ? math.max(0, content.blocks.length - 1)
          : resolvedBlock.clamp(0, math.max(0, content.blocks.length - 1));
      _anchorOffset = jumpToEnd
          ? 9999999
          : speechFollow && content.blocks.isNotEmpty
          ? _speechDisplayOffset(content.blocks[_anchorBlock], targetOffset)
          : math.max(0, targetOffset);
      _pendingLegacySubPage = legacySubPage;
      _pendingJumpToEnd = jumpToEnd;
      _pendingFallbackScrollFraction = fallbackScrollFraction;
    });

    _scheduleScrollRestore();
    _scheduleSaveProgress();
    _publishAiReadingContext(content);
  }

  void _publishAiReadingContext(ReflowChapterContent content) {
    final buf = StringBuffer();
    for (final block in content.blocks) {
      final text = switch (block) {
        ReflowHeadingBlock(:final text) => text.trim(),
        ReflowParagraphBlock(:final text) => text.trim(),
        _ => '',
      };
      if (text.isEmpty) continue;
      if (buf.length + text.length > 2200) {
        final remaining = 2200 - buf.length;
        if (remaining > 20) {
          buf.writeln(text.substring(0, remaining));
        }
        break;
      }
      buf.writeln(text);
    }
    final item = widget.entry.item;
    ref.read(aiActiveContextProvider.notifier).setActiveWork(
          mediaItemUuid: item.uuid,
          mediaType: item.mediaType,
          title: item.title,
          author: item.author,
          chapterTitle: content.title,
          chapterExcerpt: buf.toString().trim(),
        );
  }

  /// Seamlessly appends the next chapter to the Continuous Scroll stream so the
  /// user can scroll straight from one chapter into the next like a webpage.
  Future<void> _appendNextScrollChapter() async {
    final book = _book;
    if (book == null || _loadingNextScrollChapter || _scrollChapters.isEmpty) {
      return;
    }
    final nextIdx = _scrollChapters.last.chapterIndex + 1;
    if (nextIdx >= book.chapterCount) return;

    _loadingNextScrollChapter = true;
    _nextScrollChapterError = null;
    try {
      final nextContent = await book.loadChapter(nextIdx);
      if (!mounted) return;
      if (_scrollChapters.isNotEmpty &&
          _scrollChapters.last.chapterIndex + 1 == nextIdx) {
        setState(() {
          _scrollChapters.add(nextContent);
          _lastScrollMetricsKey = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _nextScrollChapterError = e.toString());
      }
    } finally {
      _loadingNextScrollChapter = false;
    }
  }

  void _scheduleScrollRestore() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_reflowSettings.mode != BookReflowMode.scroll) return;

      _syncingScrollPosition = true;
      try {
        _stopSmoothWheel();
        final pos = _scrollController.position;
        final activeSpan = _findSpanForChapter(_chapterIndex);
        if (_pendingJumpToEnd) {
          _pendingJumpToEnd = false;
          _scrollController.jumpTo(pos.maxScrollExtent);
        } else if (_pendingFallbackScrollFraction != null &&
            _anchorBlock == 0 &&
            _anchorOffset == 0) {
          final frac = _pendingFallbackScrollFraction!.clamp(0.0, 1.0);
          _pendingFallbackScrollFraction = null;
          if (activeSpan != null) {
            final target = activeSpan.startY +
                frac * math.max(0.0, activeSpan.endY - activeSpan.startY);
            _scrollController.jumpTo(target.clamp(0.0, pos.maxScrollExtent));
          } else {
            _scrollController.jumpTo(frac * pos.maxScrollExtent);
          }
        } else if (activeSpan != null && activeSpan.metrics.isNotEmpty) {
          final localY = ReflowPaginator.scrollOffsetForLocator(
            activeSpan.metrics,
            _anchorBlock,
            _anchorOffset,
          );
          _scrollController
              .jumpTo((activeSpan.startY + localY).clamp(0.0, pos.maxScrollExtent));
        } else {
          _scrollController.jumpTo(0);
        }
        _smoothWheelTarget = _scrollController.offset;
      } finally {
        _syncingScrollPosition = false;
      }
      _updateAnchorFromScroll();
    });
  }

  _ScrollChapterSpan? _findSpanForChapter(int chIdx) {
    for (final span in _scrollChapterSpans) {
      if (span.chapterIndex == chIdx) return span;
    }
    return _scrollChapterSpans.isEmpty ? null : _scrollChapterSpans.first;
  }

  void _onScrollChanged() {
    if (_syncingScrollPosition || !_scrollController.hasClients) return;
    if (_reflowSettings.mode != BookReflowMode.scroll) return;

    final prevChapter = _chapterIndex;
    _updateAnchorFromScroll();
    _scheduleSaveProgress();

    // Auto-append next chapter seamlessly when approaching the bottom
    final pos = _scrollController.position;
    if (pos.maxScrollExtent - pos.pixels < 950) {
      unawaited(_appendNextScrollChapter());
    }

    // For online books, warm up `chapter + 2` once past 60% of current chapter.
    if (_isOnlineMode &&
        !_midScrollPrefetchDone &&
        _currentIntraChapterRatio(_reflowSettings) >= 0.6 &&
        _book is OnlineReflowBookHandle) {
      _midScrollPrefetchDone = true;
      (_book as OnlineReflowBookHandle).prefetchChapter(_chapterIndex + 2);
    }

    // Avoid rebuilding the whole page while scrolling! Only rebuild immediately
    // on chapter transition; otherwise bump `_progressUiTick` to update only
    // the lightweight floating progress pill with zero main-tree rebuilds.
    if (_selectedTextNotifier.value.isNotEmpty) {
      _selectionAnchorTick.value++;
    }
    if (_chapterIndex != prevChapter) {
      if (mounted) setState(() {});
    } else {
      _scrollUiSyncThrottle ??= Timer(const Duration(milliseconds: 120), () {
        _scrollUiSyncThrottle = null;
        if (mounted) _progressUiTick.value++;
      });
    }
  }

  void _stopSmoothWheel() {
    if (_smoothScrollTicker.isActive) {
      _smoothScrollTicker.stop();
    }
    _smoothWheelTarget = null;
  }

  void _startAutoScroll() {
    if (_reflowSettings.mode != BookReflowMode.scroll) return;
    if (_autoScrolling) return;
    _stopSmoothWheel();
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
        !_scrollController.hasClients ||
        _reflowSettings.mode != BookReflowMode.scroll) {
      _stopAutoScroll();
      return;
    }
    final dtMicros = (elapsed - _lastAutoScrollElapsed).inMicroseconds;
    _lastAutoScrollElapsed = elapsed;
    final dt = (dtMicros > 0 ? dtMicros / 1e6 : 0.016).clamp(0.001, 0.05);

    final pos = _scrollController.position;
    final next = pos.pixels + _autoScrollSpeedPxPerSec * dt;
    if (next >= pos.maxScrollExtent - 0.5) {
      final hasMore = _book != null &&
          _scrollChapters.isNotEmpty &&
          _scrollChapters.last.chapterIndex + 1 < _book!.chapterCount;
      if (hasMore) {
        if (!_loadingNextScrollChapter) {
          unawaited(_appendNextScrollChapter());
        }
        return;
      }
      _drivingSmoothScroll = true;
      try {
        _scrollController.jumpTo(pos.maxScrollExtent);
      } finally {
        _drivingSmoothScroll = false;
      }
      _stopAutoScroll();
      return;
    }

    _drivingSmoothScroll = true;
    try {
      _scrollController.jumpTo(next);
    } finally {
      _drivingSmoothScroll = false;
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
                  value: _autoScrollSpeedPxPerSec.clamp(15.0, 220.0),
                  min: 15.0,
                  max: 220.0,
                  divisions: 41,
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
                      (label: l10n.autoScrollSlow, speed: 30.0),
                      (label: l10n.autoScrollMedium, speed: 55.0),
                      (label: l10n.autoScrollFast, speed: 95.0),
                      (label: l10n.autoScrollTurbo, speed: 150.0),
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
                                    4
                                ? palette.activeItemBg
                                : palette.statsCardBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: (_autoScrollSpeedPxPerSec - preset.speed)
                                          .abs() <
                                      4
                                  ? palette.accent
                                  : palette.border,
                            ),
                          ),
                          child: Text(
                            preset.label,
                            style: TextStyle(
                              color: (_autoScrollSpeedPxPerSec - preset.speed)
                                          .abs() <
                                      4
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

  void _onSmoothScrollTick(Duration elapsed) {
    if (!mounted || !_scrollController.hasClients) {
      _stopSmoothWheel();
      return;
    }
    final target = _smoothWheelTarget;
    if (target == null) {
      _stopSmoothWheel();
      return;
    }

    final dtMicros = (elapsed - _lastSmoothTickElapsed).inMicroseconds;
    _lastSmoothTickElapsed = elapsed;
    final dt = (dtMicros > 0 ? dtMicros / 1e6 : 0.016).clamp(0.001, 0.05);

    final pos = _scrollController.position;
    final clampedTarget = target.clamp(0.0, pos.maxScrollExtent);
    _smoothWheelTarget = clampedTarget;

    final current = pos.pixels;
    final diff = clampedTarget - current;
    if (diff.abs() < 0.4) {
      _drivingSmoothScroll = true;
      try {
        _scrollController.jumpTo(clampedTarget);
      } finally {
        _drivingSmoothScroll = false;
      }
      _stopSmoothWheel();
      return;
    }

    // Critically smooth exponential damping (60/120fps refresh-rate independent)
    final factor = 1.0 - math.exp(-18.0 * dt);
    final next = (current + diff * factor).clamp(0.0, pos.maxScrollExtent);
    _drivingSmoothScroll = true;
    try {
      _scrollController.jumpTo(next);
    } finally {
      _drivingSmoothScroll = false;
    }
  }

  void _updateAnchorFromScroll() {
    if (!_scrollController.hasClients || _scrollChapterSpans.isEmpty) return;
    final y = _scrollController.offset;

    var active = _scrollChapterSpans.first;
    for (final span in _scrollChapterSpans) {
      if (y >= span.startY - 24) {
        active = span;
      } else {
        break;
      }
    }

    _chapterIndex = active.chapterIndex;
    for (final ch in _scrollChapters) {
      if (ch.chapterIndex == active.chapterIndex) {
        _chapter = ch;
        break;
      }
    }

    if (active.metrics.isNotEmpty) {
      final localY = math.max(0.0, y - active.startY);
      final loc = ReflowPaginator.locatorForScrollOffset(active.metrics, localY);
      _anchorBlock = loc.blockIndex;
      _anchorOffset = loc.charOffset;
    }
  }

  /// Webpage-like smooth wheel scrolling: intercepts discrete Windows mouse
  /// wheel notches and tracks accumulated target offset via vsync Ticker with
  /// exponential damping (no animation restarts or stutter).
  void _handleSmoothWheelScroll(PointerSignalEvent signal) {
    if (signal is PointerScrollEvent) _suspendSpeechFollow();
    if (signal is! PointerScrollEvent) return;
    if (signal.kind != PointerDeviceKind.mouse) return;
    if (!_scrollController.hasClients) return;

    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    if (keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight)) {
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(signal, (_) {
      if (!_scrollController.hasClients) return;
      if (_autoScrolling) _stopAutoScroll();
      final pos = _scrollController.position;
      final base = _smoothWheelTarget ?? pos.pixels;
      _smoothWheelTarget =
          (base + signal.scrollDelta.dy * 1.1).clamp(0.0, pos.maxScrollExtent);
      if (!_smoothScrollTicker.isActive) {
        _lastSmoothTickElapsed = Duration.zero;
        _smoothScrollTicker.start();
      }
    });
  }

  void _onImageDimensionResolved() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _imageSizeRevision++;
      });
    });
  }

  double _currentIntraChapterRatio(ReflowReaderSettings settings) {
    if (settings.mode == BookReflowMode.scroll) {
      if (!_scrollController.hasClients) return 0.0;
      final span = _findSpanForChapter(_chapterIndex);
      if (span != null) {
        final spanHeight = math.max(1.0, span.endY - span.startY);
        return ((_scrollController.offset - span.startY) / spanHeight)
            .clamp(0.0, 1.0);
      }
      if (_scrollController.position.maxScrollExtent > 0) {
        return (_scrollController.offset /
                _scrollController.position.maxScrollExtent)
            .clamp(0.0, 1.0);
      }
      return 0.0;
    }
    if (_paginatedPages.length > 1) {
      return (_pageIndexInChapter / (_paginatedPages.length - 1))
          .clamp(0.0, 1.0);
    }
    return 0.0;
  }

  double _currentOverallRatio(ReflowReaderSettings settings) {
    final book = _book;
    if (book == null || book.chapterCount == 0) return 0.0;
    return computeWeightedBookProgress(
      chapterWeights: book.chapterWeights,
      chapterCount: book.chapterCount,
      chapterIndex: _chapterIndex,
      intraChapterRatio: _currentIntraChapterRatio(settings),
    );
  }

  ({
    int currentVirtualPage,
    int totalVirtualPages,
    int estRemainingMinutes,
    int totalChars,
  }) _computeBookMetrics(ReflowReaderSettings settings) {
    final book = _book;
    if (book == null || book.chapterCount == 0) {
      return (
        currentVirtualPage: 1,
        totalVirtualPages: 1,
        estRemainingMinutes: 0,
        totalChars: 0,
      );
    }

    var rawWeightSum = 0;
    for (final w in book.chapterWeights) {
      rawWeightSum += w > 0 ? w : 600;
    }
    final isHtmlBook = widget.entry.item.subType == MediaSubType.epub ||
        widget.entry.item.subType == MediaSubType.mobi ||
        widget.entry.item.subType == MediaSubType.azw3;
    final approxTotalChars = isHtmlBook
        ? math.max(300, (rawWeightSum * 0.42).round())
        : math.max(300, rawWeightSum);

    final overall = _currentOverallRatio(settings);
    final int totalVirtualPages;
    final int currentVirtualPage;

    if (book.chapterCount == 1 &&
        settings.mode != BookReflowMode.scroll &&
        _paginatedPages.isNotEmpty) {
      totalVirtualPages = _paginatedPages.length;
      currentVirtualPage =
          (_pageIndexInChapter + 1).clamp(1, totalVirtualPages);
    } else {
      totalVirtualPages = math.max(
        book.chapterCount,
        (approxTotalChars / 550).ceil(),
      );
      currentVirtualPage =
          ((overall * (totalVirtualPages - 1)).round() + 1)
              .clamp(1, totalVirtualPages);
    }

    final remainingChars = ((1.0 - overall) * approxTotalChars).round();
    final estMinutes = remainingChars <= 80
        ? 0
        : math.max(1, (remainingChars / 300).ceil());

    return (
      currentVirtualPage: currentVirtualPage,
      totalVirtualPages: totalVirtualPages,
      estRemainingMinutes: estMinutes,
      totalChars: approxTotalChars,
    );
  }

  void _scheduleSaveProgress() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), _persistProgress);
  }

  Future<void> _persistProgress() async {
    final book = _book;
    if (book == null || book.chapterCount == 0) return;

    final settings = _reflowSettings;
    final intraRatio = _currentIntraChapterRatio(settings);
    final overallRatio = _currentOverallRatio(settings);

    final locator = ReflowBookLocator(
      chapterIndex:
          widget.onlineDetail?.originalIndex(_chapterIndex) ?? _chapterIndex,
      blockIndex: _anchorBlock,
      charOffset: _anchorOffset,
      readSeconds: _cumulativeReadSeconds,
    );
    final locatorStr = locator.toJsonString(
      currentSubPage: _pageIndexInChapter,
      readSecondsOverride: _cumulativeReadSeconds,
    );

    if (_isOnlineMode) {
      final detail = widget.onlineDetail!;
      final onlineRepo = _onlineProgressRepo;
      if (onlineRepo == null || detail.chapters.isEmpty) return;
      final idx = _chapterIndex.clamp(0, detail.chapters.length - 1);
      final ch = detail.chapters[idx];
      try {
        await onlineRepo.saveProgress(
          sourceUuid: detail.source.uuid,
          workKey: detail.detailUrl,
          mediaType: MediaType.book,
          workTitle: detail.title,
          coverUrl: detail.coverUrl,
          author: detail.author,
          chapterKey: ch.url,
          chapterTitle: ch.title,
          chapterIndex: detail.originalIndex(idx),
          pageIndex: _pageIndexInChapter,
          totalPages: detail.totalChapters,
          scrollFraction: intraRatio,
          progressRatio: detail.isOffline
              ? (detail.originalIndex(idx) + intraRatio) / detail.totalChapters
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
      pageIndex: _chapterIndex,
      totalPages: book.chapterCount,
      scrollFraction: intraRatio,
      progressRatio: overallRatio,
      locatorJson: locatorStr,
    );
  }

  ReflowReaderSettings get _reflowSettings => _cachedReflowSettings;

  void _updateSettings(ReflowReaderSettings next) {
    final prevMode = _reflowSettings.mode;
    if (next.mode != BookReflowMode.scroll && _autoScrolling) {
      _stopAutoScroll();
    }
    _cachedReflowSettings = next;
    ref.read(appSettingsProvider.notifier).updateReflowSettings(next);
    if (prevMode != BookReflowMode.scroll &&
        next.mode == BookReflowMode.scroll) {
      if (_chapter != null) {
        _scrollChapters
          ..clear()
          ..add(_chapter!);
        _lastScrollMetricsKey = '';
      }
      _scheduleScrollRestore();
    }
    _scheduleSaveProgress();
  }

  void _suspendSpeechFollow() {
    if (_followSpeech && ref.read(ttsPlaybackProvider).entry?.item.uuid == widget.entry.item.uuid) {
      setState(() => _followSpeech = false);
    }
  }

  ReflowTypography get _speechTypography => _buildTypography(_reflowSettings, ReaderWorkbenchPalette.fromSettings(_reflowSettings), Localizations.localeOf(context));

  int _speechDisplayOffset(ReflowBlock block, int offset) {
    var display = offset + (_speechTypography.indentOf(block) > 0 ? 1 : 0);
    var raw = 0;
    final runs = switch (block) {
      ReflowHeadingBlock(:final effectiveRuns) ||
      ReflowParagraphBlock(:final effectiveRuns) => effectiveRuns,
      _ => const <ReflowTextRun>[],
    };
    for (final run in runs) {
      if (raw > offset) break;
      if (run.isInlineImage) {
        display++;
      } else {
        raw += run.text.length;
      }
    }
    return display;
  }

  void _showTtsFlyout(
    ReaderWorkbenchPalette palette, {
    required bool speakingHere,
    required TtsPlaybackState speech,
    required SpeechAnchor? savedSpeechAnchor,
  }) {
    final l10n = AppLocalizations.of(context);
    final ctrl = ref.read(ttsPlaybackProvider.notifier);
    final engineLabel = switch (ctrl.profile.engine) {
      SpeechEngine.system => l10n.ttsEngineWindowsShort,
      SpeechEngine.openAi => SpeechRequest.isFishAudioEndpointString(
          ctrl.profile.endpoint,
        )
        ? 'Fish Audio'
        : l10n.ttsEngineOpenAiShort,
      SpeechEngine.legado => l10n.ttsEngineLegadoShort,
    };
    showReaderDropdownFlyout<void>(
      controller: _ttsFlyout,
      builder: (ctx) => AcrylicOverlayPanel(
        darkOverride: palette.isDark,
        padding: const EdgeInsets.all(10),
        child: SizedBox(
          width: 240,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                child: Row(
                  children: [
                    Icon(AppIcons.headphones, size: 14, color: palette.accent),
                    const SizedBox(width: 6),
                    Text(
                      l10n.ttsTitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.foreground,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.statsCardBg,
                        borderRadius: AppRadii.fullAll,
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        engineLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!speakingHere) ...[
                _TtsFlyoutActionTile(
                  key: const Key('tts_flyout_start_btn'),
                  icon: AppIcons.play,
                  label: l10n.ttsStartFromCurrent,
                  palette: palette,
                  primary: true,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    unawaited(_startSpeech());
                  },
                ),
                if (savedSpeechAnchor != null) ...[
                  const SizedBox(height: 6),
                  _TtsFlyoutActionTile(
                    key: const Key('tts_flyout_resume_btn'),
                    icon: AppIcons.history,
                    label: l10n.ttsResume,
                    trailing: l10n.chapterIndexLabel(
                      savedSpeechAnchor.chapter + 1,
                    ),
                    palette: palette,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      unawaited(_startSpeech(resume: true));
                    },
                  ),
                ],
              ] else ...[
                _TtsFlyoutActionTile(
                  key: const Key('tts_flyout_toggle_btn'),
                  icon: speech.playing ? AppIcons.pause : AppIcons.play,
                  label: speech.playing
                      ? l10n.ttsPauseReading
                      : l10n.ttsResumeReading,
                  palette: palette,
                  primary: true,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    unawaited(ctrl.toggle());
                  },
                ),
                const SizedBox(height: 6),
                _TtsFlyoutActionTile(
                  key: const Key('tts_flyout_stop_btn'),
                  icon: AppIcons.close,
                  label: l10n.ttsStop,
                  palette: palette,
                  danger: true,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    unawaited(ctrl.stop());
                  },
                ),
              ],
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 8),
                color: palette.border,
              ),
              _TtsFlyoutActionTile(
                key: const Key('tts_flyout_settings_btn'),
                icon: AppIcons.settings,
                label: l10n.ttsOpenSettings,
                palette: palette,
                onTap: () {
                  Navigator.of(ctx).pop();
                  showSpeechSettings(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startSpeech({SpeechAnchor? anchor, bool resume = false}) async {
    if (_book == null || _chapter == null) return;
    _stopAutoScroll();
    setState(() => _followSpeech = true);
    final blocks = _chapter!.blocks;
    final offset = _anchorBlock < blocks.length ? ReflowSelectionTracker.displayOffsetToRawOffset(blocks[_anchorBlock], _speechTypography, _anchorOffset) : 0;
    await ref.read(ttsPlaybackProvider.notifier).start(widget.entry, anchor ?? (chapter:_chapterIndex,block:_anchorBlock,offset:offset), online:widget.onlineDetail, encoding:_txtEncodingOverride, resume:resume);
  }

  void _followCurrentSpeech() {
    if (!_followSpeech || !widget.isActiveTab || _book == null) return;
    final speech = ref.read(ttsPlaybackProvider);
    final anchor = speech.chunk?.anchor;
    if (anchor == null || speech.entry?.item.uuid != widget.entry.item.uuid) return;
    if (_reflowSettings.mode == BookReflowMode.scroll) {
      final existingSpan = _findSpanForChapter(anchor.chapter);
      final targetChapter = existingSpan == null
          ? null
          : _scrollChapters
              .where((c) => c.chapterIndex == anchor.chapter)
              .firstOrNull;
      if (existingSpan != null && targetChapter != null) {
        if (anchor.block >= targetChapter.blocks.length) return;
        final display = _speechDisplayOffset(
          targetChapter.blocks[anchor.block],
          anchor.offset,
        );
        if (_chapterIndex != anchor.chapter) {
          setState(() {
            _chapterIndex = anchor.chapter;
            _chapter = targetChapter;
          });
        }
        _anchorBlock = anchor.block;
        _anchorOffset = display;
        if (_scrollController.hasClients && existingSpan.metrics.isNotEmpty) {
          final position = _scrollController.position;
          final top = existingSpan.startY +
              ReflowPaginator.scrollOffsetForLocator(
                existingSpan.metrics,
                anchor.block,
                display,
              );
          if (top < position.pixels ||
              top > position.pixels + position.viewportDimension * 0.78) {
            unawaited(
              _scrollController.animateTo(
                (top - 24).clamp(0.0, position.maxScrollExtent),
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
              ),
            );
          }
        }
        _scheduleSaveProgress();
        return;
      }
    }
    if (_chapter?.chapterIndex != anchor.chapter) {
      if (_loading && _chapterIndex == anchor.chapter) return;
      unawaited(
        _loadChapter(
          anchor.chapter,
          targetBlock: anchor.block,
          targetOffset: anchor.offset,
          speechFollow: true,
        ).then((_) {
          if (mounted && _chapter?.chapterIndex == anchor.chapter) {
            _followCurrentSpeech();
          }
        }),
      );
      return;
    }
    final blocks = _chapter!.blocks;
    if (anchor.block >= blocks.length) return;
    final block = blocks[anchor.block];
    final display = _speechDisplayOffset(block, anchor.offset);
    if (_reflowSettings.mode == BookReflowMode.scroll) {
      _anchorBlock = anchor.block;
      _anchorOffset = display;
      final span = _findSpanForChapter(anchor.chapter);
      if (span != null && _scrollController.hasClients && span.metrics.isNotEmpty) {
        final position = _scrollController.position;
        final top = span.startY +
            ReflowPaginator.scrollOffsetForLocator(
              span.metrics,
              anchor.block,
              display,
            );
        if (top < position.pixels ||
            top > position.pixels + position.viewportDimension * 0.78) {
          unawaited(
            _scrollController.animateTo(
              (top - 24).clamp(0.0, position.maxScrollExtent),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
            ),
          );
        }
      }
      _scheduleSaveProgress();
    } else if (_paginatedPages.isNotEmpty) {
      var page = ReflowPaginator.pageIndexForLocator(
        _paginatedPages,
        anchor.block,
        display,
      );
      if (_reflowSettings.mode == BookReflowMode.doublePage) page -= page % 2;
      _anchorBlock = anchor.block;
      _anchorOffset = display;
      if (page != _pageIndexInChapter) {
        setState(() => _pageIndexInChapter = page);
      }
      _scheduleSaveProgress();
    }
  }

  void _syncAnchorFromCurrentPage() {
    if (_pageIndexInChapter >= 0 &&
        _pageIndexInChapter < _paginatedPages.length) {
      final page = _paginatedPages[_pageIndexInChapter];
      _anchorBlock = page.firstBlock;
      _anchorOffset = page.firstOffset;
    }
  }

  void _nextPageOrChapter(ReflowReaderSettings settings) {
    _suspendSpeechFollow();
    final book = _book;
    if (book == null) return;

    if (settings.mode == BookReflowMode.scroll) {
      if (_scrollController.hasClients) {
        final pos = _scrollController.position;
        final base = _smoothWheelTarget ?? pos.pixels;
        _smoothWheelTarget =
            (base + pos.viewportDimension * 0.82).clamp(0.0, pos.maxScrollExtent);
        if (!_smoothScrollTicker.isActive) {
          _lastSmoothTickElapsed = Duration.zero;
          _smoothScrollTicker.start();
        }
      }
      return;
    }

    final step = settings.mode == BookReflowMode.doublePage ? 2 : 1;
    if (_pageIndexInChapter + step < _paginatedPages.length) {
      setState(() {
        _pageIndexInChapter += step;
        _syncAnchorFromCurrentPage();
      });
      _scheduleSaveProgress();
    } else if (_chapterIndex + 1 < book.chapterCount) {
      _loadChapter(_chapterIndex + 1);
    }
  }

  void _prevPageOrChapter(ReflowReaderSettings settings) {
    _suspendSpeechFollow();
    final book = _book;
    if (book == null) return;

    if (settings.mode == BookReflowMode.scroll) {
      if (_scrollController.hasClients) {
        final pos = _scrollController.position;
        if (pos.pixels <= 4 && _chapterIndex > 0) {
          _loadChapter(_chapterIndex - 1, jumpToEnd: true);
        } else {
          final base = _smoothWheelTarget ?? pos.pixels;
          _smoothWheelTarget = (base - pos.viewportDimension * 0.82)
              .clamp(0.0, pos.maxScrollExtent);
          if (!_smoothScrollTicker.isActive) {
            _lastSmoothTickElapsed = Duration.zero;
            _smoothScrollTicker.start();
          }
        }
      }
      return;
    }

    final step = settings.mode == BookReflowMode.doublePage ? 2 : 1;
    if (_pageIndexInChapter - step >= 0) {
      setState(() {
        _pageIndexInChapter -= step;
        _syncAnchorFromCurrentPage();
      });
      _scheduleSaveProgress();
    } else if (_pageIndexInChapter > 0) {
      setState(() {
        _pageIndexInChapter = 0;
        _syncAnchorFromCurrentPage();
      });
      _scheduleSaveProgress();
    } else if (_chapterIndex > 0) {
      _loadChapter(_chapterIndex - 1, jumpToEnd: true);
    }
  }

  String _extractExcerptAtAnchor() {
    final blocks = _chapter?.blocks;
    if (blocks == null || blocks.isEmpty) return '';

    final startIdx = _anchorBlock.clamp(0, blocks.length - 1);
    for (var i = startIdx; i < blocks.length; i++) {
      final b = blocks[i];
      if (b is ReflowParagraphBlock && b.text.isNotEmpty) {
        var rawStart = 0;
        if (i == startIdx && _anchorOffset > 0) {
          final adjusted = b.isQuote ? _anchorOffset : _anchorOffset - 1;
          rawStart = adjusted.clamp(0, b.text.length);
        }
        final tail = b.text.substring(rawStart).trim();
        if (tail.isNotEmpty) {
          return tail.length > 64 ? '${tail.substring(0, 64)}…' : tail;
        }
      } else if (b is ReflowHeadingBlock && i != startIdx && b.text.isNotEmpty) {
        return b.text;
      }
    }
    return '';
  }

  void _clearActiveSelection() {
    _activeSelectionRegion?.clearSelection();
    if (_selectedTextNotifier.value.isNotEmpty) {
      _selectedTextNotifier.value = '';
    }
  }

  String _currentSelectedText() {
    final tracked = _selectionTracker.extractSelectedPlainText().trim();
    if (tracked.isNotEmpty) return tracked;
    return _selectedTextNotifier.value.trim();
  }

  ReflowChapterContent? _loadedChapterByIndex(int chIdx) {
    if (_chapter?.chapterIndex == chIdx) return _chapter;
    for (final c in _scrollChapters) {
      if (c.chapterIndex == chIdx) return c;
    }
    return null;
  }

  String _textForRanges(List<ReflowHighlightRange> ranges) {
    final merged = mergeHighlightRanges(ranges);
    if (merged.isEmpty) return '';
    final byBlock = <(int, int), List<String>>{};
    for (final r in merged) {
      final ch = _loadedChapterByIndex(r.chapterIndex);
      if (ch == null || r.blockIndex < 0 || r.blockIndex >= ch.blocks.length) {
        continue;
      }
      final b = ch.blocks[r.blockIndex];
      final raw = switch (b) {
        ReflowParagraphBlock(:final text) => text,
        ReflowHeadingBlock(:final text) => text,
        _ => '',
      };
      final s = r.start.clamp(0, raw.length);
      final e = r.end.clamp(0, raw.length);
      if (e > s) {
        byBlock
            .putIfAbsent((r.chapterIndex, r.blockIndex), () => [])
            .add(raw.substring(s, e));
      }
    }
    if (byBlock.isEmpty) return '';
    final keys = byBlock.keys.toList()
      ..sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
    return [for (final k in keys) byBlock[k]!.join()].join('\n').trim();
  }

  static bool _legacyExcerptCovers(String saved, String query) {
    final s = saved.trim().toLowerCase();
    final q = query.trim().toLowerCase();
    if (s.isEmpty || q.isEmpty) return false;
    return s == q || s.contains(q);
  }

  static bool _legacyMatchesForRemoval(String saved, String query) {
    final s = saved.trim().toLowerCase();
    final q = query.trim().toLowerCase();
    if (s.isEmpty || q.isEmpty) return false;
    if (s == q || s.contains(q) || q.contains(s)) return true;
    for (final line in q.split('\n')) {
      final t = line.trim();
      if (t.isNotEmpty && (s == t || s.contains(t) || t.contains(s))) {
        return true;
      }
    }
    return false;
  }

  bool _isSelectionHighlighted(
    List<dynamic> bookmarks,
    String rawText,
    List<ReflowHighlightRange> selRanges,
  ) {
    final existingRanges = <ReflowHighlightRange>[];
    final legacyExcerpts = <String>[];
    for (final bm in bookmarks) {
      final loc = ReflowBookLocator.fromSaved(
        locatorJson: bm.locatorJson as String?,
        fallbackChapter: bm.pageIndex as int,
      );
      if (!loc.isHighlight) continue;
      if (loc.highlightRanges.isNotEmpty) {
        existingRanges.addAll(loc.highlightRanges);
      } else {
        final ex = (bm.excerpt as String).trim();
        if (ex.isNotEmpty) legacyExcerpts.add(ex);
      }
    }
    if (selRanges.isNotEmpty &&
        areHighlightRangesCovered(selRanges, existingRanges)) {
      return true;
    }
    if (rawText.isNotEmpty &&
        legacyExcerpts.any((h) => _legacyExcerptCovers(h, rawText))) {
      return true;
    }
    if (selRanges.isEmpty && rawText.isNotEmpty) {
      for (final bm in bookmarks) {
        final loc = ReflowBookLocator.fromSaved(
          locatorJson: bm.locatorJson as String?,
          fallbackChapter: bm.pageIndex as int,
        );
        if (loc.isHighlight &&
            _legacyExcerptCovers(bm.excerpt as String, rawText)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<void> _copySelectedText([String? overrideText]) async {
    final text = (overrideText ?? _currentSelectedText()).trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _clearActiveSelection();
    if (!mounted) return;
    showModernToast(
      context,
      title: AppLocalizations.of(context).readerCopyText,
      message: AppLocalizations.of(context).readerCopiedToast,
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _bookmarkSelectedText({
    String? overrideText,
    List<ReflowHighlightRange>? overrideRanges,
    bool asHighlight = false,
  }) async {
    if (asHighlight && _togglingHighlight) return;
    final selRanges = mergeHighlightRanges(
      overrideRanges ?? _selectionTracker.extractSelectedRanges(),
    );
    final raw = (overrideText ?? _currentSelectedText()).trim();
    if (raw.isEmpty && selRanges.isEmpty) return;

    if (asHighlight) _togglingHighlight = true;
    try {
      final l10n = AppLocalizations.of(context);
      if (_reflowSettings.mode == BookReflowMode.scroll) {
        _updateAnchorFromScroll();
      }
      final effectiveRaw =
          raw.isNotEmpty ? raw : _textForRanges(selRanges);
      if (effectiveRaw.isEmpty && selRanges.isEmpty) return;

      final repo = ref.read(bookmarkRepositoryProvider);

      if (asHighlight) {
        final bookmarks = ref
                .read(bookBookmarksProvider(widget.entry.item.uuid))
                .asData
                ?.value ??
            const [];
        final alreadyHighlighted = _isSelectionHighlighted(
          bookmarks,
          effectiveRaw,
          selRanges,
        );

        if (alreadyHighlighted) {
          // Remove highlight: delete EVERY overlapping/matching highlight row
          // (never just firstOrNull) and subtract selected sub-ranges cleanly
          // so partial un-highlighting keeps non-selected ends intact.
          for (final bm in bookmarks) {
            final loc = ReflowBookLocator.fromSaved(
              locatorJson: bm.locatorJson,
              fallbackChapter: bm.pageIndex,
            );
            if (!loc.isHighlight) continue;

            if (loc.highlightRanges.isNotEmpty) {
              final overlaps = selRanges.isNotEmpty
                  ? loc.highlightRanges.any(
                      (r) => selRanges.any((s) => r.strictlyOverlaps(s)),
                    )
                  : _legacyMatchesForRemoval(bm.excerpt, effectiveRaw);
              if (!overlaps) continue;

              await repo.softDeleteBookmark(bm.uuid);
              if (selRanges.isNotEmpty) {
                final remaining = subtractHighlightRanges(
                  loc.highlightRanges,
                  selRanges,
                );
                if (remaining.isNotEmpty) {
                  final remText = _textForRanges(remaining);
                  final remExcerpt = remText.length > 240
                      ? remText.substring(0, 240).trim()
                      : remText;
                  final first = remaining.first;
                  final ch = _loadedChapterByIndex(first.chapterIndex);
                  final title = (ch?.title.trim().isNotEmpty ?? false)
                      ? ch!.title.trim()
                      : l10n.readerChapterNumber(first.chapterIndex + 1);
                  final remLocator = ReflowBookLocator(
                    chapterIndex: first.chapterIndex,
                    blockIndex: first.blockIndex,
                    charOffset: first.start,
                    readSeconds: _cumulativeReadSeconds,
                    isHighlight: true,
                    highlightRanges: remaining,
                  );
                  await repo.addBookmark(
                    mediaItemUuid: widget.entry.item.uuid,
                    chapterUuid: _onlineBookmarkChapter(first.chapterIndex),
                    title: title,
                    excerpt: remExcerpt.isNotEmpty ? remExcerpt : bm.excerpt,
                    pageIndex: first.chapterIndex,
                    locatorJson: remLocator.toJsonString(
                      currentSubPage: _pageIndexInChapter,
                    ),
                  );
                }
              }
            } else if (_legacyMatchesForRemoval(bm.excerpt, effectiveRaw)) {
              await repo.softDeleteBookmark(bm.uuid);
            }
          }
          _clearActiveSelection();
          return;
        }

        // Adding/extending highlight: merge any overlapping or touching
        // highlight ranges into ONE clean record so repeated highlights never
        // stack duplicates.
        final absorbedRanges = <ReflowHighlightRange>[...selRanges];
        final touchedChapters = {
          for (final r in selRanges) r.chapterIndex,
          if (selRanges.isEmpty) _chapterIndex,
        };
        for (final bm in bookmarks) {
          final loc = ReflowBookLocator.fromSaved(
            locatorJson: bm.locatorJson,
            fallbackChapter: bm.pageIndex,
          );
          if (!loc.isHighlight) continue;
          if (loc.highlightRanges.isNotEmpty && selRanges.isNotEmpty) {
            final touches = loc.highlightRanges.any(
              (r) => selRanges.any((s) => r.overlapsOrTouches(s)),
            );
            if (touches) {
              absorbedRanges.addAll(loc.highlightRanges);
              await repo.softDeleteBookmark(bm.uuid);
            }
          } else if (loc.highlightRanges.isEmpty &&
              touchedChapters.contains(loc.chapterIndex) &&
              _legacyMatchesForRemoval(bm.excerpt, effectiveRaw)) {
            await repo.softDeleteBookmark(bm.uuid);
          }
        }

        final mergedRanges = mergeHighlightRanges(absorbedRanges);
        final mergedRaw = mergedRanges.isNotEmpty
            ? (_textForRanges(mergedRanges).isNotEmpty
                ? _textForRanges(mergedRanges)
                : effectiveRaw)
            : effectiveRaw;
        final excerpt = mergedRaw.length > 240
            ? mergedRaw.substring(0, 240).trim()
            : mergedRaw;

        final anchorCh = mergedRanges.isNotEmpty
            ? mergedRanges.first.chapterIndex
            : _chapterIndex;
        final chObj = _loadedChapterByIndex(anchorCh) ?? _chapter;
        final chapterTitle = (chObj?.title.trim().isNotEmpty ?? false)
            ? chObj!.title.trim()
            : l10n.readerChapterNumber(anchorCh + 1);

        final targetBlock = mergedRanges.isNotEmpty
            ? mergedRanges.first.blockIndex
            : _anchorBlock;
        final targetOffset = mergedRanges.isNotEmpty
            ? mergedRanges.first.start
            : _anchorOffset;

        final locator = ReflowBookLocator(
          chapterIndex: anchorCh,
          blockIndex: targetBlock,
          charOffset: targetOffset,
          readSeconds: _cumulativeReadSeconds,
          isHighlight: true,
          highlightRanges: mergedRanges,
        );

        await repo.addBookmark(
          mediaItemUuid: widget.entry.item.uuid,
          chapterUuid: _onlineBookmarkChapter(anchorCh),
          title: chapterTitle,
          excerpt: excerpt,
          pageIndex: anchorCh,
          locatorJson: locator.toJsonString(currentSubPage: _pageIndexInChapter),
        );
        _clearActiveSelection();
        if (!mounted) return;
        showModernToast(
          context,
          title: l10n.readerHighlightText,
          message: l10n.readerHighlightAddedToast,
          severity: ModernToastSeverity.success,
          duration: const Duration(seconds: 2),
        );
        return;
      }

      // Non-highlight excerpt bookmark
      final excerpt = effectiveRaw.length > 180
          ? effectiveRaw.substring(0, 180).trim()
          : effectiveRaw;
      final anchorCh =
          selRanges.isNotEmpty ? selRanges.first.chapterIndex : _chapterIndex;
      final chObj = _loadedChapterByIndex(anchorCh) ?? _chapter;
      final chapterTitle = (chObj?.title.trim().isNotEmpty ?? false)
          ? chObj!.title.trim()
          : l10n.readerChapterNumber(anchorCh + 1);

      var targetBlock =
          selRanges.isNotEmpty ? selRanges.first.blockIndex : _anchorBlock;
      var targetOffset =
          selRanges.isNotEmpty ? selRanges.first.start : _anchorOffset;
      if (selRanges.isEmpty) {
        final blocks = _chapter?.blocks;
        if (blocks != null) {
          final lowerNeedle = excerpt.toLowerCase();
          for (var i = 0; i < blocks.length; i++) {
            final b = blocks[i];
            final bText = switch (b) {
              ReflowParagraphBlock(:final text) => text,
              ReflowHeadingBlock(:final text) => text,
              _ => '',
            };
            final hit = bText.toLowerCase().indexOf(lowerNeedle);
            if (hit >= 0) {
              targetBlock = i;
              targetOffset = hit;
              break;
            }
          }
        }
      }

      final locator = ReflowBookLocator(
        chapterIndex: anchorCh,
        blockIndex: targetBlock,
        charOffset: targetOffset,
        readSeconds: _cumulativeReadSeconds,
        isHighlight: false,
      );

      await repo.addBookmark(
        mediaItemUuid: widget.entry.item.uuid,
        chapterUuid: _onlineBookmarkChapter(anchorCh),
        title: chapterTitle,
        excerpt: excerpt,
        pageIndex: anchorCh,
        locatorJson: locator.toJsonString(currentSubPage: _pageIndexInChapter),
      );
      _clearActiveSelection();
      if (!mounted) return;
      showModernToast(
        context,
        title: l10n.readerBookmarkSelected,
        message: excerpt,
        severity: ModernToastSeverity.success,
        duration: const Duration(seconds: 2),
      );
    } finally {
      if (asHighlight) _togglingHighlight = false;
    }
  }

  void _searchSelectedText([String? overrideText]) {
    final text = (overrideText ?? _currentSelectedText()).trim();
    if (text.isEmpty) return;
    final firstLine = text.split('\n').first.trim();
    final seed = firstLine.isNotEmpty ? firstLine : text;
    final query = seed.length > 60 ? seed.substring(0, 60).trim() : seed;
    _clearActiveSelection();
    _searchController.text = query;
    setState(() {
      _immersiveMode = false;
      _pinRightSidebar = true;
      _rightTab = _RightInspectorTab.search;
      _activeHighlightQuery = query;
    });
    _runFullBookSearch(query);
  }

  Future<void> _addBookmark() async {
    final l10n = AppLocalizations.of(context);
    if (_reflowSettings.mode == BookReflowMode.scroll) {
      _updateAnchorFromScroll();
    }
    final chapterTitle = (_chapter?.title.trim().isNotEmpty ?? false)
        ? _chapter!.title.trim()
        : l10n.readerChapterNumber(_chapterIndex + 1);
    final shortExcerpt = _extractExcerptAtAnchor();
    final locator = ReflowBookLocator(
      chapterIndex: _chapterIndex,
      blockIndex: _anchorBlock,
      charOffset: _anchorOffset,
      readSeconds: _cumulativeReadSeconds,
    );

    await ref.read(bookmarkRepositoryProvider).addBookmark(
          mediaItemUuid: widget.entry.item.uuid,
          chapterUuid: _onlineBookmarkChapter(_chapterIndex),
          title: chapterTitle,
          excerpt: shortExcerpt,
          pageIndex: _chapterIndex,
          locatorJson: locator.toJsonString(currentSubPage: _pageIndexInChapter),
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.readerAddBookmark,
      message: shortExcerpt.isNotEmpty ? shortExcerpt : chapterTitle,
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _runFullBookSearch(String rawQuery) async {
    final query = rawQuery.trim();
    final book = _book;
    if (query.isEmpty || book == null) {
      setState(() {
        _lastSearchQuery = '';
        _activeHighlightQuery = null;
        _searchResults = const [];
        _searchingBook = false;
      });
      return;
    }

    setState(() {
      _searchingBook = true;
      _lastSearchQuery = query;
      _searchResults = const [];
    });

    final lowerQuery = query.toLowerCase();
    final matches = <_BookSearchMatch>[];
    const maxMatches = 80;

    final l10n = AppLocalizations.of(context);
    for (var chIdx = 0;
        chIdx < book.chapterCount && matches.length < maxMatches;
        chIdx++) {
      if (!mounted || _lastSearchQuery != query) return;
      final content = chIdx == _chapterIndex && _chapter != null
          ? _chapter!
          : await book.loadChapter(chIdx);
      final chapterTitle = content.title.trim().isNotEmpty
          ? content.title.trim()
          : l10n.readerChapterNumber(chIdx + 1);

      for (var bIdx = 0;
          bIdx < content.blocks.length && matches.length < maxMatches;
          bIdx++) {
        final b = content.blocks[bIdx];
        final text = switch (b) {
          ReflowHeadingBlock(:final text) => text,
          ReflowParagraphBlock(:final text) => text,
          ReflowTableBlock(:final plainText) => plainText,
          _ => '',
        };
        if (text.isEmpty) continue;
        final hitPos = text.toLowerCase().indexOf(lowerQuery);
        if (hitPos >= 0) {
          final snippetStart = math.max(0, hitPos - 18);
          final snippetEnd = math.min(text.length, hitPos + query.length + 34);
          final prefix = snippetStart > 0 ? '…' : '';
          final suffix = snippetEnd < text.length ? '…' : '';
          final hasIndentPlaceholder = b is ReflowParagraphBlock &&
              !b.isQuote &&
              !b.isPreformatted &&
              !b.isCentered &&
              !(b.boxStyle?.noFirstLineIndent ?? false);

          matches.add(
            _BookSearchMatch(
              chapterIndex: chIdx,
              chapterTitle: chapterTitle,
              blockIndex: bIdx,
              charOffset: hitPos + (hasIndentPlaceholder ? 1 : 0),
              snippet: '$prefix${text.substring(snippetStart, snippetEnd)}$suffix',
            ),
          );
        }
      }
    }

    if (!mounted || _lastSearchQuery != query) return;
    setState(() {
      _searchingBook = false;
      _searchResults = matches;
    });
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
    await _persistProgress();
    if (!mounted) return;
    if (widget.tabBarConfig != null) {
      widget.tabBarConfig!.onCloseTab(widget.entry.item.uuid);
    } else {
      Navigator.of(context).pop();
    }
  }

  bool _isEditableTextFocused() {
    final primaryCtx = FocusManager.instance.primaryFocus?.context;
    if (primaryCtx == null) return false;
    return primaryCtx.widget is EditableText ||
        primaryCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _anyFlyoutOpen() =>
      _fontFlyout.isOpen ||
      _fontSizeFlyout.isOpen ||
      _lineHeightFlyout.isOpen ||
      _letterSpacingFlyout.isOpen ||
      _paraSpacingFlyout.isOpen ||
      _widthFlyout.isOpen ||
      _encodingFlyout.isOpen ||
      _colorThemeFlyout.isOpen ||
      _autoScrollFlyout.isOpen;

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !widget.isActiveTab) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (_anyFlyoutOpen()) return false;

    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) return false;
    if (HardwareKeyboard.instance.isAltPressed) return false;

    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final ctrlHeld = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    final shiftHeld = keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
    final key = event.logicalKey;

    if (ctrlHeld &&
        key == LogicalKeyboardKey.keyC &&
        _currentSelectedText().isNotEmpty) {
      if (isRepeat) return true;
      _copySelectedText();
      return true;
    }

    // Ctrl+F works even when another control is focused: open full-book search.
    if (ctrlHeld && key == LogicalKeyboardKey.keyF) {
      if (isRepeat) return true;
      setState(() {
        _immersiveMode = false;
        _pinRightSidebar = true;
        _rightTab = _RightInspectorTab.search;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchInputFocusNode.requestFocus();
      });
      return true;
    }

    if (ctrlHeld && key == LogicalKeyboardKey.keyW) {
      if (isRepeat) return true;
      _closeCurrentOrExit();
      return true;
    }

    if (ctrlHeld && key == LogicalKeyboardKey.tab) {
      if (isRepeat) return true;
      final cfg = widget.tabBarConfig;
      if (cfg != null && cfg.tabs.length > 1) {
        final curIdx =
            cfg.tabs.indexWhere((t) => t.id == cfg.activeTabId);
        if (curIdx >= 0) {
          final nextIdx = shiftHeld
              ? (curIdx - 1 + cfg.tabs.length) % cfg.tabs.length
              : (curIdx + 1) % cfg.tabs.length;
          cfg.onSelectTab(cfg.tabs[nextIdx].id);
        }
      }
      return true;
    }

    if (_isEditableTextFocused()) {
      if (key == LogicalKeyboardKey.escape) {
        _focusNode.requestFocus();
        return true;
      }
      return false;
    }

    final settings = _reflowSettings;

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
    if (key == LogicalKeyboardKey.space) {
      if (shiftHeld) {
        _prevPageOrChapter(settings);
      } else {
        _nextPageOrChapter(settings);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.arrowDown) {
      _nextPageOrChapter(settings);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.arrowUp) {
      _prevPageOrChapter(settings);
      return true;
    }
    if (key == LogicalKeyboardKey.keyA &&
        !isRepeat &&
        !ctrlHeld &&
        settings.mode == BookReflowMode.scroll) {
      _toggleAutoScroll();
      return true;
    }
    return false;
  }

  // ---- Direct Ribbon Bottom Dropdown Menus ----

  void _showFontFlyout(ReaderWorkbenchPalette palette, bool isZh) {
    showReaderDropdownFlyout<void>(
      controller: _fontFlyout,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final s =
              ref.watch(appSettingsProvider).asData?.value.reflowSettings ??
                  const ReflowReaderSettings();
          return AcrylicOverlayPanel(
            darkOverride: palette.isDark,
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: 200,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final opt in _fontOptions)
                    ListTile.selectable(
                      selected: s.fontFamily == opt.family,
                      title: Text(
                        isZh ? opt.zhName : opt.enName,
                        style: TextStyle(
                          fontFamily: opt.family,
                          color: palette.foreground,
                          fontSize: 13,
                        ),
                      ),
                      onPressed: () {
                        _updateSettings(s.copyWith(fontFamily: opt.family));
                        Navigator.of(ctx).pop();
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showEncodingFlyout(ReaderWorkbenchPalette palette, bool isZh) {
    showReaderDropdownFlyout<void>(
      controller: _encodingFlyout,
      builder: (ctx) => AcrylicOverlayPanel(
        darkOverride: palette.isDark,
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 210,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: Text(
                  AppLocalizations.of(context).txtEncodingDetected(
                    _book?.detectedEncoding ?? AppLocalizations.of(context).readerAutoLabel,
                  ),
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 11.5,
                  ),
                ),
              ),
              ListTile.selectable(
                selected: _txtEncodingOverride == null,
                title: Text(
                  AppLocalizations.of(context).autoDetect,
                  style: TextStyle(color: palette.foreground, fontSize: 12.5),
                ),
                onPressed: () {
                  setState(() => _txtEncodingOverride = null);
                  Navigator.of(ctx).pop();
                  _openBook(txtEncoding: null);
                },
              ),
              for (final enc in const [
                TextEncoding.utf8,
                TextEncoding.gbk,
                TextEncoding.big5,
                TextEncoding.shiftJis,
                TextEncoding.utf16le,
                TextEncoding.utf16be,
              ])
                ListTile.selectable(
                  selected: _txtEncodingOverride == enc,
                  title: Text(
                    enc.label,
                    style: TextStyle(color: palette.foreground, fontSize: 12.5),
                  ),
                  onPressed: () {
                    setState(() => _txtEncodingOverride = enc);
                    Navigator.of(ctx).pop();
                    _openBook(txtEncoding: enc);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showColorThemeFlyout(ReaderWorkbenchPalette palette) {
    showReaderDropdownFlyout<void>(
      controller: _colorThemeFlyout,
      placement: FlyoutPlacementMode.bottomRight,
      builder: (ctx) => ReaderColorThemeFlyout(palette: palette),
    );
  }

  void _showSliderPresetFlyout({
    required FlyoutController controller,
    required ReaderWorkbenchPalette palette,
    required String title,
    required double Function(ReflowReaderSettings s) getValue,
    required String Function(double v) formatValue,
    required double min,
    required double max,
    required int divisions,
    required List<({String label, double value})> presets,
    required ReflowReaderSettings Function(ReflowReaderSettings s, double v)
        applyValue,
  }) {
    showReaderDropdownFlyout<void>(
      controller: controller,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final s =
              ref.watch(appSettingsProvider).asData?.value.reflowSettings ??
                  const ReflowReaderSettings();
          final current = getValue(s).clamp(min, max);
          return AcrylicOverlayPanel(
            darkOverride: palette.isDark,
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: 256,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: palette.foreground,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formatValue(current),
                        style: TextStyle(
                          color: palette.accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Slider(
                    value: current,
                    min: min,
                    max: max,
                    divisions: divisions,
                    onChanged: (v) => _updateSettings(applyValue(s, v)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in presets)
                        GestureDetector(
                          onTap: () => _updateSettings(applyValue(s, p.value)),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: (current - p.value).abs() < 0.06
                                  ? palette.activeItemBg
                                  : palette.statsCardBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: (current - p.value).abs() < 0.06
                                    ? palette.accent
                                    : palette.border,
                              ),
                            ),
                            child: Text(
                              p.label,
                              style: TextStyle(
                                color: (current - p.value).abs() < 0.06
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
          );
        },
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
      _scrollUiSyncThrottle?.cancel();
      _saveDebounce?.cancel();
      _persistProgress();
      _book?.close();
    }
    _smoothScrollTicker.dispose();
    _autoScrollTicker.dispose();
    _autoScrollFlyout.dispose();
    _ttsFlyout.dispose();
    _progressUiTick.dispose();
    _selectedTextNotifier.dispose();
    _isDraggingSelectionNotifier.dispose();
    _selectionAnchorTick.dispose();
    _selectionTracker.clear();
    _scrollController.dispose();
    _tocScrollController.dispose();
    _searchController.dispose();
    _searchInputFocusNode.dispose();
    _fontFlyout.dispose();
    _fontSizeFlyout.dispose();
    _lineHeightFlyout.dispose();
    _letterSpacingFlyout.dispose();
    _paraSpacingFlyout.dispose();
    _widthFlyout.dispose();
    _encodingFlyout.dispose();
    _colorThemeFlyout.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isHostedTab) {
      return BookReaderWorkspacePage(
        initialEntry: widget.entry,
        initialBookmark: widget.initialBookmark,
        initialTxtEncoding: widget.initialTxtEncoding,
      );
    }

    final l10n = AppLocalizations.of(context);
    final speech = ref.watch(ttsPlaybackProvider);
    final speakingHere = speech.entry?.item.uuid == widget.entry.item.uuid;
    final savedSpeechAnchor = ref
        .watch(speechPositionProvider(widget.entry.item.uuid))
        .asData
        ?.value;
    ref.listen(ttsPlaybackProvider.select((value) => value.chunk), (_, chunk) {
      if (chunk != null) WidgetsBinding.instance.addPostFrameCallback((_) { if(mounted) _followCurrentSpeech(); });
    });
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';
    final isTxt = widget.entry.item.subType == MediaSubType.txt;

    final settings =
        ref.watch(appSettingsProvider).asData?.value.reflowSettings ??
            const ReflowReaderSettings();
    _cachedReflowSettings = settings;

    final palette = ReaderWorkbenchPalette.fromSettings(settings);
    final totalChapters = _book?.chapterCount ?? 0;
    // Bookmarks (chapter/page/passage markers) work identically for BOTH local
    // and online books, keyed by `widget.entry.item.uuid` (distinct from online-only Favorites).
    final bookmarks =
        ref.watch(bookBookmarksProvider(widget.entry.item.uuid)).asData?.value ??
            const [];
    final hasCurrentChapterBookmark =
        bookmarks.any((bm) => bm.pageIndex == _chapterIndex);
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
        autoHidePanels: settings.autoHidePanels,
        pinLeftSidebar: _pinLeftSidebar,
        pinRightSidebar: _pinRightSidebar,
        onUnpinLeftSidebar: () => setState(() => _pinLeftSidebar = false),
        onUnpinRightSidebar: () => setState(() => _pinRightSidebar = false),
        onLeftSidebarVisibilityChanged: (visible) {
          _leftTocVisible = visible;
          if (visible) {
            _lastSyncedTocRowIndex = -1;
            if (mounted) setState(() {});
          }
        },
        keepRightSidebarOpenWhenFocused: _searchInputFocused,
        showFloatingAudio: widget.isActiveTab && !speakingHere,
        ribbonLeading: [
          ReaderToolbarDropdownChip(
            key: const Key('reader_toolbar_tts_btn'),
            leadingIcon: speakingHere && speech.playing
                ? AppIcons.volume
                : AppIcons.headphones,
            label: l10n.ttsTitle,
            palette: palette,
            controller: _ttsFlyout,
            active: speakingHere,
            tooltip: l10n.ttsTitle,
            onPressed: _book == null
                ? null
                : () => _showTtsFlyout(
                      palette,
                      speakingHere: speakingHere,
                      speech: speech,
                      savedSpeechAnchor: savedSpeechAnchor,
                    ),
          ),
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarIconButton(
            icon: AppIcons.back,
            palette: palette,
            tooltip: l10n.readerPrevChapter,
            onPressed: _chapterIndex > 0
                ? () => _loadChapter(_chapterIndex - 1)
                : null,
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.forward,
            palette: palette,
            tooltip: l10n.readerNextChapter,
            onPressed: _chapterIndex + 1 < totalChapters
                ? () => _loadChapter(_chapterIndex + 1)
                : null,
          ),
          const SizedBox(width: 2),
          ReaderToolbarIconButton(
            key: const Key('reader_toolbar_bookmark_btn'),
            icon: hasCurrentChapterBookmark
                ? AppIcons.bookmarkFilled
                : AppIcons.bookmark,
            palette: palette,
            active: hasCurrentChapterBookmark,
            tooltip: l10n.readerAddBookmark,
            onPressed: _addBookmark,
          ),
          if (_isOnlineMode && _nextChapterPreloaded) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: l10n.odNextChapterPreloaded,
              child: Container(
                key: const Key('online_book_next_preloaded_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.activeItemBg,
                  borderRadius: AppRadii.fullAll,
                  border: Border.all(
                    color: palette.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.flash, size: 11.5, color: palette.accent),
                    const SizedBox(width: 4),
                    Text(
                      l10n.odNextChapterPreloaded,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: palette.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarIconButton(
            icon: AppIcons.panelLeft,
            palette: palette,
            active: _pinLeftSidebar,
            tooltip: AppLocalizations.of(context).pinAutoHideContents,
            onPressed: () =>
                setState(() => _pinLeftSidebar = !_pinLeftSidebar),
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.panelRight,
            palette: palette,
            active: _pinRightSidebar,
            tooltip: AppLocalizations.of(context).pinAutoHideInspector,
            onPressed: () =>
                setState(() => _pinRightSidebar = !_pinRightSidebar),
          ),
        ],
        ribbonCenter: [
          ReaderToolbarDropdownChip(
            leadingText: 'Aa',
            label: AppLocalizations.of(context).font,
            palette: palette,
            controller: _fontFlyout,
            onPressed: () => _showFontFlyout(palette, isZh),
          ),
          ReaderToolbarDropdownChip(
            leadingText: 'A^',
            label: AppLocalizations.of(context).size,
            palette: palette,
            controller: _fontSizeFlyout,
            onPressed: () => _showSliderPresetFlyout(
              controller: _fontSizeFlyout,
              palette: palette,
              title: AppLocalizations.of(context).fontSize2,
              getValue: (s) => s.fontSize,
              formatValue: (v) => '${v.round()} px',
              min: 14,
              max: 32,
              divisions: 18,
              presets: const [
                (label: '15', value: 15),
                (label: '17', value: 17),
                (label: '18', value: 18),
                (label: '20', value: 20),
                (label: '22', value: 22),
                (label: '26', value: 26),
              ],
              applyValue: (s, v) => s.copyWith(fontSize: v),
            ),
          ),
          ReaderToolbarDropdownChip(
            leadingIcon: AppIcons.lineSpacing,
            label: AppLocalizations.of(context).line,
            palette: palette,
            controller: _lineHeightFlyout,
            onPressed: () => _showSliderPresetFlyout(
              controller: _lineHeightFlyout,
              palette: palette,
              title: AppLocalizations.of(context).lineHeight2,
              getValue: (s) => s.lineHeight,
              formatValue: (v) => v.toStringAsFixed(2),
              min: 1.3,
              max: 2.4,
              divisions: 22,
              presets: const [
                (label: '1.4', value: 1.4),
                (label: '1.6', value: 1.6),
                (label: '1.8', value: 1.8),
                (label: '2.0', value: 2.0),
                (label: '2.2', value: 2.2),
              ],
              applyValue: (s, v) => s.copyWith(lineHeight: v),
            ),
          ),
          ReaderToolbarDropdownChip(
            leadingIcon: AppIcons.fitContent,
            label: AppLocalizations.of(context).tracking,
            palette: palette,
            controller: _letterSpacingFlyout,
            onPressed: () => _showSliderPresetFlyout(
              controller: _letterSpacingFlyout,
              palette: palette,
              title: AppLocalizations.of(context).letterSpacing,
              getValue: (s) => s.letterSpacing,
              formatValue: (v) => '${v.toStringAsFixed(1)} px',
              min: 0.0,
              max: 2.4,
              divisions: 24,
              presets: [
                (label: AppLocalizations.of(context).ui00, value: 0.0),
                (label: AppLocalizations.of(context).ui03, value: 0.3),
                (label: AppLocalizations.of(context).ui08, value: 0.8),
                (label: AppLocalizations.of(context).ui14, value: 1.4),
              ],
              applyValue: (s, v) => s.copyWith(letterSpacing: v),
            ),
          ),
          ReaderToolbarDropdownChip(
            leadingText: '↕',
            label: AppLocalizations.of(context).para,
            palette: palette,
            controller: _paraSpacingFlyout,
            onPressed: () => _showSliderPresetFlyout(
              controller: _paraSpacingFlyout,
              palette: palette,
              title: AppLocalizations.of(context).paragraphSpacing,
              getValue: (s) => s.paragraphSpacing,
              formatValue: (v) => '${v.round()} px',
              min: 6.0,
              max: 34.0,
              divisions: 28,
              presets: [
                (label: AppLocalizations.of(context).ui10, value: 10.0),
                (label: AppLocalizations.of(context).ui16, value: 16.0),
                (label: AppLocalizations.of(context).ui22, value: 22.0),
                (label: AppLocalizations.of(context).ui28, value: 28.0),
              ],
              applyValue: (s, v) => s.copyWith(paragraphSpacing: v),
            ),
          ),
          ReaderToolbarDropdownChip(
            leadingIcon: AppIcons.bidirectionalWidth,
            label: AppLocalizations.of(context).width,
            palette: palette,
            controller: _widthFlyout,
            onPressed: () => _showSliderPresetFlyout(
              controller: _widthFlyout,
              palette: palette,
              title: AppLocalizations.of(context).readingWidth,
              getValue: (s) => s.maxColumnWidth,
              formatValue: (v) => '${v.round()} px',
              min: 520.0,
              max: 1280.0,
              divisions: 38,
              presets: [
                (label: AppLocalizations.of(context).ui580, value: 580.0),
                (label: AppLocalizations.of(context).ui780, value: 780.0),
                (label: AppLocalizations.of(context).ui980, value: 980.0),
                (label: AppLocalizations.of(context).ui1200, value: 1200.0),
              ],
              applyValue: (s, v) => s.copyWith(maxColumnWidth: v),
            ),
          ),
          if (isTxt)
            ReaderToolbarDropdownChip(
              leadingIcon: AppIcons.translate,
              label:
                  _txtEncodingOverride?.label ?? (AppLocalizations.of(context).encoding),
              palette: palette,
              controller: _encodingFlyout,
              onPressed: () => _showEncodingFlyout(palette, isZh),
            ),
          if (settings.mode == BookReflowMode.scroll) ...[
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
          ReaderToolbarDropdownChip(
            leadingSwatchColor: palette.paperBg,
            label: AppLocalizations.of(context).theme,
            palette: palette,
            controller: _colorThemeFlyout,
            tooltip: AppLocalizations.of(context).customColorPickerThemes,
            onPressed: () => _showColorThemeFlyout(palette),
          ),
        ],
        ribbonTrailing: [
          ReaderToolbarIconButton(
            icon: AppIcons.singleColumn,
            palette: palette,
            active: settings.mode == BookReflowMode.singlePage,
            tooltip: l10n.bookModeSinglePage,
            onPressed: () => _updateSettings(
              settings.copyWith(mode: BookReflowMode.singlePage),
            ),
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.twoColumn,
            palette: palette,
            active: settings.mode == BookReflowMode.doublePage,
            tooltip: l10n.bookModeDoublePage,
            onPressed: () => _updateSettings(
              settings.copyWith(mode: BookReflowMode.doublePage),
            ),
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.continuousScroll,
            palette: palette,
            active: settings.mode == BookReflowMode.scroll,
            tooltip: l10n.bookModeScroll,
            onPressed: () => _updateSettings(
              settings.copyWith(mode: BookReflowMode.scroll),
            ),
          ),
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarIconButton(
            icon: AppIcons.pageFit,
            palette: palette,
            active: _immersiveMode,
            tooltip: AppLocalizations.of(context).focusView,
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
            tooltip: AppLocalizations.of(context).toggleDayNight2,
            onPressed: () => _updateSettings(
              settings.selectBuiltInPreset(
                palette.isDark
                    ? ReaderThemePreset.light
                    : ReaderThemePreset.darkGray,
              ),
            ),
          ),
        ],
        leftSidebar: _buildLeftTocSidebar(l10n, palette, settings, isZh),
        rightSidebar: _buildRightInspectorSidebar(
          l10n,
          palette,
          settings,
          bookmarks,
          isZh,
        ),
        canvas: _loading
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
                              onPressed: () => _loadChapter(_chapterIndex),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : _buildReaderCanvas(settings, palette, bookmarks, isZh),
        floatingBottomBar: _loading || _error != null
            ? null
            : _buildModernFloatingProgress(palette, settings, isZh),
        dockedBottomBar: (!_loading && _error == null && speakingHere)
            ? BookSpeechControls(
                readerPalette: palette,
                onReturn: !_followSpeech
                    ? () {
                        setState(() => _followSpeech = true);
                        _followCurrentSpeech();
                      }
                    : null,
              )
            : null,
      ),
    );
  }

  // ---- Left TOC Sidebar ----

  Widget _buildLeftTocSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    ReflowReaderSettings settings,
    bool isZh,
  ) {
    final rawToc = _book?.toc ?? const <ReflowTocEntry>[];
    final metrics = _computeBookMetrics(settings);

    // Ensure the active chapter's ancestor volume/group is never collapsed when
    // syncing TOC position so Chapter 100 is always directly visible.
    if (_collapsedTocGroupIndices.isNotEmpty && rawToc.isNotEmpty) {
      int activeRaw = -1;
      for (var i = 0; i < rawToc.length; i++) {
        if (rawToc[i].chapterIndex == _chapterIndex) {
          activeRaw = i;
          break;
        }
        if (rawToc[i].chapterIndex < _chapterIndex) {
          activeRaw = i;
        }
      }
      if (activeRaw > 0) {
        var curDepth = rawToc[activeRaw].depth;
        for (var i = activeRaw - 1; i >= 0 && curDepth > 0; i--) {
          if (rawToc[i].depth < curDepth) {
            _collapsedTocGroupIndices.remove(i);
            curDepth = rawToc[i].depth;
          }
        }
      }
    }

    final visibleEntries =
        <({int rawIndex, ReflowTocEntry entry, bool isGroup})>[];
    int? activeCollapsedDepth;
    for (var i = 0; i < rawToc.length; i++) {
      final cur = rawToc[i];
      if (activeCollapsedDepth != null) {
        if (cur.depth > activeCollapsedDepth) {
          continue;
        } else {
          activeCollapsedDepth = null;
        }
      }
      final hasChildren =
          i + 1 < rawToc.length && rawToc[i + 1].depth > cur.depth;
      visibleEntries.add((rawIndex: i, entry: cur, isGroup: hasChildren));
      if (hasChildren && _collapsedTocGroupIndices.contains(i)) {
        activeCollapsedDepth = cur.depth;
      }
    }

    var activeVisibleIdx = -1;
    for (var i = 0; i < visibleEntries.length; i++) {
      final ch = visibleEntries[i].entry.chapterIndex;
      if (ch == _chapterIndex) {
        activeVisibleIdx = i;
        if (!visibleEntries[i].isGroup) break;
      } else if (ch < _chapterIndex) {
        activeVisibleIdx = i;
      }
    }

    if ((_leftTocVisible || _pinLeftSidebar) &&
        activeVisibleIdx >= 0 &&
        activeVisibleIdx != _lastSyncedTocRowIndex) {
      final shouldAnimate = _lastSyncedTocRowIndex >= 0;
      _lastSyncedTocRowIndex = activeVisibleIdx;
      final targetIdx = activeVisibleIdx;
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
              if (activeVisibleIdx >= 0)
                ReaderToolbarIconButton(
                  key: const Key('reader_toc_locate_current_btn'),
                  icon: AppIcons.target,
                  iconSize: 13.5,
                  palette: palette,
                  tooltip: isZh ? '定位当前章节' : 'Jump to current chapter',
                  onPressed: () => scrollReaderTocToIndex(
                    _tocScrollController,
                    activeVisibleIdx,
                    animate: true,
                  ),
                ),
              ReaderToolbarIconButton(
                icon: _pinLeftSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13.5,
                palette: palette,
                active: _pinLeftSidebar,
                tooltip: isZh
                    ? (_pinLeftSidebar ? '取消固定（移开鼠标自动隐藏）' : '固定目录栏不自动隐藏')
                    : 'Pin / Unpin Sidebar',
                onPressed: () =>
                    setState(() => _pinLeftSidebar = !_pinLeftSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: rawToc.isEmpty
              ? Center(
                  child: Text(
                    l10n.readerNoToc,
                    style: TextStyle(color: palette.muted, fontSize: 12.5),
                  ),
                )
              : ListView.builder(
                  key: const Key('reader_toc_list_view'),
                  controller: _tocScrollController,
                  primary: false,
                  itemExtent: ReaderTocItemTile.itemExtent,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: visibleEntries.length,
                  itemBuilder: (context, idx) {
                    final row = visibleEntries[idx];
                    final item = row.entry;
                    final isSelected = item.chapterIndex == _chapterIndex;
                    final isExpanded =
                        !_collapsedTocGroupIndices.contains(row.rawIndex);

                    return ReaderTocItemTile(
                      title: item.title,
                      palette: palette,
                      selected: isSelected && !row.isGroup,
                      depth: item.depth,
                      isGroupHeader: row.isGroup,
                      isExpanded: isExpanded,
                      onToggleExpand: row.isGroup
                          ? () => setState(() {
                                if (isExpanded) {
                                  _collapsedTocGroupIndices.add(row.rawIndex);
                                } else {
                                  _collapsedTocGroupIndices
                                      .remove(row.rawIndex);
                                }
                              })
                          : null,
                      onTap: () {
                        _loadChapter(
                          item.chapterIndex,
                          targetAnchorId: item.anchorId,
                        );
                      },
                    );
                  },
                ),
        ),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.sidebarFooterBg,
            border: Border(
              top: BorderSide(color: palette.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              Icon(AppIcons.book, size: 14, color: palette.muted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  isZh
                      ? '第 ${metrics.currentVirtualPage} / ${metrics.totalVirtualPages} 页 · '
                          '${metrics.estRemainingMinutes == 0 ? "即将读完" : "约 ${metrics.estRemainingMinutes} 分钟读完"}'
                      : 'P. ${metrics.currentVirtualPage}/${metrics.totalVirtualPages} · '
                          '~${metrics.estRemainingMinutes} min left',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- Right Inspector Sidebar (`书签` | `阅读统计` | `全文搜索`) ----

  Widget _buildRightInspectorSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    ReflowReaderSettings settings,
    List<dynamic> bookmarks,
    bool isZh,
  ) {
    final overallPct =
        (_currentOverallRatio(settings) * 100).toStringAsFixed(1);
    final metrics = _computeBookMetrics(settings);
    final readChars =
        (_currentOverallRatio(settings) * metrics.totalChars).round();
    final speedCharsPerMin = _cumulativeReadSeconds >= 120 && readChars > 100
        ? (readChars / (_cumulativeReadSeconds / 60)).round().clamp(160, 680)
        : 280;

    final statsCard = ReaderStatsSummaryCard(
      palette: palette,
      isZh: isZh,
      readDurationText: formatReadDuration(_cumulativeReadSeconds, l10n),
      progressPercentText: '$overallPct%',
      speedText: l10n.reflowSpeedCharsPerMin(speedCharsPerMin),
      bookmarkCountText: l10n.bookmarksCountShort(bookmarks.length),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              _InspectorTabButton(
                icon: AppIcons.bookmark,
                label: l10n.readerBookmarks,
                active: _rightTab == _RightInspectorTab.bookmarks,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _RightInspectorTab.bookmarks),
              ),
              _InspectorTabButton(
                icon: AppIcons.stats,
                label: AppLocalizations.of(context).stats,
                active: _rightTab == _RightInspectorTab.stats,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _RightInspectorTab.stats),
              ),
              _InspectorTabButton(
                icon: AppIcons.search,
                label: AppLocalizations.of(context).search,
                active: _rightTab == _RightInspectorTab.search,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _RightInspectorTab.search),
              ),
              ReaderToolbarIconButton(
                icon: _pinRightSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13,
                palette: palette,
                active: _pinRightSidebar,
                tooltip: isZh
                    ? (_pinRightSidebar ? '取消固定（移开鼠标自动隐藏）' : '固定辅助栏不自动隐藏')
                    : 'Pin / Unpin Inspector',
                onPressed: () =>
                    setState(() => _pinRightSidebar = !_pinRightSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_rightTab) {
            _RightInspectorTab.bookmarks => _buildBookmarksTabContent(
                l10n,
                palette,
                bookmarks,
                isZh,
              ),
            _RightInspectorTab.stats => _buildStatsTabContent(
                palette,
                statsCard,
                metrics,
                readChars,
                settings,
                isZh,
              ),
            _RightInspectorTab.search => _buildSearchTabContent(
                palette,
                isZh,
              ),
          },
        ),
      ],
    );
  }

  Widget _buildBookmarksTabContent(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    List<dynamic> bookmarks,
    bool isZh,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppLocalizations.of(context).myBookmarks,
                style: TextStyle(
                  color: palette.foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (bookmarks.isNotEmpty) ...[
                HoverButton(
                  key: const Key('reader_export_bookmarks_btn'),
                  onPressed: () {
                    final chapterTitles = <int, String>{
                      if (_book != null)
                        for (final entry in _book!.toc)
                          if (entry.title.trim().isNotEmpty)
                            entry.chapterIndex: entry.title.trim(),
                    };
                    unawaited(
                      showReadingNotesExportDialog(
                        context: context,
                        ref: ref,
                        bookTitle: widget.entry.item.title,
                        author: widget.entry.item.author,
                        bookmarks: bookmarks.whereType<BookBookmark>().toList(),
                        chapterTitles: chapterTitles,
                      ),
                    );
                  },
                  builder: (context, states) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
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
                          AppIcons.share,
                          size: 12.5,
                          color: palette.foreground,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          l10n.readerExportNotesBtn,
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
                const SizedBox(width: 6),
              ],
              HoverButton(
                onPressed: _addBookmark,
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
                      Icon(AppIcons.add, size: 12.5, color: palette.foreground),
                      const SizedBox(width: 4),
                      Text(
                        AppLocalizations.of(context).add,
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
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    itemCount: bookmarks.length,
                    itemBuilder: (context, idx) {
                      final bm = bookmarks[idx];
                      final loc = ReflowBookLocator.fromSaved(
                        locatorJson: bm.locatorJson as String?,
                        fallbackChapter: bm.pageIndex as int,
                      );
                      final isCurrent = loc.chapterIndex == _chapterIndex;
                      final l10n = AppLocalizations.of(context);
                      final pageTag = loc.legacySubPage != null
                          ? l10n.reflowBookmarkChapterPage(
                              loc.chapterIndex + 1,
                              loc.legacySubPage! + 1,
                            )
                          : l10n.reflowBookmarkChapter(loc.chapterIndex + 1);
                      final timeStr = formatRelativeBookmarkTime(
                        bm.createdAt as DateTime,
                        l10n,
                      );
                      final metaLine = loc.isHighlight
                          ? '${l10n.readerHighlightBadge} · $pageTag · $timeStr'
                          : '$pageTag · $timeStr';

                      return ReaderBookmarkTile(
                        palette: palette,
                        title: bm.title as String,
                        metaSubtitle: metaLine,
                        excerpt: bm.excerpt as String,
                        highlighted: isCurrent && idx == 0 ||
                            (isCurrent && loc.blockIndex == _anchorBlock),
                        onDelete: () => ref
                            .read(bookmarkRepositoryProvider)
                            .softDeleteBookmark(bm.uuid as String),
                        onTap: () {
                          _loadChapter(
                            loc.chapterIndex,
                            targetBlock: loc.blockIndex,
                            targetOffset: loc.charOffset,
                            legacySubPage: loc.legacySubPage,
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsTabContent(
    ReaderWorkbenchPalette palette,
    Widget statsCard,
    ({
      int currentVirtualPage,
      int totalVirtualPages,
      int estRemainingMinutes,
      int totalChars,
    }) metrics,
    int readChars,
    ReflowReaderSettings settings,
    bool isZh,
  ) {
    final totalChapters = _book?.chapterCount ?? 0;
    final intraPct = (_currentIntraChapterRatio(settings) * 100).round();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        statsCard,
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.statsCardBg,
            borderRadius: AppRadii.mdAll,
            border: Border.all(color: palette.border.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).bookDetails,
                style: TextStyle(
                  color: palette.foreground,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              _DetailStatRow(
                palette: palette,
                label: AppLocalizations.of(context).currentChapter,
                value: totalChapters == 0
                    ? '-'
                    : '${_chapterIndex + 1} / $totalChapters ($intraPct%)',
              ),
              const SizedBox(height: 8),
              _DetailStatRow(
                palette: palette,
                label: AppLocalizations.of(context).estLength,
                value: AppLocalizations.of(context).reflowTotalCharsWan(
                  (metrics.totalChars / 10000).toStringAsFixed(1),
                  metrics.totalChars,
                ),
              ),
              const SizedBox(height: 8),
              _DetailStatRow(
                palette: palette,
                label: AppLocalizations.of(context).readLength,
                value: AppLocalizations.of(context).reflowReadChars(readChars),
              ),
              const SizedBox(height: 8),
              _DetailStatRow(
                palette: palette,
                label: AppLocalizations.of(context).estRemaining,
                value: metrics.estRemainingMinutes == 0
                    ? AppLocalizations.of(context).ui1Min
                    : AppLocalizations.of(context)
                        .reflowEstRemainingMin(metrics.estRemainingMinutes),
              ),
              if (_book?.detectedEncoding != null) ...[
                const SizedBox(height: 8),
                _DetailStatRow(
                  palette: palette,
                  label: AppLocalizations.of(context).encoding2,
                  value: _book!.detectedEncoding!,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchTabContent(ReaderWorkbenchPalette palette, bool isZh) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextBox(
            controller: _searchController,
            focusNode: _searchInputFocusNode,
            placeholder: AppLocalizations.of(context).searchInBook,
            unfocusedColor: Colors.transparent,
            highlightColor: Colors.transparent,
            decoration: modernInputDecoration(context.palette),
            prefix: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Icon(AppIcons.search, size: 14, color: palette.muted),
            ),
            suffix: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(AppIcons.close, size: 12, color: palette.muted),
                    onPressed: () {
                      _searchController.clear();
                      _runFullBookSearch('');
                    },
                  )
                : null,
            onSubmitted: _runFullBookSearch,
            onChanged: (v) {
              if (v.trim().isEmpty) {
                _runFullBookSearch('');
              }
            },
          ),
          const SizedBox(height: 8),
          ModernPillButton(
            label: AppLocalizations.of(context).searchAllChapters,
            icon: AppIcons.search,
            loading: _searchingBook,
            compact: true,
            variant: ModernButtonVariant.primary,
            onPressed: _searchingBook
                ? null
                : () => _runFullBookSearch(_searchController.text),
          ),
          const SizedBox(height: 12),
          if (_searchingBook)
            const Expanded(child: Center(child: ProgressRing()))
          else if (_lastSearchQuery.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  AppLocalizations.of(context).pressEnterToSearchAcrossChapters,
                  style: TextStyle(color: palette.muted, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else if (_searchResults.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  AppLocalizations.of(context).noMatchesFound,
                  style: TextStyle(color: palette.muted, fontSize: 12),
                ),
              ),
            )
          else ...[
            Row(
              children: [
                Text(
                  AppLocalizations.of(context)
                      .searchMatchesFound(_searchResults.length),
                  style: TextStyle(color: palette.muted, fontSize: 11.5),
                ),
                const Spacer(),
                if (_activeHighlightQuery != null)
                  HoverButton(
                    onPressed: () =>
                        setState(() => _activeHighlightQuery = null),
                    builder: (context, states) => Text(
                      AppLocalizations.of(context).clearHighlight,
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 11.5,
                        decoration: states.isHovered
                            ? TextDecoration.underline
                            : TextDecoration.none,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                itemCount: _searchResults.length,
                itemBuilder: (context, idx) {
                  final hit = _searchResults[idx];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: HoverButton(
                      onPressed: () {
                        setState(() {
                          _activeHighlightQuery = _lastSearchQuery;
                        });
                        _focusNode.requestFocus();
                        _loadChapter(
                          hit.chapterIndex,
                          targetBlock: hit.blockIndex,
                          targetOffset: hit.charOffset,
                        );
                      },
                      builder: (context, states) => Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: states.isHovered
                              ? palette.activeItemBg
                              : palette.statsCardBg,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hit.chapterTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.accent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              hit.snippet,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.foreground,
                                fontSize: 12,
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
          ],
        ],
      ),
    );
  }

  // ---- Modern Floating Capsule Progress Bar ----

  Widget _buildModernFloatingProgress(
    ReaderWorkbenchPalette palette,
    ReflowReaderSettings settings,
    bool isZh,
  ) {
    return ValueListenableBuilder<int>(
      valueListenable: _progressUiTick,
      builder: (context, _, _) {
        final isPaged = settings.mode != BookReflowMode.scroll;
        final int pageCount = isPaged
            ? (_paginatedPages.isEmpty ? 1 : _paginatedPages.length)
            : math.max(1, _book?.chapterCount ?? 1);
        final int currentOneBased = isPaged
            ? (_pageIndexInChapter + 1).clamp(1, pageCount)
            : (_chapterIndex + 1).clamp(1, pageCount);
        final pct =
            '${(_currentOverallRatio(settings) * 100).toStringAsFixed(1)}%';

        void applyStep(int targetOneBased) {
          if (isPaged && _paginatedPages.isNotEmpty) {
            final idx =
                (targetOneBased - 1).clamp(0, _paginatedPages.length - 1);
            setState(() {
              _pageIndexInChapter = settings.mode == BookReflowMode.doublePage
                  ? (idx ~/ 2) * 2
                  : idx;
              _syncAnchorFromCurrentPage();
            });
            _scheduleSaveProgress();
          } else {
            _loadChapter(targetOneBased - 1);
          }
        }

        return ModernFloatingProgressPill(
          palette: palette,
          currentStepOneBased: currentOneBased,
          totalSteps: pageCount,
          progressPercentText: pct,
          onPrev: () => _prevPageOrChapter(settings),
          onNext: () => _nextPageOrChapter(settings),
          onStepChanged: applyStep,
          onTapPageJump: pageCount > 1
              ? () async {
                  final target = await showPageJumpDialog(
                    context,
                    currentPage: currentOneBased,
                    totalPages: pageCount,
                  );
                  if (target != null && mounted) applyStep(target);
                }
              : null,
        );
      },
    );
  }

  // ---- Center Reading Canvas: Distinct Elevated Paper Sheet on Soft Desk Backdrop ----

  ReflowTypography _buildTypography(
    ReflowReaderSettings settings,
    ReaderWorkbenchPalette palette,
    Locale locale, {
    List<String> savedHighlights = const [],
  }) {
    return ReflowTypography(
      baseStyle: TextStyle(
        fontFamily: settings.fontFamily,
        color: palette.proseForeground,
      ),
      quoteColor: palette.muted,
      fontSize: settings.fontSize,
      lineHeight: settings.lineHeight,
      letterSpacing: settings.letterSpacing,
      paragraphSpacing: settings.paragraphSpacing,
      maxColumnWidthOverride: settings.maxColumnWidth,
      locale: locale,
      highlightQuery: _activeHighlightQuery,
      highlightBgColor: palette.isDark
          ? const Color(0x66F5B82E)
          : const Color(0x88FFE066),
      savedHighlights: savedHighlights,
      savedHighlightBgColor: palette.isDark
          ? const Color(0x52F59E0B)
          : const Color(0x66FDE047),
      speechHighlightBgColor: palette.accent.withValues(
        alpha: palette.isDark ? 0.34 : 0.22,
      ),
    );
  }

  Widget _wrapSelectableReaderCanvas({
    required Widget child,
    required ReaderWorkbenchPalette palette,
    required List<dynamic> bookmarks,
  }) {
    return Stack(
      key: _selectionCanvasKey,
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (e.buttons == kPrimaryMouseButton) {
                _isDraggingSelectionNotifier.value = true;
                _selectionPointerUpLocal = e.localPosition;
              }
            },
            onPointerMove: (e) {
              if (e.buttons == kPrimaryMouseButton &&
                  _isDraggingSelectionNotifier.value) {
                _selectionPointerUpLocal = e.localPosition;
              }
            },
            onPointerUp: (e) {
              if (_isDraggingSelectionNotifier.value) {
                _selectionPointerUpLocal = e.localPosition;
                _isDraggingSelectionNotifier.value = false;
                _selectionAnchorTick.value++;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _selectedTextNotifier.value.isNotEmpty) {
                    _selectionAnchorTick.value++;
                  }
                });
              }
            },
            onPointerCancel: (_) {
              if (_isDraggingSelectionNotifier.value) {
                _isDraggingSelectionNotifier.value = false;
                _selectionAnchorTick.value++;
              }
            },
            child: DefaultSelectionStyle(
              selectionColor: palette.accent.withValues(
                alpha: palette.isDark ? 0.34 : 0.24,
              ),
              child: SelectionArea(
                onSelectionChanged: (content) {
                  // Update lightweight ValueNotifier ONLY (zero canvas rebuild
                  // during drag so RenderParagraph selection fragments stay
                  // intact across paragraphs).
                  final next = content?.plainText ?? '';
                  if (next != _selectedTextNotifier.value) {
                    _selectedTextNotifier.value = next;
                  }
                  if (next.isNotEmpty && !_isDraggingSelectionNotifier.value) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _selectedTextNotifier.value.isNotEmpty) {
                        _selectionAnchorTick.value++;
                      }
                    });
                  }
                },
                // Disable right-click / context menu popup so only the single
                // selection-anchored action bar appears after text selection.
                contextMenuBuilder: (_, _) => const SizedBox.shrink(),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  // Absorb secondary clicks so right-clicking has no action and
                  // never opens a duplicate panel or collapses selection.
                  onSecondaryTapDown: (_) {},
                  onSecondaryTapUp: (_) {},
                  onSecondaryTap: () {},
                  child: Builder(
                    builder: (innerCtx) {
                      _activeSelectionRegion = innerCtx
                          .findAncestorStateOfType<SelectableRegionState>();
                      return child;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _selectedTextNotifier,
              _isDraggingSelectionNotifier,
              _selectionAnchorTick,
            ]),
            builder: (context, _) {
              if (_isDraggingSelectionNotifier.value) {
                return const SizedBox.shrink();
              }
              final selRanges = _selectionTracker.extractSelectedRanges();
              final trimmedSel = _currentSelectedText();
              if (trimmedSel.isEmpty && selRanges.isEmpty) {
                return const SizedBox.shrink();
              }
              final canvasBox = _selectionCanvasKey.currentContext
                  ?.findRenderObject() as RenderBox?;
              final selBounds = _selectionTracker.computeSelectionBoundsIn(
                canvasBox,
              );
              if (selBounds != null &&
                  canvasBox != null &&
                  canvasBox.hasSize &&
                  (selBounds.bottom < 0 ||
                      selBounds.top > canvasBox.size.height)) {
                return const SizedBox.shrink();
              }
              final isSelectedHighlighted = _isSelectionHighlighted(
                bookmarks,
                trimmedSel,
                selRanges,
              );
              return AnchoredSelectionToolbar(
                selectionBounds: selBounds,
                fallbackAnchor: _selectionPointerUpLocal,
                child: ReaderSelectionActionBar(
                  palette: palette,
                  onSpeak: selRanges.isEmpty ? null : () {
                    final selected = selRanges.first;
                    _clearActiveSelection();
                    _startSpeech(anchor:(chapter:selected.chapterIndex,block:selected.blockIndex,offset:selected.start));
                  },
                  isHighlighted: isSelectedHighlighted,
                  onCopy: () => _copySelectedText(trimmedSel),
                  onToggleHighlight: () => _bookmarkSelectedText(
                    overrideText: trimmedSel,
                    overrideRanges: selRanges,
                    asHighlight: true,
                  ),
                  onSearch: () => _searchSelectedText(trimmedSel),
                  onBookmark: () => _bookmarkSelectedText(
                    overrideText: trimmedSel,
                    overrideRanges: selRanges,
                    asHighlight: false,
                  ),
                  onClear: _clearActiveSelection,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  BoxDecoration _paperSheetDecoration(ReaderWorkbenchPalette palette) {
    return BoxDecoration(
      color: palette.paperBg,
      border: Border.symmetric(
        vertical: BorderSide(color: palette.border, width: 1),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: palette.isDark ? 0.24 : 0.045),
          blurRadius: 24,
        ),
      ],
    );
  }

  Widget _buildReaderCanvas(
    ReflowReaderSettings settings,
    ReaderWorkbenchPalette palette,
    List<dynamic> bookmarks,
    bool isZh,
  ) {
    final chapter = _chapter;
    if (chapter == null) return const SizedBox.shrink();

    // Partition persisted highlights into exact `(chapter, block)` ranges and
    // legacy excerpt-only fallbacks so highlighting a single character only
    // marks that exact occurrence.
    final blockHighlights = <(int, int), List<({int start, int end})>>{};
    final speech = ref.read(ttsPlaybackProvider);
    final chunk = speech.chunk;
    final speechHighlight =
        (speech.entry?.item.uuid == widget.entry.item.uuid && chunk != null)
            ? (
                chapter: chunk.anchor.chapter,
                block: chunk.anchor.block,
                start: chunk.anchor.offset,
                end: chunk.end,
              )
            : null;
    final legacyHighlights = <String>[];
    for (final bm in bookmarks) {
      final loc = ReflowBookLocator.fromSaved(
        locatorJson: bm.locatorJson as String?,
        fallbackChapter: bm.pageIndex as int,
      );
      if (!loc.isHighlight) continue;
      if (loc.highlightRanges.isNotEmpty) {
        for (final r in loc.highlightRanges) {
          blockHighlights
              .putIfAbsent((r.chapterIndex, r.blockIndex), () => [])
              .add((start: r.start, end: r.end));
        }
      } else {
        final ex = (bm.excerpt as String).trim();
        if (ex.isNotEmpty) legacyHighlights.add(ex);
      }
    }

    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('zh');
    final typography = _buildTypography(
      settings,
      palette,
      locale,
      savedHighlights: legacyHighlights,
    );

    // ---- Seamless Multi-Chapter Continuous Scroll Mode ----
    if (settings.mode == BookReflowMode.scroll) {
      if (_scrollChapters.isEmpty) {
        _scrollChapters.add(chapter);
      }

      return _wrapSelectableReaderCanvas(
        palette: palette,
        bookmarks: bookmarks,
        child: ColoredBox(
          color: palette.deskBg,
          child: LayoutBuilder(
          builder: (context, constraints) {
            const innerPad = 48.0;
            const sheetBorderTotal = 2.0;
            final maxSheetWidth = math.max(320.0, constraints.maxWidth - 24);
            final desiredSheetWidth =
                (settings.maxColumnWidth + innerPad * 2 + sheetBorderTotal)
                    .clamp(320.0, maxSheetWidth);
            final scrollColWidth = math.max(
              220.0,
              desiredSheetWidth - innerPad * 2 - sheetBorderTotal,
            );

            final chapterKeySig =
                _scrollChapters.map((c) => c.chapterIndex).join(',');
            final metricsKey =
                '$chapterKeySig|${scrollColWidth.round()}|${settings.fontFamily}|'
                '${settings.fontSize}|${settings.lineHeight}|'
                '${settings.letterSpacing}|${settings.paragraphSpacing}|'
                '${settings.maxColumnWidth.round()}|$_imageSizeRevision';

            if (_lastScrollMetricsKey != metricsKey) {
              final hadPreviousMetrics = _lastScrollMetricsKey.isNotEmpty;
              _lastScrollMetricsKey = metricsKey;
              var cursorY = 36.0;
              final spans = <_ScrollChapterSpan>[];
              for (var i = 0; i < _scrollChapters.length; i++) {
                final ch = _scrollChapters[i];
                if (i > 0) cursorY += _chapterDividerHeight;
                final m = ReflowPaginator.measureScrollMetrics(
                  blocks: ch.blocks,
                  type: typography,
                  columnWidth: scrollColWidth,
                  maxImageHeight: 520,
                  imageSizes: _imageCache.knownSizes,
                );
                final chHeight =
                    m.isEmpty ? 0.0 : m.last.top + m.last.height;
                spans.add(
                  _ScrollChapterSpan(
                    chapterIndex: ch.chapterIndex,
                    startY: cursorY,
                    endY: cursorY + chHeight,
                    metrics: m,
                  ),
                );
                cursorY += chHeight;
              }
              _scrollChapterSpans = spans;

              if (hadPreviousMetrics) {
                _scheduleScrollRestore();
              } else if (_scrollChapters.isNotEmpty &&
                  cursorY < constraints.maxHeight + 500) {
                // Short chapter? Pre-append next chapter automatically so the
                // page fills seamlessly like a continuous webpage!
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) unawaited(_appendNextScrollChapter());
                });
              }
            }

            if (_cachedScrollEntriesKey != chapterKeySig) {
              _cachedScrollEntriesKey = chapterKeySig;
              final built = <_ScrollStreamEntry>[];
              for (var c = 0; c < _scrollChapters.length; c++) {
                final ch = _scrollChapters[c];
                if (c > 0) {
                  built.add(
                    _ScrollChapterDividerEntry(
                      chapterIndex: ch.chapterIndex,
                      title: ch.title,
                    ),
                  );
                }
                for (var b = 0; b < ch.blocks.length; b++) {
                  built.add(
                    _ScrollBlockEntry(
                      chapterIndex: ch.chapterIndex,
                      blockIndex: b,
                      block: ch.blocks[b],
                      isFirstInChapter: b == 0,
                    ),
                  );
                }
              }
              _cachedScrollEntries = built;
            }
            final streamEntries = _cachedScrollEntries;

            final hasMoreAfter = _book != null &&
                _scrollChapters.isNotEmpty &&
                _scrollChapters.last.chapterIndex + 1 < _book!.chapterCount;
            final hasPrevBefore = _scrollChapters.isNotEmpty &&
                _scrollChapters.first.chapterIndex > 0;

            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerSignal: _handleSmoothWheelScroll,
              child: Center(
                child: RepaintBoundary(
                  child: Container(
                    width: desiredSheetWidth,
                    height: constraints.maxHeight,
                    decoration: _paperSheetDecoration(palette),
                    child: NotificationListener<ScrollStartNotification>(
                      onNotification: (notification) {
                        if (!_drivingSmoothScroll &&
                            notification.dragDetails != null) {
                          _suspendSpeechFollow();
                          _stopSmoothWheel();
                          _stopAutoScroll();
                        }
                        return false;
                      },
                      child: Scrollbar(
                        controller: _scrollController,
                        child: ListView.builder(
                          controller: _scrollController,
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.zero,
                          itemCount: streamEntries.length +
                              (hasPrevBefore ? 1 : 0) +
                              1,
                          itemBuilder: (context, rawIdx) {
                            // Inner Listener registers FIRST in PointerSignalResolver
                            // ahead of ListView's Scrollable, driving our silky
                            // Ticker wheel engine with zero per-item BoxShadows.
                            Widget wrapInPadding(
                              Widget child, {
                              double topPad = 0,
                              double bottomPad = 0,
                            }) {
                              return Listener(
                                behavior: HitTestBehavior.translucent,
                                onPointerSignal: _handleSmoothWheelScroll,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    innerPad,
                                    topPad,
                                    innerPad,
                                    bottomPad,
                                  ),
                                  child: child,
                                ),
                              );
                            }

                            var idx = rawIdx;
                            if (hasPrevBefore) {
                              if (idx == 0) {
                                return wrapInPadding(
                                  Align(
                                    alignment: Alignment.center,
                                    child: ModernPillButton(
                                      icon: AppIcons.back,
                                      label: AppLocalizations.of(context)
                                          .previousChapter,
                                      compact: true,
                                      variant: ModernButtonVariant.subtle,
                                      onPressed: () => _loadChapter(
                                        _scrollChapters.first.chapterIndex - 1,
                                        jumpToEnd: true,
                                      ),
                                    ),
                                  ),
                                  topPad: 24,
                                  bottomPad: 12,
                                );
                              }
                              idx -= 1;
                            }

                            if (idx == streamEntries.length) {
                              if (hasMoreAfter &&
                                  !_loadingNextScrollChapter &&
                                  _nextScrollChapterError == null) {
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  if (mounted) {
                                    unawaited(_appendNextScrollChapter());
                                  }
                                });
                              }
                              return wrapInPadding(
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 28),
                                  child: Center(
                                    child: !hasMoreAfter
                                        ? Text(
                                            AppLocalizations.of(context).endOfBook,
                                            style: TextStyle(
                                              color: palette.muted,
                                              fontSize: 12.5,
                                              letterSpacing: 1.5,
                                            ),
                                          )
                                        : _nextScrollChapterError != null
                                            ? ModernPillButton(
                                                icon: AppIcons.refresh,
                                                label:
                                                    AppLocalizations.of(context)
                                                        .failedToLoadNextChapterRetry,
                                                compact: true,
                                                variant:
                                                    ModernButtonVariant.subtle,
                                                onPressed: () {
                                                  setState(
                                                    () =>
                                                        _nextScrollChapterError =
                                                            null,
                                                  );
                                                  unawaited(
                                                    _appendNextScrollChapter(),
                                                  );
                                                },
                                              )
                                            : Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const SizedBox(
                                                    width: 14,
                                                    height: 14,
                                                    child: ProgressRing(
                                                      strokeWidth: 2,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    AppLocalizations.of(context).loadingNextChapter,
                                                    style: TextStyle(
                                                      color: palette.muted,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                  ),
                                ),
                                bottomPad: 64,
                              );
                            }

                            final entry = streamEntries[idx];
                            final isVeryFirst = idx == 0 && !hasPrevBefore;

                            if (entry is _ScrollChapterDividerEntry) {
                              return wrapInPadding(
                                SizedBox(
                                  height: _chapterDividerHeight,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          height: 1,
                                          color: palette.border,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        child: Text(
                                          entry.title.isNotEmpty
                                              ? entry.title
                                              : AppLocalizations.of(context)
                                                  .chapterIndexLabel(
                                                    entry.chapterIndex + 1,
                                                  ),
                                          style: TextStyle(
                                            color: palette.muted,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Container(
                                          height: 1,
                                          color: palette.border,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final blockEntry = entry as _ScrollBlockEntry;
                            final blkHighlights = blockHighlights[(
                                  blockEntry.chapterIndex,
                                  blockEntry.blockIndex,
                                )] ??
                                const <({int start, int end})>[];
                            final speechRange = (speechHighlight != null &&
                                    speechHighlight.chapter ==
                                        blockEntry.chapterIndex &&
                                    speechHighlight.block ==
                                        blockEntry.blockIndex)
                                ? (
                                    start: speechHighlight.start,
                                    end: speechHighlight.end,
                                  )
                                : null;
                            return wrapInPadding(
                              ReflowScrollBlockView(
                                block: blockEntry.block,
                                type: typography,
                                width: scrollColWidth,
                                maxImageHeight: 520,
                                images: _imageCache,
                                mutedColor: palette.muted,
                                isFirst: blockEntry.isFirstInChapter,
                                onImageDimensionResolved:
                                    _onImageDimensionResolved,
                                chapterIndex: blockEntry.chapterIndex,
                                blockIndex: blockEntry.blockIndex,
                                selectionTracker: _selectionTracker,
                                blockHighlightRanges: blkHighlights,
                                speechHighlightRange: speechRange,
                              ),
                              topPad: isVeryFirst ? 36 : 0,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      );
    }

    // ---- Line-Window Paginated Mode (Single-Column or Two-Column Paper Sheet) ----
    return _wrapSelectableReaderCanvas(
      palette: palette,
      bookmarks: bookmarks,
      child: ColoredBox(
        color: palette.deskBg,
        child: LayoutBuilder(
        builder: (context, constraints) {
          final isDouble = settings.mode == BookReflowMode.doublePage &&
              constraints.maxWidth >= 680;
          const sheetInnerHPad = 44.0;
          const sheetOuterMargin = 20.0;
          const sheetBorderTotal = 2.0;
          const vPadding = 30.0;
          const columnGap = 48.0;

          final colHeight =
              (constraints.maxHeight - vPadding * 2).clamp(160.0, 4000.0);
          final maxAvailableInner = math.max(
            240.0,
            constraints.maxWidth -
                (sheetOuterMargin + sheetInnerHPad) * 2 -
                sheetBorderTotal,
          );

          final double colWidth;
          final double sheetWidth;
          if (isDouble) {
            final desiredSpreadWidth = (settings.maxColumnWidth * 1.48)
                .clamp(440.0, maxAvailableInner);
            colWidth =
                math.max(190.0, (desiredSpreadWidth - columnGap) / 2.0);
            sheetWidth =
                colWidth * 2 + columnGap + sheetInnerHPad * 2 + sheetBorderTotal;
          } else {
            colWidth =
                settings.maxColumnWidth.clamp(220.0, maxAvailableInner);
            sheetWidth = colWidth + sheetInnerHPad * 2 + sheetBorderTotal;
          }
          final contentSize = Size(colWidth, colHeight);

          final paginationKey =
              '${chapter.chapterIndex}|${colWidth.round()}|${colHeight.round()}|'
              '${settings.fontFamily}|${settings.fontSize}|'
              '${settings.lineHeight}|${settings.letterSpacing}|'
              '${settings.paragraphSpacing}|${settings.maxColumnWidth.round()}|'
              '$isDouble|$_imageSizeRevision';

          if (_lastPaginationKey != paginationKey) {
            _lastPaginationKey = paginationKey;
            _paginatedPages = ReflowPaginator.paginateSync(
              blocks: chapter.blocks,
              type: typography,
              content: contentSize,
              imageSizes: _imageCache.knownSizes,
            );

            int resolvedPage;
            if (_pendingJumpToEnd) {
              _pendingJumpToEnd = false;
              resolvedPage = _paginatedPages.length - 1;
            } else if (_pendingLegacySubPage != null &&
                _anchorBlock == 0 &&
                _anchorOffset == 0) {
              resolvedPage =
                  _pendingLegacySubPage!.clamp(0, _paginatedPages.length - 1);
              _pendingLegacySubPage = null;
            } else {
              resolvedPage = ReflowPaginator.pageIndexForLocator(
                _paginatedPages,
                _anchorBlock,
                _anchorOffset,
              );
            }

            if (isDouble) {
              resolvedPage = (resolvedPage ~/ 2) * 2;
            }
            _pageIndexInChapter =
                resolvedPage.clamp(0, _paginatedPages.length - 1);
            _syncAnchorFromCurrentPage();
          }

          final leftPage = _paginatedPages[_pageIndexInChapter];
          final rightPage =
              isDouble && _pageIndexInChapter + 1 < _paginatedPages.length
                  ? _paginatedPages[_pageIndexInChapter + 1]
                  : null;

          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent) {
                if (signal.scrollDelta.dy > 0) {
                  _nextPageOrChapter(settings);
                } else if (signal.scrollDelta.dy < 0) {
                  _prevPageOrChapter(settings);
                }
              }
            },
            onPointerDown: (event) {
              if (event.buttons == kPrimaryMouseButton) {
                _pagedPointerDownGlobalPos = event.position;
                _pagedPointerDownHadSelection =
                    _selectedTextNotifier.value.trim().isNotEmpty;
              }
            },
            onPointerUp: (event) {
              final downPos = _pagedPointerDownGlobalPos;
              final hadSelAtDown = _pagedPointerDownHadSelection;
              _pagedPointerDownGlobalPos = null;
              _pagedPointerDownHadSelection = false;
              if (downPos == null) return;
              if ((event.position - downPos).distance > 5.0) return;
              final localX = event.localPosition.dx;
              final maxW = constraints.maxWidth;
              // Defer until SelectionArea finishes tap/double-click handling so
              // selecting a word or clicking to dismiss a selection never turns
              // the page accidentally, and zero GestureDetector competes in the
              // gesture arena with drag-to-select!
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                if (hadSelAtDown ||
                    _selectedTextNotifier.value.trim().isNotEmpty) {
                  return;
                }
                final xRatio = localX / maxW;
                if (xRatio < 0.26) {
                  _prevPageOrChapter(settings);
                } else if (xRatio > 0.74) {
                  _nextPageOrChapter(settings);
                } else if (_immersiveMode) {
                  setState(() => _immersiveMode = false);
                }
              });
            },
            child: Center(
              child: Container(
                width: sheetWidth.clamp(280.0, constraints.maxWidth),
                height: constraints.maxHeight,
                decoration: _paperSheetDecoration(palette),
                padding: const EdgeInsets.symmetric(
                  horizontal: sheetInnerHPad,
                  vertical: vPadding,
                ),
                child: Center(
                  child: isDouble
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ReflowPageView(
                              page: leftPage,
                              blocks: chapter.blocks,
                              type: typography,
                              content: contentSize,
                              images: _imageCache,
                              mutedColor: palette.muted,
                              onImageDimensionResolved:
                                  _onImageDimensionResolved,
                              chapterIndex: chapter.chapterIndex,
                              selectionTracker: _selectionTracker,
                              blockHighlights: blockHighlights,
                              speechHighlight: speechHighlight,
                            ),
                            Container(
                              width: columnGap,
                              height: colHeight,
                              alignment: Alignment.center,
                              child: Container(
                                width: 1,
                                color: palette.border,
                              ),
                            ),
                            SizedBox(
                              width: colWidth,
                              height: colHeight,
                              child: rightPage != null
                                  ? ReflowPageView(
                                      page: rightPage,
                                      blocks: chapter.blocks,
                                      type: typography,
                                      content: contentSize,
                                      images: _imageCache,
                                      mutedColor: palette.muted,
                                      onImageDimensionResolved:
                                          _onImageDimensionResolved,
                                      chapterIndex: chapter.chapterIndex,
                                      selectionTracker: _selectionTracker,
                                      blockHighlights: blockHighlights,
                                      speechHighlight: speechHighlight,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        )
                      : ReflowPageView(
                          page: leftPage,
                          blocks: chapter.blocks,
                          type: typography,
                          content: contentSize,
                          images: _imageCache,
                          mutedColor: palette.muted,
                          onImageDimensionResolved: _onImageDimensionResolved,
                          chapterIndex: chapter.chapterIndex,
                          selectionTracker: _selectionTracker,
                          blockHighlights: blockHighlights,
                          speechHighlight: speechHighlight,
                        ),
                ),
              ),
            ),
          );
        },
      ),
    ),
    );
  }
}

class _InspectorTabButton extends StatelessWidget {
  const _InspectorTabButton({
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
              Icon(icon, size: 11.5, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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

class _DetailStatRow extends StatelessWidget {
  const _DetailStatRow({
    required this.palette,
    required this.label,
    required this.value,
  });

  final ReaderWorkbenchPalette palette;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(color: palette.muted, fontSize: 12),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: palette.foreground,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TtsFlyoutActionTile extends StatefulWidget {
  const _TtsFlyoutActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.palette,
    required this.onTap,
    this.trailing,
    this.primary = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? trailing;
  final ReaderWorkbenchPalette palette;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;

  @override
  State<_TtsFlyoutActionTile> createState() => _TtsFlyoutActionTileState();
}

class _TtsFlyoutActionTileState extends State<_TtsFlyoutActionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    const dangerColor = Color(0xFFE11D48);
    final bg = widget.primary
        ? (_hovered ? p.accent.withValues(alpha: 0.90) : p.accent)
        : (widget.danger && _hovered
            ? dangerColor.withValues(alpha: 0.12)
            : (_hovered ? p.hoverBg : Colors.transparent));
    final fg = widget.primary
        ? Colors.white
        : (widget.danger && _hovered ? dangerColor : p.foreground);
    final iconColor = widget.primary
        ? Colors.white
        : (widget.danger && _hovered ? dangerColor : p.muted);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 15, color: iconColor),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight:
                        widget.primary ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
              if (widget.trailing != null)
                Text(
                  widget.trailing!,
                  style: TextStyle(
                    fontSize: 11,
                    color: widget.primary
                        ? Colors.white.withValues(alpha: 0.85)
                        : p.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
