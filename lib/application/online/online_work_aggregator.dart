import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/online_source_entities.dart';

/// A paired online rule source and one search/explore item returned by it.
typedef OnlineResultPair = ({OnlineRuleSource source, OnlineSearchResult item});

/// Multiple source matches collapsed into a single logical work card so users
/// see one unified work in search results and can switch sources inside detail.
class OnlineAggregatedWork {
  const OnlineAggregatedWork({
    required this.groupKey,
    required this.normalizedTitle,
    required this.primary,
    required this.alternatives,
    required this.bestCoverPair,
    this.bestAuthor,
    this.bestSummary,
    this.bestLatestChapter,
    this.bestCategory,
  });

  final String groupKey;
  final String normalizedTitle;

  /// Best representative entry (opened by default when tapping the card).
  final OnlineResultPair primary;

  /// All distinct matched source entries for this work, ordered with [primary]
  /// first followed by remaining sources in arrival/quality order.
  final List<OnlineResultPair> alternatives;

  /// Entry providing the best non-empty cover URL (along with its source's
  /// HTTP headers/Referer), falling back to [primary] when none has a cover.
  final OnlineResultPair bestCoverPair;

  final String? bestAuthor;
  final String? bestSummary;
  final String? bestLatestChapter;
  final String? bestCategory;

  MediaType get mediaType => primary.item.mediaType;
  String get displayTitle => primary.item.title;
  String? get displayCoverUrl => bestCoverPair.item.coverUrl;
  OnlineRuleSource get displayCoverSource => bestCoverPair.source;

  int get sourceCount => alternatives.length;
  bool get hasMultipleSources => alternatives.length > 1;

  /// Distinct source names in display order (useful for tooltips & badges).
  List<String> get distinctSourceNames {
    final seen = <String>{};
    final out = <String>[];
    for (final alt in alternatives) {
      final name = alt.source.name.trim();
      if (name.isNotEmpty && seen.add(name)) {
        out.add(name);
      }
    }
    return out;
  }
}

/// Pure-Dart aggregator that collapses identical works returned by multiple
/// online sources into unified [OnlineAggregatedWork] groups while keeping
/// distinct seasons, media types, and same-title works by different authors
/// cleanly separated.
abstract final class OnlineWorkAggregator {
  /// Noise tags commonly appended/prepended by online sources that do NOT
  /// distinguish different works (intentionally preserves season numbers,
  /// sequel digits, and spin-off/OVA/movie markers).
  static final RegExp _bracketNoiseTag = RegExp(
    r'[\[\(【（]\s*(?:'
    r'完结|已完结|全本|连载中?|更新中?|最新|免费|全集|全\d+[集话章]?|'
    r'高清|超清|蓝光|原画|无删减|未删减|精校|校对版?|修正版?|抢先版?|完整版?|'
    r'国语|粤语|日语|英语|中字|中文字幕|双语|字幕|配音|'
    r'hd|bd|4k|1080p|720p|2160p|tc|ts|cam|web-?dl|bluray|remux|flac|hq|sq|hi-?res'
    r')\s*[\]\)】）]',
    caseSensitive: false,
  );

  static final RegExp _trailingNoiseSuffix = RegExp(
    r'(?:\s+|-|_)(?:hd|bd|4k|1080p|720p|tc|ts|高清|超清|蓝光|全集|完结|国语|中字)+$',
    caseSensitive: false,
  );

  static final RegExp _authorPrefix = RegExp(
    r'^(?:作者|著|编著|原著|漫画|作画|绘制|导演|主演|演唱|歌手|播讲|主播|artist|author|by)\s*[:：/\-]\s*',
    caseSensitive: false,
  );

  static final RegExp _stripPunctAndSpace = RegExp(
    r'[\s\-_·•・.,，。:：;；!！?？~～—–/\\|"\x27`《》〈〉「」『』\[\]\(\)【】（）]+',
  );

  /// Produces a normalized title comparison key for cross-source deduplication.
  static String normalizeTitle(String raw) {
    var s = _toHalfWidth(raw).trim();
    if (s.isEmpty) return '';
    // Strip outer Chinese book title marks `《...》`.
    if (s.startsWith('《') && s.endsWith('》') && s.length > 2) {
      s = s.substring(1, s.length - 1).trim();
    }
    // Strip quality / completion status tags in brackets repeatedly.
    String prev;
    do {
      prev = s;
      s = s.replaceAll(_bracketNoiseTag, '').trim();
    } while (s != prev);
    s = s.replaceAll(_trailingNoiseSuffix, '').trim();
    s = s.toLowerCase().replaceAll(_stripPunctAndSpace, '');
    return s;
  }

  /// Normalizes an author / artist string for soft disambiguation.
  static String normalizeAuthor(String? raw) {
    if (raw == null) return '';
    var s = _toHalfWidth(raw).trim();
    if (s.isEmpty) return '';
    s = s.replaceFirst(_authorPrefix, '').trim();
    // Ignore placeholder unknown strings.
    final low = s.toLowerCase();
    if (low == '未知' ||
        low == '佚名' ||
        low == 'unknown' ||
        low == 'none' ||
        low == 'n/a' ||
        low == '-') {
      return '';
    }
    return low;
  }

  /// Returns `true` when two author strings are compatible (either side empty,
  /// exact match, substring match, or shared collaborator token).
  static bool authorsCompatible(String normA, String normB) {
    if (normA.isEmpty || normB.isEmpty) return true;
    final compactA = normA.replaceAll(_stripPunctAndSpace, '');
    final compactB = normB.replaceAll(_stripPunctAndSpace, '');
    if (compactA.isEmpty || compactB.isEmpty) return true;
    if (compactA == compactB ||
        compactA.contains(compactB) ||
        compactB.contains(compactA)) {
      return true;
    }
    final tokensA = _authorTokens(normA);
    final tokensB = _authorTokens(normB);
    if (tokensA.isEmpty || tokensB.isEmpty) return true;
    for (final t in tokensA) {
      if (tokensB.contains(t)) return true;
    }
    return false;
  }

  static Set<String> _authorTokens(String normAuthor) {
    return normAuthor
        .split(RegExp(r'[/,&、，;\s]+'))
        .map((e) => e.replaceAll(_stripPunctAndSpace, ''))
        .where((e) => e.length >= 2)
        .toSet();
  }

  /// Returns `true` if [candidate] represents the same logical work as
  /// [targetTitle] (and optional [targetAuthor]) for [mediaType].
  static bool matchesWork({
    required MediaType mediaType,
    required String targetTitle,
    String? targetAuthor,
    required OnlineSearchResult candidate,
  }) {
    if (candidate.mediaType != mediaType) return false;
    final normTarget = normalizeTitle(targetTitle);
    final normCand = normalizeTitle(candidate.title);
    if (normTarget.isEmpty || normCand.isEmpty) return false;
    if (normTarget != normCand) return false;
    if (mediaType == MediaType.video) return true;
    return authorsCompatible(
      normalizeAuthor(targetAuthor),
      normalizeAuthor(candidate.author),
    );
  }

  /// Aggregates flat per-source [results] into unified [OnlineAggregatedWork]
  /// cards while preserving arrival stability and selecting the richest
  /// representative metadata for each work.
  static List<OnlineAggregatedWork> aggregate(
    List<OnlineResultPair> results, {
    String query = '',
  }) {
    if (results.isEmpty) return const [];

    final normQuery = normalizeTitle(query);
    final buckets = <_WorkBucket>[];
    final bucketsByTitleKey = <String, List<_WorkBucket>>{};

    for (final pair in results) {
      final normTitle = normalizeTitle(pair.item.title);
      final titleKey =
          '${pair.item.mediaType.value}::${normTitle.isNotEmpty ? normTitle : pair.item.detailUrl}';
      final normAuthor = pair.item.mediaType == MediaType.video
          ? ''
          : normalizeAuthor(pair.item.author);

      final candidates = bucketsByTitleKey[titleKey];
      _WorkBucket? matched;
      if (candidates != null && normTitle.isNotEmpty) {
        for (final b in candidates) {
          if (pair.item.mediaType == MediaType.video ||
              authorsCompatible(b.representativeAuthor, normAuthor)) {
            matched = b;
            break;
          }
        }
      }

      if (matched != null) {
        matched.add(pair, normAuthor);
      } else {
        final idx = candidates?.length ?? 0;
        final bucket = _WorkBucket(
          groupKey: idx == 0 ? titleKey : '$titleKey#$idx',
          normalizedTitle: normTitle,
          representativeAuthor: normAuthor,
        )..add(pair, normAuthor);
        buckets.add(bucket);
        (bucketsByTitleKey[titleKey] ??= <_WorkBucket>[]).add(bucket);
      }
    }

    final built = [
      for (final b in buckets) b.build(normQuery: normQuery),
    ];

    // If a non-empty search query was executed, bubble exact title matches
    // above partial matches while keeping relative order stable within each tier.
    if (normQuery.isNotEmpty && built.length > 1) {
      final exact = <OnlineAggregatedWork>[];
      final rest = <OnlineAggregatedWork>[];
      for (final w in built) {
        if (w.normalizedTitle == normQuery) {
          exact.add(w);
        } else {
          rest.add(w);
        }
      }
      if (exact.isNotEmpty && rest.isNotEmpty) {
        return [...exact, ...rest];
      }
    }

    return built;
  }

  static String _toHalfWidth(String input) {
    final buf = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x3000) {
        buf.writeCharCode(0x20);
      } else if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buf.writeCharCode(rune - 0xFEE0);
      } else {
        buf.writeCharCode(rune);
      }
    }
    return buf.toString();
  }
}

class _WorkBucket {
  _WorkBucket({
    required this.groupKey,
    required this.normalizedTitle,
    required this.representativeAuthor,
  });

  final String groupKey;
  final String normalizedTitle;
  String representativeAuthor;
  final List<OnlineResultPair> _entries = [];
  final Set<String> _seenEntryKeys = {};

  void add(OnlineResultPair pair, String normAuthor) {
    final entryKey = '${pair.source.uuid}::${pair.item.detailUrl}';
    if (!_seenEntryKeys.add(entryKey)) return;
    _entries.add(pair);
    if (representativeAuthor.isEmpty && normAuthor.isNotEmpty) {
      representativeAuthor = normAuthor;
    }
  }

  OnlineAggregatedWork build({required String normQuery}) {
    // Score each candidate so the richest source entry (cover + metadata +
    // exact title) becomes the primary card & default opened source.
    var bestIdx = 0;
    var bestScore = -1;
    OnlineResultPair? coverPair;

    String? bestAuthor;
    String? bestSummary;
    String? bestLatest;
    String? bestCategory;

    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final item = e.item;
      final hasCover = item.coverUrl != null && item.coverUrl!.trim().isNotEmpty;
      final hasAuthor = item.author != null && item.author!.trim().isNotEmpty;
      final hasSummary = item.summary != null && item.summary!.trim().isNotEmpty;
      final hasLatest =
          item.latestChapter != null && item.latestChapter!.trim().isNotEmpty;
      final hasCat = item.category != null && item.category!.trim().isNotEmpty;

      if (hasCover && coverPair == null) coverPair = e;
      if (hasAuthor && bestAuthor == null) bestAuthor = item.author!.trim();
      if (hasSummary && bestSummary == null) bestSummary = item.summary!.trim();
      if (hasLatest && bestLatest == null) bestLatest = item.latestChapter!.trim();
      if (hasCat && bestCategory == null) bestCategory = item.category!.trim();

      var score = 0;
      if (hasCover) score += 4;
      if (hasSummary) score += 2;
      if (hasAuthor) score += 1;
      if (hasLatest) score += 1;
      if (hasCat) score += 1;
      if (normQuery.isNotEmpty &&
          OnlineWorkAggregator.normalizeTitle(item.title) == normQuery) {
        score += 1;
      }

      if (score > bestScore) {
        bestScore = score;
        bestIdx = i;
      }
    }

    final primary = _entries[bestIdx];
    final ordered = <OnlineResultPair>[
      primary,
      for (var i = 0; i < _entries.length; i++)
        if (i != bestIdx) _entries[i],
    ];

    return OnlineAggregatedWork(
      groupKey: groupKey,
      normalizedTitle: normalizedTitle,
      primary: primary,
      alternatives: List.unmodifiable(ordered),
      bestCoverPair: coverPair ?? primary,
      bestAuthor: bestAuthor,
      bestSummary: bestSummary,
      bestLatestChapter: bestLatest,
      bestCategory: bestCategory,
    );
  }
}

/// Visual prominence tier for extracted video clarity / audio quality badges.
enum OnlineQualityTier { premium, high, standard, low }

/// Structured clarity / bitrate badge extracted for an online source entry.
class OnlineQualityBadge {
  const OnlineQualityBadge({
    required this.code,
    required this.tier,
  });

  /// Canonical quality code: `'4K'`, `'blueray'`, `'1080P'`, `'hd'`, `'sd'`,
  /// `'cam'`, `'live'`, `'Hi-Res'`, `'FLAC'`, `'320k'`, `'128k'`, `'lossless'`.
  final String code;
  final OnlineQualityTier tier;
}

/// Pure-Dart extractor for video clarity (`4K` / `蓝光` / `1080P` / `高清` /
/// `标清` / `枪版`) and audio quality (`Hi-Res` / `FLAC` / `320k` / `128k`)
/// badges shown during cross-source switching.
abstract final class OnlineMediaQualityExtractor {
  static final RegExp _re4k = RegExp(
    r'(?:^|[^a-z0-9])(4k|2160p?|uhd)(?:[^a-z0-9]|$)',
    caseSensitive: false,
  );
  static final RegExp _reBlueRay = RegExp(
    r'(?:蓝光|原画|remux|(?:^|[^a-z0-9])(blu-?ray|bd(?:1080p|720p|rip)?)(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _re1080p = RegExp(
    r'(?:超清|(?:^|[^a-z0-9])(1080p?|fhd)(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _re720p = RegExp(
    r'(?:^|[^a-z0-9])720p?(?:[^a-z0-9]|$)',
    caseSensitive: false,
  );
  static final RegExp _reHd = RegExp(
    r'(?:高清|(?:^|[^a-z0-9])hd(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _re480p = RegExp(
    r'(?:^|[^a-z0-9])480p?(?:[^a-z0-9]|$)',
    caseSensitive: false,
  );
  static final RegExp _reSd = RegExp(
    r'(?:标清|流畅|(?:^|[^a-z0-9])(360p?|sd)(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _reM3u8Resolution = RegExp(
    r'RESOLUTION\s*=\s*(\d{3,5})\s*[xX]\s*(\d{3,5})',
    caseSensitive: false,
  );
  static final RegExp _reUrlDimensions = RegExp(
    r'(?:^|[^0-9])(\d{3,4})[xX](\d{3,4})(?:[^0-9]|$)',
  );
  static final RegExp _reCam = RegExp(
    r'(?:枪版|抢先版?|(?:^|[^a-z0-9])(tc|ts|cam|hdts|hdtc)(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );

  static final RegExp _reHiRes = RegExp(
    r'(?:hi-?res|24\s*bit|母带|dsd|flac24|master)',
    caseSensitive: false,
  );
  static final RegExp _reFlac = RegExp(
    r'(?:flac|无损|alac|ape|wav|(?:^|[^a-z0-9])sq(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _re320k = RegExp(
    r'(?:320k|高品质|(?:^|[^a-z0-9])hq(?:[^a-z0-9]|$))',
    caseSensitive: false,
  );
  static final RegExp _re128k = RegExp(
    r'(?:128k|192k|标准音质)',
    caseSensitive: false,
  );

  /// Classifies a decoded pixel resolution (`width × height`) into a standard
  /// video clarity badge (`4K`, `1080P`, `720P`, `480P`, or `360P`).
  static OnlineQualityBadge? fromDecodedResolution(int? width, int? height) {
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    final longSide = width > height ? width : height;
    final shortSide = width > height ? height : width;
    if (shortSide >= 2000 || longSide >= 3600) {
      return const OnlineQualityBadge(
        code: '4K',
        tier: OnlineQualityTier.premium,
      );
    }
    if (shortSide >= 1000 || longSide >= 1800) {
      return const OnlineQualityBadge(
        code: '1080P',
        tier: OnlineQualityTier.high,
      );
    }
    if (shortSide >= 680 || longSide >= 1200) {
      return const OnlineQualityBadge(
        code: '720P',
        tier: OnlineQualityTier.high,
      );
    }
    if (shortSide >= 440 || longSide >= 720) {
      return const OnlineQualityBadge(
        code: '480P',
        tier: OnlineQualityTier.standard,
      );
    }
    return const OnlineQualityBadge(
      code: '360P',
      tier: OnlineQualityTier.standard,
    );
  }

  /// Parses `#EXT-X-STREAM-INF:...RESOLUTION=WxH` declarations from an HLS
  /// master playlist and returns the highest available resolution badge.
  static OnlineQualityBadge? parseM3u8BestResolution(String manifestText) {
    if (manifestText.trim().isEmpty) return null;
    var bestW = 0;
    var bestH = 0;
    for (final m in _reM3u8Resolution.allMatches(manifestText)) {
      final w = int.tryParse(m.group(1) ?? '') ?? 0;
      final h = int.tryParse(m.group(2) ?? '') ?? 0;
      if (w >= 320 && h >= 240 && (w * h > bestW * bestH)) {
        bestW = w;
        bestH = h;
      }
    }
    if (bestW <= 0 || bestH <= 0) return null;
    return fromDecodedResolution(bestW, bestH);
  }

  /// Extracts an explicit resolution hint directly from a resolved video stream
  /// URL path/query (e.g. `/1080p/index.m3u8`, `1920x1080.m3u8`).
  static OnlineQualityBadge? extractFromStreamUrl(String streamUrl) {
    final clean = streamUrl.trim();
    if (clean.isEmpty) return null;
    final dim = _reUrlDimensions.firstMatch(clean);
    if (dim != null) {
      final w = int.tryParse(dim.group(1) ?? '') ?? 0;
      final h = int.tryParse(dim.group(2) ?? '') ?? 0;
      if (w >= 320 && h >= 240 && w <= 7680 && h <= 4320) {
        return fromDecodedResolution(w, h);
      }
    }
    if (_re4k.hasMatch(clean)) {
      return const OnlineQualityBadge(
        code: '4K',
        tier: OnlineQualityTier.premium,
      );
    }
    if (_re1080p.hasMatch(clean)) {
      return const OnlineQualityBadge(
        code: '1080P',
        tier: OnlineQualityTier.high,
      );
    }
    if (_re720p.hasMatch(clean)) {
      return const OnlineQualityBadge(
        code: '720P',
        tier: OnlineQualityTier.high,
      );
    }
    if (_re480p.hasMatch(clean)) {
      return const OnlineQualityBadge(
        code: '480P',
        tier: OnlineQualityTier.standard,
      );
    }
    return null;
  }

  /// Extracts a clarity / audio quality badge from an [OnlineResultPair].
  static OnlineQualityBadge? extract(
    OnlineResultPair pair, {
    OnlineAudioQuality preferredAudioQuality = OnlineAudioQuality.auto,
    bool hasEnabledLxResolver = false,
  }) {
    final item = pair.item;
    final src = pair.source;
    final combined = [
      item.latestChapter ?? '',
      item.title,
      item.category ?? '',
      item.summary ?? '',
      src.name,
      src.comment,
    ].join(' ');

    if (item.mediaType == MediaType.video) {
      if (_re4k.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '4K',
          tier: OnlineQualityTier.premium,
        );
      }
      if (_reBlueRay.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'blueray',
          tier: OnlineQualityTier.premium,
        );
      }
      if (_re1080p.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '1080P',
          tier: OnlineQualityTier.high,
        );
      }
      if (_reCam.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'cam',
          tier: OnlineQualityTier.low,
        );
      }
      if (_re720p.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '720P',
          tier: OnlineQualityTier.high,
        );
      }
      if (_reHd.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'hd',
          tier: OnlineQualityTier.high,
        );
      }
      if (_re480p.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '480P',
          tier: OnlineQualityTier.standard,
        );
      }
      if (_reSd.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'sd',
          tier: OnlineQualityTier.standard,
        );
      }
      if (src.engineType == OnlineSourceEngineType.iptvLive) {
        return const OnlineQualityBadge(
          code: 'live',
          tier: OnlineQualityTier.high,
        );
      }
      return null;
    }

    if (item.mediaType == MediaType.audio) {
      if (_reHiRes.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'Hi-Res',
          tier: OnlineQualityTier.premium,
        );
      }
      if (_reFlac.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: 'FLAC',
          tier: OnlineQualityTier.premium,
        );
      }
      if (_re320k.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '320k',
          tier: OnlineQualityTier.high,
        );
      }
      if (_re128k.hasMatch(combined)) {
        return const OnlineQualityBadge(
          code: '128k',
          tier: OnlineQualityTier.standard,
        );
      }
      // Infer engine-level audio capability when search cards omit bitrate text.
      switch (src.engineType) {
        case OnlineSourceEngineType.subsonic:
        case OnlineSourceEngineType.jellyfin:
        case OnlineSourceEngineType.emby:
          return const OnlineQualityBadge(
            code: 'lossless',
            tier: OnlineQualityTier.premium,
          );
        case OnlineSourceEngineType.musicFree:
          if (hasEnabledLxResolver ||
              preferredAudioQuality == OnlineAudioQuality.flac24bit) {
            return const OnlineQualityBadge(
              code: 'FLAC',
              tier: OnlineQualityTier.premium,
            );
          }
          return switch (preferredAudioQuality) {
            OnlineAudioQuality.flac ||
            OnlineAudioQuality.auto =>
              const OnlineQualityBadge(
                code: 'FLAC',
                tier: OnlineQualityTier.premium,
              ),
            OnlineAudioQuality.k320 => const OnlineQualityBadge(
                code: '320k',
                tier: OnlineQualityTier.high,
              ),
            OnlineAudioQuality.k128 => const OnlineQualityBadge(
                code: '128k',
                tier: OnlineQualityTier.standard,
              ),
            OnlineAudioQuality.flac24bit => const OnlineQualityBadge(
                code: 'Hi-Res',
                tier: OnlineQualityTier.premium,
              ),
          };
        case OnlineSourceEngineType.lxMusic:
          return const OnlineQualityBadge(
            code: 'Hi-Res',
            tier: OnlineQualityTier.premium,
          );
        default:
          return null;
      }
    }

    return null;
  }
}

/// Session-level cache storing real probed or decoded video resolutions
/// (`4K` / `1080P` / `720P` / `480P`) keyed by `sourceUuid::detailUrl`,
/// shared between `OnlineDetailPage` and `VideoPlayerPage`.
class OnlineProbedQualityNotifier
    extends Notifier<Map<String, OnlineQualityBadge>> {
  static String cacheKey(String sourceUuid, String detailUrl) =>
      '${sourceUuid.trim()}::${detailUrl.trim()}';

  @override
  Map<String, OnlineQualityBadge> build() => const {};

  void record({
    required String sourceUuid,
    required String detailUrl,
    required OnlineQualityBadge badge,
  }) {
    final k = cacheKey(sourceUuid, detailUrl);
    final prev = state[k];
    if (prev != null && prev.code == badge.code && prev.tier == badge.tier) {
      return;
    }
    state = {...state, k: badge};
  }
}

final onlineProbedQualityCacheProvider = NotifierProvider<
    OnlineProbedQualityNotifier, Map<String, OnlineQualityBadge>>(
  OnlineProbedQualityNotifier.new,
);
