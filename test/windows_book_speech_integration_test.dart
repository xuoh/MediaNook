import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_nook/application/book_reader/tts_playback_controller.dart';
import 'package:media_nook/data/datasources/local/windows_book_speech.dart';
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bundle = String.fromEnvironment('MEDIANOOK_SPEECH_TEST_BUNDLE');

  test('WinRT voices and WAV bytes play through media_kit', () async {
    MediaKit.ensureInitialized(libmpv: path.absolute(bundle, 'libmpv-2.dll'));
    final backend = WindowsBookSpeech(
      libraryPath: path.absolute(bundle, 'medianook_speech.dll'),
    );
    try {
      final voices = await backend.voices();
      expect(voices, isNotEmpty);
      final bytes = await backend.synthesize(
        'Book speech test.',
        SpeechProfile(systemVoice: voices.first),
        SpeechCancellation(),
      );
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(String.fromCharCodes(bytes.skip(8).take(4)), 'WAVE');

      final container = ProviderContainer();
      final output = container.read(speechOutputProvider)();
      final result = Completer<void>();
      final errors = output.errors.listen((_) {
        if (!result.isCompleted) {
          result.completeError(StateError('Playback failed'));
        }
      });
      final completed = output.completed.where((value) => value).listen((_) {
        if (!result.isCompleted) result.complete();
      });
      final played = expectLater(
        result.future.timeout(const Duration(seconds: 12)),
        completes,
      );
      try {
        await output.open(bytes);
        await output.setVolume(0);
        await output.play();
        await played;
      } finally {
        await errors.cancel();
        await completed.cancel();
        await output.dispose();
        container.dispose();
      }
    } finally {
      backend.dispose();
    }
  }, skip: bundle.isEmpty);
}
