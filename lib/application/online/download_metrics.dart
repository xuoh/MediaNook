import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_reading_progress.dart';
import '../../domain/entities/online_source_entities.dart';
import '../providers/app_providers.dart';

String cacheAheadKey(OnlineWorkDetail detail) =>
    'download.ahead.${sha256.convert(utf8.encode(jsonEncode([detail.source.uuid, detail.detailUrl])))}';

final cacheAheadProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, key) => ref
      .watch(mediaPreferencesProvider)
      .watch(key)
      .map((values) => values[''] is int ? values[''] as int : 0),
);

List<OnlineChapter> cacheAheadSelection(
  OnlineWorkDetail detail,
  int index,
  int count,
) {
  if (detail.isOffline ||
      !detail.source.enabled ||
      index < 0 ||
      index >= detail.chapters.length ||
      count <= 0) {
    return const [];
  }
  return detail.chapters.skip(index + 1).take(math.min(count, 5)).toList();
}

bool finishedDownload(DownloadTask task, OnlineReadingProgress? progress) {
  if (task.status != DownloadStatus.completed ||
      progress == null ||
      progress.isDeleted ||
      progress.sourceUuid != task.sourceUuid ||
      progress.workKey != task.detailUrl ||
      progress.mediaType != task.mediaType ||
      task.totalChapters == null ||
      task.totalChapters! <= 0 ||
      progress.chapterIndex != task.totalChapters! - 1 ||
      (task.mediaType != MediaType.comic &&
          progress.totalPages > task.totalChapters!) ||
      !task.chapters.any(
        (c) => c.index == progress.chapterIndex && c.url == progress.chapterKey,
      )) {
    return false;
  }
  if (task.mediaType == MediaType.audio || task.mediaType == MediaType.video) {
    return progress.durationMs > 0 &&
        progress.positionMs >= progress.durationMs * .98;
  }
  return task.mediaType == MediaType.comic
      ? progress.totalPages > 0 && progress.pageIndex >= progress.totalPages - 1
      : progress.scrollFraction >= .98;
}

/// Store categories only. Exception strings can include signed URLs and headers.
String downloadFailure(Object error) {
  final s = error.toString().toLowerCase();
  if (error is TimeoutException ||
      s.contains('timed out') ||
      s.contains('timeout')) {
    return 'timeout';
  }
  final status = RegExp(
    r'(?:http(?: status(?: error)?)?|status code)\D{0,6}([45]\d\d)\b',
  ).firstMatch(s);
  if (status != null) return status.group(1)!;
  if (s.contains('no space') ||
      s.contains('disk full') ||
      s.contains('filesystemexception') ||
      s.contains('access denied')) {
    return 'disk';
  }
  if (error is FormatException ||
      s.contains('empty') ||
      s.contains('invalid') ||
      s.contains('no stream') ||
      s.contains('zero media segments')) {
    return 'invalid';
  }
  if (s.contains('socket') ||
      s.contains('connection') ||
      s.contains('network') ||
      s.contains('handshake')) {
    return 'network';
  }
  return 'unknown';
}

class DownloadMeter {
  final _time = Stopwatch();
  int bytes = 0, _lastUpdate = 0;
  final _lengths = <String, int>{};
  int completed = 0;
  int planned = 0;
  double _partial = 0;
  // Comics and HLS have one chapter in flight at a time. Use page/part
  // counts only when the total transfer size is unknown.
  void parts(int done, int total) {
    _partial = total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
  }

  void start() => _time.start();
  void add(String url, int delta, int total) {
    if (delta > 0) bytes += delta;
    if (total > 0) _lengths[url] = total;
  }

  int get bytesPerSecond => _time.elapsedMilliseconds < 250
      ? 0
      : (bytes * 1000 / _time.elapsedMilliseconds).round();
  int? get secondsLeft {
    final rate = bytesPerSecond;
    if (rate > 0 && _lengths.length == planned && planned > 0) {
      final expected = _lengths.values.fold<int>(0, (a, b) => a + b);
      if (expected > bytes) return ((expected - bytes) / rate).ceil();
    }
    final processed = completed + _partial;
    if (processed > 0 && planned > processed) {
      return (_time.elapsedMilliseconds *
              (planned - processed) /
              processed /
              1000)
          .ceil();
    }
    return null;
  }

  bool shouldPublish() {
    if (_time.elapsedMilliseconds - _lastUpdate < 350) return false;
    _lastUpdate = _time.elapsedMilliseconds;
    return true;
  }
}
