import 'dart:async';

import 'package:path/path.dart' as p;

import '../../core/constants/media_constants.dart';
import '../entities/media_enums.dart';

/// Role of an independently spawned MediaNook desktop sub-window.
enum DetachedWindowRole {
  reader('reader'),
  player('player');

  const DetachedWindowRole(this.value);
  final String value;

  static DetachedWindowRole? tryFromValue(String raw) {
    for (final r in DetachedWindowRole.values) {
      if (r.value == raw) return r;
    }
    return null;
  }
}

/// Optional screen-tiling placement when opening side-by-side comparison windows.
enum DetachedWindowSide {
  normal('normal'),
  leftHalf('left'),
  rightHalf('right');

  const DetachedWindowSide(this.value);
  final String value;

  static DetachedWindowSide fromValue(String? raw) =>
      DetachedWindowSide.values.firstWhere(
        (s) => s.value == raw,
        orElse: () => DetachedWindowSide.normal,
      );
}

/// Typed launch specification passed across process boundaries via CLI flags
/// (`--window-role=... --item-uuid=... --chapter-index=... --side=...`).
class DetachedWindowLaunchSpec {
  const DetachedWindowLaunchSpec({
    required this.role,
    required this.itemUuid,
    this.chapterIndex = 0,
    this.side = DetachedWindowSide.normal,
  });

  final DetachedWindowRole role;
  final String itemUuid;
  final int chapterIndex;
  final DetachedWindowSide side;

  List<String> toCliArgs() => [
        '--window-role=${role.value}',
        '--item-uuid=$itemUuid',
        if (chapterIndex > 0) '--chapter-index=$chapterIndex',
        if (side != DetachedWindowSide.normal) '--side=${side.value}',
      ];

  static DetachedWindowLaunchSpec? tryParse(List<String> args) {
    DetachedWindowRole? role;
    String? itemUuid;
    var chapterIndex = 0;
    var side = DetachedWindowSide.normal;

    for (final raw in args) {
      final arg = raw.trim();
      if (arg.startsWith('--window-role=')) {
        role = DetachedWindowRole.tryFromValue(
          arg.substring('--window-role='.length).trim(),
        );
      } else if (arg.startsWith('--item-uuid=')) {
        itemUuid = arg.substring('--item-uuid='.length).trim();
      } else if (arg.startsWith('--chapter-index=')) {
        chapterIndex =
            int.tryParse(arg.substring('--chapter-index='.length).trim()) ?? 0;
      } else if (arg.startsWith('--side=')) {
        side = DetachedWindowSide.fromValue(
          arg.substring('--side='.length).trim(),
        );
      }
    }
    if (role == null || itemUuid == null || itemUuid.isEmpty) {
      return null;
    }
    return DetachedWindowLaunchSpec(
      role: role,
      itemUuid: itemUuid,
      chapterIndex: chapterIndex < 0 ? 0 : chapterIndex,
      side: side,
    );
  }
}

/// Native system tray menu actions emitted by the Windows runner.
enum DesktopTrayAction {
  showWindow,
  playPause,
  previous,
  next,
  exit,
}

/// Localized labels synced to the native Win32 system tray context menu.
class DesktopTrayLabels {
  const DesktopTrayLabels({
    required this.showWindow,
    required this.playPause,
    required this.previous,
    required this.next,
    required this.exit,
  });

  final String showWindow;
  final String playPause;
  final String previous;
  final String next;
  final String exit;

  Map<String, String> toMap() => {
        'show': showWindow,
        'playPause': playPause,
        'previous': previous,
        'next': next,
        'exit': exit,
      };
}

/// Outcome of an on-demand release update check.
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.releaseUrl,
    this.releaseNotes,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String? releaseUrl;
  final String? releaseNotes;
}

/// Classification of a local file path passed via double-click / "Open With" /
/// command-line arguments so MediaNook can open it directly without requiring
/// a full library scan first.
class DirectLaunchClassification {
  const DirectLaunchClassification({
    required this.sourceRoot,
    required this.relativePath,
    required this.mediaType,
    required this.subType,
    required this.title,
    required this.extension,
  });

  final String sourceRoot;
  final String relativePath;
  final MediaType mediaType;
  final MediaSubType subType;
  final String title;
  final String extension;
}

/// Parses a local file path passed via CLI / Explorer file association and
/// returns its normalized `(sourceRoot, relativePath, mediaType, subType, title)`
/// descriptor, or `null` if the extension is not a supported direct-launch media
/// file (or if the argument looks like a CLI flag such as `--flag`).
DirectLaunchClassification? classifyDirectLaunchFile(String rawPath) {
  final trimmed = rawPath.trim().replaceAll('"', '');
  if (trimmed.isEmpty || trimmed.startsWith('-')) return null;

  final ext = p.extension(trimmed).toLowerCase();
  if (ext.isEmpty) return null;

  final dir = p.dirname(trimmed);
  final fileName = p.basename(trimmed);
  if (dir.isEmpty || fileName.isEmpty || dir == trimmed) return null;
  final title = p.basenameWithoutExtension(fileName).trim().isNotEmpty
      ? p.basenameWithoutExtension(fileName).trim()
      : fileName;

  if (MediaConstants.bookExtensions.contains(ext)) {
    final subType = switch (ext) {
      '.pdf' => MediaSubType.pdf,
      '.epub' => MediaSubType.epub,
      '.mobi' => MediaSubType.mobi,
      '.azw3' => MediaSubType.azw3,
      _ => MediaSubType.txt,
    };
    return DirectLaunchClassification(
      sourceRoot: dir,
      relativePath: fileName,
      mediaType: MediaType.book,
      subType: subType,
      title: title,
      extension: ext,
    );
  }
  if (MediaConstants.comicArchiveExtensions.contains(ext)) {
    return DirectLaunchClassification(
      sourceRoot: dir,
      relativePath: fileName,
      mediaType: MediaType.comic,
      subType: MediaSubType.comicSingle,
      title: title,
      extension: ext,
    );
  }
  if (MediaConstants.videoExtensions.contains(ext)) {
    return DirectLaunchClassification(
      sourceRoot: dir,
      relativePath: fileName,
      mediaType: MediaType.video,
      subType: MediaSubType.videoSingle,
      title: title,
      extension: ext,
    );
  }
  if (MediaConstants.audioExtensions.contains(ext)) {
    return DirectLaunchClassification(
      sourceRoot: dir,
      relativePath: fileName,
      mediaType: MediaType.audio,
      subType: MediaSubType.audioSingle,
      title: title,
      extension: ext,
    );
  }
  return null;
}

/// Compares two semantic version strings (e.g. `4.13.0` vs `v4.14.0+65`).
/// Returns `< 0` if [a] < [b], `0` if equal, `> 0` if [a] > [b].
int compareSemanticVersions(String a, String b) {
  List<int> parseCore(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    clean = clean.split('+').first.split('-').first;
    final parts = clean.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0,
    );
  }

  final pa = parseCore(a);
  final pb = parseCore(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  final aPre = a.split('+').first.contains('-');
  final bPre = b.split('+').first.contains('-');
  if (aPre != bPre) return aPre ? -1 : 1;
  return 0;
}

final RegExp _bearerPattern = RegExp(
  r'Bearer\s+[A-Za-z0-9._~+/=-]{6,}',
  caseSensitive: false,
);
final RegExp _basicAuthPattern = RegExp(
  r'Basic\s+[A-Za-z0-9+/=]{6,}',
  caseSensitive: false,
);
final RegExp _dpapiTokenPattern = RegExp(r'dpapi:[A-Za-z0-9+/=]+');
final RegExp _secretFieldPattern = RegExp(
  r'(api[_-]?key|password|token|secret)\s*[:=]\s*[^\s,&"}]+',
  caseSensitive: false,
);

/// Redacts credentials, bearer/basic auth headers, and DPAPI blobs before
/// writing diagnostic crash logs to disk.
String sanitizeLogMessage(String raw) {
  return raw
      .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
      .replaceAll(_basicAuthPattern, 'Basic [REDACTED]')
      .replaceAll(_dpapiTokenPattern, 'dpapi:[REDACTED]')
      .replaceAllMapped(
        _secretFieldPattern,
        (m) => '${m.group(1)}=[REDACTED]',
      );
}

/// Abstracts native Windows desktop integration (CLI / single-instance file
/// forwarding, system tray control, rotating crash logs, and optional on-demand
/// update checks), keeping `dart:io` and Win32 channels strictly isolated inside
/// `lib/data/`.
abstract interface class DesktopHostService {
  /// File/directory arguments passed when the process first launched.
  List<String> get initialLaunchArgs;

  /// Stream of file/directory paths forwarded from subsequent single-instance
  /// launches (double-click / Explorer "Open With" / CLI).
  Stream<List<String>> get externalLaunchFiles;

  /// Stream of native Windows system tray menu & icon click events.
  Stream<DesktopTrayAction> get trayActions;

  /// Directory containing rotating diagnostic crash logs.
  String get logDirectoryPath;

  /// Active diagnostic log file path.
  String get logFilePath;

  Future<void> updateTrayState({
    required bool visible,
    required String tooltip,
    required bool isPlaying,
    required DesktopTrayLabels labels,
  });

  Future<void> hideToTray();

  Future<void> restoreFromTray();

  Future<void> exitApplication();

  Future<void> writeLog(
    String level,
    String source,
    String message, [
    StackTrace? stackTrace,
  ]);

  Future<String> readRecentLogTail({int maxBytes = 64 * 1024});

  Future<void> openLogsFolder();

  Future<void> openExternalUrl(String url);

  /// On-demand check against a GitHub `owner/repo` slug or custom JSON URL.
  Future<AppUpdateCheckResult> checkForUpdate({
    required String currentVersion,
    required String source,
    String? httpProxy,
    bool followSystemProxy = true,
  });

  /// Launches an independent MediaNook reader or player desktop window.
  Future<bool> openDetachedWindow(DetachedWindowLaunchSpec spec);

  void dispose();
}

/// Lightweight no-op implementation used in headless widget tests or when no
/// platform override is attached.
class NoopDesktopHostService implements DesktopHostService {
  NoopDesktopHostService({this.initialLaunchArgs = const []});

  @override
  final List<String> initialLaunchArgs;

  final StreamController<List<String>> _launchCtrl =
      StreamController<List<String>>.broadcast();
  final StreamController<DesktopTrayAction> _trayCtrl =
      StreamController<DesktopTrayAction>.broadcast();
  final List<String> _logs = [];

  @override
  Stream<List<String>> get externalLaunchFiles => _launchCtrl.stream;

  @override
  Stream<DesktopTrayAction> get trayActions => _trayCtrl.stream;

  @override
  String get logDirectoryPath => '';

  @override
  String get logFilePath => '';

  bool lastTrayVisible = false;
  String lastTrayTooltip = '';
  bool hiddenToTray = false;
  bool exited = false;
  final List<DetachedWindowLaunchSpec> launchedDetachedWindows = [];

  void emitLaunchFilesForTest(List<String> paths) => _launchCtrl.add(paths);

  void emitTrayActionForTest(DesktopTrayAction action) => _trayCtrl.add(action);

  @override
  Future<void> updateTrayState({
    required bool visible,
    required String tooltip,
    required bool isPlaying,
    required DesktopTrayLabels labels,
  }) async {
    lastTrayVisible = visible;
    lastTrayTooltip = tooltip;
  }

  @override
  Future<void> hideToTray() async {
    hiddenToTray = true;
    lastTrayVisible = true;
  }

  @override
  Future<void> restoreFromTray() async {
    hiddenToTray = false;
  }

  @override
  Future<void> exitApplication() async {
    exited = true;
  }

  @override
  Future<void> writeLog(
    String level,
    String source,
    String message, [
    StackTrace? stackTrace,
  ]) async {
    final safe = sanitizeLogMessage(message);
    _logs.add('[$level] [$source] $safe${stackTrace != null ? '\n$stackTrace' : ''}');
  }

  @override
  Future<String> readRecentLogTail({int maxBytes = 64 * 1024}) async =>
      _logs.join('\n');

  @override
  Future<void> openLogsFolder() async {}

  @override
  Future<void> openExternalUrl(String url) async {}

  @override
  Future<AppUpdateCheckResult> checkForUpdate({
    required String currentVersion,
    required String source,
    String? httpProxy,
    bool followSystemProxy = true,
  }) async {
    return AppUpdateCheckResult(
      currentVersion: currentVersion,
      latestVersion: currentVersion,
      hasUpdate: false,
    );
  }

  @override
  Future<bool> openDetachedWindow(DetachedWindowLaunchSpec spec) async {
    launchedDetachedWindows.add(spec);
    return true;
  }

  @override
  void dispose() {
    unawaited(_launchCtrl.close());
    unawaited(_trayCtrl.close());
  }
}
