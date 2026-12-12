import 'media_enums.dart';

/// Assignments use source-relative file paths and never rename files.
class VideoAssignment {
  const VideoAssignment({
    required this.owner,
    required this.series,
    required this.role,
    required this.title,
    this.season,
    this.episode,
    this.single = false,
  });

  final String owner;
  final String series;
  final VideoSeriesRole role;
  final String title;
  final int? season;
  final int? episode;
  final bool single;

  Map<String, dynamic> toJson() => {
    'owner': owner,
    'series': series,
    'role': role.name,
    'title': title,
    'season': season,
    'episode': episode,
    'single': single,
  };

  factory VideoAssignment.fromJson(Map<String, dynamic> json) =>
      VideoAssignment(
        owner: json['owner'] as String,
        series: json['series'] as String,
        role: VideoSeriesRole.values.byName(json['role'] as String),
        title: json['title'] as String,
        season: json['season'] as int?,
        episode: json['episode'] as int?,
        single: json['single'] == true,
      );
}

class VideoGroupingChange {
  const VideoGroupingChange({
    required this.assignments,
    required this.series,
    this.reset = false,
    this.lock = true,
  });
  final Map<String, VideoAssignment> assignments;
  final String series;
  final bool reset;
  final bool lock;
}
