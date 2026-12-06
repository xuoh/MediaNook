import 'dart:convert';

import 'package:xml/xml.dart';

import 'media_enums.dart';
import 'online_source_entities.dart';

/// Structured result of multi-ecosystem online source import (MediaNook JSON,
/// Legado JSON, Venera `.js`, Yiciyuan comic JSON, TVBox/MacCMS config,
/// AntennaPod OPML / Podcast RSS, and Calibre OPDS).
class OnlineSourceImportResult {
  const OnlineSourceImportResult({
    required this.sources,
    this.detectedFormat = 'rule',
    this.skippedIncompatibleCount = 0,
  });

  final List<OnlineRuleSource> sources;
  final String detectedFormat;
  final int skippedIncompatibleCount;
}

/// Pure-Dart multi-ecosystem rule/subscription parser, converter, and builder
/// (zero `dart:io` / UI imports).
abstract final class OnlineSourceAdapters {
  /// Auto-detects and parses raw pasted text, file contents, or remote fetched
  /// text across all supported ecosystems.
  static OnlineSourceImportResult parseAny(
    String rawContent, {
    String? sourceUrlHint,
    String? fileNameHint,
  }) {
    final trimmed = rawContent.trim();
    if (trimmed.isEmpty) {
      return const OnlineSourceImportResult(sources: []);
    }

    // 1. Venera ES6 `.js` comic source (`class Foo extends ComicSource`).
    if (looksLikeVeneraScript(trimmed)) {
      final parsed = parseVeneraScript(
        trimmed,
        sourceUrlHint: sourceUrlHint,
        fileNameHint: fileNameHint,
      );
      return OnlineSourceImportResult(
        sources: parsed == null ? const [] : [parsed],
        detectedFormat: 'venera',
      );
    }

    // 1b. LX Music (落雪音乐) custom `.js` audio resolver (`globalThis.lx` / `globalThis['lx']`).
    // Checked before obfuscated CommonJS heuristic since some obfuscated LX scripts
    // also mention `module` internally.
    if (looksLikeLxMusicScript(trimmed)) {
      final parsed = parseLxMusicScript(
        trimmed,
        sourceUrlHint: sourceUrlHint,
        fileNameHint: fileNameHint,
      );
      return OnlineSourceImportResult(
        sources: parsed == null ? const [] : [parsed],
        detectedFormat: 'lx_music',
      );
    }

    // 1c. TVBox `drpy` / `drpy2` pure JS video rule (`var rule = {...}` or spider exports).
    if (looksLikeDrpyScript(trimmed, fileNameHint: fileNameHint)) {
      final parsed = parseDrpyScript(
        trimmed,
        sourceUrlHint: sourceUrlHint,
        fileNameHint: fileNameHint,
      );
      return OnlineSourceImportResult(
        sources: parsed == null ? const [] : [parsed],
        detectedFormat: 'drpy_js',
      );
    }

    // 1d. MusicFree CommonJS `.js` audio plugin (plain or obfuscated bundle).
    if (looksLikeMusicFreeScript(trimmed, fileNameHint: fileNameHint)) {
      final parsed = parseMusicFreeScript(
        trimmed,
        sourceUrlHint: sourceUrlHint,
        fileNameHint: fileNameHint,
      );
      return OnlineSourceImportResult(
        sources: parsed == null ? const [] : [parsed],
        detectedFormat: 'musicfree',
      );
    }

    // 1e. Standalone IPTV live channel playlists (`#EXTM3U` with `#EXTINF` or TVBox `#genre#` TXT).
    if (looksLikeIptvPlaylist(trimmed, fileNameHint: fileNameHint)) {
      final parsed = parseIptvPlaylistAsSource(
        trimmed,
        sourceUrlHint: sourceUrlHint,
        fileNameHint: fileNameHint,
      );
      return OnlineSourceImportResult(
        sources: parsed == null ? const [] : [parsed],
        detectedFormat: 'iptv_live',
      );
    }

    // 2. XML ecosystems: AntennaPod OPML, Podcast RSS 2.0, Calibre OPDS Atom.
    if (trimmed.startsWith('<')) {
      final lowerHead =
          trimmed.substring(0, trimmed.length > 600 ? 600 : trimmed.length).toLowerCase();
      if (lowerHead.contains('<opml')) {
        return OnlineSourceImportResult(
          sources: parseOpmlPodcasts(trimmed),
          detectedFormat: 'opml',
        );
      }
      if (lowerHead.contains('<feed') &&
          (lowerHead.contains('opds-spec.org') ||
              lowerHead.contains('opds') ||
              lowerHead.contains('acquisition') ||
              lowerHead.contains('calibre'))) {
        final opds = parseOpdsFeedAsSource(trimmed, feedUrl: sourceUrlHint);
        return OnlineSourceImportResult(
          sources: opds == null ? const [] : [opds],
          detectedFormat: 'opds',
        );
      }
      if (lowerHead.contains('<rss') ||
          lowerHead.contains('<channel') ||
          lowerHead.contains('<feed')) {
        final rss = parsePodcastRssAsSource(trimmed, feedUrl: sourceUrlHint);
        return OnlineSourceImportResult(
          sources: rss == null ? const [] : [rss],
          detectedFormat: 'podcast_rss',
        );
      }
    }

    // 3. JSON ecosystems (unwrap TVBox `**`+Base64 / raw Base64 JSON and strip comments).
    final unwrapped = unwrapBase64OrStegoJsonText(trimmed) ?? trimmed;
    final jsonCandidate = stripJsonComments(unwrapped);
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonCandidate);
    } catch (_) {
      return const OnlineSourceImportResult(sources: []);
    }

    // 3a. TVBox / 影视仓 / 猫影视 config (`{"sites": [...]}` and/or `{"lives": [...]}`).
    if (decoded is Map && (decoded['sites'] is List || decoded['lives'] is List)) {
      return parseTvBoxConfigMap(
        Map<String, dynamic>.from(decoded),
        configUrlHint: sourceUrlHint,
      );
    }

    // 3b. Yiciyuan (异次元) comic JSON (single map, list, or `sourceList`).
    final yiciyuanItems = _extractYiciyuanCandidateMaps(decoded);
    if (yiciyuanItems.isNotEmpty) {
      final converted = <OnlineRuleSource>[];
      for (final m in yiciyuanItems) {
        final src = convertYiciyuanSource(m);
        if (src != null) converted.add(src);
      }
      if (converted.isNotEmpty) {
        return OnlineSourceImportResult(
          sources: converted,
          detectedFormat: 'yiciyuan',
        );
      }
    }

    // 3c. MediaNook native JSON & Legado JSON rules.
    final rules = OnlineRuleSource.parseListFromJsonString(jsonCandidate);
    return OnlineSourceImportResult(
      sources: rules,
      detectedFormat: 'rule',
    );
  }

  // ---- Venera `.js` Comic Source ----

  static final RegExp _veneraClassPattern = RegExp(
    r'\bclass\s+([A-Za-z_$][A-Za-z0-9_$]*)\s+extends\s+ComicSource\b',
  );

  static bool looksLikeVeneraScript(String raw) {
    return _veneraClassPattern.hasMatch(raw);
  }

  /// Extracts metadata from a Venera `.js` comic source and wraps it in an
  /// [OnlineRuleSource] powered by [OnlineSourceEngineType.venera].
  static OnlineRuleSource? parseVeneraScript(
    String scriptCode, {
    String? sourceUrlHint,
    String? fileNameHint,
  }) {
    final classMatch = _veneraClassPattern.firstMatch(scriptCode);
    if (classMatch == null) return null;
    final className = classMatch.group(1)!.trim();

    String pickProp(String prop) {
      final m = RegExp(
        '(?:^|[\\r\\n\\s;])$prop\\s*=\\s*[\'"]([^\'"]+)[\'"]',
      ).firstMatch(scriptCode);
      return m?.group(1)?.trim() ?? '';
    }

    final name = pickProp('name').isNotEmpty
        ? pickProp('name')
        : (fileNameHint?.replaceAll(RegExp(r'\.js$', caseSensitive: false), '') ??
            className);
    final key = pickProp('key').isNotEmpty ? pickProp('key') : className.toLowerCase();
    final version = pickProp('version');
    final rawUrl = pickProp('url');
    final baseUrl = rawUrl.isNotEmpty
        ? rawUrl
        : ((sourceUrlHint != null && sourceUrlHint.trim().isNotEmpty)
            ? sourceUrlHint.trim()
            : 'venera://$key');

    return OnlineRuleSource(
      uuid: '',
      name: name,
      mediaType: MediaType.comic,
      baseUrl: baseUrl,
      engineType: OnlineSourceEngineType.venera,
      scriptCode: scriptCode,
      groupName: 'Venera',
      comment: version.isNotEmpty ? 'Venera v$version ($key)' : 'Venera ($key)',
      engineConfig: {
        'sourceKey': key,
        'className': className,
        if (version.isNotEmpty) 'version': version,
      },
    );
  }

  /// Detects a Venera repository `index.json` array (`[{name, fileName, key}]`)
  /// and returns the downloadable `.js` file URLs resolved against [indexUrl].
  static List<String> extractVeneraIndexScriptUrls(
    String rawJson,
    String indexUrl,
  ) {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! List || decoded.isEmpty) return const [];
      final base = Uri.tryParse(indexUrl.trim());
      if (base == null) return const [];
      final urls = <String>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final fileName = (item['fileName'] ?? item['file'] ?? item['script'])
            ?.toString()
            .trim();
        if (fileName == null ||
            fileName.isEmpty ||
            !fileName.toLowerCase().endsWith('.js')) {
          continue;
        }
        urls.add(base.resolve(fileName).toString());
      }
      return urls;
    } catch (_) {
      return const [];
    }
  }

  // ---- TVBox / 影视仓 / 猫影视 MacCMS (`type: 0 / 1`) ----

  /// Safely strips `//` single-line and `/* ... */` multi-line comments from
  /// TVBox/JSON5 configuration files without touching `https://` inside strings.
  static String stripJsonComments(String raw) {
    final out = StringBuffer();
    var inString = false;
    var escaped = false;
    var i = 0;
    while (i < raw.length) {
      final ch = raw[i];
      if (inString) {
        out.write(ch);
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        i++;
        continue;
      }
      if (ch == '"') {
        inString = true;
        out.write(ch);
        i++;
        continue;
      }
      if (ch == '/' && i + 1 < raw.length) {
        final next = raw[i + 1];
        if (next == '/') {
          i += 2;
          while (i < raw.length && raw[i] != '\n' && raw[i] != '\r') {
            i++;
          }
          continue;
        }
        if (next == '*') {
          i += 2;
          while (i + 1 < raw.length && !(raw[i] == '*' && raw[i + 1] == '/')) {
            i++;
          }
          i = (i + 2).clamp(0, raw.length);
          continue;
        }
      }
      out.write(ch);
      i++;
    }
    // Also clean trailing commas before `}` or `]` common in TVBox hand-edited JSON.
    return out.toString().replaceAll(RegExp(r',(\s*[}\]])'), r'$1');
  }

  /// Pure-Dart helper to unwrap TVBox `**<Base64 JSON>` stego text or raw
  /// Base64 JSON text (used for pasted text / local files without requiring
  /// platform or crypto libraries in the domain layer).
  static String? unwrapBase64OrStegoJsonText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) return null;

    String? tryDecodeB64(String candidate) {
      final clean = candidate.replaceAll(RegExp(r'[^A-Za-z0-9+/=_-]'), '');
      if (clean.length < 16) return null;
      try {
        final norm = base64.normalize(
          clean.replaceAll('-', '+').replaceAll('_', '/'),
        );
        final decoded = utf8.decode(base64.decode(norm), allowMalformed: false);
        final stripped = stripJsonComments(decoded).trim();
        if (stripped.startsWith('{') || stripped.startsWith('[')) {
          jsonDecode(stripped);
          return decoded;
        }
      } catch (_) {}
      return null;
    }

    final markerIdx = trimmed.indexOf('**');
    if (markerIdx >= 0 && markerIdx + 2 < trimmed.length) {
      final res = tryDecodeB64(trimmed.substring(markerIdx + 2));
      if (res != null) return res;
    }
    return tryDecodeB64(trimmed);
  }

  static String? _resolveOptionalConfigUrl(String raw, String? configUrlHint) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    if (configUrlHint == null || configUrlHint.trim().isEmpty) return null;
    final base = Uri.tryParse(configUrlHint.trim());
    if (base == null || !(base.scheme == 'http' || base.scheme == 'https')) {
      return null;
    }
    try {
      final resolved = base.resolve(trimmed).toString();
      if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
        return resolved;
      }
    } catch (_) {}
    return null;
  }

  static bool _looksLikeJsPath(String raw) {
    final clean = raw.trim().toLowerCase().split('?').first.split('#').first;
    return clean.endsWith('.js') || clean.endsWith('.mjs');
  }

  static bool _looksLikeDrpyLoaderApi(String api) {
    final low = api.trim().toLowerCase();
    return low.contains('drpy') ||
        low.contains('dr_py') ||
        low.contains('catvod');
  }

  static OnlineSourceImportResult parseTvBoxConfigMap(
    Map<String, dynamic> config, {
    String? configUrlHint,
  }) {
    final rawSites = config['sites'];
    final rawLives = config['lives'];
    if (rawSites is! List && rawLives is! List) {
      return const OnlineSourceImportResult(
        sources: [],
        detectedFormat: 'tvbox',
      );
    }

    final sources = <OnlineRuleSource>[];
    final seenKeys = <String>{};
    var skipped = 0;

    if (rawSites is List) {
      for (final entry in rawSites) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry);
        final rawType = map['type'];
        final typeInt =
            rawType is num ? rawType.toInt() : int.tryParse('$rawType') ?? -1;
        final api = (map['api'] ?? '').toString().trim();
        final name = (map['name'] ?? map['key'] ?? '').toString().trim();
        final key = (map['key'] ?? '').toString().trim();
        final rawSearchable = map['searchable'];
        final searchable = rawSearchable != 0 &&
            rawSearchable != false &&
            rawSearchable?.toString().trim().toLowerCase() != '0' &&
            rawSearchable?.toString().trim().toLowerCase() != 'false';

        final categories = <String>[];
        final rawCats = map['categories'];
        if (rawCats is List) {
          for (final c in rawCats) {
            final s = c?.toString().trim() ?? '';
            if (s.isNotEmpty) categories.add(s);
          }
        }

        final rawExt = map['ext'];
        final extString = rawExt == null
            ? ''
            : (rawExt is String ? rawExt.trim() : jsonEncode(rawExt));

        final isHttpApi =
            api.startsWith('http://') || api.startsWith('https://');

        // 1. Standard MacCMS XML (`type: 0`) & JSON (`type: 1`) HTTP endpoints.
        if ((typeInt == 0 || typeInt == 1) && isHttpApi) {
          final normalizedApi = api.replaceAll(RegExp(r'/+$'), '');
          if (!seenKeys.add('maccms::$normalizedApi')) continue;
          sources.add(
            OnlineRuleSource(
              uuid: '',
              name: name.isNotEmpty
                  ? name
                  : (Uri.tryParse(api)?.host ?? 'CMS Source'),
              mediaType: MediaType.video,
              baseUrl: normalizedApi,
              engineType: OnlineSourceEngineType.maccms,
              groupName: 'TVBox CMS',
              comment: 'MacCMS ${typeInt == 0 ? 'XML' : 'JSON'} (type=$typeInt)',
              engineConfig: {
                'apiType': typeInt,
                'searchable': searchable,
                if (categories.isNotEmpty) 'categories': categories,
              },
            ),
          );
          continue;
        }

        // 2. TVBox Remote HTTP Spider (`type: 4`).
        if (typeInt == 4 && isHttpApi) {
          final normalizedApi = api.replaceAll(RegExp(r'/+$'), '');
          final dedupKey = 'tvbox4::$normalizedApi::$extString';
          if (!seenKeys.add(dedupKey)) continue;
          final playUrl = (map['playUrl'] ?? '').toString().trim();
          sources.add(
            OnlineRuleSource(
              uuid: '',
              name: name.isNotEmpty
                  ? name
                  : (Uri.tryParse(api)?.host ?? 'TVBox Remote'),
              mediaType: MediaType.video,
              baseUrl: normalizedApi,
              engineType: OnlineSourceEngineType.tvBoxRemote,
              groupName: 'TVBox T4',
              comment: 'TVBox Remote Spider (type=4)',
              engineConfig: {
                'apiType': 4,
                'searchable': searchable,
                if (key.isNotEmpty) 'siteKey': key,
                if (extString.isNotEmpty) 'ext': extString,
                if (playUrl.isNotEmpty) 'playUrl': playUrl,
                if (categories.isNotEmpty) 'categories': categories,
              },
            ),
          );
          continue;
        }

        // 3. TVBox pure JS (`drpy` / `drpy2` / CatVod JS, `type: 3`).
        // Android-only Java/DEX spiders (`csp_*` without a `.js` rule) are
        // skipped cleanly and counted in [skippedIncompatibleCount].
        if (typeInt == 3) {
          final apiIsJs = _looksLikeJsPath(api) || _looksLikeDrpyLoaderApi(api);
          final extIsJs = rawExt is String && _looksLikeJsPath(extString);
          if (apiIsJs || extIsJs) {
            // When `api` is a generic loader (e.g. `drpy2.min.js`) and `ext`
            // points to the site's `.js` rule, download `ext`; otherwise
            // download `api` itself and forward `ext` to the JS runtime.
            final rawScriptTarget = extIsJs ? extString : api;
            final resolvedScriptUrl = _resolveOptionalConfigUrl(
              rawScriptTarget,
              configUrlHint,
            );
            if (resolvedScriptUrl == null) {
              skipped++;
              continue;
            }
            final forwardedExt = extIsJs ? '' : extString;
            final dedupKey = 'drpy::$resolvedScriptUrl::$forwardedExt';
            if (!seenKeys.add(dedupKey)) continue;
            final stem = Uri.tryParse(resolvedScriptUrl)
                ?.pathSegments
                .lastOrNull
                ?.replaceAll(RegExp(r'\.m?js$', caseSensitive: false), '');
            sources.add(
              OnlineRuleSource(
                uuid: '',
                name: name.isNotEmpty
                    ? name
                    : (stem != null && stem.isNotEmpty ? stem : 'DRPY Source'),
                mediaType: MediaType.video,
                baseUrl: resolvedScriptUrl,
                engineType: OnlineSourceEngineType.drpyJs,
                groupName: 'TVBox DRPY',
                comment: 'TVBox DRPY JS (type=3)',
                engineConfig: {
                  'ruleScriptUrl': resolvedScriptUrl,
                  'pendingScriptFetch': true,
                  'searchable': searchable,
                  if (key.isNotEmpty) 'siteKey': key,
                  if (forwardedExt.isNotEmpty) 'ext': forwardedExt,
                  if (categories.isNotEmpty) 'categories': categories,
                },
              ),
            );
            continue;
          }
        }

        skipped++;
      }
    }

    // 4. TVBox `lives` IPTV channel playlists.
    if (rawLives is List) {
      for (final liveEntry in rawLives) {
        if (liveEntry is! Map) continue;
        final lmap = Map<String, dynamic>.from(liveEntry);
        final ua = (lmap['ua'] ?? '').toString().trim();
        final liveName = (lmap['name'] ?? lmap['group'] ?? '').toString().trim();

        // Format A: `{"name": "...", "type": 0, "url": "https://.../live.txt"}`
        final directUrl = (lmap['url'] ?? '').toString().trim();
        if (directUrl.isNotEmpty) {
          final resolved = _resolveOptionalConfigUrl(directUrl, configUrlHint);
          if (resolved != null && seenKeys.add('iptv::$resolved')) {
            sources.add(
              OnlineRuleSource(
                uuid: '',
                name: liveName.isNotEmpty
                    ? liveName
                    : (Uri.tryParse(resolved)?.host ?? 'IPTV Live'),
                mediaType: MediaType.video,
                baseUrl: resolved,
                engineType: OnlineSourceEngineType.iptvLive,
                groupName: 'IPTV Live',
                comment: 'TVBox Live Channels',
                headers: {
                  if (ua.isNotEmpty) 'User-Agent': ua,
                },
              ),
            );
          }
          continue;
        }

        // Format B: legacy `{"channels": [{"name": "...", "urls": ["proxy://do=live&type=txt&ext=<b64>"]}]}`
        final channels = lmap['channels'];
        if (channels is List) {
          for (final ch in channels) {
            if (ch is! Map) continue;
            final chName = (ch['name'] ?? liveName).toString().trim();
            final urls = ch['urls'];
            if (urls is! List) continue;
            for (final rawU in urls) {
              final uStr = (rawU ?? '').toString().trim();
              if (uStr.isEmpty) continue;
              String? candidateUrl;
              if (uStr.startsWith('http://') || uStr.startsWith('https://')) {
                candidateUrl = uStr;
              } else if (uStr.contains('ext=')) {
                final extMatch = RegExp(r'ext=([^&\s]+)').firstMatch(uStr);
                final extVal = extMatch?.group(1);
                if (extVal != null && extVal.isNotEmpty) {
                  try {
                    final norm = base64.normalize(
                      extVal.replaceAll('-', '+').replaceAll('_', '/'),
                    );
                    final decoded = utf8.decode(base64.decode(norm)).trim();
                    candidateUrl =
                        _resolveOptionalConfigUrl(decoded, configUrlHint);
                  } catch (_) {}
                }
              } else {
                candidateUrl = _resolveOptionalConfigUrl(uStr, configUrlHint);
              }
              if (candidateUrl != null && seenKeys.add('iptv::$candidateUrl')) {
                sources.add(
                  OnlineRuleSource(
                    uuid: '',
                    name: chName.isNotEmpty
                        ? chName
                        : (Uri.tryParse(candidateUrl)?.host ?? 'IPTV Live'),
                    mediaType: MediaType.video,
                    baseUrl: candidateUrl,
                    engineType: OnlineSourceEngineType.iptvLive,
                    groupName: 'IPTV Live',
                    comment: 'TVBox Live Channels',
                    headers: {
                      if (ua.isNotEmpty) 'User-Agent': ua,
                    },
                  ),
                );
              }
            }
          }
        }
      }
    }

    final hasAdvancedTvBox = sources.any(
      (s) => s.engineType != OnlineSourceEngineType.maccms,
    );
    return OnlineSourceImportResult(
      sources: sources,
      detectedFormat: hasAdvancedTvBox ? 'tvbox' : 'tvbox_maccms',
      skippedIncompatibleCount: skipped,
    );
  }

  // ---- TVBox `drpy` / `drpy2` Standalone `.js` Video Source ----

  static final RegExp _drpyRuleDeclPattern = RegExp(
    r'\b(?:var|let|const)\s+rule\s*=\s*\{',
  );
  static final RegExp _drpyRuleFieldPattern = RegExp(
    r'''(?:['"]?(?:host|homeUrl|searchUrl|detailUrl|class_parse|class_name|play_parse|推荐|一级|二级|搜索)['"]?\s*:)''',
  );
  static final RegExp _tvBoxSpiderExportPattern = RegExp(
    r'\b__JS_SPIDER__\b|\bexport\s+default\s*\{|\bhomeVod\b',
  );

  static bool looksLikeDrpyScript(String raw, {String? fileNameHint}) {
    if (looksLikeVeneraScript(raw) || looksLikeLxMusicScript(raw)) return false;
    if (_drpyRuleDeclPattern.hasMatch(raw) &&
        _drpyRuleFieldPattern.hasMatch(raw)) {
      return true;
    }
    // Functional TVBox JS spider (`homeVod`/`home` + `detail` + `play`).
    if (_tvBoxSpiderExportPattern.hasMatch(raw) &&
        RegExp(r'\bdetail\b').hasMatch(raw) &&
        RegExp(r'\bplay\b').hasMatch(raw)) {
      return true;
    }
    return false;
  }

  static String _extractDrpyProp(String scriptCode, String prop) {
    final m = RegExp(
      '''(?:^|[\\r\\n,{;\\s])["']?$prop["']?\\s*:\\s*["']([^"'\\r\\n]+)["']''',
    ).firstMatch(scriptCode);
    if (m == null) return '';
    return _decodeJsLiteralString(m.group(1) ?? '');
  }

  /// Parses a standalone TVBox `drpy` / `drpy2` or functional JS video spider
  /// into an [OnlineRuleSource] powered by [OnlineSourceEngineType.drpyJs].
  static OnlineRuleSource? parseDrpyScript(
    String scriptCode, {
    String? sourceUrlHint,
    String? fileNameHint,
    String? nameHint,
    String? extHint,
    String? ruleScriptUrl,
    bool force = false,
  }) {
    if (!force && !looksLikeDrpyScript(scriptCode, fileNameHint: fileNameHint)) {
      return null;
    }
    final ruleTitle = _extractDrpyProp(scriptCode, 'title');
    final ruleHost = _extractDrpyProp(scriptCode, 'host');
    final cleanStem = fileNameHint
        ?.replaceAll(RegExp(r'\.m?js$', caseSensitive: false), '')
        .trim();

    final name = (nameHint?.trim().isNotEmpty ?? false)
        ? nameHint!.trim()
        : (ruleTitle.isNotEmpty
            ? ruleTitle
            : ((cleanStem?.isNotEmpty ?? false)
                ? cleanStem!
                : (Uri.tryParse(ruleHost)?.host ?? 'DRPY Source')));
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final baseUrl = ruleHost.startsWith('http://') || ruleHost.startsWith('https://')
        ? ruleHost.replaceAll(RegExp(r'/+$'), '')
        : ((sourceUrlHint != null && sourceUrlHint.trim().isNotEmpty)
            ? sourceUrlHint.trim()
            : 'drpy://${slug.isNotEmpty ? slug : 'rule'}');

    return OnlineRuleSource(
      uuid: '',
      name: name,
      mediaType: MediaType.video,
      baseUrl: baseUrl,
      engineType: OnlineSourceEngineType.drpyJs,
      scriptCode: scriptCode,
      groupName: 'TVBox DRPY',
      comment: 'TVBox DRPY JS',
      engineConfig: {
        if (ruleScriptUrl != null && ruleScriptUrl.trim().isNotEmpty)
          'ruleScriptUrl': ruleScriptUrl.trim(),
        if (extHint != null && extHint.trim().isNotEmpty) 'ext': extHint.trim(),
        if (ruleHost.isNotEmpty) 'host': ruleHost,
      },
    );
  }

  // ---- Standalone IPTV Live Playlists (`#EXTM3U` & TVBox `#genre#` TXT) ----

  static bool looksLikeIptvPlaylist(String raw, {String? fileNameHint}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final head = trimmed.length > 2000 ? trimmed.substring(0, 2000) : trimmed;
    final upperHead = head.toUpperCase();

    // Standard IPTV M3U playlist (`#EXTM3U` + `#EXTINF`, excluding HLS media
    // segment manifests that carry `#EXT-X-TARGETDURATION` / `#EXT-X-STREAM-INF`).
    if (upperHead.startsWith('#EXTM3U') && upperHead.contains('#EXTINF')) {
      final isHlsMediaManifest = upperHead.contains('#EXT-X-TARGETDURATION') ||
          upperHead.contains('#EXT-X-STREAM-INF') ||
          upperHead.contains('#EXT-X-MEDIA-SEQUENCE');
      if (!isHlsMediaManifest) return true;
    }

    // TVBox TXT channel list (`Group,#genre#` + `Channel,http://...`).
    if (head.contains(',#genre#') &&
        RegExp(r'^[^,\r\n]+,\s*https?://', multiLine: true).hasMatch(trimmed)) {
      return true;
    }

    // Plain `Channel,http://...` list when hinted as `.m3u`/`.txt` with >=2 rows.
    final lowName = (fileNameHint ?? '').toLowerCase();
    if (lowName.endsWith('.m3u') ||
        lowName.endsWith('.m3u8') ||
        lowName.endsWith('.txt')) {
      final matches = RegExp(
        r'^[^,#\r\n][^,\r\n]*,\s*https?://\S+',
        multiLine: true,
      ).allMatches(head);
      if (matches.length >= 2) return true;
    }

    return false;
  }

  static OnlineRuleSource? parseIptvPlaylistAsSource(
    String rawContent, {
    String? sourceUrlHint,
    String? fileNameHint,
    String? nameHint,
  }) {
    if (!looksLikeIptvPlaylist(rawContent, fileNameHint: fileNameHint)) {
      return null;
    }
    final cleanStem = fileNameHint
        ?.replaceAll(RegExp(r'\.(m3u8?|txt)$', caseSensitive: false), '')
        .trim();
    final isRemote = sourceUrlHint != null &&
        (sourceUrlHint.trim().startsWith('http://') ||
            sourceUrlHint.trim().startsWith('https://'));
    final hostLabel =
        isRemote ? (Uri.tryParse(sourceUrlHint.trim())?.host ?? '') : '';

    final name = (nameHint?.trim().isNotEmpty ?? false)
        ? nameHint!.trim()
        : ((cleanStem?.isNotEmpty ?? false)
            ? cleanStem!
            : (hostLabel.isNotEmpty ? hostLabel : 'IPTV Live'));
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');

    return OnlineRuleSource(
      uuid: '',
      name: name,
      mediaType: MediaType.video,
      baseUrl: isRemote
          ? sourceUrlHint.trim()
          : 'iptv://${slug.isNotEmpty ? slug : 'playlist'}',
      engineType: OnlineSourceEngineType.iptvLive,
      // Remote IPTV playlists stay fresh via `baseUrl`; inline/local files store
      // their playlist text in `scriptCode`.
      scriptCode: isRemote ? '' : rawContent,
      groupName: 'IPTV Live',
      comment: isRemote ? 'Remote IPTV Playlist' : 'Local IPTV Playlist',
    );
  }

  // ---- Yiciyuan (异次元) Comic Source Converter ----

  static bool _looksLikeYiciyuanMap(Map<String, dynamic> m) {
    // Legado sources carry `bookSourceUrl` / `ruleSearch` maps; Yiciyuan uses
    // flat `ruleSearchUrl` / `ruleSearchList` / `ruleChapterList` keys.
    if (m.containsKey('bookSourceUrl') || m.containsKey('ruleSearch')) {
      return false;
    }
    return m.containsKey('ruleSearchUrl') ||
        m.containsKey('ruleSearchList') ||
        m.containsKey('ruleChapterList') ||
        m.containsKey('ruleContentUrl') ||
        (m.containsKey('sourceUrl') && m.containsKey('sourceName'));
  }

  static List<Map<String, dynamic>> _extractYiciyuanCandidateMaps(
    dynamic decoded,
  ) {
    final raw = <Map<String, dynamic>>[];
    if (decoded is List) {
      for (final e in decoded) {
        if (e is Map) raw.add(Map<String, dynamic>.from(e));
      }
    } else if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      final wrapped = map['sourceList'] ?? map['sources'];
      if (wrapped is List) {
        for (final e in wrapped) {
          if (e is Map) raw.add(Map<String, dynamic>.from(e));
        }
      } else if (_looksLikeYiciyuanMap(map)) {
        raw.add(map);
      } else {
        // Yiciyuan export backups are often `{ "<url>": { "sourceName": ... } }` maps.
        for (final v in map.values) {
          if (v is Map) {
            final child = Map<String, dynamic>.from(v);
            if (_looksLikeYiciyuanMap(child)) raw.add(child);
          }
        }
      }
    }
    return raw.where(_looksLikeYiciyuanMap).toList(growable: false);
  }

  /// Converts a single Yiciyuan (异次元) comic rule JSON map into a native
  /// [OnlineRuleSource] (`MediaType.comic`).
  static OnlineRuleSource? convertYiciyuanSource(Map<String, dynamic> m) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = m[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final baseUrl = pick(['sourceUrl', 'url', 'baseUrl']);
    if (baseUrl.isEmpty) return null;
    final name = pick(['sourceName', 'name']);
    final group = pick(['sourceGroup', 'group']);
    final ua = pick(['httpUserAgent', 'userAgent']);
    final headers = <String, String>{
      if (ua.isNotEmpty) 'User-Agent': ua,
    };

    // Normalize Yiciyuan search URL (`$keyword`/`searchKey`, `$page`/`searchPage`,
    // and optional `@` POST body delimiter).
    var rawSearchUrl = pick(['ruleSearchUrl', 'searchUrl']);
    var searchMethod = 'GET';
    var searchBody = '';
    if (rawSearchUrl.isNotEmpty) {
      rawSearchUrl = rawSearchUrl
          .replaceAll(r'$keyword', '{{key}}')
          .replaceAll('searchKey', '{{key}}')
          .replaceAll(r'$page', '{{page}}')
          .replaceAll('searchPage', '{{page}}');
      // Yiciyuan POST form syntax: `/search.php@kw={{key}}&p={{page}}`
      final atIdx = rawSearchUrl.indexOf('@');
      if (atIdx > 0 &&
          !rawSearchUrl.contains('@js:') &&
          !rawSearchUrl.contains(',{')) {
        searchMethod = 'POST';
        searchBody = rawSearchUrl.substring(atIdx + 1).trim();
        rawSearchUrl = rawSearchUrl.substring(0, atIdx).trim();
      }
    }

    final rawFindUrl = pick(['ruleFindUrl', 'exploreUrl'])
        .replaceAll(r'$page', '{{page}}')
        .replaceAll('searchPage', '{{page}}');

    final searchRule = OnlineListRule(
      list: pick(['ruleSearchList', 'ruleBookList']),
      title: pick(['ruleSearchName', 'ruleSearchTitle']),
      url: pick(['ruleSearchNoteUrl', 'ruleSearchUrlDetail', 'ruleBookUrl']),
      author: pick(['ruleSearchAuthor']),
      cover: pick(['ruleSearchCoverUrl', 'ruleSearchCover']),
      summary: pick(['ruleSearchIntroduce', 'ruleSearchDesc']),
      latestChapter: pick(['ruleSearchLastChapter']),
    );

    final exploreRule = OnlineListRule(
      list: pick(['ruleFindList']),
      title: pick(['ruleFindName']),
      url: pick(['ruleFindNoteUrl']),
      author: pick(['ruleFindAuthor']),
      cover: pick(['ruleFindCoverUrl']),
      summary: pick(['ruleFindIntroduce']),
      latestChapter: pick(['ruleFindLastChapter']),
    );

    final detailRule = OnlineDetailRule(
      title: pick(['ruleBookName']),
      author: pick(['ruleBookAuthor']),
      cover: pick(['ruleCoverUrl']),
      summary: pick(['ruleIntroduce']),
      tocUrl: pick(['ruleChapterUrl']),
    );

    final tocRule = OnlineTocRule(
      list: pick(['ruleChapterList']),
      title: pick(['ruleChapterName']),
      url: pick(['ruleContentUrl', 'ruleChapterUrlNext']),
      isReverse: m['enableReverse'] == true,
    );

    final contentImages = pick([
      'ruleBookContent',
      'ruleImageUrl',
      'ruleContentImages',
    ]);

    return OnlineRuleSource(
      uuid: '',
      name: name.isNotEmpty ? name : (Uri.tryParse(baseUrl)?.host ?? 'Comic Source'),
      mediaType: MediaType.comic,
      baseUrl: baseUrl,
      engineType: OnlineSourceEngineType.rule,
      groupName: group.isNotEmpty ? group : 'Yiciyuan',
      enabled: m['enable'] != false && m['enabled'] != false,
      comment: 'Converted from Yiciyuan comic rule',
      headers: headers,
      searchUrl: rawSearchUrl,
      searchMethod: searchMethod,
      searchBody: searchBody,
      exploreUrl: rawFindUrl,
      searchRule: searchRule,
      exploreRule: exploreRule,
      detailRule: detailRule,
      tocRule: tocRule,
      contentRule: OnlineContentRule(images: contentImages),
    );
  }

  // ---- AntennaPod OPML & Podcast RSS ----

  /// Parses an AntennaPod / standard OPML XML document into audio podcast
  /// [OnlineRuleSource] entries.
  static List<OnlineRuleSource> parseOpmlPodcasts(String rawXml) {
    final doc = XmlDocument.parse(rawXml);
    final results = <OnlineRuleSource>[];
    final seenUrls = <String>{};

    void visitOutline(XmlElement el, String parentGroup) {
      final xmlUrl = (el.getAttribute('xmlUrl') ??
              el.getAttribute('xmlurl') ??
              el.getAttribute('url') ??
              '')
          .trim();
      final label = (el.getAttribute('title') ??
              el.getAttribute('text') ??
              '')
          .trim();
      if (xmlUrl.isNotEmpty &&
          (xmlUrl.startsWith('http://') || xmlUrl.startsWith('https://')) &&
          seenUrls.add(xmlUrl)) {
        results.add(
          buildPodcastRssSource(
            name: label.isNotEmpty ? label : (Uri.tryParse(xmlUrl)?.host ?? 'Podcast'),
            feedUrl: xmlUrl,
            groupName: parentGroup.isNotEmpty ? parentGroup : 'Podcast',
          ),
        );
      }
      final nextGroup = xmlUrl.isEmpty && label.isNotEmpty ? label : parentGroup;
      for (final child in el.childElements) {
        if (child.localName.toLowerCase() == 'outline') {
          visitOutline(child, nextGroup);
        }
      }
    }

    for (final body in doc.findAllElements('body')) {
      for (final child in body.childElements) {
        if (child.localName.toLowerCase() == 'outline') {
          visitOutline(child, '');
        }
      }
    }
    return results;
  }

  /// Parses a single Podcast RSS 2.0 / Atom XML document into a ready-to-use
  /// [OnlineRuleSource] (`OnlineSourceEngineType.podcastRss`).
  static OnlineRuleSource? parsePodcastRssAsSource(
    String rawXml, {
    String? feedUrl,
  }) {
    try {
      final doc = XmlDocument.parse(rawXml);
      final channel = doc.findAllElements('channel').firstOrNull ?? doc.rootElement;
      final title = channel.findElements('title').firstOrNull?.innerText.trim() ?? '';
      String resolvedUrl = (feedUrl ?? '').trim();
      if (resolvedUrl.isEmpty) {
        for (final link in channel.findElements('link')) {
          final href = link.getAttribute('href')?.trim() ?? '';
          final rel = (link.getAttribute('rel') ?? '').toLowerCase();
          if (rel == 'self' && href.isNotEmpty) {
            resolvedUrl = href;
            break;
          }
          if (resolvedUrl.isEmpty && link.innerText.trim().startsWith('http')) {
            resolvedUrl = link.innerText.trim();
          }
        }
      }
      if (resolvedUrl.isEmpty) return null;
      return buildPodcastRssSource(
        name: title.isNotEmpty ? title : (Uri.tryParse(resolvedUrl)?.host ?? 'Podcast'),
        feedUrl: resolvedUrl,
      );
    } catch (_) {
      return null;
    }
  }

  /// Parses an OPDS Atom `<feed>` into a Calibre/OPDS [OnlineRuleSource].
  static OnlineRuleSource? parseOpdsFeedAsSource(
    String rawXml, {
    String? feedUrl,
  }) {
    try {
      final doc = XmlDocument.parse(rawXml);
      final feed = doc.rootElement;
      final title = feed.findElements('title').firstOrNull?.innerText.trim() ?? '';
      var resolvedUrl = (feedUrl ?? '').trim();
      if (resolvedUrl.isEmpty) {
        for (final link in feed.findElements('link')) {
          final rel = (link.getAttribute('rel') ?? '').toLowerCase();
          final href = link.getAttribute('href')?.trim() ?? '';
          if ((rel == 'self' || rel == 'start') && href.startsWith('http')) {
            resolvedUrl = href;
            break;
          }
        }
      }
      if (resolvedUrl.isEmpty) return null;
      return buildOpdsSource(
        name: title.isNotEmpty ? title : 'OPDS Catalog',
        opdsUrl: resolvedUrl,
      );
    } catch (_) {
      return null;
    }
  }

  // ---- Typed Builders for Guided "Connect Server" & Podcast Import ----

  static OnlineRuleSource buildPodcastRssSource({
    required String name,
    required String feedUrl,
    String groupName = 'Podcast',
  }) {
    return OnlineRuleSource(
      uuid: '',
      name: name.trim().isNotEmpty ? name.trim() : 'Podcast RSS',
      mediaType: MediaType.audio,
      baseUrl: feedUrl.trim(),
      engineType: OnlineSourceEngineType.podcastRss,
      groupName: groupName.trim().isNotEmpty ? groupName.trim() : 'Podcast',
      comment: 'Standard Podcast RSS 2.0 / Atom Feed',
    );
  }

  static OnlineRuleSource buildJellyfinOrEmbySource({
    required OnlineSourceEngineType engine,
    required String name,
    required String serverUrl,
    required String apiKey,
    String userId = '',
    MediaType mediaType = MediaType.video,
  }) {
    assert(
      engine == OnlineSourceEngineType.jellyfin ||
          engine == OnlineSourceEngineType.emby,
    );
    final cleanUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final cleanKey = apiKey.trim();
    final headers = <String, String>{
      if (cleanKey.isNotEmpty) 'X-Emby-Token': cleanKey,
    };
    final label = engine == OnlineSourceEngineType.jellyfin ? 'Jellyfin' : 'Emby';
    return OnlineRuleSource(
      uuid: '',
      name: name.trim().isNotEmpty ? name.trim() : '$label Server',
      mediaType: mediaType,
      baseUrl: cleanUrl,
      engineType: engine,
      groupName: label,
      comment: '$label Self-Hosted Media Server',
      headers: headers,
      engineConfig: {
        if (userId.trim().isNotEmpty) 'userId': userId.trim(),
      },
    );
  }

  static OnlineRuleSource buildOpdsSource({
    required String name,
    required String opdsUrl,
    String username = '',
    String password = '',
    MediaType mediaType = MediaType.book,
  }) {
    final cleanUrl = opdsUrl.trim();
    final headers = <String, String>{};
    if (username.trim().isNotEmpty || password.isNotEmpty) {
      final token = base64Encode(utf8.encode('${username.trim()}:$password'));
      headers['Authorization'] = 'Basic $token';
    }
    return OnlineRuleSource(
      uuid: '',
      name: name.trim().isNotEmpty ? name.trim() : 'Calibre OPDS',
      mediaType: mediaType,
      baseUrl: cleanUrl,
      engineType: OnlineSourceEngineType.opds,
      groupName: 'OPDS',
      comment: 'Calibre / OPDS Atom Catalog',
      headers: headers,
    );
  }

  // ---- MusicFree `.js` Audio Plugin & Subscription Index ----

  static final RegExp _musicFreeExportPattern = RegExp(
    r'\b(?:module\.exports|exports\.|module\s*\[)',
  );
  static final RegExp _musicFreePlatformPattern = RegExp(
    r'''(?:^|[\r\n,{;\s])["']?platform["']?\s*[:=]\s*["']([^"'\r\n]+)["']''',
  );
  static final RegExp _musicFreeApiPattern = RegExp(
    r'\b(?:getMediaSource|getLyric|getAlbumInfo|getMusicSheetInfo|getTopLists|supportedSearchType)\b',
  );
  static final RegExp _obfuscatedCommonJsPattern = RegExp(
    r'\brequire\s*\(',
  );

  static bool looksLikeMusicFreeScript(String raw, {String? fileNameHint}) {
    if (looksLikeVeneraScript(raw) ||
        looksLikeLxMusicScript(raw) ||
        looksLikeDrpyScript(raw, fileNameHint: fileNameHint)) {
      return false;
    }
    if (_musicFreeExportPattern.hasMatch(raw) &&
        _musicFreePlatformPattern.hasMatch(raw) &&
        _musicFreeApiPattern.hasMatch(raw)) {
      return true;
    }
    // Obfuscated MusicFree `.plugin.js` / CommonJS bundle (`module[...]` + `require(...)`).
    if (_musicFreeExportPattern.hasMatch(raw) &&
        _obfuscatedCommonJsPattern.hasMatch(raw)) {
      final lowerName = (fileNameHint ?? '').toLowerCase();
      if (lowerName.endsWith('.js') || raw.contains('axios') || raw.contains('_0x')) {
        return true;
      }
    }
    return false;
  }

  static String _decodeJsLiteralString(String raw) {
    if (!raw.contains(r'\')) return raw.trim();
    try {
      final escaped = raw.replaceAll('"', r'\"');
      final decoded = jsonDecode('"$escaped"');
      if (decoded is String) return decoded.trim();
    } catch (_) {}
    return raw.trim();
  }

  static String _extractMusicFreeProp(String scriptCode, String prop) {
    final m = RegExp(
      '''(?:^|[\\r\\n,{;\\s])["']?$prop["']?\\s*[:=]\\s*["']([^"'\\r\\n]+)["']''',
    ).firstMatch(scriptCode);
    if (m == null) return '';
    return _decodeJsLiteralString(m.group(1) ?? '');
  }

  /// Extracts metadata from a MusicFree `.js` plugin (plain or obfuscated) and
  /// wraps it in an [OnlineRuleSource] powered by [OnlineSourceEngineType.musicFree].
  static OnlineRuleSource? parseMusicFreeScript(
    String scriptCode, {
    String? sourceUrlHint,
    String? fileNameHint,
    String? nameHint,
    String? versionHint,
    bool force = false,
  }) {
    if (!force && !looksLikeMusicFreeScript(scriptCode, fileNameHint: fileNameHint)) {
      return null;
    }

    final platform = _extractMusicFreeProp(scriptCode, 'platform');
    final author = _extractMusicFreeProp(scriptCode, 'author');
    final extractedVer = _extractMusicFreeProp(scriptCode, 'version');
    final version = extractedVer.isNotEmpty
        ? extractedVer
        : (versionHint?.trim() ?? '');
    final srcUrl = _extractMusicFreeProp(scriptCode, 'srcUrl');

    final cleanFileStem = fileNameHint
        ?.replaceAll(RegExp(r'\.plugin\.js$|\.js$', caseSensitive: false), '')
        .trim();
    const genericPlatformTokens = {
      'pc',
      'h5',
      'web',
      'app',
      'ios',
      'android',
      'mobile',
      'desktop',
      'win',
      'windows',
    };
    final trimmedNameHint = nameHint?.trim() ?? '';
    final isGenericPlatform =
        genericPlatformTokens.contains(platform.trim().toLowerCase());
    // Subscription manifests (e.g. plugins.json) provide authoritative human-
    // readable plugin names, whereas obfuscated bundles may contain unrelated
    // API payload literals such as `platform: "pc"` or `platform: "H5"`.
    final name = trimmedNameHint.isNotEmpty
        ? trimmedNameHint
        : (platform.isNotEmpty && !isGenericPlatform
            ? platform
            : ((cleanFileStem?.isNotEmpty ?? false)
                ? cleanFileStem!
                : (platform.isNotEmpty ? platform : 'MusicFree Plugin')));
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final baseUrl = srcUrl.isNotEmpty
        ? srcUrl
        : ((sourceUrlHint != null && sourceUrlHint.trim().isNotEmpty)
            ? sourceUrlHint.trim()
            : 'musicfree://${slug.isNotEmpty ? slug : 'plugin'}');

    final supportedTypes = <String>[];
    final stMatch = RegExp(
      r'''["']?supportedSearchType["']?\s*[:=]\s*\[([^\]]*)\]''',
    ).firstMatch(scriptCode);
    if (stMatch != null) {
      for (final m in RegExp(r'''["']([^"']+)["']''').allMatches(stMatch.group(1)!)) {
        final v = (m.group(1) ?? '').trim();
        if (v.isNotEmpty) supportedTypes.add(v);
      }
    }

    final commentParts = <String>[
      'MusicFree',
      if (version.isNotEmpty) 'v$version',
      if (author.isNotEmpty) 'by $author',
    ];

    return OnlineRuleSource(
      uuid: '',
      name: name,
      mediaType: MediaType.audio,
      baseUrl: baseUrl,
      engineType: OnlineSourceEngineType.musicFree,
      scriptCode: scriptCode,
      groupName: 'MusicFree',
      comment: commentParts.join(' '),
      engineConfig: {
        'platform': name,
        if (version.isNotEmpty) 'version': version,
        if (author.isNotEmpty) 'author': author,
        if (supportedTypes.isNotEmpty) 'supportedSearchType': supportedTypes,
      },
    );
  }

  /// Detects a MusicFree plugin subscription JSON (`{"plugins": [{name, url, version}]}`
  /// or `[{name, url}]` pointing to `.js` scripts) and resolves each entry against
  /// [indexUrl] while preserving declared `name` & `version` metadata.
  static List<({String url, String name, String version})>
      extractMusicFreePluginEntries(
    String rawJson,
    String indexUrl,
  ) {
    try {
      final decoded = jsonDecode(stripJsonComments(rawJson));
      final List<dynamic> list;
      if (decoded is Map && decoded['plugins'] is List) {
        list = decoded['plugins'] as List<dynamic>;
      } else if (decoded is List) {
        list = decoded;
      } else {
        return const [];
      }
      if (list.isEmpty) return const [];
      final base = Uri.tryParse(indexUrl);
      final out = <({String url, String name, String version})>[];
      final seen = <String>{};
      for (final entry in list) {
        if (entry is! Map) continue;
        // Skip Venera index entries (which use `fileName` instead of `.js` `url`).
        if (entry['fileName'] is String && entry['url'] == null) continue;
        final rawUrl = (entry['url'] ?? entry['srcUrl'] ?? '').toString().trim();
        if (rawUrl.isEmpty) continue;
        final looksJs = rawUrl.toLowerCase().contains('.js') ||
            (decoded is Map && decoded['plugins'] is List);
        if (!looksJs) continue;
        final resolved = base != null ? base.resolve(rawUrl).toString() : rawUrl;
        if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
          if (seen.add(resolved)) {
            out.add((
              url: resolved,
              name: (entry['name'] ?? '').toString().trim(),
              version: (entry['version'] ?? '').toString().trim(),
            ));
          }
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Convenience wrapper returning only resolved plugin URLs from a MusicFree
  /// subscription JSON.
  static List<String> extractMusicFreePluginUrls(
    String rawJson,
    String indexUrl,
  ) =>
      [
        for (final e in extractMusicFreePluginEntries(rawJson, indexUrl)) e.url,
      ];

  /// Decodes a lossless `musicfree://item?b64=...` payload carried in
  /// `OnlineChapter.url` / `OnlineSearchResult.detailUrl` (pure Dart, safe
  /// for use in domain & application layers).
  static Map<String, dynamic>? decodeMusicFreeItemPayload(String url) {
    const prefix = 'musicfree://item?b64=';
    if (!url.startsWith(prefix)) return null;
    try {
      final b64 = url.substring(prefix.length);
      final raw = utf8.decode(base64Url.decode(base64Url.normalize(b64)));
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  // ---- LX Music (落雪音乐) Custom `.js` Source ----

  static final RegExp _lxGlobalPattern = RegExp(
    r'''\b(?:globalThis\s*\.\s*lx|globalThis\s*\[\s*['"]lx['"]\s*\]|window\s*\.\s*lx|window\s*\[\s*['"]lx['"]\s*\]|lx\.EVENT_NAMES|lx\.on\s*\(|lx\.send\s*\()''',
  );

  static bool looksLikeLxMusicScript(String raw) {
    if (looksLikeVeneraScript(raw)) return false;
    return _lxGlobalPattern.hasMatch(raw);
  }

  static String _extractJsDocTag(String scriptCode, String tag) {
    final head = scriptCode.length > 2400
        ? scriptCode.substring(0, 2400)
        : scriptCode;
    final m = RegExp(
      '(?:^|\\*|/\\*!|/\\*\\*)\\s*@$tag\\s+([^\\r\\n]+)',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(head);
    return (m?.group(1) ?? '').replaceFirst(RegExp(r'\s*\*/\s*$'), '').trim();
  }

  /// Extracts JSDoc header metadata from an LX Music `.js` custom source and
  /// wraps it in an [OnlineRuleSource] powered by [OnlineSourceEngineType.lxMusic].
  static OnlineRuleSource? parseLxMusicScript(
    String scriptCode, {
    String? sourceUrlHint,
    String? fileNameHint,
  }) {
    if (!looksLikeLxMusicScript(scriptCode)) return null;

    final rawName = _extractJsDocTag(scriptCode, 'name');
    final description = _extractJsDocTag(scriptCode, 'description');
    final version = _extractJsDocTag(scriptCode, 'version');
    final author = _extractJsDocTag(scriptCode, 'author');
    final homepage = _extractJsDocTag(scriptCode, 'homepage');

    final name = rawName.isNotEmpty
        ? rawName
        : (fileNameHint?.replaceAll(RegExp(r'\.js$', caseSensitive: false), '') ??
            'LX Music Custom Source');
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final baseUrl = homepage.startsWith('http://') || homepage.startsWith('https://')
        ? homepage
        : ((sourceUrlHint != null && sourceUrlHint.trim().isNotEmpty)
            ? sourceUrlHint.trim()
            : 'lxmusic://${slug.isNotEmpty ? slug : 'custom'}');

    final commentParts = <String>[
      'LX Music',
      if (version.isNotEmpty) version,
      if (author.isNotEmpty) 'by $author',
      if (description.isNotEmpty) '— $description',
    ];

    return OnlineRuleSource(
      uuid: '',
      name: name,
      mediaType: MediaType.audio,
      baseUrl: baseUrl,
      engineType: OnlineSourceEngineType.lxMusic,
      scriptCode: scriptCode,
      groupName: 'LX Music',
      comment: commentParts.join(' '),
      engineConfig: {
        'name': name,
        if (version.isNotEmpty) 'version': version,
        if (author.isNotEmpty) 'author': author,
        if (description.isNotEmpty) 'description': description,
      },
    );
  }

  // ---- Navidrome / Subsonic / OpenSubsonic Builder ----

  static OnlineRuleSource buildSubsonicSource({
    required String name,
    required String serverUrl,
    required String username,
    required String password,
  }) {
    final cleanUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final cleanUser = username.trim();
    final headers = <String, String>{};
    if (cleanUser.isNotEmpty || password.isNotEmpty) {
      final token = base64Encode(utf8.encode('$cleanUser:$password'));
      headers['Authorization'] = 'Basic $token';
    }
    return OnlineRuleSource(
      uuid: '',
      name: name.trim().isNotEmpty ? name.trim() : 'Navidrome / Subsonic',
      mediaType: MediaType.audio,
      baseUrl: cleanUrl,
      engineType: OnlineSourceEngineType.subsonic,
      groupName: 'Navidrome / Subsonic',
      comment: 'Navidrome / Subsonic / OpenSubsonic Self-Hosted Music Server',
      headers: headers,
      engineConfig: {
        if (cleanUser.isNotEmpty) 'username': cleanUser,
      },
    );
  }
}
