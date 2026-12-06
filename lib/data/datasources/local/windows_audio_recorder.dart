import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../../domain/datasources/ai_assistant_service.dart';

/// Native Windows microphone recorder built directly on `winmm.dll` (`waveIn*`).
///
/// Uses `CALLBACK_NULL` with a Dart `Timer.periodic` polling loop over circular
/// `WAVEHDR` buffers (`WHDR_DONE`) so OS audio threads NEVER invoke Dart FFI
/// callbacks on unattached threads — zero isolate crashes, zero extra plugins.
class WindowsAudioRecorder implements AudioRecorderService {
  static const int _sampleRate = 16000;
  static const int _channels = 1;
  static const int _bitsPerSample = 16;
  static const int _bufferCount = 4;
  static const int _bufferBytes = 3200; // 100 ms of 16 kHz / 16-bit mono PCM
  static const int _waveMapperDeviceId = 0xFFFFFFFF;
  static const int _waveFormatPcm = 1;
  static const int _whdrDone = 0x00000001;
  static const int _whdrPrepared = 0x00000002;
  static const int _mmsysErrNoError = 0;

  final StreamController<double> _amplitudeCtrl =
      StreamController<double>.broadcast();
  final BytesBuilder _pcmAccumulator = BytesBuilder(copy: false);

  HWAVEIN? _hWaveIn;
  final List<Pointer<WAVEHDR>> _headers = <Pointer<WAVEHDR>>[];
  final List<Pointer<Uint8>> _buffers = <Pointer<Uint8>>[];
  Timer? _pollTimer;
  bool _recording = false;
  bool _disposed = false;

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get amplitudeStream => _amplitudeCtrl.stream;

  @override
  Future<List<String>> listInputDevices() async {
    if (!Platform.isWindows) return const <String>[];
    final count = waveInGetNumDevs();
    if (count <= 0) return const <String>[];
    final devices = <String>[];
    final pCaps = calloc<WAVEINCAPS>();
    try {
      for (var i = 0; i < count; i++) {
        final res = waveInGetDevCaps(i, pCaps, sizeOf<WAVEINCAPS>());
        if (res == _mmsysErrNoError) {
          final name = pCaps.ref.szPname.trim();
          devices.add(name.isNotEmpty ? name : 'Microphone #${i + 1}');
        } else {
          devices.add('Microphone #${i + 1}');
        }
      }
    } finally {
      calloc.free(pCaps);
    }
    return devices;
  }

  @override
  Future<void> startRecording({int deviceIndex = -1}) async {
    if (_disposed) {
      throw StateError('AudioRecorderService has been disposed.');
    }
    if (!Platform.isWindows) {
      throw UnsupportedError('WindowsAudioRecorder requires Windows.');
    }
    if (_recording) {
      await cancelRecording();
    }

    _pcmAccumulator.clear();
    final phwi = calloc<Pointer>();
    final pwfx = calloc<WAVEFORMATEX>();
    try {
      const blockAlign = _channels * (_bitsPerSample ~/ 8);
      pwfx.ref.wFormatTag = _waveFormatPcm;
      pwfx.ref.nChannels = _channels;
      pwfx.ref.nSamplesPerSec = _sampleRate;
      pwfx.ref.nAvgBytesPerSec = _sampleRate * blockAlign;
      pwfx.ref.nBlockAlign = blockAlign;
      pwfx.ref.wBitsPerSample = _bitsPerSample;
      pwfx.ref.cbSize = 0;

      final deviceCount = waveInGetNumDevs();
      final effectiveDeviceId =
          (deviceIndex >= 0 && deviceIndex < deviceCount)
              ? deviceIndex
              : _waveMapperDeviceId;

      final openRes = waveInOpen(
        phwi,
        effectiveDeviceId,
        pwfx,
        null,
        null,
        CALLBACK_NULL,
      );
      if (openRes != _mmsysErrNoError) {
        throw StateError(
          'Failed to open microphone (winmm error $openRes). Check Windows microphone permission.',
        );
      }
      final handle = HWAVEIN(phwi.value);
      _hWaveIn = handle;

      for (var i = 0; i < _bufferCount; i++) {
        final pBuf = calloc<Uint8>(_bufferBytes);
        final pHdr = calloc<WAVEHDR>();
        pHdr.ref.lpData = PSTR(pBuf.cast<Utf8>());
        pHdr.ref.dwBufferLength = _bufferBytes;
        pHdr.ref.dwBytesRecorded = 0;
        pHdr.ref.dwUser = i;
        pHdr.ref.dwFlags = 0;
        pHdr.ref.dwLoops = 0;
        _buffers.add(pBuf);
        _headers.add(pHdr);

        final prepRes = waveInPrepareHeader(handle, pHdr, sizeOf<WAVEHDR>());
        if (prepRes != _mmsysErrNoError) {
          _cleanupNative();
          throw StateError('waveInPrepareHeader failed (error $prepRes).');
        }
        final addRes = waveInAddBuffer(handle, pHdr, sizeOf<WAVEHDR>());
        if (addRes != _mmsysErrNoError) {
          _cleanupNative();
          throw StateError('waveInAddBuffer failed (error $addRes).');
        }
      }

      final startRes = waveInStart(handle);
      if (startRes != _mmsysErrNoError) {
        _cleanupNative();
        throw StateError('waveInStart failed (error $startRes).');
      }

      _recording = true;
      _pollTimer = Timer.periodic(
        const Duration(milliseconds: 40),
        (_) => _drainCompletedBuffers(requeue: true),
      );
    } finally {
      calloc.free(phwi);
      calloc.free(pwfx);
    }
  }

  @override
  Future<Uint8List> stopRecording() async {
    if (!_recording) {
      return buildPcm16WavBytes(Uint8List(0));
    }
    _recording = false;
    _pollTimer?.cancel();
    _pollTimer = null;

    final handle = _hWaveIn;
    if (handle != null) {
      try {
        waveInStop(handle);
        waveInReset(handle);
      } catch (_) {}
      _drainCompletedBuffers(requeue: false);
    }
    _cleanupNative();

    if (!_amplitudeCtrl.isClosed) {
      _amplitudeCtrl.add(0.0);
    }

    final pcmBytes = _pcmAccumulator.takeBytes();
    return buildPcm16WavBytes(
      pcmBytes,
      sampleRate: _sampleRate,
      channels: _channels,
    );
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
    _pollTimer?.cancel();
    _pollTimer = null;

    final handle = _hWaveIn;
    if (handle != null) {
      try {
        waveInStop(handle);
        waveInReset(handle);
      } catch (_) {}
    }
    _cleanupNative();
    _pcmAccumulator.clear();
    if (!_amplitudeCtrl.isClosed) {
      _amplitudeCtrl.add(0.0);
    }
  }

  void _drainCompletedBuffers({required bool requeue}) {
    final handle = _hWaveIn;
    if (handle == null) return;
    double latestRms = 0.0;
    var drainedAny = false;

    for (var i = 0; i < _headers.length; i++) {
      final pHdr = _headers[i];
      final flags = pHdr.ref.dwFlags;
      if ((flags & _whdrDone) == 0) continue;

      final recorded = pHdr.ref.dwBytesRecorded.clamp(0, _bufferBytes);
      if (recorded > 0) {
        final chunk = Uint8List.fromList(_buffers[i].asTypedList(recorded));
        _pcmAccumulator.add(chunk);
        latestRms = _computeNormalizedRms(chunk);
        drainedAny = true;
      }

      if (requeue && _recording) {
        pHdr.ref.dwBytesRecorded = 0;
        pHdr.ref.dwFlags = flags & ~_whdrDone;
        waveInAddBuffer(handle, pHdr, sizeOf<WAVEHDR>());
      }
    }

    if (drainedAny && !_amplitudeCtrl.isClosed) {
      _amplitudeCtrl.add(latestRms);
    }
  }

  static double _computeNormalizedRms(Uint8List pcm16Bytes) {
    final sampleCount = pcm16Bytes.length ~/ 2;
    if (sampleCount == 0) return 0.0;
    final bd = ByteData.sublistView(pcm16Bytes);
    var sumSquares = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final s = bd.getInt16(i * 2, Endian.little) / 32768.0;
      sumSquares += s * s;
    }
    final rms = math.sqrt(sumSquares / sampleCount);
    // Boost subtle speech amplitudes smoothly for visual waveform bars.
    return (rms * 3.8).clamp(0.0, 1.0);
  }

  void _cleanupNative() {
    final handle = _hWaveIn;
    _hWaveIn = null;

    if (handle != null) {
      for (final pHdr in _headers) {
        try {
          if ((pHdr.ref.dwFlags & _whdrPrepared) != 0) {
            waveInUnprepareHeader(handle, pHdr, sizeOf<WAVEHDR>());
          }
        } catch (_) {}
      }
      try {
        waveInClose(handle);
      } catch (_) {}
    }

    for (final pHdr in _headers) {
      calloc.free(pHdr);
    }
    _headers.clear();

    for (final pBuf in _buffers) {
      calloc.free(pBuf);
    }
    _buffers.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(cancelRecording());
    if (!_amplitudeCtrl.isClosed) {
      unawaited(_amplitudeCtrl.close());
    }
  }
}
