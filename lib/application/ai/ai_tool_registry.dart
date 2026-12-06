import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/desktop_host_service.dart';
import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reader_settings.dart';
import '../audio_player/audio_playback_controller.dart';
import '../book_reader/tts_playback_controller.dart';
import '../library/video_scraper_controller.dart';
import '../online/online_download_controller.dart';
import '../providers/app_providers.dart';
import '../sources/sources_controller.dart';
import '../stats/annual_report_provider.dart';
import 'ai_context_provider.dart';

typedef AiToolExecResult = ({
  bool ok,
  String summary,
  Map<String, dynamic> data,
});

/// Full-app OpenAI Function Calling registry covering every major capability
/// in MediaNook V5.0 with tiered safety confirmation for destructive/batch ops.
abstract final class AiToolRegistry {
  static const Set<String> highRiskTools = <String>{
    'batch_update_items',
    'exclude_item_from_index',
    'delete_tag_or_smart_view',
    'clear_offline_cache',
    'batch_scrape_videos',
  };

  static bool requiresConfirmation(String toolName) =>
      highRiskTools.contains(toolName);

  static Map<String, dynamic> _fn(
    String name,
    String description,
    Map<String, dynamic> properties, {
    List<String> required = const <String>[],
  }) =>
      {
        'type': 'function',
        'function': {
          'name': name,
          'description': description,
          'parameters': {
            'type': 'object',
            'properties': properties,
            if (required.isNotEmpty) 'required': required,
          },
        },
      };

  static final List<Map<String, dynamic>> openAiToolSchemas = [
    _fn(
      'get_active_context',
      'Inspect the active MediaNook page, currently opened book/comic/video/audio work, chapter excerpt, selected text, and audio/TTS playback status.',
      const {},
    ),
    _fn(
      'search_local_library',
      'Search and filter local media items across Books, Comics, Videos, and Audio by keyword, mediaType, shelfStatus, tag, minRating, audioCategory, or author.',
      {
        'query': {'type': 'string', 'description': 'Title/author/path keyword'},
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
        'shelfStatus': {
          'type': 'string',
          'enum': ['unread', 'reading', 'completed', 'on_hold'],
        },
        'tag': {'type': 'string'},
        'minRating': {'type': 'integer', 'minimum': 1, 'maximum': 5},
        'audioCategory': {
          'type': 'string',
          'enum': ['music', 'audiobook'],
        },
        'author': {'type': 'string'},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 40},
      },
    ),
    _fn(
      'get_item_detail',
      'Get complete metadata, tags, rating, shelf status, reading progress, chapters/episodes, and bookmarks for a local media item UUID.',
      {
        'mediaItemUuid': {'type': 'string'},
      },
      required: ['mediaItemUuid'],
    ),
    _fn(
      'get_library_stats',
      'Get reading & media consumption statistics (hours, completed works, streak, top authors, top tags) for year, last30Days, or allTime.',
      {
        'range': {
          'type': 'string',
          'enum': ['year', 'last30Days', 'allTime'],
        },
        'year': {'type': 'integer'},
      },
    ),
    _fn(
      'list_tags_and_smart_views',
      'List all user-defined tags, smart views (dynamic collections), and shelf collections.',
      const {},
    ),
    _fn(
      'navigate_to_page',
      'Navigate MediaNook main window to a specific section.',
      {
        'page': {
          'type': 'string',
          'enum': [
            'home',
            'books',
            'comics',
            'videos',
            'audio',
            'online',
            'stats',
            'sources',
            'settings',
          ],
        },
      },
      required: ['page'],
    ),
    _fn(
      'open_local_item',
      'Open a local book, comic, video, or audio item in the main window OR in an independent detached window (optionally tiled left/right).',
      {
        'mediaItemUuid': {'type': 'string'},
        'detached': {'type': 'boolean'},
        'role': {
          'type': 'string',
          'enum': ['reader', 'player'],
        },
        'side': {
          'type': 'string',
          'enum': ['none', 'left', 'right'],
        },
      },
      required: ['mediaItemUuid'],
    ),
    _fn(
      'open_side_by_side_reading',
      'Launch two local works simultaneously in side-by-side left and right detached windows for dual-window reference or translation reading.',
      {
        'leftUuid': {'type': 'string'},
        'rightUuid': {'type': 'string'},
      },
      required: ['leftUuid', 'rightUuid'],
    ),
    _fn(
      'control_audio_playback',
      'Control MediaNook background music/audiobook player: play, pause, toggle, next, previous, stop, set_volume (0-100), set_rate (0.5-2.0), set_sleep_timer (minutes), or play_item (with mediaItemUuid).',
      {
        'action': {
          'type': 'string',
          'enum': [
            'play',
            'pause',
            'toggle',
            'next',
            'previous',
            'stop',
            'set_volume',
            'set_rate',
            'set_sleep_timer',
            'play_item',
          ],
        },
        'value': {'type': 'number'},
        'mediaItemUuid': {'type': 'string'},
      },
      required: ['action'],
    ),
    _fn(
      'control_tts_reading',
      'Control Book Read-Aloud TTS playback: play, pause, toggle, stop, set_rate (0.75-2.0), or set_sleep_timer (minutes).',
      {
        'action': {
          'type': 'string',
          'enum': ['play', 'pause', 'toggle', 'stop', 'set_rate', 'set_sleep_timer'],
        },
        'value': {'type': 'number'},
      },
      required: ['action'],
    ),
    _fn(
      'update_app_settings',
      'Update MediaNook appearance, language, window close behavior, or book/comic reader typography and layout preferences.',
      {
        'theme': {'type': 'string', 'enum': ['system', 'light', 'dark']},
        'locale': {'type': 'string', 'enum': ['zh', 'en', 'system']},
        'windowCloseBehavior': {
          'type': 'string',
          'enum': ['exit', 'minimize_to_tray'],
        },
        'reflowFontSize': {'type': 'number', 'minimum': 12, 'maximum': 36},
        'reflowLineHeight': {'type': 'number', 'minimum': 1.2, 'maximum': 2.6},
        'reflowTheme': {
          'type': 'string',
          'enum': ['light', 'sepia', 'dark_gray', 'pure_black'],
        },
        'reflowMode': {
          'type': 'string',
          'enum': ['scroll', 'single_page', 'double_page'],
        },
        'comicReadingMode': {
          'type': 'string',
          'enum': ['single', 'double', 'webtoon'],
        },
      },
    ),
    _fn(
      'update_item_organization',
      'Update a single local work: shelfStatus, userRating (0-5), audioCategory (auto/music/audiobook), and/or tags (addTags, removeTags, replaceTags).',
      {
        'mediaItemUuid': {'type': 'string'},
        'shelfStatus': {
          'type': 'string',
          'enum': ['unread', 'reading', 'completed', 'on_hold'],
        },
        'userRating': {'type': 'integer', 'minimum': 0, 'maximum': 5},
        'audioCategory': {
          'type': 'string',
          'enum': ['auto', 'music', 'audiobook'],
        },
        'addTags': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'removeTags': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'replaceTags': {
          'type': 'array',
          'items': {'type': 'string'},
        },
      },
      required: ['mediaItemUuid'],
    ),
    _fn(
      'create_smart_view',
      'Create a new Smart View (dynamic collection) matching mediaType, shelfStatuses, tags, author, series/title, year range, minRating, or audioCategory.',
      {
        'name': {'type': 'string'},
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
        'shelfStatuses': {
          'type': 'array',
          'items': {
            'type': 'string',
            'enum': ['unread', 'reading', 'completed', 'on_hold'],
          },
        },
        'requiredTags': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'authorContains': {'type': 'string'},
        'seriesOrTitleContains': {'type': 'string'},
        'yearFrom': {'type': 'integer'},
        'yearTo': {'type': 'integer'},
        'minUserRating': {'type': 'integer', 'minimum': 0, 'maximum': 5},
        'audioCategory': {
          'type': 'string',
          'enum': ['music', 'audiobook'],
        },
        'colorHex': {'type': 'string'},
      },
      required: ['name'],
    ),
    _fn(
      'create_collection',
      'Create a manual shelf collection grouping specified local media item UUIDs.',
      {
        'title': {'type': 'string'},
        'mediaItemUuids': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
      },
      required: ['title', 'mediaItemUuids'],
    ),
    _fn(
      'add_bookmark',
      'Add a reading bookmark / note to a local book or comic.',
      {
        'mediaItemUuid': {'type': 'string'},
        'title': {'type': 'string'},
        'excerpt': {'type': 'string'},
        'pageIndex': {'type': 'integer', 'minimum': 0},
      },
      required: ['mediaItemUuid', 'title'],
    ),
    _fn(
      'set_annual_ai_commentary',
      'Publish a personalized AI annual reading commentary summary onto the Annual Report page (included when exporting the shareable PNG report).',
      {
        'commentary': {'type': 'string'},
      },
      required: ['commentary'],
    ),
    _fn(
      'search_online_sources',
      'Search user-configured enabled online rule sources across books, comics, videos, or audio.',
      {
        'query': {'type': 'string'},
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
        'maxSources': {'type': 'integer', 'minimum': 1, 'maximum': 8},
      },
      required: ['query'],
    ),
    _fn(
      'get_online_work_chapters',
      'Fetch detail metadata and ordered chapter/episode/track list for an online work.',
      {
        'sourceUuid': {'type': 'string'},
        'detailUrl': {'type': 'string'},
        'title': {'type': 'string'},
      },
      required: ['sourceUuid', 'detailUrl'],
    ),
    _fn(
      'toggle_online_favorite',
      'Add or remove an online work from favorites.',
      {
        'sourceUuid': {'type': 'string'},
        'detailUrl': {'type': 'string'},
        'title': {'type': 'string'},
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
        'author': {'type': 'string'},
        'coverUrl': {'type': 'string'},
      },
      required: ['sourceUuid', 'detailUrl', 'title', 'mediaType'],
    ),
    _fn(
      'cache_online_chapters',
      'Download specific chapters/episodes/tracks of an online book, comic, video, or audio work to persistent offline cache using 1-based chapterIndices or startChapter..endChapter.',
      {
        'sourceUuid': {'type': 'string'},
        'detailUrl': {'type': 'string'},
        'title': {'type': 'string'},
        'chapterIndices': {
          'type': 'array',
          'items': {'type': 'integer', 'minimum': 1},
        },
        'startChapter': {'type': 'integer', 'minimum': 1},
        'endChapter': {'type': 'integer', 'minimum': 1},
      },
      required: ['sourceUuid', 'detailUrl'],
    ),
    _fn(
      'trigger_library_scan',
      'Trigger an incremental local media library scan across all sources or a single mediaType.',
      {
        'mediaType': {
          'type': 'string',
          'enum': ['book', 'comic', 'video', 'audio'],
        },
      },
    ),
    _fn(
      'trigger_webdav_sync',
      'Run WebDAV progress/bookmarks/favorites cloud sync immediately using configured WebDAV settings.',
      const {},
    ),
    // --- HIGH-RISK TOOLS (require explicit user confirmation card) ---
    _fn(
      'batch_update_items',
      '[REQUIRES USER CONFIRMATION] Batch update shelfStatus and/or batch add a tag across multiple local media items.',
      {
        'mediaItemUuids': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'shelfStatus': {
          'type': 'string',
          'enum': ['unread', 'reading', 'completed', 'on_hold'],
        },
        'addTag': {'type': 'string'},
      },
      required: ['mediaItemUuids'],
    ),
    _fn(
      'exclude_item_from_index',
      '[REQUIRES USER CONFIRMATION] Remove a work from MediaNook index (local file on disk is NOT deleted).',
      {
        'mediaItemUuid': {'type': 'string'},
      },
      required: ['mediaItemUuid'],
    ),
    _fn(
      'delete_tag_or_smart_view',
      '[REQUIRES USER CONFIRMATION] Delete a user-defined tag or Smart View by UUID.',
      {
        'kind': {'type': 'string', 'enum': ['tag', 'smart_view']},
        'uuid': {'type': 'string'},
      },
      required: ['kind', 'uuid'],
    ),
    _fn(
      'clear_offline_cache',
      '[REQUIRES USER CONFIRMATION] Clear all persistent offline cached online books, comics, videos, and audio.',
      {
        'scope': {'type': 'string', 'enum': ['all']},
      },
    ),
    _fn(
      'batch_scrape_videos',
      '[REQUIRES USER CONFIRMATION] Batch scrape video metadata and posters from TMDB/Bangumi for unscraped or specified videos.',
      {
        'onlyUnscraped': {'type': 'boolean'},
        'mediaItemUuids': {
          'type': 'array',
          'items': {'type': 'string'},
        },
      },
    ),
  ];

  /// Builds a rich confirmation card descriptor for high-risk tool calls, or
  /// returns `null` when [call] is safe to auto-execute.
  static Future<AiPendingConfirmation?> buildConfirmation(
    Ref ref,
    AiToolCall call,
  ) async {
    if (!requiresConfirmation(call.name)) return null;
    final args = call.parsedArguments;
    final repo = ref.read(mediaLibraryRepositoryProvider);

    switch (call.name) {
      case 'batch_update_items':
        final uuids = _stringList(args['mediaItemUuids']);
        final all = await repo.getAllActiveItems();
        final byId = {for (final e in all) e.item.uuid: e.item.title};
        final names = [
          for (final id in uuids.take(8)) byId[id] ?? id,
          if (uuids.length > 8) '… +${uuids.length - 8}',
        ];
        final actions = <String>[];
        if (args['shelfStatus'] is String &&
            (args['shelfStatus'] as String).isNotEmpty) {
          actions.add('状态 → ${args['shelfStatus']}');
        }
        if (args['addTag'] is String &&
            (args['addTag'] as String).trim().isNotEmpty) {
          actions.add('添加标签「${(args['addTag'] as String).trim()}」');
        }
        return AiPendingConfirmation(
          toolCall: call,
          title: '批量更新 ${uuids.length} 部作品',
          description: actions.isEmpty
              ? '将对所选作品执行批量更新。'
              : '即将执行：${actions.join('，')}。',
          affectedItems: names,
        );

      case 'exclude_item_from_index':
        final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
        final item = uuid.isNotEmpty ? await repo.getItemByUuid(uuid) : null;
        return AiPendingConfirmation(
          toolCall: call,
          title: '从媒体库索引移除作品',
          description: '将从 MediaNook 索引中隐藏该作品（不会删除硬盘原文件）。',
          affectedItems: [item?.item.title ?? uuid],
        );

      case 'delete_tag_or_smart_view':
        final kind = (args['kind'] as String?) ?? 'tag';
        final uuid = (args['uuid'] as String?)?.trim() ?? '';
        final orgRepo = ref.read(libraryOrganizationRepositoryProvider);
        String targetName = uuid;
        if (kind == 'tag') {
          final tags = await orgRepo.getTags();
          targetName =
              tags.where((t) => t.uuid == uuid).firstOrNull?.name ?? uuid;
        } else {
          final views = await orgRepo.getSmartViews();
          targetName =
              views.where((v) => v.uuid == uuid).firstOrNull?.name ?? uuid;
        }
        return AiPendingConfirmation(
          toolCall: call,
          title: kind == 'tag' ? '删除自定义标签' : '删除智能视图',
          description: '确认要删除此项配置吗？',
          affectedItems: [targetName],
        );

      case 'clear_offline_cache':
        final stats =
            await ref.read(onlineOfflineCacheServiceProvider).getStats();
        final mb = (stats.totalBytes / (1024 * 1024)).toStringAsFixed(1);
        return AiPendingConfirmation(
          toolCall: call,
          title: '清空所有离线缓存',
          description:
              '将永久删除全部已缓存的在线图书/漫画/视频/音频文件（当前占用 $mb MB）。',
          affectedItems: [
            '图书 ${stats.cachedBookChapters} 章 · 漫画 ${stats.cachedComicChapters} 话 · 视频 ${stats.cachedVideoEpisodes} 集 · 音频 ${stats.cachedAudioTracks} 首',
          ],
        );

      case 'batch_scrape_videos':
        final onlyUnscraped = args['onlyUnscraped'] as bool? ?? true;
        final uuids = _stringList(args['mediaItemUuids']);
        return AiPendingConfirmation(
          toolCall: call,
          title: '批量刮削影视元数据',
          description: uuids.isNotEmpty
              ? '将从 TMDB / Bangumi 批量匹配并覆写指定的 ${uuids.length} 部影视元数据。'
              : (onlyUnscraped
                  ? '将从 TMDB / Bangumi 为所有未刮削的影视作品批量拉取简介与海报。'
                  : '将重新刮削影视库中全部作品的元数据。'),
        );

      default:
        return AiPendingConfirmation(
          toolCall: call,
          title: call.name,
          description: call.argumentsJson,
        );
    }
  }

  /// Executes [call] against real MediaNook repositories/controllers.
  static Future<AiToolExecResult> execute(Ref ref, AiToolCall call) async {
    final args = call.parsedArguments;
    try {
      switch (call.name) {
        case 'get_active_context':
          return _execGetActiveContext(ref);
        case 'search_local_library':
          return await _execSearchLocalLibrary(ref, args);
        case 'get_item_detail':
          return await _execGetItemDetail(ref, args);
        case 'get_library_stats':
          return await _execGetLibraryStats(ref, args);
        case 'list_tags_and_smart_views':
          return await _execListTagsAndSmartViews(ref);
        case 'navigate_to_page':
          return _execNavigateToPage(ref, args);
        case 'open_local_item':
          return await _execOpenLocalItem(ref, args);
        case 'open_side_by_side_reading':
          return await _execOpenSideBySide(ref, args);
        case 'control_audio_playback':
          return await _execControlAudio(ref, args);
        case 'control_tts_reading':
          return await _execControlTts(ref, args);
        case 'update_app_settings':
          return await _execUpdateSettings(ref, args);
        case 'update_item_organization':
          return await _execUpdateItemOrganization(ref, args);
        case 'create_smart_view':
          return await _execCreateSmartView(ref, args);
        case 'create_collection':
          return await _execCreateCollection(ref, args);
        case 'add_bookmark':
          return await _execAddBookmark(ref, args);
        case 'set_annual_ai_commentary':
          return _execSetAnnualCommentary(ref, args);
        case 'search_online_sources':
          return await _execSearchOnlineSources(ref, args);
        case 'get_online_work_chapters':
          return await _execGetOnlineChapters(ref, args);
        case 'toggle_online_favorite':
          return await _execToggleOnlineFavorite(ref, args);
        case 'cache_online_chapters':
          return await _execCacheOnlineChapters(ref, args);
        case 'trigger_library_scan':
          return await _execTriggerScan(ref, args);
        case 'trigger_webdav_sync':
          return await _execTriggerWebDavSync(ref);
        case 'batch_update_items':
          return await _execBatchUpdateItems(ref, args);
        case 'exclude_item_from_index':
          return await _execExcludeItem(ref, args);
        case 'delete_tag_or_smart_view':
          return await _execDeleteTagOrSmartView(ref, args);
        case 'clear_offline_cache':
          return await _execClearOfflineCache(ref);
        case 'batch_scrape_videos':
          return await _execBatchScrapeVideos(ref, args);
        default:
          return (
            ok: false,
            summary: '未知工具: ${call.name}',
            data: {'error': 'Unknown tool: ${call.name}'},
          );
      }
    } catch (e) {
      return (
        ok: false,
        summary: '${call.name} 执行失败',
        data: {'error': e.toString()},
      );
    }
  }

  static AiToolExecResult _execGetActiveContext(Ref ref) {
    final ctx = ref.read(aiActiveContextProvider);
    final audio = ref.read(audioPlaybackProvider);
    final tts = ref.read(ttsPlaybackProvider);
    final data = <String, dynamic>{
      ...ctx.toPromptMap(),
      'audioPlayer': {
        'hasActiveTrack': audio.hasActiveTrack,
        'isPlaying': audio.isPlaying,
        'currentTrackTitle': audio.currentTrack?.title,
        'volume': audio.volume,
        'playbackRate': audio.playbackRate,
      },
      'bookTts': {
        'isPlaying': tts.playing,
        'chapterTitle': tts.chapterTitle,
        'rate': tts.rate,
      },
    };
    return (ok: true, summary: '已读取当前界面与阅读/播放上下文', data: data);
  }

  static Future<AiToolExecResult> _execSearchLocalLibrary(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final items =
        await ref.read(mediaLibraryRepositoryProvider).getAllActiveItems();
    final query = (args['query'] as String?)?.trim().toLowerCase() ?? '';
    final typeRaw = (args['mediaType'] as String?)?.trim();
    final filterType =
        (typeRaw != null && typeRaw.isNotEmpty) ? MediaType.fromValue(typeRaw) : null;
    final statusRaw = (args['shelfStatus'] as String?)?.trim();
    final filterStatus = (statusRaw != null && statusRaw.isNotEmpty)
        ? ShelfStatus.fromValue(statusRaw)
        : null;
    final tagFilter = (args['tag'] as String?)?.trim().toLowerCase() ?? '';
    final minRating = (args['minRating'] as num?)?.toInt() ?? 0;
    final audioCatRaw = (args['audioCategory'] as String?)?.trim();
    final filterAudioCat = (audioCatRaw != null && audioCatRaw.isNotEmpty)
        ? AudioCategory.fromValue(audioCatRaw)
        : null;
    final authorFilter =
        (args['author'] as String?)?.trim().toLowerCase() ?? '';
    final limit = ((args['limit'] as num?)?.toInt() ?? 20).clamp(1, 40);

    final matched = <MediaItemWithProgress>[];
    for (final entry in items) {
      final item = entry.item;
      if (filterType != null && item.mediaType != filterType) continue;
      if (filterStatus != null &&
          resolveEffectiveShelfStatus(entry) != filterStatus) {
        continue;
      }
      if (tagFilter.isNotEmpty &&
          !item.tags.any((t) => t.toLowerCase() == tagFilter)) {
        continue;
      }
      if (minRating > 0 && item.userRating < minRating) continue;
      if (filterAudioCat != null &&
          item.mediaType == MediaType.audio &&
          resolveEffectiveAudioCategory(item) != filterAudioCat) {
        continue;
      }
      if (authorFilter.isNotEmpty &&
          !(item.author ?? '').toLowerCase().contains(authorFilter)) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = [
          item.title,
          item.originalTitle ?? '',
          item.author ?? '',
          item.summary ?? '',
          item.tags.join(' '),
          item.relativePath,
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) continue;
      }
      matched.add(entry);
    }

    final limited = matched.take(limit).toList(growable: false);
    return (
      ok: true,
      summary: '本地媒体库命中 ${matched.length} 部作品',
      data: {
        'totalMatched': matched.length,
        'items': [
          for (final e in limited)
            {
              'uuid': e.item.uuid,
              'title': e.item.title,
              'mediaType': e.item.mediaType.value,
              'subType': e.item.subType.value,
              if (e.item.author != null) 'author': e.item.author,
              if (e.item.year != null) 'year': e.item.year,
              'shelfStatus': resolveEffectiveShelfStatus(e).value,
              'userRating': e.item.userRating,
              'tags': e.item.tags,
              if (e.item.mediaType == MediaType.audio)
                'audioCategory': resolveEffectiveAudioCategory(e.item).value,
              'progressPercent':
                  ((e.progress?.progressRatio ?? 0.0) * 100).round(),
            },
        ],
      },
    );
  }

  static Future<AiToolExecResult> _execGetItemDetail(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
    if (uuid.isEmpty) {
      return (ok: false, summary: '缺少作品 UUID', data: {'error': 'mediaItemUuid required'});
    }
    final repo = ref.read(mediaLibraryRepositoryProvider);
    final entry = await repo.getItemByUuid(uuid);
    if (entry == null) {
      return (ok: false, summary: '未找到指定作品', data: {'error': 'Item not found'});
    }
    final chapters = await repo.getChaptersForItem(uuid);
    final bookmarks = await ref.read(bookmarkRepositoryProvider).getBookmarks(uuid);
    final item = entry.item;
    return (
      ok: true,
      summary: '已获取「${item.title}」详情',
      data: {
        'uuid': item.uuid,
        'title': item.title,
        'mediaType': item.mediaType.value,
        'subType': item.subType.value,
        'author': item.author,
        'summary': item.summary,
        'year': item.year,
        'shelfStatus': resolveEffectiveShelfStatus(entry).value,
        'userRating': item.userRating,
        'tags': item.tags,
        'progressPercent':
            ((entry.progress?.progressRatio ?? 0.0) * 100).round(),
        'chapterCount': chapters.length,
        'chaptersPreview': [
          for (final ch in chapters.take(25))
            {'index': ch.sortIndex + 1, 'title': ch.title},
        ],
        'bookmarks': [
          for (final bm in bookmarks.take(20))
            {'title': bm.title, 'excerpt': bm.excerpt, 'pageIndex': bm.pageIndex},
        ],
      },
    );
  }

  static Future<AiToolExecResult> _execGetLibraryStats(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final rangeStr = (args['range'] as String?) ?? 'year';
    final kind = switch (rangeStr) {
      'last30Days' => AnnualReportRangeKind.last30Days,
      'allTime' => AnnualReportRangeKind.allTime,
      _ => AnnualReportRangeKind.year,
    };
    final year = (args['year'] as num?)?.toInt() ?? DateTime.now().year;
    final summary = await ref.read(
      annualReportProvider(AnnualReportQuery(kind: kind, year: year)).future,
    );
    return (
      ok: true,
      summary: '已汇总统计（${summary.totalWorks} 部作品 / ${summary.totalHours.toStringAsFixed(1)} 小时）',
      data: summary.toSummaryMap(),
    );
  }

  static Future<AiToolExecResult> _execListTagsAndSmartViews(Ref ref) async {
    final orgRepo = ref.read(libraryOrganizationRepositoryProvider);
    final tags = await orgRepo.getTags();
    final views = await orgRepo.getSmartViews();
    final cols = await ref.read(bookCollectionRepositoryProvider).watchCollections().first;
    return (
      ok: true,
      summary: '已获取 ${tags.length} 个标签、${views.length} 个智能视图、${cols.length} 个合集',
      data: {
        'tags': [
          for (final t in tags) {'uuid': t.uuid, 'name': t.name, 'colorHex': t.colorHex},
        ],
        'smartViews': [
          for (final v in views)
            {'uuid': v.uuid, 'name': v.name, 'rule': v.rule.toJson()},
        ],
        'collections': [
          for (final c in cols)
            {
              'uuid': c.collection.uuid,
              'title': c.collection.title,
              'mediaType': c.collection.mediaType.value,
              'count': c.items.length,
            },
        ],
      },
    );
  }

  static AiToolExecResult _execNavigateToPage(
    Ref ref,
    Map<String, dynamic> args,
  ) {
    final page = (args['page'] as String?)?.trim() ?? 'home';
    ref.read(aiUiCommandProvider.notifier).emit(AiNavigatePageCommand(page));
    return (
      ok: true,
      summary: '已切换至页面: $page',
      data: {'navigatedTo': page},
    );
  }

  static Future<AiToolExecResult> _execOpenLocalItem(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
    final entry = await ref.read(mediaLibraryRepositoryProvider).getItemByUuid(uuid);
    if (entry == null) {
      return (ok: false, summary: '未找到指定本地作品', data: {'error': 'Item not found'});
    }
    final detached = args['detached'] as bool? ?? false;
    if (detached) {
      final roleStr = (args['role'] as String?)?.trim();
      final role = roleStr == 'player' ||
              entry.item.mediaType == MediaType.video ||
              entry.item.mediaType == MediaType.audio
          ? DetachedWindowRole.player
          : DetachedWindowRole.reader;
      final sideStr = (args['side'] as String?)?.trim();
      final side = switch (sideStr) {
        'left' => DetachedWindowSide.leftHalf,
        'right' => DetachedWindowSide.rightHalf,
        _ => DetachedWindowSide.normal,
      };
      final launched = await ref.read(desktopHostServiceProvider).openDetachedWindow(
            DetachedWindowLaunchSpec(
              role: role,
              itemUuid: entry.item.uuid,
              side: side,
            ),
          );
      return (
        ok: launched,
        summary: launched
            ? '已在独立窗口打开「${entry.item.title}」'
            : '启动独立窗口失败',
        data: {'launched': launched, 'title': entry.item.title},
      );
    }

    ref.read(aiUiCommandProvider.notifier).emit(AiOpenLocalItemCommand(entry));
    return (
      ok: true,
      summary: '已打开「${entry.item.title}」',
      data: {'opened': true, 'title': entry.item.title},
    );
  }

  static Future<AiToolExecResult> _execOpenSideBySide(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final leftUuid = (args['leftUuid'] as String?)?.trim() ?? '';
    final rightUuid = (args['rightUuid'] as String?)?.trim() ?? '';
    if (leftUuid.isEmpty || rightUuid.isEmpty) {
      return (ok: false, summary: '需要左右两部作品 UUID', data: {'error': 'leftUuid and rightUuid required'});
    }
    final host = ref.read(desktopHostServiceProvider);
    final okLeft = await host.openDetachedWindow(
      DetachedWindowLaunchSpec(
        role: DetachedWindowRole.reader,
        itemUuid: leftUuid,
        side: DetachedWindowSide.leftHalf,
      ),
    );
    final okRight = await host.openDetachedWindow(
      DetachedWindowLaunchSpec(
        role: DetachedWindowRole.reader,
        itemUuid: rightUuid,
        side: DetachedWindowSide.rightHalf,
      ),
    );
    return (
      ok: okLeft && okRight,
      summary: (okLeft && okRight) ? '已启动双窗口左右对照阅读' : '双窗口启动部分失败',
      data: {'leftOpened': okLeft, 'rightOpened': okRight},
    );
  }

  static Future<AiToolExecResult> _execControlAudio(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final action = (args['action'] as String?)?.trim() ?? '';
    final ctrl = ref.read(audioPlaybackProvider.notifier);
    switch (action) {
      case 'play':
        await ctrl.play();
        return (ok: true, summary: '已恢复音频播放', data: {'action': 'play'});
      case 'pause':
        await ctrl.pause();
        return (ok: true, summary: '已暂停音频播放', data: {'action': 'pause'});
      case 'toggle':
        await ctrl.togglePlayPause();
        return (ok: true, summary: '已切换音频播放状态', data: {'action': 'toggle'});
      case 'next':
        await ctrl.nextTrack();
        return (ok: true, summary: '已切至下一首', data: {'action': 'next'});
      case 'previous':
        await ctrl.previousTrack();
        return (ok: true, summary: '已切至上一首', data: {'action': 'previous'});
      case 'stop':
        await ctrl.stopAndClear();
        return (ok: true, summary: '已停止音频播放', data: {'action': 'stop'});
      case 'set_volume':
        final v = ((args['value'] as num?)?.toDouble() ?? 80.0).clamp(0.0, 100.0);
        await ctrl.setVolume(v);
        return (ok: true, summary: '音量已设为 ${v.round()}%', data: {'volume': v});
      case 'set_rate':
        final r = ((args['value'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0);
        await ctrl.setPlaybackRate(r);
        return (ok: true, summary: '播放倍速已设为 ${r.toStringAsFixed(2)}x', data: {'rate': r});
      case 'set_sleep_timer':
        final mins = ((args['value'] as num?)?.toInt() ?? 30).clamp(0, 240);
        ctrl.setSleepTimer(mins > 0 ? Duration(minutes: mins) : null);
        return (
          ok: true,
          summary: mins > 0 ? '已设置 $mins 分钟睡眠定时' : '已取消睡眠定时',
          data: {'sleepMinutes': mins},
        );
      case 'play_item':
        final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
        final entry = await ref.read(mediaLibraryRepositoryProvider).getItemByUuid(uuid);
        if (entry == null) {
          return (ok: false, summary: '未找到指定音频作品', data: {'error': 'Audio item not found'});
        }
        await ctrl.playItem(entry);
        return (
          ok: true,
          summary: '开始播放「${entry.item.title}」',
          data: {'playing': entry.item.title},
        );
      default:
        return (ok: false, summary: '不支持的音频指令', data: {'error': 'Unsupported action: $action'});
    }
  }

  static Future<AiToolExecResult> _execControlTts(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final action = (args['action'] as String?)?.trim() ?? '';
    final ctrl = ref.read(ttsPlaybackProvider.notifier);
    switch (action) {
      case 'play':
        await ctrl.play();
        return (ok: true, summary: '已继续朗读', data: {'action': 'play'});
      case 'pause':
        await ctrl.pause();
        return (ok: true, summary: '已暂停朗读', data: {'action': 'pause'});
      case 'toggle':
        await ctrl.toggle();
        return (ok: true, summary: '已切换朗读状态', data: {'action': 'toggle'});
      case 'stop':
        await ctrl.stop();
        return (ok: true, summary: '已停止朗读', data: {'action': 'stop'});
      case 'set_rate':
        final r = ((args['value'] as num?)?.toDouble() ?? 1.0).clamp(0.75, 2.0);
        await ctrl.setRate(r);
        return (ok: true, summary: '朗读语速已设为 ${r.toStringAsFixed(2)}x', data: {'rate': r});
      case 'set_sleep_timer':
        final mins = ((args['value'] as num?)?.toInt() ?? 15).clamp(0, 180);
        ctrl.setSleep(mins);
        return (ok: true, summary: '朗读定时已设为 $mins 分钟', data: {'minutes': mins});
      default:
        return (ok: false, summary: '不支持的朗读指令', data: {'error': 'Unsupported TTS action'});
    }
  }

  static Future<AiToolExecResult> _execUpdateSettings(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final notifier = ref.read(appSettingsProvider.notifier);
    final current =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final applied = <String>[];

    if (args['theme'] is String) {
      await notifier.setTheme(AppThemePreference.fromValue(args['theme'] as String));
      applied.add('主题=${args['theme']}');
    }
    if (args['locale'] is String) {
      await notifier.setLocale(AppLocalePreference.fromValue(args['locale'] as String));
      applied.add('语言=${args['locale']}');
    }
    if (args['windowCloseBehavior'] is String) {
      await notifier.setWindowCloseBehavior(
        WindowCloseBehavior.fromValue(args['windowCloseBehavior'] as String),
      );
      applied.add('关闭行为=${args['windowCloseBehavior']}');
    }

    var reflow = current.reflowSettings;
    var reflowChanged = false;
    if (args['reflowFontSize'] is num) {
      reflow = reflow.copyWith(
        fontSize: (args['reflowFontSize'] as num).toDouble().clamp(12.0, 36.0),
      );
      reflowChanged = true;
      applied.add('字号=${reflow.fontSize.toStringAsFixed(0)}');
    }
    if (args['reflowLineHeight'] is num) {
      reflow = reflow.copyWith(
        lineHeight:
            (args['reflowLineHeight'] as num).toDouble().clamp(1.2, 2.6),
      );
      reflowChanged = true;
      applied.add('行高=${reflow.lineHeight.toStringAsFixed(1)}');
    }
    if (args['reflowTheme'] is String) {
      reflow = reflow.selectBuiltInPreset(
        ReaderThemePreset.fromValue(args['reflowTheme'] as String),
      );
      reflowChanged = true;
      applied.add('阅读配色=${args['reflowTheme']}');
    }
    if (args['reflowMode'] is String) {
      reflow = reflow.copyWith(
        mode: BookReflowMode.fromValue(args['reflowMode'] as String),
      );
      reflowChanged = true;
      applied.add('翻页模式=${args['reflowMode']}');
    }
    if (reflowChanged) {
      await notifier.updateReflowSettings(reflow);
    }

    if (args['comicReadingMode'] is String) {
      final comic = current.comicSettings.copyWith(
        readingMode:
            ComicReadingMode.fromValue(args['comicReadingMode'] as String),
      );
      await notifier.updateComicSettings(comic);
      applied.add('漫画模式=${args['comicReadingMode']}');
    }

    return (
      ok: true,
      summary: applied.isEmpty ? '未修改任何设置' : '已更新设置：${applied.join('，')}',
      data: {'applied': applied},
    );
  }

  static Future<AiToolExecResult> _execUpdateItemOrganization(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
    final repo = ref.read(mediaLibraryRepositoryProvider);
    final entry = await repo.getItemByUuid(uuid);
    if (entry == null) {
      return (ok: false, summary: '未找到作品', data: {'error': 'Item not found'});
    }
    final orgRepo = ref.read(libraryOrganizationRepositoryProvider);
    final updates = <String>[];

    if (args['shelfStatus'] is String) {
      final st = ShelfStatus.fromValue(args['shelfStatus'] as String);
      await repo.updateItemShelfStatus(uuid, st);
      updates.add('状态=${st.value}');
    }
    if (args['userRating'] is num) {
      final r = (args['userRating'] as num).toInt().clamp(0, 5);
      await repo.updateItemUserRating(uuid, r);
      updates.add('评分=$r★');
    }
    if (args['audioCategory'] is String) {
      final cat = AudioCategory.fromValue(args['audioCategory'] as String);
      await repo.updateItemAudioCategory(uuid, cat);
      updates.add('音频分类=${cat.value}');
    }

    final replaceTags = _stringList(args['replaceTags']);
    final addTags = _stringList(args['addTags']);
    final removeTags = _stringList(args['removeTags']);
    if (replaceTags.isNotEmpty || addTags.isNotEmpty || removeTags.isNotEmpty) {
      var nextTags = replaceTags.isNotEmpty
          ? List<String>.from(replaceTags)
          : List<String>.from(entry.item.tags);
      for (final t in addTags) {
        await orgRepo.upsertTag(name: t);
        if (!nextTags.any((e) => e.toLowerCase() == t.toLowerCase())) {
          nextTags.add(t);
        }
      }
      if (removeTags.isNotEmpty) {
        final removeSet = removeTags.map((e) => e.toLowerCase()).toSet();
        nextTags = nextTags
            .where((t) => !removeSet.contains(t.toLowerCase()))
            .toList();
      }
      await repo.updateItemTags(uuid, nextTags);
      updates.add('标签=${nextTags.join("/")}');
    }

    return (
      ok: true,
      summary: '已整理「${entry.item.title}」：${updates.join('，')}',
      data: {'title': entry.item.title, 'updates': updates},
    );
  }

  static Future<AiToolExecResult> _execCreateSmartView(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final name = (args['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) {
      return (ok: false, summary: '智能视图名称不能为空', data: {'error': 'name required'});
    }
    final typeRaw = (args['mediaType'] as String?)?.trim();
    final mediaType = (typeRaw != null && typeRaw.isNotEmpty)
        ? MediaType.fromValue(typeRaw)
        : null;
    final statuses = _stringList(args['shelfStatuses'])
        .map(ShelfStatus.fromValue)
        .toSet();
    final audioCatRaw = (args['audioCategory'] as String?)?.trim();
    final rule = SmartViewRule(
      mediaType: mediaType,
      shelfStatuses: statuses,
      requiredTags: _stringList(args['requiredTags']),
      authorContains: (args['authorContains'] as String?)?.trim() ?? '',
      seriesOrTitleContains:
          (args['seriesOrTitleContains'] as String?)?.trim() ?? '',
      yearFrom: (args['yearFrom'] as num?)?.toInt(),
      yearTo: (args['yearTo'] as num?)?.toInt(),
      minUserRating: ((args['minUserRating'] as num?)?.toInt() ?? 0).clamp(0, 5),
      audioCategory: (audioCatRaw != null && audioCatRaw.isNotEmpty)
          ? AudioCategory.fromValue(audioCatRaw)
          : null,
    );
    final created = await ref
        .read(libraryOrganizationRepositoryProvider)
        .upsertSmartView(
          name: name,
          rule: rule,
          mediaType: mediaType,
          colorHex: (args['colorHex'] as String?)?.trim().isNotEmpty == true
              ? (args['colorHex'] as String).trim()
              : '#3B82F6',
        );
    return (
      ok: true,
      summary: '已创建智能视图「${created.name}」',
      data: {'uuid': created.uuid, 'name': created.name},
    );
  }

  static Future<AiToolExecResult> _execCreateCollection(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    final uuids = _stringList(args['mediaItemUuids']);
    if (title.isEmpty) {
      return (ok: false, summary: '合集名称不能为空', data: {'error': 'title required'});
    }
    final typeRaw = (args['mediaType'] as String?)?.trim();
    final col = await ref.read(bookCollectionRepositoryProvider).createCollection(
          title: title,
          mediaItemUuids: uuids,
          mediaType: (typeRaw != null && typeRaw.isNotEmpty)
              ? MediaType.fromValue(typeRaw)
              : null,
        );
    return (
      ok: true,
      summary: '已创建合集「${col.title}」（${uuids.length} 部作品）',
      data: {'uuid': col.uuid, 'title': col.title},
    );
  }

  static Future<AiToolExecResult> _execAddBookmark(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
    final title = (args['title'] as String?)?.trim() ?? '';
    if (uuid.isEmpty || title.isEmpty) {
      return (ok: false, summary: '缺少作品 UUID 或书签标题', data: {'error': 'mediaItemUuid and title required'});
    }
    final bm = await ref.read(bookmarkRepositoryProvider).addBookmark(
          mediaItemUuid: uuid,
          title: title,
          excerpt: (args['excerpt'] as String?)?.trim() ?? '',
          pageIndex: ((args['pageIndex'] as num?)?.toInt() ?? 0).clamp(0, 999999),
        );
    return (
      ok: true,
      summary: '已添加书签「${bm.title}」',
      data: {'uuid': bm.uuid, 'title': bm.title},
    );
  }

  static AiToolExecResult _execSetAnnualCommentary(
    Ref ref,
    Map<String, dynamic> args,
  ) {
    final text = (args['commentary'] as String?)?.trim() ?? '';
    ref.read(aiAnnualCommentaryProvider.notifier).setCommentary(text);
    return (
      ok: true,
      summary: '已写入年度报告 AI 评语',
      data: {'length': text.length},
    );
  }

  static Future<AiToolExecResult> _execSearchOnlineSources(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final query = (args['query'] as String?)?.trim() ?? '';
    if (query.isEmpty) {
      return (ok: false, summary: '搜索关键词不能为空', data: {'error': 'query required'});
    }
    final typeRaw = (args['mediaType'] as String?)?.trim();
    final filterType = (typeRaw != null && typeRaw.isNotEmpty)
        ? MediaType.fromValue(typeRaw)
        : null;
    final maxSources = ((args['maxSources'] as num?)?.toInt() ?? 4).clamp(1, 8);
    final sources = await ref
        .read(onlineSourceRepositoryProvider)
        .getActiveSources(mediaType: filterType);
    final enabled = sources.where((s) => s.enabled).take(maxSources).toList();
    if (enabled.isEmpty) {
      return (ok: false, summary: '未找到已启用的在线源', data: {'error': 'No enabled online sources'});
    }
    final svc = ref.read(onlineSourceServiceProvider);
    final proxy = ref.read(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy;
    final hits = <Map<String, dynamic>>[];
    for (final src in enabled) {
      try {
        final results = await svc.search(
          source: src,
          query: query,
          httpProxy: proxy,
        );
        for (final r in results.take(5)) {
          hits.add({
            'sourceUuid': src.uuid,
            'sourceName': src.name,
            'mediaType': r.mediaType.value,
            'title': r.title,
            'author': r.author,
            'detailUrl': r.detailUrl,
            'latestChapter': r.latestChapter,
          });
        }
      } catch (_) {}
    }
    return (
      ok: true,
      summary: '在线源搜索「$query」返回 ${hits.length} 条结果',
      data: {'count': hits.length, 'results': hits.take(20).toList()},
    );
  }

  static Future<AiToolExecResult> _execGetOnlineChapters(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final sourceUuid = (args['sourceUuid'] as String?)?.trim() ?? '';
    final detailUrl = (args['detailUrl'] as String?)?.trim() ?? '';
    final title = (args['title'] as String?)?.trim() ?? detailUrl;
    final source =
        await ref.read(onlineSourceRepositoryProvider).getByUuid(sourceUuid);
    if (source == null) {
      return (ok: false, summary: '未找到指定在线源', data: {'error': 'Online source not found'});
    }
    final proxy = ref.read(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy;
    final detail = await ref.read(onlineSourceServiceProvider).fetchDetailAndToc(
          source: source,
          item: OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: source.mediaType,
            title: title,
            detailUrl: detailUrl,
          ),
          httpProxy: proxy,
        );
    return (
      ok: true,
      summary: '「${detail.title}」共 ${detail.chapters.length} 章节/剧集',
      data: {
        'title': detail.title,
        'author': detail.author,
        'mediaType': source.mediaType.value,
        'totalChapters': detail.chapters.length,
        'chapters': [
          for (var i = 0; i < detail.chapters.length && i < 60; i++)
            {'index': i + 1, 'title': detail.chapters[i].title},
        ],
      },
    );
  }

  static Future<AiToolExecResult> _execToggleOnlineFavorite(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final sourceUuid = (args['sourceUuid'] as String?)?.trim() ?? '';
    final detailUrl = (args['detailUrl'] as String?)?.trim() ?? '';
    final title = (args['title'] as String?)?.trim() ?? '';
    final mediaType = MediaType.fromValue(
      (args['mediaType'] as String?)?.trim() ?? 'book',
    );
    final isNowFav = await ref.read(onlineFavoriteRepositoryProvider).toggleFavorite(
          OnlineFavorite(
            sourceUuid: sourceUuid,
            workKey: detailUrl,
            mediaType: mediaType,
            title: title,
            author: args['author'] as String?,
            coverUrl: args['coverUrl'] as String?,
          ),
        );
    return (
      ok: true,
      summary: isNowFav ? '已收藏在线作品「$title」' : '已取消收藏「$title」',
      data: {'isFavorite': isNowFav, 'title': title},
    );
  }

  static Future<AiToolExecResult> _execCacheOnlineChapters(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final sourceUuid = (args['sourceUuid'] as String?)?.trim() ?? '';
    final detailUrl = (args['detailUrl'] as String?)?.trim() ?? '';
    final title = (args['title'] as String?)?.trim() ?? detailUrl;
    final source =
        await ref.read(onlineSourceRepositoryProvider).getByUuid(sourceUuid);
    if (source == null) {
      return (ok: false, summary: '未找到指定在线源', data: {'error': 'Online source not found'});
    }
    final proxy = ref.read(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy;
    final detail = await ref.read(onlineSourceServiceProvider).fetchDetailAndToc(
          source: source,
          item: OnlineSearchResult(
            sourceUuid: source.uuid,
            sourceName: source.name,
            mediaType: source.mediaType,
            title: title,
            detailUrl: detailUrl,
          ),
          httpProxy: proxy,
        );
    if (detail.chapters.isEmpty) {
      return (ok: false, summary: '该作品没有可缓存的章节', data: {'error': 'No chapters'});
    }

    final indices = <int>{};
    final rawIndices = args['chapterIndices'];
    if (rawIndices is List) {
      for (final n in rawIndices) {
        if (n is num) {
          final i = n.toInt() - 1;
          if (i >= 0 && i < detail.chapters.length) indices.add(i);
        }
      }
    }
    final start = (args['startChapter'] as num?)?.toInt();
    final end = (args['endChapter'] as num?)?.toInt();
    if (start != null) {
      final lo = (start - 1).clamp(0, detail.chapters.length - 1);
      final hi = ((end ?? start) - 1).clamp(lo, detail.chapters.length - 1);
      for (var i = lo; i <= hi; i++) {
        indices.add(i);
      }
    }
    if (indices.isEmpty) {
      indices.add(0);
    }
    final ordered = indices.toList()..sort();
    final targets = [for (final i in ordered) detail.chapters[i]];

    final res = await ref
        .read(onlineOfflineDownloadProvider.notifier)
        .downloadChapters(detail: detail, chapters: targets, httpProxy: proxy);

    return (
      ok: res.failedCount == 0 || res.completedCount > 0,
      summary:
          '已缓存「${detail.title}」${res.completedCount}/${res.totalCount} 节（失败 ${res.failedCount}）',
      data: {
        'completed': res.completedCount,
        'failed': res.failedCount,
        'total': res.totalCount,
      },
    );
  }

  static Future<AiToolExecResult> _execTriggerScan(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final typeRaw = (args['mediaType'] as String?)?.trim();
    final filterType = (typeRaw != null && typeRaw.isNotEmpty)
        ? MediaType.fromValue(typeRaw)
        : null;
    final res = await ref
        .read(scanControllerProvider.notifier)
        .scanAll(filterType: filterType);
    if (res == null) {
      return (ok: false, summary: '扫描正在进行或未执行', data: {'error': 'Scan busy or failed'});
    }
    return (
      ok: true,
      summary: '扫描完成：新增 ${res.added}，更新 ${res.updated}，移除 ${res.removed}',
      data: {
        'added': res.added,
        'updated': res.updated,
        'removed': res.removed,
      },
    );
  }

  static Future<AiToolExecResult> _execTriggerWebDavSync(Ref ref) async {
    final settings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final wd = settings.webDavSyncSettings;
    if (!wd.isConfigured) {
      return (ok: false, summary: '尚未配置 WebDAV 同步服务器', data: {'error': 'WebDAV not configured'});
    }
    final res = await ref.read(webDavSyncServiceProvider).syncNow(
          wd,
          httpProxy: settings.videoScraperSettings.httpProxy,
          followSystemProxy: settings.onlineSourceSettings.followSystemProxy,
        );
    return (
      ok: true,
      summary:
          'WebDAV 同步完成（拉取 ${res.appliedFromRemote}，推送 ${res.pushedToRemote}）',
      data: {
        'appliedFromRemote': res.appliedFromRemote,
        'pushedToRemote': res.pushedToRemote,
      },
    );
  }

  static Future<AiToolExecResult> _execBatchUpdateItems(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuids = _stringList(args['mediaItemUuids']);
    if (uuids.isEmpty) {
      return (ok: false, summary: '未提供待批量更新的作品列表', data: {'error': 'mediaItemUuids empty'});
    }
    final repo = ref.read(mediaLibraryRepositoryProvider);
    if (args['shelfStatus'] is String &&
        (args['shelfStatus'] as String).isNotEmpty) {
      await repo.batchUpdateShelfStatus(
        uuids,
        ShelfStatus.fromValue(args['shelfStatus'] as String),
      );
    }
    final addTag = (args['addTag'] as String?)?.trim() ?? '';
    if (addTag.isNotEmpty) {
      await ref.read(libraryOrganizationRepositoryProvider).upsertTag(name: addTag);
      await repo.batchAddTag(uuids, addTag);
    }
    return (
      ok: true,
      summary: '已批量更新 ${uuids.length} 部作品',
      data: {'updatedCount': uuids.length},
    );
  }

  static Future<AiToolExecResult> _execExcludeItem(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final uuid = (args['mediaItemUuid'] as String?)?.trim() ?? '';
    if (uuid.isEmpty) {
      return (ok: false, summary: '缺少作品 UUID', data: {'error': 'mediaItemUuid required'});
    }
    await ref.read(mediaLibraryRepositoryProvider).excludeItemFromIndex(uuid);
    return (
      ok: true,
      summary: '已从索引移除该作品（本地原文件未删除）',
      data: {'excludedUuid': uuid},
    );
  }

  static Future<AiToolExecResult> _execDeleteTagOrSmartView(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final kind = (args['kind'] as String?) ?? 'tag';
    final uuid = (args['uuid'] as String?)?.trim() ?? '';
    if (uuid.isEmpty) {
      return (ok: false, summary: '缺少目标 UUID', data: {'error': 'uuid required'});
    }
    final orgRepo = ref.read(libraryOrganizationRepositoryProvider);
    if (kind == 'tag') {
      await orgRepo.deleteTag(uuid);
      return (ok: true, summary: '已删除标签', data: {'deletedTagUuid': uuid});
    } else {
      await orgRepo.deleteSmartView(uuid);
      return (ok: true, summary: '已删除智能视图', data: {'deletedSmartViewUuid': uuid});
    }
  }

  static Future<AiToolExecResult> _execClearOfflineCache(Ref ref) async {
    await ref.read(onlineOfflineCacheServiceProvider).clearAll();
    return (ok: true, summary: '已清空全部离线缓存', data: {'cleared': true});
  }

  static Future<AiToolExecResult> _execBatchScrapeVideos(
    Ref ref,
    Map<String, dynamic> args,
  ) async {
    final onlyUnscraped = args['onlyUnscraped'] as bool? ?? true;
    final uuids = _stringList(args['mediaItemUuids']).toSet();
    final all = await ref.read(mediaLibraryRepositoryProvider).getAllActiveItems();
    var videos = all.where((e) => e.item.mediaType == MediaType.video).toList();
    if (uuids.isNotEmpty) {
      videos = videos.where((e) => uuids.contains(e.item.uuid)).toList();
    }
    final summary = await ref.read(videoScraperControllerProvider.notifier).scrapeBatch(
          videos,
          onlyUnscraped: onlyUnscraped,
        );
    if (summary == null) {
      return (ok: false, summary: '批量刮削正在运行中', data: {'error': 'Scraper busy'});
    }
    return (
      ok: true,
      summary:
          '批量刮削完成：成功 ${summary.succeeded}/${summary.total}，失败 ${summary.failed}',
      data: {
        'total': summary.total,
        'succeeded': summary.succeeded,
        'failed': summary.failed,
      },
    );
  }

  static List<String> _stringList(dynamic raw) {
    if (raw is! List) return const <String>[];
    return [
      for (final e in raw)
        if (e != null && e.toString().trim().isNotEmpty) e.toString().trim(),
    ];
  }
}
