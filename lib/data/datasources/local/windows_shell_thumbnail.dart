import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:win32/win32.dart';

import '../../../domain/datasources/platform_services.dart';

/// Extracts video thumbnails natively on Windows via `IShellItemImageFactory`
/// inside a background isolate so UI rendering never stalls.
class WindowsShellThumbnailExtractor implements VideoThumbnailExtractor {
  const WindowsShellThumbnailExtractor();

  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async {
    if (!Platform.isWindows) return null;
    if (!await File(nativeFilePath).exists()) return null;

    try {
      return await Isolate.run(
        () => _extractInIsolate(nativeFilePath, maxWidth, maxHeight),
      );
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _extractInIsolate(
    String path,
    int maxWidth,
    int maxHeight,
  ) {
    final hrInit = CoInitializeEx(COINIT_APARTMENTTHREADED);
    final shouldUninit = !hrInit.isError;

    final arena = Arena();
    IShellItemImageFactory? factory;
    HBITMAP? hBitmap;
    HDC? hdc;

    try {
      final pathPtr = PCWSTR(path.toNativeUtf16(allocator: arena));
      factory = SHCreateItemFromParsingName<IShellItemImageFactory>(
        pathPtr,
        null,
      );

      final sizePtr = arena<SIZE>();
      sizePtr.ref
        ..cx = maxWidth
        ..cy = maxHeight;

      // Prefer real video frame thumbnail; fall back to any available Shell image.
      try {
        hBitmap = factory.getImage(
          sizePtr.ref,
          SIIGBF_THUMBNAILONLY | SIIGBF_BIGGERSIZEOK,
        );
      } catch (_) {
        hBitmap = factory.getImage(
          sizePtr.ref,
          SIIGBF_RESIZETOFIT,
        );
      }

      if (hBitmap.isNull) return null;

      final bmpPtr = arena<BITMAP>();
      final gotObj = GetObject(HGDIOBJ(hBitmap), sizeOf<BITMAP>(), bmpPtr);
      if (gotObj == 0) return null;

      final width = bmpPtr.ref.bmWidth;
      final height = bmpPtr.ref.bmHeight.abs();
      if (width <= 0 || height <= 0) return null;

      final bmiPtr = arena<BITMAPINFO>();
      bmiPtr.ref.bmiHeader
        ..biSize = sizeOf<BITMAPINFOHEADER>()
        ..biWidth = width
        ..biHeight = -height // Top-down DIB
        ..biPlanes = 1
        ..biBitCount = 32
        ..biCompression = BI_RGB;

      final byteCount = width * height * 4;
      final pixelBuffer = arena<Uint8>(byteCount);

      hdc = CreateCompatibleDC(null);
      if (hdc.isNull) return null;

      final lines = GetDIBits(
        hdc,
        hBitmap,
        0,
        height,
        pixelBuffer,
        bmiPtr,
        DIB_RGB_COLORS,
      );
      if (lines == 0) return null;

      final bgra = pixelBuffer.asTypedList(byteCount);
      final image = img.Image(width: width, height: height, numChannels: 4);
      var offset = 0;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final b = bgra[offset];
          final g = bgra[offset + 1];
          final r = bgra[offset + 2];
          final a = bgra[offset + 3];
          image.setPixelRgba(x, y, r, g, b, a == 0 ? 255 : a);
          offset += 4;
        }
      }

      return Uint8List.fromList(img.encodeJpg(image, quality: 86));
    } catch (_) {
      return null;
    } finally {
      if (hdc != null && !hdc.isNull) {
        DeleteDC(hdc);
      }
      if (hBitmap != null && !hBitmap.isNull) {
        DeleteObject(HGDIOBJ(hBitmap));
      }
      factory?.release();
      arena.releaseAll();
      if (shouldUninit) {
        CoUninitialize();
      }
    }
  }
}
