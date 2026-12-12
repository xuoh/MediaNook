import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/datasources/local/local_audio_metadata_service.dart';
import '../../data/datasources/local/local_media_file_source.dart';
import '../../data/datasources/local/local_media_source_watcher.dart';
import '../../data/datasources/local/media_kit_speech_output.dart';
import '../../data/datasources/local/windows_audio_recorder.dart';
import '../../data/datasources/local/windows_book_speech.dart';
import '../../data/datasources/local/windows_file_export_service.dart';
import '../../data/datasources/local/windows_folder_drop_service.dart';
import '../../data/datasources/local/windows_player_launcher.dart';
import '../../data/datasources/local/windows_shell_thumbnail.dart';
import '../../data/datasources/local/windows_system_media_control_service.dart';
import '../../data/storage/book_speech_store.dart';
import '../../data/storage/local_online_offline_cache.dart';
import '../../data/storage/storage_path_resolver.dart';
import '../../data/datasources/remote/danmaku_client.dart';
import '../../data/datasources/remote/http_ai_chat_client.dart';
import '../../data/datasources/remote/http_book_speech.dart';
import '../../data/datasources/remote/local_hls_proxy_server.dart';
import '../../data/datasources/remote/online_source_client.dart';
import '../../data/datasources/remote/subtitle_client.dart';
import '../../data/datasources/remote/video_scraper_client.dart';
import '../../data/datasources/remote/webdav_sync_client.dart';
import '../../data/repositories/continue_history.dart';
import '../../data/repositories/drift_repositories.dart';
import '../../data/repositories/media_preferences.dart';
import '../../data/scanner/media_library_scanner.dart';
import '../../data/scanner/video_grouping.dart';
import '../../domain/datasources/ai_assistant_service.dart';
import '../../domain/datasources/audio_metadata_service.dart';
import '../../domain/datasources/book_speech.dart';
import '../../domain/datasources/desktop_host_service.dart';
import '../../domain/datasources/folder_drop_service.dart';
import '../../domain/datasources/hls_stream_proxy_service.dart';
import '../../domain/datasources/media_file_source.dart';
import '../../domain/datasources/media_source_watcher.dart';
import '../../domain/datasources/online_offline_cache_service.dart';
import '../../domain/datasources/online_source_service.dart';
import '../../domain/datasources/platform_services.dart';
import '../../domain/datasources/system_media_control_service.dart';
import '../../domain/datasources/video_enhancements_service.dart';
import '../../domain/datasources/video_scraper_service.dart';
import '../../domain/datasources/webdav_sync_service.dart';
import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/video_grouping_change.dart';
import '../../domain/entities/online_reading_progress.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reader_settings.dart';
import '../../domain/repositories/repositories.dart';

// ---- Bootstrap-overridden infrastructure providers ----

final storageModeServiceProvider = Provider<StorageModeService>(
  (ref) => throw UnimplementedError('storageModeServiceProvider must be overridden'),
);

final coverStorageProvider = Provider<CoverStorageService>(
  (ref) => throw UnimplementedError('coverStorageProvider must be overridden'),
);

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('appDatabaseProvider must be overridden'),
);

final desktopHostServiceProvider = Provider<DesktopHostService>((ref) {
  final svc = NoopDesktopHostService();
  ref.onDispose(svc.dispose);
  return svc;
});

// ---- Datasources ----

final mediaFileSourceProvider = Provider<MediaFileSource>(
  (ref) => const LocalMediaFileSource(),
);

final videoThumbnailExtractorProvider = Provider<VideoThumbnailExtractor>(
  (ref) => const WindowsShellThumbnailExtractor(),
);

final externalPlayerLauncherProvider = Provider<ExternalPlayerLauncher>(
  (ref) => const WindowsExternalPlayerLauncher(),
);

final videoScraperServiceProvider = Provider<VideoScraperService>((ref) {
  final follow = ref.watch(
    appSettingsProvider.select(
      (s) => s.asData?.value.onlineSourceSettings.followSystemProxy ?? true,
    ),
  );
  return DualSourceVideoScraperClient(followSystemProxy: follow);
});

final danmakuServiceProvider = Provider<DanmakuService>((ref) {
  final follow = ref.watch(
    appSettingsProvider.select(
      (s) => s.asData?.value.onlineSourceSettings.followSystemProxy ?? true,
    ),
  );
  return HttpDanmakuClient(followSystemProxy: follow);
});

final subtitleServiceProvider = Provider<SubtitleService>((ref) {
  final follow = ref.watch(
    appSettingsProvider.select(
      (s) => s.asData?.value.onlineSourceSettings.followSystemProxy ?? true,
    ),
  );
  return LocalAndOnlineSubtitleClient(followSystemProxy: follow);
});

final mediaSourceWatcherProvider = Provider<MediaSourceWatcher>((ref) {
  final watcher = LocalMediaSourceWatcher();
  ref.onDispose(() {
    watcher.dispose();
  });
  return watcher;
});

final folderDropServiceProvider = Provider<FolderDropService>((ref) {
  final svc = WindowsFolderDropService();
  ref.onDispose(() {
    svc.dispose();
  });
  return svc;
});

final systemMediaControlServiceProvider = Provider<SystemMediaControlService>(
  (ref) {
    final svc = WindowsSystemMediaControlService(
      resolveCoverPath: (cacheKey) {
        try {
          final storage = ref.read(coverStorageProvider);
          if (storage is StoragePathResolver) {
            return storage.resolveExistingCoverFilePath(cacheKey);
          }
        } catch (_) {}
        return null;
      },
    );
    ref.onDispose(() {
      svc.dispose();
    });
    return svc;
  },
);

// ---- Book Speech (TTS) infrastructure ----

final speechStoreProvider = Provider<BookSpeechStoreContract>(
  (ref) => BookSpeechStore(ref.watch(appDatabaseProvider)),
);

final systemSpeechProvider = Provider<BookSpeechBackend>((ref) {
  final backend = WindowsBookSpeech();
  ref.onDispose(backend.dispose);
  return backend;
});

final httpSpeechProvider = Provider<BookSpeechBackend>(
  (ref) => HttpBookSpeech(
    ref.watch(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy,
  ),
);

final remoteSpeechDiscoveryProvider = Provider<RemoteSpeechDiscoveryService>(
  (ref) => HttpBookSpeech(
    ref.watch(appSettingsProvider).asData?.value.videoScraperSettings.httpProxy,
  ),
);

final speechOutputProvider = Provider<BookSpeechOutput Function()>(
  (ref) => MediaKitSpeechOutput.new,
);

final desktopFileExportServiceProvider = Provider<DesktopFileExportService>(
  (ref) => WindowsFileExportService(
    fallbackDataDir:
        ref.watch(storageModeServiceProvider).currentDataDirectoryPath,
  ),
);

final onlineOfflineCacheServiceProvider = Provider<OnlineOfflineCacheService>(
  (ref) => LocalOnlineOfflineCache(
    dataDirectoryPath:
        ref.watch(storageModeServiceProvider).currentDataDirectoryPath,
  ),
);

final webDavSyncServiceProvider = Provider<WebDavSyncService>(
  (ref) => HttpWebDavSyncClient(db: ref.watch(appDatabaseProvider)),
);

// ---- V5.0 AI Assistant & Voice (ASR) infrastructure ----

final aiChatServiceProvider = Provider<AiChatService>(
  (ref) => const HttpAiChatClient(),
);

final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final recorder = WindowsAudioRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});

// ---- Repositories & Services ----

final mediaPreferencesProvider = Provider(
  (ref) => MediaPreferences(ref.watch(appDatabaseProvider)),
);

final mediaSourceRepositoryProvider = Provider<MediaSourceRepository>(
  (ref) => DriftMediaSourceRepository(ref.watch(appDatabaseProvider)),
);

final mediaLibraryRepositoryProvider = Provider<MediaLibraryRepository>(
  (ref) => DriftMediaLibraryRepository(ref.watch(appDatabaseProvider)),
);

final readingProgressRepositoryProvider = Provider<ReadingProgressRepository>(
  (ref) => DriftReadingProgressRepository(ref.watch(appDatabaseProvider)),
);

final bookmarkRepositoryProvider = Provider<BookmarkRepository>(
  (ref) => DriftBookmarkRepository(ref.watch(appDatabaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(appDatabaseProvider)),
);

final bookCollectionRepositoryProvider = Provider<BookCollectionRepository>(
  (ref) => DriftBookCollectionRepository(ref.watch(appDatabaseProvider)),
);

final onlineSourceRepositoryProvider = Provider<OnlineSourceRepository>(
  (ref) => DriftOnlineSourceRepository(ref.watch(appDatabaseProvider)),
);

final onlineReadingProgressRepositoryProvider =
    Provider<OnlineReadingProgressRepository>(
  (ref) =>
      DriftOnlineReadingProgressRepository(ref.watch(appDatabaseProvider)),
);

final onlineFavoriteRepositoryProvider = Provider<OnlineFavoriteRepository>(
  (ref) => DriftOnlineFavoriteRepository(ref.watch(appDatabaseProvider)),
);

final libraryOrganizationRepositoryProvider =
    Provider<LibraryOrganizationRepository>(
  (ref) => DriftLibraryOrganizationRepository(ref.watch(appDatabaseProvider)),
);

final mediaTagsStreamProvider = StreamProvider<List<MediaTag>>(
  (ref) => ref.watch(libraryOrganizationRepositoryProvider).watchTags(),
);

final readingActivityLogsStreamProvider =
    StreamProvider<List<ReadingActivityEntry>>(
  (ref) => ref.watch(libraryOrganizationRepositoryProvider).watchActivityLogs(),
);

final aiConversationsStreamProvider =
    StreamProvider<List<AiConversationRecord>>(
  (ref) => ref.watch(libraryOrganizationRepositoryProvider).watchAiConversations(),
);

final onlineFavoritesStreamProvider =
    StreamProvider.family<List<OnlineFavorite>, MediaType?>((ref, type) {
  return ref
      .watch(onlineFavoriteRepositoryProvider)
      .watchFavorites(mediaType: type);
});

final onlineRecentHistoryStreamProvider =
    StreamProvider.family<List<OnlineReadingProgress>, MediaType?>(
  (ref, type) {
    return ref
        .watch(onlineReadingProgressRepositoryProvider)
        .watchRecent(mediaType: type, limit: 80);
  },
);

final onlineIsFavoriteStreamProvider =
    StreamProvider.family<bool, ({String sourceUuid, String workKey})>(
  (ref, key) {
    return ref.watch(onlineFavoriteRepositoryProvider).watchIsFavorite(
          sourceUuid: key.sourceUuid,
          workKey: key.workKey,
        );
  },
);

final onlineSourceServiceProvider = Provider<OnlineSourceService>((ref) {
  final cfg = ref.watch(
    appSettingsProvider.select(
      (s) => s.asData?.value.onlineSourceSettings ?? const OnlineSourceSettings(),
    ),
  );
  return HttpOnlineSourceClient(
    enableJsSandbox: cfg.enableJsSandbox,
    allowJsNetwork: cfg.allowJsNetwork,
    followSystemProxy: cfg.followSystemProxy,
    jsTimeout: Duration(milliseconds: cfg.jsTimeoutMs),
  );
});

final hlsStreamProxyServiceProvider = Provider<HlsStreamProxyService>((ref) {
  final srv = LocalHlsProxyServer();
  ref.onDispose(() => unawaited(srv.dispose()));
  return srv;
});

final onlineSourcesStreamProvider =
    StreamProvider.family<List<OnlineRuleSource>, MediaType?>((ref, type) {
  return ref.watch(onlineSourceRepositoryProvider).watchSources(mediaType: type);
});

final continueHistoryProvider = Provider(
  (ref) => ContinueHistory(ref.watch(appDatabaseProvider)),
);

final libraryScanServiceProvider = Provider<LibraryScanService>(
  (ref) => ref.watch(videoScanProvider(null)),
);

final videoGroupingProvider = FutureProvider.autoDispose.family<VideoGrouping, String>(
  (ref, source) => VideoGrouping.load(ref.watch(appDatabaseProvider), source),
);

final videoScanProvider = Provider.autoDispose.family<LibraryScanService, VideoGroupingChange?>(
  (ref, change) => MediaLibraryScanner(
    groupingChange: change,
    db: ref.watch(appDatabaseProvider),
    fileSource: ref.watch(mediaFileSourceProvider),
    coverStorage: ref.watch(coverStorageProvider),
    videoThumbnailExtractor: ref.watch(videoThumbnailExtractorProvider),
    sourceRepository: ref.watch(mediaSourceRepositoryProvider),
  ),
);

// ---- Cover cache invalidation + loading ----

class CoverCacheVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final coverCacheVersionProvider =
    NotifierProvider<CoverCacheVersionNotifier, int>(
  CoverCacheVersionNotifier.new,
);

final coverBytesProvider =
    FutureProvider.family<Uint8List?, String>((ref, cacheKey) async {
  ref.watch(coverCacheVersionProvider);
  final storage = ref.watch(coverStorageProvider);
  return storage.readCoverBytes(cacheKey);
});

final coverCacheSizeBytesProvider = FutureProvider<int>((ref) async {
  ref.watch(coverCacheVersionProvider);
  final storage = ref.watch(coverStorageProvider);
  return storage.getCoverCacheSizeBytes();
});

// ---- App Settings Notifier ----

class AppSettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    return ref.watch(settingsRepositoryProvider).loadSettings();
  }

  Future<void> _update(AppSettings Function(AppSettings current) transform) async {
    final current = state.asData?.value ?? await future;
    final updated = transform(current);
    state = AsyncData(updated);
    await ref.read(settingsRepositoryProvider).saveSettings(updated);
  }

  Future<void> setTheme(AppThemePreference pref) =>
      _update((s) => s.copyWith(themePreference: pref));

  Future<void> cycleTheme() => _update(
    (s) => s.copyWith(
      themePreference: switch (s.themePreference) {
        AppThemePreference.system => AppThemePreference.light,
        AppThemePreference.light => AppThemePreference.dark,
        AppThemePreference.dark => AppThemePreference.system,
      },
    ),
  );

  Future<void> setLocale(AppLocalePreference pref) =>
      _update((s) => s.copyWith(localePreference: pref));

  Future<void> setCustomVideoPlayerPath(String path) =>
      _update((s) => s.copyWith(customVideoPlayerPath: path.trim()));

  Future<void> setWindowCloseBehavior(WindowCloseBehavior behavior) =>
      _update((s) => s.copyWith(windowCloseBehavior: behavior));

  Future<void> setUpdateCheckSource(String source) =>
      _update((s) => s.copyWith(updateCheckSource: source.trim()));

  Future<void> setCoverCacheMaxSizeMb(int maxSizeMb) =>
      _update((s) => s.copyWith(coverCacheMaxSizeMb: maxSizeMb.clamp(0, 102400)));

  Future<void> setSidebarLayout({bool? expanded, double? width}) => _update(
        (s) => s.copyWith(
          sidebarExpanded: expanded ?? s.sidebarExpanded,
          sidebarWidth: width != null ? width.clamp(176.0, 280.0) : s.sidebarWidth,
        ),
      );

  Future<void> setSidebarCollectionsExpanded(bool expanded) => _update(
        (s) => s.copyWith(sidebarCollectionsExpanded: expanded),
      );

  Future<void> setMetadataSyncVersion(int version) =>
      _update((s) => s.copyWith(metadataSyncVersion: version));

  Future<void> updateComicSettings(ComicReaderSettings comicSettings) =>
      _update((s) => s.copyWith(comicSettings: comicSettings));

  Future<void> updateReflowSettings(ReflowReaderSettings reflowSettings) =>
      _update((s) => s.copyWith(reflowSettings: reflowSettings));

  Future<void> updatePdfSettings(PdfReaderSettings pdfSettings) =>
      _update((s) => s.copyWith(pdfSettings: pdfSettings));

  Future<void> updateVideoScraperSettings(
    VideoScraperSettings videoScraperSettings,
  ) =>
      _update((s) => s.copyWith(videoScraperSettings: videoScraperSettings));

  Future<void> updateVideoPlayerSettings(
    VideoPlayerSettings videoPlayerSettings,
  ) =>
      _update((s) => s.copyWith(videoPlayerSettings: videoPlayerSettings));

  Future<void> updateAudioPlayerSettings(
    AudioPlayerSettings audioPlayerSettings,
  ) =>
      _update((s) => s.copyWith(audioPlayerSettings: audioPlayerSettings));

  Future<void> updateOnlineSourceSettings(
    OnlineSourceSettings onlineSourceSettings,
  ) =>
      _update((s) => s.copyWith(onlineSourceSettings: onlineSourceSettings));

  Future<void> updateWebDavSyncSettings(
    WebDavSyncSettings webDavSyncSettings,
  ) =>
      _update((s) => s.copyWith(webDavSyncSettings: webDavSyncSettings));

  Future<void> updateAiAssistantSettings(
    AiAssistantSettings aiAssistantSettings,
  ) =>
      _update((s) => s.copyWith(aiAssistantSettings: aiAssistantSettings));
}

final audioMetadataServiceProvider = Provider<AudioMetadataService>(
  (ref) => const LocalAudioMetadataService(),
);

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);
