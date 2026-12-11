import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/library/book_collections_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/natural_sort.dart';
import '../../../../domain/entities/book_collection.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/command_palette_dialog.dart' show formatMediaSubTypeLabel;
import '../../widgets/media_item_context_menu.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/sky_glass_background.dart';
import '../book_reader/pdf_reader_page.dart';
import '../book_reader/reflow_reader_page.dart';
import '../comic_reader/comic_reader_page.dart';
import 'audio_album_page.dart';
import 'comic_detail_page.dart';
import 'video_collection_page.dart';

/// Unified v2.0 Collection Detail Page featuring a blurred-cover hero banner,
/// Resume Reading CTA, modern sort dropdown, and clean volume rows.
class BookCollectionPage extends ConsumerStatefulWidget {
  const BookCollectionPage({
    super.key,
    required this.collectionUuid,
    required this.initialTitle,
    this.onBack,
    this.onContinueItem,
  });

  final String collectionUuid;
  final String initialTitle;
  final VoidCallback? onBack;
  final ValueChanged<MediaItemWithProgress>? onContinueItem;

  @override
  ConsumerState<BookCollectionPage> createState() => _BookCollectionPageState();
}

class _BookCollectionPageState extends ConsumerState<BookCollectionPage> {
  LibrarySortBy _sortBy = LibrarySortBy.titleAsc;
  bool _isGridView = true;

  String _sortLabel(LibrarySortBy sort, AppLocalizations l10n) => switch (sort) {
        LibrarySortBy.titleAsc => l10n.sortTitleAsc,
        LibrarySortBy.titleDesc => l10n.sortTitleDesc,
        LibrarySortBy.addedDesc => l10n.sortAddedDesc,
        LibrarySortBy.recentRead => l10n.sortRecentRead,
        LibrarySortBy.ratingDesc => l10n.bcSortRatingDesc,
        LibrarySortBy.yearDesc => l10n.bcSortYearDesc,
      };

  String _collectionTypeTag(MediaType type, AppLocalizations l10n) =>
      switch (type) {
        MediaType.video => l10n.bcBadgeVideo,
        MediaType.comic => l10n.bcBadgeComic,
        MediaType.audio => l10n.bcBadgeAudio,
        MediaType.book => l10n.bcBadgeBook,
      };

  String _collectionCountLabel(
    MediaType type,
    int count,
    AppLocalizations l10n,
  ) =>
      switch (type) {
        MediaType.video => l10n.bcCountVideo(count),
        MediaType.comic => l10n.bcCountComic(count),
        MediaType.audio => l10n.bcCountAudio(count),
        MediaType.book => l10n.volumesCount(count),
      };

  String _primaryCtaLabel(
    MediaType type,
    bool hasProgress,
    AppLocalizations l10n,
  ) =>
      switch (type) {
        MediaType.video =>
          hasProgress ? l10n.bcActionContinueWatch : l10n.bcActionStartWatch,
        MediaType.audio =>
          hasProgress ? l10n.bcActionContinueListen : l10n.bcActionStartListen,
        MediaType.book || MediaType.comic =>
          hasProgress ? l10n.continueReading : l10n.startReading,
      };

  List<MediaItemWithProgress> _sortedVolumes(
    List<MediaItemWithProgress> items,
  ) {
    final list = List<MediaItemWithProgress>.of(items);
    switch (_sortBy) {
      case LibrarySortBy.titleAsc:
        return sortedNaturally(list, (e) => e.item.title);
      case LibrarySortBy.titleDesc:
        return sortedNaturally(list, (e) => e.item.title).reversed.toList();
      case LibrarySortBy.addedDesc:
        list.sort(
          (a, b) => b.item.fileModifiedAt.compareTo(a.item.fileModifiedAt),
        );
        return list;
      case LibrarySortBy.recentRead:
        list.sort((a, b) {
          final ta = a.progress?.updatedAt ??
              a.item.lastOpenedAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final tb = b.progress?.updatedAt ??
              b.item.lastOpenedAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final cmp = tb.compareTo(ta);
          if (cmp != 0) return cmp;
          return naturalCompare(a.item.title, b.item.title);
        });
        return list;
      case LibrarySortBy.ratingDesc:
        list.sort((a, b) {
          final cmp = (b.item.rating ?? -1).compareTo(a.item.rating ?? -1);
          if (cmp != 0) return cmp;
          return naturalCompare(a.item.title, b.item.title);
        });
        return list;
      case LibrarySortBy.yearDesc:
        list.sort((a, b) {
          final cmp = (a.item.year ?? 9999).compareTo(b.item.year ?? 9999);
          if (cmp != 0) return cmp;
          return naturalCompare(a.item.title, b.item.title);
        });
        return list;
    }
  }

  Future<void> _openBook(
    BuildContext context,
    MediaItemWithProgress entry,
  ) async {
    switch (entry.item.mediaType) {
      case MediaType.book:
        if (entry.item.subType == MediaSubType.pdf) {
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
      case MediaType.comic:
        final chapters = await ref
            .read(mediaLibraryRepositoryProvider)
            .getChaptersForItem(entry.item.uuid);
        if (!context.mounted) return;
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
      case MediaType.video:
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => VideoCollectionPage(entry: entry),
          ),
        );
      case MediaType.audio:
        if (entry.item.subType == MediaSubType.audioAlbum) {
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

  Future<void> _showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    BookCollectionWithItems col,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: col.collection.title);

    Future<void> submit(BuildContext ctx) async {
      final next = controller.text.trim();
      if (next.isEmpty) return;
      Navigator.of(ctx).pop();
      await ref.read(bookCollectionRepositoryProvider).renameCollection(
            collectionUuid: col.collection.uuid,
            newTitle: next,
          );
    }

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l10n.renameCollection,
        icon: AppIcons.edit,
        maxWidth: 420,
        content: SizedBox(
          height: 40,
          child: TextBox(
            controller: controller,
            placeholder: l10n.collectionNamePlaceholder,
            maxLines: 1,
            autofocus: true,
            unfocusedColor: Colors.transparent,
            highlightColor: Colors.transparent,
            decoration: modernInputDecoration(ctx.palette),
            onSubmitted: (_) => submit(ctx),
          ),
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          ModernPillButton(
            label: l10n.save,
            variant: ModernButtonVariant.primary,
            onPressed: () => submit(ctx),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _showAddMoreBooksDialog(
    BuildContext context,
    WidgetRef ref,
    BookCollectionWithItems col,
  ) async {
    final l10n = AppLocalizations.of(context);
    final colMediaType = col.items.isNotEmpty
        ? col.items.first.item.mediaType
        : col.collection.mediaType;
    final selected = <String>{};
    final filterController = TextEditingController();
    var addedCount = 0;
    var submitting = false;

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dlgRef, _) {
          final availableAsync =
              dlgRef.watch(ungroupedItemsAsyncByTypeProvider(colMediaType));
          return StatefulBuilder(
            builder: (ctx, setDlgState) {
              final q = filterController.text.trim().toLowerCase();
              return ModernModalDialog(
                title: colMediaType == MediaType.book
                    ? l10n.addMoreBooks
                    : l10n.addMoreItems,
                icon: AppIcons.add,
                maxWidth: 440,
                content: availableAsync.when(
                  loading: () => const SizedBox(
                    height: 180,
                    child: Center(child: ProgressRing()),
                  ),
                  error: (err, _) => SizedBox(
                    height: 160,
                    child: Center(
                      child: Text(
                        l10n.errorLoadContent(err.toString()),
                        style: TextStyle(color: ctx.palette.textSecondary),
                      ),
                    ),
                  ),
                  data: (available) {
                    final filtered = q.isEmpty
                        ? available
                        : available
                            .where(
                              (b) =>
                                  b.item.title.toLowerCase().contains(q) ||
                                  (b.item.originalTitle
                                          ?.toLowerCase()
                                          .contains(q) ??
                                      false),
                            )
                            .toList();
                    return SizedBox(
                      height: 300,
                      child: available.isEmpty
                          ? Center(
                              child: Text(
                                colMediaType == MediaType.book
                                    ? l10n.noAvailableBooksToAdd
                                    : l10n.noAvailableItemsToAdd,
                                style:
                                    TextStyle(color: ctx.palette.textSecondary),
                              ),
                            )
                          : Column(
                              children: [
                                if (available.length > 6) ...[
                                  SizedBox(
                                    height: 34,
                                    child: TextBox(
                                      controller: filterController,
                                      placeholder: l10n.searchPlaceholder,
                                      maxLines: 1,
                                      unfocusedColor: Colors.transparent,
                                      highlightColor: Colors.transparent,
                                      decoration: modernInputDecoration(ctx.palette),
                                      onChanged: (_) => setDlgState(() {}),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Expanded(
                                  child: filtered.isEmpty
                                      ? Center(
                                          child: Text(
                                            l10n.commandPaletteNoResults,
                                            style: TextStyle(
                                              color: ctx.palette.textSecondary,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          itemCount: filtered.length,
                                          itemBuilder: (context, idx) {
                                            final b = filtered[idx];
                                            final checked =
                                                selected.contains(b.item.uuid);
                                            void toggle() {
                                              setDlgState(() {
                                                if (checked) {
                                                  selected.remove(b.item.uuid);
                                                } else {
                                                  selected.add(b.item.uuid);
                                                }
                                              });
                                            }

                                            return MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: toggle,
                                                child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 5,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Checkbox(
                                                        checked: checked,
                                                        onChanged: (_) =>
                                                            toggle(),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          b.item.title,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            color: ctx.palette
                                                                .textPrimary,
                                                          ),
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
                            ),
                    );
                  },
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
                    onPressed: selected.isEmpty || submitting
                        ? null
                        : () async {
                            setDlgState(() => submitting = true);
                            final ids = selected.toList();
                            addedCount = ids.length;
                            await ref
                                .read(bookCollectionRepositoryProvider)
                                .addBooksToCollection(
                                  collectionUuid: col.collection.uuid,
                                  mediaItemUuids: ids,
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                  ),
                ],
              );
            },
          );
        },
      ),
    );

    filterController.dispose();

    if (addedCount > 0 && context.mounted) {
      showModernToast(
        context,
        title: colMediaType == MediaType.book
            ? l10n.addMoreBooks
            : l10n.addMoreItems,
        message: l10n.collectionUpdated(col.collection.title),
        severity: ModernToastSeverity.success,
      );
    }
  }

  Future<void> _confirmDissolve(
    BuildContext context,
    WidgetRef ref,
    BookCollectionWithItems col,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l10n.dissolveCollection,
        icon: AppIcons.delete,
        maxWidth: 420,
        content: Text(
          l10n.dissolveCollectionConfirm(col.collection.title),
          style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ModernPillButton(
            label: l10n.confirm,
            variant: ModernButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(bookCollectionRepositoryProvider)
          .softDeleteCollection(col.collection.uuid);
      if (context.mounted) _close();
    }
  }

  void _close() {
    final onBack = widget.onBack;
    if (onBack != null) {
      onBack();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _continue(MediaItemWithProgress entry) async {
    final onContinueItem = widget.onContinueItem;
    if (onContinueItem != null) {
      onContinueItem(entry);
    } else if (entry.item.mediaType == MediaType.video) {
      await VideoCollectionPage.resume(context, ref, entry);
    } else {
      await _openBook(context, entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final colAsync =
        ref.watch(bookCollectionDetailProvider(widget.collectionUuid));

    final col = colAsync.asData?.value;
    final title = col?.collection.title ?? widget.initialTitle;

    final content = Column(
        children: [
          if (widget.onBack == null)
            CustomTitleBar(
              title: title,
              leading: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ModernIconButton(
                  icon: AppIcons.back,
                  size: 32,
                  iconSize: 17,
                  onPressed: _close,
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 4, 32, 0),
                child: ModernPillButton(
                  key: const Key('embedded_collection_back'),
                  label: l10n.back,
                  icon: AppIcons.back,
                  compact: true,
                  variant: ModernButtonVariant.ghost,
                  onPressed: _close,
                ),
              ),
            ),
          Expanded(
            child: colAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  children: [
                    ModernSkeletonBox(height: 236, radius: AppRadii.lg),
                    SizedBox(height: 20),
                    ModernSkeletonBox(height: 70, radius: AppRadii.md),
                    SizedBox(height: 10),
                    ModernSkeletonBox(height: 70, radius: AppRadii.md),
                  ],
                ),
              ),
              error: (err, _) =>
                  Center(child: Text(l10n.errorLoadContent(err.toString()))),
              data: (collectionWithItems) {
                if (collectionWithItems == null) {
                  return Center(child: Text(l10n.emptyLibraryTitle));
                }

                final colMediaType = collectionWithItems.items.isNotEmpty
                    ? collectionWithItems.items.first.item.mediaType
                    : collectionWithItems.collection.mediaType;
                final coverKey = collectionWithItems.effectiveCoverKey;
                final coverBytes = coverKey != null
                    ? ref.watch(coverBytesProvider(coverKey)).asData?.value
                    : null;
                final hasCover = coverBytes != null && coverBytes.isNotEmpty;
                final resumeTarget = collectionWithItems.resumeTarget;
                final progressPct =
                    (collectionWithItems.overallProgressRatio * 100).round();
                final sortedItems = _sortedVolumes(collectionWithItems.items);
                final years = sortedItems
                    .map((e) => e.item.year)
                    .whereType<int>()
                    .where((y) => y > 0)
                    .toList()
                  ..sort();
                final yearSpan = years.isEmpty
                    ? null
                    : (years.first == years.last
                        ? '${years.first}'
                        : '${years.first} – ${years.last}');
                final ratings = sortedItems
                    .map((e) => e.item.rating)
                    .whereType<double>()
                    .where((r) => r > 0)
                    .toList();
                final avgRating = ratings.isEmpty
                    ? null
                    : ratings.reduce((a, b) => a + b) / ratings.length;
                final isAudioCollection = colMediaType == MediaType.audio;
                final sortChoices = <LibrarySortBy>[
                  LibrarySortBy.titleAsc,
                  LibrarySortBy.titleDesc,
                  if (colMediaType == MediaType.video) LibrarySortBy.yearDesc,
                  if (colMediaType == MediaType.video) LibrarySortBy.ratingDesc,
                  LibrarySortBy.addedDesc,
                  LibrarySortBy.recentRead,
                ];
                final activeSort = sortChoices.contains(_sortBy)
                    ? _sortBy
                    : LibrarySortBy.titleAsc;

                return CustomScrollView(
                  slivers: [
                    // ---- Unified Blurred-Cover Hero Banner ----
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 14, 32, 22),
                        child: ClipRRect(
                          borderRadius: AppRadii.lgAll,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 236),
                            decoration: BoxDecoration(
                              color: const Color(0xFF161B26),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Stack(
                              children: [
                                if (hasCover)
                                  Positioned.fill(
                                    child: ImageFiltered(
                                      imageFilter: ImageFilter.blur(
                                        sigmaX: 30,
                                        sigmaY: 30,
                                      ),
                                      child: Image.memory(
                                        coverBytes,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                      ),
                                    ),
                                  ),
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight,
                                        colors: [
                                          const Color(0xEE0F131D),
                                          const Color(0xD4121826),
                                          const Color(0x9E172033),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: isAudioCollection ? 172 : 148,
                                        height: isAudioCollection ? 172 : 212,
                                        decoration: BoxDecoration(
                                          borderRadius: AppRadii.mdAll,
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.2),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.48),
                                              blurRadius: 24,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: hasCover
                                            ? Image.memory(
                                                coverBytes,
                                                fit: BoxFit.cover,
                                                gaplessPlayback: true,
                                              )
                                            : Container(
                                                color: const Color(0xFF232C42),
                                                alignment: Alignment.center,
                                                child: Icon(
                                                  AppIcons.collectionFilled,
                                                  size: 40,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.6),
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 26),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                _HeroMetaChip(
                                                  label: _collectionTypeTag(
                                                    colMediaType,
                                                    l10n,
                                                  ),
                                                  accent: true,
                                                ),
                                                _HeroMetaChip(
                                                  label: _collectionCountLabel(
                                                    colMediaType,
                                                    collectionWithItems
                                                        .volumeCount,
                                                    l10n,
                                                  ),
                                                ),
                                                if (yearSpan != null)
                                                  _HeroMetaChip(
                                                    label: yearSpan,
                                                  ),
                                                if (avgRating != null)
                                                  _HeroMetaChip(
                                                    label:
                                                        '★ ${avgRating.toStringAsFixed(1)}',
                                                  ),
                                                if (progressPct > 0)
                                                  _HeroMetaChip(
                                                    label: l10n
                                                        .bcProgressWatched(
                                                      progressPct,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              collectionWithItems
                                                  .collection.title,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 27,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.45,
                                                height: 1.18,
                                              ),
                                            ),
                                            if (resumeTarget != null) ...[
                                              const SizedBox(height: 8),
                                              Text(
                                                collectionWithItems
                                                            .lastReadAt !=
                                                        null
                                                    ? l10n.bcLastProgressTitle(
                                                        resumeTarget.item.title,
                                                      )
                                                    : l10n.bcFirstItemTitle(
                                                        resumeTarget.item.title,
                                                      ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.72),
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                            const SizedBox(height: 20),
                                            Wrap(
                                              spacing: 10,
                                              runSpacing: 8,
                                              children: [
                                                if (resumeTarget != null)
                                                  ModernPillButton(
                                                    icon: AppIcons.play,
                                                    label: _primaryCtaLabel(
                                                      colMediaType,
                                                      collectionWithItems
                                                              .lastReadAt !=
                                                          null,
                                                      l10n,
                                                    ),
                                                    variant: ModernButtonVariant
                                                        .primary,
                                                    onPressed: () => _continue(resumeTarget),
                                                  ),
                                                _GlassHeroButton(
                                                  icon: AppIcons.add,
                                                  label: colMediaType ==
                                                          MediaType.book
                                                      ? l10n.addMoreBooks
                                                      : l10n.addMoreItems,
                                                  onPressed: () =>
                                                      _showAddMoreBooksDialog(
                                                    context,
                                                    ref,
                                                    collectionWithItems,
                                                  ),
                                                ),
                                                _GlassHeroButton(
                                                  icon: AppIcons.edit,
                                                  label: l10n.renameCollection,
                                                  onPressed: () =>
                                                      _showRenameDialog(
                                                    context,
                                                    ref,
                                                    collectionWithItems,
                                                  ),
                                                ),
                                                _GlassHeroButton(
                                                  icon: AppIcons.delete,
                                                  label:
                                                      l10n.dissolveCollection,
                                                  onPressed: () =>
                                                      _confirmDissolve(
                                                    context,
                                                    ref,
                                                    collectionWithItems,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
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

                    // ---- Section Header, Sort Pill & Grid/List View Toggle ----
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
                        child: Row(
                          children: [
                            Text(
                              _collectionCountLabel(
                                colMediaType,
                                sortedItems.length,
                                l10n,
                              ),
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: pal.textPrimary,
                                letterSpacing: -0.25,
                              ),
                            ),
                            const Spacer(),
                            ModernDropdownPill<LibrarySortBy>(
                              value: activeSort,
                              leadingIcon: AppIcons.sort,
                              compact: true,
                              onChanged: (sort) =>
                                  setState(() => _sortBy = sort),
                              options: [
                                for (final sort in sortChoices)
                                  ModernOption(
                                    value: sort,
                                    label: _sortLabel(sort, l10n),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: pal.surface2,
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(color: pal.borderSubtle),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _ViewToggleIcon(
                                    key: const Key('collection_view_grid_btn'),
                                    icon: _isGridView
                                        ? AppIcons.gridFilled
                                        : AppIcons.grid,
                                    tooltip: l10n.bcViewGridTooltip,
                                    active: _isGridView,
                                    onTap: () =>
                                        setState(() => _isGridView = true),
                                  ),
                                  _ViewToggleIcon(
                                    key: const Key('collection_view_list_btn'),
                                    icon: AppIcons.list,
                                    tooltip: l10n.bcViewListTooltip,
                                    active: !_isGridView,
                                    onTap: () =>
                                        setState(() => _isGridView = false),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // ---- Poster Wall Grid (default) OR Rich List View ----
                    if (_isGridView)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(32, 0, 32, 36),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: isAudioCollection ? 210 : 196,
                            mainAxisSpacing: 22,
                            crossAxisSpacing: 18,
                            childAspectRatio: isAudioCollection ? 0.78 : 0.59,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final vol = sortedItems[index];
                              return _CollectionPosterCard(
                                entry: vol,
                                index: index,
                                isSquare: isAudioCollection,
                                onOpen: () => _openBook(context, vol),
                                onRemove: () async {
                                  await ref
                                      .read(bookCollectionRepositoryProvider)
                                      .removeBookFromCollection(
                                        collectionUuid:
                                            collectionWithItems.collection.uuid,
                                        mediaItemUuid: vol.item.uuid,
                                      );
                                },
                              );
                            },
                            childCount: sortedItems.length,
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(32, 0, 32, 36),
                        sliver: SliverList.separated(
                          itemCount: sortedItems.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final vol = sortedItems[index];
                            return _VolumeRow(
                              entry: vol,
                              index: index,
                              isSquare: isAudioCollection,
                              onOpen: () => _openBook(context, vol),
                              onRemove: () async {
                                await ref
                                    .read(bookCollectionRepositoryProvider)
                                    .removeBookFromCollection(
                                      collectionUuid:
                                          collectionWithItems.collection.uuid,
                                      mediaItemUuid: vol.item.uuid,
                                    );
                              },
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
    );
    return widget.onBack == null ? SkyGlassBackground(child: content) : content;
  }
}

class _HeroMetaChip extends StatelessWidget {
  const _HeroMetaChip({required this.label, this.accent = false});
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: BoxDecoration(
        color: accent
            ? pal.accent.withValues(alpha: 0.32)
            : Colors.white.withValues(alpha: 0.13),
        borderRadius: AppRadii.fullAll,
        border: Border.all(
          color: accent
              ? pal.accentOnDark.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ViewToggleIcon extends StatelessWidget {
  const _ViewToggleIcon({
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
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: 30,
            height: 26,
            decoration: BoxDecoration(
              color: active ? pal.surface1 : Colors.transparent,
              borderRadius: AppRadii.fullAll,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 15,
              color: active ? pal.accent : pal.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionPosterCard extends ConsumerStatefulWidget {
  const _CollectionPosterCard({
    required this.entry,
    required this.index,
    required this.isSquare,
    required this.onOpen,
    required this.onRemove,
  });

  final MediaItemWithProgress entry;
  final int index;
  final bool isSquare;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  ConsumerState<_CollectionPosterCard> createState() =>
      _CollectionPosterCardState();
}

class _CollectionPosterCardState extends ConsumerState<_CollectionPosterCard> {
  bool _hovered = false;

  IconData _fallbackIcon(MediaType type) => switch (type) {
        MediaType.video => AppIcons.videoFilled,
        MediaType.comic => AppIcons.comicFilled,
        MediaType.audio => AppIcons.audioFilled,
        MediaType.book => AppIcons.bookFilled,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final item = widget.entry.item;
    final progress = widget.entry.progress;
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;
    final subParts = <String>[
      if (item.year != null && item.year! > 0) '${item.year}',
      if (item.rating != null && item.rating! > 0)
        '★ ${item.rating!.toStringAsFixed(1)}',
      if (item.author != null &&
          item.author!.trim().isNotEmpty &&
          item.mediaType != MediaType.video)
        item.author!.trim(),
      if (progress != null && progress.progressRatio > 0.01)
        '${(progress.progressRatio * 100).round()}%',
    ];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) => showMediaItemContextMenu(
          context: context,
          ref: ref,
          entry: widget.entry,
          globalPosition: globalPos,
          onOpen: widget.onOpen,
          extraAction: (
            icon: AppIcons.delete,
            label: l10n.removeFromCollection,
            onPressed: widget.onRemove,
          ),
        ),
        child: GestureDetector(
          onTap: widget.onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: AppDurations.fast,
                  transform: _hovered
                      ? Matrix4.translationValues(0, -4, 0)
                      : Matrix4.identity(),
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.mdAll,
                    border: Border.all(
                      color: _hovered
                          ? pal.accent.withValues(alpha: 0.65)
                          : pal.borderSubtle,
                      width: _hovered ? 1.5 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (_hovered ? pal.accent : Colors.black)
                            .withValues(alpha: _hovered ? 0.22 : 0.14),
                        blurRadius: _hovered ? 22 : 12,
                        offset: Offset(0, _hovered ? 10 : 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: AppRadii.mdAll,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasCover)
                          Image.memory(
                            coverBytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          )
                        else
                          Container(
                            color: pal.accentSoft,
                            alignment: Alignment.center,
                            child: Icon(
                              _fallbackIcon(item.mediaType),
                              size: 40,
                              color: pal.accent.withValues(alpha: 0.55),
                            ),
                          ),
                        // Top-left order number pill
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7.5,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.58),
                              borderRadius: AppRadii.fullAll,
                            ),
                            child: Text(
                              '#${widget.index + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        // Top-right format pill (or remove button on hover)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: _hovered
                              ? Tooltip(
                                  message: l10n.removeFromCollection,
                                  child: GestureDetector(
                                    onTap: widget.onRemove,
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.7),
                                        borderRadius: AppRadii.fullAll,
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.25),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        AppIcons.close,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.58),
                                    borderRadius: AppRadii.fullAll,
                                  ),
                                  child: Text(
                                    formatMediaSubTypeLabel(
                                      item.subType,
                                      AppLocalizations.of(context),
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                        ),
                        // Bottom progress overlay
                        if (progress != null && progress.progressRatio > 0.01)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              height: 3.5,
                              color: Colors.black.withValues(alpha: 0.45),
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor:
                                    progress.progressRatio.clamp(0.04, 1.0),
                                child: Container(color: pal.accent),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 9),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: _hovered ? pal.accentText : pal.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subParts.isNotEmpty
                    ? subParts.join(' · ')
                    : formatMediaSubTypeLabel(
                        item.subType,
                        AppLocalizations.of(context),
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: pal.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassHeroButton extends StatefulWidget {
  const _GlassHeroButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_GlassHeroButton> createState() => _GlassHeroButtonState();
}

class _GlassHeroButtonState extends State<_GlassHeroButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: _hovered ? 0.22 : 0.13),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: Colors.white.withValues(alpha: _hovered ? 0.30 : 0.18),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VolumeRow extends ConsumerStatefulWidget {
  const _VolumeRow({
    required this.entry,
    required this.index,
    required this.isSquare,
    required this.onOpen,
    required this.onRemove,
  });

  final MediaItemWithProgress entry;
  final int index;
  final bool isSquare;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  ConsumerState<_VolumeRow> createState() => _VolumeRowState();
}

class _VolumeRowState extends ConsumerState<_VolumeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final item = widget.entry.item;
    final progress = widget.entry.progress;
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;
    final metaLine = <String>[
      if (item.year != null && item.year! > 0) '${item.year}',
      if (item.rating != null && item.rating! > 0)
        '★ ${item.rating!.toStringAsFixed(1)}',
      if (item.author != null && item.author!.trim().isNotEmpty)
        item.author!.trim(),
    ];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) => showMediaItemContextMenu(
          context: context,
          ref: ref,
          entry: widget.entry,
          globalPosition: globalPos,
          onOpen: widget.onOpen,
          extraAction: (
            icon: AppIcons.delete,
            label: l10n.removeFromCollection,
            onPressed: widget.onRemove,
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: skyGlassCardDecoration(
              isDark: pal.isDark,
              hovered: _hovered,
              accentColor: pal.accent,
              radius: AppRadii.md,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Text(
                    '${widget.index + 1}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: pal.textTertiary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ClipRRect(
                  borderRadius: AppRadii.smAll,
                  child: SizedBox(
                    width: widget.isSquare ? 56 : 50,
                    height: widget.isSquare ? 56 : 70,
                    child: coverBytes != null
                        ? Image.memory(coverBytes, fit: BoxFit.cover)
                        : Container(
                            color: pal.accentSoft,
                            alignment: Alignment.center,
                            child: Icon(
                              AppIcons.book,
                              size: 20,
                              color: pal.accentText,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7.5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: pal.accentSoft,
                              borderRadius: AppRadii.fullAll,
                            ),
                            child: Text(
                              formatMediaSubTypeLabel(
                                item.subType,
                                AppLocalizations.of(context),
                              ),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: pal.accentText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (metaLine.isNotEmpty ||
                          (progress != null && progress.progressRatio > 0)) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            if (metaLine.isNotEmpty)
                              Text(
                                metaLine.join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: pal.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            if (progress != null &&
                                progress.progressRatio > 0) ...[
                              if (metaLine.isNotEmpty)
                                const SizedBox(width: 12),
                              ClipRRect(
                                borderRadius: AppRadii.fullAll,
                                child: Container(
                                  width: 120,
                                  height: 4,
                                  color: pal.surface3,
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor:
                                        progress.progressRatio.clamp(0.04, 1.0),
                                    child: Container(color: pal.accent),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(progress.progressRatio * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: pal.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (item.summary != null &&
                          item.summary!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.summary!.replaceAll(RegExp(r'\s+'), ' ').trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: pal.textTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ModernIconButton(
                  icon: AppIcons.delete,
                  tooltip: l10n.removeFromCollection,
                  size: 32,
                  iconSize: 15,
                  onPressed: widget.onRemove,
                ),
                const SizedBox(width: 4),
                Icon(
                  AppIcons.chevronRight,
                  size: 16,
                  color: pal.textTertiary,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
