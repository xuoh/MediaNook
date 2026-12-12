import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/media_preferences.dart';
import '../providers/app_providers.dart';

enum HealthEvent { request, playback, probe }

class SourceHealth {
  const SourceHealth(this.hits, this.count, this.latencyMs);
  final int hits, count;
  final int? latencyMs;
  int? get percent => count == 0 ? null : (hits * 100 / count).round();

  factory SourceHealth.from(Object? samples) {
    var count = 0, hits = 0, sum = 0, timed = 0;
    if (samples is List) {
      for (final row in samples) {
        if (row is! List ||
            row.length < 2 ||
            row[0] is! int ||
            row[1] is! int) {
          continue;
        }
        count++;
        if (row[0] == 1) hits++;
        final ms = row[1] as int;
        if (ms >= 0) {
          sum += ms;
          timed++;
        }
      }
    }
    return SourceHealth(hits, count, timed == 0 ? null : (sum / timed).round());
  }
}

const _prefix = 'source.health.';
final sourceHealthProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(mediaPreferencesProvider).watch(_prefix),
);
String healthKey(String id, HealthEvent event) => '${event.name}.$id';

class HealthRecorder {
  HealthRecorder(this.store);
  final MediaPreferences store;
  void record(String sourceUuid, HealthEvent event, bool ok, [int? latencyMs]) {
    if (sourceUuid.isEmpty) return;
    final key = '$_prefix${healthKey(sourceUuid, event)}';
    unawaited(
      store
          .append(key, [ok ? 1 : 0, latencyMs ?? -1])
          .catchError((Object _) {}),
    );
  }
}

final healthRecorderProvider = Provider(
  (ref) => HealthRecorder(ref.watch(mediaPreferencesProvider)),
);

/// Count one remote start per attempt. Resolving a URL alone isn't playback.
class PlaybackObservation {
  String? _id;
  bool _opening = false;
  void begin(String? id) {
    _id = id;
    _opening = false;
  }

  void opening() {
    _opening = true;
  }

  void position(Duration pos, HealthRecorder Function() recorder) {
    if (_id != null && _opening && pos > Duration.zero) finish(true, recorder);
  }

  void finish(bool ok, HealthRecorder Function() recorder) {
    final id = _id;
    _id = null;
    if (id != null && id.isNotEmpty) {
      recorder().record(id, HealthEvent.playback, ok);
    }
  }
}
