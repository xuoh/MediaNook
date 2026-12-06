import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/library/library_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_chapter.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/sky_glass_background.dart';
import '../comic_reader/comic_reader_page.dart';

/// Multi-chapter comic detail page featuring a blurred-cover hero banner with
/// local / `ComicInfo.xml` metadata (author, year, rating, synopsis), live
/// continue-reading progress, and natural-sorted chapter list.
class ComicDetailPage extends ConsumerWidget {
  const ComicDetailPage({
    super.key,
    required this.entry,
  });

  final MediaItemWithProgress entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final liveComics =
        ref.watch(libraryItemsProvider(MediaType.comic)).asData?.value;
    final liveEntry = liveComics
            ?.where((e) => e.item.uuid == entry.item.uuid)
            .firstOrNull ??
        entry;
    final item = liveEntry.item;
    final chaptersAsync = ref.watch(itemChaptersProvider(item.uuid));

    return SkyGlassBackground(
      child: Column(
        children: [
          CustomTitleBar(
            title: item.title,
            leading: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ModernIconButton(
                icon: AppIcons.back,
                size: 32,
                iconSize: 17,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                child: ModernPillButton(
                  icon: AppIcons.folderOpen,
                  label: l10n.openFolder,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: () => ref
                      .read(videoPlaybackActionsProvider)
                      .openInExplorer(
                        liveEntry.sourceRootPath,
                        item.relativePath,
                      ),
                ),
              ),
            ],
          ),
          Expanded(
            child: chaptersAsync.when(
              loading: () => const Center(child: ProgressRing()),
              error: (err, _) =>
                  Center(child: Text(l10n.errorLoadContent(err.toString()))),
              data: (chapters) {
                final lastChapterUuid = liveEntry.progress?.chapterUuid;
                final resumeIdx = lastChapterUuid == null
                    ? 0
                    : chapters
                        .indexWhere((c) => c.uuid == lastChapterUuid)
                        .clamp(0, chapters.isEmpty ? 0 : chapters.length - 1);

                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
                        child: _ComicHeroBanner(
                          entry: liveEntry,
                          chapterCount: chapters.length,
                          onReadPrimary: chapters.isEmpty
                              ? null
                              : () => _openReader(
                                    context,
                                    liveEntry,
                                    chapters,
                                    resumeIdx,
                                  ),
                          onOpenFolder: () => ref
                              .read(videoPlaybackActionsProvider)
                              .openInExplorer(
                                liveEntry.sourceRootPath,
                                item.relativePath,
                              ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 4, 26, 10),
                        child: Text(
                          '${l10n.readerChapters}（${l10n.chaptersCount(chapters.length)}）',
                          style: FluentTheme.of(context)
                              .typography
                              .subtitle
                              ?.copyWith(fontSize: 15.5),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                      sliver: SliverList.separated(
                        itemCount: chapters.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final ch = chapters[index];
                          final isCurrent = ch.uuid == lastChapterUuid;
                          return _ChapterRow(
                            chapter: ch,
                            index: index,
                            isCurrent: isCurrent,
                            onTap: () =>
                                _openReader(context, liveEntry, chapters, index),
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
      ),
    );
  }

  void _openReader(
    BuildContext context,
    MediaItemWithProgress liveEntry,
    List<MediaChapter> chapters,
    int chapterIndex,
  ) {
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => ComicReaderPage(
          entry: liveEntry,
          chapters: chapters,
          initialChapterIndex: chapterIndex,
        ),
      ),
    );
  }
}

class _ComicHeroBanner extends ConsumerWidget {
  const _ComicHeroBanner({
    required this.entry,
    required this.chapterCount,
    required this.onReadPrimary,
    required this.onOpenFolder,
  });

  final MediaItemWithProgress entry;
  final int chapterCount;
  final VoidCallback? onReadPrimary;
  final VoidCallback onOpenFolder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final item = entry.item;
    final progress = entry.progress;
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;
    final pct =
        progress != null ? (progress.progressRatio * 100).round().clamp(0, 100) : 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 248),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2030),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
        child: Stack(
          children: [
            if (hasCover)
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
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
                      const Color(0xEC111725),
                      const Color(0xD4141C2D),
                      const Color(0xAD182236),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 148,
                    height: 212,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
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
                            color: const Color(0xFF23304A),
                            alignment: Alignment.center,
                            child: Icon(
                              AppIcons.comicFilled,
                              size: 40,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        if (item.originalTitle != null &&
                            item.originalTitle!.trim().isNotEmpty &&
                            item.originalTitle!.trim() != item.title) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.originalTitle!.trim(),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                        if ((item.author != null &&
                                item.author!.trim().isNotEmpty) ||
                            (item.publisher != null &&
                                item.publisher!.trim().isNotEmpty)) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (item.author != null &&
                                  item.author!.trim().isNotEmpty)
                                item.author!.trim(),
                              if (item.publisher != null &&
                                  item.publisher!.trim().isNotEmpty)
                                item.publisher!.trim(),
                            ].join(' · '),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.76),
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (item.rating != null && item.rating! > 0)
                              _ComicHeroChip(
                                icon: AppIcons.star,
                                iconColor: const Color(0xFFF5B731),
                                label: item.rating!.toStringAsFixed(1),
                              ),
                            if (item.year != null)
                              _ComicHeroChip(label: '${item.year}'),
                            _ComicHeroChip(
                              label: l10n.chaptersCount(chapterCount),
                            ),
                            if (pct > 0)
                              _ComicHeroChip(
                                label: l10n.comicResumeProgress(pct),
                              ),
                          ],
                        ),
                        if (item.summary != null &&
                            item.summary!.trim().isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            item.summary!.trim(),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.84),
                              fontSize: 13.5,
                              height: 1.55,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ModernPillButton(
                              icon: AppIcons.play,
                              label: progress != null
                                  ? l10n.continueReading
                                  : l10n.startReading,
                              variant: ModernButtonVariant.primary,
                              onPressed: onReadPrimary,
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: onOpenFolder,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 8.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: AppRadii.fullAll,
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.2),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        AppIcons.folderOpen,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 7),
                                      Text(
                                        l10n.openFolder,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
    );
  }
}

class _ComicHeroChip extends StatelessWidget {
  const _ComicHeroChip({
    required this.label,
    this.icon,
    this.iconColor,
  });

  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: iconColor ?? Colors.white),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterRow extends StatefulWidget {
  const _ChapterRow({
    required this.chapter,
    required this.index,
    required this.isCurrent,
    required this.onTap,
  });

  final MediaChapter chapter;
  final int index;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  State<_ChapterRow> createState() => _ChapterRowState();
}

class _ChapterRowState extends State<_ChapterRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: widget.isCurrent
              ? BoxDecoration(
                  color: theme.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.accentColor.withValues(alpha: 0.45),
                  ),
                )
              : skyGlassCardDecoration(
                  isDark: isDark,
                  hovered: _hovered,
                  accentColor: theme.accentColor,
                  radius: 10,
                ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  '${widget.index + 1}',
                  style: theme.typography.caption?.copyWith(
                    color: widget.isCurrent
                        ? theme.accentColor
                        : theme.inactiveColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  widget.chapter.title,
                  style: theme.typography.bodyStrong,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.isCurrent) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    l10n.comicCurrentChapterBadge,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.accentColor,
                    ),
                  ),
                ),
              ],
              if (widget.chapter.pageCount > 0) ...[
                const SizedBox(width: 10),
                Text(
                  '${widget.chapter.pageCount}P',
                  style: theme.typography.caption?.copyWith(
                    color: theme.inactiveColor,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              Text(
                widget.chapter.containerType.value.toUpperCase(),
                style: theme.typography.caption?.copyWith(
                  color: theme.inactiveColor,
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                AppIcons.chevronRight,
                size: 15,
                color: theme.inactiveColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
