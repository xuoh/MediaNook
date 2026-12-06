import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';

enum AnnualReportRangeKind { year, last30Days, allTime }

class AnnualReportQuery {
  const AnnualReportQuery({
    this.kind = AnnualReportRangeKind.year,
    required this.year,
  });

  final AnnualReportRangeKind kind;
  final int year;

  @override
  bool operator ==(Object other) =>
      other is AnnualReportQuery && other.kind == kind && other.year == year;

  @override
  int get hashCode => Object.hash(kind, year);
}

class AnnualReportSummary {
  const AnnualReportSummary({
    required this.query,
    required this.totalWorks,
    required this.completedWorks,
    required this.inProgressWorks,
    required this.ratedWorksCount,
    required this.averageUserRating,
    required this.totalDurationSec,
    required this.totalUnitsCompleted,
    required this.totalCharactersRead,
    required this.countByType,
    required this.completedByType,
    required this.durationSecByType,
    required this.dailyHeatmapSec,
    required this.activeDaysCount,
    required this.currentStreakDays,
    required this.longestStreakDays,
    required this.topAuthors,
    required this.topTags,
    required this.recentlyCompleted,
    required this.availableYears,
  });

  final AnnualReportQuery query;
  final int totalWorks;
  final int completedWorks;
  final int inProgressWorks;
  final int ratedWorksCount;
  final double averageUserRating;
  final int totalDurationSec;
  final int totalUnitsCompleted;
  final int totalCharactersRead;
  final Map<MediaType, int> countByType;
  final Map<MediaType, int> completedByType;
  final Map<MediaType, int> durationSecByType;
  final Map<String, int> dailyHeatmapSec;
  final int activeDaysCount;
  final int currentStreakDays;
  final int longestStreakDays;
  final List<({String name, int count})> topAuthors;
  final List<({String name, int count})> topTags;
  final List<MediaItemWithProgress> recentlyCompleted;
  final List<int> availableYears;

  double get totalHours => totalDurationSec / 3600.0;

  double get completionRate =>
      totalWorks > 0 ? (completedWorks / totalWorks).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toSummaryMap() => {
        'range': query.kind.name,
        'year': query.year,
        'totalWorks': totalWorks,
        'completedWorks': completedWorks,
        'inProgressWorks': inProgressWorks,
        'totalHours': double.parse(totalHours.toStringAsFixed(1)),
        'activeDays': activeDaysCount,
        'currentStreakDays': currentStreakDays,
        'longestStreakDays': longestStreakDays,
        'averageUserRating': double.parse(averageUserRating.toStringAsFixed(2)),
        'countByType': {
          for (final e in countByType.entries) e.key.value: e.value,
        },
        'completedByType': {
          for (final e in completedByType.entries) e.key.value: e.value,
        },
        'topAuthors': [
          for (final a in topAuthors) {'name': a.name, 'count': a.count},
        ],
        'topTags': [
          for (final t in topTags) {'name': t.name, 'count': t.count},
        ],
      };
}

/// Pure Dart computation of the Annual / Global Media & Reading Report,
/// combining local library items, progress, shelf statuses, tags, and
/// daily [ReadingActivityEntry] records.
AnnualReportSummary computeAnnualReportSummary({
  required AnnualReportQuery query,
  required List<MediaItemWithProgress> items,
  required List<ReadingActivityEntry> activityLogs,
  DateTime? nowOverride,
}) {
  final now = (nowOverride ?? DateTime.now()).toLocal();
  final today = DateTime(now.year, now.month, now.day);
  final cutoff30 = today.subtract(const Duration(days: 29));

  bool dateInRange(DateTime dt) {
    final local = dt.toLocal();
    return switch (query.kind) {
      AnnualReportRangeKind.allTime => true,
      AnnualReportRangeKind.year => local.year == query.year,
      AnnualReportRangeKind.last30Days => !local.isBefore(cutoff30),
    };
  }

  DateTime? parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  final years = <int>{now.year};
  for (final log in activityLogs) {
    final dt = parseDateKey(log.dateKey);
    if (dt != null) years.add(dt.year);
  }
  for (final entry in items) {
    final touched = entry.progress?.lastReadAt ?? entry.item.lastOpenedAt;
    if (touched != null) years.add(touched.toLocal().year);
    years.add(entry.item.createdAt.toLocal().year);
  }
  final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));

  final countByType = {for (final t in MediaType.values) t: 0};
  final completedByType = {for (final t in MediaType.values) t: 0};
  final durationSecByType = {for (final t in MediaType.values) t: 0};
  final authorCounts = <String, int>{};
  final tagCounts = <String, int>{};
  final completedList = <MediaItemWithProgress>[];

  var completedWorks = 0;
  var inProgressWorks = 0;
  var ratedSum = 0;
  var ratedCount = 0;

  for (final entry in items) {
    final item = entry.item;
    countByType[item.mediaType] = (countByType[item.mediaType] ?? 0) + 1;
    final status = resolveEffectiveShelfStatus(entry);
    final activityDt = entry.progress?.lastReadAt ??
        item.lastOpenedAt ??
        item.updatedAt;
    final inWindow = dateInRange(activityDt);

    if (status == ShelfStatus.completed && inWindow) {
      completedWorks++;
      completedByType[item.mediaType] =
          (completedByType[item.mediaType] ?? 0) + 1;
      completedList.add(entry);
    } else if (status == ShelfStatus.reading && inWindow) {
      inProgressWorks++;
    }

    if (item.userRating > 0) {
      ratedSum += item.userRating;
      ratedCount++;
    }

    final rawAuthor = item.author?.trim() ?? '';
    if (rawAuthor.isNotEmpty) {
      for (final part in rawAuthor.split(RegExp(r'\s*[/、,;，；]\s*'))) {
        final clean = part.trim();
        if (clean.isNotEmpty) {
          authorCounts[clean] = (authorCounts[clean] ?? 0) + 1;
        }
      }
    }
    for (final tag in item.tags) {
      final clean = tag.trim();
      if (clean.isNotEmpty) {
        tagCounts[clean] = (tagCounts[clean] ?? 0) + 1;
      }
    }
  }

  completedList.sort((a, b) {
    final ta = a.progress?.lastReadAt ?? a.item.updatedAt;
    final tb = b.progress?.lastReadAt ?? b.item.updatedAt;
    return tb.compareTo(ta);
  });

  final dailyHeatmapSec = <String, int>{};
  var totalDurationSec = 0;
  var totalUnits = 0;
  var totalChars = 0;

  for (final log in activityLogs) {
    final dt = parseDateKey(log.dateKey);
    if (dt == null || !dateInRange(dt)) continue;
    final sec = log.durationSec > 0 ? log.durationSec : (log.unitsCompleted * 45);
    totalDurationSec += sec;
    totalUnits += log.unitsCompleted;
    totalChars += log.charactersRead;
    durationSecByType[log.mediaType] =
        (durationSecByType[log.mediaType] ?? 0) + sec;
    dailyHeatmapSec[log.dateKey] = (dailyHeatmapSec[log.dateKey] ?? 0) + sec;
  }

  // Synthesize baseline daily heatmap markers from historical reading_progress
  // timestamps if activity logs for those days don't exist yet.
  for (final entry in items) {
    final readAt = entry.progress?.lastReadAt ?? entry.item.lastOpenedAt;
    if (readAt == null || !dateInRange(readAt)) continue;
    final key = formatActivityDateKey(readAt);
    if (!dailyHeatmapSec.containsKey(key)) {
      const baselineSec = 300;
      dailyHeatmapSec[key] = baselineSec;
      totalDurationSec += baselineSec;
      durationSecByType[entry.item.mediaType] =
          (durationSecByType[entry.item.mediaType] ?? 0) + baselineSec;
    }
  }

  // Compute active days, longest streak, and current streak.
  final activeDates = dailyHeatmapSec.entries
      .where((e) => e.value > 0)
      .map((e) => parseDateKey(e.key))
      .whereType<DateTime>()
      .toSet()
      .toList()
    ..sort();

  var longestStreak = 0;
  var runningStreak = 0;
  DateTime? prevDate;
  for (final d in activeDates) {
    if (prevDate != null && d.difference(prevDate).inDays == 1) {
      runningStreak++;
    } else {
      runningStreak = 1;
    }
    if (runningStreak > longestStreak) longestStreak = runningStreak;
    prevDate = d;
  }

  var currentStreak = 0;
  final activeSet = {for (final d in activeDates) formatActivityDateKey(d)};
  var cursor = today;
  if (!activeSet.contains(formatActivityDateKey(cursor))) {
    cursor = today.subtract(const Duration(days: 1));
  }
  while (activeSet.contains(formatActivityDateKey(cursor))) {
    currentStreak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  final topAuthors = [
    for (final e in authorCounts.entries) (name: e.key, count: e.value),
  ]..sort((a, b) => b.count.compareTo(a.count));

  final topTags = [
    for (final e in tagCounts.entries) (name: e.key, count: e.value),
  ]..sort((a, b) => b.count.compareTo(a.count));

  return AnnualReportSummary(
    query: query,
    totalWorks: items.length,
    completedWorks: completedWorks,
    inProgressWorks: inProgressWorks,
    ratedWorksCount: ratedCount,
    averageUserRating: ratedCount > 0 ? ratedSum / ratedCount : 0.0,
    totalDurationSec: totalDurationSec,
    totalUnitsCompleted: totalUnits,
    totalCharactersRead: totalChars,
    countByType: countByType,
    completedByType: completedByType,
    durationSecByType: durationSecByType,
    dailyHeatmapSec: dailyHeatmapSec,
    activeDaysCount: activeDates.length,
    currentStreakDays: currentStreak,
    longestStreakDays: longestStreak,
    topAuthors: topAuthors.take(6).toList(),
    topTags: topTags.take(8).toList(),
    recentlyCompleted: completedList.take(6).toList(),
    availableYears: sortedYears,
  );
}

class AiAnnualCommentaryNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setCommentary(String? value) {
    state = (value != null && value.trim().isNotEmpty) ? value.trim() : null;
  }
}

/// Optional personalized annual commentary written by the V5.0 AI Assistant.
final aiAnnualCommentaryProvider =
    NotifierProvider<AiAnnualCommentaryNotifier, String?>(
  AiAnnualCommentaryNotifier.new,
);

final annualReportProvider =
    FutureProvider.family<AnnualReportSummary, AnnualReportQuery>(
  (ref, query) async {
    final items =
        await ref.watch(mediaLibraryRepositoryProvider).getAllActiveItems();
    final logs = await ref
        .watch(libraryOrganizationRepositoryProvider)
        .getActivityLogs();
    return computeAnnualReportSummary(
      query: query,
      items: items,
      activityLogs: logs,
    );
  },
);
