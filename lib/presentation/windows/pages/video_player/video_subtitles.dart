import 'package:media_kit/media_kit.dart';

import '../../../../domain/datasources/video_enhancements_service.dart';
import '../../../../domain/entities/video_player_entities.dart';

/// One native renderer for embedded tracks, local sidecars and online tracks.
/// ASS scripts own their layout by default. Plain subtitles use the saved
/// text defaults even when no style overrides are requested.
class VideoSubtitles {
  VideoSubtitles(this._native, this._fonts);

  final NativePlayer _native;
  final SubtitleFontSession _fonts;
  final _last = <String, String>{};
  bool _disposed = false;

  static Map<String, String> properties(VideoPlayerSettings settings) {
    final mode = settings.subtitleStyleMode;
    return {
      // The application already discovers and decodes sidecars, including CJK.
      'sub-auto': 'no',
      'embeddedfonts': 'yes',
      'sub-ass-override': switch (mode) {
        SubtitleStyleMode.original => 'no',
        SubtitleStyleMode.scaled => 'scale',
        SubtitleStyleMode.custom => 'strip',
      },
      'sub-scale': mode == SubtitleStyleMode.scaled
          ? settings.subtitleScale.toStringAsFixed(2)
          : '1.00',
      'sub-font': settings.subtitleFont,
      'sub-font-size': settings.subtitleFontSize.toStringAsFixed(1),
      'sub-color':
          '#${settings.subtitleColor.toRadixString(16).padLeft(6, '0')}',
      'sub-border-color': '#000000',
      'sub-border-size': settings.subtitleOutline.toStringAsFixed(1),
      'sub-margin-y': settings.subtitleBottomPadding.round().toString(),
    };
  }

  Future<void> apply(VideoPlayerSettings settings) async {
    if (_disposed) return;
    final next = properties(settings);
    final changes = <Future<void>>[];
    for (final entry in next.entries) {
      if (_last[entry.key] == entry.value) continue;
      _last[entry.key] = entry.value;
      changes.add(_native.setProperty(entry.key, entry.value));
    }
    await Future.wait(changes);
  }

  /// libass picks up the directory when opening a file or adding a new track.
  Future<void> prepareFonts({String? videoPath, String? subtitlePath}) async {
    final path = await _fonts.prepare(
      videoPath: videoPath,
      subtitlePath: subtitlePath,
    );
    if (!_disposed) await _native.setProperty('sub-fonts-dir', path);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _fonts.dispose();
  }
}
