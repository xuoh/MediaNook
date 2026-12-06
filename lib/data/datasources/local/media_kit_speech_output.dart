import 'dart:io';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;

import '../../../domain/datasources/book_speech.dart';

/// `media_kit`-backed [BookSpeechOutput] that plays synthesized audio via a
/// bounded 2-slot rotating temporary directory instead of hex-encoding multi-MB
/// byte buffers into `hex://` URIs (or leaking temp files via `Media.memory`).
class MediaKitSpeechOutput implements BookSpeechOutput {
  static int _nextInstanceId = 0;

  final int _instanceId = ++_nextInstanceId;
  final Player _player = Player(
    configuration: const PlayerConfiguration(
      vo: 'null',
      title: 'MediaNook TTS',
    ),
  );

  Directory? _tempDir;
  int _slot = 0;
  File? _activeFile;
  File? _previousFile;
  bool _disposed = false;

  @override
  Stream<bool> get completed => _player.stream.completed;

  @override
  Stream<String> get errors => _player.stream.error;

  static String _detectExtension(Uint8List bytes) {
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45) {
      return 'wav';
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return 'ogg';
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return 'flac';
    }
    return 'mp3';
  }

  Future<Directory> _ensureTempDir() async {
    final existing = _tempDir;
    if (existing != null && await existing.exists()) return existing;
    final dir = Directory(
      path.join(
        Directory.systemTemp.path,
        'medianook_speech_${pid}_$_instanceId',
      ),
    );
    await dir.create(recursive: true);
    _tempDir = dir;
    return dir;
  }

  Future<void> _tryDelete(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore transient Windows file-handle release races; cleaned on next
      // slot rotation or dispose.
    }
  }

  @override
  Future<void> open(Uint8List bytes) async {
    if (_disposed) return;
    final dir = await _ensureTempDir();
    final ext = _detectExtension(bytes);
    final slotFile = File(path.join(dir.path, 'clip_$_slot.$ext'));
    _slot = 1 - _slot;

    // Remove stale sibling extensions in the same slot if format changed.
    await _tryDelete(_previousFile);
    await slotFile.writeAsBytes(bytes, flush: true);

    final priorActive = _activeFile;
    _activeFile = slotFile;
    _previousFile = priorActive;

    await _player.open(Media(slotFile.path), play: false);
    if (priorActive != null && priorActive.path != slotFile.path) {
      await _tryDelete(priorActive);
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await _tryDelete(_activeFile);
    await _tryDelete(_previousFile);
    _activeFile = null;
    _previousFile = null;
  }

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _player.dispose();
    _activeFile = null;
    _previousFile = null;
    final dir = _tempDir;
    _tempDir = null;
    if (dir != null) {
      try {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
