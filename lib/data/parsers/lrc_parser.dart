import '../../domain/entities/audio_player_entities.dart';

/// Pure-Dart parser for `.lrc` time-synced lyrics (supporting standard
/// `[mm:ss.xx]`, `[mm:ss.xxx]`, `[hh:mm:ss.xx]`, multi-timestamp lines,
/// `[offset:±ms]`, and same-timestamp bilingual translations) as well as plain
/// unsynced embedded lyrics.
abstract final class LrcParser {
  static final RegExp _timeTagRegex = RegExp(
    r'\[(?:(\d{1,2}):)?(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _offsetRegex = RegExp(
    r'^\[offset:\s*([+-]?\d+)\s*\]$',
    caseSensitive: false,
  );
  static final RegExp _metaTagRegex = RegExp(
    r'^\[[a-zA-Z]{1,6}:.*\]$',
  );

  /// Parses [raw] text into [ParsedLyrics]. Returns `null` if [raw] contains no
  /// displayable lyric lines.
  static ParsedLyrics? parse(String raw, {String? sourceLabel}) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalized.split('\n');

    var offsetMs = 0;
    final timedEntries = <({int ms, String text})>[];
    final plainLines = <String>[];

    for (final line in rawLines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final offsetMatch = _offsetRegex.firstMatch(trimmed);
      if (offsetMatch != null) {
        offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        continue;
      }

      final matches = _timeTagRegex.allMatches(trimmed).toList();
      if (matches.isNotEmpty) {
        final content = trimmed.replaceAll(_timeTagRegex, '').trim();
        for (final m in matches) {
          final hours = m.group(1) != null ? int.parse(m.group(1)!) : 0;
          final minutes = int.parse(m.group(2)!);
          final seconds = int.parse(m.group(3)!);
          final fracRaw = m.group(4);
          var millis = 0;
          if (fracRaw != null) {
            if (fracRaw.length == 1) {
              millis = int.parse(fracRaw) * 100;
            } else if (fracRaw.length == 2) {
              millis = int.parse(fracRaw) * 10;
            } else {
              millis = int.parse(fracRaw.substring(0, 3));
            }
          }
          final totalMs =
              ((hours * 3600 + minutes * 60 + seconds) * 1000 + millis) -
                  offsetMs;
          timedEntries.add((
            ms: totalMs < 0 ? 0 : totalMs,
            text: content,
          ));
        }
        continue;
      }

      if (_metaTagRegex.hasMatch(trimmed)) continue;
      plainLines.add(trimmed);
    }

    if (timedEntries.isNotEmpty) {
      // Remove empty trailing spacer tags only if everything is empty, while
      // keeping interlude markers when interspersed.
      final nonEmpty = timedEntries.where((e) => e.text.isNotEmpty).toList();
      if (nonEmpty.isEmpty) return null;
      nonEmpty.sort((a, b) => a.ms.compareTo(b.ms));

      // Merge exact same-timestamp bilingual lines (e.g. original + translation).
      final merged = <LrcLyricLine>[];
      for (final entry in nonEmpty) {
        if (merged.isNotEmpty &&
            merged.last.timestamp.inMilliseconds == entry.ms &&
            merged.last.translation == null &&
            merged.last.text != entry.text) {
          final prev = merged.removeLast();
          merged.add(
            LrcLyricLine(
              timestamp: prev.timestamp,
              text: prev.text,
              translation: entry.text,
            ),
          );
        } else {
          merged.add(
            LrcLyricLine(
              timestamp: Duration(milliseconds: entry.ms),
              text: entry.text,
            ),
          );
        }
      }

      return ParsedLyrics(
        lines: merged,
        isSynced: true,
        sourceLabel: sourceLabel,
      );
    }

    if (plainLines.isEmpty) return null;
    return ParsedLyrics(
      lines: [
        for (final t in plainLines)
          LrcLyricLine(timestamp: Duration.zero, text: t),
      ],
      isSynced: false,
      sourceLabel: sourceLabel,
    );
  }
}
