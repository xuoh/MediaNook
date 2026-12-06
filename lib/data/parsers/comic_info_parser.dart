import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../core/utils/text_encoding.dart';

/// Metadata parsed from a ComicRack / Komga / Kavita standard `ComicInfo.xml`
/// inside a CBZ/ZIP archive or comic folder.
class ComicInfoData {
  const ComicInfoData({
    this.title,
    this.series,
    this.number,
    this.volume,
    this.summary,
    this.year,
    this.writer,
    this.publisher,
    this.rating,
  });

  final String? title;
  final String? series;
  final String? number;
  final int? volume;
  final String? summary;
  final int? year;
  final String? writer;
  final String? publisher;

  /// Normalized on a `0..10` scale (ComicRack `0..5` CommunityRating is
  /// automatically scaled to `0..10` to match MediaNook's unified rating scale).
  final double? rating;

  /// Builds a concise subtitle / originalTitle tag combining series & writer.
  String? get formattedAuthorOrSeries {
    final parts = <String>[
      if (writer != null && writer!.isNotEmpty) writer!,
      if (publisher != null && publisher!.isNotEmpty) publisher!,
    ];
    if (parts.isEmpty) return series;
    return parts.join(' · ');
  }
}

/// Parses a `ComicInfo.xml` byte payload (auto-detecting UTF-8 / UTF-16 / GBK).
/// Returns `null` if [bytes] is empty or not valid ComicInfo XML.
ComicInfoData? parseComicInfo(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final decoded = TextEncodingDetector.decodeBytes(bytes).text;
  final start = decoded.indexOf('<');
  if (start < 0) return null;

  XmlElement root;
  try {
    root = XmlDocument.parse(decoded.substring(start)).rootElement;
  } on XmlException {
    return null;
  } on StateError {
    return null;
  }

  if (root.name.local.toLowerCase() != 'comicinfo') return null;

  final title = _text(root, 'title');
  final series = _text(root, 'series');
  final number = _text(root, 'number');
  final volume = int.tryParse(_text(root, 'volume') ?? '');
  final summary = _text(root, 'summary');
  final year = int.tryParse(_text(root, 'year') ?? '');
  final writer =
      _text(root, 'writer') ?? _text(root, 'author') ?? _text(root, 'penciller');
  final publisher = _text(root, 'publisher');
  final rating = _parseRating(_text(root, 'communityrating'));

  if (title == null &&
      series == null &&
      summary == null &&
      year == null &&
      writer == null &&
      rating == null) {
    return null;
  }

  return ComicInfoData(
    title: title,
    series: series,
    number: number,
    volume: volume,
    summary: summary,
    year: (year != null && year >= 1900 && year <= 2100) ? year : null,
    writer: writer,
    publisher: publisher,
    rating: rating,
  );
}

String? _text(XmlElement parent, String lowerTag) {
  for (final child in parent.childElements) {
    if (child.name.local.toLowerCase() == lowerTag) {
      final t = child.innerText.trim();
      return t.isEmpty ? null : t;
    }
  }
  return null;
}

double? _parseRating(String? raw) {
  if (raw == null) return null;
  final val = double.tryParse(raw.replaceAll(',', '.'));
  if (val == null || val <= 0 || val > 10) return null;
  // Standard ComicInfo.xml CommunityRating uses 0..5 stars; scale to 0..10.
  final normalized = val <= 5.0 ? val * 2.0 : val;
  return double.parse(normalized.clamp(0.0, 10.0).toStringAsFixed(1));
}
