import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/library/library_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../application/sources/sources_controller.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/video_grouping_change.dart';
import '../../../domain/entities/media_chapter.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

enum _Mode { number, split, link, merge, reset }

Future<String?> showVideoGroupingDialog(
  BuildContext context,
  MediaItemWithProgress current,
  List<MediaItemWithProgress> library,
) => showModernModalDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Editor(current, [
    for (final e in library)
      if (e.item.sourceUuid == current.item.sourceUuid &&
          e.item.uuid != current.item.uuid)
        e.item,
  ]),
);

class _Editor extends ConsumerStatefulWidget {
  const _Editor(this.current, this.others);
  final MediaItemWithProgress current;
  final List<MediaItem> others;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  MediaItem get item => widget.current.item;
  late _Mode mode = item.subType == MediaSubType.videoCollection
      ? _Mode.number
      : _Mode.link;
  late VideoSeriesRole role = item.subType == MediaSubType.videoSingle
      ? VideoSeriesRole.movie
      : VideoSeriesRole.spinoff;
  final title = TextEditingController();
  final season = TextEditingController(text: '1');
  final episode = TextEditingController(text: '1');
  final selected = <String>{};
  String? target;
  bool lock = true;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    title.dispose();
    season.dispose();
    episode.dispose();
    super.dispose();
  }

  bool get picking => mode == _Mode.split || mode == _Mode.number;
  bool get numbered =>
      mode == _Mode.number ||
      mode == _Mode.merge ||
      (mode == _Mode.split && role != VideoSeriesRole.movie);

  Future<void> selectTarget(String id) async {
    setState(() {
      target = id;
      error = null;
    });
    if (mode != _Mode.merge || id.isEmpty) return;
    try {
      final existing = await ref.read(itemChaptersProvider(id).future);
      if (!mounted || target != id || mode != _Mode.merge) return;
      var lastSeason = 1;
      for (final chapter in existing) {
        final n = chapter.seasonNumber ?? 1;
        if (n > lastSeason) lastSeason = n;
      }
      season.text = (lastSeason + 1).toString();
      episode.text = '1';
    } catch (_) {
      if (mounted && target == id) {
        setState(() => error = AppLocalizations.of(context).organizeScanError);
      }
    }
  }

  Future<void> save(List<MediaChapter> chapters) async {
    final l = AppLocalizations.of(context);
    final other = widget.others.where((e) => e.uuid == target).firstOrNull;
    final s = int.tryParse(season.text.trim());
    final ep = int.tryParse(episode.text.trim());
    final chosen = chapters.where((c) => selected.contains(c.uuid)).toList();
    if ((picking && chosen.isEmpty) ||
        (numbered && (s == null || s < 0 || ep == null || ep < 1)) ||
        (mode == _Mode.split && title.text.trim().isEmpty) ||
        ((mode == _Mode.link || mode == _Mode.merge) && other == null)) {
      setState(() => error = l.organizeInvalid);
      return;
    }
    if (mode == _Mode.split &&
        (chosen.length >= chapters.length ||
            (role == VideoSeriesRole.movie && chosen.length != 1) ||
            chosen.first.relativePath == item.relativePath)) {
      setState(() => error = l.organizeSingle);
      return;
    }
    if (ref.read(scanControllerProvider).isScanning) {
      setState(() => error = l.organizeBusy);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final group = item.videoSeriesPath ?? item.relativePath;
      final series =
          other != null && (mode == _Mode.merge || mode == _Mode.link)
          ? other.videoSeriesPath ?? other.relativePath
          : group;
      final assignments = <String, VideoAssignment>{};
      bool overlaps(Iterable<MediaChapter> existing, int count) => existing.any(
        (c) =>
            (c.seasonNumber ?? 1) == s &&
            (c.episodeNumber ?? 1) >= ep! &&
            (c.episodeNumber ?? 1) < ep + count,
      );
      if (mode == _Mode.number &&
          overlaps(
            chapters.where((c) => !selected.contains(c.uuid)),
            chosen.length,
          )) {
        setState(() => error = l.organizeOverlap);
        return;
      }
      VideoAssignment preserve(
        MediaItem work,
        MediaChapter c, {
        bool asCollection = false,
      }) => VideoAssignment(
        owner: work.relativePath,
        title: work.title,
        series: series,
        role: asCollection && work.videoSeriesRole == VideoSeriesRole.movie
            ? VideoSeriesRole.main
            : work.videoSeriesRole ?? VideoSeriesRole.main,
        single: !asCollection && work.subType == MediaSubType.videoSingle,
        season: c.seasonNumber,
        episode: c.episodeNumber,
      );
      if (other != null && (mode == _Mode.merge || mode == _Mode.link)) {
        final others = await ref.read(itemChaptersProvider(other.uuid).future);
        if (!mounted) return;
        if (mode == _Mode.merge && overlaps(others, chapters.length)) {
          setState(() => error = l.organizeOverlap);
          return;
        }
        for (final c in others) {
          assignments[c.relativePath] = preserve(
            other,
            c,
            asCollection: mode == _Mode.merge,
          );
        }
      }
      var offset = 0;
      for (final c in chapters) {
        final picked = selected.contains(c.uuid);
        final split = mode == _Mode.split && picked;
        final merging = mode == _Mode.merge;
        final linking = mode == _Mode.link;
        if (!split &&
            !merging &&
            !linking &&
            !(mode == _Mode.number && picked)) {
          assignments[c.relativePath] = preserve(item, c);
          continue;
        }
        final movie = (split || linking) && role == VideoSeriesRole.movie;
        final owner = merging ? other! : item;
        assignments[c.relativePath] = VideoAssignment(
          owner: split ? chosen.first.relativePath : owner.relativePath,
          series: series,
          title: split ? title.text.trim() : owner.title,
          role: split || linking
              ? role
              : owner.videoSeriesRole == VideoSeriesRole.spinoff
              ? VideoSeriesRole.spinoff
              : VideoSeriesRole.main,
          single:
              movie || (linking && item.subType == MediaSubType.videoSingle),
          season: numbered ? s : c.seasonNumber,
          episode: numbered ? ep! + offset++ : c.episodeNumber,
        );
      }
      final result = await ref
          .read(scanControllerProvider.notifier)
          .scanSource(
            item.sourceUuid,
            edit: VideoGroupingChange(
              series: group,
              assignments: assignments,
              lock: lock,
              reset: mode == _Mode.reset,
            ),
          );
      if (!mounted) return;
      if (result == null || result.hasWarnings) {
        setState(() => error = l.organizeScanError);
        return;
      }
      Navigator.of(context).pop(mode == _Mode.merge ? other!.uuid : item.uuid);
    } catch (_) {
      if (mounted) setState(() => error = l.organizeScanError);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final data = ref.watch(itemChaptersProvider(item.uuid));
    final chapters = data.asData?.value ?? const <MediaChapter>[];
    final locked =
        ref
            .watch(videoGroupingProvider(item.sourceUuid))
            .asData
            ?.value
            .files
            .values
            .any(
              (e) => e.series == (item.videoSeriesPath ?? item.relativePath),
            ) ??
        false;
    final multi = item.subType == MediaSubType.videoCollection;
    final matching = widget.others;
    return ModernModalDialog(
      title: l.organizeSeries,
      subtitle: [item.title, if (locked) l.organizeLocked].join(' · '),
      icon: AppIcons.list,
      maxWidth: 560,
      content: AbsorbPointer(
        absorbing: saving,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ModernDropdownPill<_Mode>(
              key: const Key('grouping_mode'),
              expand: true,
              value: mode,
              options: [
                if (multi)
                  ModernOption(value: _Mode.number, label: l.organizeAdjust),
                if (multi && chapters.length > 1)
                  ModernOption(value: _Mode.split, label: l.organizeSplit),
                ModernOption(value: _Mode.link, label: l.organizeLink),
                ModernOption(value: _Mode.merge, label: l.organizeMerge),
                if (locked)
                  ModernOption(value: _Mode.reset, label: l.organizeReset),
              ],
              onChanged: (v) => setState(() {
                mode = v;
                error = null;
                selected.clear();
                target = null;
                season.text = '1';
                episode.text = '1';
                role = multi ? VideoSeriesRole.spinoff : VideoSeriesRole.movie;
              }),
            ),
            const SizedBox(height: 12),
            Text(switch (mode) {
              _Mode.reset => l.organizeConfirmReset,
              _Mode.link => l.organizeLinked,
              _Mode.merge => l.organizeWhole,
              _ => l.organizeHint,
            }, style: TextStyle(color: context.palette.textSecondary)),
            if (mode == _Mode.merge || mode == _Mode.link) ...[
              const SizedBox(height: 12),
              if (matching.isEmpty)
                Text(l.organizeNoTarget)
              else
                ModernDropdownPill<String>(
                  key: const Key('grouping_target'),
                  value: target ?? '',
                  expand: true,
                  searchable: true,
                  options: [
                    ModernOption(value: '', label: l.organizeTarget),
                    for (final other in matching)
                      ModernOption(
                        value: other.uuid,
                        label: '${other.title} · ${other.relativePath}',
                      ),
                  ],
                  onChanged: selectTarget,
                ),
            ],
            if (picking) ...[
              const SizedBox(height: 12),
              Text(
                '${l.organizeChoose}   ${selected.length} / ${chapters.length}',
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 168),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: chapters.length,
                  itemBuilder: (_, i) {
                    final c = chapters[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Checkbox(
                        key: ValueKey(c.uuid),
                        checked: selected.contains(c.uuid),
                        content: Text(
                          c.title,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            selected.add(c.uuid);
                            if (selected.length == 1) {
                              title.text = c.title;
                              if (mode == _Mode.number) {
                                season.text = (c.seasonNumber ?? 1).toString();
                                episode.text = (c.episodeNumber ?? 1)
                                    .toString();
                              }
                            }
                          } else {
                            selected.remove(c.uuid);
                          }
                        }),
                      ),
                    );
                  },
                ),
              ),
            ],
            if (mode == _Mode.link || mode == _Mode.split) ...[
              const SizedBox(height: 12),
              InfoLabel(
                label: l.organizeRole,
                child: ModernDropdownPill<VideoSeriesRole>(
                  value: role,
                  expand: true,
                  options: [
                    if (mode == _Mode.link)
                      ModernOption(
                        value: VideoSeriesRole.main,
                        label: l.videoMainWork,
                      ),
                    ModernOption(
                      value: VideoSeriesRole.spinoff,
                      label: l.videoSpinoffWork,
                    ),
                    if (!multi || mode == _Mode.split)
                      ModernOption(
                        value: VideoSeriesRole.movie,
                        label: l.videoMovieWork,
                      ),
                  ],
                  onChanged: (v) => setState(() => role = v),
                ),
              ),
            ],
            if (mode == _Mode.split) ...[
              const SizedBox(height: 10),
              InfoLabel(
                label: l.organizeTitle,
                child: TextBox(controller: title),
              ),
            ],
            if (numbered) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: InfoLabel(
                      label: l.organizeSeason,
                      child: TextBox(
                        key: const Key('grouping_season'),
                        controller: season,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InfoLabel(
                      label: l.organizeStart,
                      child: TextBox(controller: episode),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            if (mode != _Mode.reset)
              Checkbox(
                checked: lock,
                content: Text(l.organizeLock),
                onChanged: (v) => setState(() => lock = v ?? true),
              ),
            if (!lock && mode != _Mode.reset) Text(l.organizeOnce),
            if (data.hasError || error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  error ?? l.organizeScanError,
                  style: TextStyle(color: Colors.red),
                ),
              ),
          ],
        ),
      ),
      actions: [
        ModernPillButton(
          label: l.cancel,
          onPressed: saving ? null : () => Navigator.of(context).pop(),
        ),
        ModernPillButton(
          key: const Key('grouping_save'),
          label: l.save,
          variant: ModernButtonVariant.primary,
          loading: saving,
          onPressed: saving || chapters.isEmpty ? null : () => save(chapters),
        ),
      ],
    );
  }
}
