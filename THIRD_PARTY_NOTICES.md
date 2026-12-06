# Third-Party Open-Source Software Notices

MediaNook is licensed under the **MIT License** (see [`LICENSE`](LICENSE)).
Release distributions of MediaNook bundle or link against third-party open-source packages and native libraries, each governed by its own license terms:

| Component | Purpose | License | Upstream |
|---|---|---|---|
| **Flutter & Dart SDK** | Cross-platform UI framework & runtime | BSD-3-Clause | https://github.com/flutter/flutter |
| **fluent_ui** | Windows Fluent Design widgets | BSD-3-Clause | https://github.com/bdlukaa/fluent_ui |
| **fluentui_system_icons** | Microsoft Fluent System Icons | MIT | https://github.com/microsoft/fluentui-system-icons |
| **flutter_acrylic** | Windows 11 Mica / Acrylic window effects | MIT | https://github.com/alexmercerind/flutter_acrylic |
| **window_manager** | Desktop window geometry & lifecycle control | MIT | https://github.com/leanflutter/window_manager |
| **system_theme** | OS accent color & theme integration | BSD-3-Clause | https://github.com/bdlukaa/system_theme |
| **media_kit / libmpv / FFmpeg** | Embedded video & audio playback (`libmpv-2.dll`) | MIT (`media_kit`), LGPL-2.1-or-later / GPL-2.0-or-later (`libmpv` & `FFmpeg`) | https://github.com/media-kit/media-kit |
| **pdfrx / PDFium** | PDF rendering & text extraction (`pdfium.dll`) | MIT (`pdfrx`), BSD-3-Clause / Apache-2.0 (`PDFium`) | https://github.com/espresso3389/pdfrx |
| **qjs / QuickJS-ng** | Sandboxed JavaScript execution (`qjs_dart.dll`) | MIT | https://github.com/quickjs-ng/quickjs |
| **Drift & SQLite3** | Local SQLite database (`sqlite3.dll`) | MIT (`drift`), Public Domain (`SQLite`) | https://github.com/simolus3/drift |
| **flutter_riverpod** | State management | MIT | https://github.com/rrousselGit/riverpod |
| **archive / zlib** | ZIP & compression codecs (`zlib.dll`) | MIT / Zlib | https://github.com/brendan-duncan/archive |
| **image** | Image decoding & cover resizing | MIT | https://github.com/brendan-duncan/image |
| **pointycastle & crypto** | Cryptographic primitives | MIT / BSD-3-Clause | https://github.com/bcgit/pc-dart |
| **html & xml & charset** | HTML/XML parsing & CJK text decoding | MIT / BSD-3-Clause | https://pub.dev |
| **win32 & ffi** | Windows API interop | BSD-3-Clause | https://github.com/halildurmus/win32 |

## LGPL Notice for `libmpv-2.dll`

The Windows binary release dynamically links `libmpv-2.dll` as a separate shared library in the installation directory. Users may inspect or replace `libmpv-2.dll` with a compatible build obtained from the upstream `media-kit` / `mpv` projects in accordance with the GNU Lesser General Public License v2.1 (or later).
