import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/audio_player/audio_playback_controller.dart';
import '../../../../application/library/library_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/audio_player_entities.dart';
import '../../../../domain/entities/media_chapter.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_item.dart';
import '../../shell/custom_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/sky_glass_background.dart';
import '../audio_player/audio_mini_player_bar.dart';
import '../audio_player/audio_now_playing_page.dart';

/// Unified blurred-cover Hero Banner detail page for multi-track music albums,
/// audiobooks, and podcast folders (also supports standalone audio detail view).
class AudioAlbumPage extends ConsumerStatefulWidget {
  const AudioAlbumPage({
    super.key,
    required this.entry,
  });

  final MediaItemWithProgress entry;

  @override
  ConsumerState<AudioAlbumPage> createState() => _AudioAlbumPageState();
}

class _AudioAlbumPageState extends ConsumerState<AudioAlbumPage> {
  static const String _allGroupsKey = '__all__';
  String _selectedGroup = _allGroupsKey;

  String _groupKeyFor(MediaChapter ch) {
    if (ch.seasonName != null && ch.seasonName!.trim().isNotEmpty) {
      return 'sub:${ch.seasonName!.trim()}';
    }
    if (ch.seasonNumber != null && ch.seasonNumber! > 0) {
      return 'disc:${ch.seasonNumber}';
    }
    return 'disc:1';
  }

  String _groupLabelFor(String key, AppLocalizations l10n) {
    if (key == _allGroupsKey) return l10n.audioAllTracks;
    if (key.startsWith('sub:')) return key.substring(4);
    if (key.startsWith('disc:')) return 'Disc ${key.substring(5)}';
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    final liveAudios =
        ref.watch(libraryItemsProvider(MediaType.audio)).asData?.value;
    final liveEntry = liveAudios
            ?.where((e) => e.item.uuid == widget.entry.item.uuid)
            .firstOrNull ??
        widget.entry;
    final item = liveEntry.item;
    final chaptersAsync = ref.watch(itemChaptersProvider(item.uuid));
    final playbackState = ref.watch(audioPlaybackProvider);
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;

    return SkyGlassBackground(
      child: Column(
        children: [
          CustomTitleBar(
            title: item.title,
            leading: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: IconButton(
                icon: Icon(AppIcons.back, size: 17, color: pal.textPrimary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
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
              error: (err, _) => Center(
                child: Text(l10n.errorLoadContent('$err')),
              ),
              data: (chapters) {
                final tracks =
                    AudioPlaybackController.buildTracksForItem(liveEntry, chapters);
                final totalDurationSec = chapters.fold<int>(
                  0,
                  (sum, ch) => sum + (ch.pageCount > 0 ? ch.pageCount : 0),
                );
                final groupOrder = <String>[];
                for (final ch in chapters) {
                  final k = _groupKeyFor(ch);
                  if (!groupOrder.contains(k)) groupOrder.add(k);
                }
                final hasMultiGroups = groupOrder.length >= 2;
                final activeGroup = hasMultiGroups &&
                        (_selectedGroup == _allGroupsKey ||
                            groupOrder.contains(_selectedGroup))
                    ? _selectedGroup
                    : _allGroupsKey;

                final visibleIndices = <int>[
                  for (var i = 0; i < chapters.length; i++)
                    if (!hasMultiGroups ||
                        activeGroup == _allGroupsKey ||
                        _groupKeyFor(chapters[i]) == activeGroup)
                      i,
                ];

                // Resume button label if saved playback progress exists.
                String? resumeLabel;
                if (liveEntry.progress != null) {
                  final savedChapId = liveEntry.progress!.chapterUuid;
                  final idx = savedChapId == null
                      ? 0
                      : tracks.indexWhere((t) => t.chapterUuid == savedChapId);
                  if (idx >= 0 && idx < tracks.length) {
                    final pos = AudioPlaybackController.extractResumePosition(
                      liveEntry.progress,
                      chapterUuid: tracks[idx].chapterUuid,
                    );
                    if (pos != null) {
                      final formattedPos = formatAudioDuration(pos);
                      resumeLabel = tracks.length > 1
                          ? l10n.audioResumeTrack(idx + 1, formattedPos)
                          : l10n.audioResumeSingle(formattedPos);
                    }
                  }
                }

                return CustomScrollView(
                  slivers: [
                    // ---- Blurred Cover Hero Banner ----
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 16, 32, 22),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: AppRadii.lgAll,
                            border: Border.all(color: pal.borderSubtle),
                            boxShadow: pal.restingShadow(),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            children: [
                              if (hasCover)
                                Positioned.fill(
                                  child: ImageFiltered(
                                    imageFilter: ImageFilter.blur(
                                      sigmaX: 34,
                                      sigmaY: 34,
                                    ),
                                    child: Transform.scale(
                                      scale: 1.12,
                                      child: Image.memory(
                                        coverBytes,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                      ),
                                    ),
                                  ),
                                ),
                              Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: pal.isDark
                                          ? const [
                                              Color(0xD8141A29),
                                              Color(0xEB101522),
                                            ]
                                          : const [
                                              Color(0xDDFFFFFF),
                                              Color(0xEEF2F6FD),
                                            ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(26),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // 1:1 Square Album Art
                                    Container(
                                      width: 176,
                                      height: 176,
                                      decoration: BoxDecoration(
                                        borderRadius: AppRadii.mdAll,
                                        color: pal.surface2,
                                        border: Border.all(
                                          color: pal.borderSubtle,
                                        ),
                                        boxShadow: pal.hoverShadow(),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: hasCover
                                          ? Image.memory(
                                              coverBytes,
                                              fit: BoxFit.cover,
                                              gaplessPlayback: true,
                                            )
                                          : Center(
                                              child: Icon(
                                                AppIcons.audioFilled,
                                                size: 56,
                                                color: pal.accent,
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 26),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: TextStyle(
                                              fontSize: 24,
                                              fontWeight: FontWeight.w700,
                                              color: pal.textPrimary,
                                              letterSpacing: -0.4,
                                            ),
                                          ),
                                          if (item.originalTitle != null &&
                                              item.originalTitle!.isNotEmpty &&
                                              item.originalTitle != item.title) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              item.originalTitle!,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                color: pal.textSecondary,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              if (item.author != null &&
                                                  item.author!.trim().isNotEmpty)
                                                _MetaTagChip(
                                                  icon: AppIcons.person,
                                                  label: item.author!.trim(),
                                                ),
                                              if (item.year != null)
                                                _MetaTagChip(
                                                  label: '${item.year}',
                                                ),
                                              if (item.publisher != null &&
                                                  item.publisher!
                                                      .trim()
                                                      .isNotEmpty)
                                                _MetaTagChip(
                                                  label: item.publisher!.trim(),
                                                ),
                                              _MetaTagChip(
                                                icon: AppIcons.audio,
                                                label: l10n
                                                    .tracksCount(tracks.length),
                                              ),
                                              if (totalDurationSec > 0)
                                                _MetaTagChip(
                                                  icon: AppIcons.clock,
                                                  label: formatAudioDuration(
                                                    Duration(
                                                      seconds: totalDurationSec,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (item.summary != null &&
                                              item.summary!.trim().isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            Text(
                                              item.summary!.trim(),
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: pal.textSecondary,
                                                height: 1.5,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 16),
                                          Wrap(
                                            spacing: 10,
                                            runSpacing: 8,
                                            children: [
                                              ModernPillButton(
                                                icon: AppIcons.play,
                                                label: resumeLabel ??
                                                    l10n.audioPlayAll,
                                                variant:
                                                    ModernButtonVariant.primary,
                                                onPressed: tracks.isEmpty
                                                    ? null
                                                    : () => ref
                                                        .read(
                                                          audioPlaybackProvider
                                                              .notifier,
                                                        )
                                                        .playItem(
                                                          liveEntry,
                                                          forceResume:
                                                              resumeLabel !=
                                                                  null,
                                                        ),
                                              ),
                                              if (tracks.length > 1)
                                                ModernPillButton(
                                                  icon: AppIcons.shuffle,
                                                  label: l10n.audioShuffle,
                                                  variant: ModernButtonVariant
                                                      .subtle,
                                                  onPressed: () => ref
                                                      .read(
                                                        audioPlaybackProvider
                                                            .notifier,
                                                      )
                                                      .playItem(
                                                        liveEntry,
                                                        shuffle: true,
                                                      ),
                                                ),
                                              ModernPillButton(
                                                icon: AppIcons.queue,
                                                label: l10n.audioAddToQueue,
                                                variant:
                                                    ModernButtonVariant.subtle,
                                                onPressed: tracks.isEmpty
                                                    ? null
                                                    : () async {
                                                        await ref
                                                            .read(
                                                              audioPlaybackProvider
                                                                  .notifier,
                                                            )
                                                            .enqueueTracks(
                                                              tracks,
                                                            );
                                                        if (!context.mounted) {
                                                          return;
                                                        }
                                                        showModernToast(
                                                          context,
                                                          title:
                                                              l10n.audioQueueTitle,
                                                          message: l10n
                                                              .audioAddedTracksToQueue(
                                                            tracks.length,
                                                          ),
                                                          severity:
                                                              ModernToastSeverity
                                                                  .success,
                                                        );
                                                      },
                                              ),
                                              if (playbackState.hasActiveTrack)
                                                ModernPillButton(
                                                  icon: AppIcons.lyrics,
                                                  label: l10n
                                                      .audioLyricsAndDetail,
                                                  variant: ModernButtonVariant
                                                      .ghost,
                                                  onPressed: () {
                                                    Navigator.of(context).push(
                                                      FluentPageRoute<void>(
                                                        builder: (_) =>
                                                            const AudioNowPlayingPage(),
                                                      ),
                                                    );
                                                  },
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

                    // ---- Optional Multi-Disc / Multi-Part Filter Bar ----
                    if (hasMultiGroups)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
                          child: DesktopHorizontalScrollView(
                            arrowSize: 28,
                            arrowInset: 4,
                            fadeWidth: 36,
                            minStep: 220,
                            wheelWithoutShift: true,
                            scrollKey: const Key('audio_groups_bar_scroll'),
                            child: Row(
                              children: [
                                for (final g in [_allGroupsKey, ...groupOrder])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ModernPillButton(
                                      label: _groupLabelFor(g, l10n),
                                      compact: true,
                                      variant: activeGroup == g
                                          ? ModernButtonVariant.primary
                                          : ModernButtonVariant.subtle,
                                      onPressed: () =>
                                          setState(() => _selectedGroup = g),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // ---- Track List ----
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 28),
                      sliver: SliverList.separated(
                        itemCount: visibleIndices.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, listIdx) {
                          final trackIdx = visibleIndices[listIdx];
                          final ch = chapters[trackIdx];
                          final track = tracks[trackIdx];
                          final isCurrent = playbackState.currentTrack?.uniqueKey ==
                              track.uniqueKey;
                          return _AudioTrackRow(
                            indexNumber: ch.episodeNumber ?? (trackIdx + 1),
                            track: track,
                            groupBadge: hasMultiGroups &&
                                    activeGroup == _allGroupsKey
                                ? _groupLabelFor(_groupKeyFor(ch), l10n)
                                : null,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && playbackState.isPlaying,
                            onPlay: () {
                              if (isCurrent) {
                                ref
                                    .read(audioPlaybackProvider.notifier)
                                    .togglePlayPause();
                              } else {
                                ref
                                    .read(audioPlaybackProvider.notifier)
                                    .playTrackList(
                                      tracks,
                                      initialIndex: trackIdx,
                                      autoResume: false,
                                    );
                              }
                            },
                            onPlayNext: () async {
                              await ref
                                  .read(audioPlaybackProvider.notifier)
                                  .enqueueTracks([track], playNext: true);
                              if (!context.mounted) return;
                              showModernToast(
                                context,
                                title: l10n.audioPlayNext,
                                message:
                                    l10n.audioInsertedNextToast(track.title),
                                severity: ModernToastSeverity.success,
                              );
                            },
                            onAddToQueue: () async {
                              await ref
                                  .read(audioPlaybackProvider.notifier)
                                  .enqueueTracks([track]);
                              if (!context.mounted) return;
                              showModernToast(
                                context,
                                title: l10n.audioQueueTitle,
                                message: l10n.audioAddedTrackToast(track.title),
                                severity: ModernToastSeverity.success,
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
          // Persistent Mini-Player inside detail view as well
          const AudioMiniPlayerBar(),
        ],
      ),
    );
  }
}

class _MetaTagChip extends StatelessWidget {
  const _MetaTagChip({
    this.icon,
    required this.label,
  });

  final IconData? icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: pal.surface2.withValues(alpha: 0.78),
        borderRadius: AppRadii.fullAll,
        border: Border.all(color: pal.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: pal.textSecondary),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: pal.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioTrackRow extends StatefulWidget {
  const _AudioTrackRow({
    required this.indexNumber,
    required this.track,
    this.groupBadge,
    required this.isCurrent,
    required this.isPlaying,
    required this.onPlay,
    required this.onPlayNext,
    required this.onAddToQueue,
  });

  final int indexNumber;
  final AudioQueueTrack track;
  final String? groupBadge;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;

  @override
  State<_AudioTrackRow> createState() => _AudioTrackRowState();
}

class _AudioTrackRowState extends State<_AudioTrackRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final bg = widget.isCurrent
        ? pal.accentSoft
        : (_hovered ? pal.surface2 : pal.surface1.withValues(alpha: 0.65));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadii.smAll,
            border: Border.all(
              color: widget.isCurrent
                  ? pal.accent.withValues(alpha: 0.45)
                  : pal.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: widget.isCurrent
                    ? Icon(
                        widget.isPlaying ? AppIcons.pause : AppIcons.play,
                        size: 15,
                        color: pal.accent,
                      )
                    : (_hovered
                        ? Icon(AppIcons.play, size: 15, color: pal.accent)
                        : Text(
                            widget.indexNumber.toString().padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: pal.textTertiary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          )),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (widget.groupBadge != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: pal.surface2,
                              borderRadius: AppRadii.xsAll,
                            ),
                            child: Text(
                              widget.groupBadge!,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: pal.textSecondary,
                              ),
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            widget.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: widget.isCurrent
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: widget.isCurrent
                                  ? pal.accent
                                  : pal.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.track.artist != null &&
                        widget.track.artist!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.track.artist!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_hovered) ...[
                Tooltip(
                  message: l10n.audioPlayNext,
                  child: IconButton(
                    icon: Icon(
                      AppIcons.playRegular,
                      size: 14,
                      color: pal.textSecondary,
                    ),
                    onPressed: widget.onPlayNext,
                  ),
                ),
                Tooltip(
                  message: l10n.audioAddToQueue,
                  child: IconButton(
                    icon: Icon(
                      AppIcons.add,
                      size: 15,
                      color: pal.textSecondary,
                    ),
                    onPressed: widget.onAddToQueue,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              SizedBox(
                width: 54,
                child: Text(
                  (widget.track.durationSec != null &&
                          widget.track.durationSec! > 0)
                      ? formatAudioDuration(
                          Duration(seconds: widget.track.durationSec!),
                        )
                      : '--:--',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    color: pal.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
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
