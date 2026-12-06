import 'dart:convert';

import 'package:xml/xml.dart';

import '../../domain/entities/video_player_entities.dart';

/// Pure-Dart parsers for Bilibili / DandanPlay XML, DandanPlay / DPlayer /
/// generic JSON, and ASS danmaku comment payloads.
abstract final class DanmakuParser {
  /// Auto-detects and parses XML, JSON, or ASS danmaku text into a list sorted
  /// chronologically by [DanmakuComment.timeSec].
  static List<DanmakuComment> parseAny(String raw, {String? sourceName}) {
    final trimmed = raw.trimLeft();
    if (trimmed.isEmpty) return const [];
    // Check ASS before JSON array because ASS files start with `[Script Info]`.
    if (trimmed.contains('[Events]') || trimmed.contains('Dialogue:')) {
      return parseAss(trimmed, sourceName: sourceName);
    }
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        return parseJson(jsonDecode(trimmed), sourceName: sourceName);
      } catch (_) {
        // Fall through to XML/ASS heuristics if leading `[` / `{` wasn't JSON.
      }
    }
    if (trimmed.startsWith('<')) {
      return parseXml(trimmed, sourceName: sourceName);
    }
    return const [];
  }

  /// Parses standard Bilibili / DandanPlay XML (`<d p="time,mode,size,color,...">text</d>`).
  static List<DanmakuComment> parseXml(String xmlText, {String? sourceName}) {
    final out = <DanmakuComment>[];
    try {
      final doc = XmlDocument.parse(xmlText);
      for (final node in doc.findAllElements('d')) {
        final pAttr = node.getAttribute('p');
        final text = node.innerText.trim();
        if (pAttr == null || text.isEmpty) continue;
        final c = _parseDandanOrBiliAttr(pAttr, text, sourceName: sourceName);
        if (c != null) out.add(c);
      }
    } catch (_) {
      // Tolerant regex fallback for malformed XML containing unescaped `&`.
      final reg = RegExp(
        r'<d\s+[^>]*p="([^"]+)"[^>]*>(.*?)</d>',
        dotAll: true,
      );
      for (final m in reg.allMatches(xmlText)) {
        final pAttr = m.group(1) ?? '';
        final rawText = (m.group(2) ?? '').trim();
        if (pAttr.isEmpty || rawText.isEmpty) continue;
        final unescaped = rawText
            .replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&apos;', "'");
        final c = _parseDandanOrBiliAttr(
          pAttr,
          unescaped,
          sourceName: sourceName,
        );
        if (c != null) out.add(c);
      }
    }
    out.sort((a, b) => a.timeSec.compareTo(b.timeSec));
    return out;
  }

  /// Parses DandanPlay v2 JSON (`{"comments": [{"p": "...", "m": "..."}]}`),
  /// DPlayer/ArtPlayer JSON (`{"data": [[time, mode, color, uid, text]]}`),
  /// or generic JSON lists (`[{"time": 12.3, "text": "...", "mode": "scroll"}]`).
  static List<DanmakuComment> parseJson(dynamic decoded, {String? sourceName}) {
    final out = <DanmakuComment>[];
    List<dynamic>? items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map) {
      final candidate = decoded['comments'] ??
          decoded['danmaku'] ??
          decoded['danmuku'] ??
          decoded['data'] ??
          decoded['list'];
      if (candidate is List) {
        items = candidate;
      }
    }
    if (items == null || items.isEmpty) return const [];

    for (final entry in items) {
      if (entry is Map) {
        // DandanPlay v2: {"p": "time,mode,color,userId", "m": "message"}
        if (entry['p'] is String && entry['m'] is String) {
          final text = (entry['m'] as String).trim();
          if (text.isEmpty) continue;
          final c = _parseDandanPlayJsonAttr(
            entry['p'] as String,
            text,
            sourceName: sourceName,
          );
          if (c != null) out.add(c);
          continue;
        }
        // Generic JSON object: {"time": 12.5, "text": "...", "mode": ..., "color": ...}
        final text =
            (entry['text'] ?? entry['content'] ?? entry['m'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final timeRaw = entry['time'] ?? entry['t'] ?? entry['timepoint'] ?? 0;
        final timeSec = timeRaw is num
            ? timeRaw.toDouble()
            : (double.tryParse(timeRaw.toString()) ?? -1);
        if (timeSec < 0) continue;
        final mode = _parseModeValue(entry['mode'] ?? entry['type'] ?? 'scroll');
        final colorArgb = _parseColorValue(entry['color']);
        final fontSize = (entry['fontSize'] is num)
            ? (entry['fontSize'] as num).toDouble().clamp(14.0, 40.0)
            : 25.0;
        out.add(
          DanmakuComment(
            timeSec: timeSec,
            text: text,
            mode: mode,
            colorArgb: colorArgb,
            fontSize: fontSize,
            sourceName: sourceName,
          ),
        );
      } else if (entry is List && entry.length >= 5) {
        // DPlayer / ArtPlayer array format: [time, type(0/1/2), color, author, text]
        final timeRaw = entry[0];
        final timeSec = timeRaw is num
            ? timeRaw.toDouble()
            : (double.tryParse(timeRaw.toString()) ?? -1);
        final text = entry[4].toString().trim();
        if (timeSec < 0 || text.isEmpty) continue;
        final typeRaw = entry[1];
        final mode = switch (typeRaw) {
          1 || 'top' => DanmakuMode.top,
          2 || 'bottom' => DanmakuMode.bottom,
          _ => DanmakuMode.scroll,
        };
        final colorArgb = _parseColorValue(entry[2]);
        out.add(
          DanmakuComment(
            timeSec: timeSec,
            text: text,
            mode: mode,
            colorArgb: colorArgb,
            sourceName: sourceName,
          ),
        );
      }
    }

    out.sort((a, b) => a.timeSec.compareTo(b.timeSec));
    return out;
  }

  /// Parses ASS/SSA `[Events]` `Dialogue:` lines into timed danmaku comments.
  static List<DanmakuComment> parseAss(String assText, {String? sourceName}) {
    final out = <DanmakuComment>[];
    final lines = const LineSplitter().convert(assText);
    final colorRegex = RegExp(r'\\(?:1)?c&H([0-9A-Fa-f]{6})&?');
    final tagStripRegex = RegExp(r'\{[^}]*\}');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (!line.startsWith('Dialogue:')) continue;
      final body = line.substring('Dialogue:'.length).trim();
      final parts = body.split(',');
      if (parts.length < 10) continue;

      final startSec = _parseAssTimestamp(parts[1].trim());
      if (startSec == null || startSec < 0) continue;

      final rawText = parts.sublist(9).join(',');
      final cleanText = rawText
          .replaceAll(tagStripRegex, '')
          .replaceAll(r'\N', ' ')
          .replaceAll(r'\n', ' ')
          .trim();
      if (cleanText.isEmpty) continue;

      DanmakuMode mode = DanmakuMode.scroll;
      if (!rawText.contains(r'\move')) {
        if (rawText.contains(r'\an8') || rawText.contains(r'\an7') || rawText.contains(r'\an9')) {
          mode = DanmakuMode.top;
        } else if (rawText.contains(r'\an2') || rawText.contains(r'\an1') || rawText.contains(r'\an3')) {
          mode = DanmakuMode.bottom;
        }
      }

      var colorArgb = 0xFFFFFFFF;
      final cm = colorRegex.firstMatch(rawText);
      if (cm != null) {
        final bgr = cm.group(1)!;
        // ASS colors are BBGGRR -> convert to RRGGBB.
        final bb = bgr.substring(0, 2);
        final gg = bgr.substring(2, 4);
        final rr = bgr.substring(4, 6);
        final rgb = int.tryParse('$rr$gg$bb', radix: 16);
        if (rgb != null) colorArgb = 0xFF000000 | rgb;
      }

      out.add(
        DanmakuComment(
          timeSec: startSec,
          text: cleanText,
          mode: mode,
          colorArgb: colorArgb,
          sourceName: sourceName,
        ),
      );
    }

    out.sort((a, b) => a.timeSec.compareTo(b.timeSec));
    return out;
  }

  static DanmakuComment? _parseDandanOrBiliAttr(
    String pAttr,
    String text, {
    String? sourceName,
  }) {
    final parts = pAttr.split(',');
    if (parts.length < 4) return null;
    final timeSec = double.tryParse(parts[0].trim());
    if (timeSec == null || timeSec < 0) return null;
    final modeCode = int.tryParse(parts[1].trim()) ?? 1;
    final fontSize = (double.tryParse(parts[2].trim()) ?? 25.0).clamp(14.0, 40.0);
    final colorInt = int.tryParse(parts[3].trim()) ?? 0xFFFFFF;
    return DanmakuComment(
      timeSec: timeSec,
      text: text,
      mode: _modeFromBiliCode(modeCode),
      colorArgb: 0xFF000000 | (colorInt & 0xFFFFFF),
      fontSize: fontSize,
      sourceName: sourceName,
    );
  }

  static DanmakuComment? _parseDandanPlayJsonAttr(
    String pAttr,
    String text, {
    String? sourceName,
  }) {
    // DandanPlay JSON p format: "timeSec,mode(1/4/5),colorDec,userId"
    final parts = pAttr.split(',');
    if (parts.length < 3) return null;
    final timeSec = double.tryParse(parts[0].trim());
    if (timeSec == null || timeSec < 0) return null;
    final modeCode = int.tryParse(parts[1].trim()) ?? 1;
    final colorInt = int.tryParse(parts[2].trim()) ?? 0xFFFFFF;
    return DanmakuComment(
      timeSec: timeSec,
      text: text,
      mode: _modeFromBiliCode(modeCode),
      colorArgb: 0xFF000000 | (colorInt & 0xFFFFFF),
      sourceName: sourceName,
    );
  }

  static DanmakuMode _modeFromBiliCode(int code) => switch (code) {
        4 => DanmakuMode.bottom,
        5 => DanmakuMode.top,
        _ => DanmakuMode.scroll,
      };

  static DanmakuMode _parseModeValue(dynamic raw) {
    if (raw is int) return _modeFromBiliCode(raw);
    final s = raw.toString().trim().toLowerCase();
    if (s == '4' || s == 'bottom') return DanmakuMode.bottom;
    if (s == '5' || s == 'top') return DanmakuMode.top;
    return DanmakuMode.scroll;
  }

  static int _parseColorValue(dynamic raw) {
    if (raw == null) return 0xFFFFFFFF;
    if (raw is int) return 0xFF000000 | (raw & 0xFFFFFF);
    final s = raw.toString().trim();
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) {
        return hex.length == 8 ? parsed : (0xFF000000 | (parsed & 0xFFFFFF));
      }
    }
    final dec = int.tryParse(s);
    if (dec != null) return 0xFF000000 | (dec & 0xFFFFFF);
    return 0xFFFFFFFF;
  }

  static double? _parseAssTimestamp(String raw) {
    final parts = raw.split(':');
    if (parts.length != 3) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final s = double.tryParse(parts[2]);
    if (h == null || m == null || s == null) return null;
    return h * 3600 + m * 60 + s;
  }
}
