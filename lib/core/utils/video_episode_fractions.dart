import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Online works have one locator. Keep per-episode display percentages in the
/// same record, so clearing the work's history clears them as well.
class VideoEpisodeFractions {
  static String key(String chapter) =>
      sha256.convert(utf8.encode(chapter)).toString();

  static Map<String, dynamic> _parse(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final obj = jsonDecode(raw);
      if (obj is Map<String, dynamic>) return obj;
    } on FormatException {
      // Legacy plain locators do not contain episode percentages.
    }
    return {};
  }

  static Map<String, double> read(String? raw) {
    final entries = _parse(raw)['episodeFractions'];
    if (entries is! Map) return {};
    return {
      for (final e in entries.entries)
        if (e.key is String && e.value is num)
          e.key as String: (e.value as num).toDouble().clamp(0.0, 1.0),
    };
  }

  static String? merge({
    required String? previous,
    required String? locator,
    required String chapter,
    required int positionMs,
    required int durationMs,
  }) {
    final fractions = read(previous);
    if (chapter.isNotEmpty && durationMs > 0) {
      fractions[key(chapter)] = (positionMs / durationMs).clamp(0.0, 1.0);
    }
    if (fractions.isEmpty) return locator;
    final data = _parse(locator);
    if (locator != null &&
        locator.isNotEmpty &&
        data.isEmpty &&
        locator.trim() != '{}') {
      return locator;
    }
    return jsonEncode({...data, 'episodeFractions': fractions});
  }
}
