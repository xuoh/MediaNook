import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/library_organization.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';

const Object _unsetField = Object();

class LibraryViewState {
  const LibraryViewState({
    this.searchQuery = '',
    this.sortBy = LibrarySortBy.titleAsc,
    this.viewMode = LibraryViewMode.grid,
    this.selectedAuthor,
    this.audioFilter = AudioLibraryFilter.all,
    this.shelfStatusFilter,
    this.selectedTag,
    this.minUserRating = 0,
    this.selectedSourceUuid,
    this.selectedYear,
    this.activeSmartViewUuid,
  });

  final String searchQuery;
  final LibrarySortBy sortBy;
  final LibraryViewMode viewMode;
  final String? selectedAuthor;
  final AudioLibraryFilter audioFilter;
  final ShelfStatus? shelfStatusFilter;
  final String? selectedTag;
  final int minUserRating;
  final String? selectedSourceUuid;
  final int? selectedYear;
  final String? activeSmartViewUuid;

  bool get hasActiveFilters =>
      selectedAuthor != null ||
      audioFilter != AudioLibraryFilter.all ||
      shelfStatusFilter != null ||
      selectedTag != null ||
      minUserRating > 0 ||
      selectedSourceUuid != null ||
      selectedYear != null ||
      activeSmartViewUuid != null;

  SmartViewRule toSmartViewRule(MediaType mediaType) => SmartViewRule(
        mediaType: mediaType,
        shelfStatuses: shelfStatusFilter != null
            ? {shelfStatusFilter!}
            : const <ShelfStatus>{},
        requiredTags:
            selectedTag != null ? <String>[selectedTag!] : const <String>[],
        authorContains: selectedAuthor ?? '',
        sourceUuid: selectedSourceUuid,
        yearFrom: selectedYear,
        yearTo: selectedYear,
        minUserRating: minUserRating,
        audioCategory: switch (audioFilter) {
          AudioLibraryFilter.all => null,
          AudioLibraryFilter.music => AudioCategory.music,
          AudioLibraryFilter.audiobook => AudioCategory.audiobook,
        },
      );

  LibraryViewState copyWith({
    String? searchQuery,
    LibrarySortBy? sortBy,
    LibraryViewMode? viewMode,
    Object? selectedAuthor = _unsetField,
    AudioLibraryFilter? audioFilter,
    Object? shelfStatusFilter = _unsetField,
    Object? selectedTag = _unsetField,
    int? minUserRating,
    Object? selectedSourceUuid = _unsetField,
    Object? selectedYear = _unsetField,
    Object? activeSmartViewUuid = _unsetField,
  }) {
    return LibraryViewState(
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      viewMode: viewMode ?? this.viewMode,
      selectedAuthor: identical(selectedAuthor, _unsetField)
          ? this.selectedAuthor
          : selectedAuthor as String?,
      audioFilter: audioFilter ?? this.audioFilter,
      shelfStatusFilter: identical(shelfStatusFilter, _unsetField)
          ? this.shelfStatusFilter
          : shelfStatusFilter as ShelfStatus?,
      selectedTag: identical(selectedTag, _unsetField)
          ? this.selectedTag
          : selectedTag as String?,
      minUserRating: (minUserRating ?? this.minUserRating).clamp(0, 5),
      selectedSourceUuid: identical(selectedSourceUuid, _unsetField)
          ? this.selectedSourceUuid
          : selectedSourceUuid as String?,
      selectedYear: identical(selectedYear, _unsetField)
          ? this.selectedYear
          : selectedYear as int?,
      activeSmartViewUuid: identical(activeSmartViewUuid, _unsetField)
          ? this.activeSmartViewUuid
          : activeSmartViewUuid as String?,
    );
  }
}

/// Pure Dart filter evaluation used across all four media libraries and tests.
bool matchesLibraryViewFilters(
  MediaItemWithProgress entry,
  LibraryViewState view, {
  SmartView? activeSmartView,
}) {
  final item = entry.item;
  if (activeSmartView != null && !activeSmartView.rule.matches(entry)) {
    return false;
  }
  if (item.mediaType == MediaType.audio &&
      view.audioFilter != AudioLibraryFilter.all) {
    final effective = resolveEffectiveAudioCategory(item);
    if (view.audioFilter == AudioLibraryFilter.music &&
        effective != AudioCategory.music) {
      return false;
    }
    if (view.audioFilter == AudioLibraryFilter.audiobook &&
        effective != AudioCategory.audiobook) {
      return false;
    }
  }
  if (view.shelfStatusFilter != null) {
    if (resolveEffectiveShelfStatus(entry) != view.shelfStatusFilter) {
      return false;
    }
  }
  if (view.selectedTag != null && view.selectedTag!.trim().isNotEmpty) {
    final target = view.selectedTag!.trim().toLowerCase();
    if (!item.tags.any((t) => t.toLowerCase() == target)) {
      return false;
    }
  }
  if (view.minUserRating > 0 && item.userRating < view.minUserRating) {
    return false;
  }
  if (view.selectedSourceUuid != null &&
      view.selectedSourceUuid!.trim().isNotEmpty &&
      item.sourceUuid != view.selectedSourceUuid!.trim()) {
    return false;
  }
  if (view.selectedYear != null && item.year != view.selectedYear) {
    return false;
  }
  if (view.selectedAuthor != null && view.selectedAuthor!.trim().isNotEmpty) {
    final targetAuthor = view.selectedAuthor!.trim().toLowerCase();
    if ((item.author ?? '').trim().toLowerCase() != targetAuthor) {
      return false;
    }
  }
  return true;
}

class LibraryViewNotifier extends Notifier<Map<MediaType, LibraryViewState>> {
  @override
  Map<MediaType, LibraryViewState> build() => const {
        MediaType.comic: LibraryViewState(),
        MediaType.book: LibraryViewState(),
        MediaType.video: LibraryViewState(),
        MediaType.audio: LibraryViewState(),
      };

  LibraryViewState stateFor(MediaType type) =>
      state[type] ?? const LibraryViewState();

  void setSearchQuery(MediaType type, String query) {
    final cur = stateFor(type);
    state = {...state, type: cur.copyWith(searchQuery: query)};
  }

  void setSortBy(MediaType type, LibrarySortBy sortBy) {
    final cur = stateFor(type);
    state = {...state, type: cur.copyWith(sortBy: sortBy)};
  }

  void setViewMode(MediaType type, LibraryViewMode mode) {
    final cur = stateFor(type);
    state = {...state, type: cur.copyWith(viewMode: mode)};
  }

  void setSelectedAuthor(MediaType type, String? author) {
    final cur = stateFor(type);
    final clean = (author != null && author.trim().isNotEmpty)
        ? author.trim()
        : null;
    state = {
      ...state,
      type: cur.copyWith(selectedAuthor: clean, activeSmartViewUuid: null),
    };
  }

  void setAudioFilter(AudioLibraryFilter filter) {
    final cur = stateFor(MediaType.audio);
    state = {
      ...state,
      MediaType.audio: cur.copyWith(audioFilter: filter),
    };
  }

  void setShelfStatusFilter(MediaType type, ShelfStatus? status) {
    final cur = stateFor(type);
    state = {
      ...state,
      type: cur.copyWith(shelfStatusFilter: status, activeSmartViewUuid: null),
    };
  }

  void setSelectedTag(MediaType type, String? tag) {
    final cur = stateFor(type);
    final clean = (tag != null && tag.trim().isNotEmpty) ? tag.trim() : null;
    state = {
      ...state,
      type: cur.copyWith(selectedTag: clean, activeSmartViewUuid: null),
    };
  }

  void setMinUserRating(MediaType type, int minRating) {
    final cur = stateFor(type);
    state = {
      ...state,
      type: cur.copyWith(
        minUserRating: minRating.clamp(0, 5),
        activeSmartViewUuid: null,
      ),
    };
  }

  void setSelectedSourceUuid(MediaType type, String? sourceUuid) {
    final cur = stateFor(type);
    final clean = (sourceUuid != null && sourceUuid.trim().isNotEmpty)
        ? sourceUuid.trim()
        : null;
    state = {
      ...state,
      type: cur.copyWith(selectedSourceUuid: clean, activeSmartViewUuid: null),
    };
  }

  void setSelectedYear(MediaType type, int? year) {
    final cur = stateFor(type);
    state = {
      ...state,
      type: cur.copyWith(selectedYear: year, activeSmartViewUuid: null),
    };
  }

  void setActiveSmartView(MediaType type, String? smartViewUuid) {
    final cur = stateFor(type);
    final clean = (smartViewUuid != null && smartViewUuid.trim().isNotEmpty)
        ? smartViewUuid.trim()
        : null;
    state = {
      ...state,
      type: cur.copyWith(
        activeSmartViewUuid: clean,
        shelfStatusFilter: null,
        selectedTag: null,
        minUserRating: 0,
        selectedAuthor: null,
        selectedSourceUuid: null,
        selectedYear: null,
      ),
    };
  }

  void clearFilters(MediaType type) {
    final cur = stateFor(type);
    state = {
      ...state,
      type: LibraryViewState(
        searchQuery: cur.searchQuery,
        sortBy: cur.sortBy,
        viewMode: cur.viewMode,
      ),
    };
  }
}

final libraryViewProvider =
    NotifierProvider<LibraryViewNotifier, Map<MediaType, LibraryViewState>>(
  LibraryViewNotifier.new,
);

final libraryItemsProvider =
    StreamProvider.family<List<MediaItemWithProgress>, MediaType>((ref, type) {
  final viewMap = ref.watch(libraryViewProvider);
  final view = viewMap[type] ?? const LibraryViewState();
  return ref.watch(mediaLibraryRepositoryProvider).watchItemsByType(
        type,
        searchQuery: view.searchQuery,
        sortBy: view.sortBy,
      );
});

final itemChaptersProvider =
    FutureProvider.family<List<MediaChapter>, String>((ref, mediaItemUuid) {
  return ref
      .watch(mediaLibraryRepositoryProvider)
      .getChaptersForItem(mediaItemUuid);
});

/// Helper controller for launching external video players & opening Explorer.
class VideoPlaybackActions {
  const VideoPlaybackActions(this._ref);
  final Ref _ref;

  Future<void> playVideo(String sourceRoot, String relativePath) async {
    final fileSource = _ref.read(mediaFileSourceProvider);
    final nativePath = fileSource.resolveNativePath(sourceRoot, relativePath);
    final settings = _ref.read(appSettingsProvider).asData?.value;
    final customExe = settings?.customVideoPlayerPath;
    await _ref.read(externalPlayerLauncherProvider).launchVideo(
          nativePath,
          customPlayerExecutable: customExe,
        );
  }

  Future<void> openInExplorer(String sourceRoot, String relativePath) async {
    final fileSource = _ref.read(mediaFileSourceProvider);
    final nativePath = fileSource.resolveNativePath(sourceRoot, relativePath);
    await _ref.read(externalPlayerLauncherProvider).openFolderInExplorer(
          nativePath,
        );
  }
}

final videoPlaybackActionsProvider = Provider<VideoPlaybackActions>(
  (ref) => VideoPlaybackActions(ref),
);
