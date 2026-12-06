import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../core/utils/path_exclusion.dart';
import '../../data/parsers/epub_parser.dart';
import '../../data/parsers/mobi_parser.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../providers/app_providers.dart';

/// Aggregated metadata displayed in the right-click "View Metadata" dialog.
class MediaDetailMetadata {
  const MediaDetailMetadata({
    required this.title,
    this.originalTitle,
    this.authors = const [],
    this.publisher,
    this.description,
    this.language,
    this.publishDate,
    this.subjects = const [],
    this.year,
    this.rating,
    required this.nativePath,
    required this.fileSize,
    required this.modifiedAt,
    required this.subType,
    required this.unitCount,
  });

  final String title;
  final String? originalTitle;
  final List<String> authors;
  final String? publisher;
  final String? description;
  final String? language;
  final String? publishDate;
  final List<String> subjects;
  final int? year;
  final double? rating;
  final String nativePath;
  final int fileSize;
  final DateTime modifiedAt;
  final MediaSubType subType;
  final int unitCount;
}

/// Application-level actions shared across library & collection context menus
/// (reveal in Explorer, customize cover artwork, inspect file/EPUB/NFO metadata).
class MediaItemActions {
  const MediaItemActions(this._ref);

  final Ref _ref;

  Future<void> revealInFolder(MediaItemWithProgress entry) async {
    final fileSource = _ref.read(mediaFileSourceProvider);
    final nativePath = fileSource.resolveNativePath(
      entry.sourceRootPath,
      entry.item.relativePath,
    );
    await _ref
        .read(externalPlayerLauncherProvider)
        .openFolderInExplorer(nativePath);
  }

  /// Resizes and stores a user-selected cover image under a `custom_` key so
  /// incremental library scans preserve it permanently.
  Future<void> updateCustomCover(
    MediaItemWithProgress entry,
    Uint8List rawImageBytes,
  ) async {
    Uint8List encoded = rawImageBytes;
    try {
      final decoded = img.decodeImage(rawImageBytes);
      if (decoded != null) {
        final resized = decoded.width > 720 || decoded.height > 1080
            ? img.copyResize(
                decoded,
                width: decoded.width >= decoded.height ? 720 : null,
                height: decoded.height > decoded.width ? 1080 : null,
                interpolation: img.Interpolation.linear,
              )
            : decoded;
        encoded = Uint8List.fromList(img.encodeJpg(resized, quality: 90));
      }
    } catch (_) {
      // Fall back to storing the original bytes if image decoding fails.
    }

    final coverStorage = _ref.read(coverStorageProvider);
    final oldKey = entry.item.coverCacheKey;
    final newKey =
        'custom_${entry.item.uuid}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    await coverStorage.writeCoverBytes(newKey, encoded);
    await _ref
        .read(mediaLibraryRepositoryProvider)
        .updateCoverCacheKey(entry.item.uuid, newKey);

    if (oldKey != null && oldKey.startsWith('custom_') && oldKey != newKey) {
      await coverStorage.deleteCover(oldKey);
    }
    _ref.read(coverCacheVersionProvider.notifier).bump();
  }

  /// Loads rich metadata for [entry]: parses OPF metadata on-demand for EPUB
  /// files, combines NFO fields for videos, and fills standard file metrics.
  Future<MediaDetailMetadata> loadMetadata(MediaItemWithProgress entry) async {
    final item = entry.item;
    final fileSource = _ref.read(mediaFileSourceProvider);
    final nativePath = fileSource.resolveNativePath(
      entry.sourceRootPath,
      item.relativePath,
    );

    EpubMetadata? epubMeta;
    MobiMetadata? mobiMeta;
    if (item.subType == MediaSubType.epub) {
      try {
        final ra = await fileSource.openRandomAccess(
          entry.sourceRootPath,
          item.relativePath,
        );
        epubMeta = await EpubBookHandle.readMetadata(ra);
      } catch (_) {}
    } else if (item.subType == MediaSubType.mobi ||
        item.subType == MediaSubType.azw3) {
      try {
        final ra = await fileSource.openRandomAccess(
          entry.sourceRootPath,
          item.relativePath,
        );
        mobiMeta = await MobiBookHandle.readMetadata(ra);
      } catch (_) {}
    }

    final persistedAuthors = (item.author != null && item.author!.trim().isNotEmpty)
        ? item.author!
            .split(RegExp(r'\s*[/、,;，；]\s*'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>[];

    final embeddedTitle = epubMeta?.title?.trim() ?? mobiMeta?.title?.trim();
    final resolvedOriginalTitle = item.originalTitle ??
        (embeddedTitle != null &&
                embeddedTitle.isNotEmpty &&
                embeddedTitle != item.title
            ? embeddedTitle
            : null);

    final locked = item.userEditedFields;
    final resolvedAuthors = locked.contains(UserEditableField.author)
        ? persistedAuthors
        : (persistedAuthors.isNotEmpty
            ? persistedAuthors
            : ((epubMeta?.authors.isNotEmpty ?? false)
                ? epubMeta!.authors
                : (mobiMeta?.authors ?? const <String>[])));
    final resolvedDescription = locked.contains(UserEditableField.summary)
        ? item.summary
        : ((item.summary != null && item.summary!.trim().isNotEmpty)
            ? item.summary
            : (epubMeta?.description ?? mobiMeta?.description));

    return MediaDetailMetadata(
      title: item.title,
      originalTitle: resolvedOriginalTitle,
      authors: resolvedAuthors,
      publisher: item.publisher ?? epubMeta?.publisher ?? mobiMeta?.publisher,
      description: resolvedDescription,
      language: epubMeta?.language ?? mobiMeta?.language,
      publishDate: epubMeta?.publishDate ?? mobiMeta?.publishDate,
      subjects: epubMeta?.subjects ?? mobiMeta?.subjects ?? const [],
      year: item.year,
      rating: item.rating,
      nativePath: nativePath,
      fileSize: item.fileSize,
      modifiedAt: item.fileModifiedAt,
      subType: item.subType,
      unitCount: item.unitCount,
    );
  }

  /// Persists manual edits to title, author, and/or summary and locks those
  /// fields so future library rescans preserve the user's values.
  Future<void> saveManualMetadata({
    required String mediaItemUuid,
    required String title,
    String? author,
    String? summary,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final cleanAuthor = author?.trim();
    final cleanSummary = summary?.trim();
    await _ref.read(mediaLibraryRepositoryProvider).updateItemMetadata(
          mediaItemUuid: mediaItemUuid,
          title: cleanTitle,
          author:
              (cleanAuthor != null && cleanAuthor.isNotEmpty) ? cleanAuthor : null,
          clearAuthor: cleanAuthor == null || cleanAuthor.isEmpty,
          summary: (cleanSummary != null && cleanSummary.isNotEmpty)
              ? cleanSummary
              : null,
          clearSummary: cleanSummary == null || cleanSummary.isEmpty,
          markUserEdited: true,
        );
  }

  /// Removes a single work from MediaNook's index without touching local disk
  /// files or excluding its containing folder.
  Future<void> excludeFromIndex(MediaItemWithProgress entry) async {
    await _ref
        .read(mediaLibraryRepositoryProvider)
        .excludeItemFromIndex(entry.item.uuid);
  }
}

final mediaItemActionsProvider = Provider<MediaItemActions>(
  (ref) => MediaItemActions(ref),
);
