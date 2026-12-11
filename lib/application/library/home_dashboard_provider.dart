import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';

class HomeDashboardData {
  const HomeDashboardData({
    required this.bookCount,
    required this.comicCount,
    required this.videoCount,
    this.audioCount = 0,
    required this.recentlyAdded,
    this.allRecentlyAdded,
    required this.recentlyRead,
    required this.allItems,
  });

  final int bookCount;
  final int comicCount;
  final int videoCount;
  final int audioCount;
  final List<MediaItemWithProgress> recentlyAdded;

  /// Full cross-media list sorted newest-added first (falls back to
  /// [recentlyAdded] when constructed without an explicit full list).
  final List<MediaItemWithProgress>? allRecentlyAdded;
  final List<MediaItemWithProgress> recentlyRead;
  final List<MediaItemWithProgress> allItems;

  List<MediaItemWithProgress> get fullRecentlyAdded =>
      allRecentlyAdded ?? recentlyAdded;
}

final _homeBooksStream = StreamProvider<List<MediaItemWithProgress>>(
  (ref) => ref
      .watch(mediaLibraryRepositoryProvider)
      .watchItemsByType(MediaType.book, sortBy: LibrarySortBy.addedDesc),
);

final _homeComicsStream = StreamProvider<List<MediaItemWithProgress>>(
  (ref) => ref
      .watch(mediaLibraryRepositoryProvider)
      .watchItemsByType(MediaType.comic, sortBy: LibrarySortBy.addedDesc),
);

final allLibraryVideosProvider = StreamProvider<List<MediaItemWithProgress>>(
  (ref) => ref
      .watch(mediaLibraryRepositoryProvider)
      .watchItemsByType(MediaType.video, sortBy: LibrarySortBy.addedDesc),
);

final _homeAudiosStream = StreamProvider<List<MediaItemWithProgress>>(
  (ref) => ref
      .watch(mediaLibraryRepositoryProvider)
      .watchItemsByType(MediaType.audio, sortBy: LibrarySortBy.addedDesc),
);

final homeDashboardProvider = Provider<AsyncValue<HomeDashboardData>>((ref) {
  final booksAsync = ref.watch(_homeBooksStream);
  final comicsAsync = ref.watch(_homeComicsStream);
  final videosAsync = ref.watch(allLibraryVideosProvider);
  final audiosAsync = ref.watch(_homeAudiosStream);

  for (final stream in [booksAsync, comicsAsync, videosAsync, audiosAsync]) {
    if (stream.hasError && !stream.hasValue) {
      return AsyncError(stream.error!, stream.stackTrace!);
    }
  }

  if ((booksAsync.isLoading && !booksAsync.hasValue) ||
      (comicsAsync.isLoading && !comicsAsync.hasValue) ||
      (videosAsync.isLoading && !videosAsync.hasValue) ||
      (audiosAsync.isLoading && !audiosAsync.hasValue)) {
    return const AsyncLoading();
  }

  final books = booksAsync.asData?.value ?? const <MediaItemWithProgress>[];
  final comics = comicsAsync.asData?.value ?? const <MediaItemWithProgress>[];
  final videos = videosAsync.asData?.value ?? const <MediaItemWithProgress>[];
  final audios = audiosAsync.asData?.value ?? const <MediaItemWithProgress>[];

  final all = <MediaItemWithProgress>[...books, ...comics, ...videos, ...audios];

  final recentAdded = [...all]
    ..sort((a, b) => b.item.createdAt.compareTo(a.item.createdAt));

  final recentRead = all
      .where((e) => (e.progress?.lastReadAt ?? e.item.lastOpenedAt) != null)
      .toList()
    ..sort((a, b) {
      final ta = a.progress?.lastReadAt ?? a.item.lastOpenedAt!;
      final tb = b.progress?.lastReadAt ?? b.item.lastOpenedAt!;
      return tb.compareTo(ta);
    });

  return AsyncData(
    HomeDashboardData(
      bookCount: books.length,
      comicCount: comics.length,
      videoCount: videos.length,
      audioCount: audios.length,
      recentlyAdded: recentAdded.take(18).toList(),
      allRecentlyAdded: recentAdded,
      recentlyRead: recentRead.take(18).toList(),
      allItems: all,
    ),
  );
});

void retryHomeDashboard(WidgetRef ref) {
  ref.invalidate(_homeBooksStream);
  ref.invalidate(_homeComicsStream);
  ref.invalidate(allLibraryVideosProvider);
  ref.invalidate(_homeAudiosStream);
}

class HomeViewModeNotifier extends Notifier<LibraryViewMode> {
  @override
  LibraryViewMode build() => LibraryViewMode.grid;

  void setMode(LibraryViewMode mode) => state = mode;
}

final homeViewModeProvider =
    NotifierProvider<HomeViewModeNotifier, LibraryViewMode>(
  HomeViewModeNotifier.new,
);
