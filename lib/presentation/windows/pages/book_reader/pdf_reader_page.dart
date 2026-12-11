import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m show Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../application/book_reader/bookmarks_provider.dart';
import '../../../../application/book_reader/tts_playback_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/stats/media_activity_tracker.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/datasources/media_file_source.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../../../domain/entities/reading_progress.dart';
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

enum _PdfInspectorTab { bookmarks, stats }

/// Sky-Glass Desktop PDF Reader backed by `pdfrx` (`PdfViewer.custom` over
/// abstract [MediaFileSource], zero `dart:io` coupling):
/// - Hosted inside [BookReaderWorkspacePage] for true multi-book tabs
/// - Direct Ribbon toolbar (zero nested gear button) with zoom, layout modes,
///   full-spectrum custom color picker & theme saver, focus, and fullscreen
/// - Auto-hiding Left Outline, Right Bookmarks/Stats, and Modern Floating Progress Pill
class PdfReaderPage extends ConsumerStatefulWidget {
  const PdfReaderPage({
    super.key,
    required this.entry,
    this.tabBarConfig,
    this.initialBookmark,
    this.isActiveTab = true,
  });

  final MediaItemWithProgress entry;
  final ReaderTabBarConfig? tabBarConfig;
  final BookBookmark? initialBookmark;
  final bool isActiveTab;

  @override
  ConsumerState<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends ConsumerState<PdfReaderPage> {
  final FocusNode _focusNode = FocusNode();
  final PdfViewerController _pdfController = PdfViewerController();
  final ScrollController _outlineScrollController = ScrollController();
  int _lastSyncedOutlineIdx = -1;
  bool _leftOutlineVisible = false;

  final FlyoutController _layoutFlyout = FlyoutController();
  final FlyoutController _colorThemeFlyout = FlyoutController();
  final FlyoutController _ttsFlyout = FlyoutController();
  bool _followSpeech = true;

  RandomAccessByteSource? _byteSource;
  List<PdfOutlineNode> _outline = const [];
  int _initialPageNumber = 1;
  int _currentPage = 1;
  int _totalPages = 0;

  bool _loading = true;
  String? _error;
  bool _pinLeftSidebar = false;
  bool _pinRightSidebar = false;
  bool _immersiveMode = false;
  bool _isFullscreen = false;
  _PdfInspectorTab _rightTab = _PdfInspectorTab.bookmarks;
  final Set<String> _collapsedOutlineKeys = <String>{};

  int _cumulativeReadSeconds = 0;
  Timer? _readingClockTimer;
  Timer? _saveDebounce;

  final ValueNotifier<String> _selectedPdfTextNotifier =
      ValueNotifier<String>('');
  final ValueNotifier<bool> _isDraggingPdfSelectionNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<int> _pdfSelectionAnchorTick = ValueNotifier<int>(0);
  Offset? _pdfPointerDownLocal;
  Offset? _pdfPointerUpLocal;
  PdfTextSelection? _activePdfSelection;

  ReadingProgressRepository? _progressRepo;
  MediaActivityTracker? _activityTracker;
  int _activitySessionToken = 0;

  bool get _isHostedTab => widget.tabBarConfig != null;
  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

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
    _progressRepo = ref.read(readingProgressRepositoryProvider);
    _initDocument().then((_) {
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
  void didUpdateWidget(covariant PdfReaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isHostedTab && oldWidget.isActiveTab != widget.isActiveTab) {
      _syncActivitySession();
    }
    if (_isHostedTab && !oldWidget.isActiveTab && widget.isActiveTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  Future<void> _initDocument() async {
    try {
      if (!_isWidgetTest) {
        _isFullscreen =
            WindowManager.instance.getCurrent()?.isFullScreen ?? false;
      }
      final saved = await _progressRepo?.getProgress(widget.entry.item.uuid);
      if (saved != null) {
        if (saved.pageIndex >= 0) {
          _initialPageNumber = saved.pageIndex + 1;
          _currentPage = _initialPageNumber;
        }
        if (saved.locatorJson != null && saved.locatorJson!.isNotEmpty) {
          try {
            final map = jsonDecode(saved.locatorJson!) as Map<String, dynamic>;
            _cumulativeReadSeconds =
                ((map['readSeconds'] as num?)?.toInt() ?? 0).clamp(0, 99999999);
          } catch (_) {}
        }
      }

      final bookmark = widget.initialBookmark;
      if (bookmark != null && bookmark.pageIndex >= 0) {
        _initialPageNumber = bookmark.pageIndex + 1;
        _currentPage = _initialPageNumber;
      }

      final source = await ref.read(mediaFileSourceProvider).openRandomAccess(
            widget.entry.sourceRootPath,
            widget.entry.item.relativePath,
          );
      if (!mounted) {
        await source.close();
        return;
      }
      setState(() {
        _byteSource = source;
        _loading = false;
      });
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

  void _scheduleSaveProgress() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), _persistProgress);
  }

  Future<void> _persistProgress() async {
    final repo = _progressRepo;
    if (repo == null || _totalPages <= 0) return;
    final pageIdx = (_currentPage - 1).clamp(0, _totalPages - 1);
    final ratio =
        _totalPages <= 1 ? 1.0 : (pageIdx / (_totalPages - 1)).clamp(0.0, 1.0);
    await repo.saveProgress(
      mediaItemUuid: widget.entry.item.uuid,
      pageIndex: pageIdx,
      totalPages: _totalPages,
      scrollFraction: ratio,
      progressRatio: ratio,
      locatorJson: _cumulativeReadSeconds > 0
          ? jsonEncode({'readSeconds': _cumulativeReadSeconds})
          : null,
    );
  }

  Future<void> _copySelectedPdfText({
    String? overrideText,
    PdfTextSelectionDelegate? delegate,
  }) async {
    final text = (overrideText ?? _selectedPdfTextNotifier.value).trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (delegate != null) {
      await delegate.clearTextSelection();
    }
    _selectedPdfTextNotifier.value = '';
    if (!mounted) return;
    showModernToast(
      context,
      title: AppLocalizations.of(context).readerCopyText,
      message: AppLocalizations.of(context).readerCopiedToast,
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _bookmarkSelectedPdfText({
    String? overrideText,
    PdfTextSelectionDelegate? delegate,
  }) async {
    final raw = (overrideText ?? _selectedPdfTextNotifier.value).trim();
    if (raw.isEmpty) return;
    final excerpt = raw.length > 180 ? raw.substring(0, 180).trim() : raw;
    final l10n = AppLocalizations.of(context);
    final outlineTitle = _findCurrentOutlineTitle();
    final bmTitle = outlineTitle ?? l10n.pdfPageNumber(_currentPage);

    await ref.read(bookmarkRepositoryProvider).addBookmark(
          mediaItemUuid: widget.entry.item.uuid,
          title: bmTitle,
          excerpt: excerpt,
          pageIndex: (_currentPage - 1).clamp(0, 999999),
        );
    if (delegate != null) {
      await delegate.clearTextSelection();
    }
    _selectedPdfTextNotifier.value = '';
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.readerBookmarkSelected,
      message: excerpt,
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _addBookmark() async {
    final l10n = AppLocalizations.of(context);
    final outlineTitle = _findCurrentOutlineTitle();
    final bmTitle =
        outlineTitle ?? l10n.pdfPageNumber(_currentPage);

    await ref.read(bookmarkRepositoryProvider).addBookmark(
          mediaItemUuid: widget.entry.item.uuid,
          title: bmTitle,
          excerpt: l10n.pdfPageOfTotal(_currentPage, _totalPages),
          pageIndex: (_currentPage - 1).clamp(0, 999999),
        );
    if (!mounted) return;
    showModernToast(
      context,
      title: l10n.readerAddBookmark,
      message: '$bmTitle (P.$_currentPage)',
      severity: ModernToastSeverity.success,
      duration: const Duration(seconds: 2),
    );
  }

  String? _findCurrentOutlineTitle() {
    String? best;
    void walk(List<PdfOutlineNode> nodes) {
      for (final n in nodes) {
        final page = n.dest?.pageNumber;
        if (page != null && page <= _currentPage) {
          best = n.title;
        }
        if (n.children.isNotEmpty) walk(n.children);
      }
    }

    walk(_outline);
    return best;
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

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !widget.isActiveTab) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (_layoutFlyout.isOpen || _colorThemeFlyout.isOpen || _ttsFlyout.isOpen) {
      return false;
    }
    if (_isEditableTextFocused()) return false;

    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) return false;
    if (HardwareKeyboard.instance.isAltPressed) return false;

    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final ctrlHeld = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    final key = event.logicalKey;
    if (ctrlHeld &&
        key == LogicalKeyboardKey.keyC &&
        _selectedPdfTextNotifier.value.isNotEmpty) {
      if (isRepeat) return true;
      _copySelectedPdfText();
      return true;
    }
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
      final keys = HardwareKeyboard.instance.logicalKeysPressed;
      final shiftHeld = keys.contains(LogicalKeyboardKey.shiftLeft) ||
          keys.contains(LogicalKeyboardKey.shiftRight);
      if (_pdfController.isReady) {
        if (shiftHeld && _currentPage > 1) {
          _pdfController.goToPage(pageNumber: _currentPage - 1);
        } else if (!shiftHeld && _currentPage < _totalPages) {
          _pdfController.goToPage(pageNumber: _currentPage + 1);
        }
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.pageDown) {
      if (_pdfController.isReady && _currentPage < _totalPages) {
        _pdfController.goToPage(pageNumber: _currentPage + 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.pageUp) {
      if (_pdfController.isReady && _currentPage > 1) {
        _pdfController.goToPage(pageNumber: _currentPage - 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      if (_pdfController.isReady) _pdfController.zoomUp();
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      if (_pdfController.isReady) _pdfController.zoomDown();
      return true;
    }
    return false;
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
                _PdfTtsFlyoutTile(
                  key: const Key('pdf_tts_flyout_start_btn'),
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
                  _PdfTtsFlyoutTile(
                    key: const Key('pdf_tts_flyout_resume_btn'),
                    icon: AppIcons.history,
                    label: l10n.ttsResume,
                    trailing: l10n.pdfPageNumber(savedSpeechAnchor.chapter + 1),
                    palette: palette,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      unawaited(_startSpeech(resume: true));
                    },
                  ),
                ],
              ] else ...[
                _PdfTtsFlyoutTile(
                  key: const Key('pdf_tts_flyout_toggle_btn'),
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
                _PdfTtsFlyoutTile(
                  key: const Key('pdf_tts_flyout_stop_btn'),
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
              _PdfTtsFlyoutTile(
                key: const Key('pdf_tts_flyout_settings_btn'),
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

  Future<void> _startSpeech({bool resume = false}) async {
    if (_byteSource == null || _loading || _error != null) return;
    setState(() => _followSpeech = true);
    final int startPageIndex =
        (_currentPage - 1).clamp(0, math.max(0, _totalPages - 1)).toInt();
    await ref.read(ttsPlaybackProvider.notifier).start(
          widget.entry,
          (chapter: startPageIndex, block: 0, offset: 0),
          resume: resume,
        );
    if (!mounted) return;
    final after = ref.read(ttsPlaybackProvider);
    if (after.entry == null && after.error == null) {
      final l10n = AppLocalizations.of(context);
      showModernToast(
        context,
        title: l10n.ttsTitle,
        message: l10n.pdfTtsEmptyPage,
        severity: ModernToastSeverity.warning,
      );
    }
  }

  void _followCurrentSpeech() {
    if (!_followSpeech || !mounted) return;
    final speech = ref.read(ttsPlaybackProvider);
    if (speech.entry?.item.uuid != widget.entry.item.uuid) return;
    final chunk = speech.chunk;
    if (chunk == null) return;
    final targetPage = chunk.anchor.chapter + 1;
    if (targetPage != _currentPage &&
        targetPage >= 1 &&
        (_totalPages == 0 || targetPage <= _totalPages) &&
        _pdfController.isReady) {
      _pdfController.goToPage(pageNumber: targetPage);
    }
  }

  void _showLayoutModeFlyout(ReaderWorkbenchPalette palette) {
    final l10n = AppLocalizations.of(context);
    showReaderDropdownFlyout<void>(
      controller: _layoutFlyout,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final pdfSettings =
              ref.watch(appSettingsProvider).asData?.value.pdfSettings ??
                  const PdfReaderSettings();
          return AcrylicOverlayPanel(
            darkOverride: palette.isDark,
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: 190,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in [
                    (
                      mode: PdfLayoutMode.continuous,
                      label: l10n.pdfModeContinuous,
                    ),
                    (mode: PdfLayoutMode.singlePage, label: l10n.pdfModeSingle),
                    (mode: PdfLayoutMode.doublePage, label: l10n.pdfModeDouble),
                  ])
                    ListTile.selectable(
                      selected: pdfSettings.layoutMode == entry.mode,
                      title: Text(
                        entry.label,
                        style: TextStyle(
                          color: palette.foreground,
                          fontSize: 12.5,
                        ),
                      ),
                      onPressed: () {
                        ref.read(appSettingsProvider.notifier).updatePdfSettings(
                              pdfSettings.copyWith(layoutMode: entry.mode),
                            );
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

  @override
  void dispose() {
    if (_activitySessionToken != 0) {
      _activityTracker?.endSession(_activitySessionToken);
      _activitySessionToken = 0;
    }
    if (_isHostedTab) {
      HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
      _readingClockTimer?.cancel();
      _saveDebounce?.cancel();
      _persistProgress();
      _byteSource?.close();
    }
    _layoutFlyout.dispose();
    _colorThemeFlyout.dispose();
    _ttsFlyout.dispose();
    _outlineScrollController.dispose();
    _selectedPdfTextNotifier.dispose();
    _isDraggingPdfSelectionNotifier.dispose();
    _pdfSelectionAnchorTick.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isHostedTab) {
      return BookReaderWorkspacePage(
        initialEntry: widget.entry,
        initialBookmark: widget.initialBookmark,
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
      if (chunk != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _followCurrentSpeech();
        });
      }
    });
    final isZh =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh') == 'zh';
    final appSettings =
        ref.watch(appSettingsProvider).asData?.value ?? const AppSettings();
    final reflowThemeSettings = appSettings.reflowSettings;
    final palette = ReaderWorkbenchPalette.fromSettings(reflowThemeSettings);
    final pdfSettings = appSettings.pdfSettings;

    final bookmarks =
        ref.watch(bookBookmarksProvider(widget.entry.item.uuid)).asData?.value ??
            const [];
    final hasCurrentPageBookmark =
        bookmarks.any((bm) => bm.pageIndex == _currentPage - 1);

    final layoutStrategy = switch (pdfSettings.layoutMode) {
      PdfLayoutMode.doublePage => const FacingPagesLayout(),
      PdfLayoutMode.singlePage => const SequentialPagesLayout(),
      PdfLayoutMode.continuous => const SequentialPagesLayout(),
    };
    final paging = pdfSettings.layoutMode == PdfLayoutMode.singlePage
        ? const PdfPaging()
        : null;

    final ratio = _totalPages <= 1
        ? (_totalPages == 1 ? 1.0 : 0.0)
        : ((_currentPage - 1) / (_totalPages - 1)).clamp(0.0, 1.0);
    final pctText = '${(ratio * 100).toStringAsFixed(1)}%';

    return Focus(
      focusNode: _focusNode,
      autofocus: widget.isActiveTab,
      child: ReaderWorkbenchShell(
        palette: palette,
        documentTitle: widget.entry.item.title,
        tabBarConfig: widget.tabBarConfig,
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
          _leftOutlineVisible = visible;
          if (visible) {
            _lastSyncedOutlineIdx = -1;
            if (mounted) setState(() {});
          }
        },
        showFloatingAudio: widget.isActiveTab && !speakingHere,
        ribbonLeading: [
          ReaderToolbarDropdownChip(
            key: const Key('pdf_toolbar_tts_btn'),
            leadingIcon: speakingHere && speech.playing
                ? AppIcons.volume
                : AppIcons.headphones,
            label: l10n.ttsTitle,
            palette: palette,
            controller: _ttsFlyout,
            active: speakingHere,
            tooltip: l10n.ttsTitle,
            onPressed: _byteSource == null || _loading || _error != null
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
            tooltip: AppLocalizations.of(context).previousPage,
            onPressed: _currentPage > 1
                ? () {
                    if (_pdfController.isReady) {
                      _pdfController.goToPage(pageNumber: _currentPage - 1);
                    }
                  }
                : null,
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.forward,
            palette: palette,
            tooltip: AppLocalizations.of(context).nextPage,
            onPressed: _currentPage < _totalPages
                ? () {
                    if (_pdfController.isReady) {
                      _pdfController.goToPage(pageNumber: _currentPage + 1);
                    }
                  }
                : null,
          ),
          const SizedBox(width: 2),
          ReaderToolbarIconButton(
            icon: hasCurrentPageBookmark
                ? AppIcons.bookmarkFilled
                : AppIcons.bookmark,
            palette: palette,
            active: hasCurrentPageBookmark,
            tooltip: l10n.readerAddBookmark,
            onPressed: _addBookmark,
          ),
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarIconButton(
            icon: AppIcons.panelLeft,
            palette: palette,
            active: _pinLeftSidebar,
            tooltip: AppLocalizations.of(context).pinAutoHideOutline,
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
          ReaderToolbarIconButton(
            icon: AppIcons.subtract,
            iconSize: 13.5,
            palette: palette,
            tooltip: AppLocalizations.of(context).zoomOut,
            onPressed: () {
              if (_pdfController.isReady) _pdfController.zoomDown();
            },
          ),
          HoverButton(
            onPressed: () {
              if (_pdfController.isReady) {
                _pdfController.goToPage(pageNumber: _currentPage);
              }
            },
            builder: (context, states) => AnimatedContainer(
              duration: AppDurations.fast,
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: states.isHovered ? palette.hoverBg : Colors.transparent,
                borderRadius: AppRadii.smAll,
              ),
              alignment: Alignment.center,
              child: Text(
                '100%',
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
            tooltip: AppLocalizations.of(context).zoomIn,
            onPressed: () {
              if (_pdfController.isReady) _pdfController.zoomUp();
            },
          ),
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarDropdownChip(
            leadingIcon: AppIcons.singlePage,
            label: switch (pdfSettings.layoutMode) {
              PdfLayoutMode.continuous => l10n.pdfModeContinuous,
              PdfLayoutMode.singlePage => l10n.pdfModeSingle,
              PdfLayoutMode.doublePage => l10n.pdfModeDouble,
            },
            palette: palette,
            controller: _layoutFlyout,
            onPressed: () => _showLayoutModeFlyout(palette),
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
            active: pdfSettings.layoutMode == PdfLayoutMode.singlePage,
            tooltip: l10n.pdfModeSingle,
            onPressed: () => ref
                .read(appSettingsProvider.notifier)
                .updatePdfSettings(
                  pdfSettings.copyWith(layoutMode: PdfLayoutMode.singlePage),
                ),
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.twoColumn,
            palette: palette,
            active: pdfSettings.layoutMode == PdfLayoutMode.doublePage,
            tooltip: l10n.pdfModeDouble,
            onPressed: () => ref
                .read(appSettingsProvider.notifier)
                .updatePdfSettings(
                  pdfSettings.copyWith(layoutMode: PdfLayoutMode.doublePage),
                ),
          ),
          ReaderToolbarIconButton(
            icon: AppIcons.continuousScroll,
            palette: palette,
            active: pdfSettings.layoutMode == PdfLayoutMode.continuous,
            tooltip: l10n.pdfModeContinuous,
            onPressed: () => ref
                .read(appSettingsProvider.notifier)
                .updatePdfSettings(
                  pdfSettings.copyWith(layoutMode: PdfLayoutMode.continuous),
                ),
          ),
          ReaderRibbonDivider(palette: palette),
          ReaderToolbarIconButton(
            icon: AppIcons.pageFit,
            palette: palette,
            active: _immersiveMode,
            tooltip: AppLocalizations.of(context).focusViewEsc,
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
        leftSidebar: _buildLeftOutlineSidebar(l10n, palette, isZh),
        rightSidebar: _buildRightSidebar(l10n, palette, bookmarks, pctText, isZh),
        canvas: _loading
            ? const Center(child: ProgressRing())
            : _error != null || _byteSource == null
                ? Center(
                    child: Text(
                      l10n.errorLoadContent(_error ?? 'Unknown error'),
                      style: TextStyle(color: palette.foreground),
                    ),
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (e) {
                            if (e.buttons == kPrimaryMouseButton) {
                              _isDraggingPdfSelectionNotifier.value = true;
                              _pdfPointerDownLocal = e.localPosition;
                              _pdfPointerUpLocal = e.localPosition;
                            }
                          },
                          onPointerMove: (e) {
                            if (e.buttons == kPrimaryMouseButton &&
                                _isDraggingPdfSelectionNotifier.value) {
                              _pdfPointerUpLocal = e.localPosition;
                            }
                          },
                          onPointerUp: (e) {
                            if (_isDraggingPdfSelectionNotifier.value) {
                              _pdfPointerUpLocal = e.localPosition;
                              _isDraggingPdfSelectionNotifier.value = false;
                              _pdfSelectionAnchorTick.value++;
                            }
                          },
                          onPointerCancel: (_) {
                            if (_isDraggingPdfSelectionNotifier.value) {
                              _isDraggingPdfSelectionNotifier.value = false;
                              _pdfSelectionAnchorTick.value++;
                            }
                          },
                          child: m.Material(
                            type: m.MaterialType.transparency,
                            child: _isWidgetTest
                                ? const SizedBox.expand()
                                : PdfViewer.custom(
                              key: ValueKey(pdfSettings.layoutMode),
                              controller: _pdfController,
                              fileSize: _byteSource!.length,
                              sourceName:
                                  '${widget.entry.sourceRootPath}::${widget.entry.item.relativePath}',
                              initialPageNumber: _initialPageNumber,
                              read: (buffer, position, size) async {
                                final chunk = await _byteSource!
                                    .readRange(position, size);
                                buffer.setRange(0, chunk.length, chunk);
                                return chunk.length;
                              },
                              params: PdfViewerParams(
                                backgroundColor: palette.paperBg,
                                layoutStrategy: layoutStrategy,
                                paging: paging,
                                textSelectionParams: PdfTextSelectionParams(
                                  enabled: true,
                                  showContextMenuAutomatically: false,
                                  onTextSelectionChange: (selection) async {
                                    _activePdfSelection = selection;
                                    final txt = selection.hasSelectedText
                                        ? (await selection.getSelectedText())
                                            .trim()
                                        : '';
                                    if (mounted &&
                                        txt != _selectedPdfTextNotifier.value) {
                                      _selectedPdfTextNotifier.value = txt;
                                    }
                                    if (mounted && txt.isNotEmpty) {
                                      _pdfSelectionAnchorTick.value++;
                                    }
                                  },
                                ),
                                // Disable right-click context menu completely.
                                buildContextMenu: (_, _) => null,
                                onSecondaryTapUp: (_) {},
                                onDocumentChanged: (doc) async {
                                  if (doc == null || !mounted) return;
                                  final outline = await doc.loadOutline();
                                  if (!mounted) return;
                                  setState(() {
                                    _totalPages = doc.pages.length;
                                    _outline = outline;
                                  });
                                },
                                onPageChanged: (pageNumber) {
                                  if (pageNumber == null || !mounted) return;
                                  final curSpeech =
                                      ref.read(ttsPlaybackProvider);
                                  final speechPage =
                                      curSpeech.entry?.item.uuid ==
                                              widget.entry.item.uuid &&
                                          curSpeech.chunk != null
                                      ? curSpeech.chunk!.anchor.chapter + 1
                                      : null;
                                  setState(() {
                                    _currentPage = pageNumber;
                                    if (speechPage != null &&
                                        speechPage != pageNumber) {
                                      _followSpeech = false;
                                    } else if (speechPage == pageNumber) {
                                      _followSpeech = true;
                                    }
                                  });
                                  _scheduleSaveProgress();
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _selectedPdfTextNotifier,
                            _isDraggingPdfSelectionNotifier,
                            _pdfSelectionAnchorTick,
                          ]),
                          builder: (context, _) {
                            final selectedPdfText =
                                _selectedPdfTextNotifier.value;
                            if (_isDraggingPdfSelectionNotifier.value ||
                                selectedPdfText.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            Rect? selBounds;
                            if (_pdfPointerDownLocal != null &&
                                _pdfPointerUpLocal != null) {
                              final raw = Rect.fromPoints(
                                _pdfPointerDownLocal!,
                                _pdfPointerUpLocal!,
                              );
                              selBounds = Rect.fromLTRB(
                                raw.left,
                                raw.top - (raw.height < 16 ? 12 : 0),
                                raw.right + (raw.width < 4 ? 4 : 0),
                                raw.bottom + (raw.height < 16 ? 12 : 0),
                              );
                            }
                            return AnchoredSelectionToolbar(
                              selectionBounds: selBounds,
                              fallbackAnchor: _pdfPointerUpLocal,
                              child: ReaderSelectionActionBar(
                                palette: palette,
                                onCopy: () => _copySelectedPdfText(
                                  overrideText: selectedPdfText,
                                  delegate: _activePdfSelection
                                      as PdfTextSelectionDelegate?,
                                ),
                                onBookmark: () => _bookmarkSelectedPdfText(
                                  overrideText: selectedPdfText,
                                  delegate: _activePdfSelection
                                      as PdfTextSelectionDelegate?,
                                ),
                                onClear: () {
                                  final sel = _activePdfSelection;
                                  if (sel is PdfTextSelectionDelegate) {
                                    sel.clearTextSelection();
                                  }
                                  _selectedPdfTextNotifier.value = '';
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
        floatingBottomBar: _loading || _error != null
            ? null
            : ModernFloatingProgressPill(
                palette: palette,
                currentStepOneBased: _currentPage,
                totalSteps: math.max(1, _totalPages),
                progressPercentText: pctText,
                onPrev: _currentPage > 1
                    ? () {
                        if (_pdfController.isReady) {
                          _pdfController.goToPage(pageNumber: _currentPage - 1);
                        }
                      }
                    : null,
                onNext: _currentPage < _totalPages
                    ? () {
                        if (_pdfController.isReady) {
                          _pdfController.goToPage(pageNumber: _currentPage + 1);
                        }
                      }
                    : null,
                onStepChanged: (target) {
                  setState(() => _currentPage = target);
                  if (_pdfController.isReady) {
                    _pdfController.goToPage(pageNumber: target);
                  }
                },
                onTapPageJump: _totalPages > 1
                    ? () async {
                        final target = await showPageJumpDialog(
                          context,
                          currentPage: _currentPage,
                          totalPages: _totalPages,
                        );
                        if (target != null && mounted) {
                          setState(() => _currentPage = target);
                          if (_pdfController.isReady) {
                            _pdfController.goToPage(pageNumber: target);
                          }
                        }
                      }
                    : null,
              ),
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

  Widget _buildLeftOutlineSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    bool isZh,
  ) {
    final visibleNodes =
        <({String key, PdfOutlineNode node, int depth, bool hasChildren})>[];

    void walk(List<PdfOutlineNode> nodes, int depth, String prefix) {
      for (var i = 0; i < nodes.length; i++) {
        final n = nodes[i];
        final key = '$prefix/$i';
        final hasKids = n.children.isNotEmpty;
        visibleNodes.add(
          (key: key, node: n, depth: depth, hasChildren: hasKids),
        );
        if (hasKids && !_collapsedOutlineKeys.contains(key)) {
          walk(n.children, depth + 1, key);
        }
      }
    }

    walk(_outline, 0, 'root');

    var activeOutlineIdx = -1;
    for (var i = 0; i < visibleNodes.length; i++) {
      final destPage = visibleNodes[i].node.dest?.pageNumber;
      final nextDestPage = i + 1 < visibleNodes.length
          ? visibleNodes[i + 1].node.dest?.pageNumber
          : null;
      if (destPage != null &&
          _currentPage >= destPage &&
          (nextDestPage == null || _currentPage < nextDestPage)) {
        activeOutlineIdx = i;
        break;
      }
      if (destPage != null && _currentPage >= destPage) {
        activeOutlineIdx = i;
      }
    }

    if ((_leftOutlineVisible || _pinLeftSidebar) &&
        activeOutlineIdx >= 0 &&
        activeOutlineIdx != _lastSyncedOutlineIdx) {
      final shouldAnimate = _lastSyncedOutlineIdx >= 0;
      _lastSyncedOutlineIdx = activeOutlineIdx;
      final targetIdx = activeOutlineIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          scrollReaderTocToIndex(
            _outlineScrollController,
            targetIdx,
            animate: shouldAnimate,
          );
        }
      });
    }

    final remainingPages = math.max(0, _totalPages - _currentPage);
    final estMinutes =
        remainingPages == 0 ? 0 : math.max(1, (remainingPages * 1.2).ceil());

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
              if (activeOutlineIdx >= 0)
                ReaderToolbarIconButton(
                  key: const Key('pdf_toc_locate_current_btn'),
                  icon: AppIcons.target,
                  iconSize: 13.5,
                  palette: palette,
                  tooltip: isZh ? '定位当前章节' : 'Jump to current chapter',
                  onPressed: () => scrollReaderTocToIndex(
                    _outlineScrollController,
                    activeOutlineIdx,
                    animate: true,
                  ),
                ),
              ReaderToolbarIconButton(
                icon: _pinLeftSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13.5,
                palette: palette,
                active: _pinLeftSidebar,
                tooltip: AppLocalizations.of(context).pinUnpinOutline,
                onPressed: () =>
                    setState(() => _pinLeftSidebar = !_pinLeftSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: visibleNodes.isEmpty
              ? Center(
                  child: Text(
                    l10n.readerNoToc,
                    style: TextStyle(color: palette.muted, fontSize: 12.5),
                  ),
                )
              : ListView.builder(
                  key: const Key('pdf_toc_list_view'),
                  controller: _outlineScrollController,
                  primary: false,
                  itemExtent: ReaderTocItemTile.itemExtent,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: visibleNodes.length,
                  itemBuilder: (context, idx) {
                    final item = visibleNodes[idx];
                    final destPage = item.node.dest?.pageNumber;
                    final nextDestPage = idx + 1 < visibleNodes.length
                        ? visibleNodes[idx + 1].node.dest?.pageNumber
                        : null;
                    final isCurrent = destPage != null &&
                        _currentPage >= destPage &&
                        (nextDestPage == null || _currentPage < nextDestPage);
                    final isExpanded =
                        !_collapsedOutlineKeys.contains(item.key);

                    return ReaderTocItemTile(
                      title: item.node.title,
                      palette: palette,
                      selected: isCurrent,
                      depth: item.depth,
                      isGroupHeader: item.hasChildren,
                      isExpanded: isExpanded,
                      trailingText: destPage != null ? '$destPage' : null,
                      onToggleExpand: item.hasChildren
                          ? () => setState(() {
                                if (isExpanded) {
                                  _collapsedOutlineKeys.add(item.key);
                                } else {
                                  _collapsedOutlineKeys.remove(item.key);
                                }
                              })
                          : null,
                      onTap: () {
                        if (destPage != null && _pdfController.isReady) {
                          _pdfController.goToPage(pageNumber: destPage);
                        }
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
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(AppIcons.singlePage, size: 14, color: palette.muted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _totalPages <= 0
                      ? '-'
                      : (isZh
                          ? '第 $_currentPage / $_totalPages 页 · '
                              '${estMinutes == 0 ? "最后一页" : "约 $estMinutes 分钟读完"}'
                          : 'P. $_currentPage/$_totalPages · ~${estMinutes}m left'),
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

  Widget _buildRightSidebar(
    AppLocalizations l10n,
    ReaderWorkbenchPalette palette,
    List<dynamic> bookmarks,
    String pctText,
    bool isZh,
  ) {
    final pagesPerHour = _cumulativeReadSeconds >= 60 && _currentPage > 1
        ? ((_currentPage / (_cumulativeReadSeconds / 3600)))
            .round()
            .clamp(10, 300)
        : 45;

    final statsCard = ReaderStatsSummaryCard(
      palette: palette,
      isZh: isZh,
      readDurationText: formatReadDuration(_cumulativeReadSeconds, l10n),
      progressPercentText: pctText,
      speedText: l10n.pdfSpeedPagesPerHour(pagesPerHour),
      bookmarkCountText: l10n.bookmarksCountShort(bookmarks.length),
    );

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
              _PdfTabButton(
                icon: AppIcons.bookmark,
                label: l10n.readerBookmarks,
                active: _rightTab == _PdfInspectorTab.bookmarks,
                palette: palette,
                onTap: () =>
                    setState(() => _rightTab = _PdfInspectorTab.bookmarks),
              ),
              _PdfTabButton(
                icon: AppIcons.stats,
                label: AppLocalizations.of(context).stats,
                active: _rightTab == _PdfInspectorTab.stats,
                palette: palette,
                onTap: () => setState(() => _rightTab = _PdfInspectorTab.stats),
              ),
              ReaderToolbarIconButton(
                icon: _pinRightSidebar ? AppIcons.pinFilled : AppIcons.pin,
                iconSize: 13,
                palette: palette,
                active: _pinRightSidebar,
                tooltip: AppLocalizations.of(context).pinUnpinInspector,
                onPressed: () =>
                    setState(() => _pinRightSidebar = !_pinRightSidebar),
              ),
            ],
          ),
        ),
        Expanded(
          child: _rightTab == _PdfInspectorTab.bookmarks
              ? Padding(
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
                              key: const Key('pdf_export_bookmarks_btn'),
                              onPressed: () {
                                unawaited(
                                  showReadingNotesExportDialog(
                                    context: context,
                                    ref: ref,
                                    bookTitle: widget.entry.item.title,
                                    author: widget.entry.item.author,
                                    bookmarks: bookmarks
                                        .whereType<BookBookmark>()
                                        .toList(),
                                    isPdf: true,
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
                                  Icon(
                                    AppIcons.add,
                                    size: 12.5,
                                    color: palette.foreground,
                                  ),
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
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: bookmarks.length,
                                itemBuilder: (context, idx) {
                                  final bm = bookmarks[idx];
                                  final pageNum = (bm.pageIndex as int) + 1;
                                  final timeStr = formatRelativeBookmarkTime(
                                    bm.createdAt as DateTime,
                                    l10n,
                                  );
                                  return ReaderBookmarkTile(
                                    palette: palette,
                                    title: bm.title as String,
                                    metaSubtitle: l10n.pdfBookmarkMeta(pageNum, timeStr),
                                    highlighted: pageNum == _currentPage,
                                    onDelete: () => ref
                                        .read(bookmarkRepositoryProvider)
                                        .softDeleteBookmark(bm.uuid as String),
                                    onTap: () {
                                      if (_pdfController.isReady) {
                                        _pdfController.goToPage(
                                          pageNumber: pageNum,
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    statsCard,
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
                      child: Row(
                        children: [
                          Text(
                            AppLocalizations.of(context).currentPage,
                            style: TextStyle(
                              color: palette.muted,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$_currentPage / $_totalPages',
                            style: TextStyle(
                              color: palette.foreground,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PdfTabButton extends StatelessWidget {
  const _PdfTabButton({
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

class _PdfTtsFlyoutTile extends StatelessWidget {
  const _PdfTtsFlyoutTile({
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
  Widget build(BuildContext context) {
    final pal = context.palette;
    return HoverButton(
      onPressed: onTap,
      builder: (context, states) {
        final hovered = states.isHovered;
        final bg = primary
            ? (hovered
                ? palette.accent.withValues(alpha: 0.9)
                : palette.accent)
            : danger
            ? (hovered
                ? pal.danger.withValues(alpha: 0.16)
                : pal.danger.withValues(alpha: 0.08))
            : (hovered ? palette.hoverBg : Colors.transparent);
        final fg = primary
            ? Colors.white
            : danger
            ? pal.danger
            : palette.foreground;
        return AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                Text(
                  trailing!,
                  style: TextStyle(
                    fontSize: 11,
                    color: primary ? Colors.white.withValues(alpha: 0.85) : palette.muted,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
