import 'media_enums.dart';
import 'online_source_entities.dart';

/// Durable selection only. Source rules, credentials and resolved stream
/// headers are fetched from the current source when the user resumes.
class DownloadTask {
  const DownloadTask({
    required this.sourceUuid,
    required this.detailUrl,
    required this.title,
    required this.mediaType,
    required this.chapters,
    required this.status,
    this.totalChapters,
    this.failures = const {},
  });
  final String sourceUuid;
  final String detailUrl;
  final String title;
  final MediaType mediaType;
  final List<OnlineChapter> chapters;
  final DownloadStatus status;
  final int? totalChapters;
  final Map<String, String> failures;

  String get key => '$sourceUuid::$detailUrl';

  DownloadTask withStatus(
    DownloadStatus status, {
    Map<String, String>? errors,
  }) => DownloadTask(
    sourceUuid: sourceUuid,
    detailUrl: detailUrl,
    title: title,
    mediaType: mediaType,
    chapters: chapters,
    status: status,
    failures: errors ?? failures,
    totalChapters: totalChapters,
  );

  OnlineWorkDetail detail(OnlineRuleSource source) => OnlineWorkDetail(
    source: source,
    title: title,
    detailUrl: detailUrl,
    chapters: chapters,
  );

  Map<String, dynamic> toJson() => {
    'sourceUuid': sourceUuid,
    'detailUrl': detailUrl,
    'title': title,
    'mediaType': mediaType.value,
    'status': status.name,
    if (totalChapters != null) 'totalChapters': totalChapters,
    if (failures.isNotEmpty) 'failures': failures,
    'chapters': [
      for (final c in chapters)
        {'url': c.url, 'index': c.index, 'title': c.title},
    ],
  };
  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    sourceUuid: json['sourceUuid'] as String,
    detailUrl: json['detailUrl'] as String,
    title: json['title'] as String,
    mediaType: MediaType.fromValue(json['mediaType'] as String),
    totalChapters: json['totalChapters'] as int?,
    status: DownloadStatus.values.byName(json['status'] as String),
    failures: (json['failures'] as Map?)?.cast<String, String>() ?? const {},
    chapters: [
      for (final c in json['chapters'] as List)
        OnlineChapter(
          index: c['index'] as int,
          title: c['title'] as String,
          url: c['url'] as String,
        ),
    ],
  );
}

enum DownloadStatus { active, paused, failed, completed, stopped }
