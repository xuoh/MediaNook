import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/system_media_control_service.dart';
import '../providers/app_providers.dart';
import '../book_reader/tts_playback_controller.dart';
import 'audio_playback_controller.dart';

/// Foreground playback handler registered by modal cinema routes (such as
/// [VideoPlayerPage]) while active so hardware media keys and Windows SMTC
/// control the foreground video rather than the paused background audio queue.
class ForegroundMediaDelegate {
  const ForegroundMediaDelegate({
    required this.onPlay,
    required this.onPause,
    required this.onTogglePlayPause,
    this.onStop,
    this.onNext,
    this.onPrevious,
  });

  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onTogglePlayPause;
  final Future<void> Function()? onStop;
  final Future<void> Function()? onNext;
  final Future<void> Function()? onPrevious;
}

/// Root navigation delegate handling mouse side buttons (`XButton1`/`XButton2`),
/// `Alt+←`/`Alt+→`, and Win32 `APPCOMMAND_BROWSER_BACKWARD`/`FORWARD`.
class DesktopNavigationDelegate {
  const DesktopNavigationDelegate({
    required this.onBack,
    required this.onForward,
  });

  final bool Function() onBack;
  final bool Function() onForward;
}

/// Coordinates Windows 10/11 SMTC metadata updates, hardware multimedia keys,
/// and Back/Forward navigation commands with duplicate-event suppression.
class SystemMediaCoordinator {
  SystemMediaCoordinator({
    required this.service,
    required this.readAudioController,
    required this.readAudioState,
    this.speechControls,
    this.speechMetadata,
    DateTime Function()? clock,
    this.dedupWindow = const Duration(milliseconds: 160),
  }) : _clock = clock ?? DateTime.now {
    _sub = service.onCommand.listen((cmd) {
      unawaited(dispatchCommand(cmd));
    });
  }

  final SystemMediaControlService service;
  final AudioPlaybackController Function() readAudioController;
  final AudioPlaybackState Function() readAudioState;
  final ForegroundMediaDelegate? Function()? speechControls;
  final SystemMediaPlaybackState? Function()? speechMetadata;
  final DateTime Function() _clock;
  final Duration dedupWindow;

  StreamSubscription<SystemMediaCommand>? _sub;
  bool _disposed = false;
  final List<ForegroundMediaDelegate> _foregroundStack = [];
  DesktopNavigationDelegate? _navDelegate;
  final Map<SystemMediaCommand, DateTime> _lastDispatchedAt = {};

  bool get hasForegroundMedia => _foregroundStack.isNotEmpty;

  void setNavigationDelegate(DesktopNavigationDelegate? delegate) {
    _navDelegate = delegate;
  }

  void registerForegroundMedia(ForegroundMediaDelegate delegate) {
    _foregroundStack.remove(delegate);
    _foregroundStack.add(delegate);
  }

  void unregisterForegroundMedia(ForegroundMediaDelegate delegate) {
    _foregroundStack.remove(delegate);
    if (_disposed) return;
    if (_foregroundStack.isEmpty) {
      syncAudioState(readAudioState());
    }
  }

  void pushForegroundMediaState(SystemMediaPlaybackState state) {
    if (_foregroundStack.isEmpty) return;
    unawaited(service.updatePlaybackState(state));
  }

  void syncAudioState(AudioPlaybackState audio) {
    if (_foregroundStack.isNotEmpty) return;
    final speech = speechMetadata?.call();
    if (speech != null) {
      unawaited(service.updatePlaybackState(speech));
      return;
    }
    final track = audio.currentTrack;
    if (track == null) {
      unawaited(service.clearPlaybackState());
      return;
    }
    unawaited(
      service.updatePlaybackState(
        SystemMediaPlaybackState(
          hasActiveMedia: true,
          isPlaying: audio.isPlaying,
          title: track.title,
          artist: track.artist ?? '',
          album: track.albumTitle ?? '',
          coverCacheKey: track.coverCacheKey,
          canNext: audio.hasNext,
          canPrevious: audio.hasPrevious,
          isVideo: false,
        ),
      ),
    );
  }

  /// Dispatches a hardware media or browser-navigation command, deduplicating
  /// duplicate OS/Flutter signals (e.g., Flutter pointer XButton + Win32
  /// `WM_APPCOMMAND` arriving within [dedupWindow]).
  Future<bool> dispatchCommand(SystemMediaCommand command) async {
    final now = _clock();
    final last = _lastDispatchedAt[command];
    if (last != null && now.difference(last) < dedupWindow) {
      return false;
    }
    _lastDispatchedAt[command] = now;
    final active = _foregroundStack.lastOrNull ?? speechControls?.call();

    switch (command) {
      case SystemMediaCommand.navigateBack:
        return _navDelegate?.onBack() ?? false;
      case SystemMediaCommand.navigateForward:
        return _navDelegate?.onForward() ?? false;
      case SystemMediaCommand.play:
        if (active != null) {
          await active.onPlay();
          return true;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().play();
        return true;
      case SystemMediaCommand.pause:
        if (active != null) {
          await active.onPause();
          return true;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().pause();
        return true;
      case SystemMediaCommand.playPause:
        if (active != null) {
          await active.onTogglePlayPause();
          return true;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().togglePlayPause();
        return true;
      case SystemMediaCommand.stop:
        if (active != null) {
          final stop = active.onStop;
          if (stop != null) {
            await stop();
          } else {
            await active.onPause();
          }
          return true;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().stopAndClear();
        return true;
      case SystemMediaCommand.next:
        if (active != null) {
          final next = active.onNext;
          if (next != null) {
            await next();
            return true;
          }
          return false;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().nextTrack();
        return true;
      case SystemMediaCommand.previous:
        if (active != null) {
          final prev = active.onPrevious;
          if (prev != null) {
            await prev();
            return true;
          }
          return false;
        }
        if (!readAudioState().hasActiveTrack) return false;
        await readAudioController().previousTrack();
        return true;
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_sub?.cancel());
    _sub = null;
    _foregroundStack.clear();
    _navDelegate = null;
  }
}

final systemMediaCoordinatorProvider = Provider<SystemMediaCoordinator>((ref) {
  final service = ref.watch(systemMediaControlServiceProvider);
  final coordinator = SystemMediaCoordinator(
    service: service,
    readAudioController: () => ref.read(audioPlaybackProvider.notifier),
    readAudioState: () => ref.read(audioPlaybackProvider),
    speechControls: () {
      if (!ref.read(ttsPlaybackProvider).focus) return null;
      final tts = ref.read(ttsPlaybackProvider.notifier);
      return ForegroundMediaDelegate(onPlay: tts.play, onPause: tts.pause, onTogglePlayPause: tts.toggle,
        onNext: () => tts.skip(1), onPrevious: () => tts.skip(-1), onStop: tts.stop);
    },
    speechMetadata: () {
      final speech = ref.read(ttsPlaybackProvider);
      if (!speech.focus || speech.entry == null) return null;
      return SystemMediaPlaybackState(hasActiveMedia:true, isPlaying:speech.playing, title:speech.entry!.item.title,
        artist:speech.chapterTitle, canNext:true, canPrevious:true);
    },
  );
  ref.listen<AudioPlaybackState>(
    audioPlaybackProvider,
    (previous, next) {
      if (next.isPlaying && previous?.isPlaying != true && ref.read(ttsPlaybackProvider).focus) {
        unawaited(ref.read(ttsPlaybackProvider.notifier).pause(yieldFocus:true));
      }
      coordinator.syncAudioState(next);
    },
    fireImmediately: true,
  );
  ref.listen(ttsPlaybackProvider, (_, next) => coordinator.syncAudioState(ref.read(audioPlaybackProvider)));
  ref.onDispose(coordinator.dispose);
  return coordinator;
});
