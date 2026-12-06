import 'dart:convert';

import '../constants/media_constants.dart';
import '../../domain/entities/media_enums.dart';

/// Normalizes a single excluded subdirectory rule into POSIX forward-slash form
/// with leading/trailing slashes stripped (e.g. `\\Extras\\Sample/` -> `Extras/Sample`).
String normalizeExcludePattern(String raw) {
  var s = raw.trim().replaceAll('\\', '/');
  s = s.replaceFirst(RegExp(r'^/+'), '').replaceFirst(RegExp(r'/+$'), '');
  while (s.contains('//')) {
    s = s.replaceAll('//', '/');
  }
  return s;
}

/// Normalizes and case-insensitively deduplicates a list of exclude rules.
List<String> normalizeExcludePatterns(Iterable<String> rawPatterns) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in rawPatterns) {
    final norm = normalizeExcludePattern(raw);
    if (norm.isEmpty) continue;
    final key = norm.toLowerCase();
    if (seen.add(key)) {
      out.add(norm);
    }
  }
  return out;
}

/// Serializes excluded subdirectory rules into compact JSON for SQLite storage.
String encodeExcludePatterns(Iterable<String> patterns) {
  final clean = normalizeExcludePatterns(patterns);
  if (clean.isEmpty) return '';
  return jsonEncode(clean);
}

/// Decodes excluded subdirectory rules stored in `media_sources.excluded_subdirs`.
List<String> decodeExcludePatterns(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final trimmed = raw.trim();
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is List) {
      return normalizeExcludePatterns(decoded.whereType<String>());
    }
  } catch (_) {
    // Fallback for plain newline/semicolon-separated strings.
  }
  return normalizeExcludePatterns(trimmed.split(RegExp(r'[\r\n;,]+')));
}

/// Returns `true` when [relativePath] (normalized with `/`, relative to source
/// root) matches any rule in [excludedPatterns]:
/// - Multi-segment rule (contains `/`, e.g. `Movies/Extras`): matches exact
///   path or any descendant (`Movies/Extras/...`), case-insensitive.
/// - Single-segment rule (no `/`, e.g. `花絮`, `Sample`, `Extras`): matches any
///   path segment at any depth (`花絮`, `Series/花絮`, `A/B/花絮/clip.mp4`),
///   case-insensitive.
bool isExcludedRelativePath(
  String relativePath,
  List<String> excludedPatterns,
) {
  if (excludedPatterns.isEmpty) return false;
  final normPath = normalizeExcludePattern(relativePath).toLowerCase();
  if (normPath.isEmpty) return false;
  final segments = normPath.split('/');

  for (final rawRule in excludedPatterns) {
    final rule = normalizeExcludePattern(rawRule).toLowerCase();
    if (rule.isEmpty) continue;
    if (rule.contains('/')) {
      if (normPath == rule || normPath.startsWith('$rule/')) {
        return true;
      }
    } else {
      if (segments.contains(rule)) {
        return true;
      }
    }
  }
  return false;
}

/// Computes a relative path from [sourceRoot] to [selectedFolder] if
/// [selectedFolder] lies strictly inside [sourceRoot]; otherwise returns `null`.
String? tryRelativeSubdirPath(String sourceRoot, String selectedFolder) {
  final normRoot = sourceRoot.trim().replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');
  final normSel = selectedFolder.trim().replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');
  if (normRoot.isEmpty || normSel.isEmpty) return null;
  final lowerRoot = normRoot.toLowerCase();
  final lowerSel = normSel.toLowerCase();
  if (!lowerSel.startsWith('$lowerRoot/')) return null;
  final rel = normSel.substring(normRoot.length + 1);
  final clean = normalizeExcludePattern(rel);
  return clean.isEmpty ? null : clean;
}

/// Returns `true` when [relativePath] matches an exact individually excluded
/// item path in [excludedItems] (case-insensitive, normalized POSIX slashes).
/// Unlike [isExcludedRelativePath], sibling files in the same folder are NOT
/// affected.
bool isExactExcludedItemPath(
  String relativePath,
  List<String> excludedItems,
) {
  if (excludedItems.isEmpty) return false;
  final normPath = normalizeExcludePattern(relativePath).toLowerCase();
  if (normPath.isEmpty) return false;
  for (final raw in excludedItems) {
    final normRule = normalizeExcludePattern(raw).toLowerCase();
    if (normRule.isNotEmpty && normPath == normRule) {
      return true;
    }
  }
  return false;
}

/// Canonical field keys supported by `media_items.user_edited_fields`.
abstract final class UserEditableField {
  static const String title = 'title';
  static const String author = 'author';
  static const String summary = 'summary';
}

/// Serializes user-locked metadata field keys into compact sorted JSON.
String encodeUserEditedFields(Iterable<String> fields) {
  final clean = fields
      .map((f) => f.trim().toLowerCase())
      .where((f) => f.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  if (clean.isEmpty) return '';
  return jsonEncode(clean);
}

/// Decodes user-locked metadata field keys from `media_items.user_edited_fields`.
Set<String> decodeUserEditedFields(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const <String>{};
  final trimmed = raw.trim();
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is List) {
      return decoded
          .whereType<String>()
          .map((f) => f.trim().toLowerCase())
          .where((f) => f.isNotEmpty)
          .toSet();
    }
  } catch (_) {}
  return trimmed
      .split(RegExp(r'[\s,;]+'))
      .map((f) => f.trim().toLowerCase())
      .where((f) => f.isNotEmpty)
      .toSet();
}

/// Returns `true` if a file extension (e.g. `.epub`, `.cbz`, `.mp4`, `.mp3`, `.pdf`)
/// can be imported as a single media item.
bool isSupportedSingleMediaExtension(String ext) {
  final lower = ext.toLowerCase();
  return MediaConstants.isBookExtension(lower) ||
      MediaConstants.isComicFileExtension(lower) ||
      MediaConstants.isVideoExtension(lower) ||
      MediaConstants.isAudioExtension(lower);
}

/// Returns `true` when [ext] can belong to multiple media libraries (e.g. `.pdf`
/// can be opened as either a Book or a Comic).
bool isAmbiguousSingleFileExtension(String ext) =>
    ext.toLowerCase() == '.pdf';

/// Infers the most appropriate [MediaType] for a single file extension.
/// Returns `null` when [ext] is unsupported.
MediaType? inferMediaTypeForExtension(
  String ext, {
  MediaType pdfPreferredType = MediaType.book,
}) {
  final lower = ext.toLowerCase();
  if (lower == '.pdf') return pdfPreferredType;
  if (MediaConstants.isComicArchiveExtension(lower)) return MediaType.comic;
  if (MediaConstants.isBookExtension(lower)) return MediaType.book;
  if (MediaConstants.isVideoExtension(lower)) return MediaType.video;
  if (MediaConstants.isAudioExtension(lower)) return MediaType.audio;
  return null;
}

/// Returns `true` when [ext] is valid for importing into [mediaType].
bool isExtensionValidForMediaType(String ext, MediaType mediaType) {
  final lower = ext.toLowerCase();
  return switch (mediaType) {
    MediaType.book => MediaConstants.isBookExtension(lower),
    MediaType.comic => MediaConstants.isComicFileExtension(lower),
    MediaType.video => MediaConstants.isVideoExtension(lower),
    MediaType.audio => MediaConstants.isAudioExtension(lower),
  };
}
