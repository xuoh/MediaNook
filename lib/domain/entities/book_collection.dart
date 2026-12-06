import 'media_enums.dart';
import 'media_item.dart';

/// User-curated or scanner-grouped media collection scoped to a single [MediaType]
/// (e.g., multi-volume light novels, comic series, or movie box sets).
class BookCollection {
  const BookCollection({
    required this.uuid,
    required this.title,
    this.mediaType = MediaType.book,
    this.coverCacheKey,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String title;
  final MediaType mediaType;
  final String? coverCacheKey;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

class BookCollectionWithItems {
  const BookCollectionWithItems({
    required this.collection,
    required this.items,
  });

  final BookCollection collection;
  final List<MediaItemWithProgress> items;

  int get volumeCount => items.length;

  String? get effectiveCoverKey {
    if (collection.coverCacheKey != null &&
        collection.coverCacheKey!.isNotEmpty) {
      return collection.coverCacheKey;
    }
    for (final entry in items) {
      if (entry.item.coverCacheKey != null &&
          entry.item.coverCacheKey!.isNotEmpty) {
        return entry.item.coverCacheKey;
      }
    }
    return null;
  }

  double get overallProgressRatio {
    if (items.isEmpty) return 0.0;
    var sum = 0.0;
    for (final e in items) {
      sum += e.progress?.progressRatio ?? 0.0;
    }
    return (sum / items.length).clamp(0.0, 1.0);
  }

  DateTime? get lastReadAt {
    DateTime? latest;
    for (final e in items) {
      final t = e.progress?.lastReadAt ?? e.item.lastOpenedAt;
      if (t != null && (latest == null || t.isAfter(latest))) {
        latest = t;
      }
    }
    return latest;
  }

  DateTime get latestCreatedAt {
    var latest = collection.createdAt;
    for (final e in items) {
      if (e.item.createdAt.isAfter(latest)) {
        latest = e.item.createdAt;
      }
    }
    return latest;
  }

  /// Most recently read volume, or the first volume if none has been opened yet.
  MediaItemWithProgress? get resumeTarget {
    if (items.isEmpty) return null;
    MediaItemWithProgress? best;
    DateTime? bestTime;
    for (final e in items) {
      final t = e.progress?.lastReadAt ?? e.item.lastOpenedAt;
      if (t != null && (bestTime == null || t.isAfter(bestTime))) {
        bestTime = t;
        best = e;
      }
    }
    return best ?? items.first;
  }
}

/// Unified shelf entry for the Books library: either a standalone book or a
/// user-grouped collection of volumes.
sealed class BookLibraryEntry {
  const BookLibraryEntry();

  String get displayTitle;
  DateTime get sortCreatedAt;
  DateTime? get sortRecentReadAt;
}

final class StandaloneBookEntry extends BookLibraryEntry {
  const StandaloneBookEntry(this.book);

  final MediaItemWithProgress book;

  @override
  String get displayTitle => book.item.title;

  @override
  DateTime get sortCreatedAt => book.item.createdAt;

  @override
  DateTime? get sortRecentReadAt =>
      book.progress?.lastReadAt ?? book.item.lastOpenedAt;
}

final class CollectionBookEntry extends BookLibraryEntry {
  const CollectionBookEntry(this.collectionWithItems);

  final BookCollectionWithItems collectionWithItems;

  @override
  String get displayTitle => collectionWithItems.collection.title;

  @override
  DateTime get sortCreatedAt => collectionWithItems.latestCreatedAt;

  @override
  DateTime? get sortRecentReadAt => collectionWithItems.lastReadAt;
}
