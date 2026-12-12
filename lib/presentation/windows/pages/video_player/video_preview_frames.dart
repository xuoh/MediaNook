import 'dart:async';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';

/// Decodes only local files, independently from the playing media. Requests are
/// serialized so a slow seek can't race the next screenshot or disposal.
class VideoPreviewFrames {
  VideoPreviewFrames(this.path);
  final String path;
  final _cache = <int, Uint8List>{};
  Player? _decoder;
  Future<void> _tail = Future.value();
  Timer? _idle;
  int _generation = 0;
  bool _disposed = false;

  Future<Uint8List?> at(Duration position) {
    final generation = ++_generation;
    final second = position.inSeconds;
    final hit = _cache[second];
    if (_disposed || second < 0) return Future.value();
    if (hit != null) {
      _scheduleRelease();
      return Future.value(hit);
    }
    _idle?.cancel();
    final result = _tail.then<Uint8List?>((_) async {
      if (generation != _generation) return null;
      try {
        final player = _decoder ??= Player(
          configuration: const PlayerConfiguration(
            title: 'MediaNook Preview',
            vo: 'null',
            bufferSize: 2 * 1024 * 1024,
            protocolWhitelist: ['file', 'data'],
          ),
        );
        final native = player.platform;
        if (native is! NativePlayer) return null;
        if (player.state.playlist.medias.isEmpty) {
          await native.setProperty('vid', 'auto');
          await native.setProperty('aid', 'no');
          await native.setProperty('sub-auto', 'no');
          await native.setProperty('ao', 'null');
          await player.open(Media(path), play: false);
          for (
            var i = 0;
            i < 50 && player.state.duration == Duration.zero;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        }
        if (generation != _generation) return null;
        await player.seek(Duration(seconds: second));
        for (var i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          if (generation != _generation) return null;
          if (await native.getProperty('seeking') == 'yes') continue;
          final seconds = double.tryParse(await native.getProperty('time-pos'));
          if (seconds == null || (seconds - second).abs() >= 1) continue;
          final bytes = await player.screenshot();
          if (bytes == null || bytes.isEmpty) continue;
          while (_cache.isNotEmpty &&
              (_cache.length >= 24 ||
                  _cache.values.fold<int>(
                        bytes.length,
                        (sum, item) => sum + item.length,
                      ) >
                      6 * 1024 * 1024)) {
            _cache.remove(_cache.keys.first);
          }
          _cache[second] = bytes;
          return bytes;
        }
      } catch (_) {
        // Unsupported codecs and unavailable decoders leave time-only feedback.
        await _release();
      }
      return null;
    });
    _tail = result.then<void>((_) {
      if (!_disposed && generation == _generation) {
        _scheduleRelease();
      }
    });
    return result;
  }

  void _scheduleRelease() {
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 6), () {
      _tail = _tail.then((_) => _release());
    });
  }

  Future<void> _release() async {
    final player = _decoder;
    _decoder = null;
    try {
      await player?.dispose();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    ++_generation;
    _idle?.cancel();
    await _tail;
    _cache.clear();
    await _release();
  }
}
