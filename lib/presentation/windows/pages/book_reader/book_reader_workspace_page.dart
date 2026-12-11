import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import '../../../../core/l10n/app_localizations.dart';

import '../../../../application/library/library_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/utils/text_encoding.dart';
import '../../../../domain/datasources/desktop_host_service.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../../../domain/entities/reading_progress.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/acrylic_overlay_panel.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/reader_workbench_shell.dart';
import 'pdf_reader_page.dart';
import 'reflow_reader_page.dart';

/// Multi-tab Book Reader Workspace allowing users to open multiple EPUB, TXT,
/// and PDF books simultaneously in top browser-style tabs without closing
/// previously opened books.
class BookReaderWorkspacePage extends ConsumerStatefulWidget {
  const BookReaderWorkspacePage({
    super.key,
    required this.initialEntry,
    this.initialTxtEncoding,
    this.initialBookmark,
  });

  final MediaItemWithProgress initialEntry;
  final TextEncoding? initialTxtEncoding;
  final BookBookmark? initialBookmark;

  @override
  ConsumerState<BookReaderWorkspacePage> createState() =>
      _BookReaderWorkspacePageState();
}

class _BookReaderWorkspacePageState
    extends ConsumerState<BookReaderWorkspacePage> {
  late final List<MediaItemWithProgress> _openTabs = [widget.initialEntry];
  int _activeTabIndex = 0;

  final FlyoutController _addBookFlyout = FlyoutController();
  final TextEditingController _filterController = TextEditingController();

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void dispose() {
    _addBookFlyout.dispose();
    _filterController.dispose();
    super.dispose();
  }

  void _selectTabById(String uuid) {
    final idx = _openTabs.indexWhere((e) => e.item.uuid == uuid);
    if (idx >= 0 && idx != _activeTabIndex) {
      setState(() => _activeTabIndex = idx);
    }
  }

  void _openOrActivateBook(MediaItemWithProgress book) {
    final existingIdx =
        _openTabs.indexWhere((e) => e.item.uuid == book.item.uuid);
    if (existingIdx >= 0) {
      setState(() => _activeTabIndex = existingIdx);
      return;
    }
    setState(() {
      _openTabs.add(book);
      _activeTabIndex = _openTabs.length - 1;
    });
  }

  void _closeTabById(String uuid) {
    if (_openTabs.length <= 1) {
      _exitWorkspace();
      return;
    }
    final idx = _openTabs.indexWhere((e) => e.item.uuid == uuid);
    if (idx < 0) return;

    setState(() {
      _openTabs.removeAt(idx);
      if (_activeTabIndex >= _openTabs.length) {
        _activeTabIndex = _openTabs.length - 1;
      } else if (_activeTabIndex > idx) {
        _activeTabIndex -= 1;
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
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _detachTabToNewWindow(String uuid) async {
    final launched =
        await ref.read(desktopHostServiceProvider).openDetachedWindow(
              DetachedWindowLaunchSpec(
                role: DetachedWindowRole.reader,
                itemUuid: uuid,
              ),
            );
    if (!mounted || !launched) return;
    _closeTabById(uuid);
  }

  void _showAddBookFlyout(ReaderWorkbenchPalette palette, bool isZh) {
    _filterController.clear();
    showReaderDropdownFlyout<void>(
      controller: _addBookFlyout,
      placement: FlyoutPlacementMode.bottomLeft,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setFlyoutState) => Consumer(
          builder: (context, ref, _) {
            final allBooks =
                ref.watch(libraryItemsProvider(MediaType.book)).asData?.value ??
                    const <MediaItemWithProgress>[];
            final q = _filterController.text.trim().toLowerCase();
            final filtered = q.isEmpty
                ? allBooks
                : allBooks.where((b) {
                    return b.item.title.toLowerCase().contains(q) ||
                        (b.item.originalTitle?.toLowerCase().contains(q) ??
                            false);
                  }).toList();

            return AcrylicOverlayPanel(
              darkOverride: palette.isDark,
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: 300,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        AppLocalizations.of(context).openBookInNewTab,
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
                            AppLocalizations.of(context).filterBooks,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: modernInputDecoration(context.palette),
                        prefix: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Icon(
                            AppIcons.search,
                            size: 14,
                            color: palette.muted,
                          ),
                        ),
                        onChanged: (_) => setFlyoutState(() {}),
                      ),
                      const SizedBox(height: 8),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: Text(
                              AppLocalizations.of(context).noMatchingBooks,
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
                              final b = filtered[idx];
                              final alreadyOpen = _openTabs
                                  .any((t) => t.item.uuid == b.item.uuid);
                              return ListTile(
                                leading: Icon(
                                  b.item.subType == MediaSubType.pdf
                                      ? AppIcons.pdf
                                      : AppIcons.book,
                                  size: 15,
                                  color: alreadyOpen
                                      ? palette.accent
                                      : palette.muted,
                                ),
                                title: Text(
                                  b.item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.foreground,
                                    fontSize: 12.5,
                                    fontWeight: alreadyOpen
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                                trailing: alreadyOpen
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.activeItemBg,
                                          borderRadius: AppRadii.fullAll,
                                        ),
                                        child: Text(
                                          AppLocalizations.of(context).uiOpen,
                                          style: TextStyle(
                                            color: palette.accent,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        AppIcons.add,
                                        size: 14,
                                        color: palette.muted,
                                      ),
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  _openOrActivateBook(b);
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

    final tabDescriptors = [
      for (final e in _openTabs)
        ReaderTabItem(
          id: e.item.uuid,
          title: e.item.title,
          icon: e.item.subType == MediaSubType.pdf
              ? AppIcons.pdf
              : AppIcons.book,
        ),
    ];
    final activeId = _openTabs[_activeTabIndex].item.uuid;

    final tabConfig = ReaderTabBarConfig(
      tabs: tabDescriptors,
      activeTabId: activeId,
      onSelectTab: _selectTabById,
      onCloseTab: _closeTabById,
      onExitWorkspace: _exitWorkspace,
      onDetachTab: (uuid) => unawaited(_detachTabToNewWindow(uuid)),
      addTabButtonBuilder: (palette) => FlyoutTarget(
        controller: _addBookFlyout,
        child: ReaderToolbarIconButton(
          icon: AppIcons.add,
          iconSize: 13,
          palette: palette,
          tooltip: AppLocalizations.of(context).openBookInNewTab2,
          onPressed: () => _showAddBookFlyout(palette, isZh),
        ),
      ),
    );

    return IndexedStack(
      index: _activeTabIndex,
      children: [
        for (var i = 0; i < _openTabs.length; i++)
          _openTabs[i].item.subType == MediaSubType.pdf
              ? PdfReaderPage(
                  key: ValueKey('pdf-tab-${_openTabs[i].item.uuid}'),
                  entry: _openTabs[i],
                  initialBookmark:
                      _openTabs[i].item.uuid == widget.initialEntry.item.uuid
                      ? widget.initialBookmark
                      : null,
                  tabBarConfig: tabConfig,
                  isActiveTab: i == _activeTabIndex,
                )
              : ReflowReaderPage(
                  key: ValueKey('reflow-tab-${_openTabs[i].item.uuid}'),
                  entry: _openTabs[i],
                  initialBookmark:
                      _openTabs[i].item.uuid == widget.initialEntry.item.uuid
                      ? widget.initialBookmark
                      : null,
                  tabBarConfig: tabConfig,
                  isActiveTab: i == _activeTabIndex,
                  initialTxtEncoding: i == 0 ? widget.initialTxtEncoding : null,
                ),
      ],
    );
  }
}
