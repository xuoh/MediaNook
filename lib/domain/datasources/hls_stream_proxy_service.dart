/// Summary of spliced `#EXT-X-DISCONTINUITY` ad segments filtered out of an
/// HLS `.m3u8` playlist by [HlsStreamProxyService].
class HlsAdFilterStats {
  const HlsAdFilterStats({
    this.removedBlocks = 0,
    this.removedSegments = 0,
    this.removedDurationSec = 0.0,
  });

  final int removedBlocks;
  final int removedSegments;
  final double removedDurationSec;

  bool get hasRemovedAds => removedSegments > 0;
}

/// Abstraction for a local loopback HLS (`.m3u8`) proxy and stream sanitizer.
///
/// Concrete `dart:io` server implementation is isolated inside `lib/data/`
/// (`LocalHlsProxyServer`) so `lib/presentation/` stays strictly platform-clean.
abstract interface class HlsStreamProxyService {
  /// Returns true when [url] points to an HLS `.m3u8` playlist (including
  /// query-string tokens or common MacCMS HLS path conventions).
  bool isHlsUrl(String url);

  /// Registers [upstreamUrl] with optional HTTP [headers] and proxy settings,
  /// returning a local loopback `.m3u8` URL (`http://127.0.0.1:<port>/...`)
  /// suitable for `libmpv` playback with automatic header injection, TLS/proxy
  /// handling, relative-URI resolution, optional `#EXT-X-DISCONTINUITY` ad
  /// filtering, and fake-image MPEG-TS header stripping.
  Future<String> registerHlsStream({
    required String upstreamUrl,
    Map<String, String> headers = const {},
    String? manualProxy,
    bool followSystemProxy = true,
    bool filterAds = true,
  });

  /// Resolves an HTTP proxy URL (`http://host:port`) for direct non-HLS media
  /// streams played by `libmpv`, or `null` when direct connection should be used.
  String? resolveDirectProxyUrl({
    required String targetUrl,
    String? manualProxy,
    bool followSystemProxy = true,
  });

  /// Returns the latest upstream diagnostic error recorded for a local proxy
  /// URL (e.g. TLS failure, HTTP 403/404/444 firewall block, or timeout), or
  /// `null` if none was recorded.
  String? getLastErrorForProxyUrl(String proxyUrl);

  /// Returns the ad-filtering summary recorded for a proxied HLS session, or
  /// `null` if none was recorded yet.
  HlsAdFilterStats? getAdFilterStatsForProxyUrl(String proxyUrl);

  /// Shuts down the loopback proxy server and releases all sockets.
  Future<void> dispose();
}
