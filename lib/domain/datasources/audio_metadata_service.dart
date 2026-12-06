import '../entities/audio_player_entities.dart';

/// Abstracts local audio tag extraction and `.lrc` / embedded lyrics loading so
/// `dart:io` stays strictly isolated inside `lib/data/`.
abstract interface class AudioMetadataService {
  /// Reads metadata tags (and optionally embedded album artwork) from a local
  /// audio file (`.mp3`, `.flac`, `.m4a`, `.m4b`, `.ogg`, `.opus`, `.wav`).
  Future<AudioTagMetadata?> readTags(
    String nativeFilePath, {
    bool includeCover = false,
  });

  /// Loads time-synced `.lrc` sidecar lyrics beside [nativeAudioPath] (with
  /// automatic CJK encoding detection), falling back to embedded ID3 `USLT` /
  /// Vorbis `LYRICS` / MP4 `©lyr` lyrics if no sidecar file exists.
  Future<ParsedLyrics?> loadLyricsForTrack(String nativeAudioPath);
}
