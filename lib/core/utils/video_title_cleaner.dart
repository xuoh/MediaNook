/// Pure-Dart video filename / folder name cleaner for TMDB & Bangumi scraping.
///
/// Strips release group brackets, resolution/codec/audio tags, season/episode
/// markers, CJK release suffixes, and file extensions to extract a clean title
/// query, optional 4-digit release year, optional season hint, and fallback
/// search queries.
class CleanedVideoQuery {
  const CleanedVideoQuery({
    required this.query,
    this.year,
    this.seasonHint,
    this.fallbackQueries = const [],
  });

  final String query;
  final int? year;

  /// Explicit season number extracted from a series title such as
  /// `示例剧集第三季` -> `3`.
  final int? seasonHint;

  /// Secondary retry queries (e.g. stripped of leading director prefix or
  /// subtitle after colon) used automatically when the primary query yields no
  /// hits.
  final List<String> fallbackQueries;
}

final _extPattern = RegExp(
  r'\.(mkv|mp4|avi|mov|wmv|flv|webm|m4v|ts|m2ts|rmvb|mpg|mpeg|iso)$',
  caseSensitive: false,
);
final _bracketTagPattern = RegExp(r'(\[[^\]]*\]|【[^】]*】|\([^\)]*\)|（[^）]*）)');
final _yearInBracketPattern = RegExp(r'[\(\[（【]\s*((?:19|20)\d{2})\s*[\)\]）】]');
final _standaloneYearPattern = RegExp(r'(?:^|[\s._\-])((?:19|20)\d{2})(?:$|[\s._\-])');

final _cjkSeasonSuffixPattern = RegExp(
  r'[\s._\-]*第\s*([0-9]{1,2}|[一二三四五六七八九十两]+)\s*季(?:\s*(?:完结篇|最终季|前篇|后篇|上|下|part\s*\d+))?$',
  caseSensitive: false,
);
final _englishSeasonSuffixPattern = RegExp(
  r'[\s._\-]+(?:Season\s*(\d{1,2})|S(\d{1,2}))$',
  caseSensitive: false,
);

final _seasonEpisodePattern = RegExp(
  r'(?:^|[\s._\-])(S\d{1,2}E\d{1,3}|S\d{1,2}|EP?\d{1,3}|第\s*\d{1,3}\s*[话話集季]|全\s*\d{1,3}\s*[话話集]|Season\s*\d{1,2})(?:$|[\s._\-])',
  caseSensitive: false,
);

final _noiseTokenPattern = RegExp(
  r'(?:^|[\s._\-])('
  r'2160p|1080p|1080i|720p|480p|4k|uhd|hdr10\+?|hdr|dv|dolby\s*vision|'
  r'1920x1080|1280x720|3840x2160|'
  r'bluray|blu-ray|bdrip|bdremux|remux|web-dl|webdl|webrip|hdtv|dvdrip|bd|dvd|'
  r'hd中字|hd国语|hd粤语|hd双语|hd英语|tc中字|tc抢先版|tc清晰版|ts抢先版|ts中字|hd|tc|'
  r'x264|x265|h\.?264|h\.?265|hevc|avc|av1|vp9|10bit|8bit|hi10p|ma10p|yuv420p10|'
  r'aac|flac|flacx2|opus|dts-hd|dts|ac3|eac3|ddp\d\.\d|dd5\.1|truehd|atmos|'
  r'chs|cht|jpn|eng|gb|big5|jpsc|jptc|assx2|multi|sub|subs|dub|raw|raws|v\d|'
  r'mp4|mkv|avi|mov|wmv|flv|webm|'
  r'complete|fin|final|ova|oad|sp|specials?|ncop|nced|pv|cm|'
  r'简体|繁体|简中|繁中|简繁|简日|繁日|双语|国英双语|国粤英|国语|粤语|中字|双字|中英双字|'
  r'内嵌|内封|外挂|完结|未删减|未删减版|导演剪辑版|加长版|蓝光|高码版|修复版|重制版|'
  r'正片|超清|高清|标清|抢先版|清晰版|完整版'
  r')(?:$|[\s._\-])',
  caseSensitive: false,
);

final _cjkCompoundNoiseSuffix = RegExp(
  r'(?:蓝光|超清|高清|标清|国英|国粤英|国粤|粤英|3语|三语|双语|双字|中字|中英双字|中文字幕|'
  r'加长版|未删减版|未删减|导演剪辑版|公映版|重制版|修复版|抢先版|清晰版|完整版|正片|简体|繁体)+$',
);

final _separatorPattern = RegExp(r'[._]+');
final _multiSpacePattern = RegExp(r'\s{2,}');
final _trailingCjkPunct = RegExp(r'[。！？、，；：:\-_\s]+$');
final _leadingCjkPunct = RegExp(r'^[。！？、，；：:\-_\s]+');

/// Well-known director/creator prefixes occasionally glued onto Chinese fansub
/// movie releases (e.g. `[导演名片名]` -> `片名`).
const List<String> _knownDirectorPrefixes = [
  '新海诚',
  '宫崎骏',
  '今敏',
  '细田守',
  '庵野秀明',
  '大友克洋',
  '押井守',
  '岩井俊二',
  '是枝裕和',
  '克里斯托弗·诺兰',
  '诺兰',
  '斯皮尔伯格',
  '詹姆斯·卡梅隆',
  '卡梅隆',
  '昆汀',
  '姜文',
  '张艺谋',
  '周星驰',
  '王家卫',
  '李安',
];

int? _parseCjkNumeral(String raw) {
  final t = raw.trim();
  final arabic = int.tryParse(t);
  if (arabic != null) return arabic;
  const map = {
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '十': 10,
  };
  if (map.containsKey(t)) return map[t];
  if (t.startsWith('十') && t.length == 2 && map.containsKey(t[1])) {
    return 10 + map[t[1]]!;
  }
  return null;
}

/// Extracts a clean search query, optional release year, optional season hint,
/// and fallback retry queries from [rawName].
CleanedVideoQuery cleanVideoTitleForScrape(String rawName) {
  var text = rawName.trim();
  if (text.isEmpty) return const CleanedVideoQuery(query: '');

  // Strip extension if present.
  text = text.replaceFirst(_extPattern, '');

  // Extract explicit year inside brackets first (e.g. "Movie A (2010)" or "[2016]").
  int? year;
  final bracketYear = _yearInBracketPattern.firstMatch(text);
  if (bracketYear != null) {
    year = int.tryParse(bracketYear.group(1)!);
    text = text.replaceFirst(bracketYear.group(0)!, ' ');
  }

  // Handle fansub-style bracketed names like "[SubGroup][2016][MovieTitle][1080P][MP4]".
  final trimmedWithoutBrackets = text.replaceAll(_bracketTagPattern, ' ').trim();
  if (trimmedWithoutBrackets.isEmpty) {
    final chunks = <String>[];
    for (final m in _bracketTagPattern.allMatches(text)) {
      final raw = m.group(0)!;
      final inner = raw.substring(1, raw.length - 1).trim();
      if (inner.isNotEmpty) chunks.add(inner);
    }
    if (chunks.length >= 2) {
      // Skip index 0 (almost always fansub group), clean remaining chunks.
      String best = '';
      for (var i = 1; i < chunks.length; i++) {
        final candidate = _stripNoise(chunks[i]);
        if (candidate.length > best.length &&
            !RegExp(r'^\d{1,3}$').hasMatch(candidate)) {
          best = candidate;
        }
      }
      text = best.isNotEmpty ? best : chunks.first;
    } else if (chunks.length == 1) {
      text = chunks.first;
    }
  } else {
    text = trimmedWithoutBrackets;
  }

  // Extract standalone year if not found in brackets (e.g. "Movie.2010.1080p"
  // or "影片名-1999_蓝光双语").
  if (year == null) {
    final standaloneYear = _standaloneYearPattern.firstMatch(text);
    if (standaloneYear != null) {
      final parsed = int.tryParse(standaloneYear.group(1)!);
      final beforeYear = text.substring(0, standaloneYear.start).trim();
      if (parsed != null && beforeYear.length >= 2) {
        year = parsed;
        text = text.substring(0, standaloneYear.start);
      }
    }
  }

  // Detect & strip trailing season marker (e.g. "示例剧集第三季").
  int? seasonHint;
  final cjkSeasonMatch = _cjkSeasonSuffixPattern.firstMatch(text);
  if (cjkSeasonMatch != null && cjkSeasonMatch.start >= 2) {
    seasonHint = _parseCjkNumeral(cjkSeasonMatch.group(1)!);
    text = text.substring(0, cjkSeasonMatch.start).trim();
  } else {
    final enSeasonMatch = _englishSeasonSuffixPattern.firstMatch(text);
    if (enSeasonMatch != null && enSeasonMatch.start >= 2) {
      seasonHint =
          int.tryParse(enSeasonMatch.group(1) ?? enSeasonMatch.group(2) ?? '');
      text = text.substring(0, enSeasonMatch.start).trim();
    }
  }

  text = _stripNoise(text);
  var primary = text.isEmpty ? rawName.trim() : text;

  // Build ordered fallback queries for tricky Chinese release titles.
  final fallbacks = <String>[];
  void addFallback(String q) {
    final cleaned = q.trim();
    if (cleaned.length >= 2 &&
        cleaned != primary &&
        !fallbacks.contains(cleaned)) {
      fallbacks.add(cleaned);
    }
  }

  for (final dir in _knownDirectorPrefixes) {
    if (primary.startsWith(dir) && primary.length > dir.length + 1) {
      final withoutDirector = primary
          .substring(dir.length)
          .replaceFirst(_leadingCjkPunct, '')
          .replaceFirst(_trailingCjkPunct, '')
          .trim();
      if (withoutDirector.length >= 2) {
        final rawWithDirector = primary;
        primary = withoutDirector;
        addFallback(rawWithDirector);
        break;
      }
    }
  }

  // Colon subtitle split (e.g. "主标题：副标题" -> "主标题").
  final colonIdx = primary.indexOf(RegExp(r'[：:]'));
  if (colonIdx >= 2) {
    addFallback(primary.substring(0, colonIdx));
  }
  final middleDotCleaned = primary.replaceAll('·', ' ').replaceAll(_multiSpacePattern, ' ').trim();
  if (middleDotCleaned != primary) {
    addFallback(middleDotCleaned);
  }

  return CleanedVideoQuery(
    query: primary,
    year: year,
    seasonHint: seasonHint,
    fallbackQueries: fallbacks,
  );
}

String _stripNoise(String input) {
  var s = input.replaceAll(_separatorPattern, ' ');
  final seMatch = _seasonEpisodePattern.firstMatch(s);
  if (seMatch != null && seMatch.start >= 2) {
    s = s.substring(0, seMatch.start);
  }
  for (var i = 0; i < 4; i++) {
    final next = s.replaceAll(_noiseTokenPattern, ' ');
    if (next == s) break;
    s = next;
  }
  // Remove glued Chinese release suffixes like "蓝光国英双语双字加长版".
  s = s.replaceFirst(_cjkCompoundNoiseSuffix, '').trim();
  s = s.replaceFirst(_trailingCjkPunct, '').replaceFirst(_leadingCjkPunct, '');
  s = s.replaceAll(_multiSpacePattern, ' ').trim();
  return s;
}

/// Extracts displayable media quality/format badges from a raw video filename
/// (e.g. `1080P`, `4K`, `BDrip`, `HEVC`, `MP4`, `国英双语`) for cinema detail views.
List<String> extractVideoMediaTags(String rawNameOrPath) {
  final tags = <String>[];
  void add(String label) {
    if (!tags.contains(label)) tags.add(label);
  }

  final upper = rawNameOrPath.toUpperCase();
  if (upper.contains('2160P') || upper.contains('4K') || upper.contains('UHD')) {
    add('4K UHD');
  } else if (upper.contains('1080P') || upper.contains('1920X1080')) {
    add('1080P');
  } else if (upper.contains('720P') || upper.contains('1280X720')) {
    add('720P');
  }

  if (upper.contains('BLURAY') ||
      upper.contains('BLU-RAY') ||
      upper.contains('BDRIP') ||
      upper.contains('REMUX') ||
      rawNameOrPath.contains('蓝光')) {
    add('Blu-ray');
  } else if (upper.contains('WEB-DL') ||
      upper.contains('WEBDL') ||
      upper.contains('WEBRIP')) {
    add('WEB-DL');
  }

  if (upper.contains('HDR') || upper.contains('DOLBY VISION')) {
    add('HDR');
  }
  if (upper.contains('HEVC') || upper.contains('X265') || upper.contains('H265')) {
    add('HEVC');
  } else if (upper.contains('AV1')) {
    add('AV1');
  } else if (upper.contains('X264') || upper.contains('H264')) {
    add('H.264');
  }

  if (rawNameOrPath.contains('国粤英') || rawNameOrPath.contains('3语')) {
    add('国粤英三语');
  } else if (rawNameOrPath.contains('国英双语')) {
    add('国英双语');
  } else if (rawNameOrPath.contains('双语')) {
    add('双语');
  }

  final extMatch = _extPattern.firstMatch(rawNameOrPath);
  if (extMatch != null) {
    add(extMatch.group(1)!.toUpperCase());
  }

  return tags;
}
