import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../core/utils/text_encoding.dart';

/// Metadata parsed from a local Kodi / Jellyfin / Emby `.nfo` file.
class NfoData {
  const NfoData({
    required this.root,
    this.title,
    this.originalTitle,
    this.author,
    this.publisher,
    this.year,
    this.rating,
    this.plot,
  });

  /// Lower-case XML root tag name: `movie`, `tvshow`, `comicinfo`, `epub`, `mobi`, etc.
  final String root;
  final String? title;
  final String? originalTitle;
  final String? author;
  final String? publisher;
  final int? year;

  /// Normalized rating on a `0..10` scale.
  final double? rating;
  final String? plot;
}

final _closingRoot = RegExp(
  r'</\s*(movie|tvshow|episodedetails|musicvideo|video)\s*>',
  caseSensitive: false,
);
final _yearPattern = RegExp(r'(1[89]|20|21)\d\d');

/// Parses a `.nfo` byte payload (auto-detecting UTF-8 / UTF-16 / GBK / Big5).
/// Returns `null` when [bytes] is not usable XML (e.g., plain-text scene NFOs).
NfoData? parseNfo(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final text = TextEncodingDetector.decodeBytes(bytes).text;
  final start = text.indexOf('<');
  if (start < 0) return null;
  final root = _parseRoot(text.substring(start));
  if (root == null) return null;

  final yearText = _childText(root, 'year') ??
      _childText(root, 'premiered') ??
      _childText(root, 'aired') ??
      _childText(root, 'releasedate');
  final yearMatch = yearText == null ? null : _yearPattern.firstMatch(yearText);

  return NfoData(
    root: root.name.local.toLowerCase(),
    title: _childText(root, 'title'),
    originalTitle: _childText(root, 'originaltitle'),
    year: yearMatch == null ? null : int.parse(yearMatch.group(0)!),
    rating: _rating(root),
    plot: _childText(root, 'plot') ?? _childText(root, 'outline'),
  );
}

XmlElement? _parseRoot(String xml) {
  try {
    return XmlDocument.parse(xml).rootElement;
  } on XmlException {
    // Kodi permits trailing URLs or release notes after the closing root tag.
    final matches = _closingRoot.allMatches(xml);
    if (matches.isEmpty) return null;
    try {
      return XmlDocument.parse(xml.substring(0, matches.last.end)).rootElement;
    } on XmlException {
      return null;
    } on StateError {
      return null;
    }
  } on StateError {
    return null;
  }
}

XmlElement? _child(XmlElement parent, String name) {
  for (final child in parent.childElements) {
    if (child.name.local.toLowerCase() == name) return child;
  }
  return null;
}

String? _childText(XmlElement parent, String name) {
  final text = _child(parent, name)?.innerText.trim();
  return text == null || text.isEmpty ? null : text;
}

double? _rating(XmlElement root) {
  double? parse(String? text) {
    if (text == null) return null;
    final value = double.tryParse(text.replaceAll(',', '.'));
    if (value == null || value <= 0 || value > 10) return null;
    return value;
  }

  // Modern Kodi format: <ratings><rating default="true"><value>8.2</value>...
  final ratings = _child(root, 'ratings');
  if (ratings != null) {
    XmlElement? chosen;
    for (final rating in ratings.childElements) {
      if (rating.name.local.toLowerCase() != 'rating') continue;
      chosen ??= rating;
      if (rating.getAttribute('default') == 'true') {
        chosen = rating;
        break;
      }
    }
    final value = chosen == null ? null : parse(_childText(chosen, 'value'));
    if (value != null) return value;
  }
  // Legacy format: <rating>8.2</rating>
  return parse(_childText(root, 'rating'));
}
