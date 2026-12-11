import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/reading_progress.dart';
import '../providers/app_providers.dart';

final bookBookmarksProvider =
    StreamProvider.family<List<BookBookmark>, String>((ref, mediaItemUuid) {
  return ref.watch(bookmarkRepositoryProvider).watchBookmarks(mediaItemUuid);
});

final bookmarkSearchProvider = FutureProvider.autoDispose
    .family<List<BookmarkSearchHit>, String>((ref, query) {
      return ref.watch(bookmarkRepositoryProvider).searchBookmarks(query);
    });
