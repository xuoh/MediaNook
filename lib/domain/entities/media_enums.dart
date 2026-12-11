/// Core enumerations for media types, sorting, and reader modes.
enum MediaType {
  comic('comic'),
  book('book'),
  video('video'),
  audio('audio');

  const MediaType(this.value);
  final String value;

  static MediaType fromValue(String raw) => MediaType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => MediaType.comic,
      );
}

enum MediaSubType {
  comicSingle('comic_single'),
  comicSeries('comic_series'),
  pdf('pdf'),
  epub('epub'),
  mobi('mobi'),
  azw3('azw3'),
  txt('txt'),
  videoSingle('video_single'),
  videoCollection('video_collection'),
  audioSingle('audio_single'),
  audioAlbum('audio_album');

  const MediaSubType(this.value);
  final String value;

  static MediaSubType fromValue(String raw) => MediaSubType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => MediaSubType.comicSingle,
      );
}

enum ChapterContainerType {
  folder('folder'),
  zip('zip'),
  cbz('cbz'),
  rar('rar'),
  cbr('cbr'),
  sevenZ('7z'),
  cb7('cb7'),
  pdf('pdf'),
  videoFile('video_file'),
  audioFile('audio_file');

  const ChapterContainerType(this.value);
  final String value;

  bool get isZipArchive =>
      this == ChapterContainerType.zip || this == ChapterContainerType.cbz;

  bool get isExternalArchive =>
      this == ChapterContainerType.rar ||
      this == ChapterContainerType.cbr ||
      this == ChapterContainerType.sevenZ ||
      this == ChapterContainerType.cb7;

  bool get isComicArchive => isZipArchive || isExternalArchive;

  static ChapterContainerType fromValue(String raw) =>
      ChapterContainerType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ChapterContainerType.folder,
      );
}

enum LibrarySortBy {
  titleAsc('title_asc'),
  titleDesc('title_desc'),
  addedDesc('added_desc'),
  recentRead('recent_read'),
  ratingDesc('rating_desc'),
  yearDesc('year_desc');

  const LibrarySortBy(this.value);
  final String value;

  static LibrarySortBy fromValue(String raw) => LibrarySortBy.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => LibrarySortBy.titleAsc,
      );
}

enum LibraryViewMode {
  grid('grid'),
  list('list');

  const LibraryViewMode(this.value);
  final String value;

  static LibraryViewMode fromValue(String raw) =>
      LibraryViewMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => LibraryViewMode.grid,
      );
}

enum ComicReadingMode {
  singlePage('single'),
  doublePage('double'),
  webtoon('webtoon');

  const ComicReadingMode(this.value);
  final String value;

  static ComicReadingMode fromValue(String raw) =>
      ComicReadingMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ComicReadingMode.singlePage,
      );
}

enum ComicReadingDirection {
  ltr('ltr'),
  rtl('rtl');

  const ComicReadingDirection(this.value);
  final String value;

  static ComicReadingDirection fromValue(String raw) =>
      ComicReadingDirection.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ComicReadingDirection.rtl,
      );
}

enum ComicFitMode {
  contain('contain'),
  fitWidth('fit_width'),
  fitHeight('fit_height'),
  original('original');

  const ComicFitMode(this.value);
  final String value;

  static ComicFitMode fromValue(String raw) => ComicFitMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ComicFitMode.contain,
      );
}

enum BookReflowMode {
  scroll('scroll'),
  singlePage('single_page'),
  doublePage('double_page');

  const BookReflowMode(this.value);
  final String value;

  static BookReflowMode fromValue(String raw) =>
      BookReflowMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => BookReflowMode.scroll,
      );
}

enum PdfLayoutMode {
  continuous('continuous'),
  singlePage('single'),
  doublePage('double');

  const PdfLayoutMode(this.value);
  final String value;

  static PdfLayoutMode fromValue(String raw) => PdfLayoutMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => PdfLayoutMode.continuous,
      );
}

enum ReaderThemePreset {
  light('light'),
  sepia('sepia'),
  darkGray('dark_gray'),
  pureBlack('pure_black');

  const ReaderThemePreset(this.value);
  final String value;

  static ReaderThemePreset fromValue(String raw) =>
      ReaderThemePreset.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ReaderThemePreset.sepia,
      );
}

enum AppThemePreference {
  system('system'),
  light('light'),
  dark('dark');

  const AppThemePreference(this.value);
  final String value;

  static AppThemePreference fromValue(String raw) =>
      AppThemePreference.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AppThemePreference.system,
      );
}

/// Shelf consumption status tracked across all four media types.
enum ShelfStatus {
  unread('unread'),
  reading('reading'),
  completed('completed'),
  onHold('on_hold');

  const ShelfStatus(this.value);
  final String value;

  static ShelfStatus fromValue(String? raw) => ShelfStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ShelfStatus.unread,
      );
}

/// Classification for audio works: auto-inferred or explicitly set by user.
enum AudioCategory {
  auto('auto'),
  music('music'),
  audiobook('audiobook');

  const AudioCategory(this.value);
  final String value;

  static AudioCategory fromValue(String? raw) =>
      AudioCategory.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AudioCategory.auto,
      );
}

/// Toolbar filter pill selection for the Audio library.
enum AudioLibraryFilter {
  all('all'),
  music('music'),
  audiobook('audiobook');

  const AudioLibraryFilter(this.value);
  final String value;
}

enum AppLocalePreference {
  system('system'),
  zh('zh'),
  en('en');

  const AppLocalePreference(this.value);
  final String value;

  static AppLocalePreference fromValue(String raw) =>
      AppLocalePreference.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AppLocalePreference.zh,
      );
}

enum VideoSeriesRole { main, spinoff, movie }
