import '../entities/video_player_entities.dart';

/// Abstracts local & online danmaku loading so `dart:io` and HTTP clients stay
/// strictly inside `lib/data/`.
abstract interface class DanmakuService {
  /// Loads comments from a local `.xml`, `.ass`, or `.json` danmaku file.
  Future<List<DanmakuComment>> loadLocalDanmakuFile(String nativeFilePath);

  /// Searches the video's folder for an automatic sidecar danmaku file
  /// (`<stem>.xml`, `<stem>.danmaku.xml`, `<stem>.danmaku.json`).
  Future<({String fileName, List<DanmakuComment> comments})?>
      findAutoSidecarDanmaku(String nativeVideoPath);

  /// Queries enabled custom danmaku sources by keyword to find matching episodes.
  Future<List<DanmakuMatchCandidate>> searchEpisodes({
    required String query,
    required List<DanmakuSourceConfig> sources,
    String? httpProxy,
  });

  /// Attempts automatic episode matching (filename + file size + DandanPlay
  /// 16MB MD5 hash when supported) across enabled custom danmaku sources.
  ///
  /// When [allowSearchFallback] is `false`, only authoritative direct-match
  /// endpoints (such as DandanPlay `POST /api/v2/match`) are queried so silent
  /// background auto-matching never guesses from broad search lists.
  Future<List<DanmakuMatchCandidate>> matchVideoFile({
    required String nativeVideoPath,
    required String fallbackTitle,
    required List<DanmakuSourceConfig> sources,
    String? httpProxy,
    bool allowSearchFallback = true,
  });

  /// Fetches danmaku comments for a matched episode candidate from its source.
  Future<List<DanmakuComment>> fetchComments({
    required DanmakuMatchCandidate candidate,
    required DanmakuSourceConfig source,
    String? httpProxy,
  });

  /// Fetches and parses danmaku directly from an arbitrary XML/ASS/JSON URL.
  Future<List<DanmakuComment>> fetchDirectUrl({
    required String url,
    Map<String, String> headers = const {},
    String? httpProxy,
  });
}

/// A private directory of fonts for one player. Empty means system fonts only.
abstract interface class SubtitleFontSession {
  Future<String> prepare({String? videoPath, String? subtitlePath});
  Future<void> dispose();
}

/// Abstracts local sidecar subtitle discovery, encoding-safe reading, and
/// online subtitle searching/downloading (`dart:io` isolated in `lib/data/`).
abstract interface class SubtitleService {
  SubtitleFontSession createFontSession();

  /// Discovers `.srt`, `.ass`, `.ssa`, `.vtt`, and `.sub` files beside
  /// [nativeVideoPath] (and inside `Subs/` / `Subtitles/` subfolders).
  Future<List<LocalSubtitleFile>> discoverLocalSubtitles(
    String nativeVideoPath,
  );

  /// Reads a local subtitle file into UTF-8 text with automatic CJK encoding
  /// detection (UTF-8 / UTF-16 / GBK / GB18030 / Big5 / Shift-JIS).
  Future<String?> readLocalSubtitleText(String nativeSubtitlePath);

  /// Searches configured online subtitle providers (OpenSubtitles REST API v1
  /// and/or user-configured custom subtitle API endpoint).
  Future<List<OnlineSubtitleCandidate>> searchOnlineSubtitles({
    required String query,
    String? language,
    required VideoPlayerSettings playerSettings,
    String? httpProxy,
  });

  /// Downloads the selected online subtitle candidate into UTF-8 text.
  Future<DownloadedSubtitlePayload?> downloadOnlineSubtitle({
    required OnlineSubtitleCandidate candidate,
    required VideoPlayerSettings playerSettings,
    String? httpProxy,
  });

  /// Saves downloaded subtitle text beside the video file without ever
  /// overwriting an existing file (appends numeric suffix on collision).
  Future<String> saveSubtitleBesideVideo({
    required String nativeVideoPath,
    required String fileName,
    required String content,
  });
}
