import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/library/book_collections_controller.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/library/video_scraper_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../application/sources/sources_controller.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/book_collection.dart';
import '../../../../domain/entities/library_organization.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/library_organization_dialogs.dart';
import '../../widgets/media_item_context_menu.dart';
import '../../widgets/media_poster_card.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/episode_check_dialog.dart';
import '../../widgets/scan_feedback_helper.dart';
import '../book_reader/pdf_reader_page.dart';
import '../book_reader/reflow_reader_page.dart';
import '../comic_reader/comic_reader_page.dart';
import '../online/online_source_manager_dialog.dart';
import 'audio_album_page.dart';
import 'book_collection_page.dart';
import 'comic_detail_page.dart';
import 'video_collection_page.dart';

/// Unified responsive library page for Comics, Books (with multi-select Book
/// Collections), and Videos featuring `AutoSuggestBox` search, `CommandBar`
/// actions, and adaptive Grid / List views.
class MediaLibraryPage extends ConsumerStatefulWidget {
  const MediaLibraryPage({
    super.key,
    required this.mediaType,
    required this.onGoToSources,
    this.onOpenOnline,
    this.onOpenCollection,
  });

  final MediaType mediaType;
  final VoidCallback onGoToSources;
  final VoidCallback? onOpenOnline;
  final ValueChanged<BookCollectionWithItems>? onOpenCollection;

  @override
  ConsumerState<MediaLibraryPage> createState() => _MediaLibraryPageState();
}

enum _VideoLibraryFilter { all, unscraped, movies, series }

class _MediaLibraryPageState extends ConsumerState<MediaLibraryPage> {
  final TextEditingController _searchController = TextEditingController();
  final FlyoutController _scrapeFlyoutController = FlyoutController();
  _VideoLibraryFilter _videoFilter = _VideoLibraryFilter.all;

  bool _isUnscrapedVideo(MediaItemWithProgress e) =>
      e.item.summary == null ||
      e.item.summary!.trim().isEmpty ||
      e.item.rating == null;

  List<BookLibraryEntry> _applyAllFiltersToEntries(
    List<BookLibraryEntry> entries,
    LibraryViewState viewState,
  ) {
    final hasVideoFilter = widget.mediaType == MediaType.video &&
        _videoFilter != _VideoLibraryFilter.all;
    final hasAudioCategoryFilter = widget.mediaType == MediaType.audio &&
        viewState.audioFilter != AudioLibraryFilter.all;
    if (!hasVideoFilter &&
        !hasAudioCategoryFilter &&
        !viewState.hasActiveFilters) {
      return entries;
    }

    bool matchesItem(MediaItemWithProgress e) {
      if (hasVideoFilter) {
        final okVideo = switch (_videoFilter) {
          _VideoLibraryFilter.all => true,
          _VideoLibraryFilter.unscraped => _isUnscrapedVideo(e),
          _VideoLibraryFilter.movies =>
            e.item.subType != MediaSubType.videoCollection,
          _VideoLibraryFilter.series =>
            e.item.subType == MediaSubType.videoCollection,
        };
        if (!okVideo) return false;
      }
      return matchesLibraryViewFilters(e, viewState);
    }

    return entries.where((entry) {
      return switch (entry) {
        StandaloneBookEntry(:final book) => matchesItem(book),
        CollectionBookEntry(:final collectionWithItems) =>
          collectionWithItems.items.any(matchesItem),
      };
    }).toList();
  }

  Future<void> _playAllVisibleAudios(
    List<MediaItemWithProgress> items,
  ) async {
    if (items.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final queued =
        await ref.read(audioPlaybackProvider.notifier).playItems(items);
    if (!mounted) return;
    final err = ref.read(audioPlaybackProvider).errorMessage;
    if (err != null && err.trim().isNotEmpty) {
      showModernToast(
        context,
        title: l10n.audioPlayAll,
        message: err,
        severity: ModernToastSeverity.error,
        duration: const Duration(seconds: 4),
      );
      return;
    }
    if (queued > 0) {
      showModernToast(
        context,
        title: l10n.audioPlayAll,
        message: l10n.audioAddedTracksToQueue(queued),
        severity: ModernToastSeverity.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  @override
  void didUpdateWidget(covariant MediaLibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaType != widget.mediaType) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(bookSelectionProvider.notifier).exitSelectionMode();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrapeFlyoutController.dispose();
    super.dispose();
  }

  Future<void> _onBatchScrapeVideos({required bool onlyUnscraped}) async {
    final items = ref.read(libraryItemsProvider(MediaType.video)).asData?.value ??
        const <MediaItemWithProgress>[];
    if (items.isEmpty) return;

    await _runBatchScrape(items, onlyUnscraped: onlyUnscraped);
  }

  Future<void> _onBatchScrapeSelectedVideos(
    List<MediaItemWithProgress> chosen,
  ) async {
    if (chosen.isEmpty) return;
    ref.read(bookSelectionProvider.notifier).exitSelectionMode();
    await _runBatchScrape(chosen, onlyUnscraped: false);
  }

  Future<void> _runBatchScrape(
    List<MediaItemWithProgress> targets, {
    required bool onlyUnscraped,
  }) async {
    final summary = await ref
        .read(videoScraperControllerProvider.notifier)
        .scrapeBatch(targets, onlyUnscraped: onlyUnscraped);
    if (!mounted || summary == null) return;

    final message = summary.total == 0
        ? (AppLocalizations.of(context).allVideosAlreadyHaveMetadata)
        : (summary.cancelled
            ? AppLocalizations.of(context).videoScrapeCancelledSummary(
                summary.total,
                summary.succeeded,
                summary.failed,
              )
            : AppLocalizations.of(context).videoScrapeCompletedSummary(
                summary.total,
                summary.succeeded,
                summary.failed,
              ));

    showModernToast(
      context,
      title: AppLocalizations.of(context).videoScrapingComplete,
      message: message,
      severity: summary.succeeded > 0 || summary.total == 0
          ? ModernToastSeverity.success
          : ModernToastSeverity.warning,
      duration: const Duration(seconds: 4),
    );
  }

  Future<void> _onRefreshScan() async {
    final result = await ref
        .read(scanControllerProvider.notifier)
        .scanAll(filterType: widget.mediaType);
    if (!mounted || result == null) return;
    showScanResultToast(context, result);
  }

  Future<void> _openEntry(MediaItemWithProgress entry) async {
    final item = entry.item;
    switch (item.mediaType) {
      case MediaType.comic:
        final chapters = await ref.read(itemChaptersProvider(item.uuid).future);
        if (!mounted) return;
        if (chapters.length <= 1) {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => ComicReaderPage(
                entry: entry,
                chapters: chapters,
                initialChapterIndex: 0,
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
              builder: (_) => PdfReaderPage(entry: entry),
            ),
          );
        } else {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => ReflowReaderPage(entry: entry),
            ),
          );
        }

      case MediaType.video:
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => VideoCollectionPage(entry: entry),
          ),
        );

      case MediaType.audio:
        if (item.subType == MediaSubType.audioAlbum) {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => AudioAlbumPage(entry: entry),
            ),
          );
        } else {
          await ref.read(audioPlaybackProvider.notifier).playItem(entry);
        }
    }
  }

  Future<void> _openBookCollection(BookCollectionWithItems col) async {
    final openCollection = widget.onOpenCollection;
    if (openCollection != null) {
      openCollection(col);
      return;
    }
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BookCollectionPage(
          collectionUuid: col.collection.uuid,
          initialTitle: col.collection.title,
        ),
      ),
    );
  }

  Future<void> _showAddToCollectionDialog(
    List<MediaItemWithProgress> selectedBooks,
  ) async {
    if (selectedBooks.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final existingCollections =
        ref.read(collectionsByTypeProvider(widget.mediaType));

    var createNew = true;
    String? chosenExistingUuid = existingCollections.firstOrNull?.collection.uuid;
    final nameController = TextEditingController(
      text: suggestCollectionTitle(
        selectedBooks.map((e) => e.item.title).toList(),
      ),
    );

    String? addedCollectionTitle;
    var submitting = false;

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dlgRef, _) {
          final liveCollections =
              dlgRef.watch(collectionsByTypeProvider(widget.mediaType));
          if (chosenExistingUuid == null ||
              !liveCollections.any((c) => c.collection.uuid == chosenExistingUuid)) {
            chosenExistingUuid = liveCollections.firstOrNull?.collection.uuid;
          }
          if (liveCollections.isEmpty) {
            createNew = true;
          }
          return StatefulBuilder(
            builder: (ctx, setDlgState) {
              final pal = ctx.palette;
              return ModernModalDialog(
                title: l10n.addToCollection,
                subtitle: l10n.selectedCount(selectedBooks.length),
                icon: AppIcons.collection,
                maxWidth: 440,
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (liveCollections.isNotEmpty) ...[
                      ModernSegmentedControl<bool>(
                        value: createNew,
                        onChanged: (v) => setDlgState(() => createNew = v),
                        options: [
                          ModernOption(
                            value: true,
                            label: l10n.createCollection,
                          ),
                          ModernOption(
                            value: false,
                            label: l10n.existingCollection,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (createNew) ...[
                      Text(
                        l10n.createCollection,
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
                          placeholder: l10n.collectionNamePlaceholder,
                          maxLines: 1,
                          autofocus: true,
                          unfocusedColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          decoration: modernInputDecoration(pal),
                        ),
                      ),
                    ] else ...[
                      Text(
                        l10n.existingCollection,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ModernDropdownPill<String>(
                        value: chosenExistingUuid ??
                            liveCollections.first.collection.uuid,
                        expand: true,
                        minWidth: 280,
                        maxWidth: 380,
                        onChanged: (v) =>
                            setDlgState(() => chosenExistingUuid = v),
                        options: [
                          for (final c in liveCollections)
                            ModernOption(
                              value: c.collection.uuid,
                              label:
                                  '${c.collection.title} (${l10n.volumesCount(c.volumeCount)})',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
                actions: [
                  ModernPillButton(
                    label: l10n.cancel,
                    variant: ModernButtonVariant.ghost,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  ModernPillButton(
                    label: l10n.confirm,
                    variant: ModernButtonVariant.primary,
                    loading: submitting,
                    onPressed: submitting
                        ? null
                        : () async {
                            final uuids =
                                selectedBooks.map((e) => e.item.uuid).toList();
                            final repo =
                                ref.read(bookCollectionRepositoryProvider);
                            if (createNew) {
                              final title = nameController.text.trim();
                              if (title.isEmpty) return;
                              setDlgState(() => submitting = true);
                              await repo.createCollection(
                                title: title,
                                mediaItemUuids: uuids,
                                mediaType: widget.mediaType,
                              );
                              addedCollectionTitle = title;
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            } else if (chosenExistingUuid != null) {
                              setDlgState(() => submitting = true);
                              final target = liveCollections
                                  .where(
                                    (c) =>
                                        c.collection.uuid == chosenExistingUuid,
                                  )
                                  .firstOrNull;
                              await repo.addBooksToCollection(
                                collectionUuid: chosenExistingUuid!,
                                mediaItemUuids: uuids,
                              );
                              addedCollectionTitle = target?.collection.title;
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            }
                          },
                  ),
                ],
              );
            },
          );
        },
      ),
    );

    nameController.dispose();

    if (addedCollectionTitle != null && mounted) {
      ref.read(bookSelectionProvider.notifier).exitSelectionMode();
      showModernToast(
        context,
        title: l10n.addToCollection,
        message: l10n.collectionUpdated(addedCollectionTitle!),
        severity: ModernToastSeverity.success,
      );
    }
  }

  String _pageTitle(AppLocalizations l10n) => switch (widget.mediaType) {
        MediaType.comic => l10n.navComics,
        MediaType.book => l10n.navBooks,
        MediaType.video => l10n.navVideos,
        MediaType.audio => l10n.navAudio,
      };

  IconData _pageIcon() => switch (widget.mediaType) {
        MediaType.comic => AppIcons.comic,
        MediaType.book => AppIcons.book,
        MediaType.video => AppIcons.video,
        MediaType.audio => AppIcons.audio,
      };

  String _sortLabel(LibrarySortBy sort, AppLocalizations l10n) =>
      switch (sort) {
        LibrarySortBy.titleAsc => l10n.sortTitleAsc,
        LibrarySortBy.titleDesc => l10n.sortTitleDesc,
        LibrarySortBy.addedDesc => l10n.sortAddedDesc,
        LibrarySortBy.recentRead => l10n.sortRecentRead,
        LibrarySortBy.ratingDesc => l10n.ratingHighToLow,
        LibrarySortBy.yearDesc => l10n.releaseYear,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final viewState = ref.watch(libraryViewProvider)[widget.mediaType] ??
        const LibraryViewState();
    final scanState = ref.watch(scanControllerProvider);
    final isVideoLibrary = widget.mediaType == MediaType.video;
    final isAudioLibrary = widget.mediaType == MediaType.audio;
    final scrapeState = isVideoLibrary
        ? ref.watch(videoScraperControllerProvider)
        : const VideoScrapeProgressState();
    final bookSelection = ref.watch(bookSelectionProvider);

    final unifiedEntriesAsync =
        ref.watch(mediaLibraryEntriesProvider(widget.mediaType));
    final visibleEntriesAsync = unifiedEntriesAsync.whenData(
      (entries) => _applyAllFiltersToEntries(entries, viewState),
    );
    final allRawItems =
        ref.watch(libraryItemsProvider(widget.mediaType)).asData?.value ??
            const <MediaItemWithProgress>[];
    final allVideoItems =
        isVideoLibrary ? allRawItems : const <MediaItemWithProgress>[];
    final allAudioItems =
        isAudioLibrary ? allRawItems : const <MediaItemWithProgress>[];
    final allTags = ref.watch(mediaTagsStreamProvider).asData?.value ??
        const <MediaTag>[];
    final visibleAudioItems = isAudioLibrary
        ? <MediaItemWithProgress>[
            for (final entry
                in visibleEntriesAsync.asData?.value ??
                    const <BookLibraryEntry>[])
              ...switch (entry) {
                StandaloneBookEntry(:final book) => [book],
                CollectionBookEntry(:final collectionWithItems) =>
                  collectionWithItems.items.where(
                    (e) => matchesLibraryViewFilters(e, viewState),
                  ),
              },
          ]
        : const <MediaItemWithProgress>[];
    final allSources = ref.watch(mediaSourcesProvider).asData?.value ?? const [];
    final typeSources =
        allSources.where((s) => s.mediaType == widget.mediaType).toList();
    final availableYears = allRawItems
        .map((e) => e.item.year)
        .whereType<int>()
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final authors = !isVideoLibrary
        ? ref.watch(libraryAuthorsProvider(widget.mediaType))
        : const <({String author, int count})>[];

    final int? itemCount = visibleEntriesAsync.asData?.value.length;

    final pal = context.palette;
    final activeQuery = _searchController.text.trim().toLowerCase();
    String? buildSummarySnippet(String? summary) {
      if (activeQuery.isEmpty ||
          summary == null ||
          !summary.toLowerCase().contains(activeQuery)) {
        return null;
      }
      final rawSum = summary.replaceAll(RegExp(r'\s+'), ' ').trim();
      final idx = rawSum.toLowerCase().indexOf(activeQuery);
      if (idx < 0) return null;
      final start = (idx - 10).clamp(0, rawSum.length);
      final end = (idx + activeQuery.length + 24).clamp(start, rawSum.length);
      return '${start > 0 ? '…' : ''}${rawSum.substring(start, end)}${end < rawSum.length ? '…' : ''}';
    }

    final List<AutoSuggestBoxItem<String>> suggestions =
        unifiedEntriesAsync.asData?.value.map((e) {
              String? metaHint;
              if (e is StandaloneBookEntry) {
                final it = e.book.item;
                final parts = <String>[
                  if (it.author != null && it.author!.trim().isNotEmpty)
                    it.author!.trim(),
                  if (it.publisher != null && it.publisher!.trim().isNotEmpty)
                    it.publisher!.trim(),
                ];
                if (activeQuery.isNotEmpty &&
                    !it.title.toLowerCase().contains(activeQuery)) {
                  final snippet = buildSummarySnippet(it.summary);
                  if (snippet != null) parts.add(snippet);
                }
                if (parts.isNotEmpty) metaHint = parts.join(' · ');
              } else if (e is CollectionBookEntry && activeQuery.isNotEmpty) {
                final col = e.collectionWithItems;
                if (!col.collection.title.toLowerCase().contains(activeQuery)) {
                  for (final m in col.items) {
                    final it = m.item;
                    final snippet = buildSummarySnippet(it.summary);
                    if (snippet != null) {
                      metaHint = '${it.title} · $snippet';
                      break;
                    }
                    if ((it.author?.toLowerCase().contains(activeQuery) ??
                            false) ||
                        (it.publisher?.toLowerCase().contains(activeQuery) ??
                            false) ||
                        it.title.toLowerCase().contains(activeQuery)) {
                      metaHint = it.author != null && it.author!.isNotEmpty
                          ? '${it.title} · ${it.author}'
                          : it.title;
                      break;
                    }
                  }
                }
              }
              return AutoSuggestBoxItem<String>(
                value: e.displayTitle,
                label: e.displayTitle,
                child: metaHint == null
                    ? Text(
                        e.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: pal.textPrimary,
                            ),
                          ),
                          Text(
                            metaHint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: pal.textTertiary,
                            ),
                          ),
                        ],
                      ),
              );
            }).toList() ??
            const [];

    final selectableStandaloneItems = unifiedEntriesAsync.asData?.value
            .whereType<StandaloneBookEntry>()
            .map((e) => e.book)
            .toList() ??
        const <MediaItemWithProgress>[];
    final availableSorts = widget.mediaType == MediaType.video
        ? const [
            LibrarySortBy.titleAsc,
            LibrarySortBy.titleDesc,
            LibrarySortBy.addedDesc,
            LibrarySortBy.ratingDesc,
            LibrarySortBy.yearDesc,
          ]
        : const [
            LibrarySortBy.titleAsc,
            LibrarySortBy.titleDesc,
            LibrarySortBy.addedDesc,
            LibrarySortBy.recentRead,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---- v2.0 Editorial Header & Responsive Floating Pill Toolbar ----
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final searchWidth = constraints.maxWidth >= 1120
                  ? 248.0
                  : (constraints.maxWidth >= 900 ? 204.0 : 180.0);
              return SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 14,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _pageTitle(l10n),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: pal.textPrimary,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (itemCount != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: pal.accentSoft,
                              borderRadius: AppRadii.fullAll,
                            ),
                            child: Text(
                              '$itemCount',
                              style: TextStyle(
                                fontSize: 12,
                                color: pal.accentText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        const SizedBox(width: 16),
                        SizedBox(
                          width: searchWidth,
                          height: 34,
                          child: AutoSuggestBox<String>(
                            controller: _searchController,
                            placeholder: l10n.searchPlaceholder,
                            items: suggestions,
                            // Disable AutoSuggestBox's built-in clear button because we
                            // render our own styled clear action in `trailingIcon`.
                            clearButtonEnabled: false,
                            // Entries are already full-field filtered (title / originalTitle
                            // / author / publisher / summary) by mediaLibraryEntriesProvider,
                            // so preserve all matched entries instead of re-filtering by
                            // title-only label.
                            sorter: (_, items) => items,
                            unfocusedColor: Colors.transparent,
                            decoration: WidgetStateProperty.resolveWith((states) {
                              final focused = states.isFocused;
                              final hovered = states.isHovered;
                              return BoxDecoration(
                                color: focused
                                    ? pal.surface1
                                    : (hovered ? pal.surface3 : pal.surface2),
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(
                                  color: focused
                                      ? pal.accent.withValues(alpha: 0.55)
                                      : (hovered
                                          ? pal.borderHover
                                          : pal.borderSubtle),
                                  width: 1,
                                ),
                              );
                            }),
                            trailingIcon: _searchController.text.isNotEmpty
                                ? ModernIconButton(
                                    icon: AppIcons.close,
                                    size: 26,
                                    iconSize: 13,
                                    onPressed: () {
                                      _searchController.clear();
                                      ref
                                          .read(libraryViewProvider.notifier)
                                          .setSearchQuery(widget.mediaType, '');
                                      setState(() {});
                                    },
                                  )
                                : Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: Icon(
                                      AppIcons.search,
                                      size: 14,
                                      color: pal.textTertiary,
                                    ),
                                  ),
                            onChanged: (text, reason) {
                              ref
                                  .read(libraryViewProvider.notifier)
                                  .setSearchQuery(widget.mediaType, text);
                              setState(() {});
                            },
                            onSelected: (item) {
                              ref
                                  .read(libraryViewProvider.notifier)
                                  .setSearchQuery(
                                    widget.mediaType,
                                    item.value ?? '',
                                  );
                            },
                          ),
                        ),
                      ],
                    ),
                    // Modern Pill Actions (responsive wrap, zero right-edge overflow)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ModernPillButton(
                          icon: AppIcons.globe,
                          label: l10n.onlineSourcesBtn,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          onPressed: widget.onOpenOnline ??
                              () => showOnlineSourceManagerDialog(
                                    context: context,
                                    ref: ref,
                                    initialFilterType: widget.mediaType,
                                  ),
                        ),
                        ModernPillButton(
                          icon: bookSelection.isSelecting
                              ? AppIcons.check
                              : AppIcons.checkboxMultiple,
                          label: bookSelection.isSelecting
                              ? l10n.exitMultiSelect
                              : l10n.multiSelect,
                          compact: true,
                          variant: bookSelection.isSelecting
                              ? ModernButtonVariant.primary
                              : ModernButtonVariant.subtle,
                          onPressed: () {
                            final notifier =
                                ref.read(bookSelectionProvider.notifier);
                            if (bookSelection.isSelecting) {
                              notifier.exitSelectionMode();
                            } else {
                              notifier.enterSelectionMode();
                            }
                          },
                        ),
                        if (isVideoLibrary)
                          ModernIconButton(
                            key: const Key('check_video_library'),
                            icon: AppIcons.checkCircle,
                            tooltip: l10n.checkLibrary,
                            onPressed: () => showEpisodeCheck(context),
                          ),
                        if (isVideoLibrary)
                          FlyoutTarget(
                            controller: _scrapeFlyoutController,
                            child: ModernPillButton(
                              icon: AppIcons.cloudSync,
                              loading: scrapeState.isScraping,
                              label: scrapeState.isScraping
                                  ? l10n.videoScrapingButtonLabel(
                                      scrapeState.processed,
                                      scrapeState.total,
                                    )
                                  : l10n.scrapeWall,
                              trailing: scrapeState.isScraping
                                  ? null
                                  : Icon(
                                      AppIcons.chevronDown,
                                      size: 13,
                                      color: pal.textSecondary,
                                    ),
                              compact: true,
                              variant: ModernButtonVariant.subtle,
                              onPressed: scrapeState.isScraping
                                  ? null
                                  : () {
                                      _scrapeFlyoutController.showFlyout<void>(
                                        autoModeConfiguration:
                                            FlyoutAutoConfiguration(
                                          preferredMode:
                                              FlyoutPlacementMode.bottomRight,
                                        ),
                                        barrierColor: Colors.transparent,
                                        builder: (ctx) => Container(
                                          width: 210,
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: ctx.palette.elevatedSurface,
                                            borderRadius: AppRadii.mdAll,
                                            border: Border.all(
                                              color: ctx.palette.borderHover,
                                            ),
                                            boxShadow:
                                                ctx.palette.overlayShadow(),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              ModernPillButton(
                                                icon: AppIcons.cloudSync,
                                                label:
                                                    l10n.scrapeUnmatchedVideos,
                                                compact: true,
                                                radius: AppRadii.sm,
                                                variant:
                                                    ModernButtonVariant.ghost,
                                                onPressed: () {
                                                  Navigator.of(ctx).pop();
                                                  _onBatchScrapeVideos(
                                                    onlyUnscraped: true,
                                                  );
                                                },
                                              ),
                                              const SizedBox(height: 2),
                                              ModernPillButton(
                                                icon: AppIcons.refresh,
                                                label: l10n.reScrapeAllVideos,
                                                compact: true,
                                                radius: AppRadii.sm,
                                                variant:
                                                    ModernButtonVariant.ghost,
                                                onPressed: () {
                                                  Navigator.of(ctx).pop();
                                                  _onBatchScrapeVideos(
                                                    onlyUnscraped: false,
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                            ),
                          ),
                        ModernPillButton(
                          icon: AppIcons.refresh,
                          loading: scanState.isScanning,
                          tooltip: scanState.isScanning
                              ? formatScanPhaseLabel(scanState, l10n)
                              : l10n.refreshScan,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          onPressed:
                              scanState.isScanning ? null : _onRefreshScan,
                        ),
                        if (!isVideoLibrary && authors.isNotEmpty)
                          ModernDropdownPill<String>(
                            value: viewState.selectedAuthor ?? '',
                            leadingIcon: AppIcons.person,
                            compact: true,
                            minWidth: 164,
                            maxWidth: 240,
                            onChanged: (val) => ref
                                .read(libraryViewProvider.notifier)
                                .setSelectedAuthor(
                                  widget.mediaType,
                                  val.isEmpty ? null : val,
                                ),
                            options: [
                              ModernOption(
                                value: '',
                                label: l10n.allAuthors,
                              ),
                              for (final a in authors)
                                ModernOption(
                                  value: a.author,
                                  label: '${a.author} (${a.count})',
                                ),
                            ],
                          ),
                        ModernDropdownPill<LibrarySortBy>(
                          value: viewState.sortBy,
                          leadingIcon: AppIcons.sort,
                          compact: true,
                          onChanged: (sort) => ref
                              .read(libraryViewProvider.notifier)
                              .setSortBy(widget.mediaType, sort),
                          options: [
                            for (final sort in availableSorts)
                              ModernOption(
                                value: sort,
                                label: _sortLabel(sort, l10n),
                              ),
                          ],
                        ),
                        ModernSegmentedControl<LibraryViewMode>(
                          value: viewState.viewMode,
                          compact: true,
                          iconOnly: true,
                          onChanged: (mode) => ref
                              .read(libraryViewProvider.notifier)
                              .setViewMode(widget.mediaType, mode),
                          options: [
                            ModernOption(
                              value: LibraryViewMode.grid,
                              label: l10n.viewGrid,
                              icon: AppIcons.grid,
                              tooltip: l10n.viewGrid,
                            ),
                            ModernOption(
                              value: LibraryViewMode.list,
                              label: l10n.viewList,
                              icon: AppIcons.list,
                              tooltip: l10n.viewList,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (!isVideoLibrary && viewState.selectedAuthor != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(11, 5, 8, 5),
                  decoration: BoxDecoration(
                    color: pal.accentSoft,
                    borderRadius: AppRadii.fullAll,
                    border:
                        Border.all(color: pal.accent.withValues(alpha: 0.28)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(AppIcons.person, size: 13.5, color: pal.accentText),
                      const SizedBox(width: 6),
                      Text(
                        '${l10n.author}: ${viewState.selectedAuthor!}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pal.accentText,
                        ),
                      ),
                      const SizedBox(width: 6),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => ref
                              .read(libraryViewProvider.notifier)
                              .setSelectedAuthor(widget.mediaType, null),
                          child: Icon(
                            AppIcons.close,
                            size: 13,
                            color: pal.accentText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (isVideoLibrary && allVideoItems.isNotEmpty)
          _buildVideoFilterRow(allVideoItems),
        if (isAudioLibrary && allAudioItems.isNotEmpty)
          _buildAudioCategoryFilterRow(
            allAudioItems,
            visibleAudioItems,
            viewState,
          ),
        if (allRawItems.isNotEmpty)
          _buildSmartFilterBar(
            l10n: l10n,
            pal: pal,
            viewState: viewState,
            allTags: allTags,
            typeSources: typeSources,
            availableYears: availableYears,
          ),
        if (isVideoLibrary && scrapeState.isScraping)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: pal.accentSoft,
                borderRadius: AppRadii.mdAll,
                border: Border.all(
                  color: pal.accent.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: ProgressRing(
                          strokeWidth: 2,
                          activeColor: pal.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.videoScrapingBannerTitle(
                            scrapeState.processed + 1,
                            scrapeState.total,
                            scrapeState.currentTitle,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        l10n.videoScrapingBannerStats(
                          scrapeState.succeeded,
                          scrapeState.failed,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      ModernPillButton(
                        label: l10n.cancel,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: () => ref
                            .read(videoScraperControllerProvider.notifier)
                            .cancelBatch(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: AppRadii.fullAll,
                    child: Container(
                      height: 4,
                      color: pal.surface3,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: scrapeState.fraction.clamp(0.02, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: pal.accent,
                            borderRadius: AppRadii.fullAll,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (bookSelection.isSelecting)
          _BookSelectionBar(
            selection: bookSelection,
            totalSelectableCount: selectableStandaloneItems.length,
            showScrapeSelected: isVideoLibrary,
            isScraping: scrapeState.isScraping,
            onSelectAll: () => ref
                .read(bookSelectionProvider.notifier)
                .selectAll(selectableStandaloneItems.map((e) => e.item.uuid)),
            onClear: () =>
                ref.read(bookSelectionProvider.notifier).clearSelection(),
            onCancel: () =>
                ref.read(bookSelectionProvider.notifier).exitSelectionMode(),
            onAddToCollection: () {
              final chosen = selectableStandaloneItems
                  .where(
                    (b) => bookSelection.selectedBookUuids.contains(b.item.uuid),
                  )
                  .toList();
              _showAddToCollectionDialog(chosen);
            },
            onBatchTag: () {
              showBatchTagDialog(
                context: context,
                ref: ref,
                mediaItemUuids: bookSelection.selectedBookUuids.toList(),
              );
            },
            onBatchStatus: () {
              showBatchShelfStatusDialog(
                context: context,
                ref: ref,
                mediaItemUuids: bookSelection.selectedBookUuids.toList(),
              );
            },
            onScrapeSelected: isVideoLibrary
                ? () {
                    final chosen = selectableStandaloneItems
                        .where(
                          (b) => bookSelection.selectedBookUuids
                              .contains(b.item.uuid),
                        )
                        .toList();
                    _onBatchScrapeSelectedVideos(chosen);
                  }
                : null,
          ),
        Expanded(
          child: _buildUnifiedEntriesContent(
            visibleEntriesAsync,
            viewState,
            unifiedEntriesAsync.asData?.value.isNotEmpty ?? false,
            bookSelection,
            l10n,
          ),
        ),
      ],
    );
  }

  void _resetSearchAndFilters() {
    _searchController.clear();
    ref
        .read(libraryViewProvider.notifier)
        .resetSearchAndFilters(widget.mediaType);
    setState(() => _videoFilter = _VideoLibraryFilter.all);
  }

  Widget _buildUnifiedEntriesContent(
    AsyncValue<List<BookLibraryEntry>> entriesAsync,
    LibraryViewState viewState,
    bool hasUnfilteredEntries,
    BookSelectionState selection,
    AppLocalizations l10n,
  ) {
    return entriesAsync.when(
      loading: () => const ModernPosterGridSkeleton(count: 10),
      error: (err, _) =>
          Center(child: Text(l10n.errorLoadContent(err.toString()))),
      data: (entries) {
        if (entries.isEmpty) {
          final hasItems =
              hasUnfilteredEntries ||
              ref.watch(libraryHasItemsProvider(widget.mediaType));
          return EmptyStateView(
            icon: hasItems ? AppIcons.search : _pageIcon(),
            title: hasItems
                ? l10n.libraryNoResultsTitle
                : l10n.emptyLibraryTitle,
            subtitle: hasItems
                ? l10n.libraryNoResultsHint
                : l10n.emptyLibrarySubtitle,
            actionLabel: hasItems ? l10n.libraryResetSearch : l10n.goToSources,
            onAction: hasItems ? _resetSearchAndFilters : widget.onGoToSources,
          );
        }

        if (viewState.viewMode == LibraryViewMode.list) {
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return switch (entry) {
                CollectionBookEntry() => BookCollectionListTileCard(
                    collectionWithItems: entry.collectionWithItems,
                    onTap: () => _openBookCollection(entry.collectionWithItems),
                  ),
                StandaloneBookEntry() => MediaListTileCard(
                    entry: entry.book,
                    selectionMode: selection.isSelecting,
                    isSelected: selection.selectedBookUuids
                        .contains(entry.book.item.uuid),
                    onTap: () {
                      if (selection.isSelecting) {
                        ref
                            .read(bookSelectionProvider.notifier)
                            .toggleBook(entry.book.item.uuid);
                      } else {
                        _openEntry(entry.book);
                      }
                    },
                    onSecondaryTapUp: (details) => showMediaItemContextMenu(
                      context: context,
                      ref: ref,
                      entry: entry.book,
                      globalPosition: details.globalPosition,
                      onOpen: () => _openEntry(entry.book),
                      extraAction: !selection.isSelecting
                          ? (
                              icon: AppIcons.checkboxMultiple,
                              label: l10n.multiSelect,
                              onPressed: () {
                                ref
                                    .read(bookSelectionProvider.notifier)
                                    .enterSelectionMode(
                                      initialBookUuid: entry.book.item.uuid,
                                    );
                              },
                            )
                          : null,
                    ),
                  ),
              };
            },
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount =
                (constraints.maxWidth / 176.0).floor().clamp(2, 8);
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 24,
                childAspectRatio: 0.59,
              ),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                return switch (entry) {
                  CollectionBookEntry() => BookCollectionPosterCard(
                      collectionWithItems: entry.collectionWithItems,
                      onTap: () =>
                          _openBookCollection(entry.collectionWithItems),
                    ),
                  StandaloneBookEntry() => MediaPosterCard(
                      entry: entry.book,
                      selectionMode: selection.isSelecting,
                      isSelected: selection.selectedBookUuids
                          .contains(entry.book.item.uuid),
                      onTap: () {
                        if (selection.isSelecting) {
                          ref
                              .read(bookSelectionProvider.notifier)
                              .toggleBook(entry.book.item.uuid);
                        } else {
                          _openEntry(entry.book);
                        }
                      },
                      onSecondaryTapUp: (details) => showMediaItemContextMenu(
                        context: context,
                        ref: ref,
                        entry: entry.book,
                        globalPosition: details.globalPosition,
                        onOpen: () => _openEntry(entry.book),
                        extraAction: !selection.isSelecting
                            ? (
                                icon: AppIcons.checkboxMultiple,
                                label: l10n.multiSelect,
                                onPressed: () {
                                  ref
                                      .read(bookSelectionProvider.notifier)
                                      .enterSelectionMode(
                                        initialBookUuid: entry.book.item.uuid,
                                      );
                                },
                              )
                            : null,
                      ),
                    ),
                };
              },
            );
          },
        );
      },
    );
  }

  Widget _buildVideoFilterRow(List<MediaItemWithProgress> allVideos) {
    final l10n = AppLocalizations.of(context);
    final unscrapedCount = allVideos.where(_isUnscrapedVideo).length;
    final movieCount = allVideos
        .where((e) => e.item.subType != MediaSubType.videoCollection)
        .length;
    final seriesCount = allVideos.length - movieCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ModernSegmentedControl<_VideoLibraryFilter>(
          value: _videoFilter,
          compact: true,
          onChanged: (f) => setState(() => _videoFilter = f),
          options: [
            ModernOption(
              value: _VideoLibraryFilter.all,
              label: '${l10n.all} (${allVideos.length})',
            ),
            ModernOption(
              value: _VideoLibraryFilter.unscraped,
              label: '${l10n.unscraped} ($unscrapedCount)',
            ),
            ModernOption(
              value: _VideoLibraryFilter.movies,
              label: '${l10n.movies} ($movieCount)',
            ),
            ModernOption(
              value: _VideoLibraryFilter.series,
              label: '${l10n.series} ($seriesCount)',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioCategoryFilterRow(
    List<MediaItemWithProgress> allAudios,
    List<MediaItemWithProgress> visibleAudios,
    LibraryViewState viewState,
  ) {
    final l10n = AppLocalizations.of(context);
    var musicCount = 0;
    var audiobookCount = 0;
    for (final e in allAudios) {
      if (resolveEffectiveAudioCategory(e.item) == AudioCategory.audiobook) {
        audiobookCount++;
      } else {
        musicCount++;
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ModernSegmentedControl<AudioLibraryFilter>(
              key: const Key('audio_category_filter_segment'),
              value: viewState.audioFilter,
              compact: true,
              onChanged: (f) =>
                  ref.read(libraryViewProvider.notifier).setAudioFilter(f),
              options: [
                ModernOption(
                  value: AudioLibraryFilter.all,
                  label: '${l10n.audioCategoryAll} (${allAudios.length})',
                ),
                ModernOption(
                  value: AudioLibraryFilter.music,
                  label: '${l10n.audioCategoryMusic} ($musicCount)',
                  icon: AppIcons.audio,
                ),
                ModernOption(
                  value: AudioLibraryFilter.audiobook,
                  label: '${l10n.audioCategoryAudiobook} ($audiobookCount)',
                  icon: AppIcons.headphones,
                ),
              ],
            ),
            ModernPillButton(
              key: const Key('audio_play_all_btn'),
              icon: AppIcons.play,
              label: l10n.audioPlayAll,
              compact: true,
              variant: ModernButtonVariant.primary,
              onPressed: visibleAudios.isEmpty
                  ? null
                  : () => _playAllVisibleAudios(visibleAudios),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartFilterBar({
    required AppLocalizations l10n,
    required AppPalette pal,
    required LibraryViewState viewState,
    required List<MediaTag> allTags,
    required List<dynamic> typeSources,
    required List<int> availableYears,
  }) {
    final notifier = ref.read(libraryViewProvider.notifier);
    final tagNames = <String>{
      for (final t in allTags) t.name,
      if (viewState.selectedTag != null) viewState.selectedTag!,
    }.toList();

    return Padding(
      key: const Key('library_smart_filter_bar'),
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ModernDropdownPill<String>(
            key: const Key('library_shelf_status_dropdown'),
            value: viewState.shelfStatusFilter?.value ?? '',
            leadingIcon: AppIcons.bookmark,
            compact: true,
            minWidth: 112,
            maxWidth: 168,
            onChanged: (val) => notifier.setShelfStatusFilter(
              widget.mediaType,
              val.isEmpty ? null : ShelfStatus.fromValue(val),
            ),
            options: [
              ModernOption(value: '', label: l10n.shelfStatusAll),
              for (final s in ShelfStatus.values)
                ModernOption(value: s.value, label: shelfStatusLabel(s, l10n)),
            ],
          ),
          if (tagNames.isNotEmpty)
            ModernDropdownPill<String>(
              key: const Key('library_tag_filter_dropdown'),
              value: viewState.selectedTag ?? '',
              leadingIcon: AppIcons.tag,
              compact: true,
              minWidth: 112,
              maxWidth: 180,
              onChanged: (val) => notifier.setSelectedTag(
                widget.mediaType,
                val.isEmpty ? null : val,
              ),
              options: [
                ModernOption(value: '', label: l10n.tagsAll),
                for (final t in tagNames) ModernOption(value: t, label: '#$t'),
              ],
            ),
          ModernDropdownPill<int>(
            key: const Key('library_rating_filter_dropdown'),
            value: viewState.minUserRating,
            leadingIcon: AppIcons.star,
            compact: true,
            minWidth: 108,
            maxWidth: 156,
            onChanged: (val) =>
                notifier.setMinUserRating(widget.mediaType, val),
            options: [
              ModernOption(value: 0, label: l10n.userRatingAll),
              ModernOption(value: 5, label: l10n.userRatingStarsPlus(5)),
              ModernOption(value: 4, label: l10n.userRatingStarsPlus(4)),
              ModernOption(value: 3, label: l10n.userRatingStarsPlus(3)),
            ],
          ),
          if (availableYears.isNotEmpty)
            ModernDropdownPill<int>(
              key: const Key('library_year_filter_dropdown'),
              value: viewState.selectedYear ?? 0,
              leadingIcon: AppIcons.clock,
              compact: true,
              minWidth: 100,
              maxWidth: 140,
              onChanged: (val) => notifier.setSelectedYear(
                widget.mediaType,
                val == 0 ? null : val,
              ),
              options: [
                ModernOption(value: 0, label: l10n.filterYearAll),
                for (final y in availableYears)
                  ModernOption(value: y, label: '$y'),
              ],
            ),
          if (typeSources.length > 1)
            ModernDropdownPill<String>(
              key: const Key('library_source_filter_dropdown'),
              value: viewState.selectedSourceUuid ?? '',
              leadingIcon: AppIcons.sources,
              compact: true,
              minWidth: 118,
              maxWidth: 196,
              onChanged: (val) => notifier.setSelectedSourceUuid(
                widget.mediaType,
                val.isEmpty ? null : val,
              ),
              options: [
                ModernOption(value: '', label: l10n.filterSourceAll),
                for (final s in typeSources)
                  ModernOption(value: s.uuid as String, label: s.name as String),
              ],
            ),
          if (viewState.hasActiveFilters)
            ModernPillButton(
              key: const Key('library_clear_filters_btn'),
              icon: AppIcons.close,
              label: l10n.clearAllFilters,
              compact: true,
              variant: ModernButtonVariant.ghost,
              onPressed: () => notifier.clearFilters(widget.mediaType),
            ),
        ],
      ),
    );
  }
}

class _BookSelectionBar extends StatelessWidget {
  const _BookSelectionBar({
    required this.selection,
    required this.totalSelectableCount,
    this.showScrapeSelected = false,
    this.isScraping = false,
    required this.onSelectAll,
    required this.onClear,
    required this.onCancel,
    required this.onAddToCollection,
    this.onBatchTag,
    this.onBatchStatus,
    this.onScrapeSelected,
  });

  final BookSelectionState selection;
  final int totalSelectableCount;
  final bool showScrapeSelected;
  final bool isScraping;
  final VoidCallback onSelectAll;
  final VoidCallback onClear;
  final VoidCallback onCancel;
  final VoidCallback onAddToCollection;
  final VoidCallback? onBatchTag;
  final VoidCallback? onBatchStatus;
  final VoidCallback? onScrapeSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final allSelected =
        totalSelectableCount > 0 && selection.count >= totalSelectableCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: pal.elevatedSurface,
          borderRadius: AppRadii.lgAll,
          border: Border.all(color: pal.accent.withValues(alpha: 0.30)),
          boxShadow: pal.restingShadow(tint: pal.accent),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: pal.accentSoft,
                borderRadius: AppRadii.fullAll,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    AppIcons.checkboxMultiple,
                    size: 15,
                    color: pal.accentText,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    l10n.selectedCount(selection.count),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.accentText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ModernPillButton(
              icon: allSelected ? AppIcons.close : AppIcons.check,
              label: allSelected ? l10n.clearSelection : l10n.selectAll,
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: totalSelectableCount > 0
                  ? (allSelected ? onClear : onSelectAll)
                  : null,
            ),
            if (selection.hasSelection && !allSelected) ...[
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.close,
                label: l10n.clearSelection,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: onClear,
              ),
            ],
            const Spacer(),
            if (onBatchTag != null) ...[
              ModernPillButton(
                icon: AppIcons.tag,
                label: l10n.batchTagAction,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: selection.hasSelection ? onBatchTag : null,
              ),
              const SizedBox(width: 8),
            ],
            if (onBatchStatus != null) ...[
              ModernPillButton(
                icon: AppIcons.bookmark,
                label: l10n.batchStatusAction,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: selection.hasSelection ? onBatchStatus : null,
              ),
              const SizedBox(width: 8),
            ],
            if (showScrapeSelected && onScrapeSelected != null) ...[
              ModernPillButton(
                icon: AppIcons.cloudSync,
                loading: isScraping,
                label: l10n.scrapeSelectedVideos,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: (selection.hasSelection && !isScraping)
                    ? onScrapeSelected
                    : null,
              ),
              const SizedBox(width: 8),
            ],
            ModernPillButton(
              icon: AppIcons.add,
              label: l10n.addToCollection,
              compact: true,
              variant: ModernButtonVariant.primary,
              onPressed: selection.hasSelection ? onAddToCollection : null,
            ),
            const SizedBox(width: 8),
            ModernPillButton(
              icon: AppIcons.close,
              label: l10n.exitMultiSelect,
              compact: true,
              variant: ModernButtonVariant.ghost,
              onPressed: onCancel,
            ),
          ],
        ),
      ),
    );
  }
}
