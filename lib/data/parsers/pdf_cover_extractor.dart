import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

import '../../domain/datasources/media_file_source.dart';

/// Extracts page-1 cover thumbnail and page count from a PDF via [MediaFileSource]
/// using `PdfDocument.openCustom` (zero `dart:io` coupling).
class PdfCoverExtractor {
  const PdfCoverExtractor._();

  static Future<({Uint8List? coverJpg, int pageCount})> extractMetadataAndCover({
    required MediaFileSource fileSource,
    required String sourceRoot,
    required String relativePath,
    int maxWidth = 360,
  }) async {
    RandomAccessByteSource? raf;
    PdfDocument? doc;
    try {
      raf = await fileSource.openRandomAccess(sourceRoot, relativePath);
      final localRaf = raf;
      doc = await PdfDocument.openCustom(
        read: (buffer, position, size) async {
          final chunk = await localRaf.readRange(position, size);
          buffer.setRange(0, chunk.length, chunk);
          return chunk.length;
        },
        fileSize: localRaf.length,
        sourceName: '$sourceRoot::$relativePath',
      );
      final pageCount = doc.pages.length;
      if (pageCount == 0) {
        return (coverJpg: null, pageCount: 0);
      }

      final page = doc.pages.first;
      final scale = page.width > 0 ? (maxWidth / page.width) : 1.0;
      final targetW = (page.width * scale).round().clamp(64, maxWidth);
      final targetH = (page.height * scale).round().clamp(64, maxWidth * 2);

      final rendered = await page.render(
        fullWidth: targetW.toDouble(),
        fullHeight: targetH.toDouble(),
        width: targetW,
        height: targetH,
        backgroundColor: 0xFFFFFFFF,
      );
      if (rendered == null) {
        return (coverJpg: null, pageCount: pageCount);
      }
      try {
        final bgra = rendered.pixels;
        final w = rendered.width;
        final h = rendered.height;
        final outImg = img.Image(width: w, height: h, numChannels: 4);
        var idx = 0;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final b = bgra[idx];
            final g = bgra[idx + 1];
            final r = bgra[idx + 2];
            final a = bgra[idx + 3];
            outImg.setPixelRgba(x, y, r, g, b, a);
            idx += 4;
          }
        }
        final jpg = Uint8List.fromList(img.encodeJpg(outImg, quality: 84));
        return (coverJpg: jpg, pageCount: pageCount);
      } finally {
        rendered.dispose();
      }
    } catch (_) {
      return (coverJpg: null, pageCount: 0);
    } finally {
      await doc?.dispose();
      await raf?.close();
    }
  }
}
