import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/datasources/desktop_host_service.dart';

/// Rotating UTF-8 diagnostic & crash file logger persisted under
/// `<dataDir>/logs/medianook.log` (automatically rotates to `medianook.log.1`
/// when exceeding [maxFileBytes] and redacts any credentials/tokens).
class AppFileLogger {
  AppFileLogger({
    required String dataDirectoryPath,
    this.maxFileBytes = 2 * 1024 * 1024,
  }) : logDirectoryPath = p.join(dataDirectoryPath, 'logs');

  final String logDirectoryPath;
  final int maxFileBytes;

  String get logFilePath => p.join(logDirectoryPath, 'medianook.log');
  String get backupLogFilePath => p.join(logDirectoryPath, 'medianook.log.1');

  Future<void> _writeChain = Future<void>.value();

  Future<void> write(
    String level,
    String source,
    String message, [
    StackTrace? stackTrace,
  ]) {
    final ts = DateTime.now().toUtc().toIso8601String();
    final safeMsg = sanitizeLogMessage(message.trim());
    final safeStack =
        stackTrace != null ? '\n${sanitizeLogMessage(stackTrace.toString().trim())}' : '';
    final line = '[$ts] [$level] [$source] $safeMsg$safeStack\n';

    _writeChain = _writeChain.then((_) => _appendLine(line)).catchError((_) {});
    return _writeChain;
  }

  Future<void> _appendLine(String line) async {
    final dir = Directory(logDirectoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(logFilePath);
    if (await file.exists()) {
      final stat = await file.stat();
      if (stat.size + line.length > maxFileBytes) {
        final backup = File(backupLogFilePath);
        try {
          if (await backup.exists()) {
            await backup.delete();
          }
          await file.rename(backupLogFilePath);
        } catch (_) {}
      }
    }
    await file.writeAsString(
      line,
      mode: FileMode.append,
      encoding: utf8,
      flush: true,
    );
  }

  /// Reads up to the last [maxBytes] of the active diagnostic log file.
  Future<String> readTail({int maxBytes = 64 * 1024}) async {
    await _writeChain;
    final file = File(logFilePath);
    if (!await file.exists()) return '';
    try {
      final len = await file.length();
      if (len <= 0) return '';
      if (len <= maxBytes) {
        return await file.readAsString(encoding: utf8);
      }
      final raf = await file.open(mode: FileMode.read);
      try {
        await raf.setPosition(len - maxBytes);
        final bytes = await raf.read(maxBytes);
        final decoded = utf8.decode(bytes, allowMalformed: true);
        final firstNewline = decoded.indexOf('\n');
        return firstNewline >= 0
            ? decoded.substring(firstNewline + 1)
            : decoded;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return '';
    }
  }
}
