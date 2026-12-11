import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/natural_sort.dart';
import '../../domain/entities/book_collection.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';
import 'library_controller.dart';

final bookCollectionsProvider = StreamProvider<List<BookCollectionWithItems>>((
  ref,
) {
  return ref.watch(bookCollectionRepositoryProvider).watchCollections();
});

final bookCollectionDetailProvider =
    StreamProvider.family<BookCollectionWithItems?, String>(
  (ref, collectionUuid) => ref
      .watch(bookCollectionRepositoryProvider)
      .watchCollectionByUuid(collectionUuid),
);

/// Watches ALL items of [mediaType] (unfiltered by search query) so we can
/// cleanly combine collections + standalone items and apply unified search & sort.
final _allItemsRawByTypeProvider =
    StreamProvider.family<List<MediaItemWithProgress>, MediaType>((
  ref,
  mediaType,
) {
  return ref.watch(mediaLibraryRepositoryProvider).watchItemsByType(
        mediaType,
        searchQuery: '',
        sortBy: LibrarySortBy.titleAsc,
      );
});

MediaType _effectiveCollectionMediaType(BookCollectionWithItems col) =>
    col.items.isNotEmpty
        ? col.items.first.item.mediaType
        : col.collection.mediaType;

final libraryHasItemsProvider = Provider.family<bool, MediaType>((ref, type) {
  final items = ref.watch(_allItemsRawByTypeProvider(type)).asData?.value;
  return items?.isNotEmpty ?? false;
});

/// Active collections filtered strictly by their effective [MediaType]
/// so Books, Comics, and Videos never collide even when collections share a title.
final collectionsByTypeProvider =
    Provider.family<List<BookCollectionWithItems>, MediaType>((ref, mediaType) {
  final all =
      ref.watch(bookCollectionsProvider).asData?.value ?? const [];
  return all
      .where(
        (c) => _effectiveCollectionMediaType(c) == mediaType && c.items.isNotEmpty,
      )
      .toList();
});

/// Splits a persisted `author` field (e.g. `"Author A / Author B"`) into clean
/// individual author names for browsing and filtering.
List<String> splitAuthorNames(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(RegExp(r'\s*[/、,;，；]\s*'))) {
    final clean = part.trim();
    if (clean.isEmpty) continue;
    if (seen.add(clean.toLowerCase())) {
      out.add(clean);
    }
  }
  return out;
}

bool _itemMatchesSearchQuery(MediaItem item, String lowerQ) {
  if (lowerQ.isEmpty) return true;
  return item.title.toLowerCase().contains(lowerQ) ||
      (item.originalTitle?.toLowerCase().contains(lowerQ) ?? false) ||
      (item.author?.toLowerCase().contains(lowerQ) ?? false) ||
      (item.publisher?.toLowerCase().contains(lowerQ) ?? false) ||
      (item.summary?.toLowerCase().contains(lowerQ) ?? false) ||
      item.tags.any((t) => t.toLowerCase().contains(lowerQ));
}

bool _itemMatchesAuthor(MediaItem item, String? selectedAuthor) {
  if (selectedAuthor == null || selectedAuthor.isEmpty) return true;
  final target = selectedAuthor.toLowerCase();
  return splitAuthorNames(item.author).any((a) => a.toLowerCase() == target);
}

/// Distinct authors present in [mediaType] library together with their work counts,
/// sorted by descending work count and then naturally.
final libraryAuthorsProvider =
    Provider.family<List<({String author, int count})>, MediaType>((
  ref,
  mediaType,
) {
  final allItems =
      ref.watch(_allItemsRawByTypeProvider(mediaType)).asData?.value ??
          const <MediaItemWithProgress>[];
  final counts = <String, int>{};
  final displayName = <String, String>{};
  for (final entry in allItems) {
    for (final author in splitAuthorNames(entry.item.author)) {
      final key = author.toLowerCase();
      displayName.putIfAbsent(key, () => author);
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  final result = [
    for (final e in counts.entries) (author: displayName[e.key]!, count: e.value),
  ]..sort((a, b) {
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : naturalCompare(a.author, b.author);
    });
  return result;
});

/// Unified shelf provider for Books, Comics, and Videos:
/// - Items in active collections collapse into [CollectionBookEntry] cards
/// - Ungrouped items remain [StandaloneBookEntry] cards
/// - Search matches title, originalTitle, author, publisher, and summary
/// - Supports optional filtering by [LibraryViewState.selectedAuthor]
final mediaLibraryEntriesProvider =
    Provider.family<AsyncValue<List<BookLibraryEntry>>, MediaType>((
  ref,
  mediaType,
) {
  final itemsAsync = ref.watch(_allItemsRawByTypeProvider(mediaType));
  final collectionsAsync = ref.watch(bookCollectionsProvider);
  final viewState =
      ref.watch(libraryViewProvider)[mediaType] ?? const LibraryViewState();

  if (itemsAsync.isLoading || collectionsAsync.isLoading) {
    if (!itemsAsync.hasValue || !collectionsAsync.hasValue) {
      return const AsyncLoading();
    }
  }
  if (itemsAsync.hasError) {
    return AsyncError(itemsAsync.error!, itemsAsync.stackTrace!);
  }
  if (collectionsAsync.hasError) {
    return AsyncError(collectionsAsync.error!, collectionsAsync.stackTrace!);
  }

  final allItems = itemsAsync.asData?.value ?? const <MediaItemWithProgress>[];
  final collections =
      (collectionsAsync.asData?.value ?? const <BookCollectionWithItems>[])
          .where(
            (c) =>
                _effectiveCollectionMediaType(c) == mediaType &&
                c.items.isNotEmpty,
          )
          .toList();

  final groupedItemUuids = <String>{};
  final entries = <BookLibraryEntry>[];
  final q = viewState.searchQuery.trim().toLowerCase();
  final authorFilter = viewState.selectedAuthor;

  for (final col in collections) {
    for (final m in col.items) {
      groupedItemUuids.add(m.item.uuid);
    }
    final matchesAuthor = authorFilter == null ||
        col.items.any((m) => _itemMatchesAuthor(m.item, authorFilter));
    if (!matchesAuthor) continue;
    final matchesQuery = q.isEmpty ||
        col.collection.title.toLowerCase().contains(q) ||
        col.items.any((m) => _itemMatchesSearchQuery(m.item, q));
    if (matchesQuery) {
      entries.add(CollectionBookEntry(col));
    }
  }

  for (final item in allItems) {
    final matchingVideo = q.isNotEmpty && mediaType == MediaType.video &&
        item.item.videoSeriesPath != null;
    if (groupedItemUuids.contains(item.item.uuid) && !matchingVideo) continue;
    if (!_itemMatchesAuthor(item.item, authorFilter)) continue;
    if (_itemMatchesSearchQuery(item.item, q)) {
      entries.add(StandaloneBookEntry(item));
    }
  }

  double entryRating(BookLibraryEntry e) => switch (e) {
        StandaloneBookEntry(:final book) => book.item.rating ?? -1.0,
        CollectionBookEntry(:final collectionWithItems) =>
          collectionWithItems.items
              .map((m) => m.item.rating ?? -1.0)
              .fold<double>(-1.0, (a, b) => a > b ? a : b),
      };

  int entryYear(BookLibraryEntry e) => switch (e) {
        StandaloneBookEntry(:final book) => book.item.year ?? -1,
        CollectionBookEntry(:final collectionWithItems) =>
          collectionWithItems.items
              .map((m) => m.item.year ?? -1)
              .fold<int>(-1, (a, b) => a > b ? a : b),
      };

  switch (viewState.sortBy) {
    case LibrarySortBy.titleAsc:
      entries.sort((a, b) => naturalCompare(a.displayTitle, b.displayTitle));
    case LibrarySortBy.titleDesc:
      entries.sort((a, b) => naturalCompare(b.displayTitle, a.displayTitle));
    case LibrarySortBy.addedDesc:
      entries.sort((a, b) => b.sortCreatedAt.compareTo(a.sortCreatedAt));
    case LibrarySortBy.recentRead:
      entries.sort((a, b) {
        final ta = a.sortRecentReadAt;
        final tb = b.sortRecentReadAt;
        if (ta == null && tb == null) {
          return naturalCompare(a.displayTitle, b.displayTitle);
        }
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
    case LibrarySortBy.ratingDesc:
      entries.sort((a, b) {
        final cmp = entryRating(b).compareTo(entryRating(a));
        return cmp != 0 ? cmp : naturalCompare(a.displayTitle, b.displayTitle);
      });
    case LibrarySortBy.yearDesc:
      entries.sort((a, b) {
        final cmp = entryYear(b).compareTo(entryYear(a));
        return cmp != 0 ? cmp : naturalCompare(a.displayTitle, b.displayTitle);
      });
  }

  return AsyncData(entries);
});

final bookLibraryEntriesProvider =
    Provider<AsyncValue<List<BookLibraryEntry>>>(
  (ref) => ref.watch(mediaLibraryEntriesProvider(MediaType.book)),
);

/// Async provider of standalone (ungrouped) items of [mediaType] available to
/// add into a collection. Properly reports loading state when opened directly
/// from Home / Sidebar / Command Palette before that media tab was visited.
final ungroupedItemsAsyncByTypeProvider =
    Provider.family<AsyncValue<List<MediaItemWithProgress>>, MediaType>((
  ref,
  mediaType,
) {
  final itemsAsync = ref.watch(_allItemsRawByTypeProvider(mediaType));
  final collectionsAsync = ref.watch(bookCollectionsProvider);

  if (itemsAsync.isLoading || collectionsAsync.isLoading) {
    if (!itemsAsync.hasValue || !collectionsAsync.hasValue) {
      return const AsyncLoading();
    }
  }
  if (itemsAsync.hasError) {
    return AsyncError(itemsAsync.error!, itemsAsync.stackTrace!);
  }
  if (collectionsAsync.hasError) {
    return AsyncError(collectionsAsync.error!, collectionsAsync.stackTrace!);
  }

  final allItems = itemsAsync.asData?.value ?? const <MediaItemWithProgress>[];
  final collections =
      (collectionsAsync.asData?.value ?? const <BookCollectionWithItems>[])
          .where((c) => _effectiveCollectionMediaType(c) == mediaType);
  final grouped = <String>{
    for (final c in collections)
      for (final m in c.items) m.item.uuid,
  };
  return AsyncData(
    allItems.where((b) => !grouped.contains(b.item.uuid)).toList(),
  );
});

/// Standalone (ungrouped) items of [mediaType] available to add into a collection.
final ungroupedItemsByTypeProvider =
    Provider.family<List<MediaItemWithProgress>, MediaType>((ref, mediaType) {
  return ref
          .watch(ungroupedItemsAsyncByTypeProvider(mediaType))
          .asData
          ?.value ??
      const [];
});

final ungroupedBooksProvider = Provider<List<MediaItemWithProgress>>(
  (ref) => ref.watch(ungroupedItemsByTypeProvider(MediaType.book)),
);

// ---- Multi-select state for Books library ----

class BookSelectionState {
  const BookSelectionState({
    this.isSelecting = false,
    this.selectedBookUuids = const <String>{},
  });

  final bool isSelecting;
  final Set<String> selectedBookUuids;

  int get count => selectedBookUuids.length;
  bool get hasSelection => selectedBookUuids.isNotEmpty;

  BookSelectionState copyWith({
    bool? isSelecting,
    Set<String>? selectedBookUuids,
  }) {
    return BookSelectionState(
      isSelecting: isSelecting ?? this.isSelecting,
      selectedBookUuids: selectedBookUuids ?? this.selectedBookUuids,
    );
  }
}

class BookSelectionNotifier extends Notifier<BookSelectionState> {
  @override
  BookSelectionState build() => const BookSelectionState();

  void enterSelectionMode({String? initialBookUuid}) {
    state = BookSelectionState(
      isSelecting: true,
      selectedBookUuids: {?initialBookUuid},
    );
  }

  void exitSelectionMode() {
    state = const BookSelectionState();
  }

  void toggleBook(String bookUuid) {
    final next = Set<String>.from(state.selectedBookUuids);
    if (!next.add(bookUuid)) {
      next.remove(bookUuid);
    }
    state = state.copyWith(isSelecting: true, selectedBookUuids: next);
  }

  void selectAll(Iterable<String> bookUuids) {
    state = state.copyWith(
      isSelecting: true,
      selectedBookUuids: Set<String>.from(bookUuids),
    );
  }

  void clearSelection() {
    state = state.copyWith(selectedBookUuids: const <String>{});
  }
}

final bookSelectionProvider =
    NotifierProvider<BookSelectionNotifier, BookSelectionState>(
  BookSelectionNotifier.new,
);

/// Computes a clean suggested collection title from the longest common prefix
/// of selected item titles (e.g. `["Series A 01", "Series A 02"]` -> `"Series A"`).
String suggestCollectionTitle(List<String> titles) {
  if (titles.isEmpty) return '';
  if (titles.length == 1) return titles.first.trim();

  var prefix = titles.first;
  for (var i = 1; i < titles.length; i++) {
    final other = titles[i];
    var len = 0;
    final maxLen = prefix.length < other.length ? prefix.length : other.length;
    while (len < maxLen && prefix.codeUnitAt(len) == other.codeUnitAt(len)) {
      len++;
    }
    prefix = prefix.substring(0, len);
    if (prefix.isEmpty) break;
  }

  // Strip trailing volume markers / punctuation like "第", "Vol.", "-", "_", "("
  prefix = prefix
      .replaceFirst(RegExp(r'[\s\-_—:：(\[【（]+$'), '')
      .replaceFirst(RegExp(r'(?:第|Vol\.?|Volume|卷|册)\s*$', caseSensitive: false), '')
      .replaceFirst(RegExp(r'[\s\-_—:：(\[【（]+$'), '')
      .trim();

  return prefix.length >= 2 ? prefix : '';
}
