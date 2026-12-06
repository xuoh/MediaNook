/// Hardware media keys, Windows 11 SMTC transport commands, and browser-style
/// mouse side-button navigation commands bridged from the OS window loop.
enum SystemMediaCommand {
  play,
  pause,
  playPause,
  stop,
  next,
  previous,
  navigateBack,
  navigateForward,
}

/// Snapshot pushed to the OS media session (Windows System Media Transport
/// Controls — taskbar/volume flyout, lock screen, Bluetooth & keyboard media
/// controls).
class SystemMediaPlaybackState {
  const SystemMediaPlaybackState({
    required this.hasActiveMedia,
    this.isPlaying = false,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.coverCacheKey,
    this.canNext = false,
    this.canPrevious = false,
    this.isVideo = false,
  });

  final bool hasActiveMedia;
  final bool isPlaying;
  final String title;
  final String artist;
  final String album;
  final String? coverCacheKey;
  final bool canNext;
  final bool canPrevious;
  final bool isVideo;

  static const SystemMediaPlaybackState empty =
      SystemMediaPlaybackState(hasActiveMedia: false);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SystemMediaPlaybackState &&
        other.hasActiveMedia == hasActiveMedia &&
        other.isPlaying == isPlaying &&
        other.title == title &&
        other.artist == artist &&
        other.album == album &&
        other.coverCacheKey == coverCacheKey &&
        other.canNext == canNext &&
        other.canPrevious == canPrevious &&
        other.isVideo == isVideo;
  }

  @override
  int get hashCode => Object.hash(
        hasActiveMedia,
        isPlaying,
        title,
        artist,
        album,
        coverCacheKey,
        canNext,
        canPrevious,
        isVideo,
      );
}

/// Platform abstraction for OS-level media transport controls and hardware
/// media/navigation commands, keeping Win32/platform channels out of domain and
/// presentation layers.
abstract interface class SystemMediaControlService {
  Stream<SystemMediaCommand> get onCommand;

  Future<void> updatePlaybackState(SystemMediaPlaybackState state);

  Future<void> clearPlaybackState();

  Future<void> dispose();
}
