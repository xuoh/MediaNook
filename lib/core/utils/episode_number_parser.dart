/// Pure-Dart season & episode number extractor for TV / Anime video filenames
/// and nested directory structures (including Chinese season folders, multi-level
/// `S03/part1` trees, `最终季` / `完结篇` final-season arcs, theatrical movies,
/// distinct spinoff sub-series folders, specials/NCOP/NCED/OAD, and CJK-attached
/// episode numbers).
class ParsedEpisodeNumber {
  const ParsedEpisodeNumber({
    this.season,
    this.episode,
    this.part,
    this.isSpecial = false,
    this.isMovie = false,
    this.isSpinoff = false,
    this.isFinalSeason = false,
    this.isFinaleArc = false,
  });

  /// `0` denotes Specials / OVA / OAD / Extras; `1+` denotes a regular season;
  /// `null` means no explicit numeric season was detected in this path alone.
  final int? season;
  final int? episode;

  /// Optional split-cour part index (e.g. `Part 1` -> `1`, `Part 2` -> `2`).
  final int? part;

  /// True ONLY for genuine non-mainline extras (`OVA`, `OAD`, `SP`, `Specials`,
  /// `NCOP`, `NCED`, `PV`, `CM`, `特典`, `番外`).
  final bool isSpecial;

  /// True for theatrical movie folders or filenames (`剧场版`, `Movie`, `Film`,
  /// `Gekijouban`, `电影版`).
  final bool isMovie;

  /// True for explicit spin-off / side-story folders (`外传`, `Spin-off`,
  /// `Gaiden`, `Side Story`, `前传`).
  final bool isSpinoff;

  /// True when folder or filename marks the Final Season (`最终季`, `最终章`,
  /// `最终篇`, `Final Season`, `完结篇`).
  final bool isFinalSeason;

  /// True specifically for `完结篇` / finale concluding arcs that belong
  /// at the end of the Final Season rather than in OVA.
  final bool isFinaleArc;
}

class ResolvedEpisodeSlot {
  const ResolvedEpisodeSlot({
    required this.season,
    required this.episode,
    required this.isSpecial,
    this.isMovie = false,
    this.subfolderGroup,
    this.seasonName,
  });

  /// `0` = Specials/OVA; `>= 1` = Regular Season; `null` = named movie / spin-off group.
  final int? season;
  final int episode;
  final bool isSpecial;
  final bool isMovie;
  final String? subfolderGroup;

  /// Clean human-readable label for named groups (e.g. `剧场版` or a spin-off
  /// subfolder name). Null for ordinary numeric seasons and standard OVA/Specials.
  final String? seasonName;
}

final _sxxExx = RegExp(
  r'(?:^|[\s._\-\[\(【（\u4e00-\u9fff])S(\d{1,2})\s*[.\-_ ]?E(\d{1,3})(?:$|[\s._\-\]\)】）vV])',
  caseSensitive: false,
);
final _xNotation = RegExp(
  r'(?:^|[\s._\-\[\(])(\d{1,2})x(\d{1,3})(?:$|[\s._\-\]\)])',
  caseSensitive: false,
);
final _epPrefix = RegExp(
  r'(?:^|[\s._\-\[\(【（])(?:EP|E)(\d{1,3})(?:$|[\s._\-\]\)】）vV])',
  caseSensitive: false,
);
final _cjkEpisode = RegExp(r'第\s*(\d{1,3})\s*[话話集回]');
final _cjkSeason = RegExp(r'第\s*([0-9]{1,2}|[一二三四五六七八九十两]+)\s*季');
final _seasonWord = RegExp(
  r'(?:^|[\s._\-\[\(【（\u4e00-\u9fff])(?:Season\s*(\d{1,2})|S(\d{1,2}))(?:$|[\s._\-\]\)】）\u4e00-\u9fff])',
  caseSensitive: false,
);
final _ordinalSeasonWord = RegExp(
  r'(?:^|[\s._\-\[\(【（])(?:(\d{1,2})(?:st|nd|rd|th)\s+season|season\s+(II|III|IV|V|VI|VII|VIII|IX|X))(?:$|[\s._\-\]\)】）])',
  caseSensitive: false,
);
final _partWord = RegExp(r'\bpart\s*(\d{1,2})\b', caseSensitive: false);

// Theatrical movie markers — separated from OVA/Specials so movies get their
// own `剧场版` tab instead of polluting Season 1/2 or OVA.
final _moviePattern = RegExp(
  r'(?:剧场版|劇場版|电影版|電影版|gekijouban|(?:^|[\s._\-\[\(【（\u4e00-\u9fff])(?:the\s+movie|movies?|films?)(?:$|[\s._\-\]\)】）\d\u4e00-\u9fff]))',
  caseSensitive: false,
);

// Explicit spin-off / side-story markers — routed into their own named tab.
final _spinoffFolderPattern = RegExp(
  r'(?:外传|外傳|spin[\s\-]?off|gaiden|side\s*story|前传|前傳)',
  caseSensitive: false,
);

// Genuine specials/extras ONLY — `完结篇` / `最终季` are mainline Final Season,
// and `剧场版` is handled by `_moviePattern`.
final _specialFolderWord = RegExp(
  r'(?:^|[\s._\-\[\(【（\u4e00-\u9fff])(specials?|ova|oad|sp|extras?|bonus|ncop|nced|特典|番外)(?:$|[\s._\-\]\)】）\u4e00-\u9fff])',
  caseSensitive: false,
);
final _specialFileWord = RegExp(
  r'(?:^|[\s._\-\[\(【（])(ncop|nced|pv|cm|ova|oad|sp|special|menu|trailer|preview)(?:$|[\s._\-\]\)】）\d])',
  caseSensitive: false,
);
final _finalSeasonPattern = RegExp(
  r'(最终季|最终章|最终篇|完结篇|final\s*season|kanketsu)',
  caseSensitive: false,
);
final _finaleArcPattern = RegExp(
  r'(完结篇|kanketsu)',
  caseSensitive: false,
);
final _structuralSubfolderPattern = RegExp(
  r'^(?:part\s*\d+|cour\s*\d+|disc\s*\d+|disk\s*\d+|cd\s*\d+|bd\s*\d*|vol\.?\s*\d+|前篇|后篇)$',
  caseSensitive: false,
);

final _bracketNumber = RegExp(r'[\[\(【（]\s*(\d{1,3})(?:v\d)?\s*[\]\)】）]');
final _dashNumber = RegExp(r'\s+-\s+(\d{1,3})(?:\s|\[|\(|v\d|\.)');
final _trailingNumber = RegExp(r'(?:^|[\s._\-])(\d{1,3})$');
final _cjkAttachedTrailingNumber = RegExp(r'[\u4e00-\u9fff](\d{1,3})$');

final _leadingBracketTag = RegExp(r'^\s*(?:\[[^\]]*\]|【[^】]*】|\([^)]*\))\s*');
final _trailingTechBracketTag = RegExp(
  r'\s*(?:\[(?:[^\]\n]*(?:1080|720|2160|4k|bdrip|webrip|bd|hevc|avc|x264|x265|10bit|8bit|flac|aac|mp4|mkv|chs|cht|gb|big5|jpn|sub|raw|v\d|(?:19|20)\d{2})[^\]\n]*)\]|【(?:[^】\n]*(?:1080|720|2160|4k|蓝光|简繁|简体|繁体|双语|字幕|高码)[^】\n]*)】|\((?:19|20)\d{2}\))\s*$',
  caseSensitive: false,
);

const Set<int> _resolutionNumbers = {480, 576, 720, 1080, 1440, 2160};

const Map<String, int> _romanNumerals = {
  'I': 1,
  'II': 2,
  'III': 3,
  'IV': 4,
  'V': 5,
  'VI': 6,
  'VII': 7,
  'VIII': 8,
  'IX': 9,
  'X': 10,
};

/// Converts Arabic digits, Roman numerals (`II`..`X`), or simple Chinese
/// numerals (`一`..`二十`) into an int.
int? parseSeasonNumeral(String raw) {
  final t = raw.trim();
  final arabic = int.tryParse(t);
  if (arabic != null) return arabic;
  final roman = _romanNumerals[t.toUpperCase()];
  if (roman != null) return roman;
  const map = {
    '零': 0,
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
  if (t.endsWith('十') && t.length == 2 && map.containsKey(t[0])) {
    return map[t[0]]! * 10;
  }
  return null;
}

/// Cleans fansub / resolution brackets from a subfolder name to produce a
/// crisp human-readable custom season tab label.
String cleanSubfolderSeasonLabel(String rawFolderName) {
  var s = rawFolderName.trim();
  if (s.isEmpty) return s;

  // Strip leading fansub tags only if meaningful content remains after them.
  while (true) {
    final m = _leadingBracketTag.firstMatch(s);
    if (m == null) break;
    final rest = s.substring(m.end).trim();
    if (rest.isEmpty) break;
    s = rest;
  }

  // Strip trailing technical / year bracket tags.
  while (true) {
    final next = s.replaceFirst(_trailingTechBracketTag, '').trim();
    if (next == s || next.isEmpty) break;
    s = next;
  }

  s = s.replaceAll(RegExp(r'[\s_]+'), ' ').trim();
  return s.isEmpty ? rawFolderName.trim() : s;
}

final _featureTitleSeparator = RegExp(r'^\s*[!！:：\-–—]+\s*');
final _featureSupplement = RegExp(
  r'^(?:特别篇|特別篇|预告|預告|片头|片頭|片尾|花絮|片段|第\s*[零一二三四五六七八九十两\d]+\s*[集话話回季]|(?:op|ed|teaser)\d*(?:\b|$))',
  caseSensitive: false,
);
final _titleLetter = RegExp(r'\p{L}', unicode: true);

/// A titled feature in the series root can omit the usual film marker. Use
/// both a numbered season directory and the series title followed by a
/// separate subtitle to distinguish it from loose episodes and extras.
bool _isNamedSeriesFeature(String seriesTitle, String filename) {
  final base = seriesTitle.replaceFirst(RegExp(r'[!！:：\-–—\s]+$'), '');
  final stem = cleanSubfolderSeasonLabel(
    filename.replaceFirst(RegExp(r'\.[^./\\]+$'), ''),
  );
  if (base.isEmpty || !stem.toLowerCase().startsWith(base.toLowerCase())) {
    return false;
  }
  final suffix = stem.substring(base.length);
  final separator = _featureTitleSeparator.matchAsPrefix(suffix);
  if (separator == null) return false;
  final subtitle = suffix.substring(separator.end);
  if (!_titleLetter.hasMatch(subtitle) ||
      _featureSupplement.hasMatch(subtitle)) {
    return false;
  }
  final markers = parseSeasonAndEpisode('$subtitle/_probe_.mkv');
  return markers.season == null &&
      markers.part == null &&
      !markers.isSpecial &&
      !markers.isSpinoff &&
      !markers.isFinalSeason;
}

String _normalizeForCompare(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r'[\s._\-·•:：!！?？,，、/\\\[\]\(\)（）【】]+'), '');
}

int? _detectTrailingSequelSeason(String cleanSub, String cleanRoot) {
  final m = RegExp(
    r'^(.*?)[\s._\-]*(?:(\d{1,2})|(II|III|IV|V))$',
    caseSensitive: false,
  ).firstMatch(cleanSub.trim());
  if (m == null) return null;

  final prefix = (m.group(1) ?? '').trim();
  if (prefix.isEmpty) return null;
  final numVal = m.group(2) != null
      ? int.tryParse(m.group(2)!)
      : _romanNumerals[(m.group(3) ?? '').toUpperCase()];
  if (numVal == null || numVal < 2 || numVal > 12) return null;

  final prefixNorm = _normalizeForCompare(prefix);
  final rootNorm = _normalizeForCompare(cleanRoot);
  if (rootNorm.isEmpty || prefixNorm.isEmpty) return null;

  if (prefixNorm == rootNorm ||
      (rootNorm.length >= 2 && prefixNorm.startsWith(rootNorm)) ||
      (prefixNorm.length >= 2 && rootNorm.startsWith(prefixNorm))) {
    return numVal;
  }
  return null;
}

bool _sharesSeriesPrefix(String aClean, String bClean) {
  final a = _normalizeForCompare(aClean);
  final b = _normalizeForCompare(bClean);
  if (a.isEmpty || b.isEmpty) return false;
  if (a == b) return true;
  final shorter = a.length <= b.length ? a : b;
  final longer = a.length <= b.length ? b : a;
  if (shorter.length < 3) return false;
  if (!longer.startsWith(shorter)) return false;
  // Require the remainder to be a short sequel tag (e.g. `r`, `s`, `next`, `plus`, `2`)
  // rather than a long distinct spin-off subtitle.
  final suffix = longer.substring(shorter.length);
  return suffix.length <= 5;
}

/// Extracts optional [season], [episode], [part], [isSpecial], [isMovie],
/// [isSpinoff], [isFinalSeason], and [isFinaleArc] from a chapter filename or
/// relative path.
ParsedEpisodeNumber parseSeasonAndEpisode(String rawNameOrPath) {
  final normalized = rawNameOrPath.replaceAll('\\', '/');
  final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
  final fileName = segments.isNotEmpty ? segments.last : normalized;
  final stem = fileName.replaceFirst(RegExp(r'\.[^./\\]+$'), '');

  // 1. Inspect ALL ancestor directories from innermost to outermost.
  int? folderSeason;
  int? folderPart;
  var isSpecial = false;
  var isMovie = false;
  var isSpinoff = false;
  var isFinalSeason = false;
  var isFinaleArc = false;

  for (var i = segments.length - 2; i >= 0; i--) {
    final seg = segments[i];
    if (_moviePattern.hasMatch(seg)) {
      isMovie = true;
    }
    if (_spinoffFolderPattern.hasMatch(seg)) {
      isSpinoff = true;
    }
    if (_specialFolderWord.hasMatch(seg)) {
      isSpecial = true;
    }
    if (_finalSeasonPattern.hasMatch(seg)) {
      isFinalSeason = true;
    }
    if (_finaleArcPattern.hasMatch(seg)) {
      isFinaleArc = true;
    }
    if (folderPart == null) {
      final pm = _partWord.firstMatch(seg);
      if (pm != null) {
        folderPart = int.tryParse(pm.group(1)!);
      } else if (seg.contains('前篇')) {
        folderPart = 1;
      } else if (seg.contains('后篇')) {
        folderPart = 2;
      }
    }
    if (folderSeason == null) {
      final cjkM = _cjkSeason.firstMatch(seg);
      if (cjkM != null) {
        folderSeason = parseSeasonNumeral(cjkM.group(1)!);
      } else {
        final ordM = _ordinalSeasonWord.firstMatch(seg);
        if (ordM != null) {
          folderSeason = parseSeasonNumeral(ordM.group(1) ?? ordM.group(2)!);
        } else {
          final sM = _seasonWord.firstMatch(seg);
          if (sM != null) {
            folderSeason = int.tryParse(sM.group(1) ?? sM.group(2) ?? '');
          }
        }
      }
    }
  }

  if (_moviePattern.hasMatch(stem)) {
    isMovie = true;
  }
  if (_finalSeasonPattern.hasMatch(stem)) {
    isFinalSeason = true;
  }
  if (_finaleArcPattern.hasMatch(stem)) {
    isFinaleArc = true;
  }

  // Check file stem itself for specials markers (e.g. NCOP, NCED, OAD, SP).
  if (!isMovie &&
      (_specialFileWord.hasMatch(stem) ||
          stem.contains('特典') ||
          stem.contains('番外'))) {
    isSpecial = true;
  }

  final effectiveFolderSeason =
      isMovie || isSpinoff ? null : (isSpecial ? 0 : folderSeason);

  ParsedEpisodeNumber buildResult({int? season, int? episode}) {
    final resolvedS = isMovie || isSpinoff
        ? null
        : (isSpecial ? 0 : season);
    return ParsedEpisodeNumber(
      season: resolvedS,
      episode: episode,
      part: folderPart,
      isSpecial: !isMovie && !isSpinoff && (isSpecial || resolvedS == 0),
      isMovie: isMovie,
      isSpinoff: isSpinoff && !isMovie,
      isFinalSeason: isFinalSeason,
      isFinaleArc: isFinaleArc,
    );
  }

  final m1 = _sxxExx.firstMatch(stem);
  if (m1 != null) {
    return buildResult(
      season: int.tryParse(m1.group(1)!),
      episode: int.tryParse(m1.group(2)!),
    );
  }

  final m2 = _xNotation.firstMatch(stem);
  if (m2 != null) {
    return buildResult(
      season: int.tryParse(m2.group(1)!),
      episode: int.tryParse(m2.group(2)!),
    );
  }

  final mCjk = _cjkEpisode.firstMatch(stem);
  if (mCjk != null) {
    final sCjk = _cjkSeason.firstMatch(stem);
    final parsedSeason =
        (sCjk != null ? parseSeasonNumeral(sCjk.group(1)!) : null) ??
            effectiveFolderSeason;
    return buildResult(
      season: parsedSeason,
      episode: int.tryParse(mCjk.group(1)!),
    );
  }

  final mEp = _epPrefix.firstMatch(stem);
  if (mEp != null) {
    return buildResult(
      season: effectiveFolderSeason,
      episode: int.tryParse(mEp.group(1)!),
    );
  }

  final mDash = _dashNumber.firstMatch(stem);
  if (mDash != null) {
    return buildResult(
      season: effectiveFolderSeason,
      episode: int.tryParse(mDash.group(1)!),
    );
  }

  for (final m in _bracketNumber.allMatches(stem)) {
    final numVal = int.tryParse(m.group(1)!);
    if (numVal != null &&
        numVal > 0 &&
        numVal < 1900 &&
        !_resolutionNumbers.contains(numVal)) {
      return buildResult(season: effectiveFolderSeason, episode: numVal);
    }
  }

  final trimmedStem = stem.trim();
  final mTrail = _trailingNumber.firstMatch(trimmedStem);
  if (mTrail != null) {
    final numVal = int.tryParse(mTrail.group(1)!);
    if (numVal != null &&
        numVal > 0 &&
        numVal < 1900 &&
        !_resolutionNumbers.contains(numVal)) {
      return buildResult(season: effectiveFolderSeason, episode: numVal);
    }
  }

  final mCjkTrail = _cjkAttachedTrailingNumber.firstMatch(trimmedStem);
  if (mCjkTrail != null) {
    final numVal = int.tryParse(mCjkTrail.group(1)!);
    if (numVal != null &&
        numVal > 0 &&
        numVal < 1900 &&
        !_resolutionNumbers.contains(numVal)) {
      return buildResult(season: effectiveFolderSeason, episode: numVal);
    }
  }

  return buildResult(season: effectiveFolderSeason);
}

String _stripSeriesRoot(String seriesRootRelPath, String chapterRelPath) {
  final root = seriesRootRelPath
      .replaceAll('\\', '/')
      .replaceAll(RegExp(r'^/+|/+$'), '');
  final chap =
      chapterRelPath.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
  if (root.isNotEmpty &&
      chap.toLowerCase().startsWith('${root.toLowerCase()}/')) {
    return chap.substring(root.length + 1);
  }
  return chap;
}

/// Returns the direct sub-folder name immediately below [seriesRootRelPath] for
/// [chapterRelPath], or `null` if the video file sits directly in the series
/// root folder.
String? extractDirectSeasonSubfolder(
  String seriesRootRelPath,
  String chapterRelPath,
) {
  final rest = _stripSeriesRoot(seriesRootRelPath, chapterRelPath);
  final parts = rest.split('/');
  if (parts.length < 2) return null;
  return parts.first;
}

enum _SubfolderKind {
  explicitSeason,
  finalSeason,
  special,
  movie,
  namedGroup,
  structural,
}

class _SubfolderDecision {
  const _SubfolderDecision({
    required this.kind,
    this.seasonNumber,
    this.seasonName,
  });

  final _SubfolderKind kind;
  final int? seasonNumber;
  final String? seasonName;
}

/// Unified series-wide season & episode resolver shared by the scanner,
/// scraper, and cinema UI:
/// - Routes theatrical movies (`剧场版` / `Movie` / `Film`) into a dedicated
///   `'剧场版'` named group instead of Season 1/2 or OVA;
/// - Routes distinct spin-off / side-story sibling subfolders into their own
///   cleaned named groups (even when their filenames contain `S01E01` that
///   would otherwise collide with the main series's Season 1!);
/// - Maps `最终季` / `Final Season` / `完结篇` folders to the series' Final Season
///   and appends `完结篇` episodes sequentially after the main Final Season;
/// - Handles split-cour `Part 2` episode restarts (`S03 part2 01..10` -> `13..22`);
/// - Infers Season 1, 2, ... for same-series sequel sibling subfolders.
List<ResolvedEpisodeSlot> resolveSeriesEpisodes({
  required String seriesRootRelPath,
  required List<({String relativePath, String title})> chapters,
  int? seriesTitleSeasonHint,
}) {
  if (chapters.isEmpty) return const [];

  final rootSegments = seriesRootRelPath
      .replaceAll('\\', '/')
      .split('/')
      .where((s) => s.isNotEmpty)
      .toList();
  final rootBaseClean = rootSegments.isNotEmpty
      ? cleanSubfolderSeasonLabel(rootSegments.last)
      : '';
  final rootBaseNorm = _normalizeForCompare(rootBaseClean);

  final relInsideList = [
    for (final ch in chapters)
      _stripSeriesRoot(seriesRootRelPath, ch.relativePath),
  ];
  final pathInfos = [
    for (final rel in relInsideList) parseSeasonAndEpisode(rel),
  ];
  final titleInfos = [
    for (final ch in chapters) parseSeasonAndEpisode(ch.title),
  ];
  final directSubs = [
    for (final ch in chapters)
      extractDirectSeasonSubfolder(seriesRootRelPath, ch.relativePath),
  ];

  // Collect ordered unique direct subfolders and their member indices.
  final subOrder = <String>[];
  final subIndices = <String, List<int>>{};
  for (var i = 0; i < chapters.length; i++) {
    final sub = directSubs[i];
    if (sub == null || sub.isEmpty) continue;
    if (!subIndices.containsKey(sub)) {
      subOrder.add(sub);
      subIndices[sub] = <int>[];
    }
    subIndices[sub]!.add(i);
  }

  // Phase 1: Classify direct subfolders from explicit folder cues first.
  final subDecisions = <String, _SubfolderDecision>{};
  final folderClaimedSeasons = <int>{};
  int? maxExplicitSeason;
  int? explicitFinalSeason;

  for (final sub in subOrder) {
    final subClean = cleanSubfolderSeasonLabel(sub);
    final subOnlyInfo = parseSeasonAndEpisode('$sub/_probe_.mkv');
    final indices = subIndices[sub]!;
    final allFilesMovie = indices.isNotEmpty &&
        indices.every((idx) => pathInfos[idx].isMovie || titleInfos[idx].isMovie);

    if (subOnlyInfo.isMovie || allFilesMovie) {
      subDecisions[sub] = const _SubfolderDecision(
        kind: _SubfolderKind.movie,
        seasonName: '剧场版',
      );
      continue;
    }

    if (subOnlyInfo.isSpinoff) {
      subDecisions[sub] = _SubfolderDecision(
        kind: _SubfolderKind.namedGroup,
        seasonName: subClean,
      );
      continue;
    }

    if (subOnlyInfo.isSpecial) {
      subDecisions[sub] = const _SubfolderDecision(
        kind: _SubfolderKind.special,
        seasonNumber: 0,
      );
      continue;
    }

    if (_structuralSubfolderPattern.hasMatch(subClean)) {
      subDecisions[sub] =
          const _SubfolderDecision(kind: _SubfolderKind.structural);
      continue;
    }

    final explicitS = subOnlyInfo.season ??
        _detectTrailingSequelSeason(subClean, rootBaseClean);
    if (explicitS != null && explicitS > 0) {
      subDecisions[sub] = _SubfolderDecision(
        kind: _SubfolderKind.explicitSeason,
        seasonNumber: explicitS,
      );
      folderClaimedSeasons.add(explicitS);
      if (maxExplicitSeason == null || explicitS > maxExplicitSeason) {
        maxExplicitSeason = explicitS;
      }
      if (subOnlyInfo.isFinalSeason &&
          (explicitFinalSeason == null || explicitS > explicitFinalSeason)) {
        explicitFinalSeason = explicitS;
      }
      continue;
    }

    if (subOnlyInfo.isFinalSeason) {
      subDecisions[sub] =
          const _SubfolderDecision(kind: _SubfolderKind.finalSeason);
      continue;
    }
  }

  // Also check file-level explicit seasons for files NOT in movie/spinoff/special folders.
  for (var i = 0; i < chapters.length; i++) {
    final sub = directSubs[i];
    final dec = sub != null ? subDecisions[sub] : null;
    if (dec != null &&
        (dec.kind == _SubfolderKind.movie ||
            dec.kind == _SubfolderKind.namedGroup ||
            dec.kind == _SubfolderKind.special)) {
      continue;
    }
    final info = pathInfos[i];
    if (info.isMovie || info.isSpinoff || info.isSpecial) continue;
    final s = info.season;
    if (s != null && s > 0) {
      if (maxExplicitSeason == null || s > maxExplicitSeason) {
        maxExplicitSeason = s;
      }
      if (info.isFinalSeason &&
          (explicitFinalSeason == null || s > explicitFinalSeason)) {
        explicitFinalSeason = s;
      }
    }
  }

  // Phase 2: Resolve unlabeled direct subfolders safely without colliding
  // spin-offs or standalone movies into Season 1 / Season 2.
  final unlabeledSubs = [
    for (final sub in subOrder)
      if (!subDecisions.containsKey(sub)) sub,
  ];

  if (unlabeledSubs.isNotEmpty) {
    final anyMultiEpSub = subOrder.any((s) => (subIndices[s]?.length ?? 0) >= 2);
    final anyExplicitEpInSeries = pathInfos.any((p) => p.episode != null);

    if (folderClaimedSeasons.isNotEmpty) {
      // Explicit numbered seasons ALREADY exist in sibling folders!
      for (final sub in unlabeledSubs) {
        final subClean = cleanSubfolderSeasonLabel(sub);
        final subNorm = _normalizeForCompare(subClean);
        final indices = subIndices[sub]!;

        // A folder whose cleaned name equals the series root itself represents Season 1
        // only when Season 1 is not already claimed by another folder.
        if (rootBaseNorm.isNotEmpty &&
            subNorm == rootBaseNorm &&
            !folderClaimedSeasons.contains(1)) {
          subDecisions[sub] = const _SubfolderDecision(
            kind: _SubfolderKind.explicitSeason,
            seasonNumber: 1,
          );
          folderClaimedSeasons.add(1);
          continue;
        }

        // Check if files inside all agree on a single unclaimed season >= 1
        // AND the folder isn't a distinct spinoff title colliding with Season 1.
        final fileSeasons = {
          for (final idx in indices)
            if (pathInfos[idx].season != null && pathInfos[idx].season! > 0)
              pathInfos[idx].season!,
        };
        if (fileSeasons.length == 1 &&
            !folderClaimedSeasons.contains(fileSeasons.single) &&
            (rootBaseNorm.isEmpty ||
                _sharesSeriesPrefix(subClean, rootBaseClean))) {
          final fs = fileSeasons.single;
          subDecisions[sub] = _SubfolderDecision(
            kind: _SubfolderKind.explicitSeason,
            seasonNumber: fs,
          );
          folderClaimedSeasons.add(fs);
          continue;
        }

        // Distinct sibling folder alongside explicit numbered seasons (spin-off
        // sub-series or unlabelled theatrical movie): preserve its own named tab!
        subDecisions[sub] = _SubfolderDecision(
          kind: _SubfolderKind.namedGroup,
          seasonName: subClean,
        );
      }
    } else {
      // No folder-level explicit seasons exist yet. Check file-level Sxx first
      // while guarding against two different folders both claiming S01!
      final fileClaimedOwners = <int, String>{};
      final fileSeasonMap = <String, Set<int>>{};
      for (final sub in unlabeledSubs) {
        fileSeasonMap[sub] = {
          for (final idx in subIndices[sub]!)
            if (pathInfos[idx].season != null && pathInfos[idx].season! > 0)
              pathInfos[idx].season!,
        };
      }

      // Give root-matching folder first priority when claiming file-level S01.
      final orderedForFileClaim = [...unlabeledSubs]..sort((a, b) {
          final aMatch =
              _normalizeForCompare(cleanSubfolderSeasonLabel(a)) == rootBaseNorm
                  ? 0
                  : 1;
          final bMatch =
              _normalizeForCompare(cleanSubfolderSeasonLabel(b)) == rootBaseNorm
                  ? 0
                  : 1;
          return aMatch.compareTo(bMatch);
        });

      final remainingUnlabeled = <String>[];
      for (final sub in orderedForFileClaim) {
        final subClean = cleanSubfolderSeasonLabel(sub);
        final fs = fileSeasonMap[sub]!;
        if (fs.length == 1) {
          final sNum = fs.single;
          if (!fileClaimedOwners.containsKey(sNum)) {
            fileClaimedOwners[sNum] = sub;
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.explicitSeason,
              seasonNumber: sNum,
            );
            continue;
          } else {
            // Collision! Another sibling folder already owns this season
            // (e.g. spin-off files tagged S01E01 alongside main series S01E01).
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.namedGroup,
              seasonName: subClean,
            );
            continue;
          }
        }
        remainingUnlabeled.add(sub);
      }

      // Restore original natural directory order for remaining unlabeled folders.
      final remainingInOrder = [
        for (final sub in unlabeledSubs)
          if (remainingUnlabeled.contains(sub)) sub,
      ];

      if (remainingInOrder.isNotEmpty) {
        // Choose the primary series anchor among remaining unlabeled folders
        // (preferring root match or multi-episode folders).
        final primaryCandidates = remainingInOrder.where((sub) {
          final idxs = subIndices[sub]!;
          final isSingleUnnumbered = idxs.length == 1 &&
              anyMultiEpSub &&
              anyExplicitEpInSeries &&
              pathInfos[idxs.single].episode == null;
          return !isSingleUnnumbered;
        }).toList();

        final anchorSub = primaryCandidates.firstWhere(
          (sub) =>
              rootBaseNorm.isNotEmpty &&
              _sharesSeriesPrefix(cleanSubfolderSeasonLabel(sub), rootBaseClean),
          orElse: () => primaryCandidates.isNotEmpty
              ? primaryCandidates.first
              : remainingInOrder.first,
        );
        final anchorClean = cleanSubfolderSeasonLabel(anchorSub);

        var nextSeason = 1;
        while (fileClaimedOwners.containsKey(nextSeason)) {
          nextSeason++;
        }

        for (final sub in remainingInOrder) {
          final subClean = cleanSubfolderSeasonLabel(sub);
          final idxs = subIndices[sub]!;
          final isSingleUnnumberedExtra = idxs.length == 1 &&
              anyMultiEpSub &&
              anyExplicitEpInSeries &&
              pathInfos[idxs.single].episode == null;

          if (isSingleUnnumberedExtra) {
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.namedGroup,
              seasonName: subClean,
            );
            continue;
          }

          if (fileClaimedOwners.isEmpty &&
              primaryCandidates.length >= 2 &&
              (sub == anchorSub || _sharesSeriesPrefix(subClean, anchorClean))) {
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.explicitSeason,
              seasonNumber: nextSeason++,
            );
          } else if (sub == anchorSub &&
              fileClaimedOwners.isEmpty &&
              remainingInOrder.length == 1) {
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.explicitSeason,
              seasonNumber: seriesTitleSeasonHint ?? 1,
            );
          } else if (sub == anchorSub &&
              !fileClaimedOwners.containsKey(1) &&
              (rootBaseNorm.isEmpty ||
                  _sharesSeriesPrefix(subClean, rootBaseClean))) {
            subDecisions[sub] = const _SubfolderDecision(
              kind: _SubfolderKind.explicitSeason,
              seasonNumber: 1,
            );
            fileClaimedOwners[1] = sub;
          } else {
            subDecisions[sub] = _SubfolderDecision(
              kind: _SubfolderKind.namedGroup,
              seasonName: subClean,
            );
          }
        }
      }
    }
  }

  final int finalSeasonTarget =
      explicitFinalSeason ?? ((maxExplicitSeason ?? 0) + 1);

  // First pass: assign each chapter its resolved season / named group and raw episode.
  final draft = <({
    int? season,
    String? seasonName,
    String? subfolderGroup,
    int? rawEp,
    int? part,
    bool isSpecial,
    bool isMovie,
    bool isFinaleArc,
  })>[];

  final part1MaxBySeason = <int, int>{};
  final part2MinBySeason = <int, int>{};

  for (var i = 0; i < chapters.length; i++) {
    final info = pathInfos[i];
    final tInfo = titleInfos[i];
    final sub = directSubs[i];
    final subDec = sub != null ? subDecisions[sub] : null;

    final namedFeature =
        sub == null &&
        folderClaimedSeasons.isNotEmpty &&
        info.episode == null &&
        !info.isSpecial &&
        !info.isFinalSeason &&
        _isNamedSeriesFeature(rootBaseClean, relInsideList[i]);
    final fileIsMovie = info.isMovie || tInfo.isMovie || namedFeature;
    final fileIsSpecial = !fileIsMovie && (info.isSpecial || tInfo.isSpecial);
    final isFinalSeason = info.isFinalSeason || tInfo.isFinalSeason;
    final isFinaleArc = info.isFinaleArc || tInfo.isFinaleArc;

    int? sNum;
    String? sName;
    String? subGroup;
    var isSpecial = false;
    var isMovie = false;

    if (fileIsMovie || subDec?.kind == _SubfolderKind.movie) {
      isMovie = true;
      sNum = null;
      sName = '剧场版';
      subGroup = sName;
    } else if (fileIsSpecial || subDec?.kind == _SubfolderKind.special) {
      isSpecial = true;
      sNum = 0;
    } else if (subDec?.kind == _SubfolderKind.namedGroup) {
      sNum = null;
      sName = subDec!.seasonName;
      subGroup = sName;
    } else if (subDec?.kind == _SubfolderKind.explicitSeason) {
      sNum = subDec!.seasonNumber;
    } else if (subDec?.kind == _SubfolderKind.finalSeason || isFinalSeason) {
      sNum = finalSeasonTarget;
    } else if (info.season != null && info.season! > 0) {
      sNum = info.season;
    } else if (seriesTitleSeasonHint != null) {
      sNum = seriesTitleSeasonHint;
    } else {
      sNum = 1;
    }

    final rawEp = info.episode ?? tInfo.episode;
    if (sNum != null && sNum > 0 && !isFinaleArc && rawEp != null) {
      if (info.part == 1) {
        final prev = part1MaxBySeason[sNum] ?? 0;
        if (rawEp > prev) part1MaxBySeason[sNum] = rawEp;
      } else if (info.part == 2) {
        final prev = part2MinBySeason[sNum];
        if (prev == null || rawEp < prev) part2MinBySeason[sNum] = rawEp;
      }
    }

    draft.add((
      season: sNum,
      seasonName: sName,
      subfolderGroup: subGroup,
      rawEp: rawEp,
      part: info.part,
      isSpecial: isSpecial,
      isMovie: isMovie,
      isFinaleArc: isFinaleArc && sNum != null && sNum > 0,
    ));
  }

  // Second pass: apply Part 2 split-cour offsets for non-finale episodes and
  // record max regular episode per season.
  final nonFinaleMaxBySeason = <int, int>{};
  final autoCounters = <String, int>{};
  final intermediateEps = List<int>.filled(chapters.length, 0);

  for (var i = 0; i < draft.length; i++) {
    final d = draft[i];
    if (d.isFinaleArc && !d.isSpecial) continue;

    final counterKey = d.seasonName != null
        ? 'n:${d.seasonName}'
        : (d.season != null ? 's:${d.season}' : 'g:${d.subfolderGroup}');
    final nextAuto = (autoCounters[counterKey] ?? 0) + 1;
    var ep = d.rawEp ?? nextAuto;

    if (!d.isSpecial && d.season != null && d.part == 2) {
      final p1Max = part1MaxBySeason[d.season!] ?? 0;
      final p2Min = part2MinBySeason[d.season!] ?? 1;
      if (p1Max > 0 && p2Min <= p1Max) {
        ep += p1Max;
      }
    }

    autoCounters[counterKey] = ep;
    intermediateEps[i] = ep;
    if (!d.isSpecial && d.season != null) {
      final prevMax = nonFinaleMaxBySeason[d.season!] ?? 0;
      if (ep > prevMax) nonFinaleMaxBySeason[d.season!] = ep;
    }
  }

  // Third pass: place `完结篇` (`isFinaleArc`) episodes sequentially after the
  // main Final Season episodes when their raw numbers are missing or restart at 1/2.
  final finaleCursorBySeason = <int, int>{
    for (final e in nonFinaleMaxBySeason.entries) e.key: e.value,
  };
  final out = <ResolvedEpisodeSlot>[];

  for (var i = 0; i < draft.length; i++) {
    final d = draft[i];
    int ep = intermediateEps[i];
    if (d.isFinaleArc && !d.isSpecial && d.season != null) {
      final baseMax = nonFinaleMaxBySeason[d.season!] ?? 0;
      var cursor = finaleCursorBySeason[d.season!] ?? baseMax;
      if (d.rawEp != null && d.rawEp! > cursor) {
        ep = d.rawEp!;
        cursor = ep;
      } else {
        cursor += 1;
        ep = cursor;
      }
      finaleCursorBySeason[d.season!] = cursor;
    }

    out.add(
      ResolvedEpisodeSlot(
        season: d.season,
        episode: ep,
        isSpecial: d.isSpecial,
        isMovie: d.isMovie,
        subfolderGroup: d.subfolderGroup,
        seasonName: d.seasonName,
      ),
    );
  }

  return out;
}

/// Reconcile online playlists without treating the first number (often a
/// season or a year) as an episode. Keep the old position if ambiguous.
int matchOnlineEpisode(
  List<String> titles,
  String previous,
  int previousIndex,
) {
  if (titles.isEmpty) return 0;
  final fallback = previousIndex.clamp(0, titles.length - 1);
  final name = previous.trim().toLowerCase();
  final exact = [
    for (final (i, title) in titles.indexed)
      if (name.isNotEmpty && title.trim().toLowerCase() == name) i,
  ];
  if (exact.length == 1) return exact.single;
  ParsedEpisodeNumber parse(String title) {
    final normalized = title.trim().replaceAll(
      RegExp(r'\b(?:episode|ep|e)\s*(?=\d)', caseSensitive: false),
      ' E',
    );
    final season = _seasonWord.firstMatch(normalized);
    final seasonTag = season?.group(1) ?? season?.group(2);
    return parseSeasonAndEpisode(
      '${seasonTag == null ? "" : "S$seasonTag/"}$normalized.mp4',
    );
  }

  final from = parse(previous);
  if (from.episode == null) return fallback;
  final matches = <int>[];
  final withoutSeason = <int>[];
  for (final (i, title) in titles.indexed) {
    final to = parse(title);
    if (to.episode != from.episode || from.isSpecial != to.isSpecial) continue;
    if (from.season == null || to.season == null) {
      withoutSeason.add(i);
    } else if (from.season == to.season) {
      matches.add(i);
    }
  }
  final candidates = matches.isEmpty ? withoutSeason : matches;
  return candidates.length == 1 ? candidates.single : fallback;
}
