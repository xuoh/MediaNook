import 'dart:typed_data';

import '../entities/online_source_entities.dart';

/// Abstracts HTTP fetching and rule execution for user-configured custom JSON
/// rule online sources so `dart:io` stays strictly isolated inside `lib/data/`.
abstract interface class OnlineSourceService {
  /// Searches [source] for [query] (1-based [page]) using `source.searchUrl`
  /// and `source.searchRule`.
  Future<List<OnlineSearchResult>> search({
    required OnlineRuleSource source,
    required String query,
    int page = 1,
    String? httpProxy,
  });

  /// Loads discovery/featured items from `source.exploreUrl`.
  Future<List<OnlineSearchResult>> explore({
    required OnlineRuleSource source,
    int page = 1,
    String? httpProxy,
    String? exploreUrl,
  });

  /// Fetches the detail page (and optional separate TOC URL) for [item] and
  /// extracts enriched metadata + ordered chapters/episodes/tracks.
  Future<OnlineWorkDetail> fetchDetailAndToc({
    required OnlineRuleSource source,
    required OnlineSearchResult item,
    String? httpProxy,
  });

  /// Fetches and cleans book prose paragraphs for an online book [chapter].
  Future<OnlineBookChapterContent> fetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  });

  /// Fetches ordered page image URLs + headers for an online comic [chapter].
  Future<OnlineComicChapterPages> fetchComicPages({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  });

  /// Resolves a playable video or audio stream URL (+ headers / optional
  /// subtitle, lyrics, danmaku URLs) for an online video/audio [chapter].
  Future<OnlineResolvedStream> resolveStream({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  });

  /// Initializes an LX Music `.js` custom source in the isolated QuickJS
  /// sandbox and returns its declared platform capabilities and qualities.
  Future<LxMusicScriptInfo> inspectLxMusicSource({
    required OnlineRuleSource source,
    String? httpProxy,
  });

  /// Resolves a direct audio stream URL (and optional synced lyrics) via an
  /// LX Music `.js` custom source (`EVENT_NAMES.request` / `musicUrl`).
  Future<OnlineResolvedStream> resolveWithLxMusic({
    required OnlineRuleSource source,
    required String platformHint,
    required Map<String, dynamic> musicInfo,
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    String? httpProxy,
  });

  /// Downloads raw image bytes (for covers or comic pages requiring custom
  /// `Referer` / `User-Agent` / proxy headers).
  Future<Uint8List?> fetchImageBytes({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  });

  /// Downloads plain text from [url] (e.g. online `.lrc` lyrics or subtitle
  /// payload) with automatic CJK encoding detection.
  Future<String?> fetchText({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  });

  /// Fetches a remote JSON rule pack URL and parses all valid [OnlineRuleSource]
  /// definitions inside it.
  Future<List<OnlineRuleSource>> fetchSourcesFromUrl({
    required String url,
    String? httpProxy,
  });

  /// Runs an end-to-end live test (search -> detail/toc -> first chapter
  /// content/images/stream) and returns a human-readable diagnostic report.
  Future<OnlineRuleTestReport> testSource({
    required OnlineRuleSource source,
    required String keyword,
    String? httpProxy,
  });

  /// Performs an on-demand playback spot-check for a video source using the
  /// same HTTP proxy, headers, and HLS/range fetch behavior as playback:
  /// list -> detail/TOC -> up to 2 routes -> manifest & first segment (or a
  /// small byte-range prefix read for direct MP4/FLV/MKV).
  Future<OnlineVideoPlaybackProbeReport> probeVideoPlayback({
    required OnlineRuleSource source,
    String? httpProxy,
  });
}
