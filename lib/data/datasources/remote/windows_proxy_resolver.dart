import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Snapshot of Windows WinINET system proxy settings read from
/// `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`.
class WindowsSystemProxyConfig {
  const WindowsSystemProxyConfig({
    required this.enabled,
    required this.proxyServer,
    this.proxyOverride = '',
  });

  final bool enabled;
  final String proxyServer;
  final String proxyOverride;

  bool get isActive => enabled && proxyServer.trim().isNotEmpty;
}

/// Resolves effective HTTP(S) proxy directives for Dart [HttpClient] and
/// synchronous WinHTTP calls:
///
/// 1. Explicit user-configured `manualProxy` (highest priority);
/// 2. Standard process environment variables (`HTTPS_PROXY` / `HTTP_PROXY`);
/// 3. Windows system proxy (`Internet Settings` registry) when
///    [followSystemProxy] is enabled (with 5-second cache and automatic
///    loopback + `ProxyOverride` bypass).
abstract final class WindowsProxyResolver {
  static const String _internetSettingsSubKey =
      r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  static const Duration _cacheTtl = Duration(seconds: 5);

  static WindowsSystemProxyConfig? _cachedConfig;
  static DateTime? _cachedAt;

  /// Clears the 5-second registry cache (useful in tests or right after proxy
  /// setting updates).
  static void clearCache() {
    _cachedConfig = null;
    _cachedAt = null;
  }

  /// Reads the current Windows system proxy configuration (cached for 5s).
  static WindowsSystemProxyConfig readSystemProxy({bool bypassCache = false}) {
    if (!Platform.isWindows) {
      return const WindowsSystemProxyConfig(enabled: false, proxyServer: '');
    }
    final now = DateTime.now();
    if (!bypassCache &&
        _cachedConfig != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheTtl) {
      return _cachedConfig!;
    }
    try {
      final enabled = _readRegDword(_internetSettingsSubKey, 'ProxyEnable') == 1;
      final server = enabled
          ? (_readRegString(_internetSettingsSubKey, 'ProxyServer') ?? '')
          : '';
      final override = enabled
          ? (_readRegString(_internetSettingsSubKey, 'ProxyOverride') ?? '')
          : '';
      final cfg = WindowsSystemProxyConfig(
        enabled: enabled,
        proxyServer: server.trim(),
        proxyOverride: override.trim(),
      );
      _cachedConfig = cfg;
      _cachedAt = now;
      return cfg;
    } catch (_) {
      return const WindowsSystemProxyConfig(enabled: false, proxyServer: '');
    }
  }

  /// Configures [client.findProxy] using [manualProxy] first, falling back to
  /// environment variables and (on Windows) the system proxy when
  /// [followSystemProxy] is `true`.
  static void configureHttpClient(
    HttpClient client, {
    String? manualProxy,
    bool followSystemProxy = true,
  }) {
    client.findProxy = (uri) => resolveFindProxyDirective(
          uri,
          manualProxy: manualProxy,
          followSystemProxy: followSystemProxy,
        );
  }

  /// Returns a Dart `HttpClient.findProxy` directive (`PROXY host:port` or
  /// `DIRECT`) for [uri].
  static String resolveFindProxyDirective(
    Uri uri, {
    String? manualProxy,
    bool followSystemProxy = true,
    WindowsSystemProxyConfig? systemProxyOverride,
    Map<String, String>? environmentOverride,
  }) {
    final hostPort = resolveProxyHostPort(
      uri,
      manualProxy: manualProxy,
      followSystemProxy: followSystemProxy,
      systemProxyOverride: systemProxyOverride,
      environmentOverride: environmentOverride,
    );
    if (hostPort == null || hostPort.isEmpty) return 'DIRECT';
    return 'PROXY $hostPort';
  }

  /// Resolves the effective `host:port` proxy server for [uri], or `null` if
  /// the request should connect directly.
  static String? resolveProxyHostPort(
    Uri uri, {
    String? manualProxy,
    bool followSystemProxy = true,
    WindowsSystemProxyConfig? systemProxyOverride,
    Map<String, String>? environmentOverride,
  }) {
    final rawManual = manualProxy?.trim() ?? '';
    if (rawManual.isNotEmpty) {
      return _normalizeHostPort(rawManual);
    }

    // Never send loopback requests through automatic environment/system proxies.
    if (isLoopbackHost(uri.host)) return null;

    // Respect explicit HTTP_PROXY / HTTPS_PROXY env vars if present.
    final env = environmentOverride ?? Platform.environment;
    final envDirective = HttpClient.findProxyFromEnvironment(
      uri,
      environment: env,
    );
    if (envDirective != 'DIRECT') {
      final m = RegExp(r'PROXY\s+([^\s;]+)', caseSensitive: false)
          .firstMatch(envDirective);
      if (m != null) {
        final hp = _normalizeHostPort(m.group(1)!);
        if (hp != null) return hp;
      }
    }

    if (!followSystemProxy) return null;

    final sysCfg = systemProxyOverride ?? readSystemProxy();
    if (!sysCfg.isActive) return null;
    if (isHostBypassedByOverride(uri.host, sysCfg.proxyOverride)) {
      return null;
    }

    return parseWindowsProxyServer(
      sysCfg.proxyServer,
      scheme: uri.scheme,
    );
  }

  /// Parses Windows `ProxyServer` strings such as:
  /// - `127.0.0.1:7890`
  /// - `http://127.0.0.1:7890`
  /// - `http=127.0.0.1:7890;https=127.0.0.1:7891;socks=127.0.0.1:7892`
  static String? parseWindowsProxyServer(
    String rawProxyServer, {
    String scheme = 'https',
  }) {
    final trimmed = rawProxyServer.trim();
    if (trimmed.isEmpty) return null;

    if (!trimmed.contains('=')) {
      return _normalizeHostPort(trimmed);
    }

    final byScheme = <String, String>{};
    for (final entry in trimmed.split(';')) {
      final eq = entry.indexOf('=');
      if (eq <= 0) continue;
      final k = entry.substring(0, eq).trim().toLowerCase();
      final v = entry.substring(eq + 1).trim();
      if (k.isNotEmpty && v.isNotEmpty) {
        byScheme[k] = v;
      }
    }

    final lowScheme = scheme.toLowerCase();
    final chosen = byScheme[lowScheme] ??
        (lowScheme == 'https' ? byScheme['http'] : byScheme['https']) ??
        byScheme['http'];
    if (chosen == null) return null;
    return _normalizeHostPort(chosen);
  }

  /// Checks whether [host] matches a Windows `ProxyOverride` semicolon list
  /// (e.g. `localhost;127.*;192.168.*;*.local;<local>`).
  static bool isHostBypassedByOverride(String host, String proxyOverride) {
    final cleanHost = host.trim().toLowerCase();
    if (cleanHost.isEmpty) return true;
    if (isLoopbackHost(cleanHost)) return true;
    if (proxyOverride.trim().isEmpty) return false;

    for (final rawRule in proxyOverride.split(';')) {
      final rule = rawRule.trim().toLowerCase();
      if (rule.isEmpty) continue;
      if (rule == '<local>') {
        if (!cleanHost.contains('.')) return true;
        continue;
      }
      if (rule == cleanHost) return true;
      if (rule.contains('*')) {
        final escaped = RegExp.escape(rule).replaceAll(r'\*', '.*');
        if (RegExp('^$escaped\$', caseSensitive: false).hasMatch(cleanHost)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool isLoopbackHost(String host) {
    final h = host.trim().toLowerCase();
    return h == 'localhost' ||
        h == '127.0.0.1' ||
        h == '::1' ||
        h == '[::1]' ||
        h == '0.0.0.0' ||
        h.startsWith('127.');
  }

  static String? _normalizeHostPort(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.toLowerCase().startsWith('socks')) return null;
    if (!trimmed.contains('://')) {
      trimmed = 'http://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }

  static int _readRegDword(String subKey, String valueName) => using((arena) {
        final data = arena<DWORD>();
        final dataSize = arena<DWORD>()..value = sizeOf<DWORD>();
        final result = RegGetValue(
          HKEY_CURRENT_USER,
          arena.pcwstr(subKey),
          arena.pcwstr(valueName),
          RRF_RT_REG_DWORD,
          null,
          data.cast(),
          dataSize,
        );
        return result == ERROR_SUCCESS ? data.value : 0;
      });

  static String? _readRegString(String subKey, String valueName) =>
      using((arena) {
        final sizeBytes = arena<DWORD>();
        final probe = RegGetValue(
          HKEY_CURRENT_USER,
          arena.pcwstr(subKey),
          arena.pcwstr(valueName),
          RRF_RT_REG_SZ,
          null,
          nullptr,
          sizeBytes,
        );
        if (probe != ERROR_SUCCESS || sizeBytes.value <= 2) return null;
        final buf = arena<Uint8>(sizeBytes.value);
        final res = RegGetValue(
          HKEY_CURRENT_USER,
          arena.pcwstr(subKey),
          arena.pcwstr(valueName),
          RRF_RT_REG_SZ,
          null,
          buf.cast(),
          sizeBytes,
        );
        if (res != ERROR_SUCCESS) return null;
        return buf.cast<Utf16>().toDartString();
      });
}
