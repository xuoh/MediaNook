import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;

import '../../../domain/datasources/book_speech.dart';

typedef _NativeSpeakFn =
    Int32 Function(
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Pointer<Uint8>>,
      Pointer<Uint32>,
    );
typedef _DartSpeakFn =
    int Function(
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Pointer<Uint8>>,
      Pointer<Uint32>,
    );
typedef _NativeFreeFn = Void Function(Pointer<Uint8>);
typedef _DartFreeFn = void Function(Pointer<Uint8>);

void _speechWorkerMain(List<Object?> initArgs) {
  final bootstrapPort = initArgs[0]! as SendPort;
  final libraryPath = initArgs[1]! as String;
  final idleTimeoutMs = initArgs[2]! as int;

  final commands = ReceivePort();
  _DartSpeakFn? speak;
  _DartFreeFn? release;
  String? loadError;

  try {
    final library = DynamicLibrary.open(libraryPath);
    speak = library.lookupFunction<_NativeSpeakFn, _DartSpeakFn>(
      'medianook_speech',
    );
    release = library.lookupFunction<_NativeFreeFn, _DartFreeFn>(
      'medianook_speech_free',
    );
  } catch (error) {
    loadError = error.toString();
  }

  bootstrapPort.send([commands.sendPort, loadError]);
  if (loadError != null || speak == null || release == null) {
    commands.close();
    return;
  }

  final speakFn = speak;
  final releaseFn = release;
  Timer? idleTimer;

  void resetIdleTimer() {
    idleTimer?.cancel();
    idleTimer = Timer(Duration(milliseconds: idleTimeoutMs), () {
      commands.close();
    });
  }

  resetIdleTimer();

  commands.listen((message) {
    if (message == null) {
      idleTimer?.cancel();
      commands.close();
      return;
    }
    idleTimer?.cancel();
    final request = message as List<Object?>;
    final reply = request[0]! as SendPort;
    final text = request[1] as String?;
    final voice = request[2]! as String;

    final input = text?.toNativeUtf8() ?? nullptr;
    final name = voice.toNativeUtf8();
    final out = calloc<Pointer<Uint8>>();
    final size = calloc<Uint32>();
    try {
      final status = speakFn(input, name, out, size);
      if (status < 0) {
        reply.send([
          null,
          'Windows Speech: 0x${status.toUnsigned(32).toRadixString(16)}',
        ]);
      } else {
        final bytes = Uint8List.fromList(out.value.asTypedList(size.value));
        reply.send([TransferableTypedData.fromList([bytes]), null]);
      }
    } catch (error) {
      reply.send([null, error.toString()]);
    } finally {
      releaseFn(out.value);
      calloc.free(out);
      calloc.free(size);
      malloc.free(name);
      if (input != nullptr) malloc.free(input);
      resetIdleTimer();
    }
  });
}

class WindowsBookSpeech implements BookSpeechBackend {
  WindowsBookSpeech({
    String? libraryPath,
    this.idleTimeout = const Duration(seconds: 20),
  }) : _libraryPath =
           libraryPath ??
           path.join(
             path.dirname(Platform.resolvedExecutable),
             'medianook_speech.dll',
           );

  static const _workerExitedSentinel = Object();

  final String _libraryPath;
  final Duration idleTimeout;
  Future<void> _tail = Future.value();

  Isolate? _worker;
  SendPort? _workerPort;
  ReceivePort? _exitPort;
  Completer<void>? _workerExited;
  Future<SendPort>? _spawning;
  bool _disposed = false;

  Future<SendPort> _ensureWorker() async {
    if (_disposed) {
      throw StateError('WindowsBookSpeech has been disposed');
    }
    final existing = _workerPort;
    if (existing != null) return existing;
    final inFlight = _spawning;
    if (inFlight != null) return inFlight;

    final future = _spawnWorker();
    _spawning = future;
    try {
      return await future;
    } finally {
      if (identical(_spawning, future)) {
        _spawning = null;
      }
    }
  }

  Future<SendPort> _spawnWorker() async {
    final bootstrap = ReceivePort();
    final exitPort = ReceivePort();
    final isolate = await Isolate.spawn<List<Object?>>(
      _speechWorkerMain,
      [bootstrap.sendPort, _libraryPath, idleTimeout.inMilliseconds],
      onExit: exitPort.sendPort,
      debugName: 'medianook_winrt_speech',
    );
    final exited = Completer<void>();
    exitPort.listen((_) {
      if (!exited.isCompleted) exited.complete();
      if (identical(_worker, isolate)) {
        _worker = null;
        _workerPort = null;
        _workerExited = null;
        _exitPort?.close();
        _exitPort = null;
      }
    });

    final reply = (await bootstrap.first) as List<Object?>;
    bootstrap.close();
    final sendPort = reply[0]! as SendPort;
    final loadError = reply[1] as String?;
    if (loadError != null) {
      exitPort.close();
      isolate.kill(priority: Isolate.immediate);
      throw StateError(loadError);
    }
    if (_disposed) {
      sendPort.send(null);
      exitPort.close();
      throw StateError('WindowsBookSpeech has been disposed');
    }
    _worker = isolate;
    _workerPort = sendPort;
    _exitPort = exitPort;
    _workerExited = exited;
    return sendPort;
  }

  Future<Uint8List> _invoke(String? text, String voice) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final port = await _ensureWorker();
      final exited = _workerExited;
      final reply = ReceivePort();
      final completer = Completer<Object?>();

      final replySub = reply.listen((value) {
        if (!completer.isCompleted) {
          completer.complete(value);
        }
      });

      port.send([reply.sendPort, text, voice]);

      Object? raw;
      try {
        final race = <Future<Object?>>[
          completer.future,
          if (exited != null) exited.future.then((_) => _workerExitedSentinel),
        ];
        raw = await Future.any<Object?>(race).timeout(
          const Duration(seconds: 35),
        );
      } finally {
        await replySub.cancel();
        reply.close();
      }

      if (identical(raw, _workerExitedSentinel) && attempt == 0) {
        continue;
      }
      if (identical(raw, _workerExitedSentinel)) {
        throw StateError('Windows Speech worker exited unexpectedly');
      }
      final result = raw as List<Object?>;
      final error = result[1] as String?;
      if (error != null) {
        throw StateError(error);
      }
      final data = result[0]! as TransferableTypedData;
      return data.materialize().asUint8List();
    }
    throw StateError('Windows Speech worker unavailable');
  }

  @override
  Future<List<String>> voices() async {
    final future = _tail.then((_) async {
      final bytes = await _invoke(null, '');
      return (jsonDecode(utf8.decode(bytes)) as List).cast<String>();
    });
    _tail = future.then<void>((_) {}, onError: (Object _) {});
    return future;
  }

  @override
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  ) async {
    final voice = profile.systemVoice;
    final synthesis = _tail.then((_) {
      if (token.cancelled) throw StateError('Cancelled');
      return _invoke(text, voice);
    });
    _tail = synthesis.then<void>((_) {}, onError: (Object _) {});
    return synthesis;
  }

  void dispose() {
    _disposed = true;
    final port = _workerPort;
    _workerPort = null;
    port?.send(null);
    _exitPort?.close();
    _exitPort = null;
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
  }
}
