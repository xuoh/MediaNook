import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/online_offline_cache_service.dart';
import '../../domain/datasources/online_source_service.dart';
import '../../domain/entities/online_source_entities.dart';
import '../providers/app_providers.dart';

/// Session-scoped bounded LRU cache and silent background prefetcher for online
/// book chapters, online comic chapter page lists, and decoded comic page
/// image bytes.
///
/// Features:
/// - **In-flight deduplication**: if the user opens chapter `i + 1` while its
///   background prefetch is still running, both await the same Future instead
///   of issuing a duplicate HTTP request.
/// - **Bounded LRU eviction**: prevents unbounded memory growth across long
///   reading sessions.
/// - **Error isolation**: silent prefetch failures never throw or surface
///   disruptive UI errors, and failed prefetches are never cached so explicit
///   user navigation retries cleanly.
class OnlineChapterPrefetchCache {
  OnlineChapterPrefetchCache({
    required this.service,
    this.diskCache,
    this.maxBookChapters = 24,
    this.maxComicChapters = 12,
    this.maxComicImages = 64,
    this.maxBackgroundImageConcurrency = 2,
  });

  final OnlineSourceService service;
  final OnlineOfflineCacheService? diskCache;
  final int maxBookChapters;
  final int maxComicChapters;
  final int maxComicImages;
  final int maxBackgroundImageConcurrency;

  final LinkedHashMap<String, OnlineBookChapterContent> _bookCache =
      LinkedHashMap<String, OnlineBookChapterContent>();
  final Map<String, Future<OnlineBookChapterContent>> _inFlightBooks = {};

  final LinkedHashMap<String, OnlineComicChapterPages> _comicCache =
      LinkedHashMap<String, OnlineComicChapterPages>();
  final Map<String, Future<OnlineComicChapterPages>> _inFlightComics = {};

  final LinkedHashMap<String, Uint8List> _imageCache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlightImages = {};

  int _activeBgImageFetches = 0;
  final Queue<({String url, Map<String, String> headers, String? httpProxy})>
      _bgImageQueue = Queue();
  final Set<String> _queuedBgImageUrls = <String>{};

  static String chapterKey(String sourceUuid, String chapterUrl) =>
      '$sourceUuid::$chapterUrl';

  int get cachedBookChapterCount => _bookCache.length;
  int get cachedComicChapterCount => _comicCache.length;
  int get cachedComicImageCount => _imageCache.length;

  // ---- Online Book Chapters ----

  OnlineBookChapterContent? peekBookChapter({
    required String sourceUuid,
    required String chapterUrl,
  }) {
    return _bookCache[chapterKey(sourceUuid, chapterUrl)];
  }

  Future<OnlineBookChapterContent> getOrFetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
    bool forceRefresh = false,
  }) async {
    final key = chapterKey(source.uuid, chapter.url);
    if (!forceRefresh) {
      final cached = _bookCache.remove(key);
      if (cached != null) {
        _bookCache[key] = cached; // refresh LRU recency
        return cached;
      }
      final existing = _inFlightBooks[key];
      if (existing != null) return existing;
    } else {
      _bookCache.remove(key);
    }

    final future = () async {
      if (!forceRefresh && diskCache != null) {
        final onDisk = await diskCache!.readBookChapter(
          sourceUuid: source.uuid,
          chapterUrl: chapter.url,
        );
        if (onDisk != null) {
          _putBook(key, onDisk);
          return onDisk;
        }
      }
      if (!source.enabled) throw StateError('Offline chapter unavailable');
      final content = await service.fetchBookChapter(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
      );
      _putBook(key, content);
      return content;
    }().whenComplete(() {
      _inFlightBooks.remove(key);
    });

    _inFlightBooks[key] = future;
    return future;
  }

  /// Silently prefetches [chapter] in the background. Swallows all errors so
  /// network hiccups never disrupt active reading.
  Future<OnlineBookChapterContent?> prefetchBookChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
  }) async {
    final key = chapterKey(source.uuid, chapter.url);
    final cached = _bookCache[key];
    if (cached != null) return cached;
    try {
      return await getOrFetchBookChapter(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
      );
    } catch (_) {
      return null;
    }
  }

  void _putBook(String key, OnlineBookChapterContent value) {
    _bookCache.remove(key);
    _bookCache[key] = value;
    while (_bookCache.length > maxBookChapters) {
      _bookCache.remove(_bookCache.keys.first);
    }
  }

  // ---- Online Comic Chapters & Page Images ----

  OnlineComicChapterPages? peekComicChapter({
    required String sourceUuid,
    required String chapterUrl,
  }) {
    return _comicCache[chapterKey(sourceUuid, chapterUrl)];
  }

  Future<OnlineComicChapterPages> getOrFetchComicChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
    bool forceRefresh = false,
  }) async {
    final key = chapterKey(source.uuid, chapter.url);
    if (!forceRefresh) {
      final cached = _comicCache.remove(key);
      if (cached != null) {
        _comicCache[key] = cached;
        return cached;
      }
      final existing = _inFlightComics[key];
      if (existing != null) return existing;
    } else {
      _comicCache.remove(key);
    }

    final future = () async {
      if (!forceRefresh && diskCache != null) {
        final onDisk = await diskCache!.readComicChapter(
          sourceUuid: source.uuid,
          chapterUrl: chapter.url,
        );
        if (onDisk != null) {
          _putComic(key, onDisk);
          return onDisk;
        }
      }
      if (!source.enabled) throw StateError('Offline chapter unavailable');
      final pages = await service.fetchComicPages(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
      );
      _putComic(key, pages);
      return pages;
    }().whenComplete(() {
      _inFlightComics.remove(key);
    });

    _inFlightComics[key] = future;
    return future;
  }

  /// Silently prefetches [chapter]'s page list and optionally warms up the
  /// first [warmOpeningImages] image payloads using low-concurrency background
  /// slots so current-chapter pages always keep priority.
  Future<OnlineComicChapterPages?> prefetchComicChapter({
    required OnlineRuleSource source,
    required OnlineChapter chapter,
    String? httpProxy,
    int warmOpeningImages = 3,
  }) async {
    try {
      final pages = await getOrFetchComicChapter(
        source: source,
        chapter: chapter,
        httpProxy: httpProxy,
      );
      if (!source.enabled) return pages;
      final count = warmOpeningImages < pages.imageUrls.length
          ? warmOpeningImages
          : pages.imageUrls.length;
      for (var i = 0; i < count; i++) {
        prefetchComicImageBackground(
          url: pages.imageUrls[i],
          headers: pages.headers,
          httpProxy: httpProxy,
        );
      }
      return pages;
    } catch (_) {
      return null;
    }
  }

  void _putComic(String key, OnlineComicChapterPages value) {
    _comicCache.remove(key);
    _comicCache[key] = value;
    while (_comicCache.length > maxComicChapters) {
      _comicCache.remove(_comicCache.keys.first);
    }
  }

  Uint8List? peekComicImage(String url) => _imageCache[url];

  Future<Uint8List?> getOrFetchComicImage({
    required String url,
    required Map<String, String> headers,
    String? httpProxy,
    bool forceRefresh = false,
    bool offlineOnly = false,
  }) async {
    if (!forceRefresh) {
      final cached = _imageCache.remove(url);
      if (cached != null) {
        _imageCache[url] = cached;
        return cached;
      }
      final existing = _inFlightImages[url];
      if (existing != null) return existing;
    } else {
      _imageCache.remove(url);
    }

    final future = () async {
      if (!forceRefresh && diskCache != null) {
        final onDisk = await diskCache!.readComicImage(url);
        if (onDisk != null && onDisk.isNotEmpty) {
          _putImage(url, onDisk);
          return onDisk;
        }
      }
      if (offlineOnly) return null;
      try {
        final bytes = await service.fetchImageBytes(
          url: url,
          headers: headers,
          httpProxy: httpProxy,
        );
        if (bytes != null && bytes.isNotEmpty) {
          _putImage(url, bytes);
        }
        return bytes;
      } catch (_) {
        return null;
      }
    }().whenComplete(() {
      _inFlightImages.remove(url);
    });

    _inFlightImages[url] = future;
    return future;
  }

  /// Schedules a low-priority background image warm-up with bounded concurrency.
  void prefetchComicImageBackground({
    required String url,
    required Map<String, String> headers,
    String? httpProxy,
  }) {
    if (_imageCache.containsKey(url) ||
        _inFlightImages.containsKey(url) ||
        _queuedBgImageUrls.contains(url)) {
      return;
    }
    _queuedBgImageUrls.add(url);
    _bgImageQueue.add((url: url, headers: headers, httpProxy: httpProxy));
    _pumpBgImageQueue();
  }

  void _pumpBgImageQueue() {
    while (_activeBgImageFetches < maxBackgroundImageConcurrency &&
        _bgImageQueue.isNotEmpty) {
      final job = _bgImageQueue.removeFirst();
      _queuedBgImageUrls.remove(job.url);
      if (_imageCache.containsKey(job.url) ||
          _inFlightImages.containsKey(job.url)) {
        continue;
      }
      _activeBgImageFetches++;
      unawaited(
        getOrFetchComicImage(
          url: job.url,
          headers: job.headers,
          httpProxy: job.httpProxy,
        ).whenComplete(() {
          _activeBgImageFetches--;
          _pumpBgImageQueue();
        }),
      );
    }
  }

  void _putImage(String url, Uint8List bytes) {
    _imageCache.remove(url);
    _imageCache[url] = bytes;
    while (_imageCache.length > maxComicImages) {
      _imageCache.remove(_imageCache.keys.first);
    }
  }

  void invalidateSource(String sourceUuid) {
    final prefix = '$sourceUuid::';
    _bookCache.removeWhere((k, _) => k.startsWith(prefix));
    _comicCache.removeWhere((k, _) => k.startsWith(prefix));
  }

  void seedBookChapter(
    String sourceUuid,
    String chapterUrl,
    OnlineBookChapterContent content,
  ) {
    _putBook(chapterKey(sourceUuid, chapterUrl), content);
  }

  void seedComicChapter(
    String sourceUuid,
    String chapterUrl,
    OnlineComicChapterPages pages,
  ) {
    _putComic(chapterKey(sourceUuid, chapterUrl), pages);
  }

  void clear() {
    _bookCache.clear();
    _inFlightBooks.clear();
    _comicCache.clear();
    _inFlightComics.clear();
    _imageCache.clear();
    _inFlightImages.clear();
    _bgImageQueue.clear();
    _queuedBgImageUrls.clear();
  }
}

final onlineChapterCacheProvider = Provider<OnlineChapterPrefetchCache>((ref) {
  final service = ref.watch(onlineSourceServiceProvider);
  OnlineOfflineCacheService? diskCache;
  try {
    diskCache = ref.watch(onlineOfflineCacheServiceProvider);
  } catch (_) {}
  final cache = OnlineChapterPrefetchCache(
    service: service,
    diskCache: diskCache,
  );
  ref.onDispose(cache.clear);
  return cache;
});
