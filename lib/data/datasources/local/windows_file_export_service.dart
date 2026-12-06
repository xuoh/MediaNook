import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../domain/datasources/platform_services.dart';

/// Windows implementation of [DesktopFileExportService] isolating filesystem
/// writes for video screenshots and reading-notes exports inside `lib/data/`.
class WindowsFileExportService implements DesktopFileExportService {
  WindowsFileExportService({required this.fallbackDataDir});

  final String fallbackDataDir;

  @override
  String get defaultScreenshotDirectory {
    final userProfile = Platform.environment['USERPROFILE']?.trim();
    if (userProfile != null && userProfile.isNotEmpty) {
      return p.join(userProfile, 'Pictures', 'MediaNook');
    }
    return p.join(fallbackDataDir, 'screenshots');
  }

  static String sanitizeFileStem(String raw, {String fallback = 'MediaNook'}) {
    final cleaned = raw
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned;
  }

  @override
  Future<String> saveVideoScreenshot({
    required Uint8List pngBytes,
    required String suggestedBaseName,
    String? customDirectory,
  }) async {
    final targetDirPath = (customDirectory != null &&
            customDirectory.trim().isNotEmpty)
        ? customDirectory.trim()
        : defaultScreenshotDirectory;
    final dir = Directory(targetDirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final stem = sanitizeFileStem(suggestedBaseName, fallback: 'screenshot');
    final now = DateTime.now();
    final ts =
        '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    var candidate = p.join(dir.path, '${stem}_$ts.png');
    var suffix = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir.path, '${stem}_${ts}_$suffix.png');
      suffix++;
    }

    await File(candidate).writeAsBytes(pngBytes, flush: true);
    return candidate;
  }

  @override
  Future<void> writeUtf8File(String nativeFilePath, String content) async {
    final file = File(nativeFilePath);
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsString(content, encoding: utf8, flush: true);
  }

  @override
  Future<void> saveBinaryFile(String nativeFilePath, Uint8List bytes) async {
    final file = File(nativeFilePath);
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
  }
}
