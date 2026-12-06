import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/book_collection.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'media_item_context_menu.dart';

/// Clean borderless poster card matching the airy Sky-Glass Fluent aesthetic:
/// - Independent rounded cover with soft ambient elevation & hover lift
/// - Crisp top-right format badge, optional top-left multi-select checkbox
/// - Slim accent progress bar along the bottom edge of the cover
/// - Open, breathable typography directly beneath the cover
class MediaPosterCard extends ConsumerStatefulWidget {
  const MediaPosterCard({
    super.key,
    required this.entry,
    required this.onTap,
    this.onSecondaryTap,
    this.onSecondaryTapUp,
    this.selectionMode = false,
    this.isSelected = false,
  });

  final MediaItemWithProgress entry;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<TapUpDetails>? onSecondaryTapUp;
  final bool selectionMode;
  final bool isSelected;

  @override
  ConsumerState<MediaPosterCard> createState() => _MediaPosterCardState();
}

class _MediaPosterCardState extends ConsumerState<MediaPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final l10n = AppLocalizations.of(context);
    final item = widget.entry.item;
    final progress = widget.entry.progress;
    final showProgress = item.mediaType != MediaType.video &&
        progress != null &&
        progress.progressRatio > 0;

    final borderColor = widget.isSelected
        ? pal.accent
        : (_hovered ? pal.accent.withValues(alpha: 0.55) : pal.borderSubtle);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) {
          if (widget.onSecondaryTapUp != null) {
            widget.onSecondaryTapUp!(TapUpDetails(
              kind: PointerDeviceKind.mouse,
              globalPosition: globalPos,
            ));
          } else if (widget.onSecondaryTap != null) {
            widget.onSecondaryTap!();
          } else {
            showMediaItemContextMenu(
              context: context,
              ref: ref,
              entry: widget.entry,
              globalPosition: globalPos,
              onOpen: widget.onTap,
            );
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AnimatedScale(
                  scale: _hovered ? 1.024 : 1.0,
                  duration: AppDurations.fast,
                  curve: AppDurations.curve,
                  child: AnimatedContainer(
                    duration: AppDurations.fast,
                    curve: AppDurations.curve,
                    decoration: BoxDecoration(
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(
                        color: borderColor,
                        width: widget.isSelected ? 2.2 : 1,
                      ),
                      boxShadow: _hovered
                          ? pal.hoverShadow(tint: pal.accent)
                          : pal.restingShadow(),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _CoverSurface(
                          coverCacheKey: item.coverCacheKey,
                          mediaType: item.mediaType,
                          subType: item.subType,
                          title: item.title,
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: _SubTypeBadge(
                            label: _subTypeLabel(item, l10n),
                          ),
                        ),
                        if (!widget.selectionMode &&
                            ((item.mediaType == MediaType.video &&
                                    item.rating != null &&
                                    item.rating! > 0) ||
                                item.userRating > 0))
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xD910131C),
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(
                                  color: const Color(0x66F5B731),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    AppIcons.star,
                                    size: 11,
                                    color: Color(0xFFF5B731),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    item.userRating > 0
                                        ? '${item.userRating}'
                                        : item.rating!.toStringAsFixed(1),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (!widget.selectionMode &&
                            (item.tags.isNotEmpty ||
                                item.shelfStatus == ShelfStatus.completed ||
                                item.shelfStatus == ShelfStatus.onHold))
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: showProgress ? 16 : 8,
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                if (item.shelfStatus == ShelfStatus.completed ||
                                    item.shelfStatus == ShelfStatus.onHold)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: item.shelfStatus ==
                                              ShelfStatus.completed
                                          ? const Color(0xCC10B981)
                                          : const Color(0xCCF59E0B),
                                      borderRadius: AppRadii.fullAll,
                                    ),
                                    child: Text(
                                      item.shelfStatus == ShelfStatus.completed
                                          ? l10n.shelfStatusCompleted
                                          : l10n.shelfStatusOnHold,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (item.tags.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC181C28),
                                      borderRadius: AppRadii.fullAll,
                                    ),
                                    child: Text(
                                      '#${item.tags.first}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        if (widget.selectionMode)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: _SelectionBadge(
                              isSelected: widget.isSelected,
                              accentColor: pal.accent,
                            ),
                          ),
                        if (_hovered || widget.isSelected)
                          AnimatedOpacity(
                            opacity: 1,
                            duration: AppDurations.fast,
                            child: Container(
                              color: widget.isSelected
                                  ? pal.accent.withValues(alpha: 0.18)
                                  : Colors.black.withValues(alpha: 0.08),
                            ),
                          ),
                        if (showProgress)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: ClipRRect(
                              borderRadius: AppRadii.fullAll,
                              child: Container(
                                height: 4,
                                color: Colors.black.withValues(alpha: 0.42),
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor:
                                      progress.progressRatio.clamp(0.04, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: pal.accent,
                                      borderRadius: AppRadii.fullAll,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: pal.textPrimary,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitleText(item, progress?.progressRatio, l10n),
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
            ],
          ),
        ),
      ),
    );
  }

  String _subtitleText(
    MediaItem item,
    double? ratio,
    AppLocalizations l10n,
  ) {
    final parts = <String>[];
    if (item.mediaType != MediaType.video &&
        item.author != null &&
        item.author!.trim().isNotEmpty) {
      parts.add(item.author!.trim());
    }
    if (item.year != null) {
      parts.add('${item.year}');
    }
    if (item.rating != null && item.rating! > 0) {
      parts.add('★ ${item.rating!.toStringAsFixed(1)}');
    }
    if (item.subType == MediaSubType.comicSeries) {
      parts.add(l10n.chaptersCount(item.unitCount));
    } else if (item.subType == MediaSubType.videoCollection) {
      parts.add(l10n.episodesCount(item.unitCount));
    } else if (item.subType == MediaSubType.audioAlbum) {
      parts.add(l10n.tracksCount(item.unitCount));
    } else if (item.subType == MediaSubType.audioSingle && item.unitCount > 0) {
      final m = item.unitCount ~/ 60;
      final s = item.unitCount % 60;
      parts.add('${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}');
    } else if (item.subType == MediaSubType.pdf && item.unitCount > 0) {
      parts.add(l10n.pagesCount(item.unitCount));
    } else if (parts.isEmpty) {
      parts.add(_formatFileSize(item.fileSize));
    }
    if (item.mediaType != MediaType.video && ratio != null && ratio > 0) {
      parts.add('${(ratio * 100).round()}%');
    }
    return parts.join(' · ');
  }
}

/// Stacked borderless poster card representing a user-grouped Book Collection.
class BookCollectionPosterCard extends ConsumerStatefulWidget {
  const BookCollectionPosterCard({
    super.key,
    required this.collectionWithItems,
    required this.onTap,
  });

  final BookCollectionWithItems collectionWithItems;
  final VoidCallback onTap;

  @override
  ConsumerState<BookCollectionPosterCard> createState() =>
      _BookCollectionPosterCardState();
}

class _BookCollectionPosterCardState
    extends ConsumerState<BookCollectionPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final col = widget.collectionWithItems;
    final progress = col.overallProgressRatio;

    final borderColor = _hovered
        ? theme.accentColor.withValues(alpha: 0.78)
        : (isDark
            ? Colors.white.withValues(alpha: 0.1)
            : Colors.white.withValues(alpha: 0.75));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) => showBookCollectionContextMenu(
          context: context,
          ref: ref,
          collectionWithItems: col,
          globalPosition: globalPos,
          onOpen: widget.onTap,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(0, _hovered ? -3 : 0, 0),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.accentColor
                              .withValues(alpha: _hovered ? 0.75 : 0.42),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark
                                      ? Colors.black
                                      : const Color(0xFF4A669C))
                                  .withValues(
                                alpha: _hovered
                                    ? (isDark ? 0.5 : 0.22)
                                    : (isDark ? 0.3 : 0.11),
                              ),
                              blurRadius: _hovered ? 18 : 10,
                              offset: Offset(0, _hovered ? 8 : 4),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _CoverSurface(
                              coverCacheKey: col.effectiveCoverKey,
                              mediaType: MediaType.book,
                              subType: MediaSubType.epub,
                              title: col.collection.title,
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: _SubTypeBadge(
                                label: l10n.collectionBadge(col.volumeCount),
                                accentColor: theme.accentColor,
                              ),
                            ),
                            if (_hovered)
                              Container(
                                color: Colors.black.withValues(alpha: 0.08),
                              ),
                            if (progress > 0)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  height: 4,
                                  color: Colors.black.withValues(alpha: 0.3),
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: progress.clamp(0.03, 1.0),
                                    child: Container(color: theme.accentColor),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    col.collection.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.bodyStrong?.copyWith(
                      fontSize: 13.5,
                      height: 1.25,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.94)
                          : const Color(0xFF1A2233),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    progress > 0
                        ? '${l10n.volumesCount(col.volumeCount)} · ${(progress * 100).round()}%'
                        : l10n.volumesCount(col.volumeCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.caption?.copyWith(
                      fontSize: 11.5,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.56)
                          : const Color(0xFF6B7894),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Compact glass row card used when the user switches the library to List View.
class MediaListTileCard extends ConsumerStatefulWidget {
  const MediaListTileCard({
    super.key,
    required this.entry,
    required this.onTap,
    this.onSecondaryTapUp,
    this.selectionMode = false,
    this.isSelected = false,
  });

  final MediaItemWithProgress entry;
  final VoidCallback onTap;
  final ValueChanged<TapUpDetails>? onSecondaryTapUp;
  final bool selectionMode;
  final bool isSelected;

  @override
  ConsumerState<MediaListTileCard> createState() => _MediaListTileCardState();
}

class _MediaListTileCardState extends ConsumerState<MediaListTileCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final item = widget.entry.item;
    final progress = widget.entry.progress;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) {
          if (widget.onSecondaryTapUp != null) {
            widget.onSecondaryTapUp!(TapUpDetails(
              kind: PointerDeviceKind.mouse,
              globalPosition: globalPos,
            ));
          } else {
            showMediaItemContextMenu(
              context: context,
              ref: ref,
              entry: widget.entry,
              globalPosition: globalPos,
              onOpen: widget.onTap,
            );
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? theme.accentColor.withValues(alpha: 0.14)
                  : (isDark
                      ? const Color(0xFF222736)
                          .withValues(alpha: _hovered ? 0.9 : 0.65)
                      : Colors.white.withValues(alpha: _hovered ? 0.92 : 0.72)),
              borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.isSelected || _hovered
                  ? theme.accentColor.withValues(alpha: 0.6)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.white.withValues(alpha: 0.85)),
            ),
          ),
          child: Row(
            children: [
              if (widget.selectionMode) ...[
                _SelectionBadge(
                  isSelected: widget.isSelected,
                  accentColor: theme.accentColor,
                ),
                const SizedBox(width: 12),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: item.mediaType == MediaType.video ? 96 : 48,
                  height: 64,
                  child: _CoverSurface(
                    coverCacheKey: item.coverCacheKey,
                    mediaType: item.mediaType,
                    subType: item.subType,
                    title: item.title,
                    compact: true,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.bodyStrong,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        _subTypeLabel(item, l10n),
                        if (item.author != null &&
                            item.author!.trim().isNotEmpty)
                          item.author!.trim(),
                        if (item.publisher != null &&
                            item.publisher!.trim().isNotEmpty)
                          item.publisher!.trim(),
                        if (item.year != null) '${item.year}',
                        if (item.rating != null && item.rating! > 0)
                          '★ ${item.rating!.toStringAsFixed(1)}',
                        _formatFileSize(item.fileSize),
                      ].join(' · '),
                      style: theme.typography.caption?.copyWith(
                        color: theme.inactiveColor,
                      ),
                    ),
                    if (item.summary != null && item.summary!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.summary!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.caption?.copyWith(
                          fontSize: 11.5,
                          color: theme.inactiveColor,
                        ),
                      ),
                    ],
                    if (item.mediaType != MediaType.video &&
                        progress != null &&
                        progress.progressRatio > 0) ...[
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 180,
                        child: ProgressBar(
                          value: (progress.progressRatio * 100).clamp(0, 100),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                item.mediaType == MediaType.video &&
                        item.subType == MediaSubType.videoSingle
                    ? AppIcons.play
                    : AppIcons.chevronRight,
                size: 16,
                color: theme.inactiveColor,
              ),
              const SizedBox(width: 6),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

/// Compact list row for a Book Collection when the Books library is in List View.
class BookCollectionListTileCard extends ConsumerStatefulWidget {
  const BookCollectionListTileCard({
    super.key,
    required this.collectionWithItems,
    required this.onTap,
  });

  final BookCollectionWithItems collectionWithItems;
  final VoidCallback onTap;

  @override
  ConsumerState<BookCollectionListTileCard> createState() =>
      _BookCollectionListTileCardState();
}

class _BookCollectionListTileCardState
    extends ConsumerState<BookCollectionListTileCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final col = widget.collectionWithItems;
    final progress = col.overallProgressRatio;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RightClickDetector(
        onRightClick: (globalPos) => showBookCollectionContextMenu(
          context: context,
          ref: ref,
          collectionWithItems: col,
          globalPosition: globalPos,
          onOpen: widget.onTap,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF222736)
                      .withValues(alpha: _hovered ? 0.9 : 0.65)
                  : Colors.white.withValues(alpha: _hovered ? 0.92 : 0.72),
              borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered
                  ? theme.accentColor.withValues(alpha: 0.6)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.85)),
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 64,
                  child: _CoverSurface(
                    coverCacheKey: col.effectiveCoverKey,
                    mediaType: MediaType.book,
                    subType: MediaSubType.epub,
                    title: col.collection.title,
                    compact: true,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.accentColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            l10n.collectionBadge(col.volumeCount),
                            style: theme.typography.caption?.copyWith(
                              color: theme.accentColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            col.collection.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.typography.bodyStrong,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.volumesCount(col.volumeCount),
                      style: theme.typography.caption?.copyWith(
                        color: theme.inactiveColor,
                      ),
                    ),
                    if (progress > 0) ...[
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 180,
                        child: ProgressBar(
                          value: (progress * 100).clamp(0, 100),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                AppIcons.chevronRight,
                size: 16,
                color: theme.inactiveColor,
              ),
              const SizedBox(width: 6),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _SelectionBadge extends StatelessWidget {
  const _SelectionBadge({
    required this.isSelected,
    required this.accentColor,
  });

  final bool isSelected;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: isSelected
            ? accentColor
            : Colors.black.withValues(alpha: 0.48),
        borderRadius: AppRadii.xsAll,
        border: Border.all(
          color: Colors.white.withValues(alpha: isSelected ? 0.95 : 0.78),
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: isSelected
          ? const Icon(AppIcons.check, size: 13, color: Colors.white)
          : null,
    );
  }
}

class _CoverSurface extends ConsumerWidget {
  const _CoverSurface({
    required this.coverCacheKey,
    required this.mediaType,
    required this.subType,
    required this.title,
    this.compact = false,
  });

  final String? coverCacheKey;
  final MediaType mediaType;
  final MediaSubType subType;
  final String title;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (coverCacheKey != null && coverCacheKey!.isNotEmpty) {
      final asyncBytes = ref.watch(coverBytesProvider(coverCacheKey!));
      final bytes = asyncBytes.asData?.value;
      if (bytes != null && bytes.isNotEmpty) {
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => _placeholder(isDark, theme),
        );
      }
    }
    return _placeholder(isDark, theme);
  }

  Widget _placeholder(bool isDark, FluentThemeData theme) {
    final (IconData icon, List<Color> gradient) = switch (mediaType) {
      MediaType.comic => (
          AppIcons.comicFilled,
          isDark
              ? const [Color(0xFF332D54), Color(0xFF1F1B36)]
              : const [Color(0xFFEBE4FA), Color(0xFFD4C6F3)],
        ),
      MediaType.book => (
          AppIcons.bookFilled,
          isDark
              ? const [Color(0xFF283D3B), Color(0xFF1A2827)]
              : const [Color(0xFFE2F2EC), Color(0xFFC5E3D8)],
        ),
      MediaType.video => (
          AppIcons.videoFilled,
          isDark
              ? const [Color(0xFF25354E), Color(0xFF172233)]
              : const [Color(0xFFDFECFC), Color(0xFFC2DAF7)],
        ),
      MediaType.audio => (
          AppIcons.audioFilled,
          isDark
              ? const [Color(0xFF1D3B34), Color(0xFF132622)]
              : const [Color(0xFFDCF7EE), Color(0xFFBCEBD9)],
        ),
    };

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
      ),
      alignment: Alignment.center,
      padding: EdgeInsets.all(compact ? 6 : 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: compact ? 22 : 34,
            color: (isDark ? Colors.white : const Color(0xFF2B3A55))
                .withValues(alpha: 0.45),
          ),
          if (!compact && subType == MediaSubType.txt) ...[
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.typography.caption?.copyWith(
                fontWeight: FontWeight.w600,
                color: (isDark ? Colors.white : const Color(0xFF2B3A55))
                    .withValues(alpha: 0.78),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SubTypeBadge extends StatelessWidget {
  const _SubTypeBadge({
    required this.label,
    this.accentColor,
  });

  final String label;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accentColor != null
            ? accentColor!.withValues(alpha: 0.9)
            : const Color(0xB80E1118),
        borderRadius: AppRadii.fullAll,
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

String _subTypeLabel(MediaItem item, AppLocalizations l10n) {
  return switch (item.subType) {
    MediaSubType.comicSeries => l10n.chaptersCount(item.unitCount),
    MediaSubType.comicSingle => 'COMIC',
    MediaSubType.pdf => 'PDF',
    MediaSubType.epub => 'EPUB',
    MediaSubType.mobi => 'MOBI',
    MediaSubType.azw3 => 'AZW3',
    MediaSubType.txt => 'TXT',
    MediaSubType.videoCollection => l10n.episodesCount(item.unitCount),
    MediaSubType.videoSingle => 'VIDEO',
    MediaSubType.audioAlbum => l10n.tracksCount(item.unitCount),
    MediaSubType.audioSingle => 'AUDIO',
  };
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return unitIndex == 0
      ? '${value.round()} B'
      : '${value.toStringAsFixed(1)} ${units[unitIndex]}';
}
