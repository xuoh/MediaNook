import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:media_kit/media_kit.dart';
import 'package:media_nook/data/datasources/local/subtitle_font_session.dart';
import 'package:media_nook/data/datasources/remote/subtitle_client.dart';
import 'package:media_nook/domain/entities/video_player_entities.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_subtitles.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bundle = String.fromEnvironment('MEDIANOOK_SPEECH_TEST_BUNDLE');

  test('existing preferences keep text defaults without overriding ASS', () {
    final legacy = VideoPlayerSettings.fromJson({
      'subtitleFontSize': 42.0,
      'subtitleBottomPadding': 50.0,
    });
    expect(legacy.subtitleStyleMode, SubtitleStyleMode.original);
    expect(VideoSubtitles.properties(legacy)['sub-ass-override'], 'no');
    expect(VideoSubtitles.properties(legacy)['sub-font-size'], '42.0');
    expect(VideoSubtitles.properties(legacy)['sub-margin-y'], '50');
    final saved = legacy.copyWith(
      subtitleStyleMode: SubtitleStyleMode.scaled,
      subtitleScale: 1.5,
      subtitleOutline: 3.5,
      subtitleColor: 0x00FF66,
      subtitleFont: 'SimSun',
    );
    final restored = VideoPlayerSettings.fromJson(saved.toJson());
    expect(restored.toJson(), saved.toJson());
    expect(VideoSubtitles.properties(restored)['sub-color'], '#00ff66');
    expect(VideoSubtitles.properties(restored)['sub-scale'], '1.50');
    final custom = restored.copyWith(
      subtitleStyleMode: SubtitleStyleMode.custom,
    );
    expect(VideoSubtitles.properties(custom)['sub-scale'], '1.00');
    expect(VideoSubtitles.properties(custom)['sub-ass-override'], 'strip');
    final unknown = VideoPlayerSettings.fromJson({
      'subtitleStyleMode': 'future',
      'subtitleScale': 30,
      'subtitleOutline': -5,
    });
    expect(unknown.subtitleStyleMode, SubtitleStyleMode.original);
    expect(unknown.subtitleScale, 2);
    expect(unknown.subtitleOutline, 0);
  });

  test(
    'session isolates font files, reuses and removes the temporary copies',
    () async {
      final dir = await Directory.systemTemp.createTemp('mn_font_test_');
      addTearDown(() => dir.delete(recursive: true));
      final session = LocalSubtitleFontSession();
      addTearDown(session.dispose);
      for (final name in [
        'a.TTF',
        'Fonts/a.ttc',
        'Subs/a.otf',
        'Subs/Fonts/b.otc',
        'video.mkv',
        'ignore.txt',
        'Subs/video.ass',
      ]) {
        final file = await File(p.join(dir.path, name)).create(recursive: true);
        await file.writeAsString(name);
      }
      final video = p.join(dir.path, 'video.mkv');
      final subtitle = p.join(dir.path, 'Subs/video.ass');
      final prepared = await session.prepare(
        videoPath: video,
        subtitlePath: subtitle,
      );
      final staged = Directory(prepared);
      expect(prepared, isNotEmpty);
      final copies = await staged.list().toList();
      expect(
        copies.map((f) => p.extension(f.path).toLowerCase()),
        unorderedEquals(['.ttf', '.ttc', '.otf', '.otc']),
      );
      expect(
        await session.prepare(videoPath: video, subtitlePath: subtitle),
        prepared,
      );
      expect(await session.prepare(), isEmpty);
      expect(await staged.exists(), isFalse);
      final last = await session.prepare(videoPath: video);
      await session.dispose();
      expect(await Directory(last).exists(), isFalse);
      expect(await File(video).readAsString(), 'video.mkv');
      expect(await File(p.join(dir.path, 'a.TTF')).exists(), isTrue);
    },
  );

  test('Windows renders embedded and sidecar ASS with local fonts and live style changes', () async {
    MediaKit.ensureInitialized(libmpv: p.absolute(bundle, 'libmpv-2.dll'));
    final dir = await Directory.systemTemp.createTemp('mn_sub_test_');
    addTearDown(() => dir.delete(recursive: true));
    final video = File(p.join(dir.path, 'sample.mkv'));
    await video.writeAsBytes(gzip.decode(base64Decode(_video)));
    final font = File(p.join(dir.path, 'blocks.ttf'));
    await font.writeAsBytes(gzip.decode(base64Decode(_font)));
    final player = Player(
      configuration: const PlayerConfiguration(
        vo: 'null',
        libass: true,
        protocolWhitelist: ['file', 'data'],
      ),
    );
    final native = player.platform as NativePlayer;
    final client = LocalAndOnlineSubtitleClient();
    final renderer = VideoSubtitles(native, client.createFontSession());
    addTearDown(() async {
      await player.dispose();
      await renderer.dispose();
    });
    await native.setProperty('vid', 'auto');
    await native.setProperty('ao', 'null');
    const original = VideoPlayerSettings(
      subtitleColor: 0xFF0000,
      subtitleFontSize: 50,
    );
    await renderer.apply(original);
    await renderer.prepareFonts(videoPath: video.path);
    await player.open(Media(video.path), play: false);
    for (var i = 0; i < 100 && player.state.duration == Duration.zero; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    await player.seek(const Duration(seconds: 1));

    // The test font maps X to a solid square. Fallback fonts draw thin
    // diagonals and cannot meet these pixel counts, even in the right color.
    Future<void> expectPixels({
      int green = 0,
      int blue = 0,
      int red = 0,
    }) async {
      var g = 0, b = 0, r = 0;
      for (var i = 0; i < 25; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        final bytes = await player.screenshot(
          format: 'image/png',
          includeLibassSubtitles: true,
        );
        if (bytes == null) continue;
        final image = img.decodePng(bytes)!;
        g = 0;
        b = 0;
        r = 0;
        for (final pixel in image) {
          if (pixel.y < 130 && pixel.g > 180 && pixel.r < 100) g++;
          if (pixel.y < 130 && pixel.b > 180 && pixel.r < 100) b++;
          if (pixel.y > 230 && pixel.r > 155 && pixel.g < 100) r++;
        }
        if (g >= green && b >= blue && r >= red) return;
      }
      fail(
        'Wanted >= ($green, $blue, $red) green/blue top and red bottom pixels, got ($g, $b, $r)',
      );
    }

    await expectPixels(green: 2800);
    await renderer.apply(
      original.copyWith(
        subtitleStyleMode: SubtitleStyleMode.scaled,
        subtitleScale: 1.5,
      ),
    );
    await expectPixels(green: 6200);
    await renderer.apply(
      original.copyWith(subtitleStyleMode: SubtitleStyleMode.custom),
    );
    await expectPixels(red: 60);
    await renderer.apply(original);
    await expectPixels(green: 2800);

    // The second embedded track references a different font that only
    // exists as an MKV attachment.
    final packed = player.state.tracks.subtitle.firstWhere((t) => t.id == '2');
    await player.setSubtitleTrack(packed);
    await expectPixels(blue: 2800);
    await player.setSubtitleTrack(SubtitleTrack.no());
    final folder = await Directory(p.join(dir.path, 'Subs')).create();
    await font.rename(p.join(folder.path, 'blocks.ttf'));
    final file = File(p.join(folder.path, 'sample.ass'));
    await file.writeAsString(_ass.replaceFirst('&H0000FF00', '&H00FF0000'));
    final sub = (await client.discoverLocalSubtitles(video.path)).first;
    final text = await client.readLocalSubtitleText(sub.nativePath);
    await renderer.prepareFonts(
      videoPath: video.path,
      subtitlePath: sub.nativePath,
    );
    await player.setSubtitleTrack(SubtitleTrack.data(text!, title: 'sidecar'));
    await expectPixels(blue: 2800);
    await renderer.apply(
      original.copyWith(subtitleStyleMode: SubtitleStyleMode.custom),
    );
    await expectPixels(red: 60);
    await renderer.apply(original);
    await expectPixels(blue: 2800);
    await player.setSubtitleTrack(
      SubtitleTrack.data('1\n00:00:00,000 --> 00:00:05,000\nXXX\n'),
    );
    await expectPixels(red: 60);
  }, skip: !Platform.isWindows || bundle.isEmpty);
}

// Five seconds of synthetic black MPEG-4 video with _ass as the default
// Matroska track and a blue second track with its own font attachment.
// Both generated TrueType fonts contain a single square glyph.
const _ass = '''[Script Info]
ScriptType: v4.00+
PlayResX: 640
PlayResY: 360
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,MN Blocks,40,&H0000FF00,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,8,10,10,16,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:05.00,Default,,0,0,0,,XXX
''';
const _video =
    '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'
    'g/snJFKmw7rGfjhYMUOjMLZhxp9pZ0/vIhwAAA==';
const _font =
    'H4sIAAAAAAAC/4VRPUvDUBQ9yYuxSlErDh2jiIogflCkoFCodGyFdqmThjZtoakt/YC4iEMHJ/EX'
    'uBf9CY4iDv4IB0H/QDcxnpfEkhbBC+/ec+49772TPCgAZnEFAeO4sL2XSWYcQNlg96zUMFuI4p78'
    'ljxRtS8q64VEgvyVPF6zzPLO453ED1z7NTb0tFghfudarTW6jugTQblm0u1myeR5kj9J3jCdFjTo'
    '5BFy49xsWN83ToZc7n9uNTtdpKReleevQXrlOhm0h6fzh0MI8SmnH0dblXAVhjBkgQo/FNlzk8zS'
    'TZlTBeOheB2VbvyJiskQos+/MEXF/zF2eorBUkQx8GDgZUJvBM4wultwLTErXtWkgtl3V3RdP7uD'
    '0E3R33u9r+f+3dhyTOKvN++FLwOtgpmRQxXTZD4WiGAhwFpIo3t9OtGkchHxAKuYw2aABRXJAGsh'
    'jS772ZyR5svXO3mr2rPNdjbnU2SR43elYaOJEuroIA8LVfTYMdH25uHpX68yHnJ+APwAHo+/HNQC'
    'AAA=';
