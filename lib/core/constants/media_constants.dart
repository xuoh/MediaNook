/// Pure Dart constants for supported media formats and defaults.
class MediaConstants {
  const MediaConstants._();

  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.avif',
    '.gif',
    '.bmp',
  };

  static const Set<String> comicArchiveExtensions = {
    '.zip',
    '.cbz',
    '.rar',
    '.cbr',
    '.7z',
    '.cb7',
  };

  static const Set<String> zipComicArchiveExtensions = {
    '.zip',
    '.cbz',
  };

  static const Set<String> externalComicArchiveExtensions = {
    '.rar',
    '.cbr',
    '.7z',
    '.cb7',
  };

  static const Set<String> bookExtensions = {
    '.pdf',
    '.epub',
    '.mobi',
    '.azw3',
    '.txt',
  };

  static const Set<String> videoExtensions = {
    '.mp4',
    '.mkv',
    '.avi',
    '.mov',
    '.wmv',
    '.flv',
    '.webm',
    '.m4v',
    '.ts',
    '.mpg',
    '.mpeg',
    '.rmvb',
  };

  static const Set<String> audioExtensions = {
    '.mp3',
    '.flac',
    '.m4a',
    '.m4b',
    '.aac',
    '.ogg',
    '.opus',
    '.wav',
    '.wma',
    '.ape',
    '.alac',
    '.aiff',
    '.wv',
  };

  static bool isImageExtension(String ext) =>
      imageExtensions.contains(ext.toLowerCase());

  static bool isComicArchiveExtension(String ext) =>
      comicArchiveExtensions.contains(ext.toLowerCase());

  static bool isComicFileExtension(String ext) {
    final lower = ext.toLowerCase();
    return comicArchiveExtensions.contains(lower) || lower == '.pdf';
  }

  static bool isBookExtension(String ext) =>
      bookExtensions.contains(ext.toLowerCase());

  static bool isVideoExtension(String ext) =>
      videoExtensions.contains(ext.toLowerCase());

  static bool isAudioExtension(String ext) =>
      audioExtensions.contains(ext.toLowerCase());
}
