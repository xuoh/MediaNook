import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../../domain/datasources/hls_stream_proxy_service.dart';
import 'windows_proxy_resolver.dart';

class _HlsStreamSession {
  _HlsStreamSession({
    required this.upstreamUrl,
    required this.headers,
    required this.manualProxy,
    required this.followSystemProxy,
    required this.filterAds,
  });

  final String upstreamUrl;
  final Map<String, String> headers;
  final String? manualProxy;
  final bool followSystemProxy;
  final bool filterAds;
  HttpClient? client;
  String? lastError;
  HlsAdFilterStats? adFilterStats;

  HttpClient ensureClient() {
    final existing = client;
    if (existing != null) return existing;
    final c = HttpClient()
      ..connectionTimeout = LocalHlsProxyServer._timeout
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 6
      ..badCertificateCallback = (_, _, _) => true;
    WindowsProxyResolver.configureHttpClient(
      c,
      manualProxy: manualProxy,
      followSystemProxy: followSystemProxy,
    );
    client = c;
    return c;
  }

  void close() {
    client?.close(force: true);
    client = null;
  }
}

/// Local loopback (`127.0.0.1`) HLS `.m3u8` proxy & segment sanitizer powering
/// TVBox / MacCMS and online video playback in `libmpv`.
///
/// Solves the most common real-world `.m3u8` desktop playback failures:
/// - CDNs rejecting `User-Agent: libmpv` or fabricated `Referer` (auto-retries
///   without `Referer` on HTTP 403)
/// - Windows system / manual HTTP proxy routing ignored by `libmpv`
/// - Self-signed / mismatched HTTPS certificates on third-party video CDNs
/// - Disguised MPEG-TS segments carrying prepended fake PNG / GIF / JPEG / BMP
///   headers before the true `0x47` 188-byte MPEG-TS sync stream
/// - `#EXT-X-BYTERANGE` fMP4 byte-range segment forwarding (`206` / `Range`)
/// - Nested variant playlists (`#EXT-X-STREAM-INF`), relative URIs across
///   redirects, `#EXT-X-KEY` AES-128 key URIs, and HTML-wrapped `.m3u8` links
class LocalHlsProxyServer implements HlsStreamProxyService {
  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';
  static const int _maxSessions = 24;
  static const int _maxRedirects = 6;
  static const int _probeBufferBytes = 8192;
  static const Duration _timeout = Duration(seconds: 20);

  HttpServer? _server;
  Future<HttpServer>? _starting;
  final String _token = _generateToken();
  int _nextSid = 1;
  final LinkedHashMap<String, _HlsStreamSession> _sessions =
      LinkedHashMap<String, _HlsStreamSession>();

  static String _generateToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static bool looksLikeHlsUrl(String url) {
    final low = url.trim().toLowerCase();
    if (!(low.startsWith('http://') || low.startsWith('https://'))) return false;
    final cleanPath = low.split('?').first.split('#').first;
    if (cleanPath.endsWith('.m3u8') || cleanPath.endsWith('.m3u')) return true;
    return low.contains('.m3u8?') ||
        low.contains('.m3u8&') ||
        low.contains('/m3u8/') ||
        low.contains('type=m3u8') ||
        low.contains('format=m3u8');
  }

  static bool looksLikeDirectAudioUrl(String url) {
    final low = url.trim().toLowerCase();
    if (!(low.startsWith('http://') || low.startsWith('https://'))) return false;
    final cleanPath = low.split('?').first.split('#').first;
    return cleanPath.endsWith('.mp3') ||
        cleanPath.endsWith('.m4a') ||
        cleanPath.endsWith('.m4b') ||
        cleanPath.endsWith('.aac') ||
        cleanPath.endsWith('.ogg') ||
        cleanPath.endsWith('.opus') ||
        cleanPath.endsWith('.flac') ||
        cleanPath.endsWith('.wav') ||
        cleanPath.endsWith('.wma');
  }

  /// Unwraps common `?url=https://...m3u8` / `?v=https://...mp4` / audio query
  /// wrappers used by web player routes.
  static String unwrapEmbeddedStreamParam(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return rawUrl.trim();
    for (final key in const ['url', 'v', 'src', 'play', 'link', 'audio']) {
      final candidate = uri.queryParameters[key]?.trim() ?? '';
      if (candidate.isEmpty) continue;
      final low = candidate.toLowerCase();
      if ((low.startsWith('http://') || low.startsWith('https://')) &&
          (looksLikeHlsUrl(candidate) ||
              looksLikeDirectAudioUrl(candidate) ||
              low.contains('.mp4') ||
              low.contains('.flv') ||
              low.contains('.mkv'))) {
        return candidate;
      }
    }
    return rawUrl.trim();
  }

  /// Extracts an embedded playable audio / audiobook URL (`.m4a`, `.mp3`,
  /// `.m4b`, `.aac`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m3u8`, `.mp4`, or
  /// `<audio src>` / custom Legado `sourceRegex`) from an HTML / JS page.
  static String? extractPlayableAudioUrlFromHtml(
    String html,
    String pageUrl, {
    String sourceRegex = '',
  }) {
    if (html.trim().isEmpty) return null;
    final normalized = html
        .replaceAll(r'\/', '/')
        .replaceAll('&amp;', '&');
    final base = Uri.tryParse(pageUrl);

    String? resolveCandidate(String raw) {
      var clean = raw.trim();
      if (clean.isEmpty) return null;
      if (clean.startsWith('//')) {
        clean = '${base?.scheme ?? 'https'}:$clean';
      }
      if (clean.startsWith('http://') || clean.startsWith('https://')) {
        return clean;
      }
      if (base != null) {
        final resolved = base.resolve(clean).toString();
        if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
          return resolved;
        }
      }
      return null;
    }

    // 1. User/source-declared Legado `sourceRegex` (highest priority).
    final customRe = sourceRegex.trim();
    if (customRe.isNotEmpty) {
      try {
        final re = RegExp(customRe, caseSensitive: false);
        final m = re.firstMatch(normalized);
        if (m != null) {
          final hit =
              (m.groupCount >= 1 ? m.group(1) : m.group(0))?.trim() ?? '';
          final resolved = resolveCandidate(hit);
          if (resolved != null) return resolved;
        }
      } catch (_) {}
    }

    // 2. HTML <audio src="..."> / <source src="..."> elements.
    final tagPattern = RegExp(
      r'''<(?:audio|source)\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    final tagMatch = tagPattern.firstMatch(normalized);
    if (tagMatch != null) {
      final resolved = resolveCandidate(tagMatch.group(1) ?? '');
      if (resolved != null) return resolved;
    }

    // 3. Direct or quoted media URLs in JS/JSON/HTML payloads.
    final patterns = <RegExp>[
      RegExp(
        r'''https?://[^\s"'<>\\]+?\.(?:m4a|mp3|m4b|aac|ogg|opus|flac|wav|m3u8|mp4)(?:\?[^\s"'<>\\]*)?''',
        caseSensitive: false,
      ),
      RegExp(
        r'''["']((?://|/|\.\.?/)[^"'<>\\]+?\.(?:m4a|mp3|m4b|aac|ogg|opus|flac|wav|m3u8|mp4)(?:\?[^"'<>\\]*)?)["']''',
        caseSensitive: false,
      ),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(normalized);
      if (m == null) continue;
      final hit = (m.groupCount >= 1 ? m.group(1) : m.group(0))?.trim() ?? '';
      final resolved = resolveCandidate(hit);
      if (resolved != null) return resolved;
    }
    return null;
  }

  /// Extracts an embedded `.m3u8` or `.mp4` playable media URL from an HTML /
  /// JavaScript player wrapper page returned by some MacCMS routes.
  static String? extractPlayableUrlFromHtml(String html, String pageUrl) {
    if (html.trim().isEmpty) return null;
    final normalized = html.replaceAll(r'\/', '/');
    final patterns = <RegExp>[
      RegExp(
        r'''https?://[^\s"'<>\\]+?\.m3u8(?:\?[^\s"'<>\\]*)?''',
        caseSensitive: false,
      ),
      RegExp(
        r'''["']((?:/|\.\.?/)[^"'<>\\]+?\.m3u8(?:\?[^"'<>\\]*)?)["']''',
        caseSensitive: false,
      ),
      RegExp(
        r'''https?://[^\s"'<>\\]+?\.mp4(?:\?[^\s"'<>\\]*)?''',
        caseSensitive: false,
      ),
    ];
    final base = Uri.tryParse(pageUrl);
    for (final re in patterns) {
      final m = re.firstMatch(normalized);
      if (m == null) continue;
      final raw = (m.groupCount >= 1 ? m.group(1) : m.group(0))?.trim() ?? '';
      if (raw.isEmpty) continue;
      if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
      if (base != null) {
        final resolved = base.resolve(raw).toString();
        if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
          return resolved;
        }
      }
    }
    return null;
  }

  /// Scans the leading bytes of a media segment for a true 188-byte MPEG-TS
  /// packet sync stream (`0x47` every 188 bytes).
  ///
  /// Returns `0` when [bytes] already starts cleanly (standard TS, fMP4, or
  /// non-padded payload), or a positive byte offset `i > 0` when fake image
  /// headers (PNG / GIF / JPEG / BMP / WebP) or garbage padding precede the
  /// MPEG-TS stream and must be stripped for `libmpv` / FFmpeg.
  static int findMpegTsSyncOffset(Uint8List bytes) {
    if (bytes.length < 377) return 0;
    if (bytes[0] == 0x47 && bytes[188] == 0x47) {
      if (bytes.length < 565 || bytes[376] == 0x47) return 0;
    }
    if (bytes.length >= 8) {
      final box = String.fromCharCodes(bytes.sublist(4, 8));
      if (box == 'ftyp' || box == 'styp' || box == 'moof' || box == 'sidx') {
        return 0;
      }
    }

    final maxScan = min(bytes.length - 377, 4096);
    final needThreePackets = bytes.length >= 565;
    for (var i = 1; i <= maxScan; i++) {
      if (bytes[i] != 0x47) continue;
      if (bytes[i + 188] != 0x47) continue;
      if (needThreePackets && i + 376 < bytes.length && bytes[i + 376] != 0x47) {
        continue;
      }
      return i;
    }
    return 0;
  }

  static final RegExp _extInfDurationRe = RegExp(
    r'^#EXTINF:\s*([0-9]+(?:\.[0-9]+)?)',
    caseSensitive: false,
  );
  static final RegExp _adPathKeywordRe = RegExp(
    r'(?:^|[/._-])(ad|ads|adv|advert|guanggao|promo|sponsor|commercial)(?:[/._-]|$)',
    caseSensitive: false,
  );

  /// Strips spliced `#EXT-X-DISCONTINUITY` commercial ad blocks from an HLS
  /// media playlist while preserving main content continuity.
  ///
  /// Uses conservative multi-signal detection (sandwiched short discontinuity
  /// blocks, foreign CDN/directory prefixes, encryption switches, or explicit
  /// ad path tokens) so legitimate multi-part chapters and OPs/EDs remain
  /// untouched. When an ad block sandwiched between two same-source main blocks
  /// is removed, the redundant `#EXT-X-DISCONTINUITY` pair is also collapsed so
  /// `libmpv` does not reset PTS/timeline.
  static ({String manifest, HlsAdFilterStats stats}) stripDiscontinuityAds({
    required String manifestText,
    required Uri baseUri,
  }) {
    final normalized = manifestText.replaceAll('\r\n', '\n');
    final upperFull = normalized.toUpperCase();
    // Skip master playlists and single-timeline streams without discontinuities.
    if (upperFull.contains('#EXT-X-STREAM-INF') ||
        !upperFull.contains('#EXT-X-DISCONTINUITY')) {
      return (manifest: manifestText, stats: const HlsAdFilterStats());
    }

    final lines = normalized.split('\n');
    final headerLines = <String>[];
    final trailingLines = <String>[];
    final rawBlocks = <List<String>>[];
    var seenMediaSection = false;
    var currentBlock = <String>[];
    var afterEndList = false;

    bool isMediaSectionTrigger(String trimmed) {
      if (trimmed.isEmpty) return false;
      if (!trimmed.startsWith('#')) return true;
      final u = trimmed.toUpperCase();
      return u.startsWith('#EXTINF') ||
          u.startsWith('#EXT-X-DISCONTINUITY') ||
          u.startsWith('#EXT-X-BYTERANGE');
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      final upper = trimmed.toUpperCase();
      if (upper == '#EXT-X-ENDLIST') {
        afterEndList = true;
        trailingLines.add(rawLine);
        continue;
      }
      if (afterEndList) {
        if (trimmed.isNotEmpty) trailingLines.add(rawLine);
        continue;
      }
      if (!seenMediaSection) {
        if (isMediaSectionTrigger(trimmed)) {
          seenMediaSection = true;
        } else {
          headerLines.add(rawLine);
          continue;
        }
      }
      if (upper == '#EXT-X-DISCONTINUITY') {
        if (currentBlock.isNotEmpty) {
          rawBlocks.add(currentBlock);
          currentBlock = <String>[];
        }
        continue;
      }
      // Keep `#EXT-X-KEY` lines attached to the block they precede (if a key
      // line appeared right before `#EXT-X-DISCONTINUITY`, it still sits at the
      // tail of `currentBlock`, which is fine; usually `#EXT-X-KEY` follows
      // `#EXT-X-DISCONTINUITY`).
      currentBlock.add(rawLine);
    }
    if (currentBlock.isNotEmpty) {
      rawBlocks.add(currentBlock);
    }

    // Parse per-block metrics.
    String dirSignatureOf(String rawRef) {
      final resolved = baseUri.resolve(rawRef.trim());
      final segs = resolved.pathSegments;
      final dir = segs.length <= 1 ? '/' : '/${segs.sublist(0, segs.length - 1).join('/')}';
      return '${resolved.host.toLowerCase()}$dir';
    }

    final parsed = <({
      List<String> lines,
      int segmentCount,
      double durationSec,
      Set<String> dirSignatures,
      bool hasAdKeyword,
      bool? explicitEncrypted,
    })>[];

    for (final blk in rawBlocks) {
      var segCount = 0;
      var durSum = 0.0;
      final dirs = <String>{};
      var hasAdKw = false;
      bool? explicitEnc;
      for (final raw in blk) {
        final t = raw.trim();
        if (t.isEmpty) continue;
        if (t.startsWith('#')) {
          final m = _extInfDurationRe.firstMatch(t);
          if (m != null) {
            durSum += double.tryParse(m.group(1) ?? '') ?? 0.0;
            continue;
          }
          final u = t.toUpperCase();
          if (u.startsWith('#EXT-X-KEY')) {
            explicitEnc = !u.contains('METHOD=NONE');
          }
          continue;
        }
        segCount++;
        dirs.add(dirSignatureOf(t));
        final resolvedStr = baseUri.resolve(t).toString();
        if (_adPathKeywordRe.hasMatch(resolvedStr)) {
          hasAdKw = true;
        }
      }
      if (segCount == 0) continue;
      parsed.add((
        lines: blk,
        segmentCount: segCount,
        durationSec: durSum,
        dirSignatures: dirs,
        hasAdKeyword: hasAdKw,
        explicitEncrypted: explicitEnc,
      ));
    }

    if (parsed.length < 2) {
      return (manifest: manifestText, stats: const HlsAdFilterStats());
    }

    // Identify dominant main content blocks.
    var longestIdx = 0;
    for (var i = 1; i < parsed.length; i++) {
      if (parsed[i].durationSec > parsed[longestIdx].durationSec) {
        longestIdx = i;
      }
    }

    final headerEncrypted = headerLines.any((l) {
      final u = l.trim().toUpperCase();
      return u.startsWith('#EXT-X-KEY') && !u.contains('METHOD=NONE');
    });

    final mainDirs = <String>{};
    var mainTotalDuration = 0.0;
    var mainEncryptedCount = 0;
    var mainPlainCount = 0;
    for (var i = 0; i < parsed.length; i++) {
      final b = parsed[i];
      if (i == longestIdx || b.durationSec >= 90.0 || b.segmentCount >= 18) {
        mainDirs.addAll(b.dirSignatures);
        mainTotalDuration += b.durationSec;
        final enc = b.explicitEncrypted ?? headerEncrypted;
        if (enc) {
          mainEncryptedCount++;
        } else {
          mainPlainCount++;
        }
      }
    }
    final mainIsEncrypted = mainEncryptedCount > 0 && mainPlainCount == 0;

    final isAd = List<bool>.filled(parsed.length, false);
    var removedBlocks = 0;
    var removedSegments = 0;
    var removedDurationSec = 0.0;

    for (var i = 0; i < parsed.length; i++) {
      if (i == longestIdx) continue;
      final b = parsed[i];
      // Never strip long blocks (protects real movie chapters, OPs/EDs, recaps).
      if (b.durationSec > 75.0 || b.segmentCount > 20) continue;

      final isSandwiched = i > 0 && i < parsed.length - 1;
      final isForeignDir =
          mainDirs.isNotEmpty && b.dirSignatures.every((d) => !mainDirs.contains(d));
      final differsEnc = mainIsEncrypted && b.explicitEncrypted == false;
      final isShort = b.durationSec <= 65.0 && b.segmentCount <= 16;
      final isVeryShort = b.durationSec <= 45.0 && b.segmentCount <= 12;

      final flagged = (b.hasAdKeyword && mainTotalDuration >= 90.0) ||
          (isSandwiched &&
              isShort &&
              mainTotalDuration >= 120.0 &&
              (isForeignDir || differsEnc || isVeryShort)) ||
          (!isSandwiched &&
              isVeryShort &&
              mainTotalDuration >= 180.0 &&
              (isForeignDir || differsEnc));

      if (flagged) {
        isAd[i] = true;
        removedBlocks++;
        removedSegments += b.segmentCount;
        removedDurationSec += b.durationSec;
      }
    }

    if (removedBlocks == 0) {
      return (manifest: manifestText, stats: const HlsAdFilterStats());
    }

    final keptIndices = <int>[
      for (var i = 0; i < parsed.length; i++)
        if (!isAd[i]) i,
    ];
    if (keptIndices.isEmpty) {
      return (manifest: manifestText, stats: const HlsAdFilterStats());
    }

    final out = <String>[...headerLines];
    for (var k = 0; k < keptIndices.length; k++) {
      final idx = keptIndices[k];
      if (k > 0) {
        final prevIdx = keptIndices[k - 1];
        final prev = parsed[prevIdx];
        final cur = parsed[idx];
        final hadRemovedAdBetween = idx - prevIdx > 1;
        final sharesDir =
            prev.dirSignatures.intersection(cur.dirSignatures).isNotEmpty;
        final sameEncryption =
            (prev.explicitEncrypted ?? headerEncrypted) ==
            (cur.explicitEncrypted ?? headerEncrypted);
        // When two continuous same-origin main blocks were only split by a
        // spliced commercial ad, collapse the discontinuity tag so libmpv
        // keeps a single monotonic timeline without PTS reset!
        if (!(hadRemovedAdBetween && sharesDir && sameEncryption)) {
          out.add('#EXT-X-DISCONTINUITY');
        }
      }
      out.addAll(parsed[idx].lines);
    }
    out.addAll(trailingLines);

    return (
      manifest: out.join('\n'),
      stats: HlsAdFilterStats(
        removedBlocks: removedBlocks,
        removedSegments: removedSegments,
        removedDurationSec: removedDurationSec,
      ),
    );
  }

  /// Rewrites an `#EXTM3U` playlist resolved against [baseUri] so every nested
  /// playlist, encryption key, init map, and media segment routes cleanly
  /// through [proxyBaseUrl] (`http://127.0.0.1:<port>/hls/<token>`).
  static String rewriteM3u8Manifest({
    required String manifestText,
    required Uri baseUri,
    required String proxyBaseUrl,
    required String sessionId,
  }) {
    String encodeTarget(String resolvedUrl) =>
        base64UrlEncode(utf8.encode(resolvedUrl));

    String buildProxyUrl(String kind, String rawRef) {
      final resolved = baseUri.resolve(rawRef.trim()).toString();
      final u = encodeTarget(resolved);
      final endpoint = switch (kind) {
        'manifest' => 'manifest.m3u8',
        'key' => 'key',
        _ => 'seg.ts',
      };
      return '$proxyBaseUrl/$endpoint?sid=$sessionId&u=$u';
    }

    final uriAttrRe = RegExp(r'URI="([^"]+)"', caseSensitive: false);
    final lines = manifestText.replaceAll('\r\n', '\n').split('\n');
    final out = <String>[];
    var nextLineIsVariantPlaylist = false;

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        out.add('');
        continue;
      }
      if (trimmed.startsWith('#')) {
        final upper = trimmed.toUpperCase();
        if (upper.startsWith('#EXT-X-STREAM-INF')) {
          nextLineIsVariantPlaylist = true;
          out.add(rawLine);
          continue;
        }
        if (upper.startsWith('#EXT-X-KEY') && uriAttrRe.hasMatch(trimmed)) {
          out.add(
            trimmed.replaceAllMapped(uriAttrRe, (m) {
              final rawUri = m.group(1) ?? '';
              if (rawUri.isEmpty) return m.group(0)!;
              return 'URI="${buildProxyUrl('key', rawUri)}"';
            }),
          );
          continue;
        }
        if (upper.startsWith('#EXT-X-MAP') && uriAttrRe.hasMatch(trimmed)) {
          out.add(
            trimmed.replaceAllMapped(uriAttrRe, (m) {
              final rawUri = m.group(1) ?? '';
              if (rawUri.isEmpty) return m.group(0)!;
              return 'URI="${buildProxyUrl('seg', rawUri)}"';
            }),
          );
          continue;
        }
        if ((upper.startsWith('#EXT-X-MEDIA') ||
                upper.startsWith('#EXT-X-I-FRAME-STREAM-INF')) &&
            uriAttrRe.hasMatch(trimmed)) {
          out.add(
            trimmed.replaceAllMapped(uriAttrRe, (m) {
              final rawUri = m.group(1) ?? '';
              if (rawUri.isEmpty) return m.group(0)!;
              return 'URI="${buildProxyUrl('manifest', rawUri)}"';
            }),
          );
          continue;
        }
        out.add(rawLine);
        continue;
      }

      final isSubPlaylist = nextLineIsVariantPlaylist || looksLikeHlsUrl(trimmed);
      nextLineIsVariantPlaylist = false;
      out.add(buildProxyUrl(isSubPlaylist ? 'manifest' : 'seg', trimmed));
    }

    return out.join('\n');
  }

  /// Extracts either the first nested variant playlist URL (master `#EXTM3U`)
  /// or the first playable media segment / init map URL from an `#EXTM3U` body.
  static ({String? variantPlaylistUrl, String? firstSegmentUrl})
      extractFirstHlsTarget(String manifestText, Uri baseUri) {
    final uriAttrRe = RegExp(r'URI="([^"]+)"', caseSensitive: false);
    final lines = manifestText.replaceAll('\r\n', '\n').split('\n');
    var nextLineIsVariant = false;
    String? mapUrl;

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('#')) {
        final upper = trimmed.toUpperCase();
        if (upper.startsWith('#EXT-X-STREAM-INF')) {
          nextLineIsVariant = true;
          continue;
        }
        if (mapUrl == null &&
            upper.startsWith('#EXT-X-MAP') &&
            uriAttrRe.hasMatch(trimmed)) {
          final rawUri = uriAttrRe.firstMatch(trimmed)?.group(1)?.trim() ?? '';
          if (rawUri.isNotEmpty) {
            mapUrl = baseUri.resolve(rawUri).toString();
          }
        }
        continue;
      }
      final resolved = baseUri.resolve(trimmed).toString();
      if (nextLineIsVariant || looksLikeHlsUrl(trimmed)) {
        return (variantPlaylistUrl: resolved, firstSegmentUrl: null);
      }
      return (variantPlaylistUrl: null, firstSegmentUrl: resolved);
    }
    return (variantPlaylistUrl: null, firstSegmentUrl: mapUrl);
  }

  /// Formats an objective HTTP status diagnostic for HLS manifests / segments
  /// (and direct playback probes) without conflating 404/403 with network loss.
  static String formatUpstreamStatusError(
    String host,
    int statusCode, {
    bool isSegment = false,
  }) {
    final target = isSegment ? '视频分片' : '播放地址';
    if (statusCode == HttpStatus.notFound) {
      return '当前$target不存在（$host · HTTP 404），可尝试换线路或换同作品源';
    }
    if (statusCode == HttpStatus.forbidden) {
      return '当前$target请求被拒绝（$host · HTTP 403），可尝试换线路或换同作品源';
    }
    return '上游$target返回异常（$host · HTTP $statusCode），可尝试换线路或换同作品源';
  }

  /// Formats an objective transport diagnostic when upstream fails before a
  /// valid HTTP status is returned (never asserting "firewall" on connection
  /// resets or TLS failures).
  static String formatUpstreamTransportError(String url, Object err) {
    final host = Uri.tryParse(url)?.host ?? url;
    final raw = '$err';
    final low = raw.toLowerCase();
    if (low.contains('bad_decrypt') ||
        low.contains('bad_record_mac') ||
        low.contains('handshake') ||
        low.contains('tls')) {
      return '上游视频源（$host）TLS 握手失败，可重试、检查网络/代理或切换线路/同作品源';
    }
    if (low.contains('timeout') || low.contains('timed out')) {
      return '上游视频源（$host）连接超时，可重试、检查网络/代理或切换线路/同作品源';
    }
    if (low.contains('connection closed') ||
        low.contains('reset') ||
        low.contains('broken pipe') ||
        low.contains('abort')) {
      return '上游视频源（$host）连接中断，可重试或切换线路/同作品源';
    }
    return '上游视频源（$host）请求失败：$raw';
  }

  @override
  bool isHlsUrl(String url) => looksLikeHlsUrl(url);

  @override
  String? resolveDirectProxyUrl({
    required String targetUrl,
    String? manualProxy,
    bool followSystemProxy = true,
  }) {
    final uri = Uri.tryParse(targetUrl.trim());
    if (uri == null) return null;
    final hostPort = WindowsProxyResolver.resolveProxyHostPort(
      uri,
      manualProxy: manualProxy,
      followSystemProxy: followSystemProxy,
    );
    if (hostPort == null || hostPort.trim().isEmpty) return null;
    final clean = hostPort.trim();
    if (clean.contains('://')) return clean;
    return 'http://$clean';
  }

  @override
  String? getLastErrorForProxyUrl(String proxyUrl) {
    final match = RegExp(r'[?&]sid=([a-zA-Z0-9_-]+)').firstMatch(proxyUrl);
    final sid = match?.group(1);
    if (sid == null) return null;
    return _sessions[sid]?.lastError;
  }

  @override
  HlsAdFilterStats? getAdFilterStatsForProxyUrl(String proxyUrl) {
    final match = RegExp(r'[?&]sid=([a-zA-Z0-9_-]+)').firstMatch(proxyUrl);
    final sid = match?.group(1);
    if (sid == null) return null;
    return _sessions[sid]?.adFilterStats;
  }

  Future<HttpServer> _ensureStarted() async {
    if (_server != null) return _server!;
    if (_starting != null) return _starting!;
    _starting = HttpServer.bind(InternetAddress.loopbackIPv4, 0).then((srv) {
      _server = srv;
      srv.listen(_handleRequest);
      return srv;
    });
    try {
      return await _starting!;
    } finally {
      _starting = null;
    }
  }

  @override
  Future<String> registerHlsStream({
    required String upstreamUrl,
    Map<String, String> headers = const {},
    String? manualProxy,
    bool followSystemProxy = true,
    bool filterAds = true,
  }) async {
    final srv = await _ensureStarted();
    final sid = 's${_nextSid++}';
    _sessions[sid] = _HlsStreamSession(
      upstreamUrl: upstreamUrl.trim(),
      headers: Map<String, String>.from(headers),
      manualProxy: manualProxy,
      followSystemProxy: followSystemProxy,
      filterAds: filterAds,
    );
    while (_sessions.length > _maxSessions) {
      final oldestKey = _sessions.keys.first;
      _sessions.remove(oldestKey)?.close();
    }
    final encoded = base64UrlEncode(utf8.encode(upstreamUrl.trim()));
    return 'http://127.0.0.1:${srv.port}/hls/$_token/manifest.m3u8?sid=$sid&u=$encoded';
  }

  String _formatUpstreamError(String url, Object err) =>
      formatUpstreamTransportError(url, err);

  Future<void> _handleRequest(HttpRequest req) async {
    _HlsStreamSession? session;
    String? targetUrl;
    try {
      final segs = req.uri.pathSegments;
      if (segs.length != 3 || segs[0] != 'hls' || segs[1] != _token) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      final kind = segs[2];
      final sid = req.uri.queryParameters['sid'] ?? '';
      final uParam = req.uri.queryParameters['u'] ?? '';
      session = _sessions[sid];
      if (session == null || uParam.isEmpty) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      targetUrl = utf8.decode(base64Url.decode(base64Url.normalize(uParam)));
      final srv = _server;
      if (srv == null) {
        req.response.statusCode = HttpStatus.serviceUnavailable;
        await req.response.close();
        return;
      }
      final proxyBaseUrl = 'http://127.0.0.1:${srv.port}/hls/$_token';

      if (kind == 'manifest.m3u8') {
        await _serveManifest(req, session, sid, targetUrl, proxyBaseUrl);
      } else if (kind == 'key') {
        await _serveRawUpstream(req, session, targetUrl, stripTsPadding: false);
      } else if (kind == 'seg.ts') {
        await _serveRawUpstream(req, session, targetUrl, stripTsPadding: true);
      } else {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      }
    } catch (e) {
      if (session != null && targetUrl != null) {
        session.lastError = _formatUpstreamError(targetUrl, e);
      }
      try {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<({HttpClientResponse response, Uri finalUri})> _openUpstream(
    _HlsStreamSession session,
    String url, {
    String? rangeHeader,
    bool omitReferer = false,
  }) async {
    final client = session.ensureClient();
    var currentUri = Uri.parse(url);
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final req = await client.getUrl(currentUri).timeout(_timeout);
      req.followRedirects = false;
      req.headers.set('User-Agent', defaultUserAgent);
      req.headers.set('Accept', '*/*');
      session.headers.forEach((k, v) {
        final key = k.trim();
        if (key.isEmpty || v.trim().isEmpty) return;
        if (omitReferer && key.toLowerCase() == 'referer') return;
        req.headers.set(key, v.trim());
      });
      if (rangeHeader != null && rangeHeader.trim().isNotEmpty) {
        req.headers.set('Range', rangeHeader.trim());
      }
      final resp = await req.close().timeout(_timeout);
      final isRedir = resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308;
      final loc = resp.headers.value(HttpHeaders.locationHeader)?.trim();
      if (isRedir && loc != null && loc.isNotEmpty) {
        await resp.drain<void>().catchError((_) {});
        currentUri = currentUri.resolve(loc);
        continue;
      }
      // If upstream returned 403 and we sent a Referer, retry once without Referer.
      if (resp.statusCode == HttpStatus.forbidden &&
          !omitReferer &&
          session.headers.keys.any((k) => k.toLowerCase() == 'referer')) {
        await resp.drain<void>().catchError((_) {});
        return _openUpstream(
          session,
          currentUri.toString(),
          rangeHeader: rangeHeader,
          omitReferer: true,
        );
      }
      return (response: resp, finalUri: currentUri);
    }
    throw StateError('Too many redirects fetching HLS resource');
  }

  Future<void> _serveManifest(
    HttpRequest req,
    _HlsStreamSession session,
    String sid,
    String targetUrl,
    String proxyBaseUrl, {
    int depth = 0,
  }) async {
    final opened = await _openUpstream(session, targetUrl);
    final bytes = await _readAllBytes(opened.response);
    if (opened.response.statusCode < 200 || opened.response.statusCode >= 300) {
      final host = opened.finalUri.host;
      session.lastError = formatUpstreamStatusError(
        host,
        opened.response.statusCode,
        isSegment: false,
      );
      req.response.statusCode = opened.response.statusCode;
      req.response.add(bytes);
      await req.response.close();
      return;
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    if (!text.trimLeft().startsWith('#EXTM3U')) {
      if (depth < 2) {
        final extracted = extractPlayableUrlFromHtml(
          text,
          opened.finalUri.toString(),
        );
        if (extracted != null && extracted != targetUrl) {
          await _serveManifest(
            req,
            session,
            sid,
            extracted,
            proxyBaseUrl,
            depth: depth + 1,
          );
          return;
        }
      }
      final host = opened.finalUri.host;
      final lowText = text.toLowerCase();
      final isFirewall = lowText.contains('firewall') ||
          lowText.contains('cloudflare') ||
          lowText.contains('captcha') ||
          lowText.contains('just a moment');
      session.lastError = isFirewall
          ? '上游视频源（$host）返回了防火墙或人机验证页面，桌面端无法直接拉流，请切换线路或同作品源'
          : '上游视频源（$host）返回的不是有效的 M3U8 播放列表，请尝试切换线路或同作品源';
      req.response.statusCode = HttpStatus.badGateway;
      await req.response.close();
      return;
    }

    session.lastError = null;
    var workingManifest = text;
    if (session.filterAds) {
      final stripped = stripDiscontinuityAds(
        manifestText: text,
        baseUri: opened.finalUri,
      );
      workingManifest = stripped.manifest;
      if (stripped.stats.hasRemovedAds) {
        session.adFilterStats = stripped.stats;
      }
    }
    final rewritten = rewriteM3u8Manifest(
      manifestText: workingManifest,
      baseUri: opened.finalUri,
      proxyBaseUrl: proxyBaseUrl,
      sessionId: sid,
    );
    req.response.statusCode = HttpStatus.ok;
    req.response.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/vnd.apple.mpegurl; charset=utf-8',
    );
    req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    req.response.write(rewritten);
    await req.response.close();
  }

  Future<void> _serveRawUpstream(
    HttpRequest req,
    _HlsStreamSession session,
    String targetUrl, {
    required bool stripTsPadding,
  }) async {
    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    final opened = await _openUpstream(
      session,
      targetUrl,
      rangeHeader: rangeHeader,
    );
    final upstream = opened.response;
    req.response.statusCode = upstream.statusCode;

    if (upstream.statusCode < 200 || upstream.statusCode >= 300) {
      session.lastError = formatUpstreamStatusError(
        opened.finalUri.host,
        upstream.statusCode,
        isSegment: true,
      );
      await upstream.pipe(req.response);
      return;
    }

    // Preserve byte-range response headers for fMP4 / `#EXT-X-BYTERANGE` HLS.
    final contentRange = upstream.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null && contentRange.isNotEmpty) {
      req.response.headers.set(HttpHeaders.contentRangeHeader, contentRange);
    }
    final acceptRanges = upstream.headers.value(HttpHeaders.acceptRangesHeader);
    if (acceptRanges != null && acceptRanges.isNotEmpty) {
      req.response.headers.set(HttpHeaders.acceptRangesHeader, acceptRanges);
    }

    // Do not modify byte offsets when a byte Range was requested.
    final shouldStrip = stripTsPadding && rangeHeader == null;
    if (!shouldStrip) {
      final ct = upstream.headers.value(HttpHeaders.contentTypeHeader);
      if (ct != null && ct.isNotEmpty) {
        req.response.headers.set(HttpHeaders.contentTypeHeader, ct);
      }
      await upstream.pipe(req.response);
      return;
    }

    final probe = BytesBuilder(copy: false);
    var flushedHeader = false;

    void flushProbe() {
      if (flushedHeader) return;
      flushedHeader = true;
      final initial = probe.takeBytes();
      if (initial.isEmpty) return;
      final syncOffset = findMpegTsSyncOffset(initial);
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        syncOffset > 0
            ? 'video/mp2t'
            : (upstream.headers.value(HttpHeaders.contentTypeHeader) ??
                'video/mp2t'),
      );
      if (syncOffset > 0 && syncOffset < initial.length) {
        req.response.add(Uint8List.sublistView(initial, syncOffset));
      } else {
        req.response.add(initial);
      }
    }

    await for (final chunk in upstream.timeout(_timeout)) {
      if (!flushedHeader) {
        probe.add(chunk);
        if (probe.length >= _probeBufferBytes) {
          flushProbe();
        }
      } else {
        req.response.add(chunk);
      }
    }
    flushProbe();
    await req.response.close();
  }

  Future<Uint8List> _readAllBytes(HttpClientResponse resp) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp.timeout(_timeout)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  @override
  Future<void> dispose() async {
    for (final s in _sessions.values) {
      s.close();
    }
    _sessions.clear();
    final srv = _server;
    _server = null;
    if (srv != null) {
      await srv.close(force: true);
    }
  }
}
