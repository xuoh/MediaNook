import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_preview_frames.dart';
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bundle = String.fromEnvironment('MEDIANOOK_SPEECH_TEST_BUNDLE');
  test(
    'local preview reads distinct frames without starting playback',
    () async {
      MediaKit.ensureInitialized(libmpv: path.absolute(bundle, 'libmpv-2.dll'));
      final dir = await Directory.systemTemp.createTemp('mn_frames_');
      addTearDown(() => dir.delete(recursive: true));
      // Synthetic 4-second MPEG-4 fixture, black for 2 seconds then white.
      final file = File(path.join(dir.path, 'sample.mp4'));
      await file.writeAsBytes(
        base64Decode(
          'AAAAHGZ0eXBpc29tAAACAGlzb21pc28ybXA0MQAAAAhmcmVlAAABLG1kYXQAAAGzABAHAAABthYF'
          'GCPbfxtt/G238bbfvwAAoJGCPbfxtt/G238bbfsAAMCRgj238bbfxtt/G237AAABtl8CPgAAoJ4A'
          'AMCeAAABswAQRwAAAbYWBRgj238bbfxtt/G2378AAKCRgj238bbfxtt/G237AADAkYI9t/G238bb'
          'fxtt+wAAAbZfAj4AAKCeAADAngAAAbMAEIcAAAG2FgUYOtt/G238bbfxtt+/AACgkYOtt/G238bb'
          'fxtt+wAAwJGDrbfxtt/G238bbfsAAAG2XwI+AACgngAAwJ4AAAGzABDHAAABthYFGDrbfxtt/G23'
          '8bbfvwAAoJGDrbfxtt/G238bbfsAAMCRg6238bbfxtt/G237AAABtl8CPgAAoJ4AAMCeAAADS21v'
          'b3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAA+gAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAA'
          'AAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAKa'
          'dHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAA+gAAAAAAAAAAAAAAAAAAAAAAABAAAA'
          'AAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAABAAAAAJAAAAAAAJGVkdHMAAAAcZWxzdAAA'
          'AAAAAAABAAAPoAAAAAAAAQAAAAACEm1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAQAAAAQAAVcQA'
          'AAAAAC1oZGxyAAAAAAAAAAB2aWRlAAAAAAAAAAAAAAAAVmlkZW9IYW5kbGVyAAAAAb1taW5mAAAA'
          'FHZtaGQAAAABAAAAAAAAAAAAAAAkZGluZgAAABxkcmVmAAAAAAAAAAEAAAAMdXJsIAAAAAEAAAF9'
          'c3RibAAAANlzdHNkAAAAAAAAAAEAAADJbXA0dgAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAABAACQA'
          'SAAAAEgAAAAAAAAAAQpMYXZjIG1wZWc0AAAAAAAAAAAAAAAAAAAAAAAAAAAAABj//wAAAE9lc2Rz'
          'AAAAAAOAgIA+AAEABICAgDAgEQAAAAADDUAAAAJIBYCAgB4AAAGwAQAAAbWJEwAAAQAAAAEgAMSN'
          'iAAVAgQElEMGgICAAQIAAAAQcGFzcAAAAAEAAAABAAAAFGJ0cnQAAAAAAAMNQAAAAkgAAAAYc3R0'
          'cwAAAAAAAAABAAAACAAAIAAAAAAgc3RzcwAAAAAAAAAEAAAAAQAAAAMAAAAFAAAABwAAABxzdHNj'
          'AAAAAAAAAAEAAAABAAAACAAAAAEAAAA0c3RzegAAAAAAAAAAAAAACAAAADoAAAAPAAAAOgAAAA8A'
          'AAA6AAAADwAAADoAAAAPAAAAFHN0Y28AAAAAAAAAAQAAACwAAAA9dWR0YQAAADVtZXRhAAAAAAAA'
          'ACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAAAhpbHN0',
        ),
      );
      final frames = VideoPreviewFrames(file.path);
      try {
        final a = await frames.at(const Duration(seconds: 1));
        final b = await frames.at(const Duration(seconds: 3));
        expect(a, isNotNull);
        expect(b, isNotNull);
        expect(a, isNot(orderedEquals(b!)));
        expect(await frames.at(const Duration(seconds: 1)), same(a));
      } finally {
        await frames.dispose();
      }
    },
    skip: !Platform.isWindows || bundle.isEmpty,
  );
}
