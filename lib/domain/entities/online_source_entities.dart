import 'dart:convert';

import 'media_enums.dart';

/// Rule block describing how to extract a list of items from a search or
/// explore/discovery page (HTML, JSON, or XML).
class OnlineListRule {
  const OnlineListRule({
    this.list = '',
    this.title = '',
    this.url = '',
    this.author = '',
    this.cover = '',
    this.summary = '',
    this.latestChapter = '',
    this.category = '',
  });

  final String list;
  final String title;
  final String url;
  final String author;
  final String cover;
  final String summary;
  final String latestChapter;
  final String category;

  bool get isConfigured => list.trim().isNotEmpty || title.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        if (list.isNotEmpty) 'list': list,
        if (title.isNotEmpty) 'title': title,
        if (url.isNotEmpty) 'url': url,
        if (author.isNotEmpty) 'author': author,
        if (cover.isNotEmpty) 'cover': cover,
        if (summary.isNotEmpty) 'summary': summary,
        if (latestChapter.isNotEmpty) 'latestChapter': latestChapter,
        if (category.isNotEmpty) 'category': category,
      };

  factory OnlineListRule.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OnlineListRule();
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    return OnlineListRule(
      list: pick(['list', 'bookList', 'items']),
      title: pick(['title', 'name', 'bookName']),
      url: pick(['url', 'bookUrl', 'detailUrl', 'link']),
      author: pick(['author', 'artist', 'creator']),
      cover: pick(['cover', 'coverUrl', 'poster', 'image']),
      summary: pick(['summary', 'intro', 'description', 'desc']),
      latestChapter: pick(['latestChapter', 'lastChapter', 'remarks']),
      category: pick(['category', 'kind', 'tag', 'genre']),
    );
  }
}

/// Underlying protocol / script engine powering an [OnlineRuleSource].
///
/// Stored as `'engine'` inside `ruleJson` (defaults to [rule] when omitted),
/// keeping full backward compatibility with existing Drift rows.
enum OnlineSourceEngineType {
  rule('rule'),
  venera('venera'),
  musicFree('musicfree'),
  lxMusic('lx_music'),
  maccms('maccms'),
  tvBoxRemote('tvbox_remote'),
  drpyJs('drpy_js'),
  iptvLive('iptv_live'),
  podcastRss('podcast_rss'),
  subsonic('subsonic'),
  jellyfin('jellyfin'),
  emby('emby'),
  opds('opds');

  const OnlineSourceEngineType(this.value);
  final String value;

  static OnlineSourceEngineType fromValue(String? raw) {
    final low = (raw ?? '').trim().toLowerCase();
    return switch (low) {
      'venera' || 'venera_js' => OnlineSourceEngineType.venera,
      'musicfree' || 'music_free' => OnlineSourceEngineType.musicFree,
      'lx_music' || 'lxmusic' || 'lx' => OnlineSourceEngineType.lxMusic,
      'maccms' || 'tvbox' || 'cms' => OnlineSourceEngineType.maccms,
      'tvbox_remote' || 'tvbox4' || 't4' => OnlineSourceEngineType.tvBoxRemote,
      'drpy_js' || 'drpy' || 'drpy2' || 'tvbox_js' =>
        OnlineSourceEngineType.drpyJs,
      'iptv_live' || 'iptv' || 'live' || 'm3u' =>
        OnlineSourceEngineType.iptvLive,
      'podcast_rss' || 'podcast' || 'rss' => OnlineSourceEngineType.podcastRss,
      'subsonic' || 'navidrome' || 'opensubsonic' =>
        OnlineSourceEngineType.subsonic,
      'jellyfin' => OnlineSourceEngineType.jellyfin,
      'emby' => OnlineSourceEngineType.emby,
      'opds' || 'calibre' => OnlineSourceEngineType.opds,
      _ => OnlineSourceEngineType.rule,
    };
  }
}

/// Preferred playback audio quality for online music sources (MusicFree &
/// LX Music custom source resolvers).
enum OnlineAudioQuality {
  auto('auto'),
  flac24bit('flac24bit'),
  flac('flac'),
  k320('320k'),
  k128('128k');

  const OnlineAudioQuality(this.value);
  final String value;

  static OnlineAudioQuality fromValue(String? raw) {
    final low = (raw ?? '').trim().toLowerCase();
    return switch (low) {
      'flac24bit' || 'hires' || 'master' => OnlineAudioQuality.flac24bit,
      'flac' || 'lossless' || 'super' => OnlineAudioQuality.flac,
      '320k' || 'high' => OnlineAudioQuality.k320,
      '128k' || 'standard' || 'low' => OnlineAudioQuality.k128,
      _ => OnlineAudioQuality.auto,
    };
  }

  /// Priority-ordered LX Music quality codes for stream resolution fallback.
  List<String> get lxQualityCascade => switch (this) {
        OnlineAudioQuality.auto => const ['flac', '320k', '128k', 'flac24bit'],
        OnlineAudioQuality.flac24bit => const ['flac24bit', 'flac', '320k', '128k'],
        OnlineAudioQuality.flac => const ['flac', '320k', '128k'],
        OnlineAudioQuality.k320 => const ['320k', '128k', 'flac'],
        OnlineAudioQuality.k128 => const ['128k', '320k'],
      };

  /// Priority-ordered MusicFree quality tiers for `getMediaSource`.
  List<String> get musicFreeQualityCascade => switch (this) {
        OnlineAudioQuality.auto => const ['super', 'high', 'standard', 'low'],
        OnlineAudioQuality.flac24bit ||
        OnlineAudioQuality.flac =>
          const ['super', 'high', 'standard', 'low'],
        OnlineAudioQuality.k320 => const ['high', 'standard', 'super', 'low'],
        OnlineAudioQuality.k128 => const ['standard', 'low', 'high'],
      };
}

/// Capabilities declared by one music platform inside an LX Music `.js` custom
/// source during its `lx.send('inited', ...)` handshake.
class LxMusicPlatformCapability {
  const LxMusicPlatformCapability({
    required this.code,
    required this.name,
    this.actions = const ['musicUrl'],
    this.qualities = const ['128k', '320k', 'flac'],
  });

  final String code;
  final String name;
  final List<String> actions;
  final List<String> qualities;

  bool supportsAction(String action) =>
      actions.any((a) => a.toLowerCase() == action.toLowerCase());
}

/// Verified initialization metadata returned by inspecting an LX Music `.js`
/// custom source inside the isolated QuickJS runtime.
class LxMusicScriptInfo {
  const LxMusicScriptInfo({
    required this.name,
    this.version = '',
    this.author = '',
    this.description = '',
    required this.sources,
  });

  final String name;
  final String version;
  final String author;
  final String description;
  final Map<String, LxMusicPlatformCapability> sources;

  List<String> get platformCodes => sources.keys.toList(growable: false);
}

/// Optional detail page rule to enrich metadata or locate a separate TOC URL.
class OnlineDetailRule {
  const OnlineDetailRule({
    this.init = '',
    this.title = '',
    this.author = '',
    this.cover = '',
    this.summary = '',
    this.tocUrl = '',
    this.category = '',
  });

  /// Optional Legado `ruleBookInfo.init` pre-processing rule/script run before
  /// extracting detail fields.
  final String init;
  final String title;
  final String author;
  final String cover;
  final String summary;
  final String tocUrl;
  final String category;

  bool get isConfigured =>
      init.isNotEmpty ||
      title.isNotEmpty ||
      author.isNotEmpty ||
      cover.isNotEmpty ||
      summary.isNotEmpty ||
      tocUrl.isNotEmpty;

  Map<String, dynamic> toJson() => {
        if (init.isNotEmpty) 'init': init,
        if (title.isNotEmpty) 'title': title,
        if (author.isNotEmpty) 'author': author,
        if (cover.isNotEmpty) 'cover': cover,
        if (summary.isNotEmpty) 'summary': summary,
        if (tocUrl.isNotEmpty) 'tocUrl': tocUrl,
        if (category.isNotEmpty) 'category': category,
      };

  factory OnlineDetailRule.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OnlineDetailRule();
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    return OnlineDetailRule(
      init: pick(['init', 'bookInfoInit']),
      title: pick(['title', 'name', 'bookName']),
      author: pick(['author', 'artist', 'creator']),
      cover: pick(['cover', 'coverUrl', 'poster']),
      summary: pick(['summary', 'intro', 'description']),
      tocUrl: pick(['tocUrl', 'chapterListUrl', 'episodesUrl']),
      category: pick(['category', 'kind']),
    );
  }
}

/// Rule block describing how to extract chapters / episodes / tracks.
class OnlineTocRule {
  const OnlineTocRule({
    this.preUpdateJs = '',
    this.list = '',
    this.title = '',
    this.url = '',
    this.nextUrl = '',
    this.isReverse = false,
  });

  /// Optional Legado `ruleToc.preUpdateJs` script executed before chapter extraction.
  final String preUpdateJs;
  final String list;
  final String title;
  final String url;
  /// Optional selector / absolute template for the TOC "next page" link
  /// (Legado `nextTocUrl` / `nextUrl`). Empty means single-page TOC.
  final String nextUrl;
  final bool isReverse;

  bool get isConfigured => list.trim().isNotEmpty || preUpdateJs.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        if (preUpdateJs.isNotEmpty) 'preUpdateJs': preUpdateJs,
        if (list.isNotEmpty) 'list': list,
        if (title.isNotEmpty) 'title': title,
        if (url.isNotEmpty) 'url': url,
        if (nextUrl.isNotEmpty) 'nextUrl': nextUrl,
        if (isReverse) 'isReverse': true,
      };

  factory OnlineTocRule.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OnlineTocRule();
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    return OnlineTocRule(
      preUpdateJs: pick(['preUpdateJs']),
      list: pick(['list', 'chapterList', 'episodes', 'tracks']),
      title: pick(['title', 'chapterName', 'name']),
      url: pick(['url', 'chapterUrl', 'playUrl', 'streamUrl', 'link']),
      nextUrl: pick(['nextUrl', 'nextTocUrl', 'nextPage']),
      isReverse: json['isReverse'] == true || json['reverse'] == true,
    );
  }
}

/// Rule block describing how to resolve chapter content across all 4 media types:
/// - **Book**: [content] (+ optional [replaceRegex])
/// - **Comic**: [images] (+ optional [mediaHeaders])
/// - **Video / Audio**: [streamUrl] (or [isDirectStream] when chapter URL is
///   already a playable stream) + optional [mediaHeaders], [subtitles],
///   [lyrics], [danmakuUrl]
class OnlineContentRule {
  const OnlineContentRule({
    this.content = '',
    this.images = '',
    this.streamUrl = '',
    this.isDirectStream = false,
    this.replaceRegex = '',
    this.sourceRegex = '',
    this.subtitles = '',
    this.lyrics = '',
    this.danmakuUrl = '',
    this.nextContentUrl = '',
    this.mediaHeaders = const {},
  });

  final String content;
  final String images;
  final String streamUrl;
  final bool isDirectStream;
  final String replaceRegex;
  /// Optional media sniff regex (Legado `ruleContent.sourceRegex`) used by
  /// online audiobook / video rules to extract `.mp3` / `.m4a` / `.m3u8` URLs.
  final String sourceRegex;
  final String subtitles;
  final String lyrics;
  final String danmakuUrl;
  /// Optional selector for the chapter-body "next page" URL (Legado
  /// `nextContentUrl`). Used to auto-concatenate multi-page book/comic bodies.
  final String nextContentUrl;
  final Map<String, String> mediaHeaders;

  Map<String, dynamic> toJson() => {
        if (content.isNotEmpty) 'content': content,
        if (images.isNotEmpty) 'images': images,
        if (streamUrl.isNotEmpty) 'streamUrl': streamUrl,
        if (isDirectStream) 'isDirectStream': true,
        if (replaceRegex.isNotEmpty) 'replaceRegex': replaceRegex,
        if (sourceRegex.isNotEmpty) 'sourceRegex': sourceRegex,
        if (subtitles.isNotEmpty) 'subtitles': subtitles,
        if (lyrics.isNotEmpty) 'lyrics': lyrics,
        if (danmakuUrl.isNotEmpty) 'danmakuUrl': danmakuUrl,
        if (nextContentUrl.isNotEmpty) 'nextContentUrl': nextContentUrl,
        if (mediaHeaders.isNotEmpty) 'mediaHeaders': mediaHeaders,
      };

  factory OnlineContentRule.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OnlineContentRule();
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final headers = <String, String>{};
    final rawHeaders = json['mediaHeaders'] ?? json['imageHeaders'] ?? json['streamHeaders'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) {
        if (k is String && v is String && k.trim().isNotEmpty) {
          headers[k.trim()] = v;
        }
      });
    }

    return OnlineContentRule(
      content: pick(['content', 'text', 'body']),
      images: pick(['images', 'imageList', 'pages']),
      streamUrl: pick(['streamUrl', 'playUrl', 'videoUrl', 'audioUrl', 'url']),
      isDirectStream: json['isDirectStream'] == true,
      replaceRegex: pick(['replaceRegex']),
      sourceRegex: pick(['sourceRegex', 'sniffRegex']),
      subtitles: pick(['subtitles', 'subtitleUrl']),
      lyrics: pick(['lyrics', 'lrc', 'lyricsUrl']),
      danmakuUrl: pick(['danmakuUrl', 'danmaku']),
      nextContentUrl: pick(['nextContentUrl', 'nextUrl', 'nextPage']),
      mediaHeaders: headers,
    );
  }
}

/// Unified custom JSON rule online source (Legado-inspired & compatible) for
/// Books, Comics, Videos, and Audio.
class OnlineRuleSource {
  const OnlineRuleSource({
    required this.uuid,
    required this.name,
    required this.mediaType,
    required this.baseUrl,
    this.engineType = OnlineSourceEngineType.rule,
    this.scriptCode = '',
    this.engineConfig = const {},
    this.groupName = '',
    this.enabled = true,
    this.sortOrder = 0,
    this.comment = '',
    this.charset = '',
    this.jsLib = '',
    this.headers = const {},
    this.searchUrl = '',
    this.searchMethod = 'GET',
    this.searchBody = '',
    this.exploreUrl = '',
    this.searchRule = const OnlineListRule(),
    this.exploreRule = const OnlineListRule(),
    this.detailRule = const OnlineDetailRule(),
    this.tocRule = const OnlineTocRule(),
    this.contentRule = const OnlineContentRule(),
    this.lastError,
    this.createdAt,
    this.updatedAt,
  });

  final String uuid;
  final String name;
  final MediaType mediaType;
  final String baseUrl;
  final OnlineSourceEngineType engineType;

  /// Raw ES6 script source for script-based engines (e.g. Venera `.js` comic
  /// sources). Empty for declarative/protocol engines.
  final String scriptCode;

  /// Lightweight engine-specific configuration (e.g. MacCMS `apiType`,
  /// Jellyfin/Emby `userId`, OPDS `searchUrl`, Venera `sourceKey`).
  final Map<String, dynamic> engineConfig;
  final String groupName;
  final bool enabled;
  final int sortOrder;
  final String comment;
  final String charset;
  final String jsLib;
  final Map<String, String> headers;
  final String searchUrl;
  final String searchMethod;
  final String searchBody;
  final String exploreUrl;
  final OnlineListRule searchRule;
  final OnlineListRule exploreRule;
  final OnlineDetailRule detailRule;
  final OnlineTocRule tocRule;
  final OnlineContentRule contentRule;
  final String? lastError;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  bool get isStreamResolverOnly => engineType == OnlineSourceEngineType.lxMusic;

  /// Returns `true` when the source explicitly disables keyword search via
  /// TVBox / engine metadata (`engineConfig['searchable'] == false` or `0`).
  bool get isSearchDisabled {
    final raw = engineConfig['searchable'];
    if (raw == false || raw == 0) return true;
    if (raw is String) {
      final low = raw.trim().toLowerCase();
      return low == '0' || low == 'false';
    }
    return false;
  }

  bool get hasSearch {
    if (isSearchDisabled) return false;
    return switch (engineType) {
      OnlineSourceEngineType.rule => searchUrl.trim().isNotEmpty,
      OnlineSourceEngineType.venera ||
      OnlineSourceEngineType.musicFree ||
      OnlineSourceEngineType.drpyJs =>
        scriptCode.trim().isNotEmpty,
      OnlineSourceEngineType.iptvLive =>
        normalizedBaseUrl.isNotEmpty || scriptCode.trim().isNotEmpty,
      OnlineSourceEngineType.lxMusic => false,
      _ => normalizedBaseUrl.isNotEmpty,
    };
  }

  bool get hasExplore => switch (engineType) {
        OnlineSourceEngineType.rule => exploreUrl.trim().isNotEmpty,
        OnlineSourceEngineType.venera ||
        OnlineSourceEngineType.musicFree ||
        OnlineSourceEngineType.drpyJs =>
          scriptCode.trim().isNotEmpty,
        OnlineSourceEngineType.iptvLive =>
          normalizedBaseUrl.isNotEmpty || scriptCode.trim().isNotEmpty,
        OnlineSourceEngineType.lxMusic => false,
        _ => normalizedBaseUrl.isNotEmpty,
      };

  /// Returns `true` when the source supports Discover/Explore browsing but
  /// does not accept keyword search queries (e.g. TVBox `searchable: 0` sites
  /// or explore-only rule sources).
  bool get isBrowseOnly => !isStreamResolverOnly && !hasSearch && hasExplore;

  static bool containsUnsupportedScript(String rule) {
    if (rule.isEmpty) return false;
    final low = rule.toLowerCase();
    return low.contains('@js:') ||
        low.contains('<js>') ||
        low.contains('packages.java') ||
        low.contains('javaimporter');
  }

  /// Returns `true` when [rule] references Android-only JVM / OS APIs that are
  /// intentionally NOT shimmed in MediaNook's desktop QuickJS sandbox.
  static bool containsIncompatibleNativeApi(String rule) {
    if (rule.isEmpty) return false;
    final low = rule.toLowerCase();
    return low.contains('android.webkit') ||
        low.contains('android.content') ||
        low.contains('android.os.') ||
        low.contains('java.io.file') ||
        low.contains('java.lang.runtime') ||
        low.contains('java.lang.processbuilder') ||
        low.contains('org.jsoup');
  }

  /// Lists rule fields that contain Legado JavaScript (`@js:` / `<js>` /
  /// `JavaImporter` / `jsLib`), handled by the sandboxed QuickJS engine when
  /// enabled in settings.
  List<String> get unsupportedScriptFields {
    if (engineType == OnlineSourceEngineType.venera) {
      return scriptCode.trim().isNotEmpty ? const ['venera.js'] : const [];
    }
    if (engineType == OnlineSourceEngineType.musicFree) {
      return scriptCode.trim().isNotEmpty ? const ['musicfree.js'] : const [];
    }
    if (engineType == OnlineSourceEngineType.lxMusic) {
      return scriptCode.trim().isNotEmpty ? const ['lx_music.js'] : const [];
    }
    if (engineType == OnlineSourceEngineType.drpyJs) {
      return scriptCode.trim().isNotEmpty ? const ['drpy.js'] : const [];
    }
    if (engineType != OnlineSourceEngineType.rule) {
      return const [];
    }
    final hits = <String>[];
    void check(String label, String value) {
      if (containsUnsupportedScript(value)) hits.add(label);
    }

    if (jsLib.trim().isNotEmpty) hits.add('jsLib');
    check('searchUrl', searchUrl);
    check('exploreUrl', exploreUrl);
    check('searchRule.list', searchRule.list);
    check('searchRule.url', searchRule.url);
    check('exploreRule.list', exploreRule.list);
    check('exploreRule.url', exploreRule.url);
    check('detailRule.init', detailRule.init);
    check('detailRule.tocUrl', detailRule.tocUrl);
    check('tocRule.preUpdateJs', tocRule.preUpdateJs);
    check('tocRule.list', tocRule.list);
    check('tocRule.url', tocRule.url);
    check('contentRule.content', contentRule.content);
    check('contentRule.images', contentRule.images);
    check('contentRule.streamUrl', contentRule.streamUrl);
    check('contentRule.nextContentUrl', contentRule.nextContentUrl);
    check('tocRule.nextUrl', tocRule.nextUrl);
    return hits;
  }

  bool get usesUnsupportedScript => unsupportedScriptFields.isNotEmpty;

  /// Semantic alias: `true` when any rule field uses JavaScript (`@js:` / `<js>` / `jsLib` / Venera `.js`).
  bool get usesJsScript => usesUnsupportedScript;

  /// `true` when any rule field references Android-only JVM APIs outside the
  /// desktop QuickJS sandbox shim.
  bool get usesIncompatibleNativeApi {
    if (engineType != OnlineSourceEngineType.rule) return false;
    final allFields = [
      jsLib,
      searchUrl,
      exploreUrl,
      searchRule.list,
      searchRule.url,
      exploreRule.list,
      exploreRule.url,
      detailRule.init,
      detailRule.tocUrl,
      tocRule.preUpdateJs,
      tocRule.list,
      tocRule.url,
      contentRule.content,
      contentRule.images,
      contentRule.streamUrl,
    ];
    return allFields.any(containsIncompatibleNativeApi);
  }

  OnlineRuleSource copyWith({
    String? uuid,
    String? name,
    MediaType? mediaType,
    String? baseUrl,
    OnlineSourceEngineType? engineType,
    String? scriptCode,
    Map<String, dynamic>? engineConfig,
    String? groupName,
    bool? enabled,
    int? sortOrder,
    String? comment,
    String? charset,
    String? jsLib,
    Map<String, String>? headers,
    String? searchUrl,
    String? searchMethod,
    String? searchBody,
    String? exploreUrl,
    OnlineListRule? searchRule,
    OnlineListRule? exploreRule,
    OnlineDetailRule? detailRule,
    OnlineTocRule? tocRule,
    OnlineContentRule? contentRule,
    String? lastError,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return OnlineRuleSource(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      mediaType: mediaType ?? this.mediaType,
      baseUrl: baseUrl ?? this.baseUrl,
      engineType: engineType ?? this.engineType,
      scriptCode: scriptCode ?? this.scriptCode,
      engineConfig: engineConfig ?? this.engineConfig,
      groupName: groupName ?? this.groupName,
      enabled: enabled ?? this.enabled,
      sortOrder: sortOrder ?? this.sortOrder,
      comment: comment ?? this.comment,
      charset: charset ?? this.charset,
      jsLib: jsLib ?? this.jsLib,
      headers: headers ?? this.headers,
      searchUrl: searchUrl ?? this.searchUrl,
      searchMethod: searchMethod ?? this.searchMethod,
      searchBody: searchBody ?? this.searchBody,
      exploreUrl: exploreUrl ?? this.exploreUrl,
      searchRule: searchRule ?? this.searchRule,
      exploreRule: exploreRule ?? this.exploreRule,
      detailRule: detailRule ?? this.detailRule,
      tocRule: tocRule ?? this.tocRule,
      contentRule: contentRule ?? this.contentRule,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Exports a clean, portable JSON representation suitable for sharing or storage.
  Map<String, dynamic> toRuleJson() => {
        'name': name,
        'mediaType': mediaType.value,
        'baseUrl': baseUrl,
        if (engineType != OnlineSourceEngineType.rule) 'engine': engineType.value,
        if (scriptCode.isNotEmpty) 'scriptCode': scriptCode,
        if (engineConfig.isNotEmpty) 'engineConfig': engineConfig,
        if (groupName.isNotEmpty) 'group': groupName,
        'enabled': enabled,
        if (comment.isNotEmpty) 'comment': comment,
        if (charset.isNotEmpty) 'charset': charset,
        if (jsLib.isNotEmpty) 'jsLib': jsLib,
        if (headers.isNotEmpty) 'headers': headers,
        if (searchUrl.isNotEmpty) 'searchUrl': searchUrl,
        if (searchMethod.toUpperCase() != 'GET') 'searchMethod': searchMethod,
        if (searchBody.isNotEmpty) 'searchBody': searchBody,
        if (exploreUrl.isNotEmpty) 'exploreUrl': exploreUrl,
        if (engineType == OnlineSourceEngineType.rule || searchRule.isConfigured)
          'searchRule': searchRule.toJson(),
        if (exploreRule.isConfigured) 'exploreRule': exploreRule.toJson(),
        if (detailRule.isConfigured) 'detailRule': detailRule.toJson(),
        if (engineType == OnlineSourceEngineType.rule || tocRule.isConfigured)
          'tocRule': tocRule.toJson(),
        if (engineType == OnlineSourceEngineType.rule ||
            contentRule.content.isNotEmpty ||
            contentRule.images.isNotEmpty ||
            contentRule.streamUrl.isNotEmpty)
          'contentRule': contentRule.toJson(),
      };

  String toPrettyJson() =>
      const JsonEncoder.withIndent('  ').convert(toRuleJson());

  /// Shareable JSON with sensitive HTTP headers stripped (Cookie /
  /// Authorization / token / key / secret, including Legado inline
  /// `searchUrl,{"headers":{...}}` option blocks). Use this for clipboard
  /// "export for sharing". Local editor copies still use [toPrettyJson].
  Map<String, dynamic> toShareableRuleJson() {
    return _stripSensitiveHeadersFromRule(toRuleJson());
  }

  String toShareablePrettyJson() =>
      const JsonEncoder.withIndent('  ').convert(toShareableRuleJson());

  /// Parsed `exploreUrl` entries (multi-line `分类::URL`, JSON array, or a
  /// single URL). Empty when [exploreUrl] is blank.
  List<OnlineExploreEntry> get exploreEntries =>
      OnlineExploreEntry.parseAll(exploreUrl);

  /// Parses either native MediaNook JSON rule OR a Legado-compatible JSON rule
  /// (`bookSourceName`, `bookSourceUrl`, `bookSourceType`, `ruleSearch`,
  /// `ruleBookInfo`, `ruleToc`, `ruleContent`, `header`).
  factory OnlineRuleSource.fromRuleJson(
    Map<String, dynamic> json, {
    String uuid = '',
    bool? enabledOverride,
    int sortOrder = 0,
    String? lastError,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    String str(List<String> keys, [String fallback = '']) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return fallback;
    }

    MediaType parseMediaType() {
      final explicit = json['mediaType'] ?? json['type'];
      if (explicit is String && explicit.trim().isNotEmpty) {
        final low = explicit.trim().toLowerCase();
        return switch (low) {
          'comic' || 'manga' || 'image' => MediaType.comic,
          'video' || 'movie' || 'tv' || 'anime' => MediaType.video,
          'audio' || 'music' || 'podcast' || 'audiobook' => MediaType.audio,
          _ => MediaType.book,
        };
      }
      // Legado numeric `bookSourceType`: 0=text, 1=audio, 2=image/comic, 3=file
      final legadoType = json['bookSourceType'];
      if (legadoType is num) {
        return switch (legadoType.toInt()) {
          1 => MediaType.audio,
          2 => MediaType.comic,
          _ => MediaType.book,
        };
      }
      return MediaType.book;
    }

    final parsedHeaders = <String, String>{};
    final rawHeader = json['headers'] ?? json['header'];
    if (rawHeader is Map) {
      rawHeader.forEach((k, v) {
        if (k is String && v != null && k.trim().isNotEmpty) {
          parsedHeaders[k.trim()] = v.toString();
        }
      });
    } else if (rawHeader is String && rawHeader.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawHeader);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v != null && k.trim().isNotEmpty) {
              parsedHeaders[k.trim()] = v.toString();
            }
          });
        }
      } catch (_) {}
    }

    Map<String, dynamic>? asMap(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : null;

    final searchRule = OnlineListRule.fromJson(
      asMap(json['searchRule'] ?? json['ruleSearch']),
    );
    final exploreRule = OnlineListRule.fromJson(
      asMap(json['exploreRule'] ?? json['ruleExplore']),
    );
    final detailRule = OnlineDetailRule.fromJson(
      asMap(json['detailRule'] ?? json['ruleBookInfo']),
    );
    final tocRule = OnlineTocRule.fromJson(
      asMap(json['tocRule'] ?? json['ruleToc']),
    );
    final contentRule = OnlineContentRule.fromJson(
      asMap(json['contentRule'] ?? json['ruleContent']),
    );

    final mediaType = parseMediaType();
    // For comic Legado rules, `ruleContent.content` often holds the image selector.
    final normalizedContent = (mediaType == MediaType.comic &&
            contentRule.images.isEmpty &&
            contentRule.content.isNotEmpty)
        ? OnlineContentRule(
            images: contentRule.content,
            replaceRegex: contentRule.replaceRegex,
            nextContentUrl: contentRule.nextContentUrl,
            mediaHeaders: contentRule.mediaHeaders,
          )
        : ((mediaType == MediaType.audio || mediaType == MediaType.video) &&
                contentRule.streamUrl.isEmpty &&
                contentRule.content.isNotEmpty)
            ? OnlineContentRule(
                streamUrl: contentRule.content,
                isDirectStream: contentRule.isDirectStream,
                replaceRegex: contentRule.replaceRegex,
                sourceRegex: contentRule.sourceRegex,
                subtitles: contentRule.subtitles,
                lyrics: contentRule.lyrics,
                danmakuUrl: contentRule.danmakuUrl,
                nextContentUrl: contentRule.nextContentUrl,
                mediaHeaders: contentRule.mediaHeaders,
              )
            : contentRule;

    final engineType = OnlineSourceEngineType.fromValue(
      json['engine'] as String? ?? json['engineType'] as String?,
    );
    final scriptCode = str(['scriptCode', 'veneraScript']);
    final rawEngineCfg = json['engineConfig'];
    final engineConfig = rawEngineCfg is Map
        ? Map<String, dynamic>.from(rawEngineCfg)
        : const <String, dynamic>{};

    return OnlineRuleSource(
      uuid: uuid.isNotEmpty ? uuid : str(['uuid', 'id']),
      name: str(['name', 'bookSourceName'], '未命名在线源'),
      mediaType: mediaType,
      baseUrl: str(['baseUrl', 'bookSourceUrl', 'url']),
      engineType: engineType,
      scriptCode: scriptCode,
      engineConfig: engineConfig,
      groupName: str(['group', 'groupName', 'bookSourceGroup']),
      enabled: enabledOverride ?? (json['enabled'] != false),
      sortOrder: sortOrder,
      comment: str(['comment', 'bookSourceComment']),
      charset: str(['charset']),
      jsLib: str(['jsLib']),
      headers: parsedHeaders,
      searchUrl: str(['searchUrl']),
      searchMethod: str(['searchMethod'], 'GET').toUpperCase(),
      searchBody: str(['searchBody']),
      exploreUrl: str(['exploreUrl']),
      searchRule: searchRule,
      exploreRule: exploreRule,
      detailRule: detailRule,
      tocRule: tocRule,
      contentRule: normalizedContent,
      lastError: lastError,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Parses a single JSON rule object OR a JSON array of rule objects (or a
  /// wrapped `{"sources": [...]}` envelope).
  static List<OnlineRuleSource> parseListFromJsonString(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) return const [];
    final decoded = jsonDecode(trimmed);
    final rawItems = <Map<String, dynamic>>[];
    if (decoded is List) {
      for (final e in decoded) {
        if (e is Map) rawItems.add(Map<String, dynamic>.from(e));
      }
    } else if (decoded is Map) {
      final wrapped = decoded['sources'] ?? decoded['rules'];
      if (wrapped is List) {
        for (final e in wrapped) {
          if (e is Map) rawItems.add(Map<String, dynamic>.from(e));
        }
      } else {
        rawItems.add(Map<String, dynamic>.from(decoded));
      }
    }
    return [
      for (final m in rawItems)
        if (OnlineRuleSource.fromRuleJson(m).baseUrl.isNotEmpty)
          OnlineRuleSource.fromRuleJson(m),
    ];
  }

  /// Returns a ready-to-edit neutral JSON template for [mediaType] so users
  /// can quickly author or adapt custom rules.
  static OnlineRuleSource templateFor(MediaType mediaType) => switch (mediaType) {
        MediaType.book => const OnlineRuleSource(
            uuid: '',
            name: '示例图书在线源',
            mediaType: MediaType.book,
            baseUrl: 'https://books.example.invalid',
            groupName: '图书',
            searchUrl: '/search?q={{key}}&page={{page}}',
            searchRule: OnlineListRule(
              list: '.book-list > .item',
              title: 'a.title@text',
              url: 'a.title@href',
              author: '.author@text',
              cover: 'img@src',
              summary: '.intro@text',
            ),
            tocRule: OnlineTocRule(
              list: '.chapter-list a',
              title: '@text',
              url: '@href',
            ),
            contentRule: OnlineContentRule(
              content: '#chapter-content@html',
            ),
          ),
        MediaType.comic => const OnlineRuleSource(
            uuid: '',
            name: '示例漫画在线源',
            mediaType: MediaType.comic,
            baseUrl: 'https://comics.example.invalid',
            groupName: '漫画',
            searchUrl: '/api/search?q={{key}}',
            searchRule: OnlineListRule(
              list: r'$.data[*]',
              title: r'$.title',
              url: r'$.detailUrl',
              author: r'$.author',
              cover: r'$.cover',
            ),
            tocRule: OnlineTocRule(
              list: r'$.chapters[*]',
              title: r'$.title',
              url: r'$.url',
            ),
            contentRule: OnlineContentRule(
              images: r'$.pages[*]',
            ),
          ),
        MediaType.video => const OnlineRuleSource(
            uuid: '',
            name: '示例视频在线源',
            mediaType: MediaType.video,
            baseUrl: 'https://videos.example.invalid',
            groupName: '影视',
            searchUrl: '/api/search?wd={{key}}',
            searchRule: OnlineListRule(
              list: r'$.list[*]',
              title: r'$.name',
              url: r'$.detailUrl',
              cover: r'$.poster',
              summary: r'$.overview',
            ),
            tocRule: OnlineTocRule(
              list: r'$.episodes[*]',
              title: r'$.title',
              url: r'$.playUrl',
            ),
            contentRule: OnlineContentRule(
              streamUrl: r'$.streamUrl',
              danmakuUrl: r'$.danmakuUrl',
            ),
          ),
        MediaType.audio => const OnlineRuleSource(
            uuid: '',
            name: '示例音频/有声书在线源',
            mediaType: MediaType.audio,
            baseUrl: 'https://audio.example.invalid',
            groupName: '有声书',
            searchUrl: '/api/search?q={{key}}',
            searchRule: OnlineListRule(
              list: r'$.albums[*]',
              title: r'$.title',
              url: r'$.url',
              author: r'$.artist',
              cover: r'$.cover',
              summary: r'$.desc',
            ),
            tocRule: OnlineTocRule(
              list: r'$.tracks[*]',
              title: r'$.title',
              url: r'$.url',
            ),
            contentRule: OnlineContentRule(
              streamUrl: r'$.audioUrl',
              lyrics: r'$.lrc',
            ),
          ),
      };
}

bool _isSensitiveOnlineHeaderName(String name) {
  final l = name.toLowerCase();
  return l.contains('auth') ||
      l.contains('key') ||
      l.contains('token') ||
      l.contains('cookie') ||
      l.contains('secret') ||
      l.contains('pass');
}

void _stripSensitiveHeaderMap(dynamic mapObj) {
  if (mapObj is! Map) return;
  final badKeys = mapObj.keys
      .where((k) => _isSensitiveOnlineHeaderName(k.toString()))
      .toList(growable: false);
  for (final k in badKeys) {
    mapObj.remove(k);
  }
}

String _stripInlineSensitiveHeaders(String rawTemplate) {
  // Multi-line explore templates may contain several `,{"headers":...}` blocks.
  final lines = rawTemplate.split(RegExp(r'\r?\n'));
  return [
    for (final line in lines) _stripInlineSensitiveHeadersOnLine(line),
  ].join('\n');
}

String _stripInlineSensitiveHeadersOnLine(String rawTemplate) {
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
      _stripSensitiveHeaderMap(headers);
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

Map<String, dynamic> _stripSensitiveHeadersFromRule(Map<String, dynamic> rule) {
  final out = jsonDecode(jsonEncode(rule)) as Map<String, dynamic>;
  _stripSensitiveHeaderMap(out['headers']);
  _stripSensitiveHeaderMap(out['engineConfig']);
  final contentRule = out['contentRule'];
  if (contentRule is Map) {
    _stripSensitiveHeaderMap(contentRule['mediaHeaders']);
  }
  final headerBlob = out['header'];
  if (headerBlob is String && headerBlob.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(headerBlob);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        _stripSensitiveHeaderMap(map);
        out['header'] = jsonEncode(map);
      }
    } catch (_) {}
  }
  for (final key in const ['searchUrl', 'exploreUrl', 'searchBody', 'tocUrl']) {
    final v = out[key];
    if (v is String && v.contains(',{')) {
      out[key] = _stripInlineSensitiveHeaders(v);
    }
  }
  return out;
}

/// One named discovery/explore entry parsed from `exploreUrl`.
class OnlineExploreEntry {
  const OnlineExploreEntry({
    required this.title,
    required this.urlTemplate,
  });

  final String title;
  final String urlTemplate;

  /// Parses a Legado-style `exploreUrl`: a single URL, multi-line
  /// `分类名::URL` entries, or a JSON array `[{"title":"...","url":"..."}]`.
  static List<OnlineExploreEntry> parseAll(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          final entries = <OnlineExploreEntry>[];
          for (final item in decoded) {
            if (item is! Map) continue;
            final u = (item['url'] as String? ?? '').trim();
            if (u.isEmpty) continue;
            final title = (item['title'] as String? ??
                    item['name'] as String? ??
                    '')
                .trim();
            entries.add(
              OnlineExploreEntry(
                title: title.isNotEmpty ? title : '分类 ${entries.length + 1}',
                urlTemplate: u,
              ),
            );
          }
          if (entries.isNotEmpty) return entries;
        }
      } catch (_) {}
    }
    final entries = <OnlineExploreEntry>[];
    for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final sep = t.indexOf('::');
      if (sep >= 0) {
        final title = t.substring(0, sep).trim();
        final u = t.substring(sep + 2).trim();
        if (u.isEmpty) continue;
        entries.add(
          OnlineExploreEntry(
            title: title.isNotEmpty ? title : '分类 ${entries.length + 1}',
            urlTemplate: u,
          ),
        );
      } else {
        entries.add(
          OnlineExploreEntry(
            title: entries.isEmpty ? '发现' : '分类 ${entries.length + 1}',
            urlTemplate: t,
          ),
        );
      }
    }
    return entries;
  }
}

/// One search or explore card returned by an [OnlineRuleSource].
class OnlineSearchResult {
  const OnlineSearchResult({
    required this.sourceUuid,
    required this.sourceName,
    required this.mediaType,
    required this.title,
    required this.detailUrl,
    this.author,
    this.coverUrl,
    this.summary,
    this.latestChapter,
    this.category,
  });

  final String sourceUuid;
  final String sourceName;
  final MediaType mediaType;
  final String title;
  final String detailUrl;
  final String? author;
  final String? coverUrl;
  final String? summary;
  final String? latestChapter;
  final String? category;
}

/// One chapter, comic issue, video episode, or audio track on an online source.
class OnlineChapter {
  const OnlineChapter({
    required this.index,
    required this.title,
    required this.url,
  });

  final int index;
  final String title;
  final String url;
}

/// Enriched metadata + full chapter/episode/track TOC for an online work.
class OnlineWorkDetail {
  const OnlineWorkDetail({
    required this.source,
    required this.title,
    required this.detailUrl,
    required this.chapters,
    this.author,
    this.coverUrl,
    this.summary,
    this.category,
    this.offlineTotalChapters,
  });

  final OnlineRuleSource source;
  final String title;
  final String detailUrl;
  final List<OnlineChapter> chapters;
  final String? author;
  final String? coverUrl;
  final String? summary;
  final String? category;

  /// Offline directories contain only the verified subset, with original indices.
  final int? offlineTotalChapters;
  bool get isOffline => offlineTotalChapters != null;
  int get totalChapters => offlineTotalChapters ?? chapters.length;
  int originalIndex(int index) => isOffline ? chapters[index].index : index;
}

/// Cleaned chapter paragraphs extracted for an online book chapter.
class OnlineBookChapterContent {
  const OnlineBookChapterContent({
    required this.title,
    required this.paragraphs,
  });

  final String title;
  final List<String> paragraphs;
}

/// Ordered image page URLs + HTTP headers extracted for an online comic chapter.
class OnlineComicChapterPages {
  const OnlineComicChapterPages({
    required this.title,
    required this.imageUrls,
    this.headers = const {},
  });

  final String title;
  final List<String> imageUrls;
  final Map<String, String> headers;
}

/// Resolved playable stream media URL + optional headers/subtitles/lyrics/danmaku
/// and resolved quality tag for an online video episode or audio track.
class OnlineResolvedStream {
  const OnlineResolvedStream({
    required this.streamUrl,
    this.headers = const {},
    this.subtitleUrl,
    this.lyricsTextOrUrl,
    this.danmakuUrl,
    this.resolvedQuality,
    this.resolvedByLx = false,
    this.isHlsStream = false,
  });

  final String streamUrl;
  final Map<String, String> headers;
  final String? subtitleUrl;
  final String? lyricsTextOrUrl;
  final String? danmakuUrl;
  final String? resolvedQuality;
  final bool resolvedByLx;
  final bool isHlsStream;
}

/// Diagnostic result produced by the live Rule Tester inside the Source Manager.
class OnlineRuleTestReport {
  const OnlineRuleTestReport({
    required this.ok,
    required this.summary,
    this.searchCount = 0,
    this.firstResultTitle,
    this.chapterCount = 0,
    this.firstChapterTitle,
    this.contentPreview,
    this.error,
  });

  final bool ok;
  final String summary;
  final int searchCount;
  final String? firstResultTitle;
  final int chapterCount;
  final String? firstChapterTitle;
  final String? contentPreview;
  final String? error;
}

/// Pipeline stage reached during an on-demand video playback spot-check.
enum OnlineVideoProbeStage {
  list,
  detail,
  resolve,
  manifest,
  segment,
  directBytes,
  ok,
}

/// Structured diagnostic report produced by on-demand video playback spot-check
/// (`OnlineSourceService.probeVideoPlayback`).
///
/// Follows the same HTTP proxy, headers, and HLS/range fetch path as the video
/// player so users can tell whether a video source's actual manifest & media
/// bytes are playable without conflating list reachability with stream health.
class OnlineVideoPlaybackProbeReport {
  const OnlineVideoPlaybackProbeReport({
    required this.ok,
    required this.stage,
    required this.summary,
    this.sampleTitle,
    this.testedRoute,
    this.streamUrl,
    this.host,
    this.httpStatus,
    this.bytesRead = 0,
    this.latencyMs,
    this.routesTried = 0,
    this.priorRouteWarning,
  });

  final bool ok;
  final OnlineVideoProbeStage stage;
  final String summary;
  final String? sampleTitle;
  final String? testedRoute;
  final String? streamUrl;
  final String? host;
  final int? httpStatus;
  final int bytesRead;
  final int? latencyMs;
  final int routesTried;

  /// Populated when an earlier route failed (e.g., HTTP 404) while another
  /// route on the same source succeeded during spot-check.
  final String? priorRouteWarning;
}

/// A user-saved favorite online work across all four media types
/// (Book, Comic, Video, Audio), keyed uniquely by `(sourceUuid, workKey)`.
class OnlineFavorite {
  const OnlineFavorite({
    this.uuid = '',
    required this.sourceUuid,
    required this.workKey,
    required this.mediaType,
    required this.title,
    this.author,
    this.coverUrl,
    this.summary,
    this.latestChapter,
    this.category,
    this.savedAt,
    this.createdAt,
    this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String sourceUuid;
  final String workKey;
  final MediaType mediaType;
  final String title;
  final String? author;
  final String? coverUrl;
  final String? summary;
  final String? latestChapter;
  final String? category;
  final DateTime? savedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final bool isDeleted;

  /// Converts this favorite into an [OnlineSearchResult] to open its detail view.
  OnlineSearchResult toSearchResult({required String sourceName}) {
    return OnlineSearchResult(
      sourceUuid: sourceUuid,
      sourceName: sourceName,
      mediaType: mediaType,
      title: title,
      detailUrl: workKey,
      author: author,
      coverUrl: coverUrl,
      summary: summary,
      latestChapter: latestChapter,
      category: category,
    );
  }
}
