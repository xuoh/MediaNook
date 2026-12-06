import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/text_encoding.dart';
import '../../data/parsers/comic_content_provider.dart';
import '../../data/parsers/epub_parser.dart';
import '../../data/parsers/mobi_parser.dart';
import '../../data/parsers/pdf_speech_parser.dart';
import '../../data/parsers/txt_parser.dart';
import '../../domain/entities/media_chapter.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/reflow_book.dart';
import '../providers/app_providers.dart';

/// Application-level factory bridging readers with concrete parsers while keeping
/// the presentation layer completely decoupled from `dart:io` and parser internals.
class MediaReaderOpener {
  const MediaReaderOpener(this._ref);
  final Ref _ref;

  Future<ComicChapterSession> openComicChapter({
    required String sourceRoot,
    required MediaChapter chapter,
    bool excludeArtwork = false,
  }) {
    final fileSource = _ref.read(mediaFileSourceProvider);
    return ComicChapterSession.open(
      fileSource: fileSource,
      sourceRoot: sourceRoot,
      chapter: chapter,
      excludeArtwork: excludeArtwork,
    );
  }

  Future<ReflowBookHandle> openReflowBook(
    MediaItemWithProgress itemWithProgress, {
    TextEncoding? overrideTxtEncoding,
  }) async {
    final fileSource = _ref.read(mediaFileSourceProvider);
    final item = itemWithProgress.item;
    if (item.subType == MediaSubType.epub) {
      final raf = await fileSource.openRandomAccess(
        itemWithProgress.sourceRootPath,
        item.relativePath,
      );
      return EpubBookHandle.open(raf);
    } else if (item.subType == MediaSubType.mobi ||
        item.subType == MediaSubType.azw3) {
      final raf = await fileSource.openRandomAccess(
        itemWithProgress.sourceRootPath,
        item.relativePath,
      );
      return MobiBookHandle.open(raf, fallbackTitle: item.title);
    } else if (item.subType == MediaSubType.pdf) {
      final raf = await fileSource.openRandomAccess(
        itemWithProgress.sourceRootPath,
        item.relativePath,
      );
      return PdfReflowBookHandle.open(
        raf,
        title: item.title,
        sourceName: '${itemWithProgress.sourceRootPath}::${item.relativePath}',
      );
    } else {
      final bytes = await fileSource.readAllBytes(
        itemWithProgress.sourceRootPath,
        item.relativePath,
      );
      return TxtBookHandle.fromBytes(
        title: item.title,
        bytes: bytes,
        overrideEncoding: overrideTxtEncoding,
      );
    }
  }
}

final mediaReaderOpenerProvider = Provider<MediaReaderOpener>(
  (ref) => MediaReaderOpener(ref),
);
