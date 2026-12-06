import 'dart:convert';
import 'dart:typed_data';

import '../../core/utils/text_encoding.dart';
import '../../domain/entities/online_source_adapters.dart';
import 'online_js_crypto.dart';

/// Result of unwrapping a raw TVBox configuration payload.
class TvBoxUnwrapResult {
  const TvBoxUnwrapResult({
    required this.text,
    required this.method,
  });

  final String text;

  /// One of `'plain'`, `'stego_base64'`, `'base64'`, `'aes_cbc'`, `'aes_ecb'`.
  final String method;
}

/// Pure-Dart TVBox configuration unwrapper & RFC 3492 IDN Punycode helper.
///
/// Supports:
/// - Internationalized Domain Names (IDN -> ASCII `xn--...` Punycode labels)
/// - Plain UTF-8 / GBK JSON with TVBox `//` and `/* */` comments
/// - Image steganography (`<image bytes>**<Base64 JSON>`)
/// - Pure Base64-encoded JSON configs
/// - TVBox AES-128-CBC hex envelopes (`$#<key>#$<cipher><13-char-iv-hex>`)
/// - Optional TVBox AES-128-ECB hex envelopes when a key hint is supplied
abstract final class TvBoxConfigUnwrapper {
  /// Default User-Agent expected by remote TVBox config endpoints that block
  /// desktop browser UAs.
  static const String okhttpUserAgent = 'okhttp/3.15';

  // ---- RFC 3492 IDN Punycode URL Encoder ----

  static const int _punyBase = 36;
  static const int _punyTMin = 1;
  static const int _punyTMax = 26;
  static const int _punySkew = 38;
  static const int _punyDamp = 700;
  static const int _punyInitialBias = 72;
  static const int _punyInitialN = 0x80;

  /// Converts any non-ASCII host labels in [rawUrl] to RFC 3492 `xn--` Punycode
  /// while leaving pure-ASCII URLs untouched.
  static String encodeIdnUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return trimmed;

    final schemeMatch = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*://)(.*)$')
        .firstMatch(trimmed);
    if (schemeMatch == null) return trimmed;
    final schemePrefix = schemeMatch.group(1)!;
    final rest = schemeMatch.group(2)!;

    // Split authority from path/query/fragment.
    var authEnd = rest.length;
    for (var i = 0; i < rest.length; i++) {
      final c = rest.codeUnitAt(i);
      if (c == 0x2F || c == 0x3F || c == 0x23) {
        // '/', '?', '#'
        authEnd = i;
        break;
      }
    }
    final authority = rest.substring(0, authEnd);
    final tail = rest.substring(authEnd);

    // Quick path: authority is already pure ASCII.
    var hasNonAscii = false;
    for (final rune in authority.runes) {
      if (rune >= 0x80) {
        hasNonAscii = true;
        break;
      }
    }
    if (!hasNonAscii) return trimmed;

    // Preserve optional `user:pass@` and `:port`, handling IPv6 `[...]`.
    var userInfo = '';
    var hostPort = authority;
    final atIdx = authority.lastIndexOf('@');
    if (atIdx >= 0) {
      userInfo = authority.substring(0, atIdx + 1);
      hostPort = authority.substring(atIdx + 1);
    }

    var host = hostPort;
    var port = '';
    if (!hostPort.startsWith('[')) {
      final colonIdx = hostPort.lastIndexOf(':');
      if (colonIdx > 0) {
        final portCandidate = hostPort.substring(colonIdx + 1);
        if (RegExp(r'^\d+$').hasMatch(portCandidate)) {
          host = hostPort.substring(0, colonIdx);
          port = ':$portCandidate';
        }
      }
    }

    final labels = host.split(RegExp(r'[.。．｡]'));
    final encodedLabels = <String>[
      for (final label in labels) encodePunycodeLabel(label),
    ];
    return '$schemePrefix$userInfo${encodedLabels.join('.')}$port$tail';
  }

  /// Encodes a single DNS label using RFC 3492 Punycode (`xn--...`) if it
  /// contains any non-ASCII code point.
  static String encodePunycodeLabel(String label) {
    if (label.isEmpty) return label;
    final runes = label.runes.toList(growable: false);
    var hasNonAscii = false;
    for (final r in runes) {
      if (r >= 0x80) {
        hasNonAscii = true;
        break;
      }
    }
    if (!hasNonAscii) return label;

    // Lowercase ASCII code points per IDNA ToASCII mapping.
    final normalized = <int>[
      for (final r in runes)
        (r >= 0x41 && r <= 0x5A) ? r + 32 : r,
    ];

    final out = StringBuffer();
    var basicCount = 0;
    for (final cp in normalized) {
      if (cp < 0x80) {
        out.writeCharCode(cp);
        basicCount++;
      }
    }
    if (basicCount > 0) {
      out.write('-');
    }

    var handled = basicCount;
    var n = _punyInitialN;
    var delta = 0;
    var bias = _punyInitialBias;

    while (handled < normalized.length) {
      var minCp = 0x110000;
      for (final cp in normalized) {
        if (cp >= n && cp < minCp) minCp = cp;
      }
      delta += (minCp - n) * (handled + 1);
      n = minCp;

      for (final cp in normalized) {
        if (cp < n) {
          delta++;
        } else if (cp == n) {
          var q = delta;
          for (var k = _punyBase;; k += _punyBase) {
            final t = k <= bias
                ? _punyTMin
                : (k >= bias + _punyTMax ? _punyTMax : k - bias);
            if (q < t) break;
            final digit = t + ((q - t) % (_punyBase - t));
            out.writeCharCode(_encodePunyDigit(digit));
            q = (q - t) ~/ (_punyBase - t);
          }
          out.writeCharCode(_encodePunyDigit(q));
          bias = _adaptPunyBias(delta, handled + 1, handled == basicCount);
          delta = 0;
          handled++;
        }
      }
      delta++;
      n++;
    }

    return 'xn--$out';
  }

  static int _encodePunyDigit(int d) {
    if (d < 26) return 0x61 + d; // 'a'..'z'
    return 0x30 + (d - 26); // '0'..'9'
  }

  static int _adaptPunyBias(int delta, int numPoints, bool firstTime) {
    var d = firstTime ? delta ~/ _punyDamp : delta ~/ 2;
    d += d ~/ numPoints;
    var k = 0;
    while (d > ((_punyBase - _punyTMin) * _punyTMax) ~/ 2) {
      d ~/= (_punyBase - _punyTMin);
      k += _punyBase;
    }
    return k + (((_punyBase - _punyTMin + 1) * d) ~/ (d + _punySkew));
  }

  // ---- TVBox Payload Unwrapping ----

  /// Attempts to unwrap a raw TVBox remote response into plain JSON / playlist
  /// text, automatically handling image steganography (`**` + Base64), pure
  /// Base64 JSON, and TVBox AES-128-CBC (`$#<key>#$`) / ECB hex envelopes.
  static TvBoxUnwrapResult unwrapRawBytes(
    Uint8List bytes, {
    String? sourceUrl,
    String? ecbKeyHint,
  }) {
    if (bytes.isEmpty) {
      return const TvBoxUnwrapResult(text: '', method: 'plain');
    }

    // 1. Check if already plain JSON (with optional UTF-8 BOM & TVBox comments).
    final utf8Text = _stripBom(utf8.decode(bytes, allowMalformed: true)).trim();
    if (_looksLikeValidJson(utf8Text)) {
      return TvBoxUnwrapResult(text: utf8Text, method: 'plain');
    }

    // 2. Check for image steganography (`<binary>**<Base64 JSON>`).
    final stego = _tryUnwrapStegoBase64Bytes(bytes);
    if (stego != null) {
      return TvBoxUnwrapResult(text: stego, method: 'stego_base64');
    }

    // 3. Check for TVBox AES-128-CBC hex envelope (`2423` .. `2324` .. 26-char IV).
    final asciiClean = utf8Text.replaceAll(RegExp(r'\s+'), '');
    if (_isHexString(asciiClean) && asciiClean.length >= 64) {
      final cbc = _tryDecryptTvBoxAesCbcHex(asciiClean);
      if (cbc != null) {
        return TvBoxUnwrapResult(text: cbc, method: 'aes_cbc');
      }

      // 4. Optional AES-128-ECB hex envelope (e.g. fragment `#key` or explicit hint).
      final keyCandidates = <String>[
        if (ecbKeyHint != null && ecbKeyHint.trim().isNotEmpty)
          ecbKeyHint.trim(),
        ..._extractKeyHintsFromUrl(sourceUrl),
      ];
      for (final k in keyCandidates) {
        final ecb = _tryDecryptTvBoxAesEcbHex(asciiClean, k);
        if (ecb != null) {
          return TvBoxUnwrapResult(text: ecb, method: 'aes_ecb');
        }
      }
    }

    // 5. Check for pure Base64-encoded JSON.
    final b64 = _tryDecodeBase64Json(asciiClean);
    if (b64 != null) {
      return TvBoxUnwrapResult(text: b64, method: 'base64');
    }

    // 6. Fallback: decode text using encoding detector (handles GBK/UTF-8 playlists/scripts).
    final decoded = _stripBom(TextEncodingDetector.decodeBytes(bytes).text);
    return TvBoxUnwrapResult(text: decoded, method: 'plain');
  }

  /// Helper to build a TVBox-standard `$#<key>#$` AES-128-CBC hex envelope
  /// (useful for deterministic unit tests and tooling).
  static String encodeTvBoxAesCbcHex({
    required String plainJson,
    required String keyText,
    required String ivTimestamp13,
  }) {
    final keyBytes = _padAsciiZero16(keyText);
    final ivBytes = _padAsciiZero16(ivTimestamp13);
    final encrypted = OnlineJsCrypto.symmetricTransform(
      transformation: 'AES/CBC/PKCS5Padding',
      encrypt: true,
      data: Uint8List.fromList(utf8.encode(plainJson)),
      key: keyBytes,
      iv: ivBytes,
    );
    final keyHex = _bytesToHex(utf8.encode(keyText));
    final ivHex = _bytesToHex(utf8.encode(ivTimestamp13));
    final cipherHex = _bytesToHex(encrypted);
    return '2423${keyHex}2324$cipherHex$ivHex';
  }

  static String? _tryUnwrapStegoBase64Bytes(Uint8List bytes) {
    // Search for ASCII `**` (0x2A, 0x2A) markers inside the raw payload.
    // Some stego images contain JPEG/PNG bytes before `**`, so we try markers
    // from the first plausible occurrence onwards.
    for (var i = 0; i < bytes.length - 4; i++) {
      if (bytes[i] == 0x2A && bytes[i + 1] == 0x2A) {
        final tailBytes = bytes.sublist(i + 2);
        final tailAscii = ascii.decode(tailBytes, allowInvalid: true);
        final candidate = _tryDecodeBase64Json(tailAscii);
        if (candidate != null) return candidate;
      }
    }
    return null;
  }

  static String? _tryDecodeBase64Json(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9+/=_-]'), '');
    if (clean.length < 16) return null;
    try {
      final normalized = base64.normalize(
        clean.replaceAll('-', '+').replaceAll('_', '/'),
      );
      final decoded = base64.decode(normalized);
      final text = _stripBom(utf8.decode(decoded, allowMalformed: false)).trim();
      if (_looksLikeValidJson(text)) return text;
    } catch (_) {}
    return null;
  }

  static String? _tryDecryptTvBoxAesCbcHex(String hexStr) {
    final lower = hexStr.toLowerCase();
    final startIdx = lower.indexOf('2423'); // `$#`
    if (startIdx < 0) return null;
    final endIdx = lower.indexOf('2324', startIdx + 4); // `#$`
    if (endIdx < 0 || endIdx + 4 >= lower.length - 26) return null;

    final keyHex = lower.substring(startIdx + 4, endIdx);
    final ivHex = lower.substring(lower.length - 26);
    final cipherHex = lower.substring(endIdx + 4, lower.length - 26);
    if (keyHex.isEmpty || cipherHex.length < 32 || cipherHex.length.isOdd) {
      return null;
    }

    final keyRawBytes = _hexToBytes(keyHex);
    final ivRawBytes = _hexToBytes(ivHex);
    final cipherBytes = _hexToBytes(cipherHex);
    if (keyRawBytes == null || ivRawBytes == null || cipherBytes == null) {
      return null;
    }
    if (cipherBytes.length % 16 != 0) return null;

    final keyText = utf8.decode(keyRawBytes, allowMalformed: true);
    final ivText = utf8.decode(ivRawBytes, allowMalformed: true);

    // Strategy 1: Standard TVBox / FongMi padding (ASCII `'0'` right-padded to 16 bytes).
    // Strategy 2: Zero-byte (`0x00`) right-padded fallback.
    final attempts = <(Uint8List key, Uint8List iv)>[
      (_padAsciiZero16(keyText), _padAsciiZero16(ivText)),
      (_padNullByte16(keyRawBytes), _padNullByte16(ivRawBytes)),
    ];

    for (final attempt in attempts) {
      try {
        final plain = OnlineJsCrypto.symmetricTransform(
          transformation: 'AES/CBC/PKCS5Padding',
          encrypt: false,
          data: cipherBytes,
          key: attempt.$1,
          iv: attempt.$2,
        );
        final text = _stripBom(utf8.decode(plain, allowMalformed: false)).trim();
        if (_looksLikeValidJson(text)) return text;
      } catch (_) {}
    }
    return null;
  }

  static String? _tryDecryptTvBoxAesEcbHex(String hexStr, String keyText) {
    final cipherBytes = _hexToBytes(hexStr);
    if (cipherBytes == null || cipherBytes.isEmpty || cipherBytes.length % 16 != 0) {
      return null;
    }
    final rawKeyBytes = Uint8List.fromList(utf8.encode(keyText));
    final keyCandidates = <Uint8List>[
      _padAsciiZero16(keyText),
      _padNullByte16(rawKeyBytes),
    ];
    for (final k in keyCandidates) {
      try {
        final plain = OnlineJsCrypto.symmetricTransform(
          transformation: 'AES/ECB/PKCS5Padding',
          encrypt: false,
          data: cipherBytes,
          key: k,
        );
        final text = _stripBom(utf8.decode(plain, allowMalformed: false)).trim();
        if (_looksLikeValidJson(text)) return text;
      } catch (_) {}
    }
    return null;
  }

  static List<String> _extractKeyHintsFromUrl(String? url) {
    if (url == null || url.trim().isEmpty) return const [];
    final out = <String>[];
    final uri = Uri.tryParse(url.trim());
    if (uri != null) {
      if (uri.fragment.trim().isNotEmpty) out.add(uri.fragment.trim());
      final qpKey = uri.queryParameters['key']?.trim();
      if (qpKey != null && qpKey.isNotEmpty) out.add(qpKey);
    }
    return out;
  }

  static Uint8List _padAsciiZero16(String text) {
    final padded = text.length >= 16
        ? text.substring(0, 16)
        : text.padRight(16, '0');
    final bytes = utf8.encode(padded);
    final out = Uint8List(16)..fillRange(0, 16, 0x30);
    final n = bytes.length < 16 ? bytes.length : 16;
    out.setRange(0, n, bytes);
    return out;
  }

  static Uint8List _padNullByte16(Uint8List raw) {
    final out = Uint8List(16);
    final n = raw.length < 16 ? raw.length : 16;
    out.setRange(0, n, raw);
    return out;
  }

  static bool _isHexString(String s) {
    if (s.isEmpty || s.length.isOdd) return false;
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      final isDigit = c >= 0x30 && c <= 0x39;
      final isLower = c >= 0x61 && c <= 0x66;
      final isUpper = c >= 0x41 && c <= 0x46;
      if (!isDigit && !isLower && !isUpper) return false;
    }
    return true;
  }

  static Uint8List? _hexToBytes(String hex) {
    if (hex.isEmpty || hex.length.isOdd) return null;
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      final byte = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      if (byte == null) return null;
      out[i] = byte;
    }
    return out;
  }

  static String _bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static bool _looksLikeValidJson(String raw) {
    if (raw.isEmpty) return false;
    final stripped = OnlineSourceAdapters.stripJsonComments(raw).trim();
    if (!(stripped.startsWith('{') || stripped.startsWith('['))) return false;
    try {
      final decoded = jsonDecode(stripped);
      return decoded is Map || decoded is List;
    } catch (_) {
      return false;
    }
  }

  static String _stripBom(String s) {
    if (s.startsWith('\uFEFF')) return s.substring(1);
    return s;
  }
}
