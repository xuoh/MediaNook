import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../domain/datasources/video_enhancements_service.dart';

/// libass eagerly reads the whole fonts directory. Never pass a media folder
/// directly, since it can also contain multi-gigabyte videos.
class LocalSubtitleFontSession implements SubtitleFontSession {
  static const _extensions = {'.ttf', '.ttc', '.otf', '.otc'};
  static const _maxBytes = 256 * 1024 * 1024;

  Directory? _staged;
  String? _key;
  Future<void> _pending = Future.value();
  bool _disposed = false;

  @override
  Future<String> prepare({String? videoPath, String? subtitlePath}) {
    final parents = {
      for (final path in [subtitlePath, videoPath])
        if (path != null && path.isNotEmpty) p.normalize(p.dirname(path)),
    };
    final key = parents.join('\u0000');
    final result = _pending.then((_) async {
      if (_disposed) return '';
      if (key == _key) return _staged?.path ?? '';
      await _clear();
      _key = key;
      var remaining = _maxBytes;
      var count = 0;
      for (final parent in parents) {
        for (final folder in [parent, p.join(parent, 'Fonts')]) {
          try {
            final files = Directory(folder).list(followLinks: false);
            await for (final file in files) {
              if (_disposed || count >= 128 || remaining == 0) break;
              if (file is! File ||
                  !_extensions.contains(p.extension(file.path).toLowerCase())) {
                continue;
              }
              try {
                final size = await file.length();
                if (size == 0 || size > remaining) continue;
                final dir = _staged ??= await Directory.systemTemp.createTemp(
                  'mn_sub_fonts_',
                );
                final name = '$count${p.extension(file.path)}';
                await file.copy(p.join(dir.path, name));
                remaining -= size;
                count++;
              } on FileSystemException {
                // An unreadable font should not prevent loading other fonts.
              }
            }
          } on FileSystemException {
            // Optional directory, e.g. no Fonts subfolder.
          }
        }
      }
      return _staged?.path ?? '';
    });
    _pending = result.then<void>((_) {});
    return result;
  }

  Future<void> _clear() async {
    final dir = _staged;
    _staged = null;
    if (dir == null) return;
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // A scanner may briefly hold an open handle in the OS temp directory.
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _pending;
    await _clear();
  }
}
