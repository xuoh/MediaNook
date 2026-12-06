import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../core/utils/text_encoding.dart';
import 'windows_proxy_resolver.dart';

/// Synchronous, SSRF-guarded HTTP(S) client backed by Windows `winhttp.dll`
/// for executing `java.ajax` / `java.get` / `java.post` inside a background
/// QuickJS isolate without deadlocking Dart's async event loop.
abstract final class SyncWinHttpClient {
  static const int _maxResponseBytes = 8 * 1024 * 1024; // 8 MB safety ceiling
  static const int _maxBinaryProbeBytes = 256 * 1024; // 256 KB audio/video probe ceiling
  static const int _maxRedirects = 5;
  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  static const int _accessTypeNoProxy = 1;
  static const int _accessTypeNamedProxy = 3;
  static const int _flagSecure = 0x00800000;
  static const int _addReqAddReplace = 0xA0000000;
  static const int _optionRedirectPolicy = 88;
  static const int _redirectPolicyNever = 0;
  static const int _optionDecompression = 118;
  static const int _decompressionAll = 3;
  static const int _queryStatusCodeNumber = 19 | 0x20000000;
  static const int _queryRawHeadersCrlf = 22;
  static const int _queryLocation = 33;

  static DynamicLibrary? _lib;
  static late final _WinHttpOpenDart _winHttpOpen;
  static late final _WinHttpSetTimeoutsDart _winHttpSetTimeouts;
  static late final _WinHttpConnectDart _winHttpConnect;
  static late final _WinHttpOpenRequestDart _winHttpOpenRequest;
  static late final _WinHttpSetOptionDart _winHttpSetOption;
  static late final _WinHttpAddRequestHeadersDart _winHttpAddRequestHeaders;
  static late final _WinHttpSendRequestDart _winHttpSendRequest;
  static late final _WinHttpReceiveResponseDart _winHttpReceiveResponse;
  static late final _WinHttpQueryHeadersDart _winHttpQueryHeaders;
  static late final _WinHttpQueryDataAvailableDart _winHttpQueryDataAvailable;
  static late final _WinHttpReadDataDart _winHttpReadData;
  static late final _WinHttpCloseHandleDart _winHttpCloseHandle;

  static void _ensureLoaded() {
    if (_lib != null) return;
    if (!Platform.isWindows) {
      throw UnsupportedError('SyncWinHttpClient is only available on Windows');
    }
    final lib = DynamicLibrary.open('winhttp.dll');
    _winHttpOpen = lib
        .lookupFunction<_WinHttpOpenNative, _WinHttpOpenDart>('WinHttpOpen');
    _winHttpSetTimeouts =
        lib.lookupFunction<_WinHttpSetTimeoutsNative, _WinHttpSetTimeoutsDart>(
      'WinHttpSetTimeouts',
    );
    _winHttpConnect =
        lib.lookupFunction<_WinHttpConnectNative, _WinHttpConnectDart>(
      'WinHttpConnect',
    );
    _winHttpOpenRequest =
        lib.lookupFunction<_WinHttpOpenRequestNative, _WinHttpOpenRequestDart>(
      'WinHttpOpenRequest',
    );
    _winHttpSetOption =
        lib.lookupFunction<_WinHttpSetOptionNative, _WinHttpSetOptionDart>(
      'WinHttpSetOption',
    );
    _winHttpAddRequestHeaders = lib.lookupFunction<
        _WinHttpAddRequestHeadersNative,
        _WinHttpAddRequestHeadersDart>('WinHttpAddRequestHeaders');
    _winHttpSendRequest =
        lib.lookupFunction<_WinHttpSendRequestNative, _WinHttpSendRequestDart>(
      'WinHttpSendRequest',
    );
    _winHttpReceiveResponse = lib.lookupFunction<_WinHttpReceiveResponseNative,
        _WinHttpReceiveResponseDart>('WinHttpReceiveResponse');
    _winHttpQueryHeaders = lib.lookupFunction<_WinHttpQueryHeadersNative,
        _WinHttpQueryHeadersDart>('WinHttpQueryHeaders');
    _winHttpQueryDataAvailable = lib.lookupFunction<
        _WinHttpQueryDataAvailableNative,
        _WinHttpQueryDataAvailableDart>('WinHttpQueryDataAvailable');
    _winHttpReadData =
        lib.lookupFunction<_WinHttpReadDataNative, _WinHttpReadDataDart>(
      'WinHttpReadData',
    );
    _winHttpCloseHandle =
        lib.lookupFunction<_WinHttpCloseHandleNative, _WinHttpCloseHandleDart>(
      'WinHttpCloseHandle',
    );
    _lib = lib;
  }

  /// Validates that [rawUrl] is a safe public `http://` or `https://` URL and
  /// rejects local/private network targets to prevent SSRF from untrusted JS
  /// rules. Set [allowLoopbackForTest] only in unit tests.
  static Uri validatePublicHttpUri(
    String rawUrl, {
    bool allowLoopbackForTest = false,
  }) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError('无效的网络请求地址: $rawUrl');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw StateError('沙箱安全拦截：仅允许 http/https 请求（拒绝 $scheme://）');
    }

    final host = uri.host.toLowerCase();
    final isLoopback = host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host.endsWith('.localhost');
    if (isLoopback) {
      if (allowLoopbackForTest) return uri;
      throw StateError('沙箱安全拦截：禁止脚本访问本机环回地址 ($host)');
    }

    if (host.endsWith('.local') || host.endsWith('.internal')) {
      throw StateError('沙箱安全拦截：禁止脚本访问内网域名 ($host)');
    }

    final ip = InternetAddress.tryParse(host);
    if (ip != null && _isPrivateOrReservedIp(ip)) {
      throw StateError('沙箱安全拦截：禁止脚本访问私有/保留网段 ($host)');
    }

    return uri;
  }

  static bool _isPrivateOrReservedIp(InternetAddress addr) {
    final bytes = addr.rawAddress;
    if (addr.type == InternetAddressType.IPv4 && bytes.length == 4) {
      final a = bytes[0];
      final b = bytes[1];
      if (a == 0) return true; // 0.0.0.0/8
      if (a == 10) return true; // 10.0.0.0/8
      if (a == 100 && b >= 64 && b <= 127) return true; // 100.64.0.0/10 CGNAT
      if (a == 127) return true; // 127.0.0.0/8 loopback
      if (a == 169 && b == 254) return true; // 169.254.0.0/16 link-local / metadata
      if (a == 172 && b >= 16 && b <= 31) return true; // 172.16.0.0/12
      if (a == 192 && b == 168) return true; // 192.168.0.0/16
      if (a >= 224) return true; // multicast & reserved
      return false;
    }
    if (addr.type == InternetAddressType.IPv6 && bytes.length == 16) {
      final allZeroExceptLast =
          bytes.sublist(0, 15).every((v) => v == 0) && (bytes[15] == 0 || bytes[15] == 1);
      if (allZeroExceptLast) return true; // :: or ::1
      if ((bytes[0] & 0xfe) == 0xfc) return true; // fc00::/7 unique local
      if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true; // fe80::/10 link-local
      if (bytes[0] == 0xff) return true; // multicast
      // IPv4-mapped IPv6 ::ffff:a.b.c.d
      final isV4Mapped = bytes.sublist(0, 10).every((v) => v == 0) &&
          bytes[10] == 0xff &&
          bytes[11] == 0xff;
      if (isV4Mapped) {
        final v4 = InternetAddress.fromRawAddress(
          Uint8List.fromList(bytes.sublist(12, 16)),
        );
        return _isPrivateOrReservedIp(v4);
      }
      return false;
    }
    return true;
  }

  /// Executes a synchronous HTTP/HTTPS request with SSRF validation on every
  /// redirect hop and returns decoded response text, status code, headers,
  /// and whether the payload was decoded losslessly as binary latin1.
  static ({
    int statusCode,
    String body,
    String finalUrl,
    Map<String, String> headers,
    bool isBinary,
  }) fetchTextSync({
    required String url,
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    String charsetHint = '',
    String? manualProxy,
    bool followSystemProxy = true,
    bool followRedirects = true,
    int? timeoutMs,
    bool allowLoopbackForTest = false,
  }) {
    _ensureLoaded();

    var currentUrl = url;
    var currentMethod = method.trim().toUpperCase();
    var currentBody = body;

    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final uri = validatePublicHttpUri(
        currentUrl,
        allowLoopbackForTest: allowLoopbackForTest,
      );
      final resp = _singleRequestSync(
        uri: uri,
        method: currentMethod,
        body: currentBody,
        headers: headers,
        manualProxy: manualProxy,
        followSystemProxy: followSystemProxy,
        timeoutMs: timeoutMs,
      );

      final isRedirect = resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308;
      if (followRedirects &&
          isRedirect &&
          resp.location != null &&
          resp.location!.isNotEmpty) {
        final nextUri = uri.resolve(resp.location!);
        currentUrl = nextUri.toString();
        if (resp.statusCode == 303) {
          currentMethod = 'GET';
          currentBody = null;
        } else if ((resp.statusCode == 301 || resp.statusCode == 302) &&
            currentMethod == 'POST') {
          final isUpgrade = nextUri.path == uri.path &&
              (uri.scheme == 'http' && nextUri.scheme == 'https' ||
                  nextUri.host.toLowerCase() == uri.host.toLowerCase());
          if (!isUpgrade) {
            currentMethod = 'GET';
            currentBody = null;
          }
        }
        continue;
      }

      final ct = resp.headers['content-type'] ?? '';
      final binary = _isBinaryPayload(resp.bytes, ct);
      final text = binary
          ? latin1.decode(resp.bytes)
          : _decodeBytes(resp.bytes, charsetHint);
      return (
        statusCode: resp.statusCode,
        body: text,
        finalUrl: uri.toString(),
        headers: resp.headers,
        isBinary: binary,
      );
    }
    throw StateError('HTTP 重定向次数过多 (> $_maxRedirects)');
  }

  static ({
    int statusCode,
    Uint8List bytes,
    String? location,
    Map<String, String> headers,
  }) _singleRequestSync({
    required Uri uri,
    required String method,
    String? body,
    required Map<String, String> headers,
    String? manualProxy,
    required bool followSystemProxy,
    int? timeoutMs,
  }) {
    final proxyHostPort = WindowsProxyResolver.resolveProxyHostPort(
      uri,
      manualProxy: manualProxy,
      followSystemProxy: followSystemProxy,
    );

    final ua = headers.entries
            .where((e) => e.key.toLowerCase() == 'user-agent')
            .map((e) => e.value)
            .firstOrNull ??
        _defaultUserAgent;

    Pointer<Void> hSession = nullptr;
    Pointer<Void> hConnect = nullptr;
    Pointer<Void> hRequest = nullptr;

    try {
      return using((arena) {
        final uaPtr = ua.toNativeUtf16(allocator: arena);
        final proxyPtr = proxyHostPort != null
            ? proxyHostPort.toNativeUtf16(allocator: arena)
            : nullptr;
        hSession = _winHttpOpen(
          uaPtr,
          proxyHostPort != null ? _accessTypeNamedProxy : _accessTypeNoProxy,
          proxyPtr,
          nullptr,
          0,
        );
        if (hSession == nullptr) {
          throw StateError('WinHttpOpen 失败');
        }
        if (timeoutMs != null && timeoutMs > 0) {
          final clamped = timeoutMs.clamp(800, 15000);
          _winHttpSetTimeouts(
            hSession,
            clamped.clamp(800, 4000),
            clamped,
            clamped,
            clamped,
          );
        } else {
          _winHttpSetTimeouts(hSession, 4000, 6000, 6000, 10000);
        }

        final hostPtr = uri.host.toNativeUtf16(allocator: arena);
        final port = uri.hasPort
            ? uri.port
            : (uri.scheme.toLowerCase() == 'https' ? 443 : 80);
        hConnect = _winHttpConnect(hSession, hostPtr, port, 0);
        if (hConnect == nullptr) {
          throw StateError('WinHttpConnect 失败 (${uri.host}:$port)');
        }

        final pathWithQuery = uri.path.isEmpty
            ? (uri.hasQuery ? '/?${uri.query}' : '/')
            : (uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path);
        final verbPtr = method.toNativeUtf16(allocator: arena);
        final objectPtr = pathWithQuery.toNativeUtf16(allocator: arena);
        final flags = uri.scheme.toLowerCase() == 'https' ? _flagSecure : 0;
        hRequest = _winHttpOpenRequest(
          hConnect,
          verbPtr,
          objectPtr,
          nullptr,
          nullptr,
          nullptr,
          flags,
        );
        if (hRequest == nullptr) {
          throw StateError('WinHttpOpenRequest 失败');
        }

        // Disable automatic redirects so every hop passes SSRF validation.
        final redirOpt = arena<Uint32>()..value = _redirectPolicyNever;
        _winHttpSetOption(
          hRequest,
          _optionRedirectPolicy,
          redirOpt.cast(),
          sizeOf<Uint32>(),
        );

        // Enable gzip/deflate decompression transparently.
        final decompOpt = arena<Uint32>()..value = _decompressionAll;
        _winHttpSetOption(
          hRequest,
          _optionDecompression,
          decompOpt.cast(),
          sizeOf<Uint32>(),
        );

        final headerLines = StringBuffer();
        var hasContentType = false;
        headers.forEach((k, v) {
          final lower = k.toLowerCase();
          if (lower == 'user-agent' ||
              lower == 'content-length' ||
              lower == 'host') {
            return;
          }
          if (lower == 'content-type') hasContentType = true;
          headerLines.write('$k: $v\r\n');
        });

        Uint8List? bodyBytes;
        if (method == 'POST' && body != null) {
          bodyBytes = Uint8List.fromList(utf8.encode(body));
          if (!hasContentType) {
            final trimmed = body.trimLeft();
            final ct = (trimmed.startsWith('{') || trimmed.startsWith('['))
                ? 'application/json; charset=utf-8'
                : 'application/x-www-form-urlencoded; charset=utf-8';
            headerLines.write('Content-Type: $ct\r\n');
          }
        }

        if (headerLines.isNotEmpty) {
          final hStr = headerLines.toString();
          final hPtr = hStr.toNativeUtf16(allocator: arena);
          _winHttpAddRequestHeaders(
            hRequest,
            hPtr,
            hStr.length,
            _addReqAddReplace,
          );
        }

        Pointer<Void> optPtr = nullptr;
        var bodyLen = 0;
        if (bodyBytes != null && bodyBytes.isNotEmpty) {
          bodyLen = bodyBytes.length;
          final rawBuf = arena<Uint8>(bodyLen);
          rawBuf.asTypedList(bodyLen).setAll(0, bodyBytes);
          optPtr = rawBuf.cast();
        }

        final sent = _winHttpSendRequest(
          hRequest,
          nullptr,
          0,
          optPtr,
          bodyLen,
          bodyLen,
          0,
        );
        if (sent == 0) {
          throw StateError('网络请求发送失败 (${uri.host})');
        }
        final received = _winHttpReceiveResponse(hRequest, nullptr);
        if (received == 0) {
          throw StateError('网络响应接收失败 (${uri.host})');
        }

        final statusCodePtr = arena<Uint32>();
        final statusSizePtr = arena<Uint32>()..value = sizeOf<Uint32>();
        _winHttpQueryHeaders(
          hRequest,
          _queryStatusCodeNumber,
          nullptr,
          statusCodePtr.cast(),
          statusSizePtr,
          nullptr,
        );
        final statusCode = statusCodePtr.value;

        String? location;
        final locLenPtr = arena<Uint32>()..value = 0;
        _winHttpQueryHeaders(
          hRequest,
          _queryLocation,
          nullptr,
          nullptr,
          locLenPtr,
          nullptr,
        );
        if (locLenPtr.value > 2 && locLenPtr.value <= 8192) {
          final locBuf = arena<Uint8>(locLenPtr.value);
          final ok = _winHttpQueryHeaders(
            hRequest,
            _queryLocation,
            nullptr,
            locBuf.cast(),
            locLenPtr,
            nullptr,
          );
          if (ok != 0) {
            location = locBuf.cast<Utf16>().toDartString().trim();
          }
        }

        final respHeaders = <String, String>{};
        final rawHdrLenPtr = arena<Uint32>()..value = 0;
        _winHttpQueryHeaders(
          hRequest,
          _queryRawHeadersCrlf,
          nullptr,
          nullptr,
          rawHdrLenPtr,
          nullptr,
        );
        if (rawHdrLenPtr.value > 2 && rawHdrLenPtr.value <= 65536) {
          final rawHdrBuf = arena<Uint8>(rawHdrLenPtr.value);
          final ok = _winHttpQueryHeaders(
            hRequest,
            _queryRawHeadersCrlf,
            nullptr,
            rawHdrBuf.cast(),
            rawHdrLenPtr,
            nullptr,
          );
          if (ok != 0) {
            final rawText = rawHdrBuf.cast<Utf16>().toDartString();
            for (final line in rawText.split(RegExp(r'\r?\n'))) {
              final colon = line.indexOf(':');
              if (colon <= 0) continue;
              final k = line.substring(0, colon).trim().toLowerCase();
              final v = line.substring(colon + 1).trim();
              if (k.isEmpty) continue;
              if (respHeaders.containsKey(k)) {
                respHeaders[k] = '${respHeaders[k]}; $v';
              } else {
                respHeaders[k] = v;
              }
            }
          }
        }

        final out = BytesBuilder(copy: false);
        if (method != 'HEAD') {
          final ct = (respHeaders['content-type'] ?? '').toLowerCase();
          final isMediaStream = ct.startsWith('audio/') || ct.startsWith('video/');
          final availPtr = arena<Uint32>();
          final readPtr = arena<Uint32>();
          var totalRead = 0;

          while (true) {
            availPtr.value = 0;
            if (_winHttpQueryDataAvailable(hRequest, availPtr) == 0) break;
            final avail = availPtr.value;
            if (avail == 0) break;
            var chunkLen = avail > 65536 ? 65536 : avail;
            if (isMediaStream && totalRead + chunkLen > _maxBinaryProbeBytes) {
              chunkLen = _maxBinaryProbeBytes - totalRead;
              if (chunkLen <= 0) break;
            }
            final chunkBuf = calloc<Uint8>(chunkLen);
            try {
              readPtr.value = 0;
              if (_winHttpReadData(
                    hRequest,
                    chunkBuf.cast(),
                    chunkLen,
                    readPtr,
                  ) ==
                  0) {
                break;
              }
              final got = readPtr.value;
              if (got == 0) break;
              totalRead += got;
              if (!isMediaStream && totalRead > _maxResponseBytes) {
                throw StateError('脚本网络响应超出 8 MB 安全上限');
              }
              out.add(Uint8List.fromList(chunkBuf.asTypedList(got)));
              if (isMediaStream && totalRead >= _maxBinaryProbeBytes) {
                break;
              }
            } finally {
              calloc.free(chunkBuf);
            }
          }
        }

        return (
          statusCode: statusCode,
          bytes: out.takeBytes(),
          location: location,
          headers: respHeaders,
        );
      });
    } finally {
      if (hRequest != nullptr) _winHttpCloseHandle(hRequest);
      if (hConnect != nullptr) _winHttpCloseHandle(hConnect);
      if (hSession != nullptr) _winHttpCloseHandle(hSession);
    }
  }

  static bool _isBinaryPayload(Uint8List bytes, String contentType) {
    final ct = contentType.trim().toLowerCase();
    if (ct.startsWith('audio/') ||
        ct.startsWith('video/') ||
        ct.startsWith('image/') ||
        ct.startsWith('application/octet-stream') ||
        ct.startsWith('binary/octet-stream')) {
      return true;
    }
    if (bytes.length >= 4) {
      final b0 = bytes[0];
      final b1 = bytes[1];
      final b2 = bytes[2];
      final b3 = bytes[3];
      // MP3 ID3 tag ("ID3") or MPEG frame sync (0xFF 0xE0..0xFF)
      if (b0 == 0x49 && b1 == 0x44 && b2 == 0x33) return true;
      if (b0 == 0xFF && (b1 & 0xE0) == 0xE0 && (b1 & 0x06) != 0) return true;
      // FLAC ("fLaC"), Ogg ("OggS"), WAV/RIFF ("RIFF"), PNG, JPEG
      if (b0 == 0x66 && b1 == 0x4C && b2 == 0x61 && b3 == 0x43) return true;
      if (b0 == 0x4F && b1 == 0x67 && b2 == 0x67 && b3 == 0x53) return true;
      if (b0 == 0x52 && b1 == 0x49 && b2 == 0x46 && b3 == 0x46) return true;
      if (b0 == 0x89 && b1 == 0x50 && b2 == 0x4E && b3 == 0x47) return true;
      if (b0 == 0xFF && b1 == 0xD8 && b2 == 0xFF) return true;
      // MP4/M4A ISO BMFF ("ftyp" at byte offset 4)
      if (bytes.length >= 8 &&
          bytes[4] == 0x66 &&
          bytes[5] == 0x74 &&
          bytes[6] == 0x79 &&
          bytes[7] == 0x70) {
        return true;
      }
    }
    return false;
  }

  static String _decodeBytes(Uint8List rawBytes, String charsetHint) {
    if (rawBytes.isEmpty) return '';
    final cs = charsetHint.trim().toLowerCase();
    if (cs == 'utf-8' || cs == 'utf8') {
      return utf8.decode(rawBytes, allowMalformed: true);
    }
    if (cs == 'gbk' || cs == 'gb2312' || cs == 'gb18030') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.gbk,
      ).text;
    }
    if (cs == 'big5') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.big5,
      ).text;
    }
    if (cs == 'shift-jis' || cs == 'shift_jis' || cs == 'sjis') {
      return TextEncodingDetector.decodeWithEncoding(
        rawBytes,
        TextEncoding.shiftJis,
      ).text;
    }
    return TextEncodingDetector.decodeBytes(rawBytes).text;
  }
}

typedef _WinHttpOpenNative = Pointer<Void> Function(
  Pointer<Utf16>,
  Uint32,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Uint32,
);
typedef _WinHttpOpenDart = Pointer<Void> Function(
  Pointer<Utf16>,
  int,
  Pointer<Utf16>,
  Pointer<Utf16>,
  int,
);

typedef _WinHttpSetTimeoutsNative = Int32 Function(
  Pointer<Void>,
  Int32,
  Int32,
  Int32,
  Int32,
);
typedef _WinHttpSetTimeoutsDart = int Function(
  Pointer<Void>,
  int,
  int,
  int,
  int,
);

typedef _WinHttpConnectNative = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf16>,
  Uint16,
  Uint32,
);
typedef _WinHttpConnectDart = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf16>,
  int,
  int,
);

typedef _WinHttpOpenRequestNative = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Pointer<Utf16>>,
  Uint32,
);
typedef _WinHttpOpenRequestDart = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Pointer<Utf16>>,
  int,
);

typedef _WinHttpSetOptionNative = Int32 Function(
  Pointer<Void>,
  Uint32,
  Pointer<Void>,
  Uint32,
);
typedef _WinHttpSetOptionDart = int Function(
  Pointer<Void>,
  int,
  Pointer<Void>,
  int,
);

typedef _WinHttpAddRequestHeadersNative = Int32 Function(
  Pointer<Void>,
  Pointer<Utf16>,
  Uint32,
  Uint32,
);
typedef _WinHttpAddRequestHeadersDart = int Function(
  Pointer<Void>,
  Pointer<Utf16>,
  int,
  int,
);

typedef _WinHttpSendRequestNative = Int32 Function(
  Pointer<Void>,
  Pointer<Utf16>,
  Uint32,
  Pointer<Void>,
  Uint32,
  Uint32,
  IntPtr,
);
typedef _WinHttpSendRequestDart = int Function(
  Pointer<Void>,
  Pointer<Utf16>,
  int,
  Pointer<Void>,
  int,
  int,
  int,
);

typedef _WinHttpReceiveResponseNative = Int32 Function(
  Pointer<Void>,
  Pointer<Void>,
);
typedef _WinHttpReceiveResponseDart = int Function(
  Pointer<Void>,
  Pointer<Void>,
);

typedef _WinHttpQueryHeadersNative = Int32 Function(
  Pointer<Void>,
  Uint32,
  Pointer<Utf16>,
  Pointer<Void>,
  Pointer<Uint32>,
  Pointer<Uint32>,
);
typedef _WinHttpQueryHeadersDart = int Function(
  Pointer<Void>,
  int,
  Pointer<Utf16>,
  Pointer<Void>,
  Pointer<Uint32>,
  Pointer<Uint32>,
);

typedef _WinHttpQueryDataAvailableNative = Int32 Function(
  Pointer<Void>,
  Pointer<Uint32>,
);
typedef _WinHttpQueryDataAvailableDart = int Function(
  Pointer<Void>,
  Pointer<Uint32>,
);

typedef _WinHttpReadDataNative = Int32 Function(
  Pointer<Void>,
  Pointer<Void>,
  Uint32,
  Pointer<Uint32>,
);
typedef _WinHttpReadDataDart = int Function(
  Pointer<Void>,
  Pointer<Void>,
  int,
  Pointer<Uint32>,
);

typedef _WinHttpCloseHandleNative = Int32 Function(Pointer<Void>);
typedef _WinHttpCloseHandleDart = int Function(Pointer<Void>);
