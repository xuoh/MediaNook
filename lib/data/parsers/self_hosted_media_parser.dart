import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';
import 'online_rule_evaluator.dart';

/// In-memory [RandomAccessByteSource] allowing MediaNook's existing EPUB / CBZ /
/// ZIP parsers to open downloaded Calibre OPDS archives directly without writing
/// temporary files to disk.
class MemoryRandomAccessByteSource implements RandomAccessByteSource {
  MemoryRandomAccessByteSource(this._bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Future<Uint8List> readRange(int offset, int count) async {
    if (offset >= _bytes.length || count <= 0) return Uint8List(0);
    final end = (offset + count).clamp(offset, _bytes.length);
    return Uint8List.sublistView(_bytes, offset, end);
  }

  @override
  Future<void> close() async {}
}

/// Pure-Dart protocol parsers for self-hosted **Jellyfin / Emby** REST APIs and
/// **Calibre / Calibre-Web OPDS** Atom catalogs.
abstract final class SelfHostedMediaParser {
  // ---- Jellyfin / Emby ----

  static String jellyfinIncludeTypesFor(MediaType mediaType) =>
      switch (mediaType) {
        MediaType.video => 'Movie,Series',
        MediaType.audio => 'MusicAlbum,AudioBook,Audio',
        MediaType.book => 'Book',
        MediaType.comic => 'Book',
      };

  static Map<String, String> jellyfinAuthHeaders(OnlineRuleSource source) {
    final token = source.headers['X-Emby-Token'] ??
        source.headers['x-emby-token'] ??
        source.headers['X-MediaBrowser-Token'] ??
        '';
    final isJellyfin = source.engineType == OnlineSourceEngineType.jellyfin;
    final authValue =
        'MediaBrowser Client="MediaNook", Device="Windows", DeviceId="medianook-desktop", Version="4.0.0"${token.isNotEmpty ? ', Token="$token"' : ''}';
    return {
      ...source.headers,
      if (token.isNotEmpty) 'X-Emby-Token': token,
      if (isJellyfin) 'Authorization': authValue,
      'Accept': 'application/json',
    };
  }

  static String? extractFirstJellyfinUserId(String usersJson) {
    try {
      final decoded = jsonDecode(usersJson);
      if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        final id = (decoded.first as Map)['Id']?.toString().trim();
        if (id != null && id.isNotEmpty) return id;
      }
    } catch (_) {}
    return null;
  }

  static String encodeJellyfinDetailRef(
    OnlineRuleSource source,
    String itemType,
    String itemId,
  ) =>
      '${source.normalizedBaseUrl}/__mn_jf/${Uri.encodeComponent(itemType)}/${Uri.encodeComponent(itemId)}';

  static ({String itemType, String itemId})? decodeJellyfinDetailRef(
    String detailUrl,
  ) {
    const marker = '/__mn_jf/';
    final idx = detailUrl.indexOf(marker);
    if (idx < 0) return null;
    final rest = detailUrl.substring(idx + marker.length);
    final slash = rest.indexOf('/');
    if (slash < 0) return null;
    return (
      itemType: Uri.decodeComponent(rest.substring(0, slash)),
      itemId: Uri.decodeComponent(rest.substring(slash + 1)),
    );
  }

  static List<OnlineSearchResult> parseJellyfinItems(
    OnlineRuleSource source,
    String jsonBody,
  ) {
    try {
      final decoded = jsonDecode(jsonBody);
      final rawItems = decoded is Map ? decoded['Items'] : decoded;
      if (rawItems is! List) return const [];
      final base = source.normalizedBaseUrl;
      final out = <OnlineSearchResult>[];

      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final id = (raw['Id'] ?? '').toString().trim();
        final name = (raw['Name'] ?? '').toString().trim();
        final itemType = (raw['Type'] ?? 'Movie').toString().trim();
        if (id.isEmpty || name.isEmpty) continue;

        final imageTags = raw['ImageTags'];
        final hasPrimary = imageTags is Map && imageTags['Primary'] != null;
        final albumId = (raw['AlbumId'] ?? '').toString().trim();
        final hasAlbumPrimary =
            albumId.isNotEmpty && raw['AlbumPrimaryImageTag'] != null;
        final coverUrl = hasPrimary
            ? '$base/Items/$id/Images/Primary?maxWidth=480&quality=90'
            : (hasAlbumPrimary
                ? '$base/Items/$albumId/Images/Primary?maxWidth=480&quality=90'
                : null);
        final overview = (raw['Overview'] ?? '').toString().trim();
        final year = raw['ProductionYear']?.toString().trim() ?? '';
        String? author;
        if (raw['AlbumArtist'] is String &&
            (raw['AlbumArtist'] as String).trim().isNotEmpty) {
          author = (raw['AlbumArtist'] as String).trim();
        } else if (raw['Artists'] is List && (raw['Artists'] as List).isNotEmpty) {
          author = (raw['Artists'] as List).map((e) => '$e').join(', ');
        } else if (year.isNotEmpty) {
          author = year;
        }
        String? category;
        if (raw['Genres'] is List && (raw['Genres'] as List).isNotEmpty) {
          category = (raw['Genres'] as List).take(2).map((e) => '$e').join(' / ');
        } else {
          category = itemType;
        }

        out.add(
          OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: source.mediaType,
            title: name,
            detailUrl: encodeJellyfinDetailRef(source, itemType, id),
            author: author,
            coverUrl: coverUrl,
            summary: overview.isEmpty ? null : overview,
            category: category,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static List<OnlineChapter> parseJellyfinChildChapters(
    OnlineRuleSource source,
    String jsonBody, {
    required bool isAudio,
  }) {
    try {
      final decoded = jsonDecode(jsonBody);
      final rawItems = decoded is Map ? decoded['Items'] : decoded;
      if (rawItems is! List) return const [];
      final base = source.normalizedBaseUrl;
      final chapters = <OnlineChapter>[];
      final audioDiscs = <int>{};
      if (isAudio) {
        for (final raw in rawItems) {
          if (raw is Map && raw['ParentIndexNumber'] is num) {
            audioDiscs.add((raw['ParentIndexNumber'] as num).toInt());
          }
        }
      }
      final multiDiscAudio = isAudio && audioDiscs.length > 1;
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final id = (raw['Id'] ?? '').toString().trim();
        final name = (raw['Name'] ?? '').toString().trim();
        if (id.isEmpty) continue;
        final season = (raw['ParentIndexNumber'] as num?)?.toInt();
        final epNum = (raw['IndexNumber'] as num?)?.toInt();
        final String displayTitle;
        if (!isAudio && season != null && epNum != null) {
          final s = season.toString().padLeft(2, '0');
          final e = epNum.toString().padLeft(2, '0');
          displayTitle = 'S${s}E$e · ${name.isNotEmpty ? name : 'Episode $epNum'}';
        } else if (multiDiscAudio && season != null && epNum != null) {
          final e = epNum.toString().padLeft(2, '0');
          displayTitle = 'D$season-$e · ${name.isNotEmpty ? name : 'Track $epNum'}';
        } else if (epNum != null) {
          final e = epNum.toString().padLeft(2, '0');
          displayTitle = '$e · ${name.isNotEmpty ? name : 'Track $epNum'}';
        } else {
          displayTitle = name.isNotEmpty ? name : 'Item ${chapters.length + 1}';
        }
        final streamUrl = isAudio
            ? '$base/Audio/$id/stream?static=true'
            : '$base/Videos/$id/stream?static=true';
        chapters.add(
          OnlineChapter(
            index: chapters.length,
            title: displayTitle,
            url: streamUrl,
          ),
        );
      }
      return chapters;
    } catch (_) {
      return const [];
    }
  }

  /// Extracts the Jellyfin/Emby audio item ID from a `/Audio/<id>/stream` URL.
  static String? extractJellyfinAudioIdFromStreamUrl(String streamUrl) {
    final m = RegExp(r'/Audio/([^/?#]+)/').firstMatch(streamUrl);
    if (m == null) return null;
    final id = Uri.decodeComponent(m.group(1) ?? '').trim();
    return id.isEmpty ? null : id;
  }

  /// Converts Jellyfin's `/Audio/<id>/Lyrics` JSON response (`Lyrics: [{Start, Text}]`,
  /// where `Start` is in .NET 100-nanosecond ticks) into standard `.lrc` text.
  static String? parseJellyfinLyricsToLrc(String jsonBody) {
    try {
      final decoded = jsonDecode(jsonBody);
      if (decoded is! Map) return null;
      final lyrics = decoded['Lyrics'];
      if (lyrics is! List || lyrics.isEmpty) return null;
      final buf = StringBuffer();
      for (final entry in lyrics) {
        if (entry is! Map) continue;
        final text = (entry['Text'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final ticks = (entry['Start'] as num?)?.toInt();
        if (ticks != null && ticks >= 0) {
          final totalMs = ticks ~/ 10000;
          final minutes = totalMs ~/ 60000;
          final seconds = (totalMs % 60000) ~/ 1000;
          final centis = (totalMs % 1000) ~/ 10;
          final tag = '[${minutes.toString().padLeft(2, '0')}:'
              '${seconds.toString().padLeft(2, '0')}.'
              '${centis.toString().padLeft(2, '0')}]';
          buf.writeln('$tag$text');
        } else {
          buf.writeln(text);
        }
      }
      final out = buf.toString().trim();
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  // ---- Calibre / OPDS Atom 1.2 ----

  static String _resolveOpenSearchUrl(String baseUrl, String template) =>
      OnlineRuleEvaluator.resolveUrl(baseUrl, template).replaceAllMapped(
        RegExp('%7BsearchTerms%7D', caseSensitive: false),
        (_) => '{searchTerms}',
      );

  static ({
    List<OnlineSearchResult> entries,
    String? firstSubCatalogUrl,
    String? openSearchUrl,
  }) parseOpdsFeed(
    OnlineRuleSource source,
    String feedUrl,
    String xmlBody,
  ) {
    final doc = XmlDocument.parse(xmlBody.trim());
    final feed = doc.rootElement;

    String? openSearchUrl;
    for (final link in feed.childElements) {
      if (link.localName.toLowerCase() != 'link') continue;
      final rel = (link.getAttribute('rel') ?? '').toLowerCase();
      final type = (link.getAttribute('type') ?? '').toLowerCase();
      final href = link.getAttribute('href')?.trim() ?? '';
      if (rel == 'search' && href.isNotEmpty) {
        openSearchUrl = _resolveOpenSearchUrl(feedUrl, href);
        if (type.contains('atom')) break;
      }
    }

    final results = <OnlineSearchResult>[];
    String? firstSubCatalogUrl;

    for (final entry in feed.childElements) {
      if (entry.localName.toLowerCase() != 'entry') continue;
      final title =
          entry.findElements('title').firstOrNull?.innerText.trim() ?? '';
      final author = entry
          .findElements('author')
          .firstOrNull
          ?.findElements('name')
          .firstOrNull
          ?.innerText
          .trim();
      final summary = (entry.findElements('summary').firstOrNull?.innerText ??
              entry.findElements('content').firstOrNull?.innerText ??
              '')
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      String? coverUrl;
      String? acquisitionUrl;
      int bestPriority = -1;
      String? subsectionUrl;

      for (final link in entry.childElements) {
        if (link.localName.toLowerCase() != 'link') continue;
        final rel = (link.getAttribute('rel') ?? '').toLowerCase();
        final type = (link.getAttribute('type') ?? '').toLowerCase();
        final href = link.getAttribute('href')?.trim() ?? '';
        if (href.isEmpty) continue;
        final resolved = OnlineRuleEvaluator.resolveUrl(feedUrl, href);

        if (rel.contains('opds-spec.org/image') ||
            rel.contains('thumbnail') ||
            type.startsWith('image/')) {
          if (coverUrl == null || !rel.contains('thumbnail')) {
            coverUrl = resolved;
          }
          continue;
        }

        if (rel.contains('opds-spec.org/acquisition')) {
          final prio = _opdsAcquisitionPriority(type, resolved, source.mediaType);
          if (prio > bestPriority) {
            bestPriority = prio;
            acquisitionUrl = resolved;
          }
          continue;
        }

        if ((rel == 'subsection' ||
                rel.contains('opds-spec.org/sort') ||
                type.contains('kind=acquisition')) &&
            subsectionUrl == null) {
          subsectionUrl = resolved;
        }
      }

      if (acquisitionUrl != null && title.isNotEmpty) {
        results.add(
          OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: source.mediaType,
            title: title,
            detailUrl: acquisitionUrl,
            author: (author != null && author.isNotEmpty) ? author : null,
            coverUrl: coverUrl,
            summary: summary.isEmpty ? null : summary,
            category: 'OPDS',
          ),
        );
      } else if (firstSubCatalogUrl == null && subsectionUrl != null) {
        firstSubCatalogUrl = subsectionUrl;
      }
    }

    return (
      entries: results,
      firstSubCatalogUrl: firstSubCatalogUrl,
      openSearchUrl: openSearchUrl,
    );
  }

  /// Extracts a `{searchTerms}` Atom search URL template from an OpenSearch
  /// description XML document.
  static String? parseOpenSearchTemplate(String baseUrl, String xmlBody) {
    try {
      final doc = XmlDocument.parse(xmlBody.trim());
      String? fallback;
      for (final el in doc.rootElement.childElements) {
        if (el.localName != 'Url') continue;
        final type = el.getAttribute('type')?.toLowerCase();
        final tpl = el.getAttribute('template')?.trim() ?? '';
        if (tpl.isNotEmpty && tpl.contains('{searchTerms}')) {
          final url = _resolveOpenSearchUrl(baseUrl, tpl);
          if (type?.contains('atom') ?? false) return url;
          if (type == null || type.contains('xml')) fallback ??= url;
        }
      }
      return fallback;
    } catch (_) {}
    return null;
  }

  static int _opdsAcquisitionPriority(
    String mime,
    String url,
    MediaType mediaType,
  ) {
    final lowUrl = url.toLowerCase();
    if (mediaType == MediaType.comic) {
      if (mime.contains('comicbook') || lowUrl.endsWith('.cbz') || lowUrl.endsWith('.zip')) {
        return 100;
      }
      if (mime.contains('epub') || lowUrl.endsWith('.epub')) return 50;
      return 10;
    }
    if (mime.contains('epub') || lowUrl.endsWith('.epub')) return 100;
    if (mime.contains('text/plain') || lowUrl.endsWith('.txt')) return 80;
    if (mime.contains('text/html') || lowUrl.endsWith('.html')) return 60;
    if (mime.contains('pdf') || lowUrl.endsWith('.pdf')) return 40;
    return 20;
  }
}
