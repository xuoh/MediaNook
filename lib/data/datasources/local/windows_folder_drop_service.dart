import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/path_exclusion.dart';
import '../../../domain/datasources/folder_drop_service.dart';

/// Receives native Win32 `WM_DROPFILES` paths over `com.medianook/drop_files`
/// and classifies them into local directories, supported standalone media
/// files, and unsupported paths.
class WindowsFolderDropService implements FolderDropService {
  WindowsFolderDropService() {
    _channel.setMethodCallHandler(_handleCall);
  }

  static const MethodChannel _channel = MethodChannel('com.medianook/drop_files');
  final StreamController<DroppedPathsEvent> _controller =
      StreamController<DroppedPathsEvent>.broadcast();

  @override
  Stream<DroppedPathsEvent> get onDropped => _controller.stream;

  /// Classifies raw filesystem paths dropped onto the window (exposed for
  /// deterministic unit testing).
  static DroppedPathsEvent classifyDroppedPaths(Iterable<String> rawPaths) {
    final folders = <String>[];
    final files = <String>[];
    final unsupported = <String>[];

    for (final raw in rawPaths) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      try {
        if (Directory(path).existsSync()) {
          folders.add(path);
        } else if (File(path).existsSync()) {
          final ext = p.extension(path);
          if (isSupportedSingleMediaExtension(ext)) {
            files.add(path);
          } else {
            unsupported.add(path);
          }
        } else {
          unsupported.add(path);
        }
      } catch (_) {
        unsupported.add(path);
      }
    }

    return DroppedPathsEvent(
      folders: folders,
      files: files,
      unsupportedPaths: unsupported,
    );
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != 'onFilesDropped') return;
    final raw = call.arguments;
    if (raw is! List) return;

    final event = classifyDroppedPaths(raw.whereType<String>());
    if (!_controller.isClosed &&
        (event.folders.isNotEmpty ||
            event.files.isNotEmpty ||
            event.unsupportedPaths.isNotEmpty)) {
      _controller.add(event);
    }
  }

  @override
  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}
