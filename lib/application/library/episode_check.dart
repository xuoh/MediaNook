import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/episode_number_parser.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';

class EpisodeIssue {
  const EpisodeIssue(this.season, this.first, this.last, this.files);
  final int season, first, last;
  final List<MediaChapter> files;
  bool get duplicate =>
      first == last &&
      files.length > 1 &&
      files.every((c) => c.episodeNumber == first);
  String get code =>
      'S${season.toString().padLeft(2, "0")}E${first.toString().padLeft(2, "0")}${last == first ? "" : "–E${last.toString().padLeft(2, '0')}"}';
  String key(String id) {
    final ids = files.map((c) => c.uuid).toList()..sort();
    return '$id.$season.$first.$last.${ids.join(".")}';
  }
}

/// Only bounded gaps are evidence. Never infer the season length or allocate
/// one warning per missing episode in a large range.
List<EpisodeIssue> checkEpisodes(List<MediaChapter> chapters) {
  final seasons = <int, Map<int, List<MediaChapter>>>{};
  for (final c in chapters) {
    final n = c.episodeNumber;
    final season = c.seasonNumber ?? 1;
    if (c.isDeleted ||
        season <= 0 ||
        n == null ||
        n <= 0 ||
        (c.seasonName ?? '').trim().isNotEmpty) {
      continue;
    }
    final parsed = parseSeasonAndEpisode(c.relativePath);
    if (parsed.isSpecial || parsed.isMovie) continue;
    ((seasons[season] ??= {})[n] ??= []).add(c);
  }
  final issues = <EpisodeIssue>[];
  for (final season in seasons.keys.toList()..sort()) {
    final numbers = seasons[season]!;
    int? previous;
    for (final n in numbers.keys.toList()..sort()) {
      if (previous != null && n > previous + 1) {
        issues.add(
          EpisodeIssue(season, previous + 1, n - 1, [
            numbers[previous]!.first,
            numbers[n]!.first,
          ]),
        );
      }
      if (numbers[n]!.length > 1) {
        issues.add(EpisodeIssue(season, n, n, numbers[n]!));
      }
      previous = n;
    }
  }
  return issues;
}

typedef EpisodeReport = ({
  MediaItemWithProgress entry,
  List<MediaChapter> chapters,
  List<EpisodeIssue> issues,
});
final episodeReviewProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(mediaPreferencesProvider).watch('episode.review.'),
);
final episodeIssuesProvider = Provider.autoDispose
    .family<List<EpisodeIssue>, List<MediaChapter>>(
      (ref, chapters) => checkEpisodes(chapters),
    );
final episodeReportProvider = FutureProvider.autoDispose
    .family<List<EpisodeReport>, String?>((ref, id) async {
      final library = ref.watch(mediaLibraryRepositoryProvider);
      final entries = id == null
          ? await library.getAllActiveItems(type: MediaType.video)
          : [?await library.getItemByUuid(id)];
      final series = entries.where(
        (e) =>
            e.item.subType == MediaSubType.videoCollection &&
            e.item.videoSeriesRole != VideoSeriesRole.movie,
      );
      final result = <EpisodeReport>[];
      if (!ref.mounted || series.isEmpty) return result;
      final byId = <String, List<MediaChapter>>{};
      final all = await library.getChaptersForItems([
        for (final e in series) e.item.uuid,
      ]);
      for (final chapter in all) {
        (byId[chapter.mediaItemUuid] ??= []).add(chapter);
      }
      for (final entry in series) {
        if (!ref.mounted) break;
        final chapters = byId[entry.item.uuid] ?? const <MediaChapter>[];
        final issues = checkEpisodes(chapters);
        if (issues.isNotEmpty) {
          result.add((entry: entry, chapters: chapters, issues: issues));
        }
      }
      return result;
    });
