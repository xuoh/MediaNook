import 'dart:convert';

import 'secret_cipher.dart';

/// Protects, restores, and strips sensitive HTTP headers inside online-source
/// `rule_json` payloads (top-level `headers`, `contentRule.mediaHeaders`, and
/// Legado-style inline `,{"headers":{...}}` option blocks on URL templates).
///
/// Storage uses [SecretCipher] (Windows DPAPI). Backup / share export always
/// **removes** sensitive keys (Fail-Closed) rather than leaving ciphertext.
abstract final class OnlineRuleSecrets {
  static bool isSensitiveHeaderName(String name) {
    final l = name.toLowerCase();
    return l.contains('auth') ||
        l.contains('key') ||
        l.contains('token') ||
        l.contains('cookie') ||
        l.contains('secret') ||
        l.contains('pass');
  }

  /// Deep-copies [rule] and DPAPI-protects sensitive header values for local
  /// SQLite storage. Already-protected values are left as-is.
  static Map<String, dynamic> protectRuleMap(Map<String, dynamic> rule) {
    final out = _deepCopyMap(rule);
    _transformHeadersInRule(out, _protectValue);
    return out;
  }

  /// Deep-copies [rule] and decrypts DPAPI envelopes back to plaintext for
  /// runtime HTTP use. Failed decrypts Fail-Closed to `''` (never log secrets).
  static Map<String, dynamic> unprotectRuleMap(Map<String, dynamic> rule) {
    final out = _deepCopyMap(rule);
    _transformHeadersInRule(out, _unprotectValue);
    return out;
  }

  /// Deep-copies [rule] and **removes** sensitive header keys for shareable
  /// backups / clipboard export. Non-sensitive headers are preserved.
  static Map<String, dynamic> stripSensitiveRuleMap(Map<String, dynamic> rule) {
    final out = _deepCopyMap(rule);
    _stripHeadersInRule(out);
    return out;
  }

  /// Returns `true` when [ruleJson] still contains plaintext sensitive header
  /// values that should be migrated to DPAPI envelopes.
  static bool needsProtect(String ruleJson) {
    if (ruleJson.trim().isEmpty) return false;
    try {
      final decoded = jsonDecode(ruleJson);
      if (decoded is! Map) return false;
      return _scanNeedsProtect(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return false;
    }
  }

  static String _protectValue(String value) {
    if (value.isEmpty || SecretCipher.isProtected(value)) return value;
    return SecretCipher.protect(value);
  }

  static String _unprotectValue(String value) {
    if (value.isEmpty) return value;
    if (!SecretCipher.isProtected(value)) return value;
    return SecretCipher.unprotect(value);
  }

  static Map<String, dynamic> _deepCopyMap(Map<String, dynamic> input) {
    return jsonDecode(jsonEncode(input)) as Map<String, dynamic>;
  }

  static void _transformHeadersInRule(
    Map<String, dynamic> rule,
    String Function(String) transform,
  ) {
    _transformHeadersMap(rule['headers'], transform);
    final contentRule = rule['contentRule'];
    if (contentRule is Map<String, dynamic>) {
      _transformHeadersMap(contentRule['mediaHeaders'], transform);
    }
    // Legado import may still keep a stringified `header` JSON blob.
    final headerBlob = rule['header'];
    if (headerBlob is String && headerBlob.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(headerBlob);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          _transformHeadersMap(map, transform);
          rule['header'] = jsonEncode(map);
        }
      } catch (_) {}
    }
    for (final key in const ['searchUrl', 'exploreUrl', 'searchBody', 'tocUrl']) {
      final v = rule[key];
      if (v is String && v.contains(',{')) {
        rule[key] = _mapInlineLines(v, (line) => _transformInlineOptionHeaders(line, transform));
      }
    }
  }


  static String _mapInlineLines(String raw, String Function(String) mapLine) {
    if (!raw.contains('\n') && !raw.contains('\r')) {
      return mapLine(raw);
    }
    return raw
        .split(RegExp(r'\r?\n'))
        .map(mapLine)
        .join('\n');
  }

  static void _transformHeadersMap(
    dynamic mapObj,
    String Function(String) transform,
  ) {
    if (mapObj is! Map) return;
    final keys = mapObj.keys.toList(growable: false);
    for (final k in keys) {
      final name = k.toString();
      if (!isSensitiveHeaderName(name)) continue;
      final v = mapObj[k];
      if (v is String) {
        mapObj[k] = transform(v);
      }
    }
  }

  static String _transformInlineOptionHeaders(
    String rawTemplate,
    String Function(String) transform,
  ) {
    final commaBrace = rawTemplate.indexOf(',{');
    if (commaBrace <= 0 || !rawTemplate.trimRight().endsWith('}')) {
      return rawTemplate;
    }
    final optStr = rawTemplate.substring(commaBrace + 1);
    try {
      final opt = jsonDecode(optStr);
      if (opt is! Map) return rawTemplate;
      final map = Map<String, dynamic>.from(opt);
      if (map['headers'] is Map) {
        final headers = Map<String, dynamic>.from(map['headers'] as Map);
        _transformHeadersMap(headers, transform);
        map['headers'] = headers;
        return '${rawTemplate.substring(0, commaBrace)},${jsonEncode(map)}';
      }
    } catch (_) {}
    return rawTemplate;
  }

  static void _stripHeadersInRule(Map<String, dynamic> rule) {
    _stripHeadersMap(rule['headers']);
    final contentRule = rule['contentRule'];
    if (contentRule is Map<String, dynamic>) {
      _stripHeadersMap(contentRule['mediaHeaders']);
    }
    final headerBlob = rule['header'];
    if (headerBlob is String && headerBlob.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(headerBlob);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          _stripHeadersMap(map);
          rule['header'] = jsonEncode(map);
        }
      } catch (_) {}
    }
    for (final key in const ['searchUrl', 'exploreUrl', 'searchBody', 'tocUrl']) {
      final v = rule[key];
      if (v is String && v.contains(',{')) {
        rule[key] = _mapInlineLines(v, _stripInlineOptionHeaders);
      }
    }
  }

  static void _stripHeadersMap(dynamic mapObj) {
    if (mapObj is! Map) return;
    final badKeys = mapObj.keys
        .where((k) => isSensitiveHeaderName(k.toString()))
        .toList(growable: false);
    for (final k in badKeys) {
      mapObj.remove(k);
    }
  }

  static String _stripInlineOptionHeaders(String rawTemplate) {
    final commaBrace = rawTemplate.indexOf(',{');
    if (commaBrace <= 0 || !rawTemplate.trimRight().endsWith('}')) {
      return rawTemplate;
    }
    final optStr = rawTemplate.substring(commaBrace + 1);
    try {
      final opt = jsonDecode(optStr);
      if (opt is! Map) return rawTemplate;
      final map = Map<String, dynamic>.from(opt);
      if (map['headers'] is Map) {
        final headers = Map<String, dynamic>.from(map['headers'] as Map);
        _stripHeadersMap(headers);
        if (headers.isEmpty) {
          map.remove('headers');
        } else {
          map['headers'] = headers;
        }
        if (map.isEmpty) {
          return rawTemplate.substring(0, commaBrace);
        }
        return '${rawTemplate.substring(0, commaBrace)},${jsonEncode(map)}';
      }
    } catch (_) {}
    return rawTemplate;
  }

  static bool _scanNeedsProtect(Map<String, dynamic> rule) {
    bool scanMap(dynamic mapObj) {
      if (mapObj is! Map) return false;
      for (final entry in mapObj.entries) {
        if (!isSensitiveHeaderName(entry.key.toString())) continue;
        final v = entry.value;
        if (v is String &&
            v.isNotEmpty &&
            !SecretCipher.isProtected(v)) {
          return true;
        }
      }
      return false;
    }

    if (scanMap(rule['headers'])) return true;
    final contentRule = rule['contentRule'];
    if (contentRule is Map && scanMap(contentRule['mediaHeaders'])) {
      return true;
    }
    for (final key in const ['searchUrl', 'exploreUrl', 'searchBody', 'tocUrl']) {
      final v = rule[key];
      if (v is! String || !v.contains(',{')) continue;
      for (final line in v.split(RegExp(r'\r?\n'))) {
        final commaBrace = line.indexOf(',{');
        if (commaBrace <= 0) continue;
        try {
          final opt = jsonDecode(line.substring(commaBrace + 1));
          if (opt is Map && scanMap(opt['headers'])) return true;
        } catch (_) {}
      }
    }
    return false;
  }
}
