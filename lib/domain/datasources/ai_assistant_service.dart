import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../entities/ai_assistant_entities.dart';

/// Result of testing connectivity & inference against an OpenAI-compatible model.
class AiModelTestResult {
  const AiModelTestResult({
    required this.ok,
    required this.latencyMs,
    this.replyPreview = '',
    this.error,
  });

  final bool ok;
  final int latencyMs;
  final String replyPreview;
  final String? error;
}

/// Abstracts OpenAI-compatible Chat Completion streaming, model discovery, and
/// Speech-to-Text (ASR) transcription so `dart:io` stays strictly in `lib/data/`.
abstract interface class AiChatService {
  Stream<AiStreamDelta> streamChatCompletion({
    required AiModelProfile profile,
    required List<AiChatTurnMessage> messages,
    required List<Map<String, dynamic>> tools,
    String? httpProxy,
    bool followSystemProxy = true,
    bool Function()? isCancelled,
  });

  Future<List<String>> fetchModels({
    required String baseUrl,
    required String apiKey,
    String? httpProxy,
    bool followSystemProxy = true,
  });

  Future<AiModelTestResult> testModelConnection({
    required AiModelProfile profile,
    String? httpProxy,
    bool followSystemProxy = true,
  });

  Future<String> transcribeAudio({
    required AiAsrConfig asr,
    required AiModelProfile? fallbackProfile,
    required Uint8List wavBytes,
    String? httpProxy,
    bool followSystemProxy = true,
  });
}

/// Abstracts native Windows microphone PCM WAV capture so `win32`/`ffi` stays
/// strictly isolated inside `lib/data/`.
abstract interface class AudioRecorderService {
  bool get isRecording;

  /// Emits normalized microphone RMS loudness (`0.0..1.0`) while recording.
  Stream<double> get amplitudeStream;

  Future<List<String>> listInputDevices();

  Future<void> startRecording({int deviceIndex = -1});

  /// Stops capture and returns a valid 16 kHz / 16-bit / mono PCM WAV buffer.
  Future<Uint8List> stopRecording();

  Future<void> cancelRecording();

  void dispose();
}

/// No-op recorder used in headless widget tests or non-Windows platforms.
class NoopAudioRecorderService implements AudioRecorderService {
  final StreamController<double> _ampCtrl = StreamController<double>.broadcast();
  bool _recording = false;

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get amplitudeStream => _ampCtrl.stream;

  @override
  Future<List<String>> listInputDevices() async => const ['Default Microphone'];

  @override
  Future<void> startRecording({int deviceIndex = -1}) async {
    _recording = true;
  }

  @override
  Future<Uint8List> stopRecording() async {
    _recording = false;
    return buildPcm16WavBytes(Uint8List(3200));
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
  }

  @override
  void dispose() {
    unawaited(_ampCtrl.close());
  }
}

/// Builds a standard 44-byte RIFF PCM WAV container wrapping 16-bit signed
/// little-endian PCM audio bytes (default 16 kHz mono for Whisper/ASR models).
Uint8List buildPcm16WavBytes(
  Uint8List pcmBytes, {
  int sampleRate = 16000,
  int channels = 1,
}) {
  const bitsPerSample = 16;
  final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final dataLen = pcmBytes.length;
  final totalLen = 44 + dataLen;
  final out = Uint8List(totalLen);
  final bd = ByteData.sublistView(out);

  // RIFF chunk descriptor
  out.setRange(0, 4, ascii.encode('RIFF'));
  bd.setUint32(4, 36 + dataLen, Endian.little);
  out.setRange(8, 12, ascii.encode('WAVE'));

  // fmt sub-chunk
  out.setRange(12, 16, ascii.encode('fmt '));
  bd.setUint32(16, 16, Endian.little); // PCM header size
  bd.setUint16(20, 1, Endian.little); // PCM format
  bd.setUint16(22, channels, Endian.little);
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, byteRate, Endian.little);
  bd.setUint16(32, blockAlign, Endian.little);
  bd.setUint16(34, bitsPerSample, Endian.little);

  // data sub-chunk
  out.setRange(36, 40, ascii.encode('data'));
  bd.setUint32(40, dataLen, Endian.little);
  out.setRange(44, totalLen, pcmBytes);
  return out;
}

/// Normalizes an OpenAI-compatible base URL and appends [endpointPath]
/// (e.g. `https://api.deepseek.com` + `/chat/completions` ->
/// `https://api.deepseek.com/v1/chat/completions`, while preserving an explicit
/// `/v1` or custom version path).
Uri resolveOpenAiCompatibleUri(String rawBaseUrl, String endpointPath) {
  var base = rawBaseUrl.trim();
  if (base.isEmpty) {
    throw const FormatException('AI endpoint Base URL is empty');
  }
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  final cleanEndpoint =
      endpointPath.startsWith('/') ? endpointPath : '/$endpointPath';
  if (base.endsWith(cleanEndpoint)) {
    return Uri.parse(base);
  }
  final uri = Uri.parse(base);
  final hasPathSegment = uri.pathSegments.where((s) => s.isNotEmpty).isNotEmpty;
  final joined = hasPathSegment
      ? '$base$cleanEndpoint'
      : '$base/v1$cleanEndpoint';
  return Uri.parse(joined);
}

/// Extracts the first complete speakable sentence from a streaming text buffer
/// so TTS can begin voicing assistant responses immediately with low latency.
({String sentence, String remaining})? extractCompleteSpeechSentence(
  String buffer, {
  int minLength = 12,
}) {
  if (buffer.trim().length < minLength) return null;
  final boundary = RegExp(r'[。！？!?\n]+|(?<=\.)\s+');
  final match = boundary.firstMatch(buffer);
  if (match == null) {
    if (buffer.length >= 120) {
      final comma = RegExp(r'[，,；;：:]').firstMatch(buffer.substring(40));
      if (comma != null) {
        final cut = 40 + comma.end;
        return (
          sentence: buffer.substring(0, cut).trim(),
          remaining: buffer.substring(cut).trimLeft(),
        );
      }
    }
    return null;
  }
  final cut = match.end;
  final sentence = buffer.substring(0, cut).trim();
  if (sentence.length < 2) return null;
  return (
    sentence: sentence,
    remaining: buffer.substring(cut).trimLeft(),
  );
}
