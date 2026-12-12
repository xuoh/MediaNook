// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get ttsTitle => 'Read aloud';

  @override
  String get ttsFromHere => 'Read from here';

  @override
  String get ttsResume => 'Resume listening';

  @override
  String get ttsReturn => 'Return to spoken text';

  @override
  String get ttsOffline => 'Use Windows offline voice';

  @override
  String get ttsSystemDefault => 'System default voice';

  @override
  String get ttsRemoteNotice =>
      'An HTTP backend receives the current and next two passages. Use only trusted endpoints. Credentials and rules are excluded from backups.';

  @override
  String get ttsLegado =>
      'Paste one Legado httpTTS JSON rule (declarative GET / POST, no scripts)';

  @override
  String get ttsDictionary => 'Enable pronunciation replacements';

  @override
  String get ttsRules =>
      'One per line: text => pronunciation or re:pattern => replacement. Leave the replacement empty to skip matches.';

  @override
  String get ttsEndChapter => 'Stop after this chapter';

  @override
  String get ttsTimerOff => 'No timer';

  @override
  String get ttsPrevious => 'Previous passage';

  @override
  String get ttsNext => 'Next passage';

  @override
  String get ttsToggle => 'Pause / resume speech';

  @override
  String get ttsStop => 'Stop reading aloud';

  @override
  String get ttsPreparing => 'Preparing speech…';

  @override
  String get ttsVoiceHelp =>
      'Missing a voice? Install a speech pack in Windows language settings.';

  @override
  String get ttsConfigError =>
      'Could not read or save settings. Check the endpoint, rules, dictionary and system encryption permissions.';

  @override
  String get ttsFailure =>
      'Speech or playback failed. Retry or switch to a system voice.';

  @override
  String ttsMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get ttsEngineOpenAi => 'OpenAI / Fish Audio';

  @override
  String get ttsEngineLegado => 'Legado httpTTS';

  @override
  String get ttsEndpointLabel => 'Endpoint';

  @override
  String get ttsModelLabel => 'Model';

  @override
  String get ttsVoiceLabel => 'Voice';

  @override
  String get ttsApiKeyLabel => 'API Key';

  @override
  String get ttsLegadoRuleLabel => 'Voice / Rule';

  @override
  String get ttsSettingsSubtitle =>
      'Configure offline or HTTP speech engines, voices, and pronunciation rules';

  @override
  String get ttsFetchModelsVoices => 'Fetch models & voices';

  @override
  String get ttsFetching => 'Fetching…';

  @override
  String ttsFetchSummaryServer(int models, int voices) {
    return 'Fetched $models models · $voices voices';
  }

  @override
  String ttsFetchSummaryPresetVoices(int models) {
    return 'Fetched $models models · Server has no voice list; loaded presets';
  }

  @override
  String ttsFetchSummaryServerVoices(int voices, int models) {
    return 'Fetched $voices voices · Loaded $models preset models';
  }

  @override
  String get ttsFetchSummaryNoVoices =>
      'Connected · No voices returned (enter reference_id or leave blank for default)';

  @override
  String get ttsProtocolFishAudio => 'Detected: Fish Audio';

  @override
  String get ttsProtocolOpenAi => 'Protocol: OpenAI-compatible';

  @override
  String get ttsSelectFromList => 'Quick pick';

  @override
  String get ttsSearchModels => 'Filter models…';

  @override
  String get ttsSearchVoices => 'Filter voices…';

  @override
  String get ttsNoMatchingItems => 'No matches';

  @override
  String get ttsStartFromCurrent => 'Start from current page';

  @override
  String get ttsPauseReading => 'Pause reading';

  @override
  String get ttsResumeReading => 'Resume reading';

  @override
  String get ttsOpenSettings => 'Voice & engine settings';

  @override
  String get ttsRefreshVoices => 'Refresh system voices';

  @override
  String get ttsEngineSection => 'Speech engine';

  @override
  String get ttsEngineWindowsShort => 'Windows offline';

  @override
  String get ttsEngineOpenAiShort => 'OpenAI / Fish';

  @override
  String get ttsEngineLegadoShort => 'Legado';

  @override
  String get ttsCustomModelHint => 'Enter or pick a model, e.g. tts-1';

  @override
  String get ttsCustomVoiceHint => 'Enter or pick a voice, e.g. alloy';

  @override
  String get ttsFishModelHint => 'Enter or pick a model, e.g. s3-pro';

  @override
  String get ttsFishVoiceHint =>
      'Paste voice reference_id or leave blank for default';

  @override
  String ttsLegadoRuleCount(int count) {
    return '$count voice rules detected';
  }

  @override
  String get ttsVolumeTooltip => 'Speech volume (scroll to adjust)';

  @override
  String get ttsRateTooltip => 'Speech speed';

  @override
  String get ttsSleepTooltip => 'Sleep timer';

  @override
  String get appTitle => 'MediaNook';

  @override
  String get navComics => 'Comics';

  @override
  String get navBooks => 'Books';

  @override
  String get navVideos => 'Videos';

  @override
  String get navSources => 'Media Sources';

  @override
  String get navSettings => 'Settings';

  @override
  String get searchPlaceholder =>
      'Search title, author, publisher, or summary...';

  @override
  String get refreshScan => 'Refresh';

  @override
  String get scanning => 'Scanning...';

  @override
  String get scanComplete => 'Scan complete';

  @override
  String scanSummary(int added, int updated, int removed) {
    return 'Added $added, updated $updated, removed $removed';
  }

  @override
  String get sortTitleAsc => 'Title (A-Z)';

  @override
  String get sortTitleDesc => 'Title (Z-A)';

  @override
  String get sortAddedDesc => 'Recently Added';

  @override
  String get sortRecentRead => 'Recently Read';

  @override
  String get viewGrid => 'Grid View';

  @override
  String get viewList => 'List View';

  @override
  String get emptyLibraryTitle => 'Your library is empty';

  @override
  String get libraryNoResultsTitle => 'No matching items';

  @override
  String get libraryNoResultsHint =>
      'Try a different search or clear the filters to see your library.';

  @override
  String get libraryResetSearch => 'Clear search and filters';

  @override
  String get emptyLibrarySubtitle =>
      'Add local folders under Media Sources and scan to start organizing and reading.';

  @override
  String get goToSources => 'Add Media Sources';

  @override
  String get sourcesTitle => 'Media Sources';

  @override
  String get addSource => 'Add Source';

  @override
  String get sourceName => 'Name';

  @override
  String get sourcePath => 'Folder Path';

  @override
  String get sourceType => 'Media Type';

  @override
  String get chooseFolder => 'Choose Folder';

  @override
  String get deleteSource => 'Remove Source';

  @override
  String deleteSourceConfirm(String name) {
    return 'Remove media source \"$name\"? Your local files will not be deleted.';
  }

  @override
  String get scanSource => 'Scan Source';

  @override
  String get scanAllSources => 'Refresh All';

  @override
  String lastScanned(String time) {
    return 'Last scanned: $time';
  }

  @override
  String get neverScanned => 'Never scanned';

  @override
  String get mediaTypeComic => 'Comic';

  @override
  String get mediaTypeBook => 'Book';

  @override
  String get mediaTypeVideo => 'Video';

  @override
  String chaptersCount(int count) {
    return '$count chapters';
  }

  @override
  String episodesCount(int count) {
    return '$count episodes';
  }

  @override
  String pagesCount(int count) {
    return '$count pages';
  }

  @override
  String get continueReading => 'Continue';

  @override
  String get startReading => 'Start Reading';

  @override
  String get playExternal => 'Play Externally';

  @override
  String get openFolder => 'Open Folder';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get close => 'Close';

  @override
  String get back => 'Back';

  @override
  String get readerChapters => 'Contents';

  @override
  String get readerBookmarks => 'Bookmarks';

  @override
  String get readerSettings => 'Layout & Style';

  @override
  String get readerAddBookmark => 'Add Bookmark';

  @override
  String get readerNoBookmarks => 'No bookmarks yet';

  @override
  String get readerNoToc => 'No table of contents';

  @override
  String get readerFullscreen => 'Fullscreen (F11)';

  @override
  String get readerExitFullscreen => 'Exit Fullscreen (F11)';

  @override
  String get readerModeSingle => 'Single Page';

  @override
  String get readerModeDouble => 'Double Page';

  @override
  String get readerModeWebtoon => 'Webtoon Strip';

  @override
  String get readerDirectionLtr => 'Left to Right (LTR)';

  @override
  String get readerDirectionRtl => 'Right to Left (RTL Manga)';

  @override
  String get readerCoverOffset => 'Separate Cover Page';

  @override
  String get readerWideSpreadSingle => 'Auto Single Wide Spread';

  @override
  String get readerFitWidth => 'Fit Width';

  @override
  String get readerFitHeight => 'Fit Height';

  @override
  String get readerFitContain => 'Fit Window';

  @override
  String get readerFitOriginal => 'Original Size';

  @override
  String get readerPrevChapter => 'Previous Chapter';

  @override
  String get readerNextChapter => 'Next Chapter';

  @override
  String get readerFirstChapterHint => 'Already at first chapter';

  @override
  String get readerLastChapterHint => 'Already at last chapter';

  @override
  String get bookModeScroll => 'Continuous Scroll';

  @override
  String get bookModeSinglePage => 'Single Column Paged';

  @override
  String get bookModeDoublePage => 'Two Column Paged';

  @override
  String get pdfModeContinuous => 'Continuous Scroll';

  @override
  String get pdfModeSingle => 'Single Page';

  @override
  String get pdfModeDouble => 'Double Page';

  @override
  String get fontFamily => 'Font Family';

  @override
  String get fontSize => 'Font Size';

  @override
  String get lineHeight => 'Line Height';

  @override
  String get readerTheme => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSepia => 'Sepia';

  @override
  String get themeDarkGray => 'Dark Gray';

  @override
  String get themePureBlack => 'Pure Black';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance & Language';

  @override
  String get settingsThemeMode => 'Theme Mode';

  @override
  String sidebarThemeCycle(String mode) {
    return 'Color mode: $mode. Click to switch.';
  }

  @override
  String get themeSystem => 'Follow System';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'Follow System';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageEn => 'English';

  @override
  String get settingsVideoPlayer => 'External Video Player';

  @override
  String get settingsVideoPlayerHint =>
      'Leave empty to use Windows default player, or choose an executable such as PotPlayer, MPV, or VLC.';

  @override
  String get chooseExecutable => 'Browse Player';

  @override
  String get clearCustomPlayer => 'Use System Default';

  @override
  String get settingsStorage => 'Storage & Portable Mode';

  @override
  String get storageModePortable => 'Portable Mode (App folder data/)';

  @override
  String get storageModeStandard => 'Standard Mode (System LocalAppData)';

  @override
  String get storageCurrentPath => 'Current Data Folder';

  @override
  String get storageEnablePortable => 'Switch to Portable Mode';

  @override
  String get storageDisablePortable => 'Switch to Standard Mode';

  @override
  String get storageModeRestartHint =>
      'Data migrated and mode updated. Restart the app to apply.';

  @override
  String get clearCoverCache => 'Clear Cover Cache';

  @override
  String get coverCacheCleared =>
      'Cover cache cleared. Thumbnails will regenerate on next scan.';

  @override
  String get settingsAbout => 'About';

  @override
  String get aboutDescription =>
      'Windows 11 modern local manager for comics, books, and videos.';

  @override
  String errorOpenExternalPlayer(String error) {
    return 'Failed to launch external player: $error';
  }

  @override
  String errorLoadContent(String error) {
    return 'Failed to load content: $error';
  }

  @override
  String get toggleNavigationPane => 'Expand / Collapse Navigation';

  @override
  String get multiSelect => 'Select';

  @override
  String get exitMultiSelect => 'Done';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get selectAll => 'Select All';

  @override
  String get clearSelection => 'Clear';

  @override
  String get addToCollection => 'Add to Collection';

  @override
  String get createCollection => 'Create New Collection';

  @override
  String get existingCollection => 'Add to Existing Collection';

  @override
  String get collectionName => 'Collection Name';

  @override
  String get collectionNamePlaceholder =>
      'e.g., Light Novel Series / Anthology';

  @override
  String collectionBadge(int count) {
    return 'Series · $count';
  }

  @override
  String volumesCount(int count) {
    return '$count volumes';
  }

  @override
  String get renameCollection => 'Rename Collection';

  @override
  String get dissolveCollection => 'Ungroup Collection';

  @override
  String dissolveCollectionConfirm(String name) {
    return 'Ungroup collection \"$name\"? Books will return to the main library without deleting local files.';
  }

  @override
  String get removeFromCollection => 'Remove from collection';

  @override
  String collectionUpdated(String name) {
    return 'Added to collection \"$name\"';
  }

  @override
  String get addMoreBooks => 'Add Books';

  @override
  String get noAvailableBooksToAdd => 'No ungrouped books available';

  @override
  String get navHome => 'Home';

  @override
  String get navRecent => 'Recent';

  @override
  String get globalSearchPlaceholder => 'Search books, comics, or videos...';

  @override
  String get homeGreeting => 'Hello, welcome back!';

  @override
  String get homeSubtitle => 'Manage your local media world here ✨';

  @override
  String totalBooksCount(int count) {
    return '$count books';
  }

  @override
  String totalComicsCount(int count) {
    return '$count comics';
  }

  @override
  String totalVideosCount(int count) {
    return '$count videos';
  }

  @override
  String get recentlyAdded => 'Recently Added';

  @override
  String get recentlyRead => 'Recently Read';

  @override
  String get viewMore => 'View more';

  @override
  String get noRecentItems =>
      'No media yet. Add local folders under Media Sources.';

  @override
  String get openBookInNewTab => 'Open Book in New Tab';

  @override
  String get filterBooks => 'Filter books...';

  @override
  String get noMatchingBooks => 'No matching books';

  @override
  String get uiOpen => 'Open';

  @override
  String get openBookInNewTab2 => 'Open Book in New Tab';

  @override
  String get previousPage => 'Previous Page';

  @override
  String get nextPage => 'Next Page';

  @override
  String get pinAutoHideOutline => 'Pin / Auto-Hide Outline';

  @override
  String get pinAutoHideInspector => 'Pin / Auto-Hide Inspector';

  @override
  String get zoomOut => 'Zoom Out';

  @override
  String get zoomIn => 'Zoom In';

  @override
  String get theme => 'Theme';

  @override
  String get customColorPickerThemes => 'Custom Color Picker & Themes';

  @override
  String get focusViewEsc => 'Focus View (Esc)';

  @override
  String get toggleDayNight => 'Toggle Day / Night';

  @override
  String get pinUnpinOutline => 'Pin / Unpin Outline';

  @override
  String get stats => 'Stats';

  @override
  String get pinUnpinInspector => 'Pin / Unpin Inspector';

  @override
  String get myBookmarks => 'My Bookmarks';

  @override
  String get add => 'Add';

  @override
  String get currentPage => 'Current Page';

  @override
  String get closeEsc => 'Close (Esc)';

  @override
  String get zoomOut2 => 'Zoom Out';

  @override
  String get zoomIn2 => 'Zoom In';

  @override
  String get reset100 => 'Reset 100%';

  @override
  String get autoDetect => 'Auto Detect';

  @override
  String get pinAutoHideContents => 'Pin / Auto-Hide Contents';

  @override
  String get font => 'Font';

  @override
  String get size => 'Size';

  @override
  String get fontSize2 => 'Font Size';

  @override
  String get line => 'Line';

  @override
  String get lineHeight2 => 'Line Height';

  @override
  String get tracking => 'Tracking';

  @override
  String get letterSpacing => 'Letter Spacing';

  @override
  String get ui00 => '0.0';

  @override
  String get ui03 => '0.3';

  @override
  String get ui08 => '0.8';

  @override
  String get ui14 => '1.4';

  @override
  String get para => 'Para';

  @override
  String get paragraphSpacing => 'Paragraph Spacing';

  @override
  String get ui10 => '10';

  @override
  String get ui16 => '16';

  @override
  String get ui22 => '22';

  @override
  String get ui28 => '28';

  @override
  String get width => 'Width';

  @override
  String get readingWidth => 'Reading Width';

  @override
  String get ui580 => '580';

  @override
  String get ui780 => '780';

  @override
  String get ui980 => '980';

  @override
  String get ui1200 => '1200';

  @override
  String get encoding => 'Encoding';

  @override
  String get focusView => 'Focus View';

  @override
  String get toggleDayNight2 => 'Toggle Day / Night';

  @override
  String get search => 'Search';

  @override
  String get bookDetails => 'Book Details';

  @override
  String get currentChapter => 'Current Chapter';

  @override
  String get estLength => 'Est. Length';

  @override
  String get readLength => 'Read Length';

  @override
  String get estRemaining => 'Est. Remaining';

  @override
  String get ui1Min => '< 1 min';

  @override
  String get encoding2 => 'Encoding';

  @override
  String get searchInBook => 'Search in book...';

  @override
  String get searchAllChapters => 'Search All Chapters';

  @override
  String get pressEnterToSearchAcrossChapters =>
      'Press Enter to search across chapters';

  @override
  String get noMatchesFound => 'No matches found';

  @override
  String get clearHighlight => 'Clear highlight';

  @override
  String get previousChapter => '↑ Previous Chapter';

  @override
  String get endOfBook => '— End of Book —';

  @override
  String get failedToLoadNextChapterRetry =>
      'Failed to load next chapter, retry';

  @override
  String get loadingNextChapter => 'Loading next chapter...';

  @override
  String get openComicInNewTab => 'Open Comic in New Tab';

  @override
  String get filterComics => 'Filter comics...';

  @override
  String get noMatchingComics => 'No matching comics';

  @override
  String get openComicInNewTab2 => 'Open Comic in New Tab';

  @override
  String get pinAutoHideChapters => 'Pin / Auto-Hide Chapters';

  @override
  String get pinAutoHideStats => 'Pin / Auto-Hide Stats';

  @override
  String get soloCover => 'Solo Cover';

  @override
  String get soloWide => 'Solo Wide';

  @override
  String get saveDefault => 'Save Default';

  @override
  String get saveCurrentComicSettingsAsGlobal =>
      'Save current comic settings as global default';

  @override
  String get savedAsGlobalDefaultComicSettings =>
      'Saved as global default comic settings';

  @override
  String get zoomOut3 => 'Zoom Out (-)';

  @override
  String get zoomIn3 => 'Zoom In (+)';

  @override
  String get focusCanvasEsc => 'Focus Canvas (Esc)';

  @override
  String get pinUnpinChapters => 'Pin / Unpin Chapters';

  @override
  String get readingOverview => 'Reading Overview';

  @override
  String get pinUnpinStats => 'Pin / Unpin Stats';

  @override
  String get nextChapter => 'Next Chapter';

  @override
  String get nextVolume => 'Next Volume';

  @override
  String get endOfChapter => 'End of Chapter';

  @override
  String get readNext => 'Read Next';

  @override
  String get clearRecentlyRead => 'Clear Recently Read';

  @override
  String get thisClearsTheRecentlyReadList =>
      'This clears the Recently Read list and reading progress markers without deleting any local files. Continue?';

  @override
  String get clear => 'Clear';

  @override
  String get clearHistory => 'Clear History';

  @override
  String get removeFromRecent => 'Remove from Recent';

  @override
  String get allVideosAlreadyHaveMetadata => 'All videos already have metadata';

  @override
  String get videoScrapingComplete => 'Video Scraping Complete';

  @override
  String get ratingHighToLow => 'Rating (High to Low)';

  @override
  String get releaseYear => 'Release Year';

  @override
  String get scrapeWall => 'Scrape Wall';

  @override
  String get scrapeUnmatchedVideos => 'Scrape Unmatched Videos';

  @override
  String get reScrapeAllVideos => 'Re-scrape All Videos';

  @override
  String get all => 'All';

  @override
  String get unscraped => 'Unscraped';

  @override
  String get movies => 'Movies';

  @override
  String get series => 'Series';

  @override
  String get scrapeMatch => 'Scrape / Match';

  @override
  String get noSynopsisYetClickScrapeMatch =>
      'No synopsis yet. Click \"Scrape / Match\" below to fetch poster, rating, and overview from TMDB or Bangumi.';

  @override
  String get playEp1 => 'Play Ep. 1';

  @override
  String get playNow => 'Play Now';

  @override
  String get scrapeMatch2 => 'Scrape / Match';

  @override
  String get videoScraperPosterWall => 'Video Scraper & Poster Wall';

  @override
  String get defaultScraperSource => 'Default Scraper Source';

  @override
  String get autoTriesTmdbFirstAndFalls =>
      'Auto tries TMDB first and falls back to Bangumi automatically';

  @override
  String get autoTmdbBangumi => 'Auto (TMDB + Bangumi)';

  @override
  String get tmdbApiKeyOrReadAccess =>
      'TMDB API Key or Read Access Token (auto-detected)';

  @override
  String get pasteEitherYour32CharApi =>
      'Paste either your 32-char API Key or Bearer Read Access Token. Stored encrypted via Windows DPAPI and excluded from exported backups.';

  @override
  String get pasteTmdbApiKeyOrRead =>
      'Paste TMDB API Key or Read Access Token...';

  @override
  String get optionalTmdbApiProxyMirrorUrl =>
      'Optional TMDB API Proxy / Mirror URL';

  @override
  String get optionalHttpProxyEGHttp =>
      'Optional HTTP Proxy (e.g. http://127.0.0.1:7890)';

  @override
  String get tmdbConnectionSucceeded => 'TMDB connection succeeded';

  @override
  String get testTmdbConnection => 'Test TMDB Connection';

  @override
  String get exportNfoPosterJpgToVideo =>
      'Export .nfo & poster.jpg to video folder';

  @override
  String get whenOffOriginalFoldersRemainUntouched =>
      'When off, original folders remain untouched; when on, writes missing Kodi/Emby sidecars and skips existing files';

  @override
  String get dataStorageLocation => 'Data Storage Location';

  @override
  String get select => 'Select';

  @override
  String get dataMigratedRestartMedianookToApply =>
      'Data migrated. Restart MediaNook to apply.';

  @override
  String get migrating => 'Migrating...';

  @override
  String get changeFolder => 'Change Folder...';

  @override
  String get resetToDefaultFolderRestartMedianook =>
      'Reset to default folder. Restart MediaNook to apply.';

  @override
  String get resetDefault => 'Reset Default';

  @override
  String get used => 'Used';

  @override
  String get playVideo => 'Play Video';

  @override
  String get uiOpen2 => 'Open';

  @override
  String get scrapeMatchMetadata => 'Scrape / Match Metadata...';

  @override
  String get changeCoverImage => 'Change Cover Image...';

  @override
  String get viewMetadata => 'View Metadata';

  @override
  String get revealInExplorer => 'Reveal in Explorer';

  @override
  String get openCollection => 'Open Collection';

  @override
  String get coverUpdated => 'Cover Updated';

  @override
  String get failedToUpdateCover => 'Failed to Update Cover';

  @override
  String get metadataDetails => 'Metadata Details';

  @override
  String get unableToLoadMetadata => 'Unable to load metadata';

  @override
  String get changeCover => 'Change Cover';

  @override
  String get author => 'Author';

  @override
  String get publisher => 'Publisher';

  @override
  String get date => 'Date';

  @override
  String get year => 'Year';

  @override
  String get rating => 'Rating';

  @override
  String get language => 'Language';

  @override
  String get subjects => 'Subjects';

  @override
  String get format => 'Format';

  @override
  String get size2 => 'Size';

  @override
  String get modified => 'Modified';

  @override
  String get location => 'Location';

  @override
  String get summary => 'Summary';

  @override
  String get singleComic => 'Single Comic';

  @override
  String get multiChapterComic => 'Multi-Chapter Comic';

  @override
  String get singleVideo => 'Single Video';

  @override
  String get videoRelatedWorks => 'Series works';

  @override
  String get videoMainWork => 'Main series';

  @override
  String get videoSpinoffWork => 'Spin-off';

  @override
  String get videoMovieWork => 'Theatrical film';

  @override
  String get videoSeries => 'Video Series';

  @override
  String get clickToJumpToPage => 'Click to jump to page';

  @override
  String get jumpToPage => 'Jump to Page';

  @override
  String get go => 'Go';

  @override
  String get backgroundCustomThemes => 'Background & Custom Themes';

  @override
  String get aaPreview => 'Aa Preview';

  @override
  String get presets => 'Presets';

  @override
  String get eyeGreen => 'Eye Green';

  @override
  String get savedCustomThemes => 'Saved Custom Themes';

  @override
  String get background => 'Background';

  @override
  String get textColor => 'Text Color';

  @override
  String get autoText => 'Auto Text';

  @override
  String get newThemeName => 'New theme name...';

  @override
  String get saveTheme => 'Save Theme';

  @override
  String get exitFullscreen => 'Exit Fullscreen';

  @override
  String get fullscreen => 'Fullscreen';

  @override
  String get exitFocusEsc => 'Exit Focus (Esc)';

  @override
  String get backToLibrary => 'Back to Library';

  @override
  String get closeTab => 'Close Tab';

  @override
  String get readTime => 'Read Time';

  @override
  String get progress => 'Progress';

  @override
  String get speed => 'Speed';

  @override
  String get bookmarks => 'Bookmarks';

  @override
  String get deleteBookmark => 'Delete Bookmark';

  @override
  String get ui1Min2 => '< 1 min';

  @override
  String get scrapeMatchVideoMetadata => 'Scrape & Match Video Metadata';

  @override
  String get exportNfoPoster => 'Export .nfo & poster';

  @override
  String get movieAnimeTitle => 'Movie / Anime title...';

  @override
  String get autoDual => 'Auto (Dual)';

  @override
  String get search2 => 'Search';

  @override
  String get tipTmdbApiKeyNotSet =>
      'Tip: TMDB API Key not set in Settings; Auto mode will fall back to Bangumi.';

  @override
  String get downloadingPosterSavingMetadata =>
      'Downloading poster & saving metadata...';

  @override
  String get noMatchesFoundTryAShorter =>
      'No matches found. Try a shorter query or switch source.';

  @override
  String get apply => 'Apply';

  @override
  String pdfPageNumber(int page) {
    return 'Page $page';
  }

  @override
  String pdfPageOfTotal(int page, int total) {
    return 'Page $page / $total';
  }

  @override
  String pdfSpeedPagesPerHour(int speed) {
    return '~$speed p/h';
  }

  @override
  String bookmarksCountShort(int count) {
    return '$count';
  }

  @override
  String pdfBookmarkMeta(int page, String time) {
    return 'P.$page · $time';
  }

  @override
  String txtEncodingDetected(String encoding) {
    return 'Encoding ($encoding)';
  }

  @override
  String reflowSpeedCharsPerMin(int speed) {
    return '~$speed cpm';
  }

  @override
  String reflowBookmarkChapterPage(int chapter, int page) {
    return 'Ch.$chapter · P.$page';
  }

  @override
  String reflowBookmarkChapter(int chapter) {
    return 'Ch.$chapter';
  }

  @override
  String reflowTotalCharsWan(String wan, int total) {
    return '~$total chars';
  }

  @override
  String reflowReadChars(int count) {
    return '$count chars';
  }

  @override
  String reflowEstRemainingMin(int minutes) {
    return '~$minutes min';
  }

  @override
  String searchMatchesFound(int count) {
    return '$count matches';
  }

  @override
  String chapterIndexLabel(int chapter) {
    return 'Chapter $chapter';
  }

  @override
  String comicChapterFooterStatus(int page, int total, int chapters) {
    return 'P. $page/$total · $chapters ch';
  }

  @override
  String comicChaptersShort(int count) {
    return '$count ch';
  }

  @override
  String videoScrapeCancelledSummary(int total, int succeeded, int failed) {
    return 'Cancelled ($total processed: $succeeded matched, $failed unmatched)';
  }

  @override
  String videoScrapeCompletedSummary(int total, int succeeded, int failed) {
    return 'Processed $total: $succeeded matched, $failed unmatched';
  }

  @override
  String videoScrapingButtonLabel(int processed, int total) {
    return 'Scraping ($processed/$total)';
  }

  @override
  String videoScrapingBannerTitle(int current, int total, String title) {
    return 'Scraping ($current/$total): $title';
  }

  @override
  String videoScrapingBannerStats(int succeeded, int failed) {
    return 'OK $succeeded · Miss $failed';
  }

  @override
  String videoEpisodeListHeader(int count) {
    return 'Episodes ($count)';
  }

  @override
  String videoEpisodeCountChip(int count) {
    return '$count Episodes';
  }

  @override
  String customCoverSavedMsg(String title) {
    return 'Custom cover saved for \"$title\".';
  }

  @override
  String pageJumpRangeError(int total) {
    return 'Enter a page between 1 and $total';
  }

  @override
  String pageJumpRangeHint(int total) {
    return 'Valid range: 1 ~ $total';
  }

  @override
  String customThemeDefaultName(String hex) {
    return 'Theme $hex';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String durationHours(int hours) {
    return '$hours hr';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String timestampToday(String time) {
    return 'Today $time';
  }

  @override
  String timestampYesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String timestampTwoDaysAgo(String time) {
    return '2d ago $time';
  }

  @override
  String get readerAutoLabel => 'Auto';

  @override
  String get backupExportBtn => 'Export Backup...';

  @override
  String get backupImportBtn => 'Restore Backup...';

  @override
  String get backupSectionTitle => 'Backup & Restore';

  @override
  String get backupSectionSubtitle =>
      'Export or restore database, cover cache, progress, bookmarks, collections, and settings as a ZIP archive (API keys are automatically excluded)';

  @override
  String backupExportSuccess(String path) {
    return 'Backup exported to: $path';
  }

  @override
  String get backupImportConfirmTitle => 'Restore from Backup';

  @override
  String get backupImportConfirmBody =>
      'Restoring will safely swap the database and cover cache on next restart with automatic rollback protection, without modifying local media files. Continue?';

  @override
  String get backupImportSuccess =>
      'Backup staged. Restart MediaNook to finish restoring.';

  @override
  String get coverCacheLimitTitle => 'Cover Cache Size Limit';

  @override
  String get coverCacheLimitSubtitle =>
      'Automatically evicts least-recently-used covers when exceeded';

  @override
  String get coverCacheUnlimited => 'Unlimited';

  @override
  String get cleanOrphanCoversBtn => 'Clean Orphans';

  @override
  String cleanOrphanCoversResult(int count, String size) {
    return 'Removed $count orphaned covers ($size freed)';
  }

  @override
  String get cleanOrphanCoversNone => 'No orphaned cover files found';

  @override
  String get dropSourceDialogTitle => 'Add Dropped Folder as Media Source';

  @override
  String get dropSourceFolderHint =>
      'Folder dropped into MediaNook. Choose its media type:';

  @override
  String get dropSourceUnsupported =>
      'No folders or supported media files were detected';

  @override
  String get autoScrollLabel => 'Auto-Scroll';

  @override
  String get autoScrollTooltip => 'Toggle Auto-Scroll (A)';

  @override
  String get autoScrollSpeedTitle => 'Auto-Scroll Speed';

  @override
  String get autoScrollSlow => 'Slow';

  @override
  String get autoScrollMedium => 'Medium';

  @override
  String get autoScrollFast => 'Fast';

  @override
  String get autoScrollTurbo => 'Turbo';

  @override
  String get comicNudgeSpreadLabel => 'Shift Spread';

  @override
  String get comicNudgeSpreadTooltip =>
      'Shift double-page pairing by 1 page (O)';

  @override
  String get comicNudgeSpreadToast => 'Toggled double-page spread pairing';

  @override
  String comicResumeProgress(int pct) {
    return 'Read $pct%';
  }

  @override
  String get comicCurrentChapterBadge => 'Last Read';

  @override
  String collectionItemsCount(int count) {
    return '$count items';
  }

  @override
  String get addMoreItems => 'Add Items';

  @override
  String get noAvailableItemsToAdd => 'No ungrouped items available to add';

  @override
  String selectionCountItems(int count) {
    return '$count selected';
  }

  @override
  String videoSeasonTab(int season) {
    return 'Season $season';
  }

  @override
  String get videoSpecialsTab => 'Specials / OVA';

  @override
  String get videoAllEpisodesTab => 'All';

  @override
  String get videoMediaInfoTitle => 'Media Details';

  @override
  String get videoFilePathLabel => 'Relative Path';

  @override
  String get videoFileSizeLabel => 'File Size';

  @override
  String get videoFormatLabel => 'Media Tags';

  @override
  String get videoMoreMoviesTitle => 'More in Library';

  @override
  String get videoSynopsisTitle => 'Overview';

  @override
  String get videoLayoutCardsTooltip => 'Detailed episode cards';

  @override
  String get videoLayoutCompactTooltip => 'Compact episode grid';

  @override
  String videoSeasonsEpisodesChip(int seasons, int episodes) {
    return '$seasons Seasons · $episodes Eps';
  }

  @override
  String get editEpisodeAction => 'Edit / Match Episode';

  @override
  String get editEpisodeDialogTitle => 'Edit & Match Episode';

  @override
  String get episodeSeasonLabel => 'Season';

  @override
  String get episodeNumberLabel => 'Episode #';

  @override
  String get episodeTitleLabel => 'Episode Title';

  @override
  String get episodeSummaryLabel => 'Overview';

  @override
  String get episodeOnlineMatchHeader => 'Match Online (TMDB / Bangumi)';

  @override
  String get episodeSearchSeriesPlaceholder => 'Enter series title...';

  @override
  String get episodeFetchListBtn => 'Fetch Episodes';

  @override
  String get episodeApplySingleBtn => 'Apply';

  @override
  String episodeApplyWholeSeasonBtn(int count) {
    return 'Apply to Current Season ($count eps)';
  }

  @override
  String get episodeAppliedToast => 'Episode metadata updated';

  @override
  String episodeBatchAppliedToast(int count) {
    return 'Updated $count episodes in current season';
  }

  @override
  String get episodeNoRemoteList =>
      'No episodes found. Try another title, source, or season number.';

  @override
  String get homeContinueSection => 'Continue';

  @override
  String get homeContinueResume => 'Resume';

  @override
  String get homeContinueOnlineUnavailable =>
      'The saved chapter or its source is unavailable.';

  @override
  String get homeRecentBooks => 'Recent Books';

  @override
  String get homeRecentComics => 'Recent Comics';

  @override
  String get homeRecentVideos => 'Recent Videos';

  @override
  String get sidebarCollectionsHeader => 'Collections';

  @override
  String get cpExcerpts => 'Bookmarks & excerpts';

  @override
  String get commandPalettePlaceholder =>
      'Search titles, authors, summaries, excerpts, collections, or actions…';

  @override
  String get cpExcerptUnavailable =>
      'The work or chapter for this excerpt is unavailable.';

  @override
  String get commandPaletteItemsGroup => 'Library Items';

  @override
  String get commandPaletteCollectionsGroup => 'Collections';

  @override
  String get commandPaletteActionsGroup => 'Quick Actions';

  @override
  String get commandPaletteActionScan => 'Scan All Media Sources';

  @override
  String get commandPaletteActionToggleTheme => 'Toggle Dark / Light Theme';

  @override
  String get commandPaletteActionGoSources => 'Manage Media Sources';

  @override
  String get commandPaletteActionGoSettings => 'Open Settings';

  @override
  String get commandPaletteNoResults => 'No matching items or commands';

  @override
  String get subTypeEpub => 'EPUB E-Book';

  @override
  String get subTypeMobi => 'MOBI E-Book';

  @override
  String get subTypeAzw3 => 'AZW3 E-Book';

  @override
  String get subTypeTxt => 'TXT Plain Text';

  @override
  String get subTypePdf => 'PDF Document';

  @override
  String get settingsTabGeneral => 'General & Appearance';

  @override
  String get settingsTabScraper => 'Video Metadata';

  @override
  String get settingsTabStorage => 'Storage & Sync';

  @override
  String get settingsTabVideo => 'Video Playback';

  @override
  String get settingsTabAudio => 'Audio Playback';

  @override
  String get settingsTabOnline => 'Online Sources & Network';

  @override
  String get settingsVideoExtras => 'Subtitles & Danmaku';

  @override
  String get settingsTabAbout => 'About';

  @override
  String get episodeCustomSeasonOption => '+ Custom season name…';

  @override
  String get episodeCustomSeasonLabel => 'Custom Season Name';

  @override
  String get episodeCustomSeasonPlaceholder =>
      'e.g. Final Season, Movie, Spinoff…';

  @override
  String episodeApplySeasonToFolder(int count) {
    return 'Also move all $count episodes in this folder to this season';
  }

  @override
  String get episodeChangeCoverBtn => 'Change Still';

  @override
  String get videoMovieTab => 'Movies';

  @override
  String get scanPhaseWalking => 'Scanning folders…';

  @override
  String get scanPhaseIndexing => 'Updating index…';

  @override
  String scanPhaseCovers(int done, int total) {
    return 'Extracting covers $done / $total';
  }

  @override
  String scanSkippedDuplicates(int count) {
    return 'skipped $count duplicate(s)';
  }

  @override
  String scanFailedDirsWarning(int count, String dirs) {
    return 'Skipped $count unreadable folder(s): $dirs';
  }

  @override
  String get scanCompleteWithWarnings => 'Scan Completed with Warnings';

  @override
  String get scanFailedTitle => 'Scan Failed';

  @override
  String get scanWarningDetailsTitle => 'Scan Warnings & Skipped Folders';

  @override
  String get viewDetails => 'Details';

  @override
  String get editSource => 'Configure & Excludes';

  @override
  String get excludedSubdirsLabel => 'Excluded Subdirectories';

  @override
  String get excludedSubdirsHint =>
      'Folder name (e.g. Extras, Sample) or relative path (e.g. Series/Extras)';

  @override
  String get excludedSubdirsAddBtn => 'Add';

  @override
  String get excludedSubdirsPickBtn => 'Pick Subfolder';

  @override
  String excludedSubdirsCount(int count) {
    return '$count excluded';
  }

  @override
  String get excludedSubdirsOutsideRoot =>
      'Selected folder must be inside this media source root';

  @override
  String get excludedSubdirsPresetsLabel => 'Quick presets:';

  @override
  String get saveAndRescan => 'Save & Rescan';

  @override
  String get allAuthors => 'All Authors';

  @override
  String get filterByAuthor => 'Filter by Author';

  @override
  String get clearFilter => 'Clear Filter';

  @override
  String get scrapeSelectedVideos => 'Scrape Selected';

  @override
  String get readerCopyText => 'Copy';

  @override
  String get readerHighlightText => 'Highlight';

  @override
  String get readerRemoveHighlight => 'Remove Highlight';

  @override
  String get readerSearchSelected => 'Search';

  @override
  String get readerBookmarkSelected => 'Bookmark';

  @override
  String get readerSelectAll => 'Select All';

  @override
  String get readerCopiedToast => 'Copied to clipboard';

  @override
  String get readerHighlightAddedToast => 'Highlight saved to bookmarks';

  @override
  String get readerHighlightBadge => 'Highlight';

  @override
  String get nfoExportConfirmTitle => 'Enable .nfo & Poster Export';

  @override
  String get nfoExportConfirmBody =>
      'When enabled, scraping videos will write .nfo, poster.jpg, and fanart.jpg sidecars into your original video folders (Kodi / Emby / Jellyfin compatible).\n\nTo preserve your original files, any existing file with the same name will always be skipped and never overwritten. Continue?';

  @override
  String get nfoExportConfirmEnableBtn => 'Enable';

  @override
  String get editMetadata => 'Edit Metadata';

  @override
  String get editMetadataTitle => 'Edit Item Metadata';

  @override
  String get editMetadataTitleLabel => 'Title';

  @override
  String get editMetadataAuthorLabel => 'Author';

  @override
  String get editMetadataAuthorPlaceholder =>
      'Author name (leave blank to clear)';

  @override
  String get editMetadataSummaryLabel => 'Summary';

  @override
  String get editMetadataSummaryPlaceholder =>
      'Synopsis or description (leave blank to clear)';

  @override
  String get editMetadataPersistHint =>
      'Manual edits to title, author, and summary are preserved across rescans';

  @override
  String get editMetadataResetBtn => 'Reset Custom Edits';

  @override
  String get editMetadataSavedToast =>
      'Metadata saved (preserved across rescans)';

  @override
  String get editMetadataResetToast =>
      'Custom metadata lock cleared; rescan to restore original metadata';

  @override
  String get removeFromIndex => 'Remove from Index';

  @override
  String get removeFromIndexConfirmTitle => 'Remove Work from Index';

  @override
  String removeFromIndexConfirmBody(String title) {
    return 'Remove \"$title\" from MediaNook\'s index?\n\nThe local file will NOT be deleted, sibling files remain unaffected, and future rescans will skip this work (you can restore it anytime in Media Sources).';
  }

  @override
  String removeFromIndexSuccessToast(String title) {
    return 'Removed \"$title\" from index (local file untouched)';
  }

  @override
  String get excludedItemsLabel => 'Individually Excluded Works';

  @override
  String excludedItemsCount(int count) {
    return '$count removed';
  }

  @override
  String get importFilesBtn => 'Import Files';

  @override
  String get importFilesDialogTitle => 'Import Media Files';

  @override
  String get importFilesPdfChoiceHint =>
      'PDF file(s) detected. Choose which library to import them into:';

  @override
  String get dropFilesDialogTitle => 'Import Dropped Media Files';

  @override
  String get dropFilesHint =>
      'Supported media file(s) dropped. Confirm to add them to your library:';

  @override
  String get dropMixedDialogTitle => 'Import Dropped Folders & Files';

  @override
  String importFilesSuccessToast(int count) {
    return 'Imported $count media file(s)';
  }

  @override
  String importFilesPartialToast(int imported, int skipped) {
    return 'Imported $imported file(s); skipped $skipped unsupported file(s)';
  }

  @override
  String singleFileSourceBadge(int count) {
    return 'Single file(s) · $count';
  }

  @override
  String get includedFilesLabel => 'Imported Single Files';

  @override
  String get addMoreFilesBtn => 'Add Files';

  @override
  String get videoPlaybackErrorTitle => 'Unable to play';

  @override
  String get videoPlaybackErrorFileMissing =>
      'The video file cannot be found. It may have been moved or renamed, or its disk may be disconnected.';

  @override
  String videoPlaybackErrorFailed(String detail) {
    return 'This video cannot be played. The file may be damaged, or the format/decoder may be unsupported.$detail';
  }

  @override
  String get videoPlaybackRetry => 'Retry';

  @override
  String get videoPlaybackOpenExternal => 'Open in External Player';

  @override
  String get navAudio => 'Audio';

  @override
  String get mediaTypeAudio => 'Audio';

  @override
  String totalAudiosCount(int count) {
    return '$count audio items';
  }

  @override
  String tracksCount(int count) {
    return '$count tracks';
  }

  @override
  String get singleAudio => 'Single Audio / Episode';

  @override
  String get audioAlbum => 'Album / Audiobook';

  @override
  String get emptyAudiosTitle => 'No audio yet';

  @override
  String get emptyAudiosSubtitle =>
      'Go to Media Sources to mount local music, audiobook, or podcast folders (MP3, FLAC, M4A, M4B, OGG, OPUS, WAV, etc.)';

  @override
  String get audioPlayNow => 'Play Now';

  @override
  String get audioPlayNext => 'Play Next';

  @override
  String get audioAddToQueue => 'Add to Queue';

  @override
  String get audioAddedToQueueToast => 'Added to playback queue';

  @override
  String get navOnline => 'Online';

  @override
  String get onlineSourcesBtn => 'Online';

  @override
  String get onlineSourcesManageTitle => 'Manage Online Sources';

  @override
  String get onlineSourcesManageSubtitle =>
      'Configure custom JSON & Legado-compatible rules for books, comics, videos, and audio';

  @override
  String get commandPaletteActionGoOnline => 'Open Online Discover';

  @override
  String get scrollLeft => 'Scroll left';

  @override
  String get scrollRight => 'Scroll right';

  @override
  String get audioNowPlayingTitle => 'Now Playing';

  @override
  String get audioQueueEmpty => 'Playback queue is empty';

  @override
  String get audioLoopAll => 'Repeat All';

  @override
  String get audioLoopOne => 'Repeat One';

  @override
  String get audioLoopOff => 'Sequential';

  @override
  String get audioSleepAfterTrackShort => 'End of track';

  @override
  String get audioSourceOnline => 'Online Audio';

  @override
  String get audioSourceLocal => 'Local Audio';

  @override
  String get audioRewind15s => 'Rewind 15s';

  @override
  String get audioForward30s => 'Forward 30s';

  @override
  String get audioPreviousTrack => 'Previous Track';

  @override
  String get audioNextTrack => 'Next Track';

  @override
  String get audioPlay => 'Play';

  @override
  String get audioPause => 'Pause';

  @override
  String get audioSpeedTooltip => 'Playback speed (click to cycle)';

  @override
  String get audioSleepActiveTooltip =>
      'Sleep timer active (click to configure)';

  @override
  String get audioShuffleOn => 'Shuffle (On)';

  @override
  String get audioShuffleOff => 'Shuffle (Off)';

  @override
  String get audioShuffle => 'Shuffle';

  @override
  String get audioMute => 'Mute';

  @override
  String get audioUnmute => 'Unmute';

  @override
  String get audioLyricsAndNowPlaying => 'Lyrics & Now Playing';

  @override
  String audioQueueCount(int count) {
    return 'Queue ($count)';
  }

  @override
  String get audioStopAndClose => 'Stop and close mini-player';

  @override
  String audioPlaybackSpeed(String speed) {
    return 'Playback Speed · $speed';
  }

  @override
  String get audioSetDefaultSpeed => 'Set as default';

  @override
  String get audioSleepTimer => 'Sleep Timer';

  @override
  String get audioSleepTimerAfterTrack =>
      'Sleep Timer · Stop after current track';

  @override
  String audioSleepTimerRemaining(String remaining) {
    return 'Sleep Timer · $remaining left';
  }

  @override
  String get audioSleepOff => 'Off';

  @override
  String audioSleepMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get audioSleepAfterCurrentTrack => 'End of Track';

  @override
  String get audioLyricsTab => 'Lyrics';

  @override
  String audioLyricsTabWithSource(String source) {
    return 'Lyrics ($source)';
  }

  @override
  String get audioEmbeddedLyrics => 'Embedded';

  @override
  String get audioClearQueue => 'Clear Queue';

  @override
  String get audioNoLyricsTitle => 'No lyrics file or embedded lyrics found';

  @override
  String get audioNoLyricsHint =>
      'Place a matching .lrc file alongside the audio for synced lyrics';

  @override
  String get audioAllTracks => 'All Tracks';

  @override
  String get audioPlayAll => 'Play All';

  @override
  String audioResumeTrack(int track, String time) {
    return 'Resume · Track $track · $time';
  }

  @override
  String audioResumeSingle(String time) {
    return 'Resume · $time';
  }

  @override
  String get audioLyricsAndDetail => 'Lyrics / Now Playing';

  @override
  String get audioQueueTitle => 'Playback Queue';

  @override
  String audioAddedTracksToQueue(int count) {
    return 'Added $count track(s) to queue';
  }

  @override
  String audioInsertedNextToast(String title) {
    return 'Queued \"$title\" to play next';
  }

  @override
  String audioAddedTrackToast(String title) {
    return 'Added \"$title\" to queue';
  }

  @override
  String get onlineSectionDiscover => 'Discover';

  @override
  String get onlineSectionFavorites => 'Favorites';

  @override
  String get onlineSectionHistory => 'History';

  @override
  String get onlineFavoriteAdd => 'Favorite';

  @override
  String get onlineFavoriteAdded => 'Favorited';

  @override
  String get onlineFavoriteAddedToast => 'Added to Online Favorites';

  @override
  String get onlineFavoriteRemovedToast => 'Removed from Favorites';

  @override
  String get onlineFavoritesEmptyTitle => 'No Online Favorites Yet';

  @override
  String get onlineFavoritesEmptySubtitle =>
      'Tap Favorite on any online book, comic, video, or audio detail page to pin and manage it here';

  @override
  String get onlineHistoryEmptyTitle => 'No Online History Yet';

  @override
  String get onlineHistoryEmptySubtitle =>
      'Reading online books/comics or playing online videos/audio automatically saves progress here for quick resume';

  @override
  String get onlineHistoryClearAll => 'Clear History';

  @override
  String get onlineHistorySelectDeleteBtn => 'Select & Delete';

  @override
  String onlineHistoryDeleteSelectedBtn(int count) {
    return 'Delete Selected ($count)';
  }

  @override
  String get onlineHistoryDeleteSelectedConfirmTitle =>
      'Delete Selected Online History';

  @override
  String onlineHistoryDeleteSelectedConfirmBody(int count) {
    return 'Delete the $count selected online history entries? (Online favorites and local library are unaffected.)';
  }

  @override
  String onlineHistoryDeletedSelectedToast(int count) {
    return 'Deleted $count online history entries';
  }

  @override
  String get onlineHistoryClearConfirmTitle => 'Clear Online History';

  @override
  String get onlineHistoryClearConfirmBody =>
      'This clears online reading, watching, and listening history for the current filter (favorites and local library are unaffected).';

  @override
  String get onlineHistoryRemovedToast => 'Removed from online history';

  @override
  String get onlineHistoryClearedToast => 'Cleared online history';

  @override
  String get onlineSourceMissingToast =>
      'The original online source was deleted and cannot be opened';

  @override
  String onlineSearchingProgress(int done, int total, int count) {
    return 'Searching $done / $total sources ($count results so far)...';
  }

  @override
  String get onlineStopSearch => 'Stop';

  @override
  String get onlineRemoveFavoriteTooltip => 'Remove favorite';

  @override
  String get onlineRemoveHistoryTooltip => 'Remove from history';

  @override
  String get recentSourceLocal => 'Local Library';

  @override
  String get recentSourceOnline => 'Online History';

  @override
  String readerChapterNumber(int num) {
    return 'Chapter $num';
  }

  @override
  String videoResumeWithBadge(String badge, String time) {
    return 'Resume · $badge $time';
  }

  @override
  String videoResumeWithTime(String time) {
    return 'Resume · $time';
  }

  @override
  String get bcSortRatingDesc => 'Top Rated';

  @override
  String get bcSortYearDesc => 'Release Year';

  @override
  String get bcBadgeVideo => 'Video Collection';

  @override
  String get bcBadgeComic => 'Comic Collection';

  @override
  String get bcBadgeAudio => 'Audio Collection';

  @override
  String get bcBadgeBook => 'Book Collection';

  @override
  String bcCountVideo(int count) {
    return '$count videos';
  }

  @override
  String bcCountComic(int count) {
    return '$count comics';
  }

  @override
  String bcCountAudio(int count) {
    return '$count albums';
  }

  @override
  String get bcActionContinueWatch => 'Continue Watching';

  @override
  String get bcActionStartWatch => 'Start Watching';

  @override
  String get bcActionContinueListen => 'Continue Listening';

  @override
  String get bcActionStartListen => 'Start Listening';

  @override
  String bcProgressWatched(int percent) {
    return 'Watched $percent%';
  }

  @override
  String bcLastProgressTitle(String title) {
    return 'Last played: $title';
  }

  @override
  String bcFirstItemTitle(String title) {
    return 'First item: $title';
  }

  @override
  String get bcViewGridTooltip => 'Poster Grid View';

  @override
  String get bcViewListTooltip => 'List View';

  @override
  String get cpScopeCollections => 'Collections';

  @override
  String get cpScopeActions => 'Actions';

  @override
  String get cpSubTypeComicSingle => 'One-shot';

  @override
  String get cpSubTypeComicSeries => 'Series';

  @override
  String get cpSubTypeVideoSingle => 'Movie';

  @override
  String get cpSubTypeVideoCollection => 'Series';

  @override
  String get cpSubTypeAudioSingle => 'Single';

  @override
  String get cpSubTypeAudioAlbum => 'Album';

  @override
  String cpCollectionCountBooks(int count) {
    return '$count books';
  }

  @override
  String get cpCollectionBadge => 'Collection';

  @override
  String get cpHintSelect => 'Select';

  @override
  String get cpHintOpen => 'Open';

  @override
  String get cpHintSwitchTab => 'Switch Filter';

  @override
  String cpShowingCount(int count) {
    return 'Showing $count';
  }

  @override
  String get stVideoSectionTitle => 'Playback & Progress';

  @override
  String get stVideoUseBuiltInTitle => 'Use Built-in Video Player by Default';

  @override
  String get stVideoUseBuiltInSubtitle =>
      'Play directly inside the app with speed, auto-next, danmaku, and subtitles; turn off to launch an external player';

  @override
  String get stVideoRememberProgressTitle => 'Remember Video Progress & Resume';

  @override
  String get stVideoRememberProgressSubtitle =>
      'Automatically save playback position and episode for seamless resume';

  @override
  String get stDanmakuSourcesTitle => 'Custom Danmaku Sources';

  @override
  String get stDanmakuSourcesEmpty =>
      'No online danmaku sources yet (supports Dandanplay v2, custom JSON/XML APIs, or direct URLs)';

  @override
  String stDanmakuSourcesSummary(int total, int enabled) {
    return '$total danmaku sources configured ($enabled enabled)';
  }

  @override
  String get stDanmakuManageBtn => 'Manage Danmaku Sources';

  @override
  String get stSubtitleConfigHint =>
      'Online Subtitle Search (optional; OpenSubtitles API key is DPAPI-encrypted locally and excluded from backups)';

  @override
  String get stSubtitleOpenSubPlaceholder =>
      'OpenSubtitles.com API Key (optional)...';

  @override
  String stSubtitleCustomApiHint(Object lang, Object query) {
    return 'Custom subtitle search API URL (optional, e.g. https://sub.example.com/search?query=$query&lang=$lang)';
  }

  @override
  String get stAudioSectionTitle => 'Local Audio & Audiobook Playback';

  @override
  String get stAudioRememberTitle => 'Remember Audio & Audiobook Progress';

  @override
  String get stAudioRememberSubtitle =>
      'Automatically save last played track and timestamp for long audio, podcasts, and multi-track audiobooks';

  @override
  String get stAudioResumeThresholdTitle =>
      'Single-Track Auto-Resume Threshold';

  @override
  String get stAudioResumeThresholdSubtitle =>
      'Tracks longer than this duration resume where you left off; shorter songs start from the beginning';

  @override
  String get stAudioResumeAll => 'Resume all audio tracks';

  @override
  String get stAudioResume3Min => 'Longer than 3 minutes (Recommended)';

  @override
  String get stAudioResume10Min => 'Longer than 10 minutes';

  @override
  String get stAudioResume30Min => 'Longer than 30 minutes';

  @override
  String get stAudioMiniLyricsTitle => 'Show Live Lyrics in Mini-Player Bar';

  @override
  String get stAudioMiniLyricsSubtitle =>
      'Display the active lyric line in the mini-player subtitle when .lrc or embedded synced lyrics exist';

  @override
  String get stOnlineJsSandboxTitle =>
      'Enable Sandboxed JS Rule Engine (QuickJS)';

  @override
  String get stOnlineJsSandboxSubtitle =>
      'Execute Legado @js: / <js> and AES/DES/3DES scripts in an isolated QuickJS sandbox with zero disk/OS access (3s timeout / 32 MB RAM limit)';

  @override
  String get stOnlineJsAjaxTitle =>
      'Allow JS Sandbox Secondary Requests (java.ajax)';

  @override
  String get stOnlineJsAjaxSubtitle =>
      'Allows public http/https URLs only, blocks localhost/private IPs against SSRF, and caps each run at 5 sub-requests';

  @override
  String get stOnlineSystemProxyTitle =>
      'Auto-Follow Windows System Proxy When Blank';

  @override
  String get stOnlineSystemProxySubtitle =>
      'Uses Windows system proxy automatically when HTTP proxy is empty (shared by online sources, TMDB, danmaku, and subtitles; loopback stays direct)';

  @override
  String get stProxyAutoFollowSuffix =>
      ' (leave blank to auto-follow Windows system proxy)';

  @override
  String get odNoExploreTitle => 'No Explore Sources';

  @override
  String get odNoSearchTitle => 'No Search Sources';

  @override
  String get odNoExploreMessage =>
      'No enabled sources under this filter define an exploreUrl. Enter a keyword to search instead.';

  @override
  String get odNoSearchMessage =>
      'Please add and enable an online rule source that supports search.';

  @override
  String odEnabledSourcesBadge(int count) {
    return '$count enabled sources';
  }

  @override
  String get odManageSourcesBtn => 'Manage Sources';

  @override
  String get odAllEnabledSourcesOption => 'All Enabled Sources';

  @override
  String get odSearchPlaceholder =>
      'Search books, comics, videos, or audio across sources...';

  @override
  String get odSearchBtn => 'Search';

  @override
  String get odExploreBtn => 'Explore';

  @override
  String get odExploreResultsTitle => 'Explore';

  @override
  String get odSearchResultsTitle => 'Search Results';

  @override
  String odPageResultSummary(int page, int count) {
    return 'Page $page · $count items';
  }

  @override
  String get odPrevPage => 'Previous Page';

  @override
  String get odNextPage => 'Next Page';

  @override
  String odPartialSourceError(String errors) {
    return 'Some sources failed: $errors';
  }

  @override
  String get odEmptyFirstSourceTitle => 'Add Your First Online Rule Source';

  @override
  String get odEmptyFirstSourceSubtitle =>
      'Supports custom JSON rules (JSONPath / CSS / Regex) and Legado book sources for online books, comics, videos, and audio.';

  @override
  String get odEmptyManageBtn => 'Import / Manage Sources';

  @override
  String get odEmptyNoMatches => 'No matching results found';

  @override
  String get odEmptyPrompt =>
      'Enter keywords to search, or click Explore to browse online catalogs';

  @override
  String get odAllDisabledHint =>
      'All rule sources are currently disabled. Enable at least one in Manage Sources.';

  @override
  String odEnabledReadyHint(int count) {
    return '$count enabled rule sources ready';
  }

  @override
  String odDetailLoadFailed(String error) {
    return 'Failed to load details & chapters: $error';
  }

  @override
  String get odAudioPlayToastTitle => 'Playing Online Audio';

  @override
  String odResumeRead(String title) {
    return 'Resume · $title';
  }

  @override
  String odResumeWatch(String title) {
    return 'Resume · $title';
  }

  @override
  String odResumePlay(String title) {
    return 'Resume · $title';
  }

  @override
  String get odActionStartRead => 'Start Reading';

  @override
  String get odActionWatchNow => 'Watch Now';

  @override
  String get odActionPlayAll => 'Play All';

  @override
  String get odUnitBook => 'ch.';

  @override
  String get odUnitComic => 'ch.';

  @override
  String get odUnitVideo => 'ep.';

  @override
  String get odUnitAudio => 'tracks';

  @override
  String get odRefreshToc => 'Refresh Chapters';

  @override
  String odTocHeaderCount(int count, String unit) {
    return 'Chapters · $count $unit';
  }

  @override
  String get odFilterChaptersPlaceholder => 'Filter chapters...';

  @override
  String get odSortDesc => 'Descending';

  @override
  String get odSortAsc => 'Ascending';

  @override
  String get odTocEmptyRuleHint =>
      'No chapters or episodes parsed. Check the source\'s tocRule.';

  @override
  String get odTocEmptyFilterHint => 'No matching chapters';

  @override
  String odBookChapterLoadFailed(String error) {
    return 'Failed to load chapter: $error';
  }

  @override
  String get odBookDecreaseFont => 'Decrease Font Size';

  @override
  String get odBookIncreaseFont => 'Increase Font Size';

  @override
  String get odBookSwitchTheme => 'Switch Paper Theme';

  @override
  String get odBookReload => 'Reload';

  @override
  String get odBookEmptyContent =>
      'This chapter has no text content. Check contentRule.content.';

  @override
  String get odBookPrevChapter => 'Prev Chapter';

  @override
  String get odBookNextChapter => 'Next Chapter';

  @override
  String odBookTocTitle(int count) {
    return 'Contents ($count)';
  }

  @override
  String odComicChapterLoadFailed(String error) {
    return 'Failed to load comic chapter: $error';
  }

  @override
  String odComicPageLoadFailed(int page) {
    return 'Failed to load page $page';
  }

  @override
  String odComicPageLoading(int page) {
    return 'Loading page $page...';
  }

  @override
  String odComicTotalPages(int count) {
    return '$count pages';
  }

  @override
  String get odComicSwitchSingle => 'Switch to Single Page';

  @override
  String get odComicSwitchWebtoon => 'Switch to Webtoon Scroll';

  @override
  String get odComicEmptyImages =>
      'No image URLs found for this chapter. Check contentRule.images.';

  @override
  String get odComicPrevChapter => 'Prev Chapter';

  @override
  String get odComicNextChapter => 'Next Chapter';

  @override
  String odComicPageProgress(int current, int total) {
    return 'Page $current / $total';
  }

  @override
  String odComicTocTitle(int count) {
    return 'Chapters ($count)';
  }

  @override
  String get osmDefaultSampleQuery => 'sample';

  @override
  String get osmBatchEnableDone => 'Batch Enable Complete';

  @override
  String get osmBatchDisableDone => 'Batch Disable Complete';

  @override
  String osmBatchEnableMsg(int count) {
    return 'Enabled $count online rule sources';
  }

  @override
  String osmBatchDisableMsg(int count) {
    return 'Disabled $count online rule sources';
  }

  @override
  String get osmBatchDeleteTitle => 'Delete Online Rule Sources';

  @override
  String osmBatchDeleteBody(int count) {
    return 'Delete $count selected online rule sources? This cannot be undone.';
  }

  @override
  String osmConfirmDeleteCount(int count) {
    return 'Delete ($count)';
  }

  @override
  String get osmBatchDeleteDone => 'Batch Delete Complete';

  @override
  String osmBatchDeleteMsg(int count) {
    return 'Deleted $count online rule sources';
  }

  @override
  String get osmErrJsonEmpty => 'Rule JSON cannot be empty';

  @override
  String get osmErrSingleObject =>
      'Single edit requires a JSON object (use Paste JSON above for batch import)';

  @override
  String get osmErrMissingBaseUrl =>
      'Missing baseUrl (or Legado bookSourceUrl)';

  @override
  String osmErrJsonSyntax(String error) {
    return 'JSON syntax error: $error';
  }

  @override
  String get osmSavedTitle => 'Source Saved';

  @override
  String osmSavedMsg(String name) {
    return '\"$name\" saved to local rule store';
  }

  @override
  String osmSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get osmPasteTitle => 'Paste JSON Rules';

  @override
  String get osmPasteSubtitle =>
      'Supports MediaNook JSON or Legado book source JSON (single object or array)';

  @override
  String get osmPastePlaceholder =>
      'Paste a JSON object or rule array [...] here...';

  @override
  String get osmImportRulesBtn => 'Import Rules';

  @override
  String get osmErrNoValidBaseUrl => 'No valid rule entries with baseUrl found';

  @override
  String get osmImportDoneTitle => 'Import Complete';

  @override
  String osmImportDoneMsg(int count) {
    return 'Imported/updated $count online rule sources';
  }

  @override
  String osmJsonParseFailed(String error) {
    return 'JSON parse failed: $error';
  }

  @override
  String get osmImportFailedTitle => 'Import Failed';

  @override
  String get osmFileNoValidSources =>
      'No valid online rule sources found in file';

  @override
  String get osmFileImportOkTitle => 'File Imported';

  @override
  String osmFileImportOkMsg(String fileName, int count) {
    return 'Imported/updated $count sources from $fileName';
  }

  @override
  String get osmFileImportFailedTitle => 'File Import Failed';

  @override
  String get osmUrlTitle => 'Import Rules from URL';

  @override
  String get osmUrlSubtitle =>
      'Enter a public rule JSON URL to fetch, merge, and deduplicate';

  @override
  String get osmFetchAndImportBtn => 'Fetch & Import';

  @override
  String get osmErrInvalidUrl => 'Please enter a valid URL';

  @override
  String get osmErrUrlNoValidList =>
      'No valid rule list returned from this URL';

  @override
  String get osmUrlImportDoneTitle => 'URL Import Complete';

  @override
  String osmUrlImportDoneMsg(int count) {
    return 'Imported/updated $count online rule sources';
  }

  @override
  String osmUrlFetchFailed(String error) {
    return 'Fetch failed: $error';
  }

  @override
  String get osmExportEmptyTitle => 'Nothing to Export';

  @override
  String get osmExportEmptyMsg =>
      'No online rule sources under the current filter';

  @override
  String get osmExportCopiedTitle => 'Copied Rule JSON';

  @override
  String osmExportCopiedMsg(int count) {
    return 'Copied $count rules to clipboard (sensitive headers redacted)';
  }

  @override
  String get osmDialogTitle => 'Online Rule Sources';

  @override
  String get osmDialogSubtitle =>
      'Custom JSON rules and Legado-compatible sources for books, comics, videos, and audio';

  @override
  String get osmPasteJsonBtn => 'Paste JSON';

  @override
  String get osmImportFileBtn => 'Import File';

  @override
  String get osmImportUrlBtn => 'Import URL';

  @override
  String get osmExportCopyBtn => 'Copy Export';

  @override
  String get osmNewTemplateBtn => 'New Template';

  @override
  String get osmBatchFinishBtn => 'Done Batch';

  @override
  String get osmBatchManageBtn => 'Batch Manage';

  @override
  String osmBatchSelectedCount(int selected, int total) {
    return 'Selected $selected / $total';
  }

  @override
  String get osmDeselectAll => 'Clear Selection';

  @override
  String osmSelectAllVisible(int count) {
    return 'Select All ($count)';
  }

  @override
  String get osmInvertSelection => 'Invert';

  @override
  String get osmBatchEnableBtn => 'Enable Selected';

  @override
  String get osmBatchDisableBtn => 'Disable Selected';

  @override
  String osmDeleteSelectedBtn(int count) {
    return 'Delete ($count)';
  }

  @override
  String get osmEmptyTitle => 'No Online Rule Sources';

  @override
  String get osmEmptySubtitle =>
      'Click Paste JSON or New Template above to get started';

  @override
  String get osmEditorNewTitle => 'New Rule (JSON)';

  @override
  String get osmEditorTitle => 'Rule JSON Editor';

  @override
  String osmTemplateSuffix(String type) {
    return '$type Template';
  }

  @override
  String get osmEditorPlaceholder =>
      'Select a source on the left, or click a template button above to author a JSON rule...';

  @override
  String get osmTestQueryPlaceholder => 'Test keyword (blank tests exploreUrl)';

  @override
  String get osmTestRuleBtn => 'Test Rule';

  @override
  String get osmSaveRuleBtn => 'Save Rule';

  @override
  String osmTestFirstHit(String title) {
    return 'First hit: $title';
  }

  @override
  String osmTestFirstChapter(String title) {
    return ' · 1st ch.: $title';
  }

  @override
  String osmTestPreview(String preview) {
    return 'Preview: $preview';
  }

  @override
  String osmJsTooltipAndroidOnly(String fields) {
    return 'Uses Android-only JVM/system APIs unsupported in desktop sandbox (fields: $fields)';
  }

  @override
  String osmJsTooltipSandboxEnabled(String fields) {
    return 'Contains JS scripts (fields: $fields), executed in isolated QuickJS sandbox';
  }

  @override
  String osmJsTooltipSandboxDisabled(String fields) {
    return 'Contains JS scripts (fields: $fields). Enable QuickJS sandbox in Settings to run.';
  }

  @override
  String get osmDeleteSourceTooltip => 'Delete Source';

  @override
  String vpOsdResumed(String time) {
    return 'Resumed from $time';
  }

  @override
  String vpErrOnlineStreamResolve(String error) {
    return 'Failed to resolve online stream: $error';
  }

  @override
  String get vpErrOnlineStreamEmpty => 'No playable video stream URL extracted';

  @override
  String get vpOnlineSubtitleLabel => 'Online Subtitles';

  @override
  String get vpOnlineDanmakuSourceLabel => 'Online Danmaku';

  @override
  String vpOsdOnlineDanmakuLoaded(int count) {
    return 'Loaded $count online danmaku';
  }

  @override
  String vpOsdLocalDanmakuLoaded(int count) {
    return 'Auto-loaded local danmaku ($count)';
  }

  @override
  String vpOsdAutoDanmakuLoaded(int count) {
    return 'Auto-matched $count danmaku';
  }

  @override
  String get vpOsdAutoNextEpisode => 'Playing next episode...';

  @override
  String vpOsdSpeed(String speed) {
    return 'Speed $speed';
  }

  @override
  String vpOsdUnmuted(int percent) {
    return 'Unmuted ($percent%)';
  }

  @override
  String get vpOsdMuted => 'Muted';

  @override
  String get vpOsdSubReadFailed => 'Unable to read subtitle file';

  @override
  String vpOsdSubLoaded(String name) {
    return 'Loaded subtitle: $name';
  }

  @override
  String get vpOsdSubEmpty => 'Subtitle file is empty or unreadable';

  @override
  String vpOsdLocalSubLoaded(String name) {
    return 'Loaded local subtitle: $name';
  }

  @override
  String get vpOsdSubSavedAndLoaded => 'Subtitle saved and loaded';

  @override
  String vpOsdOnlineSubLoaded(String name) {
    return 'Loaded online subtitle: $name';
  }

  @override
  String vpOsdDanmakuLoaded(int count) {
    return 'Loaded $count danmaku';
  }

  @override
  String get vpOsdOnlineExternalUnsupported =>
      'Online streams are only supported in the built-in player';

  @override
  String vpOsdVolume(int percent) {
    return 'Volume $percent%';
  }

  @override
  String get vpOsdDanmakuOn => 'Danmaku On';

  @override
  String get vpOsdDanmakuOff => 'Danmaku Off';

  @override
  String get vpBack => 'Back';

  @override
  String get vpExternalPlay => 'External';

  @override
  String get vpAspectFill => 'Fill';

  @override
  String get vpAspectStretch => 'Stretch';

  @override
  String get vpAspectAuto => 'Original';

  @override
  String get vpPauseTooltip => 'Pause (Space)';

  @override
  String get vpPlayTooltip => 'Play (Space)';

  @override
  String get vpPrevEpisode => 'Previous Episode';

  @override
  String get vpNextEpisode => 'Next Episode';

  @override
  String get vpSeekBack10 => 'Rewind 10s';

  @override
  String get vpSeekForward10 => 'Forward 10s';

  @override
  String get vpDanmakuLabel => 'Danmaku';

  @override
  String vpDanmakuLabelCount(int count) {
    return 'Danmaku ($count)';
  }

  @override
  String get vpSubtitlesLabel => 'Subtitles';

  @override
  String vpEpisodesLabelCount(int current, int total) {
    return 'Episodes ($current/$total)';
  }

  @override
  String get vpSettingsLabel => 'Settings';

  @override
  String get vpQuickSpeed => 'Playback speed';

  @override
  String get vpNormalSpeed => 'Normal';

  @override
  String get vpUnmute => 'Unmute (M)';

  @override
  String get vpHideComments => 'Hide danmaku (D)';

  @override
  String get vpShowComments => 'Show danmaku (D)';

  @override
  String get vpEpisodePicker => 'Episodes';

  @override
  String get vpMuteTooltip => 'Mute (M)';

  @override
  String get vpExitFullscreenTooltip => 'Exit Fullscreen (F)';

  @override
  String get vpFullscreenTooltip => 'Fullscreen (F)';

  @override
  String get vpDrawerSettingsTitle => 'Playback Settings';

  @override
  String get vpDrawerSettingsSubtitle =>
      'Auto-next, aspect ratio, audio tracks & shortcuts';

  @override
  String get vpDrawerDanmakuTitle => 'Danmaku & Sources';

  @override
  String get vpDrawerDanmakuTabTip => 'Danmaku Settings';

  @override
  String vpDrawerDanmakuOnlineCount(int count) {
    return '$count online sources enabled';
  }

  @override
  String vpDrawerDanmakuLoadedCount(int count) {
    return '$count danmaku loaded';
  }

  @override
  String get vpDrawerSubtitlesTitle => 'Subtitles & Audio';

  @override
  String get vpDrawerSubtitlesSubtitleDefault =>
      'External / online subtitles & style';

  @override
  String vpDrawerSubtitlesTracksSummary(int embedded, int local) {
    return '$embedded embedded · $local local';
  }

  @override
  String get vpDrawerSpeedTitle => 'Playback Speed';

  @override
  String vpDrawerSpeedSubtitle(String speed) {
    return 'Current $speed · Range 0.25x – 4.0x';
  }

  @override
  String vpDrawerEpisodesTitle(int count) {
    return 'Episodes ($count)';
  }

  @override
  String get vpDrawerEpisodesTabTip => 'Episodes';

  @override
  String vpDrawerEpisodesSubtitle(int current, int total) {
    return 'Playing episode $current / $total';
  }

  @override
  String get vpSecBehavior => 'Playback Behavior';

  @override
  String get vpAutoNextTitle => 'Auto-Play Next Episode';

  @override
  String get vpAutoNextSubtitle =>
      'Automatically switch to the next episode when the current one finishes';

  @override
  String get vpAutoNextShortTitle => 'Auto-play next episode';

  @override
  String get vpOsdAutoNextOn => 'Auto-play next episode enabled';

  @override
  String get vpOsdAutoNextOff => 'Auto-play next episode disabled';

  @override
  String get vpRememberProgressTitle => 'Remember Progress & Resume';

  @override
  String get vpRememberProgressSubtitle =>
      'Automatically save timestamp and episode for seamless resume';

  @override
  String get vpOsdRememberOn => 'Progress resume enabled';

  @override
  String get vpOsdRememberOff => 'Progress resume disabled';

  @override
  String get vpSecAspect => 'Aspect Ratio';

  @override
  String vpOsdAspectChanged(String mode) {
    return 'Aspect ratio: $mode';
  }

  @override
  String get vpSecAudioTracks => 'Audio Tracks';

  @override
  String get vpAudioDefaultTrack => 'Using default audio track (auto)';

  @override
  String vpAudioTrackNumber(String id) {
    return 'Audio #$id';
  }

  @override
  String vpOsdAudioSwitched(String name) {
    return 'Audio track: $name';
  }

  @override
  String get vpSecQuickTools => 'Quick Actions & Shortcuts';

  @override
  String vpSpeedBtnLabel(String speed) {
    return 'Speed $speed';
  }

  @override
  String get vpOpenExternalBtn => 'Open in External Player';

  @override
  String get vpShortcutPlayPause => 'Play/Pause';

  @override
  String get vpShortcutSeek => 'Seek';

  @override
  String get vpShortcutVolume => 'Volume';

  @override
  String get vpShortcutDanmaku => 'Danmaku';

  @override
  String get vpShortcutFullscreen => 'Fullscreen';

  @override
  String get vpShortcutSpeed => 'Speed';

  @override
  String get vpSecCurrentSpeed => 'Current Speed';

  @override
  String get vpSpeedPresetsHint =>
      'Quick presets (click to switch, × removes custom)';

  @override
  String get vpSecCustomSpeed => 'Custom Value (0.25 – 4.0)';

  @override
  String get vpCustomSpeedPlaceholder => 'e.g. 1.35 or 2.25';

  @override
  String get vpApply => 'Apply';

  @override
  String get vpInvalidSpeedRange => 'Enter a number between 0.25 and 4.0';

  @override
  String get vpSavePresetBtn => '+ Save Preset';

  @override
  String vpSetDefaultSpeedBtn(String speed) {
    return 'Set as Default Speed ($speed)';
  }

  @override
  String get vpSecDanmakuToggle => 'Danmaku & Source';

  @override
  String get vpEnableDanmakuTitle => 'Enable Danmaku Overlay (D)';

  @override
  String vpDanmakuEmptyStatus(int count) {
    return 'No danmaku loaded · $count online sources configured';
  }

  @override
  String vpDanmakuLoadedStatus(int count, String source) {
    return '$count loaded · Source: $source';
  }

  @override
  String get vpUnknownSource => 'Unknown';

  @override
  String get vpMatchLoadDanmakuBtn => 'Match / Load Danmaku';

  @override
  String get vpSecAppearance => 'Appearance';

  @override
  String get vpDanmakuOffset => 'Time Offset';

  @override
  String get vpDanmakuOpacity => 'Opacity';

  @override
  String get vpDanmakuFontSize => 'Font Size';

  @override
  String get vpDanmakuArea => 'Display Area';

  @override
  String get vpDanmakuScrollSpeed => 'Scroll Duration (lower = faster)';

  @override
  String get vpSecFilters => 'Filters & Blocking';

  @override
  String get vpBlockTop => 'Block Top';

  @override
  String get vpBlockBottom => 'Block Bottom';

  @override
  String get vpBlockKeywordPlaceholder => 'Enter keyword and press Enter...';

  @override
  String get vpSecSubLoadSwitch => 'Load & Switch Subtitles';

  @override
  String get vpLoadLocalSubBtn => 'Load Local Subtitle...';

  @override
  String get vpSearchOnlineSubBtn => 'Search Online Subtitles';

  @override
  String get vpDisableSubBtn => 'Turn Off Subtitles';

  @override
  String get vpOsdSubDisabled => 'Subtitles off';

  @override
  String vpActiveExternalSub(String name) {
    return 'Active external subtitle: $name';
  }

  @override
  String get vpSecLocalAndEmbeddedSubs => 'Local & Embedded Subtitles';

  @override
  String get vpLocalSameDirSubs => 'Same-Folder Subtitles';

  @override
  String get vpLocalNoSubsFound =>
      'No .srt / .ass / .vtt files found in folder';

  @override
  String get vpEmbeddedSubs => 'Embedded Subtitle Tracks';

  @override
  String get vpEmbeddedNoSubs => 'No embedded subtitle tracks';

  @override
  String vpSubTrackNumber(String id) {
    return 'Subtitle #$id';
  }

  @override
  String get vpSecSubStyle => 'Subtitle Style';

  @override
  String get vpSubOriginal => 'Original';

  @override
  String get vpSubScaled => 'Scaled';

  @override
  String get vpSubCustom => 'Custom';

  @override
  String get vpSubOriginalHint =>
      'Keep ASS / SSA fonts, colors, positioning and effects. Plain text uses your custom settings.';

  @override
  String get vpSubScaledHint =>
      'Resize styled subtitles. Scaling may affect positioned effects.';

  @override
  String get vpSubCustomHint =>
      'Replace text styling and positioning, including effects. Bitmap subtitles retain their appearance.';

  @override
  String get vpSubScale => 'Scale';

  @override
  String get vpSubOutline => 'Black outline';

  @override
  String get vpSubColor => 'Text color';

  @override
  String get vpSubWhite => 'White';

  @override
  String get vpSubGold => 'Gold';

  @override
  String get vpSubMint => 'Mint';

  @override
  String get vpSubSky => 'Sky blue';

  @override
  String get vpSubRose => 'Pink';

  @override
  String get vpSubFontYaHei => 'YaHei UI';

  @override
  String get vpSubFontSong => 'SimSun';

  @override
  String get vpSubFontHei => 'SimHei';

  @override
  String get vpSubFontKai => 'KaiTi';

  @override
  String get vpSubFontSize => 'Font Size';

  @override
  String get vpSubBottomMargin => 'Bottom Margin';

  @override
  String get vpSecAutoPlay => 'Auto-Play';

  @override
  String get vpDlgCustomDanmakuDefaultName => 'Custom Danmaku Source';

  @override
  String get vpDlgAddDanmakuTitle => 'Add Danmaku Source';

  @override
  String get vpDlgEditDanmakuTitle => 'Edit Danmaku Source';

  @override
  String get vpDlgDanmakuEditorSubtitle =>
      'Supports Dandanplay v2 API, custom JSON/XML APIs, or direct URL templates';

  @override
  String get vpDlgProtocolType => 'Protocol';

  @override
  String get vpDlgProtoDandan => 'Dandanplay API';

  @override
  String get vpDlgProtoDandanShort => 'Dandanplay';

  @override
  String get vpDlgProtoGeneric => 'Generic JSON/XML';

  @override
  String get vpDlgProtoGenericShort => 'Custom API';

  @override
  String get vpDlgProtoDirect => 'Direct URL';

  @override
  String get vpDlgDanmakuName => 'Source Name';

  @override
  String get vpDlgDanmakuNamePlaceholder => 'e.g. Self-hosted Danmaku Server';

  @override
  String get vpDlgDanmakuUrl => 'Server URL / Template URL';

  @override
  String get vpDlgSearchPathOpt => 'Search Path (optional)';

  @override
  String get vpDlgCommentPathOpt => 'Comments Path (optional)';

  @override
  String get vpDlgCustomHeadersOpt =>
      'Custom Headers (optional, redacted on backup export)';

  @override
  String get vpDlgHeaderNamePlaceholder => 'Header name (e.g. Authorization)';

  @override
  String get vpDlgHeaderValuePlaceholder => 'Header value';

  @override
  String get vpDlgDanmakuManagerSubtitle =>
      'Add Dandanplay-compatible or custom danmaku servers with multi-source matching';

  @override
  String get vpDlgNoDanmakuSourcesTitle => 'No Online Danmaku Sources Yet';

  @override
  String get vpDlgNoDanmakuSourcesHint =>
      'Click Add Danmaku Source below, or load local .xml / .ass danmaku files directly in the player.';

  @override
  String get vpDlgAddDanmakuBtn => 'Add Danmaku Source';

  @override
  String get vpDlgErrNoEnabledDanmaku =>
      'No online danmaku sources enabled. Click Manage Danmaku Sources to add one.';

  @override
  String vpDlgErrFetchDanmaku(String error) {
    return 'Failed to fetch danmaku: $error';
  }

  @override
  String vpDlgErrParseLocalDanmaku(String error) {
    return 'Failed to parse local danmaku: $error';
  }

  @override
  String vpDlgErrDirectDanmaku(String error) {
    return 'Failed to load direct danmaku URL: $error';
  }

  @override
  String get vpDlgDanmakuPickerTitle => 'Match & Load Danmaku';

  @override
  String vpDlgDanmakuPickerSubEnabled(int count) {
    return '$count online sources enabled; also supports local XML/ASS/JSON & direct URLs';
  }

  @override
  String get vpDlgDanmakuPickerSubNone =>
      'Supports local .xml/.ass files, direct URLs, or custom online danmaku sources';

  @override
  String get vpDlgLoadLocalDanmakuBtn => 'Load Local File...';

  @override
  String vpDlgManageDanmakuCountBtn(int count) {
    return 'Manage Sources ($count)';
  }

  @override
  String get vpDlgAutoMatchFileBtn => 'Auto-Match by File';

  @override
  String get vpDlgDanmakuSearchPlaceholder =>
      'Enter title keywords to search online danmaku...';

  @override
  String get vpDlgSearchDanmakuBtn => 'Search';

  @override
  String get vpDlgDirectUrlPlaceholder =>
      'Or paste a direct danmaku URL (XML / JSON / ASS)...';

  @override
  String get vpDlgLoadDirectBtn => 'Load URL';

  @override
  String get vpDlgParsingDanmaku => 'Parsing danmaku data...';

  @override
  String get vpDlgSearchingDanmaku => 'Matching & searching online danmaku...';

  @override
  String get vpDlgTestDanmakuBtn => 'Test';

  @override
  String vpDlgTestDanmakuOk(String seconds, int count) {
    return 'Connected (${seconds}s · $count results)';
  }

  @override
  String vpDlgTestDanmakuFail(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get vpDlgDanmakuEmptyNoSource =>
      'No online danmaku sources configured. Click Manage Sources above or load a local/direct file.';

  @override
  String get vpDlgDanmakuEmptyNoMatch =>
      'No matches found. Try simplifying the title and searching again.';

  @override
  String get vpDlgLoadBtn => 'Load';

  @override
  String get vpDlgSubErrNoConfig =>
      'Please configure an OpenSubtitles API Key or custom subtitle search API URL first.';

  @override
  String get vpDlgSubErrEmptyContent =>
      'Failed to download valid subtitle content';

  @override
  String vpDlgSubErrDownload(String error) {
    return 'Subtitle download failed: $error';
  }

  @override
  String get vpDlgSubSearchSubtitle =>
      'Supports OpenSubtitles REST API v1 and custom search APIs; never overwrites existing files';

  @override
  String get vpDlgSubQueryPlaceholder =>
      'Enter movie or episode title (e.g. SeriesName S01E01)...';

  @override
  String get vpDlgLangZhCn => 'Simplified Chinese';

  @override
  String get vpDlgLangZhTw => 'Traditional Chinese';

  @override
  String get vpDlgLangJa => 'Japanese';

  @override
  String get vpDlgLangAll => 'All Languages';

  @override
  String get vpDlgSubConfigTooltip => 'Configure Subtitle API / Key';

  @override
  String get vpDlgOpenSubKeyLabel =>
      'OpenSubtitles API Key (optional; DPAPI-encrypted locally, excluded from backups)';

  @override
  String get vpDlgOpenSubKeyPlaceholder => 'Paste OpenSubtitles.com API Key...';

  @override
  String vpDlgCustomSubApiLabel(Object lang, Object query) {
    return 'Custom Subtitle Search API URL (optional; supports $query and $lang placeholders)';
  }

  @override
  String get vpDlgSaveConfigAndSearch => 'Save & Search';

  @override
  String get vpDlgDownloadingSub => 'Downloading and decoding subtitle...';

  @override
  String get vpDlgSubIdleHint =>
      'Enter keywords and click Search to find online subtitles';

  @override
  String vpDlgSubDownloadsCount(int count) {
    return ' · $count downloads';
  }

  @override
  String get vpDlgSaveAndLoadBtn => 'Save & Load';

  @override
  String get retry => 'Retry';

  @override
  String get edit => 'Edit';

  @override
  String get done => 'Done';

  @override
  String get odNextChapterPreloaded => 'Next chapter preloaded';

  @override
  String get odChapterCachedTag => 'Cached';

  @override
  String get sidebarCollectionsCollapse => 'Collapse collections';

  @override
  String get sidebarCollectionsExpand => 'Expand collections';

  @override
  String get sidebarCollectionDragHint => 'Drag to reorder';

  @override
  String get sidebarCollectionMoveUp => 'Move up';

  @override
  String get sidebarCollectionMoveDown => 'Move down';

  @override
  String get sidebarCollectionMoveTop => 'Move to top';

  @override
  String get osmValidateSourcesBtn => 'Check Sources';

  @override
  String get osmStopValidateBtn => 'Stop Check';

  @override
  String osmValidateProgress(int completed, int total, int valid, int invalid) {
    return 'Quick check $completed / $total ($valid list OK · $invalid invalid)…';
  }

  @override
  String osmValidateSummary(int valid, int invalid) {
    return 'Quick check finished: $valid list OK · $invalid invalid (use Spot-check for video streams)';
  }

  @override
  String osmValidateAllHealthy(int count) {
    return 'All $count sources passed quick list/search check';
  }

  @override
  String get osmValidateStatusValid => 'OK';

  @override
  String get osmValidateStatusInvalid => 'Invalid';

  @override
  String osmValidateValidTooltip(int hits, int ms) {
    return 'Healthy: $hits results ($ms ms)';
  }

  @override
  String get osmValidateErrUnconfigured => 'Missing searchUrl and exploreUrl';

  @override
  String osmValidateErrAndroidOnly(String fields) {
    return 'Requires Android-only native APIs ($fields)';
  }

  @override
  String get osmValidateErrJsDisabled =>
      'Requires QuickJS sandbox (currently disabled in Settings)';

  @override
  String get osmValidateErrTimeout => 'Request timed out';

  @override
  String get osmValidateErrNoResults =>
      'Explore and search returned no results';

  @override
  String osmValidatePrevErrorTooltip(String error) {
    return 'Last recorded error: $error';
  }

  @override
  String osmRemoveInvalidBtn(int count) {
    return 'Remove Invalid ($count)';
  }

  @override
  String get osmDisableInvalidBtn => 'Disable Invalid';

  @override
  String get osmRemoveInvalidTitle => 'Remove Invalid Sources';

  @override
  String osmRemoveInvalidBody(int count) {
    return 'The following $count sources failed validation. Remove them all now? You can re-import them anytime.';
  }

  @override
  String osmConfirmRemoveInvalidBtn(int count) {
    return 'Remove $count Invalid';
  }

  @override
  String get osmRemoveInvalidDoneTitle => 'Invalid Sources Removed';

  @override
  String osmRemoveInvalidDoneMsg(int count) {
    return 'Removed $count invalid sources';
  }

  @override
  String get osmDisableInvalidDoneTitle => 'Invalid Sources Disabled';

  @override
  String osmDisableInvalidDoneMsg(int count) {
    return 'Disabled $count invalid sources';
  }

  @override
  String get osmValidateClearTooltip => 'Dismiss check results';

  @override
  String get osmConnectServerBtn => 'Connect Server';

  @override
  String get osmConnectServerTitle =>
      'Connect Self-Hosted Server or Podcast RSS';

  @override
  String get osmConnectServerSubtitle =>
      'Connect Jellyfin, Emby, Navidrome / Subsonic, Calibre (OPDS), or Podcast RSS feeds. Tokens and passwords are encrypted locally with Windows DPAPI and stripped from backups.';

  @override
  String get osmServerTypeJellyfin => 'Jellyfin';

  @override
  String get osmServerTypeEmby => 'Emby';

  @override
  String get osmServerTypeSubsonic => 'Navidrome / Subsonic';

  @override
  String get osmServerTypeOpds => 'Calibre OPDS';

  @override
  String get osmServerTypePodcast => 'Podcast RSS';

  @override
  String get osmServerNameLabel => 'Display Name (optional)';

  @override
  String get osmServerUrlLabel => 'Server / Feed URL';

  @override
  String get osmServerApiKeyLabel => 'API Key / Token (optional)';

  @override
  String get osmServerUserIdLabel => 'User ID (optional, auto-detected)';

  @override
  String get osmServerUsernameLabel => 'Username (optional)';

  @override
  String get osmServerPasswordLabel => 'Password (optional)';

  @override
  String get osmServerMediaTypeLabel => 'Media Category';

  @override
  String get osmServerConnectSaveBtn => 'Connect & Save';

  @override
  String get osmServerSavedTitle => 'Server Source Added';

  @override
  String osmServerSavedMsg(String name) {
    return '\"$name\" has been saved and enabled';
  }

  @override
  String osmImportSkippedMsg(int count, int skipped) {
    return 'Imported $count sources (skipped $skipped Android-only spider entries)';
  }

  @override
  String get osmMultiFormatHint =>
      'Supports MediaNook/Legado/Yiciyuan JSON, Venera/MusicFree/LX Music .js, TVBox configs, OPML & RSS/OPDS';

  @override
  String get osmImportMenuBtn => 'Import';

  @override
  String get osmImportMenuPasteDesc =>
      'Paste JSON, TVBox, DRPY, IPTV .m3u, Venera/MusicFree/LX .js, or OPML';

  @override
  String get osmImportMenuFileDesc =>
      'Choose a local .json, .js, .m3u, .txt, .opml, or .xml file';

  @override
  String get osmImportMenuUrlDesc =>
      'Fetch from TVBox remote configs, IPTV lists, Venera, or MusicFree URLs';

  @override
  String get osmImportMenuServerDesc =>
      'Configure Jellyfin, Emby, Navidrome/Subsonic, OPDS, or Podcast';

  @override
  String get osmSelectiveImportTitle => 'Select Sources to Import';

  @override
  String osmSelectiveImportSubtitle(int total) {
    return 'Parsed $total sources — check the ones you want to import';
  }

  @override
  String osmSelectiveImportSubtitleSkipped(int total, int skipped) {
    return 'Parsed $total sources (skipped $skipped Android-only entries) — check the ones to import';
  }

  @override
  String get osmSelectiveImportSearchPlaceholder =>
      'Filter by name, host, or group...';

  @override
  String osmSelectiveImportCount(int selected, int total) {
    return 'Selected $selected / $total';
  }

  @override
  String osmSelectiveImportFilteredCount(int shown, int selected, int total) {
    return 'Showing $shown · Selected $selected / $total';
  }

  @override
  String get osmSelectiveImportSelectAll => 'Select All';

  @override
  String get osmSelectiveImportClearAll => 'Clear All';

  @override
  String get osmSelectiveImportInvert => 'Invert';

  @override
  String get osmSelectiveImportOnlyNew => 'Only New';

  @override
  String get osmSelectiveImportExistingBadge => 'Exists';

  @override
  String osmSelectiveImportConfirmBtn(int count) {
    return 'Import Selected ($count)';
  }

  @override
  String get osmSelectiveImportNoMatch =>
      'No parsed sources match the current filter';

  @override
  String get stOnlineAudioQualityTitle => 'Preferred Online Audio Quality';

  @override
  String get stOnlineAudioQualitySubtitle =>
      'Preferred audio quality when streaming online audio; smoothly falls back when unavailable';

  @override
  String get stAudioQualityAuto => 'Auto (Best Available)';

  @override
  String get stAudioQualityFlac24 => 'Hi-Res (FLAC 24bit)';

  @override
  String get stAudioQualityFlac => 'Lossless (FLAC)';

  @override
  String get stAudioQuality320k => 'High (320k)';

  @override
  String get stAudioQuality128k => 'Standard (128k)';

  @override
  String get stOnlineLxResolverTitle => 'Enable LX Music Cross-Source Resolver';

  @override
  String get stOnlineLxResolverSubtitle =>
      'Automatically uses enabled LX Music .js sources for lossless upgrades and playback fallback when a primary audio source fails';

  @override
  String get osmSearchSourcesPlaceholder =>
      'Search sources by name, host, or engine...';

  @override
  String get osmSearchNoMatchTitle => 'No matching sources';

  @override
  String get osmSearchNoMatchSubtitle =>
      'Try another keyword or clear the filter';

  @override
  String get odSearchSourceDropdownPlaceholder => 'Search enabled sources...';

  @override
  String get odDropdownNoMatch => 'No matching options';

  @override
  String odLxResolverReadyPill(int count) {
    return 'LX Resolver ($count)';
  }

  @override
  String get odLxResolverReadyTooltip =>
      'LX Music custom sources only resolve audio streams and lossless upgrades—they do not provide a search API. Search with MusicFree, self-hosted, or rule audio sources and playback will automatically invoke LX resolvers.';

  @override
  String get odNoSearchLxOnlyMessage =>
      'Only LX Music stream-resolver sources are currently enabled, which do not support search. Enable at least one MusicFree or searchable audio source—playback will automatically use your LX resolver.';

  @override
  String audioQualityTooltip(String details) {
    return 'Audio quality: $details';
  }

  @override
  String audioBufferedLabel(int percent) {
    return 'Buffered $percent%';
  }

  @override
  String odMultiSourceBadge(int count) {
    return '$count sources';
  }

  @override
  String odAggregatedPageResultSummary(
    int page,
    int workCount,
    int sourceHits,
  ) {
    return 'Page $page · $workCount works ($sourceHits source hits)';
  }

  @override
  String get odSwitchSourceBtn => 'Switch source';

  @override
  String odSwitchSourceCountBtn(int count) {
    return 'Sources ($count)';
  }

  @override
  String odAvailableSourcesTitle(int count) {
    return 'Available Sources ($count)';
  }

  @override
  String get odSwitchSourceModalTitle => 'Switch Source';

  @override
  String odSwitchSourceModalSubtitle(String title) {
    return 'Select or search other available sources for \"$title\"';
  }

  @override
  String get odSwitchSourceSearchMoreBtn => 'Search more sources';

  @override
  String get odSwitchSourceSearchingMore =>
      'Searching other enabled sources...';

  @override
  String get odSwitchSourceCurrentBadge => 'Current';

  @override
  String odSwitchSourceSwitchedToast(String sourceName) {
    return 'Switched to \"$sourceName\"';
  }

  @override
  String get odSwitchSourceNoMoreFound =>
      'No matching work found in other enabled sources';

  @override
  String get odSwitchSourceTryAnotherBtn => 'Try another source';

  @override
  String get vpSwitchSourceBtn => 'Sources';

  @override
  String vpSwitchSourceCountBtn(int count) {
    return 'Sources ($count)';
  }

  @override
  String get vpDrawerSourcesTitle => 'Switch Video Source';

  @override
  String vpDrawerSourcesSubtitle(int count) {
    return '$count available sources';
  }

  @override
  String vpCurrentResolutionLabel(String resolution) {
    return 'Current video: $resolution';
  }

  @override
  String vpOsdSwitchedSource(String sourceName, String episodeTitle) {
    return 'Switched to \"$sourceName\" · $episodeTitle';
  }

  @override
  String vpOsdSwitchSourceFailed(String error) {
    return 'Source switch failed: $error';
  }

  @override
  String vpDanmakuHeatmapTooltip(String time, int count) {
    return '$time · $count danmaku';
  }

  @override
  String get vpDanmakuHeatmapToggleTitle => 'Timeline Danmaku Heatmap';

  @override
  String get vpDanmakuHeatmapToggleSubtitle =>
      'Show danmaku density curve above the seek bar';

  @override
  String get qualityTagBlueRay => 'Blu-ray';

  @override
  String get qualityTagHd => 'HD';

  @override
  String get qualityTagSd => 'SD';

  @override
  String get qualityTagCam => 'CAM';

  @override
  String get qualityTagLossless => 'Lossless';

  @override
  String get qualityTagLive => 'Live';

  @override
  String get osmBrowseOnlyBadge => 'Browse only';

  @override
  String get osmBrowseOnlyTooltip =>
      'Configured as browse-only (searchable: false): excluded from keyword search, still available in Discover';

  @override
  String get odNoSearchBrowseOnlyMessage =>
      'Selected sources are browse-only (keyword search disabled). Tap Discover to browse or choose another source.';

  @override
  String get osmValidateStatusExploreOk => 'Explore OK';

  @override
  String get osmValidateStatusSearchOk => 'Search OK';

  @override
  String get osmValidateStatusLxOk => 'LX Ready';

  @override
  String osmValidateExploreOkTooltip(int hits, int ms) {
    return 'Explore OK: $hits items ($ms ms) — list probe only; use Spot-Check to verify video playback';
  }

  @override
  String osmValidateSearchOkTooltip(int hits, int ms) {
    return 'Search OK: $hits items ($ms ms) — list probe only; use Spot-Check to verify video playback';
  }

  @override
  String osmValidateLxOkTooltip(int hits, int ms) {
    return 'LX resolver ready: $hits platforms ($ms ms)';
  }

  @override
  String get osmSpotCheckPlaybackBtn => 'Spot-check';

  @override
  String get osmSpotCheckPlaybackTooltip =>
      'Spot-check list -> detail -> manifest -> first segment (or initial MP4 bytes) with player proxy & headers';

  @override
  String get osmSpotCheckStageList => 'List stage';

  @override
  String get osmSpotCheckStageDetail => 'Detail/TOC stage';

  @override
  String get osmSpotCheckStageResolve => 'Stream resolve stage';

  @override
  String get osmSpotCheckStageManifest => 'Manifest stage';

  @override
  String get osmSpotCheckStageSegment => 'First segment stage';

  @override
  String get osmSpotCheckStageDirect => 'Direct stream stage';

  @override
  String osmSpotCheckOkSummary(String title, String route, String kb, int ms) {
    return 'Playable: $title ($route · read $kb KB · $ms ms)';
  }

  @override
  String get vpSwitchRouteBtn => 'Switch Route';

  @override
  String vpSwitchRouteNextBtn(String routeName) {
    return 'Switch Route ($routeName)';
  }

  @override
  String get vpSwitchSameWorkSourceBtn => 'Switch Source';

  @override
  String get vpDrawerRoutesTitle => 'Routes in Current Source';

  @override
  String get vpDrawerOtherSourcesTitle => 'Other Sources for This Title';

  @override
  String vpOsdSwitchedRoute(String routeName) {
    return 'Switched to route \"$routeName\"';
  }

  @override
  String get odClearResultsBtn => 'Clear Results';

  @override
  String get odClearResultsTooltip =>
      'Clear current search/explore results and reset view';

  @override
  String get readerAudioCollapseOrbTooltip =>
      'Collapse to floating orb (drag to move · scroll wheel for volume)';

  @override
  String get readerAudioExpandTooltip =>
      'Expand mini audio player (drag to move · scroll wheel for volume)';

  @override
  String get readerAudioWheelVolumeHint => 'Scroll wheel for volume';

  @override
  String get readerAudioNoLyrics => 'No lyrics';

  @override
  String readerAudioVolumeBadge(int percent) {
    return 'Vol $percent%';
  }

  @override
  String get vpSecSubDelay => 'Subtitle Timing Offset';

  @override
  String get vpSubDelayReset => 'Reset';

  @override
  String vpOsdSubDelay(String seconds) {
    return 'Subtitle delay: ${seconds}s';
  }

  @override
  String get vpScreenshotBtn => 'Screenshot';

  @override
  String get vpOpenScreenshotFolderBtn => 'Open Screenshots';

  @override
  String vpOsdScreenshotSaved(String fileName) {
    return 'Screenshot saved: $fileName';
  }

  @override
  String vpOsdScreenshotFailed(String error) {
    return 'Screenshot failed: $error';
  }

  @override
  String get vpOsdScreenshotUnavailable =>
      'No video frame available to capture';

  @override
  String get vpSecDecode => 'Video Decoding';

  @override
  String get vpDecodeAuto => 'Auto HW';

  @override
  String get vpDecodeAutoSafe => 'Safe HW';

  @override
  String get vpDecodeSoftware => 'Software (CPU)';

  @override
  String get vpDecodeHint =>
      'Switch to Safe HW or Software (CPU) if you see green frames or 10-bit stutter';

  @override
  String vpOsdDecodeSwitched(String mode) {
    return 'Decode mode switched: $mode';
  }

  @override
  String get vpSecSkipIntroOutro => 'Skip Intro / Outro (Per Title)';

  @override
  String get vpSkipIntroLabel => 'Skip intro';

  @override
  String get vpSkipOutroLabel => 'Skip outro';

  @override
  String get vpSkipOff => 'Off';

  @override
  String get vpSkipSetHere => 'Set here';

  @override
  String get vpSkipClear => 'Clear';

  @override
  String vpOsdSkippedIntro(String time) {
    return 'Skipped intro ($time)';
  }

  @override
  String get vpOsdSkippedOutro => 'Skipped outro, playing next episode';

  @override
  String vpOsdSkipUpdated(String intro, String outro) {
    return 'Skip updated: intro $intro · outro $outro';
  }

  @override
  String get vpShortcutScreenshot => 'Screenshot';

  @override
  String get vpShortcutSubDelay => 'Sub delay';

  @override
  String get readerExportNotesBtn => 'Export';

  @override
  String get readerExportNotesTitle => 'Export Reading Notes & Bookmarks';

  @override
  String readerExportNotesSubtitle(int total, int highlights, int bookmarks) {
    return '$total items ($highlights highlights · $bookmarks bookmarks), ready for Obsidian or Notion';
  }

  @override
  String get readerExportMarkdownBtn => 'Export as Markdown (.md)';

  @override
  String get readerExportJsonBtn => 'Export as JSON (.json)';

  @override
  String get readerCopyMarkdownBtn => 'Copy Markdown to Clipboard';

  @override
  String get readerExportSuccessTitle => 'Export Complete';

  @override
  String readerExportSuccessMsg(String path) {
    return 'Saved to $path';
  }

  @override
  String get readerExportCopiedTitle => 'Markdown Copied';

  @override
  String readerExportCopiedMsg(int count) {
    return 'Copied $count reading notes & bookmarks to clipboard';
  }

  @override
  String get readerExportFailedTitle => 'Export Failed';

  @override
  String get odOfflineCacheBtn => 'Cache Offline';

  @override
  String odOfflineCacheFailedCount(int count) {
    return '$count failed to cache';
  }

  @override
  String get odOfflineCacheShowFailures => 'View failed items';

  @override
  String get odOfflineCacheRetryFailed => 'Retry failed items';

  @override
  String odOfflineCachePartialResult(int done, int failed) {
    return 'Cached $done. $failed failed.';
  }

  @override
  String odOfflineCachedCount(int cached, int total) {
    return 'Cached $cached/$total';
  }

  @override
  String get odOfflineCacheDialogTitle => 'Offline Chapter Cache';

  @override
  String odOfflineCacheDialogSubtitle(int cached, int total) {
    return '$cached / $total chapters cached locally for instant offline reading';
  }

  @override
  String get odOfflineCacheNext50 => 'Cache next 50 chapters';

  @override
  String odOfflineCacheAll(int count) {
    return 'Cache all ($count)';
  }

  @override
  String get odOfflineCacheClearWork => 'Clear title cache';

  @override
  String odOfflineCacheProgress(int done, int total) {
    return 'Caching $done/$total…';
  }

  @override
  String get odOfflineCacheCancelBtn => 'Stop';

  @override
  String odOfflineCacheDoneToast(int done, String failedPart) {
    return 'Offline cache done: $done cached$failedPart';
  }

  @override
  String get odOfflineCacheClearedToast =>
      'Offline cache cleared for this title';

  @override
  String get settingsOnlineCacheTitle => 'Offline media and download tasks';

  @override
  String settingsOnlineCacheSummary(int books, int comics, String size) {
    return '$books book chapters · $comics comic chapters ($size)';
  }

  @override
  String get settingsOnlineCacheClearBtn => 'Clear Cache';

  @override
  String get settingsOnlineCacheClearedMsg =>
      'Cleared cached files and download tasks for the selected media types.';

  @override
  String get webDavSectionTitle => 'WebDAV Cloud Sync';

  @override
  String get webDavSectionSubtitle =>
      'Merge reading progress, highlights, bookmarks, and online favorites via standard WebDAV (password DPAPI-protected, zero secrets uploaded)';

  @override
  String get webDavEnableLabel => 'Enable WebDAV Sync';

  @override
  String get webDavAutoSyncLabel => 'Auto-sync on app launch';

  @override
  String get webDavServerUrlLabel => 'WebDAV Server URL';

  @override
  String get webDavUsernameLabel => 'Username';

  @override
  String get webDavPasswordLabel => 'Password / App Password';

  @override
  String get webDavRemoteDirLabel => 'Remote Directory';

  @override
  String get webDavTestBtn => 'Test Connection';

  @override
  String get webDavSyncNowBtn => 'Sync Now';

  @override
  String get webDavSyncingLabel => 'Syncing…';

  @override
  String get webDavTestSuccess => 'WebDAV connection succeeded';

  @override
  String webDavTestFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String webDavUnresolved(int count) {
    return '$count remote records kept pending because the local work could not be matched.';
  }

  @override
  String webDavSyncSuccess(int applied, int pushed) {
    return 'Synced: $applied applied from remote · $pushed pushed';
  }

  @override
  String webDavSyncFailed(String error) {
    return 'Sync failed: $error';
  }

  @override
  String webDavLastSynced(String summary) {
    return 'Last sync: $summary';
  }

  @override
  String get vpPipBtn => 'Mini PiP';

  @override
  String get vpPipExitBtn => 'Restore';

  @override
  String get vpOsdPipOn =>
      'Mini always-on-top window enabled (press P to restore)';

  @override
  String get vpOsdPipOff => 'Restored main window';

  @override
  String get vpShortcutPip => 'Mini PiP';

  @override
  String get pdfTtsEmptyPage =>
      'No extractable text on this PDF page (may be a scanned image)';

  @override
  String get audioEqBtn => 'EQ & Sound';

  @override
  String get audioEqTitle => 'Audio Equalizer & ReplayGain';

  @override
  String get audioEqSubtitle =>
      'Tune 5-band frequency response and ReplayGain loudness normalization';

  @override
  String get audioEqPresetLabel => 'EQ Preset';

  @override
  String get audioEqPresetFlat => 'Flat';

  @override
  String get audioEqPresetBass => 'Bass Boost';

  @override
  String get audioEqPresetVocal => 'Vocal';

  @override
  String get audioEqPresetTreble => 'Treble';

  @override
  String get audioEqPresetRock => 'Rock';

  @override
  String get audioEqPresetClassical => 'Classical';

  @override
  String get audioEqPresetCustom => 'Custom';

  @override
  String get audioEqResetBtn => 'Reset Flat';

  @override
  String get audioReplayGainLabel => 'Loudness Normalization (ReplayGain)';

  @override
  String get audioReplayGainOff => 'Off';

  @override
  String get audioReplayGainTrack => 'Track';

  @override
  String get audioReplayGainAlbum => 'Album';

  @override
  String get audioLyricOffsetLabel => 'Lyric offset';

  @override
  String get settingsCloseBehaviorTitle => 'Window Close Behavior';

  @override
  String get settingsCloseBehaviorSubtitle =>
      'Minimize to the Windows system tray while music or TTS is active so background playback keeps running';

  @override
  String get settingsCloseExit => 'Exit directly';

  @override
  String get settingsCloseTrayWhenPlaying => 'Tray while playing';

  @override
  String get settingsCloseAlwaysTray => 'Always tray';

  @override
  String get trayShowWindow => 'Show MediaNook';

  @override
  String get trayPlayPause => 'Play / Pause';

  @override
  String get trayPrevious => 'Previous';

  @override
  String get trayNext => 'Next';

  @override
  String get trayExit => 'Exit MediaNook';

  @override
  String get cliOpenUnsupportedTitle => 'Cannot Open File';

  @override
  String cliOpenUnsupportedMsg(String name) {
    return 'Unsupported file type for direct launch: $name';
  }

  @override
  String cliOpenFileMissingMsg(String path) {
    return 'File does not exist or cannot be accessed: $path';
  }

  @override
  String get settingsDiagnosticsSectionTitle => 'Diagnostics & Updates';

  @override
  String get settingsDiagnosticsLogTitle => 'Crash & Diagnostic Logs';

  @override
  String get settingsDiagnosticsLogSubtitle =>
      'Automatically writes uncaught errors and stack traces to a rotating local log (credentials redacted)';

  @override
  String get settingsOpenLogsFolderBtn => 'Open Logs Folder';

  @override
  String get settingsViewLogsBtn => 'View Recent Logs';

  @override
  String get settingsLogsDialogTitle => 'Recent Diagnostic Logs';

  @override
  String get settingsLogsEmpty => 'No diagnostic log entries recorded yet.';

  @override
  String get settingsLogsCopyBtn => 'Copy Logs';

  @override
  String get settingsLogsCopiedToast => 'Diagnostic logs copied to clipboard';

  @override
  String get settingsUpdateTitle => 'Check for Updates';

  @override
  String get settingsUpdateSubtitle =>
      'Check official GitHub Releases for a newer version on demand (never phones home automatically)';

  @override
  String get settingsUpdateSourcePlaceholder =>
      'e.g. owner/MediaNook or custom releases JSON URL';

  @override
  String get settingsCheckUpdateBtn => 'Check for Updates';

  @override
  String get settingsCheckingUpdate => 'Checking…';

  @override
  String get settingsUpdateRepoRequired =>
      'Enter a GitHub repository or releases JSON URL first';

  @override
  String settingsUpdateUpToDate(String version) {
    return 'You are on the latest version (v$version)';
  }

  @override
  String settingsUpdateAvailable(String latest, String current) {
    return 'Update available: v$latest (current v$current)';
  }

  @override
  String settingsUpdateFailed(String error) {
    return 'Update check failed: $error';
  }

  @override
  String get settingsUpdateOpenReleaseBtn => 'Open Release Page';

  @override
  String get settingsAboutGithubBtn => 'GitHub Repo';

  @override
  String settingsAboutLicenseBadge(String license) {
    return 'License: $license';
  }

  @override
  String get settingsAboutDisclaimerTitle => 'Disclaimer';

  @override
  String get settingsAboutDisclaimerBody =>
      'MediaNook is a local-first media manager, reader, and player. It bundles, hosts, and distributes no copyrighted media or third-party online sources. Users are solely responsible for all local files, user-imported rules/plugins, self-hosted servers, and external AI/speech APIs in compliance with applicable laws.';

  @override
  String get audioCategoryAll => 'All';

  @override
  String get audioCategoryMusic => 'Music';

  @override
  String get audioCategoryAudiobook => 'Audiobooks';

  @override
  String get audioCategoryAuto => 'Auto-detect';

  @override
  String get audioCategoryLabel => 'Audio Category';

  @override
  String get shelfStatusAll => 'All Status';

  @override
  String get shelfStatusUnread => 'Unread';

  @override
  String get shelfStatusReading => 'In Progress';

  @override
  String get shelfStatusCompleted => 'Completed';

  @override
  String get shelfStatusOnHold => 'On Hold';

  @override
  String get shelfStatusLabel => 'Shelf Status';

  @override
  String get userRatingLabel => 'My Rating';

  @override
  String get userRatingAll => 'Any Rating';

  @override
  String userRatingStarsPlus(int stars) {
    return '$stars★ & up';
  }

  @override
  String get userRatingClear => 'Clear rating';

  @override
  String get tagsLabel => 'Tags';

  @override
  String get tagsAll => 'All Tags';

  @override
  String get tagAddPlaceholder => 'Enter a new tag name';

  @override
  String get tagAddBtn => 'Add Tag';

  @override
  String get tagManageTitle => 'Manage Tags';

  @override
  String get tagEmptyHint =>
      'No custom tags yet. Create tags to organize works across libraries.';

  @override
  String get organizeItemAction => 'Status, Rating & Tags';

  @override
  String get batchTagAction => 'Batch Tag';

  @override
  String get batchStatusAction => 'Batch Status';

  @override
  String get clearAllFilters => 'Clear Filters';

  @override
  String get filterSourceAll => 'All Sources';

  @override
  String get filterYearAll => 'All Years';

  @override
  String batchUpdatedToast(int count) {
    return 'Updated $count items';
  }

  @override
  String get odOfflineSelectChaptersHint =>
      'Pick specific chapters, episodes, or tracks to cache or remove';

  @override
  String get odOfflineSelectUncachedBtn => 'Select Uncached';

  @override
  String get odOfflineClearSelectionBtn => 'Clear Selection';

  @override
  String odOfflineDownloadSelectedBtn(int count) {
    return 'Cache Selected ($count)';
  }

  @override
  String odOfflineRemoveSelectedBtn(int count) {
    return 'Remove Cached ($count)';
  }

  @override
  String get odOfflineCachedBadge => 'Cached';

  @override
  String get odOfflineCacheThisTooltip => 'Cache this item';

  @override
  String settingsOnlineCacheSummaryAll(
    int books,
    int comics,
    int videos,
    int audios,
    String size,
  ) {
    return 'Books $books · Comics $comics · Videos $videos · Audio $audios · $size';
  }

  @override
  String get navStats => 'Insights';

  @override
  String get statsTitle => 'Annual Reading & Media Report';

  @override
  String get statsRangeYear => 'Year';

  @override
  String get statsRange30Days => '30 Days';

  @override
  String get statsRangeAllTime => 'All Time';

  @override
  String get statsExportPosterBtn => 'Export Shareable PNG';

  @override
  String get statsExportingPoster => 'Rendering PNG…';

  @override
  String statsExportPosterSuccess(String path) {
    return 'Report image saved to: $path';
  }

  @override
  String statsExportPosterFailed(String error) {
    return 'Failed to export report image: $error';
  }

  @override
  String statsHeroSubtitle(int works, int days, int streak) {
    return '$works works collected · $days active days · $streak-day best streak';
  }

  @override
  String get statsMetricHours => 'Total Time';

  @override
  String statsMetricHoursValue(String hours) {
    return '$hours hrs';
  }

  @override
  String get statsMetricCompleted => 'Completed';

  @override
  String get statsMetricStreak => 'Current Streak';

  @override
  String statsMetricStreakValue(int days) {
    return '$days d';
  }

  @override
  String get statsMetricAvgRating => 'Avg Rating';

  @override
  String get statsDistributionTitle => 'Media Breakdown & Completion';

  @override
  String get statsHeatmapTitle => 'Daily Activity Heatmap';

  @override
  String get statsHeatmapLess => 'Less';

  @override
  String get statsHeatmapMore => 'More';

  @override
  String get statsTopAuthorsTitle => 'Top Authors & Creators';

  @override
  String get statsTopTagsTitle => 'Top Custom Tags';

  @override
  String get statsRecentlyCompletedTitle => 'Recently Completed';

  @override
  String get statsAiCommentaryTitle => 'AI Annual Commentary';

  @override
  String get statsEmptyHint =>
      'Start reading, watching, or listening and your personal report will build automatically.';

  @override
  String get openInNewWindow => 'Open in New Window';

  @override
  String get openSideBySideReader => 'Side-by-Side Split Reading…';

  @override
  String get openInDetachedPlayer => 'Open in Detached Player';

  @override
  String get sideBySidePickSecondTitle =>
      'Pick a Second Work for Side-by-Side Reading';

  @override
  String get sideBySidePickSecondHint =>
      'Opens both works in left and right independent windows — ideal for papers and translations';

  @override
  String get detachedWindowNotFound =>
      'Target media item could not be found in the library.';

  @override
  String get aiAssistantTitle => 'AI Assistant';

  @override
  String get aiAssistantTooltip => 'Toggle AI Assistant (Ctrl+Shift+A)';

  @override
  String get aiNewChat => 'New Chat';

  @override
  String get aiHistoryTitle => 'Chat History';

  @override
  String get aiHistoryEmpty => 'No saved conversations yet';

  @override
  String get aiSettingsTitle => 'AI Assistant Settings';

  @override
  String get aiSettingsTooltip =>
      'Configure LLM, Voice Input (ASR) & Voice Reply (TTS)';

  @override
  String get aiSettingsTabLlm => 'LLM Model';

  @override
  String get aiSettingsTabAsr => 'Voice Input (ASR)';

  @override
  String get aiSettingsTabTts => 'Voice Reply (TTS)';

  @override
  String get aiProfileSelect => 'Model Profile';

  @override
  String get aiProfileAdd => 'New Profile';

  @override
  String get aiProfileDelete => 'Delete';

  @override
  String get aiProfileNameLabel => 'Profile Name';

  @override
  String get aiBaseUrlLabel => 'Endpoint (OpenAI-Compatible Base URL)';

  @override
  String get aiApiKeyLabel =>
      'API Key (DPAPI-encrypted locally, excluded from backups)';

  @override
  String get aiModelLabel => 'Model ID';

  @override
  String get aiFetchModels => 'Fetch Models';

  @override
  String get aiFetchingModels => 'Fetching…';

  @override
  String get aiTemperatureLabel => 'Temperature';

  @override
  String get aiSystemPromptLabel => 'Custom System Prompt (optional)';

  @override
  String get aiIncludeContextTitle =>
      'Attach active page, reading & playback context';

  @override
  String get aiIncludeContextSubtitle =>
      'Lets AI know what book/chapter or audio/video is currently open without copy-pasting';

  @override
  String get aiAsrEnableTitle =>
      'Enable Voice Input (OpenAI-Compatible /audio/transcriptions)';

  @override
  String get aiAsrMicLabel => 'Microphone Input Device';

  @override
  String get aiAsrDefaultMic => 'Windows Default Microphone';

  @override
  String get aiAsrBaseUrlHint => 'Leave blank to reuse the active LLM Base URL';

  @override
  String get aiAsrApiKeyHint => 'Leave blank to reuse the active LLM API Key';

  @override
  String get aiAsrModelLabel => 'ASR Model (e.g. whisper-1 / SenseVoice)';

  @override
  String get aiAsrLanguageLabel => 'Language (e.g. zh / en / auto)';

  @override
  String get aiAsrAutoSendTitle =>
      'Auto-send immediately after voice transcription';

  @override
  String get aiTtsAutoSpeakTitle =>
      'Auto-speak AI replies (streaming sentence TTS)';

  @override
  String get aiTtsReuseBookTitle => 'Reuse Book Read-Aloud TTS engine';

  @override
  String get aiTtsReuseBookSubtitle =>
      'Uses your configured Windows offline voice, OpenAI, Fish Audio, or Legado TTS';

  @override
  String get aiTtsVoiceLabel => 'Voice ID (e.g. alloy / nova)';

  @override
  String get aiTtsRateLabel => 'Voice Reply Speed';

  @override
  String get aiContextBadgePrefix => 'Context: ';

  @override
  String get aiInputPlaceholder =>
      'Ask anything or command any MediaNook feature…';

  @override
  String get aiVoiceRecordTooltip => 'Start voice input';

  @override
  String get aiVoiceStopTooltip => 'Stop recording & transcribe';

  @override
  String get aiVoiceCancelTooltip => 'Cancel recording';

  @override
  String get aiVoiceRecordingHint =>
      'Listening… click mic to stop and transcribe';

  @override
  String get aiVoiceTranscribingHint => 'Transcribing speech…';

  @override
  String get aiStopSpeakingTooltip => 'Stop speaking';

  @override
  String get aiAutoSpeakToggleTooltip => 'Toggle auto voice replies';

  @override
  String get aiSpeakMessageTooltip => 'Read aloud';

  @override
  String get aiCopyMessageTooltip => 'Copy message';

  @override
  String get aiCopiedToast => 'Copied to clipboard';

  @override
  String aiToolExecutedBadge(int count) {
    return 'Ran $count app actions';
  }

  @override
  String get aiConfirmActionTitle => 'Safety Confirmation · High-Risk Action';

  @override
  String get aiConfirmApprove => 'Approve & Run';

  @override
  String get aiConfirmReject => 'Cancel';

  @override
  String get aiStarterSummary =>
      'Summarize my library and annual reading stats';

  @override
  String get aiStarterOrganize =>
      'Find unread top-rated books and tag them as Must-Read';

  @override
  String get aiStarterAudio =>
      'Play my recent audiobook with a 30-minute sleep timer';

  @override
  String get aiStarterReport =>
      'Write personalized commentary for my Annual Report';

  @override
  String get aiNotConfiguredHint =>
      'AI is not configured yet. Open Settings above to connect any OpenAI-compatible provider (OpenAI, DeepSeek, Qwen, Ollama, etc.).';

  @override
  String get aiSaveSuccessToast => 'AI settings encrypted and saved';

  @override
  String get aiTestModelBtn => 'Test Model';

  @override
  String get aiTestingModel => 'Testing…';

  @override
  String aiTestModelSuccess(int ms, String preview) {
    return 'Connected · $ms ms$preview';
  }

  @override
  String aiTestModelFailed(String error) {
    return 'Test failed: $error';
  }

  @override
  String aiFilterModelsPlaceholder(int count) {
    return 'Filter models ($count total)…';
  }

  @override
  String get statsSavePosterDialogTitle =>
      'Choose Save Location for Annual Report Image';

  @override
  String get detachTabToNewWindow => 'Open in Independent Window';

  @override
  String get detachTabDragHint => 'Release to open in a new window';

  @override
  String get vpFilterAdsTitle => 'Auto-Filter Spliced Ads';

  @override
  String get vpFilterAdsSubtitle =>
      'Strip discontinuous HLS ad blocks to prevent timeline resets';

  @override
  String get vpOsdFilterAdsOn =>
      'HLS ad filter enabled (takes effect on next play)';

  @override
  String get vpOsdFilterAdsOff => 'HLS ad filter disabled';

  @override
  String vpOsdAdsFiltered(int count, int seconds) {
    return 'Filtered $count spliced ad block(s) (~${seconds}s)';
  }

  @override
  String vpRestoreJumpPositionBtn(String time) {
    return 'Jump back to $time';
  }

  @override
  String get audioQualityMenuTitle => 'Switch Online Quality';

  @override
  String get audioQualitySwitching => 'Switching audio quality…';

  @override
  String audioQualitySwitchedToast(String quality) {
    return 'Switched to $quality at current position';
  }

  @override
  String get audioQualitySingleRateNotice =>
      'This source only offers a single fixed bitrate; enable an LX Music script or switch sources';

  @override
  String get audioQualityOptionAuto => 'Auto (Best)';

  @override
  String get audioQualityOptionHiRes => 'Hi-Res (24-bit)';

  @override
  String get audioQualityOptionFlac => 'Lossless FLAC';

  @override
  String get audioQualityOption320k => 'High 320k';

  @override
  String get audioQualityOption128k => 'Standard 128k';

  @override
  String get continueHide => 'Remove from Continue';

  @override
  String get continueNext => 'Up next';

  @override
  String continueEpisode(int num) {
    return 'Episode $num';
  }

  @override
  String continueLeft(String time) {
    return '$time left';
  }

  @override
  String continuePage(int page, int total) {
    return 'Page $page/$total';
  }

  @override
  String continueChapter(int percent) {
    return '$percent% of chapter';
  }

  @override
  String continueTrack(int num) {
    return 'Track $num';
  }

  @override
  String get organizeSeries => 'Organize series';

  @override
  String get organizeAdjust => 'Edit season and episode';

  @override
  String get organizeSplit => 'Split into a new work';

  @override
  String get organizeMerge => 'Merge into another work';

  @override
  String get organizeLink => 'Link related works';

  @override
  String get organizeReset => 'Restore automatic grouping';

  @override
  String get organizeLock => 'Keep manual grouping on rescan';

  @override
  String get organizeTitle => 'New work title';

  @override
  String get organizeHint =>
      'Updates library entries while keeping files and playback positions.';

  @override
  String get organizeTarget => 'Choose a work from this media source';

  @override
  String get organizeNoTarget => 'No other videos in this source';

  @override
  String get organizeChoose => 'Choose episodes';

  @override
  String get organizeRole => 'Work type';

  @override
  String get organizeStart => 'First episode number';

  @override
  String get organizeSeason => 'Season (0 for specials)';

  @override
  String get organizeInvalid => 'Check your selection, title and numbering.';

  @override
  String get organizeConfirmReset =>
      'Clear manual grouping for this series and rescan its files.';

  @override
  String get organizeBusy => 'Wait for the current scan to finish.';

  @override
  String get organizeScanError =>
      'Could not organize this source. Check its folders and retry.';

  @override
  String get organizeWhole =>
      'Move all episodes into the selected work and keep its metadata.';

  @override
  String get organizeLinked =>
      'Join the selected series. Both works remain searchable.';

  @override
  String get organizeLocked => 'Grouping locked';

  @override
  String get organizeOnce => 'Changes will reset at the next scan.';

  @override
  String get organizeMain => 'Main series';

  @override
  String get organizeSingle =>
      'Select one file per film and leave at least one episode in the original work.';

  @override
  String get organizeSpecial => 'Specials';

  @override
  String get navDownloads => 'Downloads';

  @override
  String get dlActive => 'Active';

  @override
  String get dlPaused => 'Paused';

  @override
  String get dlCompleted => 'Completed';

  @override
  String get dlFailed => 'Failed';

  @override
  String get dlPause => 'Pause';

  @override
  String get dlResume => 'Resume';

  @override
  String get dlPauseAll => 'Pause all';

  @override
  String get dlResumeAll => 'Resume all';

  @override
  String get dlRetryAll => 'Retry all failed';

  @override
  String get dlMissing => 'Source disabled or missing';

  @override
  String get dlEmpty => 'No downloads yet';

  @override
  String get dlEmptyDetail =>
      'Choose offline caching on an online work to manage it here.';

  @override
  String get dlClear => 'Remove task and cache';

  @override
  String get dlClearHint =>
      'Deletes the cached files for this task. Favorites and reading progress are kept.';

  @override
  String get dlNoMatches => 'No tasks in this view';

  @override
  String dlUsage(String size) {
    return 'Cache uses $size';
  }

  @override
  String dlRemaining(String size) {
    return '$size free';
  }

  @override
  String get dlDetails => 'Task details';

  @override
  String get dlStopped => 'Stopped';

  @override
  String get dlWaiting => 'Waiting';

  @override
  String get dlStop => 'Stop';

  @override
  String get dlOffline => 'Check the cache directory and try again.';

  @override
  String get organizeOverlap =>
      'These episode numbers are already in use. Change the season or the starting episode.';

  @override
  String get cacheClearScope =>
      'Delete offline files and download tasks for the selected types. Favorites and progress will be kept. Files will need to be downloaded again.';

  @override
  String cacheClearEstimate(String size) {
    return 'Estimated space to free: $size';
  }

  @override
  String get cacheClearActive =>
      'Pause active downloads of the selected types first.';

  @override
  String get cacheClearError =>
      'Some files could not be cleared. Close any files in use and try again.';

  @override
  String get dlOpen => 'Open offline';

  @override
  String get dlUnavailable =>
      'This item is not fully downloaded. Reconnect to retry.';

  @override
  String get dlOfflineOnly => 'Showing downloaded chapters only';

  @override
  String get moveRoot => 'Relink folder';

  @override
  String get moveOffline => 'Folder unavailable. Select a new location';

  @override
  String get moveInvalid =>
      'Folder unavailable, already linked or preview expired. Choose again.';

  @override
  String moveSummary(int total, int exact, int changed, int missing) {
    return '$exact of $total works match fully · $changed changed · $missing missing';
  }

  @override
  String get moveNone =>
      'No original files found. Choose the corresponding parent folder.';

  @override
  String get moveHint =>
      'Checks paths and sizes. Only the folder location changes. Progress and organization are preserved.';

  @override
  String moveMissing(String file) {
    return 'Missing · $file';
  }

  @override
  String moveChanged(String file) {
    return 'Size changed · $file';
  }

  @override
  String get moveReview =>
      'I reviewed the differences. Missing items may be hidden on the next scan.';

  @override
  String get moveDone => 'Folder relinked. Rescan to verify the library.';

  @override
  String get checkLibrary => 'Episode check';

  @override
  String get checkHint =>
      'Checks regular episode numbers within each season. Changes affect the library only.';

  @override
  String get checkShowReviewed =>
      'Include dismissed issues and alternate versions';

  @override
  String get checkClear => 'No episode issues to review';

  @override
  String get checkVersions => 'Mark as versions';

  @override
  String get checkVersioned => 'Alternate versions';

  @override
  String get checkIgnored => 'Dismissed';

  @override
  String get checkGap => 'Possible gap';

  @override
  String get checkDuplicate => 'Duplicate episode number';

  @override
  String get checkAdjacent => 'Adjacent episodes';

  @override
  String get checkIgnore => 'Dismiss';

  @override
  String get checkRestore => 'Restore warning';

  @override
  String checkCount(int count) {
    return 'Review episode numbering ($count)';
  }

  @override
  String get healthTitle => 'Source health';

  @override
  String get healthNotes =>
      'Last 30 results per metric. Requests include empty responses. Playback starts when the timeline advances. Spot checks are separate.';

  @override
  String get healthSpeed => 'Average response time';

  @override
  String get healthRequests => 'Request success';

  @override
  String get healthPlayback => 'Playback starts';

  @override
  String get healthProbe => 'Spot checks';

  @override
  String get healthSelect => 'Show source';

  @override
  String get downloadFind => 'Search titles or chapters';

  @override
  String get downloadFinished => 'Clear finished works';

  @override
  String downloadFinishedHint(int count) {
    return 'Remove offline files and tasks for $count finished works. Keep progress and favorites.';
  }

  @override
  String get downloadNoFinished => 'No finished works with completed downloads';

  @override
  String get downloadPromote => 'Move to front';

  @override
  String downloadCleared(int count) {
    return 'Cleared offline files for $count works';
  }

  @override
  String get downloadNextOff => 'Cache ahead off';

  @override
  String downloadNextCount(int count) {
    return 'Cache next $count items';
  }

  @override
  String get downloadNextHint =>
      'Downloads following items when opening this work online. Uses data and disk space.';

  @override
  String downloadTime(String time) {
    return 'About $time left';
  }

  @override
  String downloadUsed(String size) {
    return 'On disk $size';
  }

  @override
  String get downloadWait => 'Queued';

  @override
  String downloadBytes(String size) {
    return 'Transferred $size';
  }

  @override
  String get downloadNetwork => 'Connection failed. Check the source or proxy';

  @override
  String get downloadTimeout => 'Request timed out. Try again later';

  @override
  String get downloadDisk => 'Insufficient space or unable to write';

  @override
  String get downloadInvalid => 'Incomplete or invalid content';

  @override
  String get downloadUnknown => 'Content unavailable. Check the source';

  @override
  String downloadStatusCode(String code) {
    return 'Server returned HTTP $code';
  }

  @override
  String get vpEpisodeSearch => 'Find by episode or title';

  @override
  String get vpLocateCurrent => 'Show current episode';

  @override
  String get vpHoldBoost => 'Hold Space or the video for 3×';

  @override
  String get vpStepKeys => '1 second, hold to repeat';

  @override
  String get vpFastStep => '30 seconds';

  @override
  String vpCountdown(int seconds) {
    return 'Up next in ${seconds}s';
  }

  @override
  String get vpPlayNow => 'Play now';

  @override
  String get vpCancelNext => 'Cancel autoplay once';

  @override
  String get vpNextCancelled => 'Autoplay canceled for this episode';

  @override
  String get vpErrorDetails => 'Show error details';

  @override
  String get vpCollapseError => 'Hide details';

  @override
  String get vpOpenFailed =>
      'Could not play this file. Check the file and codec support.';

  @override
  String get vpRemoteFailed =>
      'Playback interrupted. Retry or select another available route.';

  @override
  String get vpBoostActive => '3× · Release to restore';

  @override
  String vpSeekNotice(String delta, String time) {
    return '${delta}s  ·  $time';
  }

  @override
  String get vpNoEpisodeMatches => 'No matching episodes';

  @override
  String get vpSeen => 'Watched';

  @override
  String get vpPlayingNow => 'Now playing';

  @override
  String vpMissingEpisodes(String range) {
    return 'Missing · $range';
  }

  @override
  String get vpOpenFolderFailed =>
      'Could not open the folder. Check the drive connection.';
}
