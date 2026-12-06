import 'package:xml/xml.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// Pure-Dart parser for standard **Podcast RSS 2.0 / iTunes / Atom** feeds
/// (AntennaPod ecosystem).
abstract final class PodcastRssParser {
  /// Parses a fetched RSS/Atom XML payload for [source] into a show summary
  /// card ([OnlineSearchResult]) plus ordered audio [OnlineChapter] episodes.
  static ({OnlineSearchResult showItem, List<OnlineChapter> episodes})
      parseFeed(
    OnlineRuleSource source,
    String xmlBody,
  ) {
    final doc = XmlDocument.parse(xmlBody.trim());
    final channel = doc.findAllElements('channel').firstOrNull;
    if (channel != null) {
      return _parseRssChannel(source, channel);
    }
    return _parseAtomFeed(source, doc.rootElement);
  }

  /// Filters a podcast RSS feed locally against [query], returning the show
  /// card if the show metadata OR any episode title/summary matches.
  static List<OnlineSearchResult> searchFeed(
    OnlineRuleSource source,
    String xmlBody,
    String query,
  ) {
    final parsed = parseFeed(source, xmlBody);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return parsed.episodes.isEmpty ? const [] : [parsed.showItem];
    }
    final hay = [
      parsed.showItem.title,
      parsed.showItem.author ?? '',
      parsed.showItem.summary ?? '',
    ].join(' ').toLowerCase();
    if (hay.contains(q)) return [parsed.showItem];
    final episodeMatch = parsed.episodes.any(
      (ep) => ep.title.toLowerCase().contains(q),
    );
    return episodeMatch ? [parsed.showItem] : const [];
  }

  static ({OnlineSearchResult showItem, List<OnlineChapter> episodes})
      _parseRssChannel(OnlineRuleSource source, XmlElement channel) {
    String childText(XmlElement parent, List<String> localNames) {
      for (final name in localNames) {
        final low = name.toLowerCase();
        for (final el in parent.childElements) {
          if (el.localName.toLowerCase() == low) {
            final t = el.innerText.trim();
            if (t.isNotEmpty) return t;
          }
        }
      }
      return '';
    }

    String? findImage(XmlElement parent) {
      for (final el in parent.childElements) {
        final ln = el.localName.toLowerCase();
        if (ln == 'image') {
          final href = el.getAttribute('href')?.trim();
          if (href != null && href.isNotEmpty) return href;
          final urlChild = el
              .findElements('url')
              .firstOrNull
              ?.innerText
              .trim();
          if (urlChild != null && urlChild.isNotEmpty) return urlChild;
        }
      }
      return null;
    }

    final showTitle = childText(channel, ['title']);
    final author = childText(channel, ['author', 'creator', 'managingEditor']);
    final summary = _cleanText(childText(channel, ['summary', 'description']));
    final cover = findImage(channel);

    final episodes = <OnlineChapter>[];
    for (final item in channel.childElements) {
      if (item.localName.toLowerCase() != 'item') continue;
      final epTitle = childText(item, ['title']);
      String? audioUrl;
      for (final el in item.childElements) {
        final ln = el.localName.toLowerCase();
        if (ln == 'enclosure' || ln == 'content') {
          final u = el.getAttribute('url')?.trim() ?? '';
          if (u.startsWith('http://') || u.startsWith('https://')) {
            audioUrl = u;
            break;
          }
        }
      }
      if (audioUrl == null) continue;
      final duration = childText(item, ['duration']);
      final displayTitle = duration.isNotEmpty
          ? '${epTitle.isNotEmpty ? epTitle : 'Episode ${episodes.length + 1}'} · $duration'
          : (epTitle.isNotEmpty ? epTitle : 'Episode ${episodes.length + 1}');
      episodes.add(
        OnlineChapter(
          index: episodes.length,
          title: displayTitle,
          url: audioUrl,
        ),
      );
    }

    final showItem = OnlineSearchResult(
      sourceUuid: source.uuid,
      sourceName: source.name,
      mediaType: MediaType.audio,
      title: showTitle.isNotEmpty ? showTitle : source.name,
      detailUrl: source.normalizedBaseUrl,
      author: author.isEmpty ? null : author,
      coverUrl: cover,
      summary: summary.isEmpty ? null : summary,
      latestChapter: episodes.isNotEmpty ? episodes.first.title : null,
      category: 'Podcast',
    );
    return (showItem: showItem, episodes: episodes);
  }

  static ({OnlineSearchResult showItem, List<OnlineChapter> episodes})
      _parseAtomFeed(OnlineRuleSource source, XmlElement feed) {
    final title =
        feed.findElements('title').firstOrNull?.innerText.trim() ?? source.name;
    final author = feed
        .findElements('author')
        .firstOrNull
        ?.findElements('name')
        .firstOrNull
        ?.innerText
        .trim();
    final summary = _cleanText(
      feed.findElements('subtitle').firstOrNull?.innerText ?? '',
    );
    final cover = feed.findElements('logo').firstOrNull?.innerText.trim() ??
        feed.findElements('icon').firstOrNull?.innerText.trim();

    final episodes = <OnlineChapter>[];
    for (final entry in feed.childElements) {
      if (entry.localName.toLowerCase() != 'entry') continue;
      final epTitle =
          entry.findElements('title').firstOrNull?.innerText.trim() ?? '';
      String? audioUrl;
      for (final link in entry.findElements('link')) {
        final rel = (link.getAttribute('rel') ?? '').toLowerCase();
        final type = (link.getAttribute('type') ?? '').toLowerCase();
        final href = link.getAttribute('href')?.trim() ?? '';
        if ((rel == 'enclosure' || type.startsWith('audio/')) &&
            (href.startsWith('http://') || href.startsWith('https://'))) {
          audioUrl = href;
          break;
        }
      }
      if (audioUrl == null) continue;
      episodes.add(
        OnlineChapter(
          index: episodes.length,
          title: epTitle.isNotEmpty ? epTitle : 'Episode ${episodes.length + 1}',
          url: audioUrl,
        ),
      );
    }

    return (
      showItem: OnlineSearchResult(
        sourceUuid: source.uuid,
        sourceName: source.name,
        mediaType: MediaType.audio,
        title: title,
        detailUrl: source.normalizedBaseUrl,
        author: (author != null && author.isNotEmpty) ? author : null,
        coverUrl: (cover != null && cover.isNotEmpty) ? cover : null,
        summary: summary.isEmpty ? null : summary,
        latestChapter: episodes.isNotEmpty ? episodes.first.title : null,
        category: 'Podcast',
      ),
      episodes: episodes,
    );
  }

  static String _cleanText(String raw) {
    return raw
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
