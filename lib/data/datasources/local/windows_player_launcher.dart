import 'dart:io';

import '../../../core/errors/app_failure.dart';
import '../../../domain/datasources/platform_services.dart';

/// Launches external video players or opens Explorer on Windows.
class WindowsExternalPlayerLauncher implements ExternalPlayerLauncher {
  const WindowsExternalPlayerLauncher();

  @override
  Future<void> launchVideo(
    String nativeFilePath, {
    String? customPlayerExecutable,
  }) async {
    final file = File(nativeFilePath);
    if (!await file.exists()) {
      throw ExternalPlayerFailure('Video file does not exist: $nativeFilePath');
    }

    final customExe = customPlayerExecutable?.trim() ?? '';
    try {
      if (customExe.isNotEmpty) {
        if (!await File(customExe).exists()) {
          throw ExternalPlayerFailure(
            'Configured external player was not found: $customExe',
          );
        }
        await Process.start(
          customExe,
          [nativeFilePath],
          mode: ProcessStartMode.detached,
        );
      } else {
        // Use Windows shell association via `cmd /c start "" <path>`
        await Process.start(
          'cmd',
          ['/c', 'start', '', nativeFilePath],
          mode: ProcessStartMode.detached,
          runInShell: false,
        );
      }
    } on ExternalPlayerFailure {
      rethrow;
    } catch (e) {
      throw ExternalPlayerFailure('Could not launch player for $nativeFilePath', e);
    }
  }

  @override
  Future<void> openFolderInExplorer(String nativePath) async {
    try {
      final isFile = await File(nativePath).exists();
      if (isFile) {
        await Process.start(
          'explorer.exe',
          ['/select,$nativePath'],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(
          'explorer.exe',
          [nativePath],
          mode: ProcessStartMode.detached,
        );
      }
    } catch (e) {
      throw StorageFailure('Failed to open folder in Explorer: $nativePath', e);
    }
  }
}
