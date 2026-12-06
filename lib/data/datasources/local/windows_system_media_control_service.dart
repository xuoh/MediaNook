import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../../domain/datasources/system_media_control_service.dart';

/// Bridges native Win32 `WM_APPCOMMAND` (hardware media keys & mouse side
/// Back/Forward buttons) and Windows 10/11 `SystemMediaTransportControls`
/// (SMTC) over the `com.medianook/system_controls` MethodChannel.
class WindowsSystemMediaControlService implements SystemMediaControlService {
  WindowsSystemMediaControlService({
    this.resolveCoverPath,
  }) {
    _channel.setMethodCallHandler(_handleCall);
  }

  static const MethodChannel _channel =
      MethodChannel('com.medianook/system_controls');

  final String? Function(String cacheKey)? resolveCoverPath;
  final StreamController<SystemMediaCommand> _controller =
      StreamController<SystemMediaCommand>.broadcast();

  SystemMediaPlaybackState? _lastSentState;

  @override
  Stream<SystemMediaCommand> get onCommand => _controller.stream;

  /// Parses raw command strings emitted by the Windows runner into typed
  /// [SystemMediaCommand] values (exposed for deterministic unit testing).
  static SystemMediaCommand? parseCommand(String? raw) {
    return switch (raw?.trim()) {
      'play' => SystemMediaCommand.play,
      'pause' => SystemMediaCommand.pause,
      'playPause' => SystemMediaCommand.playPause,
      'stop' => SystemMediaCommand.stop,
      'next' => SystemMediaCommand.next,
      'previous' => SystemMediaCommand.previous,
      'navigateBack' => SystemMediaCommand.navigateBack,
      'navigateForward' => SystemMediaCommand.navigateForward,
      _ => null,
    };
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != 'onSystemCommand') return;
    final cmd = parseCommand(call.arguments as String?);
    if (cmd != null && !_controller.isClosed) {
      _controller.add(cmd);
    }
  }

  @override
  Future<void> updatePlaybackState(SystemMediaPlaybackState state) async {
    if (!state.hasActiveMedia) {
      await clearPlaybackState();
      return;
    }
    if (_lastSentState == state) return;
    _lastSentState = state;

    String? coverPath;
    final key = state.coverCacheKey;
    if (key != null && key.isNotEmpty) {
      final candidate = resolveCoverPath?.call(key);
      if (candidate != null && candidate.isNotEmpty) {
        try {
          if (File(candidate).existsSync()) {
            coverPath = candidate;
          }
        } catch (_) {}
      }
    }

    try {
      await _channel.invokeMethod<void>('updateMetadata', <String, Object?>{
        'isPlaying': state.isPlaying,
        'title': state.title,
        'artist': state.artist,
        'album': state.album,
        'coverPath': coverPath ?? '',
        'canNext': state.canNext,
        'canPrevious': state.canPrevious,
        'isVideo': state.isVideo,
      });
    } on MissingPluginException {
      // Headless / test environment without Windows runner channel attached.
    } catch (_) {}
  }

  @override
  Future<void> clearPlaybackState() async {
    if (_lastSentState == SystemMediaPlaybackState.empty) return;
    _lastSentState = SystemMediaPlaybackState.empty;
    try {
      await _channel.invokeMethod<void>('clearMetadata');
    } on MissingPluginException {
      // Headless / test environment.
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}
