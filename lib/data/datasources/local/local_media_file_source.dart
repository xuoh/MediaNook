import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../core/errors/app_failure.dart';
import '../../../domain/datasources/media_file_source.dart';

class _LocalRandomAccessByteSource implements RandomAccessByteSource {
  _LocalRandomAccessByteSource(this._raf, this.length);

  final RandomAccessFile _raf;
  bool _closed = false;

  /// Serializes all `setPosition` + `read` operations on this [RandomAccessFile]
  /// so concurrent EPUB image loads and chapter preloads never collide or throw
  /// `FileSystemException: An async operation is currently pending`.
  Future<void> _ioQueue = Future<void>.value();

  @override
  final int length;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _ioQueue = _ioQueue.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  @override
  Future<Uint8List> readRange(int offset, int length) {
    return _enqueue(() async {
      if (_closed) {
        throw const StorageFailure('RandomAccessByteSource is already closed');
      }
      if (offset < 0 || length <= 0 || offset >= this.length) {
        return Uint8List(0);
      }
      final safeLen =
          (offset + length > this.length) ? (this.length - offset) : length;
      await _raf.setPosition(offset);
      return _raf.read(safeLen);
    });
  }

  @override
  Future<void> close() {
    return _enqueue(() async {
      if (!_closed) {
        _closed = true;
        await _raf.close();
      }
    });
  }
}

/// Concrete local filesystem implementation of [MediaFileSource].
/// All `dart:io` file-system reads are strictly isolated in this class.
class LocalMediaFileSource implements MediaFileSource {
  const LocalMediaFileSource();

  @override
  String resolveNativePath(String sourceRoot, String relativePath) {
    if (relativePath.isEmpty || relativePath == '.') {
      return p.normalize(sourceRoot);
    }
    final segments = relativePath
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty);
    return p.normalize(p.joinAll([sourceRoot, ...segments]));
  }

  String _toNormalizedRelative(String sourceRoot, String fullPath) {
    final rel = p.relative(fullPath, from: sourceRoot);
    return rel.replaceAll('\\', '/');
  }

  @override
  Future<bool> exists(String sourceRoot, String relativePath) async {
    final target = resolveNativePath(sourceRoot, relativePath);
    final type = await FileSystemEntity.type(target);
    return type != FileSystemEntityType.notFound;
  }

  @override
  Future<MediaFsStat> stat(String sourceRoot, String relativePath) async {
    final target = resolveNativePath(sourceRoot, relativePath);
    final s = await FileStat.stat(target);
    if (s.type == FileSystemEntityType.notFound) {
      return MediaFsStat(
        exists: false,
        isDirectory: false,
        size: 0,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    }
    return MediaFsStat(
      exists: true,
      isDirectory: s.type == FileSystemEntityType.directory,
      size: s.size,
      modifiedAt: s.modified.toUtc(),
    );
  }

  @override
  Future<List<MediaFsEntry>> listDirectory(
    String sourceRoot,
    String relativePath, {
    bool recursive = false,
  }) async {
    final dirPath = resolveNativePath(sourceRoot, relativePath);
    final dir = Directory(dirPath);
    if (!await dir.exists()) return const [];

    final entries = <MediaFsEntry>[];
    try {
      await for (final entity
          in dir.list(recursive: recursive, followLinks: false)) {
        final name = p.basename(entity.path);
        // Ignore hidden OS metadata entries
        if (name.startsWith('.') || name == 'Thumbs.db' || name == 'desktop.ini') {
          continue;
        }
        try {
          final st = await entity.stat();
          final isDir = st.type == FileSystemEntityType.directory;
          if (!isDir && st.type != FileSystemEntityType.file) continue;
          entries.add(
            MediaFsEntry(
              name: name,
              relativePath: _toNormalizedRelative(sourceRoot, entity.path),
              isDirectory: isDir,
              size: isDir ? 0 : st.size,
              modifiedAt: st.modified.toUtc(),
            ),
          );
        } catch (_) {
          // Skip unreadable files gracefully
        }
      }
    } catch (e) {
      throw StorageFailure('Failed to list directory: $dirPath', e);
    }
    return entries;
  }

  @override
  Future<Uint8List> readAllBytes(String sourceRoot, String relativePath) async {
    final filePath = resolveNativePath(sourceRoot, relativePath);
    final file = File(filePath);
    if (!await file.exists()) {
      throw StorageFailure('File not found: $filePath');
    }
    try {
      return await file.readAsBytes();
    } catch (e) {
      throw StorageFailure('Failed to read file: $filePath', e);
    }
  }

  @override
  Future<RandomAccessByteSource> openRandomAccess(
    String sourceRoot,
    String relativePath,
  ) async {
    final filePath = resolveNativePath(sourceRoot, relativePath);
    final file = File(filePath);
    if (!await file.exists()) {
      throw StorageFailure('File not found: $filePath');
    }
    try {
      final raf = await file.open(mode: FileMode.read);
      final len = await raf.length();
      return _LocalRandomAccessByteSource(raf, len);
    } catch (e) {
      throw StorageFailure('Failed to open random access file: $filePath', e);
    }
  }
}
