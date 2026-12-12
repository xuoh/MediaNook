import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_reading_progress.dart';
import '../providers/app_providers.dart';

final dismissedContinueProvider = StreamProvider(
  (ref) => ref.watch(continueHistoryProvider).watch(),
);

class PlaybackClock {
  const PlaybackClock(this.position, this.duration);
  final int position;
  final int duration;

  factory PlaybackClock.fromLocator(String? raw) {
    try {
      final map = jsonDecode(raw ?? '{}') as Map;
      return PlaybackClock(
        (map['positionMs'] as num?)?.toInt() ?? 0,
        (map['durationMs'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const PlaybackClock(0, 0);
    }
  }

  // Use the player's end-of-episode threshold.
  bool get finished => duration > 0 && position > duration * .95;
}

bool localContinueVisible(
  MediaItemWithProgress entry,
  Map<String, int> dismissed,
) {
  final p = entry.progress;
  final item = entry.item;
  final activity = p?.lastReadAt ?? item.lastOpenedAt;
  if (activity == null ||
      (dismissed['local.${item.uuid}'] ?? -1) >=
          activity.millisecondsSinceEpoch) {
    return false;
  }
  if (item.mediaType == MediaType.video && p != null) {
    if (item.shelfStatus == ShelfStatus.completed &&
        (dismissed['completed.${item.uuid}'] ?? -1) >=
            p.lastReadAt.millisecondsSinceEpoch) {
      return false;
    }
    final clock = PlaybackClock.fromLocator(p.locatorJson);
    if (clock.finished) {
      return item.subType == MediaSubType.videoCollection &&
          p.pageIndex + 1 <
              (item.unitCount > 0 ? item.unitCount : p.totalPages);
    }
    // Rewatching leaves the library's completed status intact. A deliberate
    // status change after the checkpoint still takes precedence.
    if (clock.position > 0 && clock.duration > 0 && p.progressRatio < 1) {
      return true;
    }
  }
  return item.shelfStatus != ShelfStatus.completed &&
      (p?.progressRatio ?? 0) < 1;
}

bool onlineContinueVisible(
  OnlineReadingProgress p,
  Map<String, int> dismissed,
) {
  if ((dismissed['online.${p.uuid}'] ?? -1) >=
      p.lastReadAt.millisecondsSinceEpoch) {
    return false;
  }
  if (p.mediaType == MediaType.video &&
      PlaybackClock(p.positionMs, p.durationMs).finished) {
    return p.chapterIndex + 1 < p.totalPages;
  }
  return p.progressRatio < 1;
}
