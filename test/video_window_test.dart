import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui' show Size;

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_window.dart';
import 'package:win32/win32.dart' as win32;
import 'package:window_manager/window_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('fit uses actual client area and one scale factor', () {
    const minimum = Size(360, 240);
    expect(
      fitVideoContent(const Size(1280, 820), minimum, 16 / 9),
      const Size(1280, 720),
    );
    expect(
      fitVideoContent(const Size(1280, 720), minimum, 9 / 16),
      const Size(405, 720),
    );
    expect(
      fitVideoContent(const Size(250, 150), minimum, 4 / 3),
      const Size(360, 270),
    );
    expect(videoWindowRatio('auto', double.nan), isNull);
    expect(videoWindowRatio('auto', null), isNull);
    expect(videoWindowRatio('16:9', 4 / 3), 16 / 9);
    expect(videoWindowRatio('4:3', 16 / 9), 4 / 3);
    expect(videoWindowRatio('auto', 9 / 16), 9 / 16);
  });

  test('Windows constrains all eight resize handles for playback and PiP, then unlocks', () {
    // Create a private hidden window. No message is sent to the application.
    final window = Window.create()!;
    addTearDown(window.dispose);
    final title =
        'MediaNook geometry test $pid ${DateTime.now().microsecondsSinceEpoch}';
    window.title = title;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.minimumSize = const Size(540, 420).toNative();
    window.contentSize = const Size(960, 680).toNative();
    final before = window.bounds.toRect();
    final layout = VideoWindow(window);

    using((arena) {
      final hwnd = win32.FindWindow(
        null,
        win32.PCWSTR(title.toNativeUtf16(allocator: arena)),
      ).value;
      expect(hwnd.address, isNot(0));
      final rect = arena<win32.RECT>();
      final client = arena<win32.RECT>();
      const sizing = 0x0214; // WM_SIZING, WMSZ_LEFT through WMSZ_BOTTOMRIGHT.
      void drag(double ratio) {
        expect(window.aspectRatio, closeTo(ratio, 0.0001));
        expect(win32.GetClientRect(hwnd, client).value, isTrue);
        final width = client.ref.right;
        final height = client.ref.bottom;
        expect(width, closeTo(height * ratio, 2));
        for (var edge = 1; edge <= 8; edge++) {
          expect(win32.GetWindowRect(hwnd, rect).value, isTrue);
          final r = rect.ref;
          final dx = r.right - r.left - width;
          final dy = r.bottom - r.top - height;
          if ([1, 4, 7].contains(edge)) r.left -= 80;
          if ([2, 5, 8].contains(edge)) r.right += 80;
          if ([3, 4, 5].contains(edge)) r.top -= 50;
          if ([6, 7, 8].contains(edge)) r.bottom += 50;
          win32.SendMessage(
            hwnd,
            sizing,
            win32.WPARAM(edge),
            win32.LPARAM(rect.address),
          );
          final newWidth = r.right - r.left - dx;
          final newHeight = r.bottom - r.top - dy;
          expect(newWidth, greaterThan(width), reason: 'edge $edge');
          expect(newHeight, greaterThan(height), reason: 'edge $edge');
          expect(newWidth, closeTo(newHeight * ratio, 2), reason: 'edge $edge');
        }
      }

      layout.update(16 / 9);
      drag(16 / 9);
      layout.enterPip(const Size(420, 236));
      drag(16 / 9);
      layout.update(4 / 3);
      drag(4 / 3);
      layout.exitPip();
      drag(4 / 3);
      layout.update(9 / 16);
      drag(9 / 16);
      layout.update(16 / 9);
      drag(16 / 9);
      layout.restore();
      expect(window.aspectRatio, 0);
      expect(window.minimumSize.toSize(), const Size(540, 420));
      expect(window.bounds.toRect(), before);
      win32.GetWindowRect(hwnd, rect);
      final originalBottom = rect.ref.bottom;
      rect.ref.right += 80;
      win32.SendMessage(
        hwnd,
        sizing,
        const win32.WPARAM(2),
        win32.LPARAM(rect.address),
      );
      expect(rect.ref.bottom, originalBottom);
    });
  }, skip: !Platform.isWindows);
}
