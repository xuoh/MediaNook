import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/utils/text_encoding.dart';
import '../../../domain/datasources/audio_metadata_service.dart';
import '../../../domain/entities/audio_player_entities.dart';
import '../../parsers/audio_tag_parser.dart';
import '../../parsers/lrc_parser.dart';

/// Local disk implementation of [AudioMetadataService] combining pure-Dart
/// binary audio tag reading with sidecar `.lrc` lyrics discovery (CJK encoding
/// auto-detection) and embedded lyrics fallback.
class LocalAudioMetadataService implements AudioMetadataService {
  const LocalAudioMetadataService();

  @override
  Future<AudioTagMetadata?> readTags(
    String nativeFilePath, {
    bool includeCover = false,
  }) {
    return AudioTagParser.parseFile(
      nativeFilePath,
      includeCover: includeCover,
    );
  }

  @override
  Future<ParsedLyrics?> loadLyricsForTrack(String nativeAudioPath) async {
    final audioFile = File(nativeAudioPath);
    final dir = audioFile.parent;
    final stem = p.basenameWithoutExtension(audioFile.path);

    // 1. Prefer same-folder sidecar `.lrc` / `.lyrics.txt` files.
    if (await dir.exists()) {
      final candidates = [
        '$stem.lrc',
        '$stem.LRC',
        '$stem.lyrics.lrc',
        '$stem.txt',
      ];
      for (final name in candidates) {
        final f = File(p.join(dir.path, name));
        if (await f.exists()) {
          try {
            final bytes = await f.readAsBytes();
            if (bytes.isEmpty) continue;
            final decoded = TextEncodingDetector.decodeBytes(bytes).text;
            final parsed = LrcParser.parse(decoded, sourceLabel: name);
            if (parsed != null && parsed.isNotEmpty) {
              return parsed;
            }
          } catch (_) {}
        }
      }
    }

    // 2. Fallback to embedded lyrics inside ID3v2 USLT / FLAC LYRICS / MP4 ©lyr.
    final tags = await AudioTagParser.parseFile(
      nativeAudioPath,
      includeCover: false,
    );
    final embedded = tags?.lyricsText;
    if (embedded != null && embedded.trim().isNotEmpty) {
      return LrcParser.parse(embedded, sourceLabel: '内嵌歌词');
    }
    return null;
  }
}
