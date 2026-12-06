import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../../domain/datasources/desktop_host_service.dart';
import '../../storage/app_file_logger.dart';
import '../remote/windows_proxy_resolver.dart';

/// Windows implementation of [DesktopHostService] bridging the native
/// `com.medianook/desktop_host` Win32 MethodChannel (single-instance CLI
/// forwarding + `Shell_NotifyIconW` system tray), [AppFileLogger], and optional
/// on-demand GitHub / JSON update checks.
class WindowsDesktopHostService implements DesktopHostService {
  WindowsDesktopHostService({
    required this.initialLaunchArgs,
    required this.logger,
  }) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel = MethodChannel(
    'com.medianook/desktop_host',
  );

  final AppFileLogger logger;

  @override
  final List<String> initialLaunchArgs;

  final StreamController<List<String>> _launchCtrl =
      StreamController<List<String>>.broadcast();
  final StreamController<DesktopTrayAction> _trayCtrl =
      StreamController<DesktopTrayAction>.broadcast();

  @override
  Stream<List<String>> get externalLaunchFiles => _launchCtrl.stream;

  @override
  Stream<DesktopTrayAction> get trayActions => _trayCtrl.stream;

  @override
  String get logDirectoryPath => logger.logDirectoryPath;

  @override
  String get logFilePath => logger.logFilePath;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onLaunchFiles':
        final raw = call.arguments;
        if (raw is List) {
          final paths = raw
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
          if (paths.isNotEmpty && !_launchCtrl.isClosed) {
            _launchCtrl.add(paths);
          }
        }
        return null;
      case 'onTrayAction':
        final raw = call.arguments as String? ?? '';
        final action = switch (raw) {
          'showWindow' => DesktopTrayAction.showWindow,
          'playPause' => DesktopTrayAction.playPause,
          'previous' => DesktopTrayAction.previous,
          'next' => DesktopTrayAction.next,
          'exit' => DesktopTrayAction.exit,
          _ => null,
        };
        if (action != null && !_trayCtrl.isClosed) {
          _trayCtrl.add(action);
        }
        return null;
    }
    return null;
  }

  @override
  Future<void> updateTrayState({
    required bool visible,
    required String tooltip,
    required bool isPlaying,
    required DesktopTrayLabels labels,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateTrayState', {
        'visible': visible,
        'tooltip': tooltip,
        'isPlaying': isPlaying,
        'labels': labels.toMap(),
      });
    } catch (_) {
      // Ignore on unsupported / headless platforms.
    }
  }

  @override
  Future<void> hideToTray() async {
    try {
      await _channel.invokeMethod<void>('hideToTray');
    } catch (_) {}
  }

  @override
  Future<void> restoreFromTray() async {
    try {
      await _channel.invokeMethod<void>('restoreFromTray');
    } catch (_) {}
  }

  @override
  Future<void> exitApplication() async {
    try {
      await _channel.invokeMethod<void>('exitApp');
    } catch (_) {}
  }

  @override
  Future<void> writeLog(
    String level,
    String source,
    String message, [
    StackTrace? stackTrace,
  ]) =>
      logger.write(level, source, message, stackTrace);

  @override
  Future<String> readRecentLogTail({int maxBytes = 64 * 1024}) =>
      logger.readTail(maxBytes: maxBytes);

  @override
  Future<void> openLogsFolder() async {
    final dir = Directory(logger.logDirectoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await Process.start(
      'explorer.exe',
      [dir.path],
      mode: ProcessStartMode.detached,
    );
  }

  @override
  Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
      throw const FormatException('Only HTTP(S) URLs can be opened externally');
    }
    await Process.start(
      'explorer.exe',
      [uri.toString()],
      mode: ProcessStartMode.detached,
    );
  }

  /// Resolves a GitHub `owner/repo` slug or direct HTTP(S) releases JSON URL.
  static Uri resolveUpdateEndpoint(String rawSource) {
    final trimmed = rawSource.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Empty update source');
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.parse(trimmed);
      if (uri.host.isEmpty) {
        throw const FormatException('Invalid update URL');
      }
      return uri;
    }
    final repoSlug = trimmed.replaceAll(RegExp(r'^/+|/+$'), '');
    if (!RegExp(r'^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$').hasMatch(repoSlug)) {
      throw const FormatException(
        'Expected "owner/repo" or an HTTP(S) releases JSON URL',
      );
    }
    return Uri.https('api.github.com', '/repos/$repoSlug/releases/latest');
  }

  @override
  Future<AppUpdateCheckResult> checkForUpdate({
    required String currentVersion,
    required String source,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    final uri = resolveUpdateEndpoint(source);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    WindowsProxyResolver.configureHttpClient(
      client,
      manualProxy: httpProxy,
      followSystemProxy: followSystemProxy,
    );
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'MediaNook/$currentVersion');
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('HTTP ${resp.statusCode} (${uri.host})');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid release manifest JSON');
      }
      final rawTag = (decoded['tag_name'] ?? decoded['version'] ?? '')
          .toString()
          .trim();
      if (rawTag.isEmpty) {
        throw const FormatException('Missing tag_name / version field');
      }
      final cleanLatest =
          rawTag.startsWith('v') || rawTag.startsWith('V')
              ? rawTag.substring(1)
              : rawTag;
      final url = (decoded['html_url'] ?? decoded['url'] ?? '')
          .toString()
          .trim();
      final notes = (decoded['body'] ?? decoded['notes'] ?? '')
          .toString()
          .trim();
      final hasUpdate = compareSemanticVersions(currentVersion, cleanLatest) < 0;
      return AppUpdateCheckResult(
        currentVersion: currentVersion,
        latestVersion: cleanLatest,
        hasUpdate: hasUpdate,
        releaseUrl: url.isNotEmpty ? url : null,
        releaseNotes: notes.isNotEmpty ? notes : null,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<bool> openDetachedWindow(DetachedWindowLaunchSpec spec) async {
    try {
      await Process.start(
        Platform.resolvedExecutable,
        spec.toCliArgs(),
        mode: ProcessStartMode.detached,
      );
      return true;
    } catch (e, st) {
      unawaited(logger.write('ERROR', 'MultiWindow', 'Spawn failed: $e', st));
      return false;
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_launchCtrl.close());
    unawaited(_trayCtrl.close());
  }
}
