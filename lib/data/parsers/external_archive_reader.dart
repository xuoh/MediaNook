import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_convert/enough_convert.dart';
import 'package:path/path.dart' as p;

/// Detected container signature from file magic bytes (independent of extension,
/// since many `.cbr`/`.cb7` archives in the wild are actually renamed ZIPs).
enum ComicArchiveMagic {
  zip,
  rar,
  sevenZ,
  unknown,
}

ComicArchiveMagic detectComicArchiveMagic(Uint8List header) {
  if (header.length >= 4 &&
      header[0] == 0x50 &&
      header[1] == 0x4B &&
      (header[2] == 0x03 || header[2] == 0x05 || header[2] == 0x07)) {
    return ComicArchiveMagic.zip;
  }
  // RAR4 (`Rar!\x1A\x07\x00`) and RAR5 (`Rar!\x1A\x07\x01\x00`)
  if (header.length >= 6 &&
      header[0] == 0x52 &&
      header[1] == 0x61 &&
      header[2] == 0x72 &&
      header[3] == 0x21 &&
      header[4] == 0x1A &&
      header[5] == 0x07) {
    return ComicArchiveMagic.rar;
  }
  // 7-Zip (`7z\xBC\xAF\x27\x1C`)
  if (header.length >= 6 &&
      header[0] == 0x37 &&
      header[1] == 0x7A &&
      header[2] == 0xBC &&
      header[3] == 0xAF &&
      header[4] == 0x27 &&
      header[5] == 0x1C) {
    return ComicArchiveMagic.sevenZ;
  }
  return ComicArchiveMagic.unknown;
}

class ExternalArchiveEntry {
  const ExternalArchiveEntry({
    required this.name,
    required this.rawName,
    required this.size,
    required this.isDirectory,
  });

  /// Normalized POSIX path without leading `./` or `/`.
  final String name;

  /// Original archive member path as reported by the archiver tool.
  final String rawName;
  final int size;
  final bool isDirectory;
}

class ExtractedArchiveFile {
  const ExtractedArchiveFile({
    required this.relativePosixPath,
    required this.nativeFilePath,
    required this.size,
  });

  final String relativePosixPath;
  final String nativeFilePath;
  final int size;
}

/// Session-scoped extracted archive handle for `.rar` / `.cbr` / `.7z` / `.cb7`
/// comic chapters. Extracting once into a private temporary directory avoids
/// O(N^2) re-decompression on solid archives, preserves full Windows UTF-16
/// Unicode filenames, and verifies every file stays inside the session sandbox.
class ExternalArchiveSession {
  ExternalArchiveSession._({
    required this.tempDirPath,
    required this.files,
  });

  final String tempDirPath;
  final List<ExtractedArchiveFile> files;
  bool _closed = false;

  Future<Uint8List> readFileBytes(ExtractedArchiveFile file) async {
    if (_closed) return Uint8List(0);
    return File(file.nativeFilePath).readAsBytes();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      final dir = Directory(tempDirPath);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

/// Windows multi-backend archive reader for `.rar` / `.cbr` / `.7z` / `.cb7`
/// comic archives:
/// 1. Built-in Windows 11 `bsdtar` (`System32\tar.exe`, libarchive 3.8+) — zero
///    user setup required for `.7z`/`.cb7` and `.rar`/`.cbr`.
/// 2. Optional user-installed `7z.exe` / `7za.exe` (gives lossless UTF-8 TOC
///    listing and handles solid/exotic compression).
/// 3. Optional user-installed `UnRAR.exe` (handles proprietary RAR5 features).
class ExternalArchiveReader {
  ExternalArchiveReader._();

  static const _gbkCodec = GbkCodec(allowInvalid: true);
  static int _tempCounter = 0;

  static String? _cachedTarExe;
  static String? _cachedSevenZipExe;
  static String? _cachedUnrarExe;
  static bool _toolsProbed = false;

  static void _ensureToolsProbed() {
    if (_toolsProbed) return;
    _toolsProbed = true;

    final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final systemTar = p.join(sysRoot, 'System32', 'tar.exe');
    if (File(systemTar).existsSync()) {
      _cachedTarExe = systemTar;
    } else {
      _cachedTarExe = _findOnPath('tar.exe');
    }

    _cachedSevenZipExe = _findExecutable([
      r'C:\Program Files\7-Zip\7z.exe',
      r'C:\Program Files (x86)\7-Zip\7z.exe',
    ], ['7z.exe', '7za.exe']);

    _cachedUnrarExe = _findExecutable([
      r'C:\Program Files\WinRAR\UnRAR.exe',
      r'C:\Program Files (x86)\WinRAR\UnRAR.exe',
    ], ['UnRAR.exe', 'unrar.exe']);
  }

  static String? _findExecutable(
    List<String> standardPaths,
    List<String> pathNames,
  ) {
    for (final candidate in standardPaths) {
      if (File(candidate).existsSync()) return candidate;
    }
    for (final name in pathNames) {
      final hit = _findOnPath(name);
      if (hit != null) return hit;
    }
    return null;
  }

  static String? _findOnPath(String exeName) {
    final pathEnv = Platform.environment['PATH'] ?? '';
    for (final dir in pathEnv.split(';')) {
      final trimmed = dir.trim();
      if (trimmed.isEmpty) continue;
      final candidate = p.join(trimmed, exeName);
      if (File(candidate).existsSync()) return candidate;
    }
    return null;
  }

  /// Decodes raw CLI stdout bytes produced by Windows tools (`bsdtar`/`UnRAR`),
  /// trying strict UTF-8 first before falling back to GBK/Latin1.
  static String decodeCliBytes(List<int> rawBytes) {
    if (rawBytes.isEmpty) return '';
    try {
      return utf8.decode(rawBytes, allowMalformed: false);
    } catch (_) {
      return _gbkCodec.decode(rawBytes);
    }
  }

  /// Escapes `bsdtar` glob wildcards so literal paths with `[tag]`, `*`, or `?`
  /// can be targeted with `tar -xOf`.
  static String escapeBsdtarPattern(String rawMemberPath) {
    final buf = StringBuffer();
    for (var i = 0; i < rawMemberPath.length; i++) {
      final ch = rawMemberPath[i];
      if (ch == r'\' || ch == '*' || ch == '?' || ch == '[' || ch == ']') {
        buf.write(r'\');
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  static String normalizeArchiveEntryName(String raw) {
    var s = raw.trim().replaceAll('\\', '/');
    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    s = s.replaceFirst(RegExp(r'^/+'), '');
    return s;
  }

  /// Parses `7z l -slt -sccUTF-8` technical listing output.
  static List<ExternalArchiveEntry> parseSevenZipSltOutput(String output) {
    final entries = <ExternalArchiveEntry>[];
    final lines = const LineSplitter().convert(output);
    var inEntries = false;
    String? curPath;
    var curSize = 0;
    var curIsDir = false;

    void flush() {
      if (curPath == null) return;
      final norm = normalizeArchiveEntryName(curPath!);
      if (norm.isNotEmpty) {
        final isDir = curIsDir || norm.endsWith('/');
        final clean = isDir ? norm.replaceFirst(RegExp(r'/+$'), '') : norm;
        if (clean.isNotEmpty) {
          entries.add(
            ExternalArchiveEntry(
              name: clean,
              rawName: curPath!,
              size: curSize,
              isDirectory: isDir,
            ),
          );
        }
      }
      curPath = null;
      curSize = 0;
      curIsDir = false;
    }

    for (final line in lines) {
      if (line.trim() == '----------') {
        inEntries = true;
        continue;
      }
      if (!inEntries) continue;
      if (line.trim().isEmpty) {
        flush();
        continue;
      }
      final eq = line.indexOf(' = ');
      if (eq < 0) continue;
      final key = line.substring(0, eq).trim();
      final val = line.substring(eq + 3).trim();
      if (key == 'Path') {
        flush();
        curPath = val;
      } else if (key == 'Size') {
        curSize = int.tryParse(val) ?? 0;
      } else if (key == 'Folder') {
        curIsDir = val == '+';
      } else if (key == 'Attributes' && val.startsWith('D')) {
        curIsDir = true;
      }
    }
    flush();
    return entries;
  }

  /// Parses newline-delimited member listings from `bsdtar -tf` or `UnRAR lb`.
  static List<ExternalArchiveEntry> parsePlainListOutput(List<int> rawBytes) {
    final decoded = decodeCliBytes(rawBytes);
    final entries = <ExternalArchiveEntry>[];
    for (final rawLine in const LineSplitter().convert(decoded)) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed == '.' || trimmed == './') continue;
      final isDir = trimmed.endsWith('/') || trimmed.endsWith('\\');
      final norm = normalizeArchiveEntryName(trimmed)
          .replaceFirst(RegExp(r'/+$'), '');
      if (norm.isEmpty) continue;
      entries.add(
        ExternalArchiveEntry(
          name: norm,
          rawName: trimmed,
          size: 0,
          isDirectory: isDir,
        ),
      );
    }
    return entries;
  }

  /// Lists entries inside a `.rar` / `.cbr` / `.7z` / `.cb7` archive without
  /// extracting full archive contents.
  static Future<List<ExternalArchiveEntry>> listEntries(
    String archiveNativePath,
  ) async {
    _ensureToolsProbed();
    final isRar = const {'.rar', '.cbr'}
        .contains(p.extension(archiveNativePath).toLowerCase());

    if (_cachedSevenZipExe != null) {
      final res = await Process.run(
        _cachedSevenZipExe!,
        ['l', '-slt', '-sccUTF-8', '-ba', '--', archiveNativePath],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (res.exitCode == 0) {
        // `-ba` omits the `----------` header, so prepend a synthetic marker.
        final parsed = parseSevenZipSltOutput(
          '----------\n${res.stdout as String}',
        );
        if (parsed.isNotEmpty) return parsed;
      }
    }

    if (isRar && _cachedUnrarExe != null) {
      final res = await Process.run(
        _cachedUnrarExe!,
        ['lb', '-p-', '--', archiveNativePath],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (res.exitCode == 0) {
        final parsed = parsePlainListOutput(res.stdout as List<int>);
        if (parsed.isNotEmpty) return parsed;
      }
    }

    if (_cachedTarExe != null) {
      final res = await Process.run(
        _cachedTarExe!,
        ['-tf', archiveNativePath],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (res.exitCode == 0) {
        return parsePlainListOutput(res.stdout as List<int>);
      }
    }

    return const [];
  }

  /// Reads a single archive entry (e.g. `ComicInfo.xml` or cover page) into
  /// memory, falling back to a brief temp extraction if fast stdout extraction
  /// cannot match non-ACP Unicode characters or bracketed paths.
  static Future<Uint8List?> readSingleEntryBytes(
    String archiveNativePath,
    ExternalArchiveEntry entry, {
    int maxBytes = 64 * 1024 * 1024,
  }) async {
    _ensureToolsProbed();
    final isRar = const {'.rar', '.cbr'}
        .contains(p.extension(archiveNativePath).toLowerCase());

    if (_cachedSevenZipExe != null) {
      final res = await Process.run(
        _cachedSevenZipExe!,
        ['e', '-so', '-sccUTF-8', '-y', '-p-', '--', archiveNativePath, entry.rawName],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (res.exitCode == 0) {
        final bytes = Uint8List.fromList(res.stdout as List<int>);
        if (bytes.isNotEmpty && bytes.length <= maxBytes) return bytes;
      }
    }

    if (isRar && _cachedUnrarExe != null) {
      final res = await Process.run(
        _cachedUnrarExe!,
        ['p', '-inul', '-p-', '--', archiveNativePath, entry.rawName],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (res.exitCode == 0) {
        final bytes = Uint8List.fromList(res.stdout as List<int>);
        if (bytes.isNotEmpty && bytes.length <= maxBytes) return bytes;
      }
    }

    if (_cachedTarExe != null && !entry.rawName.contains('?')) {
      final escaped = escapeBsdtarPattern(entry.rawName);
      final res = await Process.run(
        _cachedTarExe!,
        ['-xOf', archiveNativePath, '--', escaped],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (res.exitCode == 0) {
        final bytes = Uint8List.fromList(res.stdout as List<int>);
        if (bytes.isNotEmpty && bytes.length <= maxBytes) return bytes;
      }
    }

    // Fallback: lossless Win32 UTF-16 temp extraction for solid/exotic paths.
    ExternalArchiveSession? session;
    try {
      session = await openSession(archiveNativePath);
      final targetNorm = entry.name.toLowerCase();
      final targetBase = p.posix.basename(targetNorm);
      ExtractedArchiveFile? hit;
      for (final f in session.files) {
        if (f.relativePosixPath.toLowerCase() == targetNorm) {
          hit = f;
          break;
        }
      }
      hit ??= session.files
          .where((f) => p.posix.basename(f.relativePosixPath).toLowerCase() == targetBase)
          .firstOrNull;
      if (hit == null || hit.size > maxBytes) return null;
      return await session.readFileBytes(hit);
    } catch (_) {
      return null;
    } finally {
      await session?.close();
    }
  }

  /// Extracts [archiveNativePath] once into an isolated session temp directory
  /// using native Windows UTF-16 paths and returns a disposable session handle.
  static Future<ExternalArchiveSession> openSession(
    String archiveNativePath,
  ) async {
    _ensureToolsProbed();
    final unique =
        'medianook_comic_${DateTime.now().microsecondsSinceEpoch}_${++_tempCounter}';
    final tempDir = Directory(p.join(Directory.systemTemp.path, unique));
    await tempDir.create(recursive: true);

    final isRar = const {'.rar', '.cbr'}
        .contains(p.extension(archiveNativePath).toLowerCase());
    var extracted = false;
    final errors = <String>[];

    Future<bool> runExtract(String exe, List<String> args) async {
      try {
        final res = await Process.run(
          exe,
          args,
          stdoutEncoding: null,
          stderrEncoding: null,
        );
        if (res.exitCode == 0) return true;
        final errText = decodeCliBytes(res.stderr as List<int>).trim();
        errors.add('${p.basename(exe)} exit ${res.exitCode}: $errText');
        return false;
      } catch (e) {
        errors.add('${p.basename(exe)}: $e');
        return false;
      }
    }

    try {
      // Order: prefer 7z / UnRAR when installed (strongest RAR5 & 7z coverage),
      // with Windows 11 built-in `bsdtar` always available out-of-the-box.
      if (!extracted && isRar && _cachedUnrarExe != null) {
        extracted = await runExtract(
          _cachedUnrarExe!,
          ['x', '-y', '-p-', '-inul', '--', archiveNativePath, '${tempDir.path}\\'],
        );
      }
      if (!extracted && _cachedSevenZipExe != null) {
        extracted = await runExtract(
          _cachedSevenZipExe!,
          ['x', '-y', '-p-', '-o${tempDir.path}', '--', archiveNativePath],
        );
      }
      if (!extracted && _cachedTarExe != null) {
        extracted = await runExtract(
          _cachedTarExe!,
          ['-xf', archiveNativePath, '-C', tempDir.path],
        );
      }

      if (!extracted) {
        throw StateError(
          'Unable to extract comic archive (${p.basename(archiveNativePath)}). '
          '${errors.isEmpty ? 'No supported extractor (bsdtar / 7-Zip / UnRAR) found.' : errors.join(' | ')}',
        );
      }

      final canonicalRoot = p.canonicalize(tempDir.path);
      final rootPrefix = '$canonicalRoot${Platform.pathSeparator}';
      final files = <ExtractedArchiveFile>[];

      await for (final entity in tempDir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final canonicalFile = p.canonicalize(entity.path);
        // Guard against Zip-Slip / path traversal escaping the temp sandbox.
        if (!canonicalFile.toLowerCase().startsWith(rootPrefix.toLowerCase())) {
          continue;
        }
        final relNative = p.relative(canonicalFile, from: canonicalRoot);
        final relPosix = normalizeArchiveEntryName(relNative);
        if (relPosix.isEmpty) continue;
        final stat = await entity.stat();
        files.add(
          ExtractedArchiveFile(
            relativePosixPath: relPosix,
            nativeFilePath: canonicalFile,
            size: stat.size,
          ),
        );
      }

      return ExternalArchiveSession._(
        tempDirPath: tempDir.path,
        files: files,
      );
    } catch (_) {
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
      rethrow;
    }
  }
}
