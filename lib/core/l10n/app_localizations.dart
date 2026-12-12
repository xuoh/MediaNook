import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @ttsTitle.
  ///
  /// In zh, this message translates to:
  /// **'听书'**
  String get ttsTitle;

  /// No description provided for @ttsFromHere.
  ///
  /// In zh, this message translates to:
  /// **'从此处朗读'**
  String get ttsFromHere;

  /// No description provided for @ttsResume.
  ///
  /// In zh, this message translates to:
  /// **'继续上次听书'**
  String get ttsResume;

  /// No description provided for @ttsReturn.
  ///
  /// In zh, this message translates to:
  /// **'回到朗读位置'**
  String get ttsReturn;

  /// No description provided for @ttsOffline.
  ///
  /// In zh, this message translates to:
  /// **'使用 Windows 离线语音'**
  String get ttsOffline;

  /// No description provided for @ttsSystemDefault.
  ///
  /// In zh, this message translates to:
  /// **'系统默认音色'**
  String get ttsSystemDefault;

  /// No description provided for @ttsRemoteNotice.
  ///
  /// In zh, this message translates to:
  /// **'使用 HTTP 后端会将当前及接下来两句正文发送到所填地址。请只使用可信服务；密钥和规则不进入备份。'**
  String get ttsRemoteNotice;

  /// No description provided for @ttsLegado.
  ///
  /// In zh, this message translates to:
  /// **'粘贴一条 Legado httpTTS JSON（声明式 GET / POST，不执行脚本）'**
  String get ttsLegado;

  /// No description provided for @ttsDictionary.
  ///
  /// In zh, this message translates to:
  /// **'启用发音替换词典'**
  String get ttsDictionary;

  /// No description provided for @ttsRules.
  ///
  /// In zh, this message translates to:
  /// **'每行：原文 => 读音，或 re:正则 => 替换；替换值为空即跳过。'**
  String get ttsRules;

  /// No description provided for @ttsEndChapter.
  ///
  /// In zh, this message translates to:
  /// **'读完本章停止'**
  String get ttsEndChapter;

  /// No description provided for @ttsTimerOff.
  ///
  /// In zh, this message translates to:
  /// **'不定时'**
  String get ttsTimerOff;

  /// No description provided for @ttsPrevious.
  ///
  /// In zh, this message translates to:
  /// **'上一句'**
  String get ttsPrevious;

  /// No description provided for @ttsNext.
  ///
  /// In zh, this message translates to:
  /// **'下一句'**
  String get ttsNext;

  /// No description provided for @ttsToggle.
  ///
  /// In zh, this message translates to:
  /// **'暂停 / 继续朗读'**
  String get ttsToggle;

  /// No description provided for @ttsStop.
  ///
  /// In zh, this message translates to:
  /// **'结束听书'**
  String get ttsStop;

  /// No description provided for @ttsPreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在准备语音…'**
  String get ttsPreparing;

  /// No description provided for @ttsVoiceHelp.
  ///
  /// In zh, this message translates to:
  /// **'缺少合适的音色？请在 Windows 语言设置中安装对应的语音包。'**
  String get ttsVoiceHelp;

  /// No description provided for @ttsConfigError.
  ///
  /// In zh, this message translates to:
  /// **'无法读取或保存语音设置，请检查端点、规则、词典和系统加密权限。'**
  String get ttsConfigError;

  /// No description provided for @ttsFailure.
  ///
  /// In zh, this message translates to:
  /// **'合成或播放失败，可重试或切换至系统语音。'**
  String get ttsFailure;

  /// No description provided for @ttsMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String ttsMinutes(int minutes);

  /// No description provided for @ttsEngineOpenAi.
  ///
  /// In zh, this message translates to:
  /// **'OpenAI / Fish Audio'**
  String get ttsEngineOpenAi;

  /// No description provided for @ttsEngineLegado.
  ///
  /// In zh, this message translates to:
  /// **'Legado httpTTS 规则'**
  String get ttsEngineLegado;

  /// No description provided for @ttsEndpointLabel.
  ///
  /// In zh, this message translates to:
  /// **'接口地址 (Endpoint)'**
  String get ttsEndpointLabel;

  /// No description provided for @ttsModelLabel.
  ///
  /// In zh, this message translates to:
  /// **'模型 (Model)'**
  String get ttsModelLabel;

  /// No description provided for @ttsVoiceLabel.
  ///
  /// In zh, this message translates to:
  /// **'音色 (Voice)'**
  String get ttsVoiceLabel;

  /// No description provided for @ttsApiKeyLabel.
  ///
  /// In zh, this message translates to:
  /// **'API 密钥 (API Key)'**
  String get ttsApiKeyLabel;

  /// No description provided for @ttsLegadoRuleLabel.
  ///
  /// In zh, this message translates to:
  /// **'选择规则 / 音色'**
  String get ttsLegadoRuleLabel;

  /// No description provided for @ttsSettingsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'配置离线或在线语音引擎、音色与发音规则'**
  String get ttsSettingsSubtitle;

  /// No description provided for @ttsFetchModelsVoices.
  ///
  /// In zh, this message translates to:
  /// **'拉取模型与音色'**
  String get ttsFetchModelsVoices;

  /// No description provided for @ttsFetching.
  ///
  /// In zh, this message translates to:
  /// **'正在拉取…'**
  String get ttsFetching;

  /// No description provided for @ttsFetchSummaryServer.
  ///
  /// In zh, this message translates to:
  /// **'已拉取 {models} 个模型 · {voices} 个音色'**
  String ttsFetchSummaryServer(int models, int voices);

  /// No description provided for @ttsFetchSummaryPresetVoices.
  ///
  /// In zh, this message translates to:
  /// **'已拉取 {models} 个模型 · 服务端未提供音色接口，已载入常用预设'**
  String ttsFetchSummaryPresetVoices(int models);

  /// No description provided for @ttsFetchSummaryServerVoices.
  ///
  /// In zh, this message translates to:
  /// **'已拉取 {voices} 个音色 · 载入 {models} 个预设模型'**
  String ttsFetchSummaryServerVoices(int voices, int models);

  /// No description provided for @ttsFetchSummaryNoVoices.
  ///
  /// In zh, this message translates to:
  /// **'接口已连通 · 暂未返回音色（可手填 reference_id 或留空使用默认音色）'**
  String get ttsFetchSummaryNoVoices;

  /// No description provided for @ttsProtocolFishAudio.
  ///
  /// In zh, this message translates to:
  /// **'已自动识别：Fish Audio'**
  String get ttsProtocolFishAudio;

  /// No description provided for @ttsProtocolOpenAi.
  ///
  /// In zh, this message translates to:
  /// **'协议：OpenAI 兼容'**
  String get ttsProtocolOpenAi;

  /// No description provided for @ttsSelectFromList.
  ///
  /// In zh, this message translates to:
  /// **'快速选择'**
  String get ttsSelectFromList;

  /// No description provided for @ttsSearchModels.
  ///
  /// In zh, this message translates to:
  /// **'筛选模型…'**
  String get ttsSearchModels;

  /// No description provided for @ttsSearchVoices.
  ///
  /// In zh, this message translates to:
  /// **'筛选音色…'**
  String get ttsSearchVoices;

  /// No description provided for @ttsNoMatchingItems.
  ///
  /// In zh, this message translates to:
  /// **'无匹配项'**
  String get ttsNoMatchingItems;

  /// No description provided for @ttsStartFromCurrent.
  ///
  /// In zh, this message translates to:
  /// **'从当前页开始朗读'**
  String get ttsStartFromCurrent;

  /// No description provided for @ttsPauseReading.
  ///
  /// In zh, this message translates to:
  /// **'暂停朗读'**
  String get ttsPauseReading;

  /// No description provided for @ttsResumeReading.
  ///
  /// In zh, this message translates to:
  /// **'继续朗读'**
  String get ttsResumeReading;

  /// No description provided for @ttsOpenSettings.
  ///
  /// In zh, this message translates to:
  /// **'语音与引擎设置'**
  String get ttsOpenSettings;

  /// No description provided for @ttsRefreshVoices.
  ///
  /// In zh, this message translates to:
  /// **'刷新系统音色'**
  String get ttsRefreshVoices;

  /// No description provided for @ttsEngineSection.
  ///
  /// In zh, this message translates to:
  /// **'语音引擎'**
  String get ttsEngineSection;

  /// No description provided for @ttsEngineWindowsShort.
  ///
  /// In zh, this message translates to:
  /// **'Windows 离线'**
  String get ttsEngineWindowsShort;

  /// No description provided for @ttsEngineOpenAiShort.
  ///
  /// In zh, this message translates to:
  /// **'OpenAI / Fish'**
  String get ttsEngineOpenAiShort;

  /// No description provided for @ttsEngineLegadoShort.
  ///
  /// In zh, this message translates to:
  /// **'Legado 规则'**
  String get ttsEngineLegadoShort;

  /// No description provided for @ttsCustomModelHint.
  ///
  /// In zh, this message translates to:
  /// **'输入或选择模型，例如 tts-1'**
  String get ttsCustomModelHint;

  /// No description provided for @ttsCustomVoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'输入或选择音色，例如 alloy'**
  String get ttsCustomVoiceHint;

  /// No description provided for @ttsFishModelHint.
  ///
  /// In zh, this message translates to:
  /// **'输入或选择模型，例如 s3-pro'**
  String get ttsFishModelHint;

  /// No description provided for @ttsFishVoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'粘贴音色 reference_id 或留空使用默认音色'**
  String get ttsFishVoiceHint;

  /// No description provided for @ttsLegadoRuleCount.
  ///
  /// In zh, this message translates to:
  /// **'共检测到 {count} 个音色规则'**
  String ttsLegadoRuleCount(int count);

  /// No description provided for @ttsVolumeTooltip.
  ///
  /// In zh, this message translates to:
  /// **'朗读音量（滚轮可调）'**
  String get ttsVolumeTooltip;

  /// No description provided for @ttsRateTooltip.
  ///
  /// In zh, this message translates to:
  /// **'朗读倍速'**
  String get ttsRateTooltip;

  /// No description provided for @ttsSleepTooltip.
  ///
  /// In zh, this message translates to:
  /// **'定时停止'**
  String get ttsSleepTooltip;

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'MediaNook'**
  String get appTitle;

  /// No description provided for @navComics.
  ///
  /// In zh, this message translates to:
  /// **'漫画'**
  String get navComics;

  /// No description provided for @navBooks.
  ///
  /// In zh, this message translates to:
  /// **'图书'**
  String get navBooks;

  /// No description provided for @navVideos.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get navVideos;

  /// No description provided for @navSources.
  ///
  /// In zh, this message translates to:
  /// **'媒体源'**
  String get navSources;

  /// No description provided for @navSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get navSettings;

  /// No description provided for @searchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索标题、作者、出版社或简介...'**
  String get searchPlaceholder;

  /// No description provided for @refreshScan.
  ///
  /// In zh, this message translates to:
  /// **'增量刷新'**
  String get refreshScan;

  /// No description provided for @scanning.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描...'**
  String get scanning;

  /// No description provided for @scanComplete.
  ///
  /// In zh, this message translates to:
  /// **'扫描完成'**
  String get scanComplete;

  /// No description provided for @scanSummary.
  ///
  /// In zh, this message translates to:
  /// **'新增 {added} 项，更新 {updated} 项，移除 {removed} 项'**
  String scanSummary(int added, int updated, int removed);

  /// No description provided for @sortTitleAsc.
  ///
  /// In zh, this message translates to:
  /// **'名称 (A-Z)'**
  String get sortTitleAsc;

  /// No description provided for @sortTitleDesc.
  ///
  /// In zh, this message translates to:
  /// **'名称 (Z-A)'**
  String get sortTitleDesc;

  /// No description provided for @sortAddedDesc.
  ///
  /// In zh, this message translates to:
  /// **'最近添加'**
  String get sortAddedDesc;

  /// No description provided for @sortRecentRead.
  ///
  /// In zh, this message translates to:
  /// **'最近阅读'**
  String get sortRecentRead;

  /// No description provided for @viewGrid.
  ///
  /// In zh, this message translates to:
  /// **'网格视图'**
  String get viewGrid;

  /// No description provided for @viewList.
  ///
  /// In zh, this message translates to:
  /// **'列表视图'**
  String get viewList;

  /// No description provided for @emptyLibraryTitle.
  ///
  /// In zh, this message translates to:
  /// **'媒体库暂无内容'**
  String get emptyLibraryTitle;

  /// No description provided for @libraryNoResultsTitle.
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的作品'**
  String get libraryNoResultsTitle;

  /// No description provided for @libraryNoResultsHint.
  ///
  /// In zh, this message translates to:
  /// **'试试其他关键词，或清除筛选后查看媒体库。'**
  String get libraryNoResultsHint;

  /// No description provided for @libraryResetSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除搜索和筛选'**
  String get libraryResetSearch;

  /// No description provided for @emptyLibrarySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'前往“媒体源”添加本地文件夹并扫描，即可开始管理与阅读。'**
  String get emptyLibrarySubtitle;

  /// No description provided for @goToSources.
  ///
  /// In zh, this message translates to:
  /// **'前往添加媒体源'**
  String get goToSources;

  /// No description provided for @sourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'媒体源管理'**
  String get sourcesTitle;

  /// No description provided for @addSource.
  ///
  /// In zh, this message translates to:
  /// **'添加媒体源'**
  String get addSource;

  /// No description provided for @sourceName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get sourceName;

  /// No description provided for @sourcePath.
  ///
  /// In zh, this message translates to:
  /// **'目录路径'**
  String get sourcePath;

  /// No description provided for @sourceType.
  ///
  /// In zh, this message translates to:
  /// **'媒体类型'**
  String get sourceType;

  /// No description provided for @chooseFolder.
  ///
  /// In zh, this message translates to:
  /// **'选择文件夹'**
  String get chooseFolder;

  /// No description provided for @deleteSource.
  ///
  /// In zh, this message translates to:
  /// **'移除媒体源'**
  String get deleteSource;

  /// No description provided for @deleteSourceConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定要移除媒体源“{name}”吗？这不会删除本地磁盘文件，仅从媒体库移除索引。'**
  String deleteSourceConfirm(String name);

  /// No description provided for @scanSource.
  ///
  /// In zh, this message translates to:
  /// **'扫描此源'**
  String get scanSource;

  /// No description provided for @scanAllSources.
  ///
  /// In zh, this message translates to:
  /// **'全部增量刷新'**
  String get scanAllSources;

  /// No description provided for @lastScanned.
  ///
  /// In zh, this message translates to:
  /// **'上次扫描：{time}'**
  String lastScanned(String time);

  /// No description provided for @neverScanned.
  ///
  /// In zh, this message translates to:
  /// **'尚未扫描'**
  String get neverScanned;

  /// No description provided for @mediaTypeComic.
  ///
  /// In zh, this message translates to:
  /// **'漫画'**
  String get mediaTypeComic;

  /// No description provided for @mediaTypeBook.
  ///
  /// In zh, this message translates to:
  /// **'图书'**
  String get mediaTypeBook;

  /// No description provided for @mediaTypeVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get mediaTypeVideo;

  /// No description provided for @chaptersCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 话'**
  String chaptersCount(int count);

  /// No description provided for @episodesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 集'**
  String episodesCount(int count);

  /// No description provided for @pagesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 页'**
  String pagesCount(int count);

  /// No description provided for @continueReading.
  ///
  /// In zh, this message translates to:
  /// **'继续阅读'**
  String get continueReading;

  /// No description provided for @startReading.
  ///
  /// In zh, this message translates to:
  /// **'开始阅读'**
  String get startReading;

  /// No description provided for @playExternal.
  ///
  /// In zh, this message translates to:
  /// **'外部播放'**
  String get playExternal;

  /// No description provided for @openFolder.
  ///
  /// In zh, this message translates to:
  /// **'打开所在目录'**
  String get openFolder;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get confirm;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @back.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  /// No description provided for @readerChapters.
  ///
  /// In zh, this message translates to:
  /// **'目录'**
  String get readerChapters;

  /// No description provided for @readerBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'书签'**
  String get readerBookmarks;

  /// No description provided for @readerSettings.
  ///
  /// In zh, this message translates to:
  /// **'排版与视图'**
  String get readerSettings;

  /// No description provided for @readerAddBookmark.
  ///
  /// In zh, this message translates to:
  /// **'添加书签'**
  String get readerAddBookmark;

  /// No description provided for @readerNoBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'暂无书签'**
  String get readerNoBookmarks;

  /// No description provided for @readerNoToc.
  ///
  /// In zh, this message translates to:
  /// **'暂无目录'**
  String get readerNoToc;

  /// No description provided for @readerFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏 (F11)'**
  String get readerFullscreen;

  /// No description provided for @readerExitFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏 (F11)'**
  String get readerExitFullscreen;

  /// No description provided for @readerModeSingle.
  ///
  /// In zh, this message translates to:
  /// **'单页模式'**
  String get readerModeSingle;

  /// No description provided for @readerModeDouble.
  ///
  /// In zh, this message translates to:
  /// **'双页模式'**
  String get readerModeDouble;

  /// No description provided for @readerModeWebtoon.
  ///
  /// In zh, this message translates to:
  /// **'条漫卷轴'**
  String get readerModeWebtoon;

  /// No description provided for @readerDirectionLtr.
  ///
  /// In zh, this message translates to:
  /// **'从左向右 (LTR)'**
  String get readerDirectionLtr;

  /// No description provided for @readerDirectionRtl.
  ///
  /// In zh, this message translates to:
  /// **'从右向左 (RTL 日漫)'**
  String get readerDirectionRtl;

  /// No description provided for @readerCoverOffset.
  ///
  /// In zh, this message translates to:
  /// **'首页封面单页偏移'**
  String get readerCoverOffset;

  /// No description provided for @readerWideSpreadSingle.
  ///
  /// In zh, this message translates to:
  /// **'跨页宽图自动独占整屏'**
  String get readerWideSpreadSingle;

  /// No description provided for @readerFitWidth.
  ///
  /// In zh, this message translates to:
  /// **'适应宽度'**
  String get readerFitWidth;

  /// No description provided for @readerFitHeight.
  ///
  /// In zh, this message translates to:
  /// **'适应高度'**
  String get readerFitHeight;

  /// No description provided for @readerFitContain.
  ///
  /// In zh, this message translates to:
  /// **'适应窗口'**
  String get readerFitContain;

  /// No description provided for @readerFitOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原始尺寸'**
  String get readerFitOriginal;

  /// No description provided for @readerPrevChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get readerPrevChapter;

  /// No description provided for @readerNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get readerNextChapter;

  /// No description provided for @readerFirstChapterHint.
  ///
  /// In zh, this message translates to:
  /// **'已是第一章'**
  String get readerFirstChapterHint;

  /// No description provided for @readerLastChapterHint.
  ///
  /// In zh, this message translates to:
  /// **'已是最后一章'**
  String get readerLastChapterHint;

  /// No description provided for @bookModeScroll.
  ///
  /// In zh, this message translates to:
  /// **'连续滚动'**
  String get bookModeScroll;

  /// No description provided for @bookModeSinglePage.
  ///
  /// In zh, this message translates to:
  /// **'左右单栏分页'**
  String get bookModeSinglePage;

  /// No description provided for @bookModeDoublePage.
  ///
  /// In zh, this message translates to:
  /// **'左右双栏分页'**
  String get bookModeDoublePage;

  /// No description provided for @pdfModeContinuous.
  ///
  /// In zh, this message translates to:
  /// **'连续滚动'**
  String get pdfModeContinuous;

  /// No description provided for @pdfModeSingle.
  ///
  /// In zh, this message translates to:
  /// **'单页视图'**
  String get pdfModeSingle;

  /// No description provided for @pdfModeDouble.
  ///
  /// In zh, this message translates to:
  /// **'双页视图'**
  String get pdfModeDouble;

  /// No description provided for @fontFamily.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get fontFamily;

  /// No description provided for @fontSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get fontSize;

  /// No description provided for @lineHeight.
  ///
  /// In zh, this message translates to:
  /// **'行距'**
  String get lineHeight;

  /// No description provided for @readerTheme.
  ///
  /// In zh, this message translates to:
  /// **'背景主题'**
  String get readerTheme;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'明亮白'**
  String get themeLight;

  /// No description provided for @themeSepia.
  ///
  /// In zh, this message translates to:
  /// **'护眼纸张'**
  String get themeSepia;

  /// No description provided for @themeDarkGray.
  ///
  /// In zh, this message translates to:
  /// **'柔光暗灰'**
  String get themeDarkGray;

  /// No description provided for @themePureBlack.
  ///
  /// In zh, this message translates to:
  /// **'深邃纯黑'**
  String get themePureBlack;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观与语言'**
  String get settingsAppearance;

  /// No description provided for @settingsThemeMode.
  ///
  /// In zh, this message translates to:
  /// **'颜色模式'**
  String get settingsThemeMode;

  /// No description provided for @sidebarThemeCycle.
  ///
  /// In zh, this message translates to:
  /// **'颜色模式：{mode}。点击切换。'**
  String sidebarThemeCycle(String mode);

  /// No description provided for @themeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get themeSystem;

  /// No description provided for @themeModeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeModeDark;

  /// No description provided for @settingsLanguage.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get languageSystem;

  /// No description provided for @languageZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get languageZh;

  /// No description provided for @languageEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @settingsVideoPlayer.
  ///
  /// In zh, this message translates to:
  /// **'视频外部播放器'**
  String get settingsVideoPlayer;

  /// No description provided for @settingsVideoPlayerHint.
  ///
  /// In zh, this message translates to:
  /// **'留空则使用 Windows 系统默认播放器；也可指定 PotPlayer、MPV、VLC 等可执行文件路径。'**
  String get settingsVideoPlayerHint;

  /// No description provided for @chooseExecutable.
  ///
  /// In zh, this message translates to:
  /// **'选择播放器程序'**
  String get chooseExecutable;

  /// No description provided for @clearCustomPlayer.
  ///
  /// In zh, this message translates to:
  /// **'恢复系统默认'**
  String get clearCustomPlayer;

  /// No description provided for @settingsStorage.
  ///
  /// In zh, this message translates to:
  /// **'数据存储与便携模式'**
  String get settingsStorage;

  /// No description provided for @storageModePortable.
  ///
  /// In zh, this message translates to:
  /// **'便携模式（程序目录 data/）'**
  String get storageModePortable;

  /// No description provided for @storageModeStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准模式（系统应用数据目录）'**
  String get storageModeStandard;

  /// No description provided for @storageCurrentPath.
  ///
  /// In zh, this message translates to:
  /// **'当前数据目录'**
  String get storageCurrentPath;

  /// No description provided for @storageEnablePortable.
  ///
  /// In zh, this message translates to:
  /// **'启用便携模式'**
  String get storageEnablePortable;

  /// No description provided for @storageDisablePortable.
  ///
  /// In zh, this message translates to:
  /// **'切换为标准模式'**
  String get storageDisablePortable;

  /// No description provided for @storageModeRestartHint.
  ///
  /// In zh, this message translates to:
  /// **'已迁移数据并更新模式标记，重启应用后生效。'**
  String get storageModeRestartHint;

  /// No description provided for @clearCoverCache.
  ///
  /// In zh, this message translates to:
  /// **'清理封面缓存'**
  String get clearCoverCache;

  /// No description provided for @coverCacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'封面缓存已清理，刷新扫描后将按需重新生成。'**
  String get coverCacheCleared;

  /// No description provided for @settingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAbout;

  /// No description provided for @aboutDescription.
  ///
  /// In zh, this message translates to:
  /// **'Windows 11 现代风格本地漫画、图书与视频管理工具。'**
  String get aboutDescription;

  /// No description provided for @errorOpenExternalPlayer.
  ///
  /// In zh, this message translates to:
  /// **'无法启动外部播放器：{error}'**
  String errorOpenExternalPlayer(String error);

  /// No description provided for @errorLoadContent.
  ///
  /// In zh, this message translates to:
  /// **'加载内容失败：{error}'**
  String errorLoadContent(String error);

  /// No description provided for @toggleNavigationPane.
  ///
  /// In zh, this message translates to:
  /// **'展开 / 收起导航栏'**
  String get toggleNavigationPane;

  /// No description provided for @multiSelect.
  ///
  /// In zh, this message translates to:
  /// **'多选整理'**
  String get multiSelect;

  /// No description provided for @exitMultiSelect.
  ///
  /// In zh, this message translates to:
  /// **'退出多选'**
  String get exitMultiSelect;

  /// No description provided for @selectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 本'**
  String selectedCount(int count);

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @clearSelection.
  ///
  /// In zh, this message translates to:
  /// **'清空选择'**
  String get clearSelection;

  /// No description provided for @addToCollection.
  ///
  /// In zh, this message translates to:
  /// **'添加到合集'**
  String get addToCollection;

  /// No description provided for @createCollection.
  ///
  /// In zh, this message translates to:
  /// **'新建合集'**
  String get createCollection;

  /// No description provided for @existingCollection.
  ///
  /// In zh, this message translates to:
  /// **'加入已有合集'**
  String get existingCollection;

  /// No description provided for @collectionName.
  ///
  /// In zh, this message translates to:
  /// **'合集名称'**
  String get collectionName;

  /// No description provided for @collectionNamePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：轻小说合集 / 系列作品'**
  String get collectionNamePlaceholder;

  /// No description provided for @collectionBadge.
  ///
  /// In zh, this message translates to:
  /// **'合集 · {count} 卷'**
  String collectionBadge(int count);

  /// No description provided for @volumesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 卷'**
  String volumesCount(int count);

  /// No description provided for @renameCollection.
  ///
  /// In zh, this message translates to:
  /// **'重命名合集'**
  String get renameCollection;

  /// No description provided for @dissolveCollection.
  ///
  /// In zh, this message translates to:
  /// **'解散合集'**
  String get dissolveCollection;

  /// No description provided for @dissolveCollectionConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定要解散合集“{name}”吗？合集内的图书将恢复为独立展示，不会删除本地文件。'**
  String dissolveCollectionConfirm(String name);

  /// No description provided for @removeFromCollection.
  ///
  /// In zh, this message translates to:
  /// **'移出合集'**
  String get removeFromCollection;

  /// No description provided for @collectionUpdated.
  ///
  /// In zh, this message translates to:
  /// **'已添加到合集“{name}”'**
  String collectionUpdated(String name);

  /// No description provided for @addMoreBooks.
  ///
  /// In zh, this message translates to:
  /// **'添加图书'**
  String get addMoreBooks;

  /// No description provided for @noAvailableBooksToAdd.
  ///
  /// In zh, this message translates to:
  /// **'暂无可添加的独立图书'**
  String get noAvailableBooksToAdd;

  /// No description provided for @navHome.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get navHome;

  /// No description provided for @navRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近阅读'**
  String get navRecent;

  /// No description provided for @globalSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索书籍、漫画或视频...'**
  String get globalSearchPlaceholder;

  /// No description provided for @homeGreeting.
  ///
  /// In zh, this message translates to:
  /// **'你好，欢迎回来！'**
  String get homeGreeting;

  /// No description provided for @homeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在这里管理你的多媒体世界 ✨'**
  String get homeSubtitle;

  /// No description provided for @totalBooksCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 本'**
  String totalBooksCount(int count);

  /// No description provided for @totalComicsCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 部'**
  String totalComicsCount(int count);

  /// No description provided for @totalVideosCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 个'**
  String totalVideosCount(int count);

  /// No description provided for @recentlyAdded.
  ///
  /// In zh, this message translates to:
  /// **'最近添加'**
  String get recentlyAdded;

  /// No description provided for @recentlyRead.
  ///
  /// In zh, this message translates to:
  /// **'最近阅读'**
  String get recentlyRead;

  /// No description provided for @viewMore.
  ///
  /// In zh, this message translates to:
  /// **'查看更多'**
  String get viewMore;

  /// No description provided for @noRecentItems.
  ///
  /// In zh, this message translates to:
  /// **'暂无媒体内容，点击左侧“媒体源”添加本地文件夹吧'**
  String get noRecentItems;

  /// No description provided for @openBookInNewTab.
  ///
  /// In zh, this message translates to:
  /// **'在新标签页中打开书籍'**
  String get openBookInNewTab;

  /// No description provided for @filterBooks.
  ///
  /// In zh, this message translates to:
  /// **'筛选书库中的图书...'**
  String get filterBooks;

  /// No description provided for @noMatchingBooks.
  ///
  /// In zh, this message translates to:
  /// **'暂无可打开的图书'**
  String get noMatchingBooks;

  /// No description provided for @uiOpen.
  ///
  /// In zh, this message translates to:
  /// **'已打开'**
  String get uiOpen;

  /// No description provided for @openBookInNewTab2.
  ///
  /// In zh, this message translates to:
  /// **'新增标签页打开其他书籍'**
  String get openBookInNewTab2;

  /// No description provided for @previousPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get nextPage;

  /// No description provided for @pinAutoHideOutline.
  ///
  /// In zh, this message translates to:
  /// **'固定/自动隐藏目录栏'**
  String get pinAutoHideOutline;

  /// No description provided for @pinAutoHideInspector.
  ///
  /// In zh, this message translates to:
  /// **'固定/自动隐藏辅助栏'**
  String get pinAutoHideInspector;

  /// No description provided for @zoomOut.
  ///
  /// In zh, this message translates to:
  /// **'缩小页面'**
  String get zoomOut;

  /// No description provided for @zoomIn.
  ///
  /// In zh, this message translates to:
  /// **'放大页面'**
  String get zoomIn;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'背景配色'**
  String get theme;

  /// No description provided for @customColorPickerThemes.
  ///
  /// In zh, this message translates to:
  /// **'自由调色器与保存新主题'**
  String get customColorPickerThemes;

  /// No description provided for @focusViewEsc.
  ///
  /// In zh, this message translates to:
  /// **'专注无栏视图 (Esc)'**
  String get focusViewEsc;

  /// No description provided for @toggleDayNight.
  ///
  /// In zh, this message translates to:
  /// **'切换日间 / 夜间主题'**
  String get toggleDayNight;

  /// No description provided for @pinUnpinOutline.
  ///
  /// In zh, this message translates to:
  /// **'固定/取消固定目录栏'**
  String get pinUnpinOutline;

  /// No description provided for @stats.
  ///
  /// In zh, this message translates to:
  /// **'阅读统计'**
  String get stats;

  /// No description provided for @pinUnpinInspector.
  ///
  /// In zh, this message translates to:
  /// **'固定/取消固定辅助栏'**
  String get pinUnpinInspector;

  /// No description provided for @myBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'我的书签'**
  String get myBookmarks;

  /// No description provided for @add.
  ///
  /// In zh, this message translates to:
  /// **'添加书签'**
  String get add;

  /// No description provided for @currentPage.
  ///
  /// In zh, this message translates to:
  /// **'当前页码'**
  String get currentPage;

  /// No description provided for @closeEsc.
  ///
  /// In zh, this message translates to:
  /// **'关闭 (Esc)'**
  String get closeEsc;

  /// No description provided for @zoomOut2.
  ///
  /// In zh, this message translates to:
  /// **'缩小'**
  String get zoomOut2;

  /// No description provided for @zoomIn2.
  ///
  /// In zh, this message translates to:
  /// **'放大'**
  String get zoomIn2;

  /// No description provided for @reset100.
  ///
  /// In zh, this message translates to:
  /// **'重置 100%'**
  String get reset100;

  /// No description provided for @autoDetect.
  ///
  /// In zh, this message translates to:
  /// **'自动识别编码'**
  String get autoDetect;

  /// No description provided for @pinAutoHideContents.
  ///
  /// In zh, this message translates to:
  /// **'固定/自动隐藏目录栏'**
  String get pinAutoHideContents;

  /// No description provided for @font.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get font;

  /// No description provided for @size.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get size;

  /// No description provided for @fontSize2.
  ///
  /// In zh, this message translates to:
  /// **'正文字号'**
  String get fontSize2;

  /// No description provided for @line.
  ///
  /// In zh, this message translates to:
  /// **'行距'**
  String get line;

  /// No description provided for @lineHeight2.
  ///
  /// In zh, this message translates to:
  /// **'正文行高倍数'**
  String get lineHeight2;

  /// No description provided for @tracking.
  ///
  /// In zh, this message translates to:
  /// **'字间距'**
  String get tracking;

  /// No description provided for @letterSpacing.
  ///
  /// In zh, this message translates to:
  /// **'字符间距'**
  String get letterSpacing;

  /// No description provided for @ui00.
  ///
  /// In zh, this message translates to:
  /// **'紧凑 0'**
  String get ui00;

  /// No description provided for @ui03.
  ///
  /// In zh, this message translates to:
  /// **'标准 0.3'**
  String get ui03;

  /// No description provided for @ui08.
  ///
  /// In zh, this message translates to:
  /// **'舒展 0.8'**
  String get ui08;

  /// No description provided for @ui14.
  ///
  /// In zh, this message translates to:
  /// **'宽松 1.4'**
  String get ui14;

  /// No description provided for @para.
  ///
  /// In zh, this message translates to:
  /// **'段落间距'**
  String get para;

  /// No description provided for @paragraphSpacing.
  ///
  /// In zh, this message translates to:
  /// **'段落间距'**
  String get paragraphSpacing;

  /// No description provided for @ui10.
  ///
  /// In zh, this message translates to:
  /// **'紧凑 10'**
  String get ui10;

  /// No description provided for @ui16.
  ///
  /// In zh, this message translates to:
  /// **'标准 16'**
  String get ui16;

  /// No description provided for @ui22.
  ///
  /// In zh, this message translates to:
  /// **'舒朗 22'**
  String get ui22;

  /// No description provided for @ui28.
  ///
  /// In zh, this message translates to:
  /// **'留白 28'**
  String get ui28;

  /// No description provided for @width.
  ///
  /// In zh, this message translates to:
  /// **'阅读宽度'**
  String get width;

  /// No description provided for @readingWidth.
  ///
  /// In zh, this message translates to:
  /// **'阅读版心宽度（单/双栏均生效）'**
  String get readingWidth;

  /// No description provided for @ui580.
  ///
  /// In zh, this message translates to:
  /// **'紧凑 580'**
  String get ui580;

  /// No description provided for @ui780.
  ///
  /// In zh, this message translates to:
  /// **'标准 780'**
  String get ui780;

  /// No description provided for @ui980.
  ///
  /// In zh, this message translates to:
  /// **'宽栏 980'**
  String get ui980;

  /// No description provided for @ui1200.
  ///
  /// In zh, this message translates to:
  /// **'超宽 1200'**
  String get ui1200;

  /// No description provided for @encoding.
  ///
  /// In zh, this message translates to:
  /// **'编码'**
  String get encoding;

  /// No description provided for @focusView.
  ///
  /// In zh, this message translates to:
  /// **'专注无栏视图 (顶部悬停可切换全屏/退出)'**
  String get focusView;

  /// No description provided for @toggleDayNight2.
  ///
  /// In zh, this message translates to:
  /// **'切换日间 / 夜间模式'**
  String get toggleDayNight2;

  /// No description provided for @search.
  ///
  /// In zh, this message translates to:
  /// **'全文搜索'**
  String get search;

  /// No description provided for @bookDetails.
  ///
  /// In zh, this message translates to:
  /// **'全书章节与字数详情'**
  String get bookDetails;

  /// No description provided for @currentChapter.
  ///
  /// In zh, this message translates to:
  /// **'当前章节'**
  String get currentChapter;

  /// No description provided for @estLength.
  ///
  /// In zh, this message translates to:
  /// **'全书估算字数'**
  String get estLength;

  /// No description provided for @readLength.
  ///
  /// In zh, this message translates to:
  /// **'已读估算字数'**
  String get readLength;

  /// No description provided for @estRemaining.
  ///
  /// In zh, this message translates to:
  /// **'预计剩余时间'**
  String get estRemaining;

  /// No description provided for @ui1Min.
  ///
  /// In zh, this message translates to:
  /// **'即将读完'**
  String get ui1Min;

  /// No description provided for @encoding2.
  ///
  /// In zh, this message translates to:
  /// **'文件编码'**
  String get encoding2;

  /// No description provided for @searchInBook.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词搜索全书...'**
  String get searchInBook;

  /// No description provided for @searchAllChapters.
  ///
  /// In zh, this message translates to:
  /// **'搜索全书正文'**
  String get searchAllChapters;

  /// No description provided for @pressEnterToSearchAcrossChapters.
  ///
  /// In zh, this message translates to:
  /// **'输入词语并按回车检索全书章节'**
  String get pressEnterToSearchAcrossChapters;

  /// No description provided for @noMatchesFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配内容'**
  String get noMatchesFound;

  /// No description provided for @clearHighlight.
  ///
  /// In zh, this message translates to:
  /// **'清除高亮'**
  String get clearHighlight;

  /// No description provided for @previousChapter.
  ///
  /// In zh, this message translates to:
  /// **'↑ 返回上一章'**
  String get previousChapter;

  /// No description provided for @endOfBook.
  ///
  /// In zh, this message translates to:
  /// **'— 全书完 —'**
  String get endOfBook;

  /// No description provided for @failedToLoadNextChapterRetry.
  ///
  /// In zh, this message translates to:
  /// **'衔接下一章失败，点击重试'**
  String get failedToLoadNextChapterRetry;

  /// No description provided for @loadingNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'正在衔接下一章...'**
  String get loadingNextChapter;

  /// No description provided for @openComicInNewTab.
  ///
  /// In zh, this message translates to:
  /// **'在新标签页中打开漫画'**
  String get openComicInNewTab;

  /// No description provided for @filterComics.
  ///
  /// In zh, this message translates to:
  /// **'筛选漫画库...'**
  String get filterComics;

  /// No description provided for @noMatchingComics.
  ///
  /// In zh, this message translates to:
  /// **'暂无可打开的漫画'**
  String get noMatchingComics;

  /// No description provided for @openComicInNewTab2.
  ///
  /// In zh, this message translates to:
  /// **'新增标签页打开其他漫画'**
  String get openComicInNewTab2;

  /// No description provided for @pinAutoHideChapters.
  ///
  /// In zh, this message translates to:
  /// **'固定/自动隐藏章节栏'**
  String get pinAutoHideChapters;

  /// No description provided for @pinAutoHideStats.
  ///
  /// In zh, this message translates to:
  /// **'固定/自动隐藏阅读统计栏'**
  String get pinAutoHideStats;

  /// No description provided for @soloCover.
  ///
  /// In zh, this message translates to:
  /// **'封面独占'**
  String get soloCover;

  /// No description provided for @soloWide.
  ///
  /// In zh, this message translates to:
  /// **'宽图独占'**
  String get soloWide;

  /// No description provided for @saveDefault.
  ///
  /// In zh, this message translates to:
  /// **'设为默认'**
  String get saveDefault;

  /// No description provided for @saveCurrentComicSettingsAsGlobal.
  ///
  /// In zh, this message translates to:
  /// **'将当前漫画阅读设置保存为全局默认'**
  String get saveCurrentComicSettingsAsGlobal;

  /// No description provided for @savedAsGlobalDefaultComicSettings.
  ///
  /// In zh, this message translates to:
  /// **'已保存为全局默认漫画阅读设置'**
  String get savedAsGlobalDefaultComicSettings;

  /// No description provided for @zoomOut3.
  ///
  /// In zh, this message translates to:
  /// **'缩小 (-)'**
  String get zoomOut3;

  /// No description provided for @zoomIn3.
  ///
  /// In zh, this message translates to:
  /// **'放大 (+)'**
  String get zoomIn3;

  /// No description provided for @focusCanvasEsc.
  ///
  /// In zh, this message translates to:
  /// **'专注无栏画布 (Esc)'**
  String get focusCanvasEsc;

  /// No description provided for @pinUnpinChapters.
  ///
  /// In zh, this message translates to:
  /// **'固定/取消固定章节栏'**
  String get pinUnpinChapters;

  /// No description provided for @readingOverview.
  ///
  /// In zh, this message translates to:
  /// **'阅读统计'**
  String get readingOverview;

  /// No description provided for @pinUnpinStats.
  ///
  /// In zh, this message translates to:
  /// **'固定/取消固定统计栏'**
  String get pinUnpinStats;

  /// No description provided for @nextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一话'**
  String get nextChapter;

  /// No description provided for @nextVolume.
  ///
  /// In zh, this message translates to:
  /// **'下一卷'**
  String get nextVolume;

  /// No description provided for @endOfChapter.
  ///
  /// In zh, this message translates to:
  /// **'本章已读完'**
  String get endOfChapter;

  /// No description provided for @readNext.
  ///
  /// In zh, this message translates to:
  /// **'立即前往'**
  String get readNext;

  /// No description provided for @clearRecentlyRead.
  ///
  /// In zh, this message translates to:
  /// **'清空最近阅读记录'**
  String get clearRecentlyRead;

  /// No description provided for @thisClearsTheRecentlyReadList.
  ///
  /// In zh, this message translates to:
  /// **'将清空「最近阅读」列表及对应阅读进度记录，但不会删除任何本地媒体文件。确定继续吗？'**
  String get thisClearsTheRecentlyReadList;

  /// No description provided for @clear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get clear;

  /// No description provided for @clearHistory.
  ///
  /// In zh, this message translates to:
  /// **'清空记录'**
  String get clearHistory;

  /// No description provided for @removeFromRecent.
  ///
  /// In zh, this message translates to:
  /// **'从最近阅读移除'**
  String get removeFromRecent;

  /// No description provided for @allVideosAlreadyHaveMetadata.
  ///
  /// In zh, this message translates to:
  /// **'所有视频均已具备完整元数据，无需重复刮削'**
  String get allVideosAlreadyHaveMetadata;

  /// No description provided for @videoScrapingComplete.
  ///
  /// In zh, this message translates to:
  /// **'视频海报墙刮削完成'**
  String get videoScrapingComplete;

  /// No description provided for @ratingHighToLow.
  ///
  /// In zh, this message translates to:
  /// **'评分从高到低'**
  String get ratingHighToLow;

  /// No description provided for @releaseYear.
  ///
  /// In zh, this message translates to:
  /// **'上映年份'**
  String get releaseYear;

  /// No description provided for @scrapeWall.
  ///
  /// In zh, this message translates to:
  /// **'刮削海报墙'**
  String get scrapeWall;

  /// No description provided for @scrapeUnmatchedVideos.
  ///
  /// In zh, this message translates to:
  /// **'一键刮削未匹配视频'**
  String get scrapeUnmatchedVideos;

  /// No description provided for @reScrapeAllVideos.
  ///
  /// In zh, this message translates to:
  /// **'重新刮削全部视频'**
  String get reScrapeAllVideos;

  /// No description provided for @all.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get all;

  /// No description provided for @unscraped.
  ///
  /// In zh, this message translates to:
  /// **'未刮削'**
  String get unscraped;

  /// No description provided for @movies.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get movies;

  /// No description provided for @series.
  ///
  /// In zh, this message translates to:
  /// **'剧集 / 番剧'**
  String get series;

  /// No description provided for @scrapeMatch.
  ///
  /// In zh, this message translates to:
  /// **'刮削 / 匹配'**
  String get scrapeMatch;

  /// No description provided for @noSynopsisYetClickScrapeMatch.
  ///
  /// In zh, this message translates to:
  /// **'暂无剧情简介，可点击下方「刮削 / 重新匹配」自动从 TMDB 或 Bangumi 拉取海报、评分与简介。'**
  String get noSynopsisYetClickScrapeMatch;

  /// No description provided for @playEp1.
  ///
  /// In zh, this message translates to:
  /// **'播放第 1 集'**
  String get playEp1;

  /// No description provided for @playNow.
  ///
  /// In zh, this message translates to:
  /// **'立即播放'**
  String get playNow;

  /// No description provided for @scrapeMatch2.
  ///
  /// In zh, this message translates to:
  /// **'刮削 / 重新匹配'**
  String get scrapeMatch2;

  /// No description provided for @videoScraperPosterWall.
  ///
  /// In zh, this message translates to:
  /// **'视频刮削与海报墙 (TMDB + Bangumi)'**
  String get videoScraperPosterWall;

  /// No description provided for @defaultScraperSource.
  ///
  /// In zh, this message translates to:
  /// **'默认刮削数据源'**
  String get defaultScraperSource;

  /// No description provided for @autoTriesTmdbFirstAndFalls.
  ///
  /// In zh, this message translates to:
  /// **'自动模式优先查 TMDB，未命中或未填密钥时自动回退 Bangumi'**
  String get autoTriesTmdbFirstAndFalls;

  /// No description provided for @autoTmdbBangumi.
  ///
  /// In zh, this message translates to:
  /// **'自动 (TMDB + Bangumi)'**
  String get autoTmdbBangumi;

  /// No description provided for @tmdbApiKeyOrReadAccess.
  ///
  /// In zh, this message translates to:
  /// **'TMDB API 密钥 / Read Access Token（两者自动兼容）'**
  String get tmdbApiKeyOrReadAccess;

  /// No description provided for @pasteEitherYour32CharApi.
  ///
  /// In zh, this message translates to:
  /// **'可直接粘贴 32 位 API Key 或 eyJ... 开头的读访问令牌；本机经 Windows DPAPI 加密存储，且不会随备份包导出。'**
  String get pasteEitherYour32CharApi;

  /// No description provided for @pasteTmdbApiKeyOrRead.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 TMDB API Key 或 Read Access Token...'**
  String get pasteTmdbApiKeyOrRead;

  /// No description provided for @optionalTmdbApiProxyMirrorUrl.
  ///
  /// In zh, this message translates to:
  /// **'TMDB API 代理/镜像地址（选填，留空使用官方地址）'**
  String get optionalTmdbApiProxyMirrorUrl;

  /// No description provided for @optionalHttpProxyEGHttp.
  ///
  /// In zh, this message translates to:
  /// **'HTTP 代理（选填，供 TMDB / 海报下载走本地代理，如 http://127.0.0.1:7890）'**
  String get optionalHttpProxyEGHttp;

  /// No description provided for @tmdbConnectionSucceeded.
  ///
  /// In zh, this message translates to:
  /// **'TMDB 连接成功，可正常刮削海报与简介'**
  String get tmdbConnectionSucceeded;

  /// No description provided for @testTmdbConnection.
  ///
  /// In zh, this message translates to:
  /// **'测试 TMDB 连接'**
  String get testTmdbConnection;

  /// No description provided for @exportNfoPosterJpgToVideo.
  ///
  /// In zh, this message translates to:
  /// **'同时导出 .nfo 与 poster.jpg 到视频目录'**
  String get exportNfoPosterJpgToVideo;

  /// No description provided for @whenOffOriginalFoldersRemainUntouched.
  ///
  /// In zh, this message translates to:
  /// **'关闭时仅保存内部缓存，不触碰原文件夹；开启后在刮削时补充写入侧车文件，已存在的同名文件将自动跳过绝不覆盖'**
  String get whenOffOriginalFoldersRemainUntouched;

  /// No description provided for @dataStorageLocation.
  ///
  /// In zh, this message translates to:
  /// **'数据存储位置'**
  String get dataStorageLocation;

  /// No description provided for @select.
  ///
  /// In zh, this message translates to:
  /// **'选择此文件夹'**
  String get select;

  /// No description provided for @dataMigratedRestartMedianookToApply.
  ///
  /// In zh, this message translates to:
  /// **'数据已迁移至新位置，重启 MediaNook 后生效。'**
  String get dataMigratedRestartMedianookToApply;

  /// No description provided for @migrating.
  ///
  /// In zh, this message translates to:
  /// **'迁移中...'**
  String get migrating;

  /// No description provided for @changeFolder.
  ///
  /// In zh, this message translates to:
  /// **'更改位置...'**
  String get changeFolder;

  /// No description provided for @resetToDefaultFolderRestartMedianook.
  ///
  /// In zh, this message translates to:
  /// **'已恢复默认数据位置，重启 MediaNook 后生效。'**
  String get resetToDefaultFolderRestartMedianook;

  /// No description provided for @resetDefault.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get resetDefault;

  /// No description provided for @used.
  ///
  /// In zh, this message translates to:
  /// **'当前占用'**
  String get used;

  /// No description provided for @playVideo.
  ///
  /// In zh, this message translates to:
  /// **'播放视频'**
  String get playVideo;

  /// No description provided for @uiOpen2.
  ///
  /// In zh, this message translates to:
  /// **'打开阅读'**
  String get uiOpen2;

  /// No description provided for @scrapeMatchMetadata.
  ///
  /// In zh, this message translates to:
  /// **'刮削 / 匹配海报与简介...'**
  String get scrapeMatchMetadata;

  /// No description provided for @changeCoverImage.
  ///
  /// In zh, this message translates to:
  /// **'修改预览图片...'**
  String get changeCoverImage;

  /// No description provided for @viewMetadata.
  ///
  /// In zh, this message translates to:
  /// **'查看元数据详情'**
  String get viewMetadata;

  /// No description provided for @revealInExplorer.
  ///
  /// In zh, this message translates to:
  /// **'在文件夹中定位'**
  String get revealInExplorer;

  /// No description provided for @openCollection.
  ///
  /// In zh, this message translates to:
  /// **'打开合集'**
  String get openCollection;

  /// No description provided for @coverUpdated.
  ///
  /// In zh, this message translates to:
  /// **'预览图片已更新'**
  String get coverUpdated;

  /// No description provided for @failedToUpdateCover.
  ///
  /// In zh, this message translates to:
  /// **'更新预览图片失败'**
  String get failedToUpdateCover;

  /// No description provided for @metadataDetails.
  ///
  /// In zh, this message translates to:
  /// **'元数据详情'**
  String get metadataDetails;

  /// No description provided for @unableToLoadMetadata.
  ///
  /// In zh, this message translates to:
  /// **'无法读取元数据'**
  String get unableToLoadMetadata;

  /// No description provided for @changeCover.
  ///
  /// In zh, this message translates to:
  /// **'修改预览图'**
  String get changeCover;

  /// No description provided for @author.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get author;

  /// No description provided for @publisher.
  ///
  /// In zh, this message translates to:
  /// **'出版商'**
  String get publisher;

  /// No description provided for @date.
  ///
  /// In zh, this message translates to:
  /// **'出版日期'**
  String get date;

  /// No description provided for @year.
  ///
  /// In zh, this message translates to:
  /// **'年份'**
  String get year;

  /// No description provided for @rating.
  ///
  /// In zh, this message translates to:
  /// **'评分'**
  String get rating;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @subjects.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get subjects;

  /// No description provided for @format.
  ///
  /// In zh, this message translates to:
  /// **'格式'**
  String get format;

  /// No description provided for @size2.
  ///
  /// In zh, this message translates to:
  /// **'文件大小'**
  String get size2;

  /// No description provided for @modified.
  ///
  /// In zh, this message translates to:
  /// **'修改时间'**
  String get modified;

  /// No description provided for @location.
  ///
  /// In zh, this message translates to:
  /// **'文件路径'**
  String get location;

  /// No description provided for @summary.
  ///
  /// In zh, this message translates to:
  /// **'简介'**
  String get summary;

  /// No description provided for @singleComic.
  ///
  /// In zh, this message translates to:
  /// **'单卷漫画'**
  String get singleComic;

  /// No description provided for @multiChapterComic.
  ///
  /// In zh, this message translates to:
  /// **'多话漫画合集'**
  String get multiChapterComic;

  /// No description provided for @singleVideo.
  ///
  /// In zh, this message translates to:
  /// **'独立视频'**
  String get singleVideo;

  /// No description provided for @videoRelatedWorks.
  ///
  /// In zh, this message translates to:
  /// **'系列作品'**
  String get videoRelatedWorks;

  /// No description provided for @videoMainWork.
  ///
  /// In zh, this message translates to:
  /// **'正篇'**
  String get videoMainWork;

  /// No description provided for @videoSpinoffWork.
  ///
  /// In zh, this message translates to:
  /// **'外传'**
  String get videoSpinoffWork;

  /// No description provided for @videoMovieWork.
  ///
  /// In zh, this message translates to:
  /// **'剧场版'**
  String get videoMovieWork;

  /// No description provided for @videoSeries.
  ///
  /// In zh, this message translates to:
  /// **'视频剧集合集'**
  String get videoSeries;

  /// No description provided for @clickToJumpToPage.
  ///
  /// In zh, this message translates to:
  /// **'点击输入页码跳转'**
  String get clickToJumpToPage;

  /// No description provided for @jumpToPage.
  ///
  /// In zh, this message translates to:
  /// **'跳转到指定页'**
  String get jumpToPage;

  /// No description provided for @go.
  ///
  /// In zh, this message translates to:
  /// **'跳转'**
  String get go;

  /// No description provided for @backgroundCustomThemes.
  ///
  /// In zh, this message translates to:
  /// **'背景与自定义主题'**
  String get backgroundCustomThemes;

  /// No description provided for @aaPreview.
  ///
  /// In zh, this message translates to:
  /// **'Aa 阅读预览'**
  String get aaPreview;

  /// No description provided for @presets.
  ///
  /// In zh, this message translates to:
  /// **'预设主题'**
  String get presets;

  /// No description provided for @eyeGreen.
  ///
  /// In zh, this message translates to:
  /// **'护眼豆沙绿'**
  String get eyeGreen;

  /// No description provided for @savedCustomThemes.
  ///
  /// In zh, this message translates to:
  /// **'我保存的主题'**
  String get savedCustomThemes;

  /// No description provided for @background.
  ///
  /// In zh, this message translates to:
  /// **'调配背景色'**
  String get background;

  /// No description provided for @textColor.
  ///
  /// In zh, this message translates to:
  /// **'调配文字色'**
  String get textColor;

  /// No description provided for @autoText.
  ///
  /// In zh, this message translates to:
  /// **'恢复自动字色'**
  String get autoText;

  /// No description provided for @newThemeName.
  ///
  /// In zh, this message translates to:
  /// **'输入新主题名（如：午后暖茶）'**
  String get newThemeName;

  /// No description provided for @saveTheme.
  ///
  /// In zh, this message translates to:
  /// **'保存新主题'**
  String get saveTheme;

  /// No description provided for @exitFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏'**
  String get exitFullscreen;

  /// No description provided for @fullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏显示'**
  String get fullscreen;

  /// No description provided for @exitFocusEsc.
  ///
  /// In zh, this message translates to:
  /// **'退出专注 (Esc)'**
  String get exitFocusEsc;

  /// No description provided for @backToLibrary.
  ///
  /// In zh, this message translates to:
  /// **'返回书库主页'**
  String get backToLibrary;

  /// No description provided for @closeTab.
  ///
  /// In zh, this message translates to:
  /// **'关闭此标签页'**
  String get closeTab;

  /// No description provided for @readTime.
  ///
  /// In zh, this message translates to:
  /// **'已读时长'**
  String get readTime;

  /// No description provided for @progress.
  ///
  /// In zh, this message translates to:
  /// **'阅读进度'**
  String get progress;

  /// No description provided for @speed.
  ///
  /// In zh, this message translates to:
  /// **'阅读速度'**
  String get speed;

  /// No description provided for @bookmarks.
  ///
  /// In zh, this message translates to:
  /// **'累计书签'**
  String get bookmarks;

  /// No description provided for @deleteBookmark.
  ///
  /// In zh, this message translates to:
  /// **'删除书签'**
  String get deleteBookmark;

  /// No description provided for @ui1Min2.
  ///
  /// In zh, this message translates to:
  /// **'< 1 分钟'**
  String get ui1Min2;

  /// No description provided for @scrapeMatchVideoMetadata.
  ///
  /// In zh, this message translates to:
  /// **'刮削与匹配影视元数据'**
  String get scrapeMatchVideoMetadata;

  /// No description provided for @exportNfoPoster.
  ///
  /// In zh, this message translates to:
  /// **'同时导出 .nfo & 海报'**
  String get exportNfoPoster;

  /// No description provided for @movieAnimeTitle.
  ///
  /// In zh, this message translates to:
  /// **'输入片名 / 番剧名...'**
  String get movieAnimeTitle;

  /// No description provided for @autoDual.
  ///
  /// In zh, this message translates to:
  /// **'自动 (双源)'**
  String get autoDual;

  /// No description provided for @search2.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get search2;

  /// No description provided for @tipTmdbApiKeyNotSet.
  ///
  /// In zh, this message translates to:
  /// **'提示：尚未在「设置 → 视频刮削与海报墙」填写 TMDB API Key，当前自动模式将使用 Bangumi 搜索。'**
  String get tipTmdbApiKeyNotSet;

  /// No description provided for @downloadingPosterSavingMetadata.
  ///
  /// In zh, this message translates to:
  /// **'正在下载高清海报并写入元数据...'**
  String get downloadingPosterSavingMetadata;

  /// No description provided for @noMatchesFoundTryAShorter.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配结果，可尝试简化片名或切换数据源'**
  String get noMatchesFoundTryAShorter;

  /// No description provided for @apply.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get apply;

  /// No description provided for @pdfPageNumber.
  ///
  /// In zh, this message translates to:
  /// **'第 {page} 页'**
  String pdfPageNumber(int page);

  /// No description provided for @pdfPageOfTotal.
  ///
  /// In zh, this message translates to:
  /// **'P.{page} / {total}'**
  String pdfPageOfTotal(int page, int total);

  /// No description provided for @pdfSpeedPagesPerHour.
  ///
  /// In zh, this message translates to:
  /// **'约 {speed} 页 / 小时'**
  String pdfSpeedPagesPerHour(int speed);

  /// No description provided for @bookmarksCountShort.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条'**
  String bookmarksCountShort(int count);

  /// No description provided for @pdfBookmarkMeta.
  ///
  /// In zh, this message translates to:
  /// **'{page} 页 · {time}'**
  String pdfBookmarkMeta(int page, String time);

  /// No description provided for @txtEncodingDetected.
  ///
  /// In zh, this message translates to:
  /// **'文本编码（识别：{encoding}）'**
  String txtEncodingDetected(String encoding);

  /// No description provided for @reflowSpeedCharsPerMin.
  ///
  /// In zh, this message translates to:
  /// **'约 {speed} 字 / 分钟'**
  String reflowSpeedCharsPerMin(int speed);

  /// No description provided for @reflowBookmarkChapterPage.
  ///
  /// In zh, this message translates to:
  /// **'第 {chapter} 章 · 第 {page} 页'**
  String reflowBookmarkChapterPage(int chapter, int page);

  /// No description provided for @reflowBookmarkChapter.
  ///
  /// In zh, this message translates to:
  /// **'第 {chapter} 章'**
  String reflowBookmarkChapter(int chapter);

  /// No description provided for @reflowTotalCharsWan.
  ///
  /// In zh, this message translates to:
  /// **'约 {wan} 万字'**
  String reflowTotalCharsWan(String wan, int total);

  /// No description provided for @reflowReadChars.
  ///
  /// In zh, this message translates to:
  /// **'{count} 字'**
  String reflowReadChars(int count);

  /// No description provided for @reflowEstRemainingMin.
  ///
  /// In zh, this message translates to:
  /// **'约 {minutes} 分钟'**
  String reflowEstRemainingMin(int minutes);

  /// No description provided for @searchMatchesFound.
  ///
  /// In zh, this message translates to:
  /// **'找到 {count} 处匹配'**
  String searchMatchesFound(int count);

  /// No description provided for @chapterIndexLabel.
  ///
  /// In zh, this message translates to:
  /// **'第 {chapter} 章'**
  String chapterIndexLabel(int chapter);

  /// No description provided for @comicChapterFooterStatus.
  ///
  /// In zh, this message translates to:
  /// **'本话第 {page} / {total} 页 · 共 {chapters} 话'**
  String comicChapterFooterStatus(int page, int total, int chapters);

  /// No description provided for @comicChaptersShort.
  ///
  /// In zh, this message translates to:
  /// **'{count} 话'**
  String comicChaptersShort(int count);

  /// No description provided for @videoScrapeCancelledSummary.
  ///
  /// In zh, this message translates to:
  /// **'已取消刮削（已完成 {total} 部：成功 {succeeded} 部，未匹配 {failed} 部）'**
  String videoScrapeCancelledSummary(int total, int succeeded, int failed);

  /// No description provided for @videoScrapeCompletedSummary.
  ///
  /// In zh, this message translates to:
  /// **'共处理 {total} 部：成功 {succeeded} 部，未匹配 {failed} 部'**
  String videoScrapeCompletedSummary(int total, int succeeded, int failed);

  /// No description provided for @videoScrapingButtonLabel.
  ///
  /// In zh, this message translates to:
  /// **'刮削中 ({processed}/{total})'**
  String videoScrapingButtonLabel(int processed, int total);

  /// No description provided for @videoScrapingBannerTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在刮削 ({current}/{total})：{title}'**
  String videoScrapingBannerTitle(int current, int total, String title);

  /// No description provided for @videoScrapingBannerStats.
  ///
  /// In zh, this message translates to:
  /// **'成功 {succeeded} · 跳过 {failed}'**
  String videoScrapingBannerStats(int succeeded, int failed);

  /// No description provided for @videoEpisodeListHeader.
  ///
  /// In zh, this message translates to:
  /// **'分集列表（共 {count} 集）'**
  String videoEpisodeListHeader(int count);

  /// No description provided for @videoEpisodeCountChip.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 集'**
  String videoEpisodeCountChip(int count);

  /// No description provided for @customCoverSavedMsg.
  ///
  /// In zh, this message translates to:
  /// **'已为《{title}》保存自定义封面（后续重新扫描会自动保留）。'**
  String customCoverSavedMsg(String title);

  /// No description provided for @pageJumpRangeError.
  ///
  /// In zh, this message translates to:
  /// **'请输入 1 到 {total} 之间的页码'**
  String pageJumpRangeError(int total);

  /// No description provided for @pageJumpRangeHint.
  ///
  /// In zh, this message translates to:
  /// **'范围：1 ~ {total}'**
  String pageJumpRangeHint(int total);

  /// No description provided for @customThemeDefaultName.
  ///
  /// In zh, this message translates to:
  /// **'主题 {hex}'**
  String customThemeDefaultName(String hex);

  /// No description provided for @durationMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String durationMinutes(int minutes);

  /// No description provided for @durationHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时'**
  String durationHours(int hours);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {minutes} 分钟'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @timestampToday.
  ///
  /// In zh, this message translates to:
  /// **'今天 {time}'**
  String timestampToday(String time);

  /// No description provided for @timestampYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天 {time}'**
  String timestampYesterday(String time);

  /// No description provided for @timestampTwoDaysAgo.
  ///
  /// In zh, this message translates to:
  /// **'前天 {time}'**
  String timestampTwoDaysAgo(String time);

  /// No description provided for @readerAutoLabel.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get readerAutoLabel;

  /// No description provided for @backupExportBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出备份...'**
  String get backupExportBtn;

  /// No description provided for @backupImportBtn.
  ///
  /// In zh, this message translates to:
  /// **'从备份恢复...'**
  String get backupImportBtn;

  /// No description provided for @backupSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据备份与恢复'**
  String get backupSectionTitle;

  /// No description provided for @backupSectionSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'将数据库、封面缓存、阅读进度、书签、合集与设置打包导出为 ZIP（自动剔除 API 密钥等敏感凭据）'**
  String get backupSectionSubtitle;

  /// No description provided for @backupExportSuccess.
  ///
  /// In zh, this message translates to:
  /// **'备份已导出至：{path}'**
  String backupExportSuccess(String path);

  /// No description provided for @backupImportConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认从备份恢复'**
  String get backupImportConfirmTitle;

  /// No description provided for @backupImportConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'恢复备份将在下次重启 MediaNook 时安全替换数据库与封面缓存（替换前保留回滚副本，且不会改动本地媒体文件）。确定继续吗？'**
  String get backupImportConfirmBody;

  /// No description provided for @backupImportSuccess.
  ///
  /// In zh, this message translates to:
  /// **'备份已就绪，请重启 MediaNook 完成恢复。'**
  String get backupImportSuccess;

  /// No description provided for @coverCacheLimitTitle.
  ///
  /// In zh, this message translates to:
  /// **'封面缓存容量上限'**
  String get coverCacheLimitTitle;

  /// No description provided for @coverCacheLimitSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'超过上限后按最久未使用顺序自动清理多余缓存'**
  String get coverCacheLimitSubtitle;

  /// No description provided for @coverCacheUnlimited.
  ///
  /// In zh, this message translates to:
  /// **'不限制'**
  String get coverCacheUnlimited;

  /// No description provided for @cleanOrphanCoversBtn.
  ///
  /// In zh, this message translates to:
  /// **'清理残留缓存'**
  String get cleanOrphanCoversBtn;

  /// No description provided for @cleanOrphanCoversResult.
  ///
  /// In zh, this message translates to:
  /// **'已清理 {count} 个残留封面，释放 {size}'**
  String cleanOrphanCoversResult(int count, String size);

  /// No description provided for @cleanOrphanCoversNone.
  ///
  /// In zh, this message translates to:
  /// **'未发现多余的残留封面缓存'**
  String get cleanOrphanCoversNone;

  /// No description provided for @dropSourceDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加拖拽的文件夹为媒体源'**
  String get dropSourceDialogTitle;

  /// No description provided for @dropSourceFolderHint.
  ///
  /// In zh, this message translates to:
  /// **'检测到拖入文件夹，请选择该目录对应的媒体类型：'**
  String get dropSourceFolderHint;

  /// No description provided for @dropSourceUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'未检测到可导入的文件夹或受支持的媒体文件'**
  String get dropSourceUnsupported;

  /// No description provided for @autoScrollLabel.
  ///
  /// In zh, this message translates to:
  /// **'自动滚屏'**
  String get autoScrollLabel;

  /// No description provided for @autoScrollTooltip.
  ///
  /// In zh, this message translates to:
  /// **'开启/暂停自动平滑滚屏 (A)'**
  String get autoScrollTooltip;

  /// No description provided for @autoScrollSpeedTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动滚屏速度'**
  String get autoScrollSpeedTitle;

  /// No description provided for @autoScrollSlow.
  ///
  /// In zh, this message translates to:
  /// **'慢速'**
  String get autoScrollSlow;

  /// No description provided for @autoScrollMedium.
  ///
  /// In zh, this message translates to:
  /// **'适中'**
  String get autoScrollMedium;

  /// No description provided for @autoScrollFast.
  ///
  /// In zh, this message translates to:
  /// **'较快'**
  String get autoScrollFast;

  /// No description provided for @autoScrollTurbo.
  ///
  /// In zh, this message translates to:
  /// **'极快'**
  String get autoScrollTurbo;

  /// No description provided for @comicNudgeSpreadLabel.
  ///
  /// In zh, this message translates to:
  /// **'微调配对'**
  String get comicNudgeSpreadLabel;

  /// No description provided for @comicNudgeSpreadTooltip.
  ///
  /// In zh, this message translates to:
  /// **'单步偏移双页配对以对齐跨页 (O)'**
  String get comicNudgeSpreadTooltip;

  /// No description provided for @comicNudgeSpreadToast.
  ///
  /// In zh, this message translates to:
  /// **'已切换双页配对偏移'**
  String get comicNudgeSpreadToast;

  /// No description provided for @comicResumeProgress.
  ///
  /// In zh, this message translates to:
  /// **'已读 {pct}%'**
  String comicResumeProgress(int pct);

  /// No description provided for @comicCurrentChapterBadge.
  ///
  /// In zh, this message translates to:
  /// **'上次读到'**
  String get comicCurrentChapterBadge;

  /// No description provided for @collectionItemsCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 项'**
  String collectionItemsCount(int count);

  /// No description provided for @addMoreItems.
  ///
  /// In zh, this message translates to:
  /// **'添加作品'**
  String get addMoreItems;

  /// No description provided for @noAvailableItemsToAdd.
  ///
  /// In zh, this message translates to:
  /// **'暂无可添加的独立作品'**
  String get noAvailableItemsToAdd;

  /// No description provided for @selectionCountItems.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 项'**
  String selectionCountItems(int count);

  /// No description provided for @videoSeasonTab.
  ///
  /// In zh, this message translates to:
  /// **'第 {season} 季'**
  String videoSeasonTab(int season);

  /// No description provided for @videoSpecialsTab.
  ///
  /// In zh, this message translates to:
  /// **'特别篇 / OVA'**
  String get videoSpecialsTab;

  /// No description provided for @videoAllEpisodesTab.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get videoAllEpisodesTab;

  /// No description provided for @videoMediaInfoTitle.
  ///
  /// In zh, this message translates to:
  /// **'媒体文件信息'**
  String get videoMediaInfoTitle;

  /// No description provided for @videoFilePathLabel.
  ///
  /// In zh, this message translates to:
  /// **'相对路径'**
  String get videoFilePathLabel;

  /// No description provided for @videoFileSizeLabel.
  ///
  /// In zh, this message translates to:
  /// **'文件大小'**
  String get videoFileSizeLabel;

  /// No description provided for @videoFormatLabel.
  ///
  /// In zh, this message translates to:
  /// **'媒体标签'**
  String get videoFormatLabel;

  /// No description provided for @videoMoreMoviesTitle.
  ///
  /// In zh, this message translates to:
  /// **'同库其他影视'**
  String get videoMoreMoviesTitle;

  /// No description provided for @videoSynopsisTitle.
  ///
  /// In zh, this message translates to:
  /// **'剧情简介'**
  String get videoSynopsisTitle;

  /// No description provided for @videoLayoutCardsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'图文剧照卡片视图'**
  String get videoLayoutCardsTooltip;

  /// No description provided for @videoLayoutCompactTooltip.
  ///
  /// In zh, this message translates to:
  /// **'紧凑选集矩阵视图'**
  String get videoLayoutCompactTooltip;

  /// No description provided for @videoSeasonsEpisodesChip.
  ///
  /// In zh, this message translates to:
  /// **'{seasons} 季 · 共 {episodes} 集'**
  String videoSeasonsEpisodesChip(int seasons, int episodes);

  /// No description provided for @editEpisodeAction.
  ///
  /// In zh, this message translates to:
  /// **'编辑 / 匹配此集'**
  String get editEpisodeAction;

  /// No description provided for @editEpisodeDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑与匹配单集'**
  String get editEpisodeDialogTitle;

  /// No description provided for @episodeSeasonLabel.
  ///
  /// In zh, this message translates to:
  /// **'所属季'**
  String get episodeSeasonLabel;

  /// No description provided for @episodeNumberLabel.
  ///
  /// In zh, this message translates to:
  /// **'集号'**
  String get episodeNumberLabel;

  /// No description provided for @episodeTitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'单集标题'**
  String get episodeTitleLabel;

  /// No description provided for @episodeSummaryLabel.
  ///
  /// In zh, this message translates to:
  /// **'单集简介'**
  String get episodeSummaryLabel;

  /// No description provided for @episodeOnlineMatchHeader.
  ///
  /// In zh, this message translates to:
  /// **'从 TMDB / Bangumi 在线匹配'**
  String get episodeOnlineMatchHeader;

  /// No description provided for @episodeSearchSeriesPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入剧名关键词...'**
  String get episodeSearchSeriesPlaceholder;

  /// No description provided for @episodeFetchListBtn.
  ///
  /// In zh, this message translates to:
  /// **'拉取分集'**
  String get episodeFetchListBtn;

  /// No description provided for @episodeApplySingleBtn.
  ///
  /// In zh, this message translates to:
  /// **'套用此集'**
  String get episodeApplySingleBtn;

  /// No description provided for @episodeApplyWholeSeasonBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键套用到当前季 ({count} 集)'**
  String episodeApplyWholeSeasonBtn(int count);

  /// No description provided for @episodeAppliedToast.
  ///
  /// In zh, this message translates to:
  /// **'已更新单集元数据'**
  String get episodeAppliedToast;

  /// No description provided for @episodeBatchAppliedToast.
  ///
  /// In zh, this message translates to:
  /// **'已为当前季更新 {count} 集元数据'**
  String episodeBatchAppliedToast(int count);

  /// No description provided for @episodeNoRemoteList.
  ///
  /// In zh, this message translates to:
  /// **'未拉取到该季分集，请尝试更换剧名、数据源或季号'**
  String get episodeNoRemoteList;

  /// No description provided for @homeContinueSection.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get homeContinueSection;

  /// No description provided for @homeContinueResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get homeContinueResume;

  /// No description provided for @homeContinueOnlineUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'上次打开的章节或其来源已不可用。'**
  String get homeContinueOnlineUnavailable;

  /// No description provided for @homeRecentBooks.
  ///
  /// In zh, this message translates to:
  /// **'最近图书'**
  String get homeRecentBooks;

  /// No description provided for @homeRecentComics.
  ///
  /// In zh, this message translates to:
  /// **'最近漫画'**
  String get homeRecentComics;

  /// No description provided for @homeRecentVideos.
  ///
  /// In zh, this message translates to:
  /// **'最近视频'**
  String get homeRecentVideos;

  /// No description provided for @sidebarCollectionsHeader.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get sidebarCollectionsHeader;

  /// No description provided for @cpExcerpts.
  ///
  /// In zh, this message translates to:
  /// **'书签与摘录'**
  String get cpExcerpts;

  /// No description provided for @commandPalettePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索标题、作者、简介、摘录、合集或快捷操作…'**
  String get commandPalettePlaceholder;

  /// No description provided for @cpExcerptUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'找不到这条摘录对应的作品或章节。'**
  String get cpExcerptUnavailable;

  /// No description provided for @commandPaletteItemsGroup.
  ///
  /// In zh, this message translates to:
  /// **'媒体库作品'**
  String get commandPaletteItemsGroup;

  /// No description provided for @commandPaletteCollectionsGroup.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get commandPaletteCollectionsGroup;

  /// No description provided for @commandPaletteActionsGroup.
  ///
  /// In zh, this message translates to:
  /// **'快捷操作'**
  String get commandPaletteActionsGroup;

  /// No description provided for @commandPaletteActionScan.
  ///
  /// In zh, this message translates to:
  /// **'增量扫描全部媒体源'**
  String get commandPaletteActionScan;

  /// No description provided for @commandPaletteActionToggleTheme.
  ///
  /// In zh, this message translates to:
  /// **'切换深色 / 浅色外观'**
  String get commandPaletteActionToggleTheme;

  /// No description provided for @commandPaletteActionGoSources.
  ///
  /// In zh, this message translates to:
  /// **'管理媒体源'**
  String get commandPaletteActionGoSources;

  /// No description provided for @commandPaletteActionGoSettings.
  ///
  /// In zh, this message translates to:
  /// **'打开应用设置'**
  String get commandPaletteActionGoSettings;

  /// No description provided for @commandPaletteNoResults.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的作品或命令'**
  String get commandPaletteNoResults;

  /// No description provided for @subTypeEpub.
  ///
  /// In zh, this message translates to:
  /// **'EPUB 电子书'**
  String get subTypeEpub;

  /// No description provided for @subTypeMobi.
  ///
  /// In zh, this message translates to:
  /// **'MOBI 电子书'**
  String get subTypeMobi;

  /// No description provided for @subTypeAzw3.
  ///
  /// In zh, this message translates to:
  /// **'AZW3 电子书'**
  String get subTypeAzw3;

  /// No description provided for @subTypeTxt.
  ///
  /// In zh, this message translates to:
  /// **'TXT 纯文本'**
  String get subTypeTxt;

  /// No description provided for @subTypePdf.
  ///
  /// In zh, this message translates to:
  /// **'PDF 文档'**
  String get subTypePdf;

  /// No description provided for @settingsTabGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用与外观'**
  String get settingsTabGeneral;

  /// No description provided for @settingsTabScraper.
  ///
  /// In zh, this message translates to:
  /// **'影片元数据'**
  String get settingsTabScraper;

  /// No description provided for @settingsTabStorage.
  ///
  /// In zh, this message translates to:
  /// **'存储与同步'**
  String get settingsTabStorage;

  /// No description provided for @settingsTabVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频播放'**
  String get settingsTabVideo;

  /// No description provided for @settingsTabAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频播放'**
  String get settingsTabAudio;

  /// No description provided for @settingsTabOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线来源与网络'**
  String get settingsTabOnline;

  /// No description provided for @settingsVideoExtras.
  ///
  /// In zh, this message translates to:
  /// **'字幕与弹幕'**
  String get settingsVideoExtras;

  /// No description provided for @settingsTabAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsTabAbout;

  /// No description provided for @episodeCustomSeasonOption.
  ///
  /// In zh, this message translates to:
  /// **'+ 自定义季名称…'**
  String get episodeCustomSeasonOption;

  /// No description provided for @episodeCustomSeasonLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义季名称'**
  String get episodeCustomSeasonLabel;

  /// No description provided for @episodeCustomSeasonPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：最终季、剧场版、外传篇…'**
  String get episodeCustomSeasonPlaceholder;

  /// No description provided for @episodeApplySeasonToFolder.
  ///
  /// In zh, this message translates to:
  /// **'同时将同目录的 {count} 集移至该所属季'**
  String episodeApplySeasonToFolder(int count);

  /// No description provided for @episodeChangeCoverBtn.
  ///
  /// In zh, this message translates to:
  /// **'更换剧照'**
  String get episodeChangeCoverBtn;

  /// No description provided for @videoMovieTab.
  ///
  /// In zh, this message translates to:
  /// **'剧场版'**
  String get videoMovieTab;

  /// No description provided for @scanPhaseWalking.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描目录…'**
  String get scanPhaseWalking;

  /// No description provided for @scanPhaseIndexing.
  ///
  /// In zh, this message translates to:
  /// **'正在更新索引…'**
  String get scanPhaseIndexing;

  /// No description provided for @scanPhaseCovers.
  ///
  /// In zh, this message translates to:
  /// **'提取封面 {done} / {total}'**
  String scanPhaseCovers(int done, int total);

  /// No description provided for @scanSkippedDuplicates.
  ///
  /// In zh, this message translates to:
  /// **'跳过 {count} 个跨源重复'**
  String scanSkippedDuplicates(int count);

  /// No description provided for @scanFailedDirsWarning.
  ///
  /// In zh, this message translates to:
  /// **'跳过 {count} 个无法读取的目录：{dirs}'**
  String scanFailedDirsWarning(int count, String dirs);

  /// No description provided for @scanCompleteWithWarnings.
  ///
  /// In zh, this message translates to:
  /// **'扫描完成（含警告）'**
  String get scanCompleteWithWarnings;

  /// No description provided for @scanFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫描失败'**
  String get scanFailedTitle;

  /// No description provided for @scanWarningDetailsTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫描警告与跳过目录'**
  String get scanWarningDetailsTitle;

  /// No description provided for @viewDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看详情'**
  String get viewDetails;

  /// No description provided for @editSource.
  ///
  /// In zh, this message translates to:
  /// **'配置与排除目录'**
  String get editSource;

  /// No description provided for @excludedSubdirsLabel.
  ///
  /// In zh, this message translates to:
  /// **'排除子目录'**
  String get excludedSubdirsLabel;

  /// No description provided for @excludedSubdirsHint.
  ///
  /// In zh, this message translates to:
  /// **'输入目录名（如 花絮、Sample）或相对路径（如 电影/花絮）'**
  String get excludedSubdirsHint;

  /// No description provided for @excludedSubdirsAddBtn.
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get excludedSubdirsAddBtn;

  /// No description provided for @excludedSubdirsPickBtn.
  ///
  /// In zh, this message translates to:
  /// **'选择子目录'**
  String get excludedSubdirsPickBtn;

  /// No description provided for @excludedSubdirsCount.
  ///
  /// In zh, this message translates to:
  /// **'已排除 {count} 项'**
  String excludedSubdirsCount(int count);

  /// No description provided for @excludedSubdirsOutsideRoot.
  ///
  /// In zh, this message translates to:
  /// **'所选文件夹必须位于当前媒体源路径内部'**
  String get excludedSubdirsOutsideRoot;

  /// No description provided for @excludedSubdirsPresetsLabel.
  ///
  /// In zh, this message translates to:
  /// **'常用排除：'**
  String get excludedSubdirsPresetsLabel;

  /// No description provided for @saveAndRescan.
  ///
  /// In zh, this message translates to:
  /// **'保存并重新扫描'**
  String get saveAndRescan;

  /// No description provided for @allAuthors.
  ///
  /// In zh, this message translates to:
  /// **'全部作者'**
  String get allAuthors;

  /// No description provided for @filterByAuthor.
  ///
  /// In zh, this message translates to:
  /// **'按作者筛选'**
  String get filterByAuthor;

  /// No description provided for @clearFilter.
  ///
  /// In zh, this message translates to:
  /// **'清除筛选'**
  String get clearFilter;

  /// No description provided for @scrapeSelectedVideos.
  ///
  /// In zh, this message translates to:
  /// **'刮削所选'**
  String get scrapeSelectedVideos;

  /// No description provided for @readerCopyText.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get readerCopyText;

  /// No description provided for @readerHighlightText.
  ///
  /// In zh, this message translates to:
  /// **'高亮'**
  String get readerHighlightText;

  /// No description provided for @readerRemoveHighlight.
  ///
  /// In zh, this message translates to:
  /// **'取消高亮'**
  String get readerRemoveHighlight;

  /// No description provided for @readerSearchSelected.
  ///
  /// In zh, this message translates to:
  /// **'搜全书'**
  String get readerSearchSelected;

  /// No description provided for @readerBookmarkSelected.
  ///
  /// In zh, this message translates to:
  /// **'摘录书签'**
  String get readerBookmarkSelected;

  /// No description provided for @readerSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get readerSelectAll;

  /// No description provided for @readerCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get readerCopiedToast;

  /// No description provided for @readerHighlightAddedToast.
  ///
  /// In zh, this message translates to:
  /// **'已添加高亮摘录'**
  String get readerHighlightAddedToast;

  /// No description provided for @readerHighlightBadge.
  ///
  /// In zh, this message translates to:
  /// **'高亮'**
  String get readerHighlightBadge;

  /// No description provided for @nfoExportConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认开启 .nfo 与海报导出'**
  String get nfoExportConfirmTitle;

  /// No description provided for @nfoExportConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'开启后，执行视频刮削时会在原视频所在目录生成 .nfo、poster.jpg 与 fanart.jpg 侧车文件（兼容 Kodi / Emby / Jellyfin）。\n\n为保护原有文件，若目录中已存在同名文件将自动跳过，绝不覆盖。确定开启吗？'**
  String get nfoExportConfirmBody;

  /// No description provided for @nfoExportConfirmEnableBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认开启'**
  String get nfoExportConfirmEnableBtn;

  /// No description provided for @editMetadata.
  ///
  /// In zh, this message translates to:
  /// **'编辑元数据'**
  String get editMetadata;

  /// No description provided for @editMetadataTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑作品信息'**
  String get editMetadataTitle;

  /// No description provided for @editMetadataTitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'标题'**
  String get editMetadataTitleLabel;

  /// No description provided for @editMetadataAuthorLabel.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get editMetadataAuthorLabel;

  /// No description provided for @editMetadataAuthorPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入作者名（留空则清除）'**
  String get editMetadataAuthorPlaceholder;

  /// No description provided for @editMetadataSummaryLabel.
  ///
  /// In zh, this message translates to:
  /// **'简介'**
  String get editMetadataSummaryLabel;

  /// No description provided for @editMetadataSummaryPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入作品简介（留空则清除）'**
  String get editMetadataSummaryPlaceholder;

  /// No description provided for @editMetadataPersistHint.
  ///
  /// In zh, this message translates to:
  /// **'手动修改的标题、作者与简介将在重新扫描时自动保留'**
  String get editMetadataPersistHint;

  /// No description provided for @editMetadataResetBtn.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认识别'**
  String get editMetadataResetBtn;

  /// No description provided for @editMetadataSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已保存元数据修改（重扫自动保留）'**
  String get editMetadataSavedToast;

  /// No description provided for @editMetadataResetToast.
  ///
  /// In zh, this message translates to:
  /// **'已清除手动锁定，重新扫描将恢复原始元数据'**
  String get editMetadataResetToast;

  /// No description provided for @removeFromIndex.
  ///
  /// In zh, this message translates to:
  /// **'移出索引'**
  String get removeFromIndex;

  /// No description provided for @removeFromIndexConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'将作品移出索引'**
  String get removeFromIndexConfirmTitle;

  /// No description provided for @removeFromIndexConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'确定将《{title}》单独移出 MediaNook 索引吗？\n\n本地文件不会被删除，同目录的其他作品不受影响；后续重新扫描也不会自动重新收录（可随时在媒体源设置中恢复）。'**
  String removeFromIndexConfirmBody(String title);

  /// No description provided for @removeFromIndexSuccessToast.
  ///
  /// In zh, this message translates to:
  /// **'已将《{title}》移出索引（本地文件已保留）'**
  String removeFromIndexSuccessToast(String title);

  /// No description provided for @excludedItemsLabel.
  ///
  /// In zh, this message translates to:
  /// **'已单独移出索引的作品'**
  String get excludedItemsLabel;

  /// No description provided for @excludedItemsCount.
  ///
  /// In zh, this message translates to:
  /// **'已移出 {count} 部'**
  String excludedItemsCount(int count);

  /// No description provided for @importFilesBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入文件'**
  String get importFilesBtn;

  /// No description provided for @importFilesDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入单个媒体文件'**
  String get importFilesDialogTitle;

  /// No description provided for @importFilesPdfChoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'检测到 PDF 文件，请选择将其归入的媒体库类型：'**
  String get importFilesPdfChoiceHint;

  /// No description provided for @dropFilesDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入拖入的媒体文件'**
  String get dropFilesDialogTitle;

  /// No description provided for @dropFilesHint.
  ///
  /// In zh, this message translates to:
  /// **'检测到拖入的本地媒体文件，确认后立即加入索引：'**
  String get dropFilesHint;

  /// No description provided for @dropMixedDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入拖入的文件夹与文件'**
  String get dropMixedDialogTitle;

  /// No description provided for @importFilesSuccessToast.
  ///
  /// In zh, this message translates to:
  /// **'已导入 {count} 个媒体文件'**
  String importFilesSuccessToast(int count);

  /// No description provided for @importFilesPartialToast.
  ///
  /// In zh, this message translates to:
  /// **'已导入 {imported} 个文件，跳过 {skipped} 个不支持的文件'**
  String importFilesPartialToast(int imported, int skipped);

  /// No description provided for @singleFileSourceBadge.
  ///
  /// In zh, this message translates to:
  /// **'单文件 · {count} 项'**
  String singleFileSourceBadge(int count);

  /// No description provided for @includedFilesLabel.
  ///
  /// In zh, this message translates to:
  /// **'已导入的单文件'**
  String get includedFilesLabel;

  /// No description provided for @addMoreFilesBtn.
  ///
  /// In zh, this message translates to:
  /// **'继续添加文件'**
  String get addMoreFilesBtn;

  /// No description provided for @videoPlaybackErrorTitle.
  ///
  /// In zh, this message translates to:
  /// **'无法播放'**
  String get videoPlaybackErrorTitle;

  /// No description provided for @videoPlaybackErrorFileMissing.
  ///
  /// In zh, this message translates to:
  /// **'找不到视频文件，可能已被移动、重命名，或所在磁盘已断开。'**
  String get videoPlaybackErrorFileMissing;

  /// No description provided for @videoPlaybackErrorFailed.
  ///
  /// In zh, this message translates to:
  /// **'视频无法播放。文件可能已损坏，或当前格式/解码不受支持。{detail}'**
  String videoPlaybackErrorFailed(String detail);

  /// No description provided for @videoPlaybackRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get videoPlaybackRetry;

  /// No description provided for @videoPlaybackOpenExternal.
  ///
  /// In zh, this message translates to:
  /// **'用外部播放器打开'**
  String get videoPlaybackOpenExternal;

  /// No description provided for @navAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频'**
  String get navAudio;

  /// No description provided for @mediaTypeAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频'**
  String get mediaTypeAudio;

  /// No description provided for @totalAudiosCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张 / 首音频'**
  String totalAudiosCount(int count);

  /// No description provided for @tracksCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首 / 集'**
  String tracksCount(int count);

  /// No description provided for @singleAudio.
  ///
  /// In zh, this message translates to:
  /// **'单曲 / 单集音频'**
  String get singleAudio;

  /// No description provided for @audioAlbum.
  ///
  /// In zh, this message translates to:
  /// **'专辑 / 有声书合集'**
  String get audioAlbum;

  /// No description provided for @emptyAudiosTitle.
  ///
  /// In zh, this message translates to:
  /// **'还没有音频资源'**
  String get emptyAudiosTitle;

  /// No description provided for @emptyAudiosSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'前往「媒体源」添加本地音乐或有声书/播客文件夹（支持 MP3、FLAC、M4A、M4B、OGG、OPUS、WAV 等）'**
  String get emptyAudiosSubtitle;

  /// No description provided for @audioPlayNow.
  ///
  /// In zh, this message translates to:
  /// **'立即播放'**
  String get audioPlayNow;

  /// No description provided for @audioPlayNext.
  ///
  /// In zh, this message translates to:
  /// **'下一首播放'**
  String get audioPlayNext;

  /// No description provided for @audioAddToQueue.
  ///
  /// In zh, this message translates to:
  /// **'加入播放队列'**
  String get audioAddToQueue;

  /// No description provided for @audioAddedToQueueToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入播放队列'**
  String get audioAddedToQueueToast;

  /// No description provided for @navOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线发现'**
  String get navOnline;

  /// No description provided for @onlineSourcesBtn.
  ///
  /// In zh, this message translates to:
  /// **'在线源'**
  String get onlineSourcesBtn;

  /// No description provided for @onlineSourcesManageTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线规则源管理'**
  String get onlineSourcesManageTitle;

  /// No description provided for @onlineSourcesManageSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'配置图书、漫画、视频、音频的自定义 JSON 规则与 Legado 兼容书源'**
  String get onlineSourcesManageSubtitle;

  /// No description provided for @commandPaletteActionGoOnline.
  ///
  /// In zh, this message translates to:
  /// **'前往在线发现'**
  String get commandPaletteActionGoOnline;

  /// No description provided for @scrollLeft.
  ///
  /// In zh, this message translates to:
  /// **'向左滚动'**
  String get scrollLeft;

  /// No description provided for @scrollRight.
  ///
  /// In zh, this message translates to:
  /// **'向右滚动'**
  String get scrollRight;

  /// No description provided for @audioNowPlayingTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在播放'**
  String get audioNowPlayingTitle;

  /// No description provided for @audioQueueEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前播放队列为空'**
  String get audioQueueEmpty;

  /// No description provided for @audioLoopAll.
  ///
  /// In zh, this message translates to:
  /// **'列表循环'**
  String get audioLoopAll;

  /// No description provided for @audioLoopOne.
  ///
  /// In zh, this message translates to:
  /// **'单曲循环'**
  String get audioLoopOne;

  /// No description provided for @audioLoopOff.
  ///
  /// In zh, this message translates to:
  /// **'顺序播放'**
  String get audioLoopOff;

  /// No description provided for @audioSleepAfterTrackShort.
  ///
  /// In zh, this message translates to:
  /// **'本曲后停'**
  String get audioSleepAfterTrackShort;

  /// No description provided for @audioSourceOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线音频'**
  String get audioSourceOnline;

  /// No description provided for @audioSourceLocal.
  ///
  /// In zh, this message translates to:
  /// **'本地音频'**
  String get audioSourceLocal;

  /// No description provided for @audioRewind15s.
  ///
  /// In zh, this message translates to:
  /// **'快退 15 秒'**
  String get audioRewind15s;

  /// No description provided for @audioForward30s.
  ///
  /// In zh, this message translates to:
  /// **'快进 30 秒'**
  String get audioForward30s;

  /// No description provided for @audioPreviousTrack.
  ///
  /// In zh, this message translates to:
  /// **'上一首'**
  String get audioPreviousTrack;

  /// No description provided for @audioNextTrack.
  ///
  /// In zh, this message translates to:
  /// **'下一首'**
  String get audioNextTrack;

  /// No description provided for @audioPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get audioPlay;

  /// No description provided for @audioPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get audioPause;

  /// No description provided for @audioSpeedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'倍速（点击切换常用倍速）'**
  String get audioSpeedTooltip;

  /// No description provided for @audioSleepActiveTooltip.
  ///
  /// In zh, this message translates to:
  /// **'定时关闭已开启（点击打开设置）'**
  String get audioSleepActiveTooltip;

  /// No description provided for @audioShuffleOn.
  ///
  /// In zh, this message translates to:
  /// **'随机播放（开）'**
  String get audioShuffleOn;

  /// No description provided for @audioShuffleOff.
  ///
  /// In zh, this message translates to:
  /// **'随机播放（关）'**
  String get audioShuffleOff;

  /// No description provided for @audioShuffle.
  ///
  /// In zh, this message translates to:
  /// **'随机播放'**
  String get audioShuffle;

  /// No description provided for @audioMute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get audioMute;

  /// No description provided for @audioUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get audioUnmute;

  /// No description provided for @audioLyricsAndNowPlaying.
  ///
  /// In zh, this message translates to:
  /// **'歌词与正在播放'**
  String get audioLyricsAndNowPlaying;

  /// No description provided for @audioQueueCount.
  ///
  /// In zh, this message translates to:
  /// **'播放队列 ({count})'**
  String audioQueueCount(int count);

  /// No description provided for @audioStopAndClose.
  ///
  /// In zh, this message translates to:
  /// **'停止并关闭播放条'**
  String get audioStopAndClose;

  /// No description provided for @audioPlaybackSpeed.
  ///
  /// In zh, this message translates to:
  /// **'播放倍速 · {speed}'**
  String audioPlaybackSpeed(String speed);

  /// No description provided for @audioSetDefaultSpeed.
  ///
  /// In zh, this message translates to:
  /// **'设为默认'**
  String get audioSetDefaultSpeed;

  /// No description provided for @audioSleepTimer.
  ///
  /// In zh, this message translates to:
  /// **'定时关闭'**
  String get audioSleepTimer;

  /// No description provided for @audioSleepTimerAfterTrack.
  ///
  /// In zh, this message translates to:
  /// **'定时关闭 · 播完本曲后停止'**
  String get audioSleepTimerAfterTrack;

  /// No description provided for @audioSleepTimerRemaining.
  ///
  /// In zh, this message translates to:
  /// **'定时关闭 · 剩余 {remaining}'**
  String audioSleepTimerRemaining(String remaining);

  /// No description provided for @audioSleepOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get audioSleepOff;

  /// No description provided for @audioSleepMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String audioSleepMinutes(int minutes);

  /// No description provided for @audioSleepAfterCurrentTrack.
  ///
  /// In zh, this message translates to:
  /// **'播完本曲'**
  String get audioSleepAfterCurrentTrack;

  /// No description provided for @audioLyricsTab.
  ///
  /// In zh, this message translates to:
  /// **'歌词'**
  String get audioLyricsTab;

  /// No description provided for @audioLyricsTabWithSource.
  ///
  /// In zh, this message translates to:
  /// **'歌词 ({source})'**
  String audioLyricsTabWithSource(String source);

  /// No description provided for @audioEmbeddedLyrics.
  ///
  /// In zh, this message translates to:
  /// **'内嵌歌词'**
  String get audioEmbeddedLyrics;

  /// No description provided for @audioClearQueue.
  ///
  /// In zh, this message translates to:
  /// **'清空队列'**
  String get audioClearQueue;

  /// No description provided for @audioNoLyricsTitle.
  ///
  /// In zh, this message translates to:
  /// **'未检测到歌词文件或内嵌歌词'**
  String get audioNoLyricsTitle;

  /// No description provided for @audioNoLyricsHint.
  ///
  /// In zh, this message translates to:
  /// **'将同名 .lrc 文件放在音频同目录即可自动同步滚动'**
  String get audioNoLyricsHint;

  /// No description provided for @audioAllTracks.
  ///
  /// In zh, this message translates to:
  /// **'全部曲目'**
  String get audioAllTracks;

  /// No description provided for @audioPlayAll.
  ///
  /// In zh, this message translates to:
  /// **'全部播放'**
  String get audioPlayAll;

  /// No description provided for @audioResumeTrack.
  ///
  /// In zh, this message translates to:
  /// **'继续收听 · 第 {track} 轨 · {time}'**
  String audioResumeTrack(int track, String time);

  /// No description provided for @audioResumeSingle.
  ///
  /// In zh, this message translates to:
  /// **'继续收听 · {time}'**
  String audioResumeSingle(String time);

  /// No description provided for @audioLyricsAndDetail.
  ///
  /// In zh, this message translates to:
  /// **'歌词 / 详情'**
  String get audioLyricsAndDetail;

  /// No description provided for @audioQueueTitle.
  ///
  /// In zh, this message translates to:
  /// **'播放队列'**
  String get audioQueueTitle;

  /// No description provided for @audioAddedTracksToQueue.
  ///
  /// In zh, this message translates to:
  /// **'已将 {count} 首音频加入播放队列'**
  String audioAddedTracksToQueue(int count);

  /// No description provided for @audioInsertedNextToast.
  ///
  /// In zh, this message translates to:
  /// **'已插入「{title}」到下一首'**
  String audioInsertedNextToast(String title);

  /// No description provided for @audioAddedTrackToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入「{title}」'**
  String audioAddedTrackToast(String title);

  /// No description provided for @onlineSectionDiscover.
  ///
  /// In zh, this message translates to:
  /// **'发现与搜索'**
  String get onlineSectionDiscover;

  /// No description provided for @onlineSectionFavorites.
  ///
  /// In zh, this message translates to:
  /// **'在线收藏'**
  String get onlineSectionFavorites;

  /// No description provided for @onlineSectionHistory.
  ///
  /// In zh, this message translates to:
  /// **'最近记录'**
  String get onlineSectionHistory;

  /// No description provided for @onlineFavoriteAdd.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get onlineFavoriteAdd;

  /// No description provided for @onlineFavoriteAdded.
  ///
  /// In zh, this message translates to:
  /// **'已收藏'**
  String get onlineFavoriteAdded;

  /// No description provided for @onlineFavoriteAddedToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入在线收藏'**
  String get onlineFavoriteAddedToast;

  /// No description provided for @onlineFavoriteRemovedToast.
  ///
  /// In zh, this message translates to:
  /// **'已取消收藏'**
  String get onlineFavoriteRemovedToast;

  /// No description provided for @onlineFavoritesEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'还没有在线收藏'**
  String get onlineFavoritesEmptyTitle;

  /// No description provided for @onlineFavoritesEmptySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在任意在线图书、漫画、视频或音频详情页点击「收藏」，即可在此跨类型集中管理与一键直达'**
  String get onlineFavoritesEmptySubtitle;

  /// No description provided for @onlineHistoryEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无在线浏览记录'**
  String get onlineHistoryEmptyTitle;

  /// No description provided for @onlineHistoryEmptySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'阅读在线图书/漫画或播放在线视频/音频后，进度会自动保存于此，随时无缝续看'**
  String get onlineHistoryEmptySubtitle;

  /// No description provided for @onlineHistoryClearAll.
  ///
  /// In zh, this message translates to:
  /// **'清空记录'**
  String get onlineHistoryClearAll;

  /// No description provided for @onlineHistorySelectDeleteBtn.
  ///
  /// In zh, this message translates to:
  /// **'选择删除'**
  String get onlineHistorySelectDeleteBtn;

  /// No description provided for @onlineHistoryDeleteSelectedBtn.
  ///
  /// In zh, this message translates to:
  /// **'删除所选 ({count})'**
  String onlineHistoryDeleteSelectedBtn(int count);

  /// No description provided for @onlineHistoryDeleteSelectedConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除所选在线记录'**
  String get onlineHistoryDeleteSelectedConfirmTitle;

  /// No description provided for @onlineHistoryDeleteSelectedConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'确定删除已选中的 {count} 条在线浏览记录吗？（不影响在线收藏与本地媒体库）'**
  String onlineHistoryDeleteSelectedConfirmBody(int count);

  /// No description provided for @onlineHistoryDeletedSelectedToast.
  ///
  /// In zh, this message translates to:
  /// **'已删除 {count} 条在线记录'**
  String onlineHistoryDeletedSelectedToast(int count);

  /// No description provided for @onlineHistoryClearConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空在线浏览记录'**
  String get onlineHistoryClearConfirmTitle;

  /// No description provided for @onlineHistoryClearConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'将清除当前筛选范围内的在线阅读、观看与收听进度记录（不影响在线收藏与本地媒体库）。'**
  String get onlineHistoryClearConfirmBody;

  /// No description provided for @onlineHistoryRemovedToast.
  ///
  /// In zh, this message translates to:
  /// **'已移出在线记录'**
  String get onlineHistoryRemovedToast;

  /// No description provided for @onlineHistoryClearedToast.
  ///
  /// In zh, this message translates to:
  /// **'已清空在线浏览记录'**
  String get onlineHistoryClearedToast;

  /// No description provided for @onlineSourceMissingToast.
  ///
  /// In zh, this message translates to:
  /// **'原在线规则源已被删除，无法打开该作品'**
  String get onlineSourceMissingToast;

  /// No description provided for @onlineSearchingProgress.
  ///
  /// In zh, this message translates to:
  /// **'正在检索 {done} / {total} 个规则源（已返回 {count} 条）…'**
  String onlineSearchingProgress(int done, int total, int count);

  /// No description provided for @onlineStopSearch.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get onlineStopSearch;

  /// No description provided for @onlineRemoveFavoriteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get onlineRemoveFavoriteTooltip;

  /// No description provided for @onlineRemoveHistoryTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除记录'**
  String get onlineRemoveHistoryTooltip;

  /// No description provided for @recentSourceLocal.
  ///
  /// In zh, this message translates to:
  /// **'本地媒体库'**
  String get recentSourceLocal;

  /// No description provided for @recentSourceOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线记录'**
  String get recentSourceOnline;

  /// No description provided for @readerChapterNumber.
  ///
  /// In zh, this message translates to:
  /// **'第 {num} 章'**
  String readerChapterNumber(int num);

  /// No description provided for @videoResumeWithBadge.
  ///
  /// In zh, this message translates to:
  /// **'继续播放 · {badge} {time}'**
  String videoResumeWithBadge(String badge, String time);

  /// No description provided for @videoResumeWithTime.
  ///
  /// In zh, this message translates to:
  /// **'继续播放 · {time}'**
  String videoResumeWithTime(String time);

  /// No description provided for @bcSortRatingDesc.
  ///
  /// In zh, this message translates to:
  /// **'评分最高'**
  String get bcSortRatingDesc;

  /// No description provided for @bcSortYearDesc.
  ///
  /// In zh, this message translates to:
  /// **'上映年份'**
  String get bcSortYearDesc;

  /// No description provided for @bcBadgeVideo.
  ///
  /// In zh, this message translates to:
  /// **'影视合集'**
  String get bcBadgeVideo;

  /// No description provided for @bcBadgeComic.
  ///
  /// In zh, this message translates to:
  /// **'漫画合集'**
  String get bcBadgeComic;

  /// No description provided for @bcBadgeAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频合集'**
  String get bcBadgeAudio;

  /// No description provided for @bcBadgeBook.
  ///
  /// In zh, this message translates to:
  /// **'图书合集'**
  String get bcBadgeBook;

  /// No description provided for @bcCountVideo.
  ///
  /// In zh, this message translates to:
  /// **'{count} 部影片'**
  String bcCountVideo(int count);

  /// No description provided for @bcCountComic.
  ///
  /// In zh, this message translates to:
  /// **'{count} 部漫画'**
  String bcCountComic(int count);

  /// No description provided for @bcCountAudio.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张音频'**
  String bcCountAudio(int count);

  /// No description provided for @bcActionContinueWatch.
  ///
  /// In zh, this message translates to:
  /// **'继续观看'**
  String get bcActionContinueWatch;

  /// No description provided for @bcActionStartWatch.
  ///
  /// In zh, this message translates to:
  /// **'开始观看'**
  String get bcActionStartWatch;

  /// No description provided for @bcActionContinueListen.
  ///
  /// In zh, this message translates to:
  /// **'继续收听'**
  String get bcActionContinueListen;

  /// No description provided for @bcActionStartListen.
  ///
  /// In zh, this message translates to:
  /// **'开始收听'**
  String get bcActionStartListen;

  /// No description provided for @bcProgressWatched.
  ///
  /// In zh, this message translates to:
  /// **'已看 {percent}%'**
  String bcProgressWatched(int percent);

  /// No description provided for @bcLastProgressTitle.
  ///
  /// In zh, this message translates to:
  /// **'上次进度：{title}'**
  String bcLastProgressTitle(String title);

  /// No description provided for @bcFirstItemTitle.
  ///
  /// In zh, this message translates to:
  /// **'首部作品：{title}'**
  String bcFirstItemTitle(String title);

  /// No description provided for @bcViewGridTooltip.
  ///
  /// In zh, this message translates to:
  /// **'海报墙视图'**
  String get bcViewGridTooltip;

  /// No description provided for @bcViewListTooltip.
  ///
  /// In zh, this message translates to:
  /// **'列表视图'**
  String get bcViewListTooltip;

  /// No description provided for @cpScopeCollections.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get cpScopeCollections;

  /// No description provided for @cpScopeActions.
  ///
  /// In zh, this message translates to:
  /// **'操作'**
  String get cpScopeActions;

  /// No description provided for @cpSubTypeComicSingle.
  ///
  /// In zh, this message translates to:
  /// **'单话漫画'**
  String get cpSubTypeComicSingle;

  /// No description provided for @cpSubTypeComicSeries.
  ///
  /// In zh, this message translates to:
  /// **'连载漫画'**
  String get cpSubTypeComicSeries;

  /// No description provided for @cpSubTypeVideoSingle.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get cpSubTypeVideoSingle;

  /// No description provided for @cpSubTypeVideoCollection.
  ///
  /// In zh, this message translates to:
  /// **'剧集'**
  String get cpSubTypeVideoCollection;

  /// No description provided for @cpSubTypeAudioSingle.
  ///
  /// In zh, this message translates to:
  /// **'单曲'**
  String get cpSubTypeAudioSingle;

  /// No description provided for @cpSubTypeAudioAlbum.
  ///
  /// In zh, this message translates to:
  /// **'专辑'**
  String get cpSubTypeAudioAlbum;

  /// No description provided for @cpCollectionCountBooks.
  ///
  /// In zh, this message translates to:
  /// **'{count} 册图书'**
  String cpCollectionCountBooks(int count);

  /// No description provided for @cpCollectionBadge.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get cpCollectionBadge;

  /// No description provided for @cpHintSelect.
  ///
  /// In zh, this message translates to:
  /// **'选择'**
  String get cpHintSelect;

  /// No description provided for @cpHintOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get cpHintOpen;

  /// No description provided for @cpHintSwitchTab.
  ///
  /// In zh, this message translates to:
  /// **'切换分类'**
  String get cpHintSwitchTab;

  /// No description provided for @cpShowingCount.
  ///
  /// In zh, this message translates to:
  /// **'显示 {count} 项'**
  String cpShowingCount(int count);

  /// No description provided for @stVideoSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'播放与进度'**
  String get stVideoSectionTitle;

  /// No description provided for @stVideoUseBuiltInTitle.
  ///
  /// In zh, this message translates to:
  /// **'默认使用内置视频播放器'**
  String get stVideoUseBuiltInTitle;

  /// No description provided for @stVideoUseBuiltInSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'开启后直接应用内播放（支持倍速、自动连播、弹幕与字幕等播放器内设置）；关闭则调用外部播放器'**
  String get stVideoUseBuiltInSubtitle;

  /// No description provided for @stVideoRememberProgressTitle.
  ///
  /// In zh, this message translates to:
  /// **'记住视频播放进度与断点续播'**
  String get stVideoRememberProgressTitle;

  /// No description provided for @stVideoRememberProgressSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'自动保存当前播放时间与集数，下次打开无缝续播'**
  String get stVideoRememberProgressSubtitle;

  /// No description provided for @stDanmakuSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义弹幕源管理'**
  String get stDanmakuSourcesTitle;

  /// No description provided for @stDanmakuSourcesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加在线弹幕源（兼容弹弹play v2 接口、自定义 JSON/XML API 或直链）'**
  String get stDanmakuSourcesEmpty;

  /// No description provided for @stDanmakuSourcesSummary.
  ///
  /// In zh, this message translates to:
  /// **'已配置 {total} 个弹幕源（已启用 {enabled} 个）'**
  String stDanmakuSourcesSummary(int total, int enabled);

  /// No description provided for @stDanmakuManageBtn.
  ///
  /// In zh, this message translates to:
  /// **'管理弹幕源'**
  String get stDanmakuManageBtn;

  /// No description provided for @stSubtitleConfigHint.
  ///
  /// In zh, this message translates to:
  /// **'网络字幕搜索配置（选填，OpenSubtitles API Key 经本机 DPAPI 加密存储且不随备份外传）'**
  String get stSubtitleConfigHint;

  /// No description provided for @stSubtitleOpenSubPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'OpenSubtitles.com API Key（选填）...'**
  String get stSubtitleOpenSubPlaceholder;

  /// No description provided for @stSubtitleCustomApiHint.
  ///
  /// In zh, this message translates to:
  /// **'自定义字幕搜索 API 地址（选填，如 https://sub.example.com/search?query={query}&lang={lang}）'**
  String stSubtitleCustomApiHint(Object lang, Object query);

  /// No description provided for @stAudioSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地音频与有声书播放'**
  String get stAudioSectionTitle;

  /// No description provided for @stAudioRememberTitle.
  ///
  /// In zh, this message translates to:
  /// **'记住音频与有声书播放进度'**
  String get stAudioRememberTitle;

  /// No description provided for @stAudioRememberSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'为长音频、播客与多轨有声书专辑自动保存上次收听的轨次与时间点'**
  String get stAudioRememberSubtitle;

  /// No description provided for @stAudioResumeThresholdTitle.
  ///
  /// In zh, this message translates to:
  /// **'单曲自动断点续听阈值'**
  String get stAudioResumeThresholdTitle;

  /// No description provided for @stAudioResumeThresholdSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'超过该时长的单音频（如播客/单文件有声书）重开时自动续听，短歌曲则从头播放'**
  String get stAudioResumeThresholdSubtitle;

  /// No description provided for @stAudioResumeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部音频自动续听'**
  String get stAudioResumeAll;

  /// No description provided for @stAudioResume3Min.
  ///
  /// In zh, this message translates to:
  /// **'超过 3 分钟（推荐）'**
  String get stAudioResume3Min;

  /// No description provided for @stAudioResume10Min.
  ///
  /// In zh, this message translates to:
  /// **'超过 10 分钟'**
  String get stAudioResume10Min;

  /// No description provided for @stAudioResume30Min.
  ///
  /// In zh, this message translates to:
  /// **'超过 30 分钟'**
  String get stAudioResume30Min;

  /// No description provided for @stAudioMiniLyricsTitle.
  ///
  /// In zh, this message translates to:
  /// **'底部迷你播放条显示实时歌词'**
  String get stAudioMiniLyricsTitle;

  /// No description provided for @stAudioMiniLyricsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'检测到同名 .lrc 或内嵌同步歌词时，在底部播放条副标题滚动展示当前句'**
  String get stAudioMiniLyricsSubtitle;

  /// No description provided for @stOnlineJsSandboxTitle.
  ///
  /// In zh, this message translates to:
  /// **'启用沙箱 JS 规则引擎（QuickJS）'**
  String get stOnlineJsSandboxTitle;

  /// No description provided for @stOnlineJsSandboxSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在隔离且无本机文件/系统权限的 QuickJS 沙箱中执行 Legado @js: / <js> 与 AES/DES/3DES 解密规则（3 秒超时 / 32 MB 内存上限）'**
  String get stOnlineJsSandboxSubtitle;

  /// No description provided for @stOnlineJsAjaxTitle.
  ///
  /// In zh, this message translates to:
  /// **'允许 JS 沙箱发起二次网络请求（java.ajax）'**
  String get stOnlineJsAjaxTitle;

  /// No description provided for @stOnlineJsAjaxSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'仅允许公开 http/https 地址，自动拦截本机与内网 IP 防 SSRF，且限制单次规则最多 5 次子请求'**
  String get stOnlineJsAjaxSubtitle;

  /// No description provided for @stOnlineSystemProxyTitle.
  ///
  /// In zh, this message translates to:
  /// **'未手动填写代理时自动跟随 Windows 系统代理'**
  String get stOnlineSystemProxyTitle;

  /// No description provided for @stOnlineSystemProxySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'HTTP 代理留空时自动读取系统代理（在线规则源、TMDB 刮削、弹幕源与网络字幕共用，本机环回地址始终直连）'**
  String get stOnlineSystemProxySubtitle;

  /// No description provided for @stProxyAutoFollowSuffix.
  ///
  /// In zh, this message translates to:
  /// **'（留空将自动跟随 Windows 系统代理）'**
  String get stProxyAutoFollowSuffix;

  /// No description provided for @odNoExploreTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无可发现源'**
  String get odNoExploreTitle;

  /// No description provided for @odNoSearchTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无可用搜索源'**
  String get odNoSearchTitle;

  /// No description provided for @odNoExploreMessage.
  ///
  /// In zh, this message translates to:
  /// **'当前筛选下没有配置 exploreUrl 的规则源，请输入关键词搜索'**
  String get odNoExploreMessage;

  /// No description provided for @odNoSearchMessage.
  ///
  /// In zh, this message translates to:
  /// **'请先添加并启用支持搜索的在线规则源'**
  String get odNoSearchMessage;

  /// No description provided for @odEnabledSourcesBadge.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {count} 个规则源'**
  String odEnabledSourcesBadge(int count);

  /// No description provided for @odManageSourcesBtn.
  ///
  /// In zh, this message translates to:
  /// **'管理在线源'**
  String get odManageSourcesBtn;

  /// No description provided for @odAllEnabledSourcesOption.
  ///
  /// In zh, this message translates to:
  /// **'全部已启用源'**
  String get odAllEnabledSourcesOption;

  /// No description provided for @odSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词跨源搜索图书、漫画、视频或音频…'**
  String get odSearchPlaceholder;

  /// No description provided for @odSearchBtn.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get odSearchBtn;

  /// No description provided for @odExploreBtn.
  ///
  /// In zh, this message translates to:
  /// **'发现'**
  String get odExploreBtn;

  /// No description provided for @odExploreResultsTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现浏览'**
  String get odExploreResultsTitle;

  /// No description provided for @odSearchResultsTitle.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果'**
  String get odSearchResultsTitle;

  /// No description provided for @odPageResultSummary.
  ///
  /// In zh, this message translates to:
  /// **'第 {page} 页 · {count} 条'**
  String odPageResultSummary(int page, int count);

  /// No description provided for @odPrevPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get odPrevPage;

  /// No description provided for @odNextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get odNextPage;

  /// No description provided for @odPartialSourceError.
  ///
  /// In zh, this message translates to:
  /// **'部分规则源请求失败：{errors}'**
  String odPartialSourceError(String errors);

  /// No description provided for @odEmptyFirstSourceTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加你的第一个在线规则源'**
  String get odEmptyFirstSourceTitle;

  /// No description provided for @odEmptyFirstSourceSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支持自定义 JSON 规则（JSONPath / CSS / 正则）与 Legado 书源格式，覆盖图书、漫画、视频与音频在线阅读及流式播放。'**
  String get odEmptyFirstSourceSubtitle;

  /// No description provided for @odEmptyManageBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入 / 管理在线源'**
  String get odEmptyManageBtn;

  /// No description provided for @odEmptyNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'未搜索到匹配结果'**
  String get odEmptyNoMatches;

  /// No description provided for @odEmptyPrompt.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词搜索，或点击“发现”浏览在线源内容'**
  String get odEmptyPrompt;

  /// No description provided for @odAllDisabledHint.
  ///
  /// In zh, this message translates to:
  /// **'所有规则源当前已停用，请在“管理在线源”中启用至少一条规则'**
  String get odAllDisabledHint;

  /// No description provided for @odEnabledReadyHint.
  ///
  /// In zh, this message translates to:
  /// **'当前共有 {count} 条已启用规则源待命'**
  String odEnabledReadyHint(int count);

  /// No description provided for @odDetailLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载详情与目录失败：{error}'**
  String odDetailLoadFailed(String error);

  /// No description provided for @odAudioPlayToastTitle.
  ///
  /// In zh, this message translates to:
  /// **'开始播放在线音频'**
  String get odAudioPlayToastTitle;

  /// No description provided for @odResumeRead.
  ///
  /// In zh, this message translates to:
  /// **'继续阅读 · {title}'**
  String odResumeRead(String title);

  /// No description provided for @odResumeWatch.
  ///
  /// In zh, this message translates to:
  /// **'继续观看 · {title}'**
  String odResumeWatch(String title);

  /// No description provided for @odResumePlay.
  ///
  /// In zh, this message translates to:
  /// **'继续播放 · {title}'**
  String odResumePlay(String title);

  /// No description provided for @odActionStartRead.
  ///
  /// In zh, this message translates to:
  /// **'开始阅读'**
  String get odActionStartRead;

  /// No description provided for @odActionWatchNow.
  ///
  /// In zh, this message translates to:
  /// **'立即观看'**
  String get odActionWatchNow;

  /// No description provided for @odActionPlayAll.
  ///
  /// In zh, this message translates to:
  /// **'全部播放'**
  String get odActionPlayAll;

  /// No description provided for @odUnitBook.
  ///
  /// In zh, this message translates to:
  /// **'章'**
  String get odUnitBook;

  /// No description provided for @odUnitComic.
  ///
  /// In zh, this message translates to:
  /// **'话'**
  String get odUnitComic;

  /// No description provided for @odUnitVideo.
  ///
  /// In zh, this message translates to:
  /// **'集'**
  String get odUnitVideo;

  /// No description provided for @odUnitAudio.
  ///
  /// In zh, this message translates to:
  /// **'轨'**
  String get odUnitAudio;

  /// No description provided for @odRefreshToc.
  ///
  /// In zh, this message translates to:
  /// **'刷新目录'**
  String get odRefreshToc;

  /// No description provided for @odTocHeaderCount.
  ///
  /// In zh, this message translates to:
  /// **'目录 · 共 {count} {unit}'**
  String odTocHeaderCount(int count, String unit);

  /// No description provided for @odFilterChaptersPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'筛选章节…'**
  String get odFilterChaptersPlaceholder;

  /// No description provided for @odSortDesc.
  ///
  /// In zh, this message translates to:
  /// **'倒序'**
  String get odSortDesc;

  /// No description provided for @odSortAsc.
  ///
  /// In zh, this message translates to:
  /// **'正序'**
  String get odSortAsc;

  /// No description provided for @odTocEmptyRuleHint.
  ///
  /// In zh, this message translates to:
  /// **'未解析到章节/剧集，请检查规则的 tocRule 配置'**
  String get odTocEmptyRuleHint;

  /// No description provided for @odTocEmptyFilterHint.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的章节'**
  String get odTocEmptyFilterHint;

  /// No description provided for @odBookChapterLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'章节加载失败：{error}'**
  String odBookChapterLoadFailed(String error);

  /// No description provided for @odBookDecreaseFont.
  ///
  /// In zh, this message translates to:
  /// **'减小字号'**
  String get odBookDecreaseFont;

  /// No description provided for @odBookIncreaseFont.
  ///
  /// In zh, this message translates to:
  /// **'增大字号'**
  String get odBookIncreaseFont;

  /// No description provided for @odBookSwitchTheme.
  ///
  /// In zh, this message translates to:
  /// **'切换纸张配色'**
  String get odBookSwitchTheme;

  /// No description provided for @odBookReload.
  ///
  /// In zh, this message translates to:
  /// **'重新加载'**
  String get odBookReload;

  /// No description provided for @odBookEmptyContent.
  ///
  /// In zh, this message translates to:
  /// **'本章正文为空，请检查规则的 contentRule.content 配置。'**
  String get odBookEmptyContent;

  /// No description provided for @odBookPrevChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get odBookPrevChapter;

  /// No description provided for @odBookNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get odBookNextChapter;

  /// No description provided for @odBookTocTitle.
  ///
  /// In zh, this message translates to:
  /// **'目录 ({count})'**
  String odBookTocTitle(int count);

  /// No description provided for @odComicChapterLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'漫画章节加载失败：{error}'**
  String odComicChapterLoadFailed(String error);

  /// No description provided for @odComicPageLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'第 {page} 页图片加载失败'**
  String odComicPageLoadFailed(int page);

  /// No description provided for @odComicPageLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载第 {page} 页…'**
  String odComicPageLoading(int page);

  /// No description provided for @odComicTotalPages.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 页'**
  String odComicTotalPages(int count);

  /// No description provided for @odComicSwitchSingle.
  ///
  /// In zh, this message translates to:
  /// **'切换为单页模式'**
  String get odComicSwitchSingle;

  /// No description provided for @odComicSwitchWebtoon.
  ///
  /// In zh, this message translates to:
  /// **'切换为条漫下拉模式'**
  String get odComicSwitchWebtoon;

  /// No description provided for @odComicEmptyImages.
  ///
  /// In zh, this message translates to:
  /// **'本话未解析到图片链接，请检查 contentRule.images 规则'**
  String get odComicEmptyImages;

  /// No description provided for @odComicPrevChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一话'**
  String get odComicPrevChapter;

  /// No description provided for @odComicNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一话'**
  String get odComicNextChapter;

  /// No description provided for @odComicPageProgress.
  ///
  /// In zh, this message translates to:
  /// **'第 {current} / {total} 页'**
  String odComicPageProgress(int current, int total);

  /// No description provided for @odComicTocTitle.
  ///
  /// In zh, this message translates to:
  /// **'章节目录 ({count})'**
  String odComicTocTitle(int count);

  /// No description provided for @osmDefaultSampleQuery.
  ///
  /// In zh, this message translates to:
  /// **'示例'**
  String get osmDefaultSampleQuery;

  /// No description provided for @osmBatchEnableDone.
  ///
  /// In zh, this message translates to:
  /// **'批量启用完成'**
  String get osmBatchEnableDone;

  /// No description provided for @osmBatchDisableDone.
  ///
  /// In zh, this message translates to:
  /// **'批量停用完成'**
  String get osmBatchDisableDone;

  /// No description provided for @osmBatchEnableMsg.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {count} 条在线规则源'**
  String osmBatchEnableMsg(int count);

  /// No description provided for @osmBatchDisableMsg.
  ///
  /// In zh, this message translates to:
  /// **'已停用 {count} 条在线规则源'**
  String osmBatchDisableMsg(int count);

  /// No description provided for @osmBatchDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'批量删除在线规则源'**
  String get osmBatchDeleteTitle;

  /// No description provided for @osmBatchDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除选中的 {count} 条在线规则源吗？此操作无法撤销。'**
  String osmBatchDeleteBody(int count);

  /// No description provided for @osmConfirmDeleteCount.
  ///
  /// In zh, this message translates to:
  /// **'确认删除 ({count})'**
  String osmConfirmDeleteCount(int count);

  /// No description provided for @osmBatchDeleteDone.
  ///
  /// In zh, this message translates to:
  /// **'批量删除完成'**
  String get osmBatchDeleteDone;

  /// No description provided for @osmBatchDeleteMsg.
  ///
  /// In zh, this message translates to:
  /// **'已删除 {count} 条在线规则源'**
  String osmBatchDeleteMsg(int count);

  /// No description provided for @osmErrJsonEmpty.
  ///
  /// In zh, this message translates to:
  /// **'规则 JSON 不能为空'**
  String get osmErrJsonEmpty;

  /// No description provided for @osmErrSingleObject.
  ///
  /// In zh, this message translates to:
  /// **'单条编辑需为 JSON 对象（批量导入请点击上方“粘贴 JSON”）'**
  String get osmErrSingleObject;

  /// No description provided for @osmErrMissingBaseUrl.
  ///
  /// In zh, this message translates to:
  /// **'缺少 baseUrl（或 Legado 的 bookSourceUrl）'**
  String get osmErrMissingBaseUrl;

  /// No description provided for @osmErrJsonSyntax.
  ///
  /// In zh, this message translates to:
  /// **'JSON 语法错误：{error}'**
  String osmErrJsonSyntax(String error);

  /// No description provided for @osmSavedTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线源已保存'**
  String get osmSavedTitle;

  /// No description provided for @osmSavedMsg.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」已写入本地规则库'**
  String osmSavedMsg(String name);

  /// No description provided for @osmSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：{error}'**
  String osmSaveFailed(String error);

  /// No description provided for @osmPasteTitle.
  ///
  /// In zh, this message translates to:
  /// **'粘贴导入 JSON 规则'**
  String get osmPasteTitle;

  /// No description provided for @osmPasteSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支持 MediaNook 标准 JSON 或 Legado/阅读 书源 JSON（单条或数组）'**
  String get osmPasteSubtitle;

  /// No description provided for @osmPastePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'在此粘贴 JSON 对象或规则数组 [...] ...'**
  String get osmPastePlaceholder;

  /// No description provided for @osmImportRulesBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入规则'**
  String get osmImportRulesBtn;

  /// No description provided for @osmErrNoValidBaseUrl.
  ///
  /// In zh, this message translates to:
  /// **'未解析到包含有效 baseUrl 的规则项'**
  String get osmErrNoValidBaseUrl;

  /// No description provided for @osmImportDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入完成'**
  String get osmImportDoneTitle;

  /// No description provided for @osmImportDoneMsg.
  ///
  /// In zh, this message translates to:
  /// **'已成功导入/更新 {count} 条在线规则源'**
  String osmImportDoneMsg(int count);

  /// No description provided for @osmJsonParseFailed.
  ///
  /// In zh, this message translates to:
  /// **'JSON 解析失败：{error}'**
  String osmJsonParseFailed(String error);

  /// No description provided for @osmImportFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入失败'**
  String get osmImportFailedTitle;

  /// No description provided for @osmFileNoValidSources.
  ///
  /// In zh, this message translates to:
  /// **'文件中未发现有效的在线规则源'**
  String get osmFileNoValidSources;

  /// No description provided for @osmFileImportOkTitle.
  ///
  /// In zh, this message translates to:
  /// **'文件导入成功'**
  String get osmFileImportOkTitle;

  /// No description provided for @osmFileImportOkMsg.
  ///
  /// In zh, this message translates to:
  /// **'已从 {fileName} 导入/更新 {count} 条规则源'**
  String osmFileImportOkMsg(String fileName, int count);

  /// No description provided for @osmFileImportFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'文件导入失败'**
  String get osmFileImportFailedTitle;

  /// No description provided for @osmUrlTitle.
  ///
  /// In zh, this message translates to:
  /// **'从网络 URL 导入规则包'**
  String get osmUrlTitle;

  /// No description provided for @osmUrlSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'输入公开的规则 JSON 地址，自动拉取并合并去重'**
  String get osmUrlSubtitle;

  /// No description provided for @osmFetchAndImportBtn.
  ///
  /// In zh, this message translates to:
  /// **'拉取并导入'**
  String get osmFetchAndImportBtn;

  /// No description provided for @osmErrInvalidUrl.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的 URL'**
  String get osmErrInvalidUrl;

  /// No description provided for @osmErrUrlNoValidList.
  ///
  /// In zh, this message translates to:
  /// **'该地址未返回有效的规则列表'**
  String get osmErrUrlNoValidList;

  /// No description provided for @osmUrlImportDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'网络导入完成'**
  String get osmUrlImportDoneTitle;

  /// No description provided for @osmUrlImportDoneMsg.
  ///
  /// In zh, this message translates to:
  /// **'已导入/更新 {count} 条在线规则源'**
  String osmUrlImportDoneMsg(int count);

  /// No description provided for @osmUrlFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'拉取失败：{error}'**
  String osmUrlFetchFailed(String error);

  /// No description provided for @osmExportEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'无可导出规则'**
  String get osmExportEmptyTitle;

  /// No description provided for @osmExportEmptyMsg.
  ///
  /// In zh, this message translates to:
  /// **'当前筛选下没有可导出的在线规则源'**
  String get osmExportEmptyMsg;

  /// No description provided for @osmExportCopiedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已复制规则 JSON'**
  String get osmExportCopiedTitle;

  /// No description provided for @osmExportCopiedMsg.
  ///
  /// In zh, this message translates to:
  /// **'已将 {count} 条规则复制到剪贴板（敏感请求头已脱敏）'**
  String osmExportCopiedMsg(int count);

  /// No description provided for @osmDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线规则源管理'**
  String get osmDialogTitle;

  /// No description provided for @osmDialogSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支持图书、漫画、视频、音频的自定义 JSON 规则与 Legado 兼容书源导入'**
  String get osmDialogSubtitle;

  /// No description provided for @osmPasteJsonBtn.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 JSON'**
  String get osmPasteJsonBtn;

  /// No description provided for @osmImportFileBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入文件'**
  String get osmImportFileBtn;

  /// No description provided for @osmImportUrlBtn.
  ///
  /// In zh, this message translates to:
  /// **'从 URL 导入'**
  String get osmImportUrlBtn;

  /// No description provided for @osmExportCopyBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出复制'**
  String get osmExportCopyBtn;

  /// No description provided for @osmNewTemplateBtn.
  ///
  /// In zh, this message translates to:
  /// **'新建模板'**
  String get osmNewTemplateBtn;

  /// No description provided for @osmBatchFinishBtn.
  ///
  /// In zh, this message translates to:
  /// **'完成批量'**
  String get osmBatchFinishBtn;

  /// No description provided for @osmBatchManageBtn.
  ///
  /// In zh, this message translates to:
  /// **'批量管理'**
  String get osmBatchManageBtn;

  /// No description provided for @osmBatchSelectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {selected} / {total} 条'**
  String osmBatchSelectedCount(int selected, int total);

  /// No description provided for @osmDeselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get osmDeselectAll;

  /// No description provided for @osmSelectAllVisible.
  ///
  /// In zh, this message translates to:
  /// **'全选当前 ({count})'**
  String osmSelectAllVisible(int count);

  /// No description provided for @osmInvertSelection.
  ///
  /// In zh, this message translates to:
  /// **'反选'**
  String get osmInvertSelection;

  /// No description provided for @osmBatchEnableBtn.
  ///
  /// In zh, this message translates to:
  /// **'批量启用'**
  String get osmBatchEnableBtn;

  /// No description provided for @osmBatchDisableBtn.
  ///
  /// In zh, this message translates to:
  /// **'批量停用'**
  String get osmBatchDisableBtn;

  /// No description provided for @osmDeleteSelectedBtn.
  ///
  /// In zh, this message translates to:
  /// **'删除所选 ({count})'**
  String osmDeleteSelectedBtn(int count);

  /// No description provided for @osmEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无在线规则源'**
  String get osmEmptyTitle;

  /// No description provided for @osmEmptySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'点击上方“粘贴 JSON”或“新建模板”开始配置'**
  String get osmEmptySubtitle;

  /// No description provided for @osmEditorNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'新建规则（JSON）'**
  String get osmEditorNewTitle;

  /// No description provided for @osmEditorTitle.
  ///
  /// In zh, this message translates to:
  /// **'规则 JSON 编辑器'**
  String get osmEditorTitle;

  /// No description provided for @osmTemplateSuffix.
  ///
  /// In zh, this message translates to:
  /// **'{type}模板'**
  String osmTemplateSuffix(String type);

  /// No description provided for @osmEditorPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'选择左侧规则源，或点击右上角“图书/漫画/视频/音频模板”开始编写 JSON 规则…'**
  String get osmEditorPlaceholder;

  /// No description provided for @osmTestQueryPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'测试关键词（留空则测 exploreUrl）'**
  String get osmTestQueryPlaceholder;

  /// No description provided for @osmTestRuleBtn.
  ///
  /// In zh, this message translates to:
  /// **'测试规则'**
  String get osmTestRuleBtn;

  /// No description provided for @osmSaveRuleBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存规则'**
  String get osmSaveRuleBtn;

  /// No description provided for @osmTestFirstHit.
  ///
  /// In zh, this message translates to:
  /// **'首条命中：{title}'**
  String osmTestFirstHit(String title);

  /// No description provided for @osmTestFirstChapter.
  ///
  /// In zh, this message translates to:
  /// **' · 首章：{title}'**
  String osmTestFirstChapter(String title);

  /// No description provided for @osmTestPreview.
  ///
  /// In zh, this message translates to:
  /// **'提取预览：{preview}'**
  String osmTestPreview(String preview);

  /// No description provided for @osmJsTooltipAndroidOnly.
  ///
  /// In zh, this message translates to:
  /// **'此规则调用了仅限安卓原生的 JVM/系统接口，桌面端沙箱暂不支持（字段：{fields}）'**
  String osmJsTooltipAndroidOnly(String fields);

  /// No description provided for @osmJsTooltipSandboxEnabled.
  ///
  /// In zh, this message translates to:
  /// **'此规则含 JS 脚本（字段：{fields}），将通过隔离 QuickJS 安全沙箱执行'**
  String osmJsTooltipSandboxEnabled(String fields);

  /// No description provided for @osmJsTooltipSandboxDisabled.
  ///
  /// In zh, this message translates to:
  /// **'此规则含 JS 脚本（字段：{fields}），当前已在设置中关闭 QuickJS 沙箱，开启后即可运行'**
  String osmJsTooltipSandboxDisabled(String fields);

  /// No description provided for @osmDeleteSourceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'删除规则源'**
  String get osmDeleteSourceTooltip;

  /// No description provided for @vpOsdResumed.
  ///
  /// In zh, this message translates to:
  /// **'已从 {time} 恢复播放'**
  String vpOsdResumed(String time);

  /// No description provided for @vpErrOnlineStreamResolve.
  ///
  /// In zh, this message translates to:
  /// **'在线流地址解析失败：{error}'**
  String vpErrOnlineStreamResolve(String error);

  /// No description provided for @vpErrOnlineStreamEmpty.
  ///
  /// In zh, this message translates to:
  /// **'未提取到可播放的视频流地址'**
  String get vpErrOnlineStreamEmpty;

  /// No description provided for @vpOnlineSubtitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'在线字幕'**
  String get vpOnlineSubtitleLabel;

  /// No description provided for @vpOnlineDanmakuSourceLabel.
  ///
  /// In zh, this message translates to:
  /// **'在线源弹幕'**
  String get vpOnlineDanmakuSourceLabel;

  /// No description provided for @vpOsdOnlineDanmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已加载 {count} 条在线弹幕'**
  String vpOsdOnlineDanmakuLoaded(int count);

  /// No description provided for @vpOsdLocalDanmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已自动加载本地弹幕（{count} 条）'**
  String vpOsdLocalDanmakuLoaded(int count);

  /// No description provided for @vpOsdAutoDanmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已自动匹配 {count} 条弹幕'**
  String vpOsdAutoDanmakuLoaded(int count);

  /// No description provided for @vpOsdAutoNextEpisode.
  ///
  /// In zh, this message translates to:
  /// **'即将自动播放下一集…'**
  String get vpOsdAutoNextEpisode;

  /// No description provided for @vpOsdSpeed.
  ///
  /// In zh, this message translates to:
  /// **'倍速 {speed}'**
  String vpOsdSpeed(String speed);

  /// No description provided for @vpOsdUnmuted.
  ///
  /// In zh, this message translates to:
  /// **'取消静音 ({percent}%)'**
  String vpOsdUnmuted(int percent);

  /// No description provided for @vpOsdMuted.
  ///
  /// In zh, this message translates to:
  /// **'已静音'**
  String get vpOsdMuted;

  /// No description provided for @vpOsdSubReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取字幕文件'**
  String get vpOsdSubReadFailed;

  /// No description provided for @vpOsdSubLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已加载字幕：{name}'**
  String vpOsdSubLoaded(String name);

  /// No description provided for @vpOsdSubEmpty.
  ///
  /// In zh, this message translates to:
  /// **'字幕文件为空或无法解码'**
  String get vpOsdSubEmpty;

  /// No description provided for @vpOsdLocalSubLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已加载本地字幕：{name}'**
  String vpOsdLocalSubLoaded(String name);

  /// No description provided for @vpOsdSubSavedAndLoaded.
  ///
  /// In zh, this message translates to:
  /// **'字幕已保存并加载'**
  String get vpOsdSubSavedAndLoaded;

  /// No description provided for @vpOsdOnlineSubLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已加载网络字幕：{name}'**
  String vpOsdOnlineSubLoaded(String name);

  /// No description provided for @vpOsdDanmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'已加载 {count} 条弹幕'**
  String vpOsdDanmakuLoaded(int count);

  /// No description provided for @vpOsdOnlineExternalUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'在线流媒体暂仅支持内置播放器播放'**
  String get vpOsdOnlineExternalUnsupported;

  /// No description provided for @vpOsdVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量 {percent}%'**
  String vpOsdVolume(int percent);

  /// No description provided for @vpOsdDanmakuOn.
  ///
  /// In zh, this message translates to:
  /// **'弹幕已开启'**
  String get vpOsdDanmakuOn;

  /// No description provided for @vpOsdDanmakuOff.
  ///
  /// In zh, this message translates to:
  /// **'弹幕已关闭'**
  String get vpOsdDanmakuOff;

  /// No description provided for @vpBack.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get vpBack;

  /// No description provided for @vpExternalPlay.
  ///
  /// In zh, this message translates to:
  /// **'外部播放'**
  String get vpExternalPlay;

  /// No description provided for @vpAspectFill.
  ///
  /// In zh, this message translates to:
  /// **'铺满'**
  String get vpAspectFill;

  /// No description provided for @vpAspectStretch.
  ///
  /// In zh, this message translates to:
  /// **'拉伸'**
  String get vpAspectStretch;

  /// No description provided for @vpAspectAuto.
  ///
  /// In zh, this message translates to:
  /// **'原始比例'**
  String get vpAspectAuto;

  /// No description provided for @vpPauseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'暂停 (Space)'**
  String get vpPauseTooltip;

  /// No description provided for @vpPlayTooltip.
  ///
  /// In zh, this message translates to:
  /// **'播放 (Space)'**
  String get vpPlayTooltip;

  /// No description provided for @vpPrevEpisode.
  ///
  /// In zh, this message translates to:
  /// **'上一集'**
  String get vpPrevEpisode;

  /// No description provided for @vpNextEpisode.
  ///
  /// In zh, this message translates to:
  /// **'下一集'**
  String get vpNextEpisode;

  /// No description provided for @vpSeekBack10.
  ///
  /// In zh, this message translates to:
  /// **'快退 10 秒'**
  String get vpSeekBack10;

  /// No description provided for @vpSeekForward10.
  ///
  /// In zh, this message translates to:
  /// **'快进 10 秒'**
  String get vpSeekForward10;

  /// No description provided for @vpDanmakuLabel.
  ///
  /// In zh, this message translates to:
  /// **'弹幕'**
  String get vpDanmakuLabel;

  /// No description provided for @vpDanmakuLabelCount.
  ///
  /// In zh, this message translates to:
  /// **'弹幕 ({count})'**
  String vpDanmakuLabelCount(int count);

  /// No description provided for @vpSubtitlesLabel.
  ///
  /// In zh, this message translates to:
  /// **'字幕'**
  String get vpSubtitlesLabel;

  /// No description provided for @vpEpisodesLabelCount.
  ///
  /// In zh, this message translates to:
  /// **'选集 ({current}/{total})'**
  String vpEpisodesLabelCount(int current, int total);

  /// No description provided for @vpSettingsLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get vpSettingsLabel;

  /// No description provided for @vpQuickSpeed.
  ///
  /// In zh, this message translates to:
  /// **'播放速度'**
  String get vpQuickSpeed;

  /// No description provided for @vpNormalSpeed.
  ///
  /// In zh, this message translates to:
  /// **'正常'**
  String get vpNormalSpeed;

  /// No description provided for @vpUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音 (M)'**
  String get vpUnmute;

  /// No description provided for @vpHideComments.
  ///
  /// In zh, this message translates to:
  /// **'关闭弹幕 (D)'**
  String get vpHideComments;

  /// No description provided for @vpShowComments.
  ///
  /// In zh, this message translates to:
  /// **'开启弹幕 (D)'**
  String get vpShowComments;

  /// No description provided for @vpEpisodePicker.
  ///
  /// In zh, this message translates to:
  /// **'选集'**
  String get vpEpisodePicker;

  /// No description provided for @vpMuteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'静音 (M)'**
  String get vpMuteTooltip;

  /// No description provided for @vpExitFullscreenTooltip.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏 (F)'**
  String get vpExitFullscreenTooltip;

  /// No description provided for @vpFullscreenTooltip.
  ///
  /// In zh, this message translates to:
  /// **'全屏 (F)'**
  String get vpFullscreenTooltip;

  /// No description provided for @vpDrawerSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'播放设置'**
  String get vpDrawerSettingsTitle;

  /// No description provided for @vpDrawerSettingsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'连播、画面比例、音轨与快捷键'**
  String get vpDrawerSettingsSubtitle;

  /// No description provided for @vpDrawerDanmakuTitle.
  ///
  /// In zh, this message translates to:
  /// **'弹幕设置与弹幕源'**
  String get vpDrawerDanmakuTitle;

  /// No description provided for @vpDrawerDanmakuTabTip.
  ///
  /// In zh, this message translates to:
  /// **'弹幕设置'**
  String get vpDrawerDanmakuTabTip;

  /// No description provided for @vpDrawerDanmakuOnlineCount.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {count} 个在线源'**
  String vpDrawerDanmakuOnlineCount(int count);

  /// No description provided for @vpDrawerDanmakuLoadedCount.
  ///
  /// In zh, this message translates to:
  /// **'已加载 {count} 条弹幕'**
  String vpDrawerDanmakuLoadedCount(int count);

  /// No description provided for @vpDrawerSubtitlesTitle.
  ///
  /// In zh, this message translates to:
  /// **'字幕与音轨'**
  String get vpDrawerSubtitlesTitle;

  /// No description provided for @vpDrawerSubtitlesSubtitleDefault.
  ///
  /// In zh, this message translates to:
  /// **'外挂 / 网络字幕与样式'**
  String get vpDrawerSubtitlesSubtitleDefault;

  /// No description provided for @vpDrawerSubtitlesTracksSummary.
  ///
  /// In zh, this message translates to:
  /// **'内嵌 {embedded} 轨 · 本地 {local} 轨'**
  String vpDrawerSubtitlesTracksSummary(int embedded, int local);

  /// No description provided for @vpDrawerSpeedTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义倍速'**
  String get vpDrawerSpeedTitle;

  /// No description provided for @vpDrawerSpeedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'当前 {speed} · 支持 0.25x – 4.0x'**
  String vpDrawerSpeedSubtitle(String speed);

  /// No description provided for @vpDrawerEpisodesTitle.
  ///
  /// In zh, this message translates to:
  /// **'剧集列表 ({count})'**
  String vpDrawerEpisodesTitle(int count);

  /// No description provided for @vpDrawerEpisodesTabTip.
  ///
  /// In zh, this message translates to:
  /// **'剧集列表'**
  String get vpDrawerEpisodesTabTip;

  /// No description provided for @vpDrawerEpisodesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'正在播放第 {current} / {total} 集'**
  String vpDrawerEpisodesSubtitle(int current, int total);

  /// No description provided for @vpSecBehavior.
  ///
  /// In zh, this message translates to:
  /// **'播放行为'**
  String get vpSecBehavior;

  /// No description provided for @vpAutoNextTitle.
  ///
  /// In zh, this message translates to:
  /// **'剧集播完自动连播下一集'**
  String get vpAutoNextTitle;

  /// No description provided for @vpAutoNextSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'多集剧集或番剧播至片尾时自动切换至下一集'**
  String get vpAutoNextSubtitle;

  /// No description provided for @vpAutoNextShortTitle.
  ///
  /// In zh, this message translates to:
  /// **'播完自动连播下一集'**
  String get vpAutoNextShortTitle;

  /// No description provided for @vpOsdAutoNextOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启自动连播下一集'**
  String get vpOsdAutoNextOn;

  /// No description provided for @vpOsdAutoNextOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭自动连播下一集'**
  String get vpOsdAutoNextOff;

  /// No description provided for @vpRememberProgressTitle.
  ///
  /// In zh, this message translates to:
  /// **'记住播放进度与断点续播'**
  String get vpRememberProgressTitle;

  /// No description provided for @vpRememberProgressSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'自动保存当前时间与集数，下次打开无缝续播'**
  String get vpRememberProgressSubtitle;

  /// No description provided for @vpOsdRememberOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启进度记忆'**
  String get vpOsdRememberOn;

  /// No description provided for @vpOsdRememberOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭进度记忆'**
  String get vpOsdRememberOff;

  /// No description provided for @vpSecAspect.
  ///
  /// In zh, this message translates to:
  /// **'画面比例'**
  String get vpSecAspect;

  /// No description provided for @vpOsdAspectChanged.
  ///
  /// In zh, this message translates to:
  /// **'画面比例：{mode}'**
  String vpOsdAspectChanged(String mode);

  /// No description provided for @vpSecAudioTracks.
  ///
  /// In zh, this message translates to:
  /// **'音频轨道'**
  String get vpSecAudioTracks;

  /// No description provided for @vpAudioDefaultTrack.
  ///
  /// In zh, this message translates to:
  /// **'当前使用默认音轨（自动选择）'**
  String get vpAudioDefaultTrack;

  /// No description provided for @vpAudioTrackNumber.
  ///
  /// In zh, this message translates to:
  /// **'音轨 #{id}'**
  String vpAudioTrackNumber(String id);

  /// No description provided for @vpOsdAudioSwitched.
  ///
  /// In zh, this message translates to:
  /// **'已切换音轨：{name}'**
  String vpOsdAudioSwitched(String name);

  /// No description provided for @vpSecQuickTools.
  ///
  /// In zh, this message translates to:
  /// **'快捷操作与快捷键'**
  String get vpSecQuickTools;

  /// No description provided for @vpSpeedBtnLabel.
  ///
  /// In zh, this message translates to:
  /// **'倍速 {speed}'**
  String vpSpeedBtnLabel(String speed);

  /// No description provided for @vpOpenExternalBtn.
  ///
  /// In zh, this message translates to:
  /// **'外部播放器打开'**
  String get vpOpenExternalBtn;

  /// No description provided for @vpShortcutPlayPause.
  ///
  /// In zh, this message translates to:
  /// **'播放/暂停'**
  String get vpShortcutPlayPause;

  /// No description provided for @vpShortcutSeek.
  ///
  /// In zh, this message translates to:
  /// **'快退/快进'**
  String get vpShortcutSeek;

  /// No description provided for @vpShortcutVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get vpShortcutVolume;

  /// No description provided for @vpShortcutDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'开关弹幕'**
  String get vpShortcutDanmaku;

  /// No description provided for @vpShortcutFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏'**
  String get vpShortcutFullscreen;

  /// No description provided for @vpShortcutSpeed.
  ///
  /// In zh, this message translates to:
  /// **'重置/调速'**
  String get vpShortcutSpeed;

  /// No description provided for @vpSecCurrentSpeed.
  ///
  /// In zh, this message translates to:
  /// **'当前倍速'**
  String get vpSecCurrentSpeed;

  /// No description provided for @vpSpeedPresetsHint.
  ///
  /// In zh, this message translates to:
  /// **'快捷预设（点击切换，× 删除自定义项）'**
  String get vpSpeedPresetsHint;

  /// No description provided for @vpSecCustomSpeed.
  ///
  /// In zh, this message translates to:
  /// **'自定义数值（0.25 ~ 4.0）'**
  String get vpSecCustomSpeed;

  /// No description provided for @vpCustomSpeedPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如 1.35 或 2.25'**
  String get vpCustomSpeedPlaceholder;

  /// No description provided for @vpApply.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get vpApply;

  /// No description provided for @vpInvalidSpeedRange.
  ///
  /// In zh, this message translates to:
  /// **'请输入 0.25 ~ 4.0 之间的数字'**
  String get vpInvalidSpeedRange;

  /// No description provided for @vpSavePresetBtn.
  ///
  /// In zh, this message translates to:
  /// **'+ 存预设'**
  String get vpSavePresetBtn;

  /// No description provided for @vpSetDefaultSpeedBtn.
  ///
  /// In zh, this message translates to:
  /// **'设为默认播放倍速 ({speed})'**
  String vpSetDefaultSpeedBtn(String speed);

  /// No description provided for @vpSecDanmakuToggle.
  ///
  /// In zh, this message translates to:
  /// **'弹幕开关与来源'**
  String get vpSecDanmakuToggle;

  /// No description provided for @vpEnableDanmakuTitle.
  ///
  /// In zh, this message translates to:
  /// **'启用弹幕层 (D)'**
  String get vpEnableDanmakuTitle;

  /// No description provided for @vpDanmakuEmptyStatus.
  ///
  /// In zh, this message translates to:
  /// **'当前未加载弹幕 · 已配置 {count} 个在线源'**
  String vpDanmakuEmptyStatus(int count);

  /// No description provided for @vpDanmakuLoadedStatus.
  ///
  /// In zh, this message translates to:
  /// **'已加载 {count} 条 · 来源：{source}'**
  String vpDanmakuLoadedStatus(int count, String source);

  /// No description provided for @vpUnknownSource.
  ///
  /// In zh, this message translates to:
  /// **'未知'**
  String get vpUnknownSource;

  /// No description provided for @vpMatchLoadDanmakuBtn.
  ///
  /// In zh, this message translates to:
  /// **'匹配/加载弹幕'**
  String get vpMatchLoadDanmakuBtn;

  /// No description provided for @vpSecAppearance.
  ///
  /// In zh, this message translates to:
  /// **'显示外观'**
  String get vpSecAppearance;

  /// No description provided for @vpDanmakuOffset.
  ///
  /// In zh, this message translates to:
  /// **'时间轴偏移'**
  String get vpDanmakuOffset;

  /// No description provided for @vpDanmakuOpacity.
  ///
  /// In zh, this message translates to:
  /// **'不透明度'**
  String get vpDanmakuOpacity;

  /// No description provided for @vpDanmakuFontSize.
  ///
  /// In zh, this message translates to:
  /// **'弹幕字号'**
  String get vpDanmakuFontSize;

  /// No description provided for @vpDanmakuArea.
  ///
  /// In zh, this message translates to:
  /// **'显示区域'**
  String get vpDanmakuArea;

  /// No description provided for @vpDanmakuScrollSpeed.
  ///
  /// In zh, this message translates to:
  /// **'滚动时长（越小越快）'**
  String get vpDanmakuScrollSpeed;

  /// No description provided for @vpSecFilters.
  ///
  /// In zh, this message translates to:
  /// **'过滤与屏蔽'**
  String get vpSecFilters;

  /// No description provided for @vpBlockTop.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽顶部'**
  String get vpBlockTop;

  /// No description provided for @vpBlockBottom.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽底部'**
  String get vpBlockBottom;

  /// No description provided for @vpBlockKeywordPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入屏蔽词后回车...'**
  String get vpBlockKeywordPlaceholder;

  /// No description provided for @vpSecSubLoadSwitch.
  ///
  /// In zh, this message translates to:
  /// **'加载与切换字幕'**
  String get vpSecSubLoadSwitch;

  /// No description provided for @vpLoadLocalSubBtn.
  ///
  /// In zh, this message translates to:
  /// **'加载本地字幕...'**
  String get vpLoadLocalSubBtn;

  /// No description provided for @vpSearchOnlineSubBtn.
  ///
  /// In zh, this message translates to:
  /// **'查找网络字幕'**
  String get vpSearchOnlineSubBtn;

  /// No description provided for @vpDisableSubBtn.
  ///
  /// In zh, this message translates to:
  /// **'关闭字幕'**
  String get vpDisableSubBtn;

  /// No description provided for @vpOsdSubDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭字幕'**
  String get vpOsdSubDisabled;

  /// No description provided for @vpActiveExternalSub.
  ///
  /// In zh, this message translates to:
  /// **'当前外挂字幕：{name}'**
  String vpActiveExternalSub(String name);

  /// No description provided for @vpSecLocalAndEmbeddedSubs.
  ///
  /// In zh, this message translates to:
  /// **'本地同目录与内嵌字幕'**
  String get vpSecLocalAndEmbeddedSubs;

  /// No description provided for @vpLocalSameDirSubs.
  ///
  /// In zh, this message translates to:
  /// **'本地同目录字幕'**
  String get vpLocalSameDirSubs;

  /// No description provided for @vpLocalNoSubsFound.
  ///
  /// In zh, this message translates to:
  /// **'同目录未检测到 .srt / .ass / .vtt 字幕文件'**
  String get vpLocalNoSubsFound;

  /// No description provided for @vpEmbeddedSubs.
  ///
  /// In zh, this message translates to:
  /// **'视频内嵌字幕轨'**
  String get vpEmbeddedSubs;

  /// No description provided for @vpEmbeddedNoSubs.
  ///
  /// In zh, this message translates to:
  /// **'当前视频无内嵌字幕轨'**
  String get vpEmbeddedNoSubs;

  /// No description provided for @vpSubTrackNumber.
  ///
  /// In zh, this message translates to:
  /// **'字幕轨 #{id}'**
  String vpSubTrackNumber(String id);

  /// No description provided for @vpSecSubStyle.
  ///
  /// In zh, this message translates to:
  /// **'字幕样式'**
  String get vpSecSubStyle;

  /// No description provided for @vpSubOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原始样式'**
  String get vpSubOriginal;

  /// No description provided for @vpSubScaled.
  ///
  /// In zh, this message translates to:
  /// **'原样缩放'**
  String get vpSubScaled;

  /// No description provided for @vpSubCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get vpSubCustom;

  /// No description provided for @vpSubOriginalHint.
  ///
  /// In zh, this message translates to:
  /// **'保留 ASS / SSA 的字体、颜色、位置和特效。普通文本字幕沿用自定义设置。'**
  String get vpSubOriginalHint;

  /// No description provided for @vpSubScaledHint.
  ///
  /// In zh, this message translates to:
  /// **'保留原有样式并调整字幕大小。定位特效可能受缩放影响。'**
  String get vpSubScaledHint;

  /// No description provided for @vpSubCustomHint.
  ///
  /// In zh, this message translates to:
  /// **'统一文字字幕的样式和位置，忽略原有排版与特效。图片字幕保留原貌。'**
  String get vpSubCustomHint;

  /// No description provided for @vpSubScale.
  ///
  /// In zh, this message translates to:
  /// **'整体缩放'**
  String get vpSubScale;

  /// No description provided for @vpSubOutline.
  ///
  /// In zh, this message translates to:
  /// **'黑色描边'**
  String get vpSubOutline;

  /// No description provided for @vpSubColor.
  ///
  /// In zh, this message translates to:
  /// **'文字颜色'**
  String get vpSubColor;

  /// No description provided for @vpSubWhite.
  ///
  /// In zh, this message translates to:
  /// **'白色'**
  String get vpSubWhite;

  /// No description provided for @vpSubGold.
  ///
  /// In zh, this message translates to:
  /// **'金黄'**
  String get vpSubGold;

  /// No description provided for @vpSubMint.
  ///
  /// In zh, this message translates to:
  /// **'薄荷绿'**
  String get vpSubMint;

  /// No description provided for @vpSubSky.
  ///
  /// In zh, this message translates to:
  /// **'天蓝'**
  String get vpSubSky;

  /// No description provided for @vpSubRose.
  ///
  /// In zh, this message translates to:
  /// **'粉色'**
  String get vpSubRose;

  /// No description provided for @vpSubFontYaHei.
  ///
  /// In zh, this message translates to:
  /// **'微软雅黑'**
  String get vpSubFontYaHei;

  /// No description provided for @vpSubFontSong.
  ///
  /// In zh, this message translates to:
  /// **'宋体'**
  String get vpSubFontSong;

  /// No description provided for @vpSubFontHei.
  ///
  /// In zh, this message translates to:
  /// **'黑体'**
  String get vpSubFontHei;

  /// No description provided for @vpSubFontKai.
  ///
  /// In zh, this message translates to:
  /// **'楷体'**
  String get vpSubFontKai;

  /// No description provided for @vpSubFontSize.
  ///
  /// In zh, this message translates to:
  /// **'字幕字号'**
  String get vpSubFontSize;

  /// No description provided for @vpSubBottomMargin.
  ///
  /// In zh, this message translates to:
  /// **'字幕底部边距'**
  String get vpSubBottomMargin;

  /// No description provided for @vpSecAutoPlay.
  ///
  /// In zh, this message translates to:
  /// **'连播设置'**
  String get vpSecAutoPlay;

  /// No description provided for @vpDlgCustomDanmakuDefaultName.
  ///
  /// In zh, this message translates to:
  /// **'自定义弹幕源'**
  String get vpDlgCustomDanmakuDefaultName;

  /// No description provided for @vpDlgAddDanmakuTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加自定义弹幕源'**
  String get vpDlgAddDanmakuTitle;

  /// No description provided for @vpDlgEditDanmakuTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑弹幕源'**
  String get vpDlgEditDanmakuTitle;

  /// No description provided for @vpDlgDanmakuEditorSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'兼容弹弹play v2 接口、自定义 JSON/XML API 或直链模板'**
  String get vpDlgDanmakuEditorSubtitle;

  /// No description provided for @vpDlgProtocolType.
  ///
  /// In zh, this message translates to:
  /// **'协议类型'**
  String get vpDlgProtocolType;

  /// No description provided for @vpDlgProtoDandan.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play 协议'**
  String get vpDlgProtoDandan;

  /// No description provided for @vpDlgProtoDandanShort.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play'**
  String get vpDlgProtoDandanShort;

  /// No description provided for @vpDlgProtoGeneric.
  ///
  /// In zh, this message translates to:
  /// **'通用 JSON/XML'**
  String get vpDlgProtoGeneric;

  /// No description provided for @vpDlgProtoGenericShort.
  ///
  /// In zh, this message translates to:
  /// **'自定义 API'**
  String get vpDlgProtoGenericShort;

  /// No description provided for @vpDlgProtoDirect.
  ///
  /// In zh, this message translates to:
  /// **'直链模板'**
  String get vpDlgProtoDirect;

  /// No description provided for @vpDlgDanmakuName.
  ///
  /// In zh, this message translates to:
  /// **'弹幕源名称'**
  String get vpDlgDanmakuName;

  /// No description provided for @vpDlgDanmakuNamePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：自建弹幕服务'**
  String get vpDlgDanmakuNamePlaceholder;

  /// No description provided for @vpDlgDanmakuUrl.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址 / 模板 URL'**
  String get vpDlgDanmakuUrl;

  /// No description provided for @vpDlgSearchPathOpt.
  ///
  /// In zh, this message translates to:
  /// **'搜索路径（选填）'**
  String get vpDlgSearchPathOpt;

  /// No description provided for @vpDlgCommentPathOpt.
  ///
  /// In zh, this message translates to:
  /// **'弹幕路径（选填）'**
  String get vpDlgCommentPathOpt;

  /// No description provided for @vpDlgCustomHeadersOpt.
  ///
  /// In zh, this message translates to:
  /// **'自定义请求头（选填，导出备份时会自动脱敏）'**
  String get vpDlgCustomHeadersOpt;

  /// No description provided for @vpDlgHeaderNamePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'Header 名（如 Authorization）'**
  String get vpDlgHeaderNamePlaceholder;

  /// No description provided for @vpDlgHeaderValuePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'Header 值'**
  String get vpDlgHeaderValuePlaceholder;

  /// No description provided for @vpDlgDanmakuManagerSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'添加弹弹play 兼容接口或自定义弹幕服务器，支持多源匹配与开关切换'**
  String get vpDlgDanmakuManagerSubtitle;

  /// No description provided for @vpDlgNoDanmakuSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加在线弹幕源'**
  String get vpDlgNoDanmakuSourcesTitle;

  /// No description provided for @vpDlgNoDanmakuSourcesHint.
  ///
  /// In zh, this message translates to:
  /// **'点击下方「添加弹幕源」填入服务器地址，也可随时在播放器内直接加载本地 .xml / .ass 弹幕文件。'**
  String get vpDlgNoDanmakuSourcesHint;

  /// No description provided for @vpDlgAddDanmakuBtn.
  ///
  /// In zh, this message translates to:
  /// **'添加弹幕源'**
  String get vpDlgAddDanmakuBtn;

  /// No description provided for @vpDlgErrNoEnabledDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'尚未启用在线弹幕源，请先点击「管理弹幕源」添加。'**
  String get vpDlgErrNoEnabledDanmaku;

  /// No description provided for @vpDlgErrFetchDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'拉取弹幕失败：{error}'**
  String vpDlgErrFetchDanmaku(String error);

  /// No description provided for @vpDlgErrParseLocalDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'解析本地弹幕失败：{error}'**
  String vpDlgErrParseLocalDanmaku(String error);

  /// No description provided for @vpDlgErrDirectDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'加载直链弹幕失败：{error}'**
  String vpDlgErrDirectDanmaku(String error);

  /// No description provided for @vpDlgDanmakuPickerTitle.
  ///
  /// In zh, this message translates to:
  /// **'匹配与加载弹幕'**
  String get vpDlgDanmakuPickerTitle;

  /// No description provided for @vpDlgDanmakuPickerSubEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {count} 个在线弹幕源，同时支持本地 XML/ASS/JSON 与直链加载'**
  String vpDlgDanmakuPickerSubEnabled(int count);

  /// No description provided for @vpDlgDanmakuPickerSubNone.
  ///
  /// In zh, this message translates to:
  /// **'支持本地 .xml/.ass 弹幕、直链 URL，或添加自定义在线弹幕源'**
  String get vpDlgDanmakuPickerSubNone;

  /// No description provided for @vpDlgLoadLocalDanmakuBtn.
  ///
  /// In zh, this message translates to:
  /// **'加载本地弹幕...'**
  String get vpDlgLoadLocalDanmakuBtn;

  /// No description provided for @vpDlgManageDanmakuCountBtn.
  ///
  /// In zh, this message translates to:
  /// **'管理弹幕源 ({count})'**
  String vpDlgManageDanmakuCountBtn(int count);

  /// No description provided for @vpDlgAutoMatchFileBtn.
  ///
  /// In zh, this message translates to:
  /// **'按文件自动匹配'**
  String get vpDlgAutoMatchFileBtn;

  /// No description provided for @vpDlgDanmakuSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入番剧/影片关键词搜索在线弹幕...'**
  String get vpDlgDanmakuSearchPlaceholder;

  /// No description provided for @vpDlgSearchDanmakuBtn.
  ///
  /// In zh, this message translates to:
  /// **'搜索弹幕'**
  String get vpDlgSearchDanmakuBtn;

  /// No description provided for @vpDlgDirectUrlPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'或粘贴弹幕直链 URL（XML / JSON / ASS）...'**
  String get vpDlgDirectUrlPlaceholder;

  /// No description provided for @vpDlgLoadDirectBtn.
  ///
  /// In zh, this message translates to:
  /// **'加载直链'**
  String get vpDlgLoadDirectBtn;

  /// No description provided for @vpDlgParsingDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'正在解析弹幕数据...'**
  String get vpDlgParsingDanmaku;

  /// No description provided for @vpDlgSearchingDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'正在匹配与搜索在线弹幕...'**
  String get vpDlgSearchingDanmaku;

  /// No description provided for @vpDlgTestDanmakuBtn.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get vpDlgTestDanmakuBtn;

  /// No description provided for @vpDlgTestDanmakuOk.
  ///
  /// In zh, this message translates to:
  /// **'连接正常（{seconds}s · 返回 {count} 条候选）'**
  String vpDlgTestDanmakuOk(String seconds, int count);

  /// No description provided for @vpDlgTestDanmakuFail.
  ///
  /// In zh, this message translates to:
  /// **'连接失败：{error}'**
  String vpDlgTestDanmakuFail(String error);

  /// No description provided for @vpDlgDanmakuEmptyNoSource.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加在线弹幕源，可点击上方「管理弹幕源」添加，或直接加载本地/直链弹幕。'**
  String get vpDlgDanmakuEmptyNoSource;

  /// No description provided for @vpDlgDanmakuEmptyNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'暂无匹配结果，可尝试简化片名后点击「搜索弹幕」。'**
  String get vpDlgDanmakuEmptyNoMatch;

  /// No description provided for @vpDlgLoadBtn.
  ///
  /// In zh, this message translates to:
  /// **'加载'**
  String get vpDlgLoadBtn;

  /// No description provided for @vpDlgSubErrNoConfig.
  ///
  /// In zh, this message translates to:
  /// **'请先填写 OpenSubtitles API Key 或自定义字幕搜索 API 地址。'**
  String get vpDlgSubErrNoConfig;

  /// No description provided for @vpDlgSubErrEmptyContent.
  ///
  /// In zh, this message translates to:
  /// **'未能下载到有效字幕内容'**
  String get vpDlgSubErrEmptyContent;

  /// No description provided for @vpDlgSubErrDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载字幕失败：{error}'**
  String vpDlgSubErrDownload(String error);

  /// No description provided for @vpDlgSubSearchSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支持 OpenSubtitles REST API v1 与自定义字幕搜索源，保存时绝不覆盖原文件'**
  String get vpDlgSubSearchSubtitle;

  /// No description provided for @vpDlgSubQueryPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入影片名或剧集名（如 SeriesName S01E01）...'**
  String get vpDlgSubQueryPlaceholder;

  /// No description provided for @vpDlgLangZhCn.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get vpDlgLangZhCn;

  /// No description provided for @vpDlgLangZhTw.
  ///
  /// In zh, this message translates to:
  /// **'繁体中文'**
  String get vpDlgLangZhTw;

  /// No description provided for @vpDlgLangJa.
  ///
  /// In zh, this message translates to:
  /// **'日本語'**
  String get vpDlgLangJa;

  /// No description provided for @vpDlgLangAll.
  ///
  /// In zh, this message translates to:
  /// **'全部语言'**
  String get vpDlgLangAll;

  /// No description provided for @vpDlgSubConfigTooltip.
  ///
  /// In zh, this message translates to:
  /// **'配置字幕源 / API Key'**
  String get vpDlgSubConfigTooltip;

  /// No description provided for @vpDlgOpenSubKeyLabel.
  ///
  /// In zh, this message translates to:
  /// **'OpenSubtitles API Key（选填，本机经 DPAPI 加密存储且不随备份外传）'**
  String get vpDlgOpenSubKeyLabel;

  /// No description provided for @vpDlgOpenSubKeyPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 OpenSubtitles.com API Key...'**
  String get vpDlgOpenSubKeyPlaceholder;

  /// No description provided for @vpDlgCustomSubApiLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义字幕搜索 API 地址（选填，支持 {query} 与 {lang} 占位符）'**
  String vpDlgCustomSubApiLabel(Object lang, Object query);

  /// No description provided for @vpDlgSaveConfigAndSearch.
  ///
  /// In zh, this message translates to:
  /// **'保存配置并搜索'**
  String get vpDlgSaveConfigAndSearch;

  /// No description provided for @vpDlgDownloadingSub.
  ///
  /// In zh, this message translates to:
  /// **'正在下载并解码字幕...'**
  String get vpDlgDownloadingSub;

  /// No description provided for @vpDlgSubIdleHint.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词并点击「搜索」获取网络字幕候选'**
  String get vpDlgSubIdleHint;

  /// No description provided for @vpDlgSubDownloadsCount.
  ///
  /// In zh, this message translates to:
  /// **' · {count} 次下载'**
  String vpDlgSubDownloadsCount(int count);

  /// No description provided for @vpDlgSaveAndLoadBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存并加载'**
  String get vpDlgSaveAndLoadBtn;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @edit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get edit;

  /// No description provided for @done.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get done;

  /// No description provided for @odNextChapterPreloaded.
  ///
  /// In zh, this message translates to:
  /// **'下一章已预加载'**
  String get odNextChapterPreloaded;

  /// No description provided for @odChapterCachedTag.
  ///
  /// In zh, this message translates to:
  /// **'已缓存'**
  String get odChapterCachedTag;

  /// No description provided for @sidebarCollectionsCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起合集'**
  String get sidebarCollectionsCollapse;

  /// No description provided for @sidebarCollectionsExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开合集'**
  String get sidebarCollectionsExpand;

  /// No description provided for @sidebarCollectionDragHint.
  ///
  /// In zh, this message translates to:
  /// **'拖动调整顺序'**
  String get sidebarCollectionDragHint;

  /// No description provided for @sidebarCollectionMoveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get sidebarCollectionMoveUp;

  /// No description provided for @sidebarCollectionMoveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get sidebarCollectionMoveDown;

  /// No description provided for @sidebarCollectionMoveTop.
  ///
  /// In zh, this message translates to:
  /// **'置顶'**
  String get sidebarCollectionMoveTop;

  /// No description provided for @osmValidateSourcesBtn.
  ///
  /// In zh, this message translates to:
  /// **'检验源'**
  String get osmValidateSourcesBtn;

  /// No description provided for @osmStopValidateBtn.
  ///
  /// In zh, this message translates to:
  /// **'停止检验'**
  String get osmStopValidateBtn;

  /// No description provided for @osmValidateProgress.
  ///
  /// In zh, this message translates to:
  /// **'正在快速检验 {completed} / {total}（列表通过 {valid} · 失效 {invalid}）…'**
  String osmValidateProgress(int completed, int total, int valid, int invalid);

  /// No description provided for @osmValidateSummary.
  ///
  /// In zh, this message translates to:
  /// **'快速检验完成：列表通过 {valid} · 失效 {invalid}（视频可播性请用「抽检播放」）'**
  String osmValidateSummary(int valid, int invalid);

  /// No description provided for @osmValidateAllHealthy.
  ///
  /// In zh, this message translates to:
  /// **'全部 {count} 个规则源列表/搜索快速检验通过'**
  String osmValidateAllHealthy(int count);

  /// No description provided for @osmValidateStatusValid.
  ///
  /// In zh, this message translates to:
  /// **'正常'**
  String get osmValidateStatusValid;

  /// No description provided for @osmValidateStatusInvalid.
  ///
  /// In zh, this message translates to:
  /// **'失效'**
  String get osmValidateStatusInvalid;

  /// No description provided for @osmValidateValidTooltip.
  ///
  /// In zh, this message translates to:
  /// **'检验通过：命中 {hits} 条结果（耗时 {ms} ms）'**
  String osmValidateValidTooltip(int hits, int ms);

  /// No description provided for @osmValidateErrUnconfigured.
  ///
  /// In zh, this message translates to:
  /// **'未配置 searchUrl 或 exploreUrl'**
  String get osmValidateErrUnconfigured;

  /// No description provided for @osmValidateErrAndroidOnly.
  ///
  /// In zh, this message translates to:
  /// **'依赖仅限安卓原生接口（{fields}）'**
  String osmValidateErrAndroidOnly(String fields);

  /// No description provided for @osmValidateErrJsDisabled.
  ///
  /// In zh, this message translates to:
  /// **'需要 QuickJS 沙箱（当前已在设置中关闭）'**
  String get osmValidateErrJsDisabled;

  /// No description provided for @osmValidateErrTimeout.
  ///
  /// In zh, this message translates to:
  /// **'请求超时'**
  String get osmValidateErrTimeout;

  /// No description provided for @osmValidateErrNoResults.
  ///
  /// In zh, this message translates to:
  /// **'发现与搜索均未返回有效结果'**
  String get osmValidateErrNoResults;

  /// No description provided for @osmValidatePrevErrorTooltip.
  ///
  /// In zh, this message translates to:
  /// **'上次记录异常：{error}'**
  String osmValidatePrevErrorTooltip(String error);

  /// No description provided for @osmRemoveInvalidBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键移除失效源 ({count})'**
  String osmRemoveInvalidBtn(int count);

  /// No description provided for @osmDisableInvalidBtn.
  ///
  /// In zh, this message translates to:
  /// **'仅停用失效源'**
  String get osmDisableInvalidBtn;

  /// No description provided for @osmRemoveInvalidTitle.
  ///
  /// In zh, this message translates to:
  /// **'移除失效规则源'**
  String get osmRemoveInvalidTitle;

  /// No description provided for @osmRemoveInvalidBody.
  ///
  /// In zh, this message translates to:
  /// **'以下 {count} 个规则源未能通过可用性检验，确认一键移除？移除后可在需要时重新导入。'**
  String osmRemoveInvalidBody(int count);

  /// No description provided for @osmConfirmRemoveInvalidBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认移除 {count} 个失效源'**
  String osmConfirmRemoveInvalidBtn(int count);

  /// No description provided for @osmRemoveInvalidDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'已移除失效源'**
  String get osmRemoveInvalidDoneTitle;

  /// No description provided for @osmRemoveInvalidDoneMsg.
  ///
  /// In zh, this message translates to:
  /// **'已清理 {count} 个失效规则源'**
  String osmRemoveInvalidDoneMsg(int count);

  /// No description provided for @osmDisableInvalidDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'已停用失效源'**
  String get osmDisableInvalidDoneTitle;

  /// No description provided for @osmDisableInvalidDoneMsg.
  ///
  /// In zh, this message translates to:
  /// **'已停用 {count} 个失效规则源'**
  String osmDisableInvalidDoneMsg(int count);

  /// No description provided for @osmValidateClearTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起检验结果'**
  String get osmValidateClearTooltip;

  /// No description provided for @osmConnectServerBtn.
  ///
  /// In zh, this message translates to:
  /// **'连接服务/播客'**
  String get osmConnectServerBtn;

  /// No description provided for @osmConnectServerTitle.
  ///
  /// In zh, this message translates to:
  /// **'连接自建服务或播客 RSS'**
  String get osmConnectServerTitle;

  /// No description provided for @osmConnectServerSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支持 Jellyfin、Emby、Navidrome / Subsonic、Calibre (OPDS) 自建媒体库与标准 Podcast RSS 订阅，凭据本机 DPAPI 加密存储且不随备份外传'**
  String get osmConnectServerSubtitle;

  /// No description provided for @osmServerTypeJellyfin.
  ///
  /// In zh, this message translates to:
  /// **'Jellyfin'**
  String get osmServerTypeJellyfin;

  /// No description provided for @osmServerTypeEmby.
  ///
  /// In zh, this message translates to:
  /// **'Emby'**
  String get osmServerTypeEmby;

  /// No description provided for @osmServerTypeSubsonic.
  ///
  /// In zh, this message translates to:
  /// **'Navidrome / Subsonic'**
  String get osmServerTypeSubsonic;

  /// No description provided for @osmServerTypeOpds.
  ///
  /// In zh, this message translates to:
  /// **'Calibre OPDS'**
  String get osmServerTypeOpds;

  /// No description provided for @osmServerTypePodcast.
  ///
  /// In zh, this message translates to:
  /// **'播客 RSS'**
  String get osmServerTypePodcast;

  /// No description provided for @osmServerNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'显示名称（选填）'**
  String get osmServerNameLabel;

  /// No description provided for @osmServerUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务地址 / Feed URL'**
  String get osmServerUrlLabel;

  /// No description provided for @osmServerApiKeyLabel.
  ///
  /// In zh, this message translates to:
  /// **'API Key / 访问令牌（选填）'**
  String get osmServerApiKeyLabel;

  /// No description provided for @osmServerUserIdLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户 ID（选填，留空自动识别）'**
  String get osmServerUserIdLabel;

  /// No description provided for @osmServerUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名（选填）'**
  String get osmServerUsernameLabel;

  /// No description provided for @osmServerPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'密码（选填）'**
  String get osmServerPasswordLabel;

  /// No description provided for @osmServerMediaTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'媒体分类'**
  String get osmServerMediaTypeLabel;

  /// No description provided for @osmServerConnectSaveBtn.
  ///
  /// In zh, this message translates to:
  /// **'连接并保存'**
  String get osmServerConnectSaveBtn;

  /// No description provided for @osmServerSavedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已添加服务源'**
  String get osmServerSavedTitle;

  /// No description provided for @osmServerSavedMsg.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」已保存并启用'**
  String osmServerSavedMsg(String name);

  /// No description provided for @osmImportSkippedMsg.
  ///
  /// In zh, this message translates to:
  /// **'成功导入 {count} 个源，已自动跳过 {skipped} 个仅限安卓端的爬虫项'**
  String osmImportSkippedMsg(int count, int skipped);

  /// No description provided for @osmMultiFormatHint.
  ///
  /// In zh, this message translates to:
  /// **'支持 MediaNook/Legado/异次元 JSON、Venera / MusicFree / 落雪(LX) .js、TVBox 配置、OPML 及 RSS/OPDS'**
  String get osmMultiFormatHint;

  /// No description provided for @osmImportMenuBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get osmImportMenuBtn;

  /// No description provided for @osmImportMenuPasteDesc.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 JSON / TVBox / DRPY / 直播 .m3u / Venera / MusicFree / 落雪 .js'**
  String get osmImportMenuPasteDesc;

  /// No description provided for @osmImportMenuFileDesc.
  ///
  /// In zh, this message translates to:
  /// **'选择本地 .json / .js / .m3u / .txt / .opml / .xml 文件'**
  String get osmImportMenuFileDesc;

  /// No description provided for @osmImportMenuUrlDesc.
  ///
  /// In zh, this message translates to:
  /// **'从 TVBox 远程配置（含加密/图片壳）、直播源、Venera 或 MusicFree 链接拉取'**
  String get osmImportMenuUrlDesc;

  /// No description provided for @osmImportMenuServerDesc.
  ///
  /// In zh, this message translates to:
  /// **'配置 Jellyfin、Emby、Navidrome/Subsonic、OPDS 或播客'**
  String get osmImportMenuServerDesc;

  /// No description provided for @osmSelectiveImportTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择要导入的规则源'**
  String get osmSelectiveImportTitle;

  /// No description provided for @osmSelectiveImportSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'已解析 {total} 个规则源，请勾选需要导入的条目'**
  String osmSelectiveImportSubtitle(int total);

  /// No description provided for @osmSelectiveImportSubtitleSkipped.
  ///
  /// In zh, this message translates to:
  /// **'已解析 {total} 个规则源（已跳过 {skipped} 个仅限安卓端爬虫），请勾选需要导入的条目'**
  String osmSelectiveImportSubtitleSkipped(int total, int skipped);

  /// No description provided for @osmSelectiveImportSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'按名称、域名或分组筛选...'**
  String get osmSelectiveImportSearchPlaceholder;

  /// No description provided for @osmSelectiveImportCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {selected} / {total}'**
  String osmSelectiveImportCount(int selected, int total);

  /// No description provided for @osmSelectiveImportFilteredCount.
  ///
  /// In zh, this message translates to:
  /// **'筛选 {shown} 项 · 已选 {selected} / {total}'**
  String osmSelectiveImportFilteredCount(int shown, int selected, int total);

  /// No description provided for @osmSelectiveImportSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get osmSelectiveImportSelectAll;

  /// No description provided for @osmSelectiveImportClearAll.
  ///
  /// In zh, this message translates to:
  /// **'全不选'**
  String get osmSelectiveImportClearAll;

  /// No description provided for @osmSelectiveImportInvert.
  ///
  /// In zh, this message translates to:
  /// **'反选'**
  String get osmSelectiveImportInvert;

  /// No description provided for @osmSelectiveImportOnlyNew.
  ///
  /// In zh, this message translates to:
  /// **'仅选新增'**
  String get osmSelectiveImportOnlyNew;

  /// No description provided for @osmSelectiveImportExistingBadge.
  ///
  /// In zh, this message translates to:
  /// **'已存在'**
  String get osmSelectiveImportExistingBadge;

  /// No description provided for @osmSelectiveImportConfirmBtn.
  ///
  /// In zh, this message translates to:
  /// **'导入选中 ({count})'**
  String osmSelectiveImportConfirmBtn(int count);

  /// No description provided for @osmSelectiveImportNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'当前筛选条件下没有匹配的规则源'**
  String get osmSelectiveImportNoMatch;

  /// No description provided for @stOnlineAudioQualityTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线音频偏好音质'**
  String get stOnlineAudioQualityTitle;

  /// No description provided for @stOnlineAudioQualitySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'播放在线音频时优先尝试的音质档位，目标源不支持时自动平滑降级'**
  String get stOnlineAudioQualitySubtitle;

  /// No description provided for @stAudioQualityAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动（最高可用）'**
  String get stAudioQualityAuto;

  /// No description provided for @stAudioQualityFlac24.
  ///
  /// In zh, this message translates to:
  /// **'无损母带 (FLAC 24bit)'**
  String get stAudioQualityFlac24;

  /// No description provided for @stAudioQualityFlac.
  ///
  /// In zh, this message translates to:
  /// **'无损 (FLAC)'**
  String get stAudioQualityFlac;

  /// No description provided for @stAudioQuality320k.
  ///
  /// In zh, this message translates to:
  /// **'高品质 (320k)'**
  String get stAudioQuality320k;

  /// No description provided for @stAudioQuality128k.
  ///
  /// In zh, this message translates to:
  /// **'标准 (128k)'**
  String get stAudioQuality128k;

  /// No description provided for @stOnlineLxResolverTitle.
  ///
  /// In zh, this message translates to:
  /// **'启用落雪（LX Music）换源与无损解析'**
  String get stOnlineLxResolverTitle;

  /// No description provided for @stOnlineLxResolverSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'播放在线音频遇到受限/解析失败或选择无损音质时，自动调用已启用的落雪 .js 自定义源解析直链'**
  String get stOnlineLxResolverSubtitle;

  /// No description provided for @osmSearchSourcesPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索源名称、域名或引擎…'**
  String get osmSearchSourcesPlaceholder;

  /// No description provided for @osmSearchNoMatchTitle.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的规则源'**
  String get osmSearchNoMatchTitle;

  /// No description provided for @osmSearchNoMatchSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'尝试更换关键词或清除筛选条件'**
  String get osmSearchNoMatchSubtitle;

  /// No description provided for @odSearchSourceDropdownPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索已启用源…'**
  String get odSearchSourceDropdownPlaceholder;

  /// No description provided for @odDropdownNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的选项'**
  String get odDropdownNoMatch;

  /// No description provided for @odLxResolverReadyPill.
  ///
  /// In zh, this message translates to:
  /// **'LX 解析源 ({count})'**
  String odLxResolverReadyPill(int count);

  /// No description provided for @odLxResolverReadyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'落雪（LX Music）自定义源仅负责音频直链解析与无损换源，不提供搜索接口。请配合 MusicFree / 自建服 / 规则音频源搜索音乐，播放时将自动联动落雪源解析。'**
  String get odLxResolverReadyTooltip;

  /// No description provided for @odNoSearchLxOnlyMessage.
  ///
  /// In zh, this message translates to:
  /// **'当前仅启用了落雪（LX Music）解析源，它不包含搜索接口；请同时启用至少一个 MusicFree 或其他支持搜索的音频源，搜索并播放时会自动联动落雪源解析'**
  String get odNoSearchLxOnlyMessage;

  /// No description provided for @audioQualityTooltip.
  ///
  /// In zh, this message translates to:
  /// **'音质规格：{details}'**
  String audioQualityTooltip(String details);

  /// No description provided for @audioBufferedLabel.
  ///
  /// In zh, this message translates to:
  /// **'已缓冲 {percent}%'**
  String audioBufferedLabel(int percent);

  /// No description provided for @odMultiSourceBadge.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个源'**
  String odMultiSourceBadge(int count);

  /// No description provided for @odAggregatedPageResultSummary.
  ///
  /// In zh, this message translates to:
  /// **'第 {page} 页 · {workCount} 部作品（聚合 {sourceHits} 条来源）'**
  String odAggregatedPageResultSummary(int page, int workCount, int sourceHits);

  /// No description provided for @odSwitchSourceBtn.
  ///
  /// In zh, this message translates to:
  /// **'换源'**
  String get odSwitchSourceBtn;

  /// No description provided for @odSwitchSourceCountBtn.
  ///
  /// In zh, this message translates to:
  /// **'换源 ({count})'**
  String odSwitchSourceCountBtn(int count);

  /// No description provided for @odAvailableSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'可用来源 ({count})'**
  String odAvailableSourcesTitle(int count);

  /// No description provided for @odSwitchSourceModalTitle.
  ///
  /// In zh, this message translates to:
  /// **'切换来源'**
  String get odSwitchSourceModalTitle;

  /// No description provided for @odSwitchSourceModalSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'为《{title}》选择或搜索其他可用源'**
  String odSwitchSourceModalSubtitle(String title);

  /// No description provided for @odSwitchSourceSearchMoreBtn.
  ///
  /// In zh, this message translates to:
  /// **'搜索更多源'**
  String get odSwitchSourceSearchMoreBtn;

  /// No description provided for @odSwitchSourceSearchingMore.
  ///
  /// In zh, this message translates to:
  /// **'正在并发搜索其他启用源…'**
  String get odSwitchSourceSearchingMore;

  /// No description provided for @odSwitchSourceCurrentBadge.
  ///
  /// In zh, this message translates to:
  /// **'当前源'**
  String get odSwitchSourceCurrentBadge;

  /// No description provided for @odSwitchSourceSwitchedToast.
  ///
  /// In zh, this message translates to:
  /// **'已切换至「{sourceName}」'**
  String odSwitchSourceSwitchedToast(String sourceName);

  /// No description provided for @odSwitchSourceNoMoreFound.
  ///
  /// In zh, this message translates to:
  /// **'其他启用源中暂未找到同名作品'**
  String get odSwitchSourceNoMoreFound;

  /// No description provided for @odSwitchSourceTryAnotherBtn.
  ///
  /// In zh, this message translates to:
  /// **'切换其他源'**
  String get odSwitchSourceTryAnotherBtn;

  /// No description provided for @vpSwitchSourceBtn.
  ///
  /// In zh, this message translates to:
  /// **'换源'**
  String get vpSwitchSourceBtn;

  /// No description provided for @vpSwitchSourceCountBtn.
  ///
  /// In zh, this message translates to:
  /// **'换源 ({count})'**
  String vpSwitchSourceCountBtn(int count);

  /// No description provided for @vpDrawerSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'切换视频源'**
  String get vpDrawerSourcesTitle;

  /// No description provided for @vpDrawerSourcesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 个可用来源'**
  String vpDrawerSourcesSubtitle(int count);

  /// No description provided for @vpCurrentResolutionLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前画面：{resolution}'**
  String vpCurrentResolutionLabel(String resolution);

  /// No description provided for @vpOsdSwitchedSource.
  ///
  /// In zh, this message translates to:
  /// **'已切换至「{sourceName}」· {episodeTitle}'**
  String vpOsdSwitchedSource(String sourceName, String episodeTitle);

  /// No description provided for @vpOsdSwitchSourceFailed.
  ///
  /// In zh, this message translates to:
  /// **'换源失败：{error}'**
  String vpOsdSwitchSourceFailed(String error);

  /// No description provided for @vpDanmakuHeatmapTooltip.
  ///
  /// In zh, this message translates to:
  /// **'{time} · {count} 条弹幕'**
  String vpDanmakuHeatmapTooltip(String time, int count);

  /// No description provided for @vpDanmakuHeatmapToggleTitle.
  ///
  /// In zh, this message translates to:
  /// **'进度条弹幕热力图'**
  String get vpDanmakuHeatmapToggleTitle;

  /// No description provided for @vpDanmakuHeatmapToggleSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在进度条上方以曲线展示全片弹幕密度分布'**
  String get vpDanmakuHeatmapToggleSubtitle;

  /// No description provided for @qualityTagBlueRay.
  ///
  /// In zh, this message translates to:
  /// **'蓝光'**
  String get qualityTagBlueRay;

  /// No description provided for @qualityTagHd.
  ///
  /// In zh, this message translates to:
  /// **'高清'**
  String get qualityTagHd;

  /// No description provided for @qualityTagSd.
  ///
  /// In zh, this message translates to:
  /// **'标清'**
  String get qualityTagSd;

  /// No description provided for @qualityTagCam.
  ///
  /// In zh, this message translates to:
  /// **'枪版'**
  String get qualityTagCam;

  /// No description provided for @qualityTagLossless.
  ///
  /// In zh, this message translates to:
  /// **'无损'**
  String get qualityTagLossless;

  /// No description provided for @qualityTagLive.
  ///
  /// In zh, this message translates to:
  /// **'直播'**
  String get qualityTagLive;

  /// No description provided for @osmBrowseOnlyBadge.
  ///
  /// In zh, this message translates to:
  /// **'仅浏览'**
  String get osmBrowseOnlyBadge;

  /// No description provided for @osmBrowseOnlyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'该源配置为仅浏览（searchable: false），不参与关键词搜索，仍可在「发现」页面浏览并播放'**
  String get osmBrowseOnlyTooltip;

  /// No description provided for @odNoSearchBrowseOnlyMessage.
  ///
  /// In zh, this message translates to:
  /// **'当前所选规则源均为「仅浏览」源（不支持关键词搜索），请点击「发现」浏览列表或切换其他源'**
  String get odNoSearchBrowseOnlyMessage;

  /// No description provided for @osmValidateStatusExploreOk.
  ///
  /// In zh, this message translates to:
  /// **'发现页可用'**
  String get osmValidateStatusExploreOk;

  /// No description provided for @osmValidateStatusSearchOk.
  ///
  /// In zh, this message translates to:
  /// **'搜索有结果'**
  String get osmValidateStatusSearchOk;

  /// No description provided for @osmValidateStatusLxOk.
  ///
  /// In zh, this message translates to:
  /// **'LX 就绪'**
  String get osmValidateStatusLxOk;

  /// No description provided for @osmValidateExploreOkTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发现页可用：命中 {hits} 条（{ms} ms）· 仅验证列表可达，视频拉流请用「抽检播放」'**
  String osmValidateExploreOkTooltip(int hits, int ms);

  /// No description provided for @osmValidateSearchOkTooltip.
  ///
  /// In zh, this message translates to:
  /// **'搜索有结果：命中 {hits} 条（{ms} ms）· 仅验证搜索列表，视频拉流请用「抽检播放」'**
  String osmValidateSearchOkTooltip(int hits, int ms);

  /// No description provided for @osmValidateLxOkTooltip.
  ///
  /// In zh, this message translates to:
  /// **'落雪解析就绪：支持 {hits} 个平台（{ms} ms）'**
  String osmValidateLxOkTooltip(int hits, int ms);

  /// No description provided for @osmSpotCheckPlaybackBtn.
  ///
  /// In zh, this message translates to:
  /// **'抽检播放'**
  String get osmSpotCheckPlaybackBtn;

  /// No description provided for @osmSpotCheckPlaybackTooltip.
  ///
  /// In zh, this message translates to:
  /// **'按播放器相同代理与请求头依次抽检：列表 → 详情目录 → 播放清单 → 首分片/前段字节（单条坏链不计入失效源）'**
  String get osmSpotCheckPlaybackTooltip;

  /// No description provided for @osmSpotCheckStageList.
  ///
  /// In zh, this message translates to:
  /// **'列表阶段'**
  String get osmSpotCheckStageList;

  /// No description provided for @osmSpotCheckStageDetail.
  ///
  /// In zh, this message translates to:
  /// **'详情目录阶段'**
  String get osmSpotCheckStageDetail;

  /// No description provided for @osmSpotCheckStageResolve.
  ///
  /// In zh, this message translates to:
  /// **'解析地址阶段'**
  String get osmSpotCheckStageResolve;

  /// No description provided for @osmSpotCheckStageManifest.
  ///
  /// In zh, this message translates to:
  /// **'播放清单阶段'**
  String get osmSpotCheckStageManifest;

  /// No description provided for @osmSpotCheckStageSegment.
  ///
  /// In zh, this message translates to:
  /// **'首分片阶段'**
  String get osmSpotCheckStageSegment;

  /// No description provided for @osmSpotCheckStageDirect.
  ///
  /// In zh, this message translates to:
  /// **'直链字节阶段'**
  String get osmSpotCheckStageDirect;

  /// No description provided for @osmSpotCheckOkSummary.
  ///
  /// In zh, this message translates to:
  /// **'抽检可播：{title}（{route} · 已读 {kb} KB · {ms} ms）'**
  String osmSpotCheckOkSummary(String title, String route, String kb, int ms);

  /// No description provided for @vpSwitchRouteBtn.
  ///
  /// In zh, this message translates to:
  /// **'换线路'**
  String get vpSwitchRouteBtn;

  /// No description provided for @vpSwitchRouteNextBtn.
  ///
  /// In zh, this message translates to:
  /// **'换线路（{routeName}）'**
  String vpSwitchRouteNextBtn(String routeName);

  /// No description provided for @vpSwitchSameWorkSourceBtn.
  ///
  /// In zh, this message translates to:
  /// **'换同作品源'**
  String get vpSwitchSameWorkSourceBtn;

  /// No description provided for @vpDrawerRoutesTitle.
  ///
  /// In zh, this message translates to:
  /// **'当前源线路'**
  String get vpDrawerRoutesTitle;

  /// No description provided for @vpDrawerOtherSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'同作品其他源'**
  String get vpDrawerOtherSourcesTitle;

  /// No description provided for @vpOsdSwitchedRoute.
  ///
  /// In zh, this message translates to:
  /// **'已切换至线路「{routeName}」'**
  String vpOsdSwitchedRoute(String routeName);

  /// No description provided for @odClearResultsBtn.
  ///
  /// In zh, this message translates to:
  /// **'清除结果'**
  String get odClearResultsBtn;

  /// No description provided for @odClearResultsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清除当前搜索与发现结果并返回初始视图'**
  String get odClearResultsTooltip;

  /// No description provided for @readerAudioCollapseOrbTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起为悬浮圆球（可拖拽 · 滚轮调音量）'**
  String get readerAudioCollapseOrbTooltip;

  /// No description provided for @readerAudioExpandTooltip.
  ///
  /// In zh, this message translates to:
  /// **'展开迷你音频播放器（可拖拽 · 滚轮调音量）'**
  String get readerAudioExpandTooltip;

  /// No description provided for @readerAudioWheelVolumeHint.
  ///
  /// In zh, this message translates to:
  /// **'滚轮调节音量'**
  String get readerAudioWheelVolumeHint;

  /// No description provided for @readerAudioNoLyrics.
  ///
  /// In zh, this message translates to:
  /// **'暂无歌词'**
  String get readerAudioNoLyrics;

  /// No description provided for @readerAudioVolumeBadge.
  ///
  /// In zh, this message translates to:
  /// **'音量 {percent}%'**
  String readerAudioVolumeBadge(int percent);

  /// No description provided for @vpSecSubDelay.
  ///
  /// In zh, this message translates to:
  /// **'字幕时间轴偏移'**
  String get vpSecSubDelay;

  /// No description provided for @vpSubDelayReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get vpSubDelayReset;

  /// No description provided for @vpOsdSubDelay.
  ///
  /// In zh, this message translates to:
  /// **'字幕偏移：{seconds} 秒'**
  String vpOsdSubDelay(String seconds);

  /// No description provided for @vpScreenshotBtn.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get vpScreenshotBtn;

  /// No description provided for @vpOpenScreenshotFolderBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开截图目录'**
  String get vpOpenScreenshotFolderBtn;

  /// No description provided for @vpOsdScreenshotSaved.
  ///
  /// In zh, this message translates to:
  /// **'截图已保存：{fileName}'**
  String vpOsdScreenshotSaved(String fileName);

  /// No description provided for @vpOsdScreenshotFailed.
  ///
  /// In zh, this message translates to:
  /// **'截图失败：{error}'**
  String vpOsdScreenshotFailed(String error);

  /// No description provided for @vpOsdScreenshotUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前无可截取的视频画面'**
  String get vpOsdScreenshotUnavailable;

  /// No description provided for @vpSecDecode.
  ///
  /// In zh, this message translates to:
  /// **'视频解码'**
  String get vpSecDecode;

  /// No description provided for @vpDecodeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动硬解'**
  String get vpDecodeAuto;

  /// No description provided for @vpDecodeAutoSafe.
  ///
  /// In zh, this message translates to:
  /// **'安全硬解'**
  String get vpDecodeAutoSafe;

  /// No description provided for @vpDecodeSoftware.
  ///
  /// In zh, this message translates to:
  /// **'纯软解 (CPU)'**
  String get vpDecodeSoftware;

  /// No description provided for @vpDecodeHint.
  ///
  /// In zh, this message translates to:
  /// **'若出现绿屏、花屏或 10-bit 动画卡顿，可切至「安全硬解」或「纯软解」'**
  String get vpDecodeHint;

  /// No description provided for @vpOsdDecodeSwitched.
  ///
  /// In zh, this message translates to:
  /// **'解码模式已切换：{mode}'**
  String vpOsdDecodeSwitched(String mode);

  /// No description provided for @vpSecSkipIntroOutro.
  ///
  /// In zh, this message translates to:
  /// **'跳过片头 / 片尾（按本作品记忆）'**
  String get vpSecSkipIntroOutro;

  /// No description provided for @vpSkipIntroLabel.
  ///
  /// In zh, this message translates to:
  /// **'跳过片头'**
  String get vpSkipIntroLabel;

  /// No description provided for @vpSkipOutroLabel.
  ///
  /// In zh, this message translates to:
  /// **'跳过片尾'**
  String get vpSkipOutroLabel;

  /// No description provided for @vpSkipOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get vpSkipOff;

  /// No description provided for @vpSkipSetHere.
  ///
  /// In zh, this message translates to:
  /// **'设为当前时间'**
  String get vpSkipSetHere;

  /// No description provided for @vpSkipClear.
  ///
  /// In zh, this message translates to:
  /// **'清除'**
  String get vpSkipClear;

  /// No description provided for @vpOsdSkippedIntro.
  ///
  /// In zh, this message translates to:
  /// **'已自动跳过片头（{time}）'**
  String vpOsdSkippedIntro(String time);

  /// No description provided for @vpOsdSkippedOutro.
  ///
  /// In zh, this message translates to:
  /// **'已跳过片尾，即将播放下一集'**
  String get vpOsdSkippedOutro;

  /// No description provided for @vpOsdSkipUpdated.
  ///
  /// In zh, this message translates to:
  /// **'已更新跳过设置：片头 {intro} · 片尾 {outro}'**
  String vpOsdSkipUpdated(String intro, String outro);

  /// No description provided for @vpShortcutScreenshot.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get vpShortcutScreenshot;

  /// No description provided for @vpShortcutSubDelay.
  ///
  /// In zh, this message translates to:
  /// **'字幕偏移'**
  String get vpShortcutSubDelay;

  /// No description provided for @readerExportNotesBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出'**
  String get readerExportNotesBtn;

  /// No description provided for @readerExportNotesTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出读书笔记与书签'**
  String get readerExportNotesTitle;

  /// No description provided for @readerExportNotesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'共 {total} 条记录（{highlights} 条高亮 · {bookmarks} 条书签），可直接导入 Obsidian、Notion 等笔记软件'**
  String readerExportNotesSubtitle(int total, int highlights, int bookmarks);

  /// No description provided for @readerExportMarkdownBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出为 Markdown (.md)'**
  String get readerExportMarkdownBtn;

  /// No description provided for @readerExportJsonBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出为 JSON (.json)'**
  String get readerExportJsonBtn;

  /// No description provided for @readerCopyMarkdownBtn.
  ///
  /// In zh, this message translates to:
  /// **'复制 Markdown 到剪贴板'**
  String get readerCopyMarkdownBtn;

  /// No description provided for @readerExportSuccessTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出成功'**
  String get readerExportSuccessTitle;

  /// No description provided for @readerExportSuccessMsg.
  ///
  /// In zh, this message translates to:
  /// **'已保存至 {path}'**
  String readerExportSuccessMsg(String path);

  /// No description provided for @readerExportCopiedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已复制 Markdown'**
  String get readerExportCopiedTitle;

  /// No description provided for @readerExportCopiedMsg.
  ///
  /// In zh, this message translates to:
  /// **'已将 {count} 条读书笔记与书签复制到剪贴板'**
  String readerExportCopiedMsg(int count);

  /// No description provided for @readerExportFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出失败'**
  String get readerExportFailedTitle;

  /// No description provided for @odOfflineCacheBtn.
  ///
  /// In zh, this message translates to:
  /// **'离线缓存'**
  String get odOfflineCacheBtn;

  /// No description provided for @odOfflineCacheFailedCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项缓存失败'**
  String odOfflineCacheFailedCount(int count);

  /// No description provided for @odOfflineCacheShowFailures.
  ///
  /// In zh, this message translates to:
  /// **'查看失败项'**
  String get odOfflineCacheShowFailures;

  /// No description provided for @odOfflineCacheRetryFailed.
  ///
  /// In zh, this message translates to:
  /// **'重试失败项'**
  String get odOfflineCacheRetryFailed;

  /// No description provided for @odOfflineCachePartialResult.
  ///
  /// In zh, this message translates to:
  /// **'已缓存 {done} 项，失败 {failed} 项。'**
  String odOfflineCachePartialResult(int done, int failed);

  /// No description provided for @odOfflineCachedCount.
  ///
  /// In zh, this message translates to:
  /// **'已缓存 {cached}/{total}'**
  String odOfflineCachedCount(int cached, int total);

  /// No description provided for @odOfflineCacheDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'离线缓存章节'**
  String get odOfflineCacheDialogTitle;

  /// No description provided for @odOfflineCacheDialogSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'已缓存 {cached} / {total} 章；断网或源站异常时自动优先读取本地缓存'**
  String odOfflineCacheDialogSubtitle(int cached, int total);

  /// No description provided for @odOfflineCacheNext50.
  ///
  /// In zh, this message translates to:
  /// **'缓存后续 50 章'**
  String get odOfflineCacheNext50;

  /// No description provided for @odOfflineCacheAll.
  ///
  /// In zh, this message translates to:
  /// **'缓存全部 ({count} 章)'**
  String odOfflineCacheAll(int count);

  /// No description provided for @odOfflineCacheClearWork.
  ///
  /// In zh, this message translates to:
  /// **'清除本作品缓存'**
  String get odOfflineCacheClearWork;

  /// No description provided for @odOfflineCacheProgress.
  ///
  /// In zh, this message translates to:
  /// **'正在缓存 {done}/{total}…'**
  String odOfflineCacheProgress(int done, int total);

  /// No description provided for @odOfflineCacheCancelBtn.
  ///
  /// In zh, this message translates to:
  /// **'停止缓存'**
  String get odOfflineCacheCancelBtn;

  /// No description provided for @odOfflineCacheDoneToast.
  ///
  /// In zh, this message translates to:
  /// **'离线缓存完成：已缓存 {done} 章{failedPart}'**
  String odOfflineCacheDoneToast(int done, String failedPart);

  /// No description provided for @odOfflineCacheClearedToast.
  ///
  /// In zh, this message translates to:
  /// **'已清除该作品的离线缓存'**
  String get odOfflineCacheClearedToast;

  /// No description provided for @settingsOnlineCacheTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线媒体离线缓存与下载任务'**
  String get settingsOnlineCacheTitle;

  /// No description provided for @settingsOnlineCacheSummary.
  ///
  /// In zh, this message translates to:
  /// **'已缓存 {books} 章图书 · {comics} 话漫画（{size}）'**
  String settingsOnlineCacheSummary(int books, int comics, String size);

  /// No description provided for @settingsOnlineCacheClearBtn.
  ///
  /// In zh, this message translates to:
  /// **'清理在线缓存'**
  String get settingsOnlineCacheClearBtn;

  /// No description provided for @settingsOnlineCacheClearedMsg.
  ///
  /// In zh, this message translates to:
  /// **'已清理所选类型的缓存和下载任务'**
  String get settingsOnlineCacheClearedMsg;

  /// No description provided for @webDavSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 云同步'**
  String get webDavSectionTitle;

  /// No description provided for @webDavSectionSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'通过坚果云、Nextcloud、Alist 等标准 WebDAV 自动合并阅读进度、书签高亮与在线收藏（密码经 DPAPI 加密，不上传任何密钥）'**
  String get webDavSectionSubtitle;

  /// No description provided for @webDavEnableLabel.
  ///
  /// In zh, this message translates to:
  /// **'启用 WebDAV 同步'**
  String get webDavEnableLabel;

  /// No description provided for @webDavAutoSyncLabel.
  ///
  /// In zh, this message translates to:
  /// **'启动应用时自动同步'**
  String get webDavAutoSyncLabel;

  /// No description provided for @webDavServerUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 地址'**
  String get webDavServerUrlLabel;

  /// No description provided for @webDavUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get webDavUsernameLabel;

  /// No description provided for @webDavPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'密码 / 应用专用密码'**
  String get webDavPasswordLabel;

  /// No description provided for @webDavRemoteDirLabel.
  ///
  /// In zh, this message translates to:
  /// **'远端同步目录'**
  String get webDavRemoteDirLabel;

  /// No description provided for @webDavTestBtn.
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get webDavTestBtn;

  /// No description provided for @webDavSyncNowBtn.
  ///
  /// In zh, this message translates to:
  /// **'立即同步'**
  String get webDavSyncNowBtn;

  /// No description provided for @webDavSyncingLabel.
  ///
  /// In zh, this message translates to:
  /// **'正在同步…'**
  String get webDavSyncingLabel;

  /// No description provided for @webDavTestSuccess.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 连接成功'**
  String get webDavTestSuccess;

  /// No description provided for @webDavTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败：{error}'**
  String webDavTestFailed(String error);

  /// No description provided for @webDavUnresolved.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 条远端记录尚未匹配本地作品，已保留在云端。'**
  String webDavUnresolved(int count);

  /// No description provided for @webDavSyncSuccess.
  ///
  /// In zh, this message translates to:
  /// **'同步完成：应用远端 {applied} 条 · 推送 {pushed} 条'**
  String webDavSyncSuccess(int applied, int pushed);

  /// No description provided for @webDavSyncFailed.
  ///
  /// In zh, this message translates to:
  /// **'同步失败：{error}'**
  String webDavSyncFailed(String error);

  /// No description provided for @webDavLastSynced.
  ///
  /// In zh, this message translates to:
  /// **'上次同步：{summary}'**
  String webDavLastSynced(String summary);

  /// No description provided for @vpPipBtn.
  ///
  /// In zh, this message translates to:
  /// **'小窗置顶'**
  String get vpPipBtn;

  /// No description provided for @vpPipExitBtn.
  ///
  /// In zh, this message translates to:
  /// **'还原窗口'**
  String get vpPipExitBtn;

  /// No description provided for @vpOsdPipOn.
  ///
  /// In zh, this message translates to:
  /// **'已切换至置顶小窗（按 P 还原）'**
  String get vpOsdPipOn;

  /// No description provided for @vpOsdPipOff.
  ///
  /// In zh, this message translates to:
  /// **'已还原主窗口'**
  String get vpOsdPipOff;

  /// No description provided for @vpShortcutPip.
  ///
  /// In zh, this message translates to:
  /// **'置顶小窗'**
  String get vpShortcutPip;

  /// No description provided for @pdfTtsEmptyPage.
  ///
  /// In zh, this message translates to:
  /// **'当前 PDF 页面无可提取文本（可能为纯图片扫描件）'**
  String get pdfTtsEmptyPage;

  /// No description provided for @audioEqBtn.
  ///
  /// In zh, this message translates to:
  /// **'音效 / 均衡器'**
  String get audioEqBtn;

  /// No description provided for @audioEqTitle.
  ///
  /// In zh, this message translates to:
  /// **'音频均衡器与响度平衡'**
  String get audioEqTitle;

  /// No description provided for @audioEqSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'实时调节 5 段频响曲线与 ReplayGain 响度标准化'**
  String get audioEqSubtitle;

  /// No description provided for @audioEqPresetLabel.
  ///
  /// In zh, this message translates to:
  /// **'均衡器预设'**
  String get audioEqPresetLabel;

  /// No description provided for @audioEqPresetFlat.
  ///
  /// In zh, this message translates to:
  /// **'原声'**
  String get audioEqPresetFlat;

  /// No description provided for @audioEqPresetBass.
  ///
  /// In zh, this message translates to:
  /// **'重低音'**
  String get audioEqPresetBass;

  /// No description provided for @audioEqPresetVocal.
  ///
  /// In zh, this message translates to:
  /// **'人声增强'**
  String get audioEqPresetVocal;

  /// No description provided for @audioEqPresetTreble.
  ///
  /// In zh, this message translates to:
  /// **'高音清亮'**
  String get audioEqPresetTreble;

  /// No description provided for @audioEqPresetRock.
  ///
  /// In zh, this message translates to:
  /// **'摇滚'**
  String get audioEqPresetRock;

  /// No description provided for @audioEqPresetClassical.
  ///
  /// In zh, this message translates to:
  /// **'古典'**
  String get audioEqPresetClassical;

  /// No description provided for @audioEqPresetCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get audioEqPresetCustom;

  /// No description provided for @audioEqResetBtn.
  ///
  /// In zh, this message translates to:
  /// **'重置为原声'**
  String get audioEqResetBtn;

  /// No description provided for @audioReplayGainLabel.
  ///
  /// In zh, this message translates to:
  /// **'响度标准化 (ReplayGain)'**
  String get audioReplayGainLabel;

  /// No description provided for @audioReplayGainOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get audioReplayGainOff;

  /// No description provided for @audioReplayGainTrack.
  ///
  /// In zh, this message translates to:
  /// **'按单曲'**
  String get audioReplayGainTrack;

  /// No description provided for @audioReplayGainAlbum.
  ///
  /// In zh, this message translates to:
  /// **'按专辑'**
  String get audioReplayGainAlbum;

  /// No description provided for @audioLyricOffsetLabel.
  ///
  /// In zh, this message translates to:
  /// **'歌词偏移'**
  String get audioLyricOffsetLabel;

  /// No description provided for @settingsCloseBehaviorTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭主窗口行为'**
  String get settingsCloseBehaviorTitle;

  /// No description provided for @settingsCloseBehaviorSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在后台听歌或听书时缩至 Windows 系统托盘，避免误关中断播放'**
  String get settingsCloseBehaviorSubtitle;

  /// No description provided for @settingsCloseExit.
  ///
  /// In zh, this message translates to:
  /// **'直接退出'**
  String get settingsCloseExit;

  /// No description provided for @settingsCloseTrayWhenPlaying.
  ///
  /// In zh, this message translates to:
  /// **'后台播放时缩至托盘'**
  String get settingsCloseTrayWhenPlaying;

  /// No description provided for @settingsCloseAlwaysTray.
  ///
  /// In zh, this message translates to:
  /// **'始终缩至托盘'**
  String get settingsCloseAlwaysTray;

  /// No description provided for @trayShowWindow.
  ///
  /// In zh, this message translates to:
  /// **'显示 MediaNook'**
  String get trayShowWindow;

  /// No description provided for @trayPlayPause.
  ///
  /// In zh, this message translates to:
  /// **'播放 / 暂停'**
  String get trayPlayPause;

  /// No description provided for @trayPrevious.
  ///
  /// In zh, this message translates to:
  /// **'上一曲 / 上一句'**
  String get trayPrevious;

  /// No description provided for @trayNext.
  ///
  /// In zh, this message translates to:
  /// **'下一曲 / 下一句'**
  String get trayNext;

  /// No description provided for @trayExit.
  ///
  /// In zh, this message translates to:
  /// **'退出 MediaNook'**
  String get trayExit;

  /// No description provided for @cliOpenUnsupportedTitle.
  ///
  /// In zh, this message translates to:
  /// **'无法打开文件'**
  String get cliOpenUnsupportedTitle;

  /// No description provided for @cliOpenUnsupportedMsg.
  ///
  /// In zh, this message translates to:
  /// **'暂不支持直接打开此文件类型：{name}'**
  String cliOpenUnsupportedMsg(String name);

  /// No description provided for @cliOpenFileMissingMsg.
  ///
  /// In zh, this message translates to:
  /// **'目标文件不存在或无法访问：{path}'**
  String cliOpenFileMissingMsg(String path);

  /// No description provided for @settingsDiagnosticsSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'诊断日志与更新'**
  String get settingsDiagnosticsSectionTitle;

  /// No description provided for @settingsDiagnosticsLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'崩溃与运行诊断日志'**
  String get settingsDiagnosticsLogTitle;

  /// No description provided for @settingsDiagnosticsLogSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'自动将未捕获异常与错误堆栈写入本地滚动日志（自动剔除凭据）'**
  String get settingsDiagnosticsLogSubtitle;

  /// No description provided for @settingsOpenLogsFolderBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开日志目录'**
  String get settingsOpenLogsFolderBtn;

  /// No description provided for @settingsViewLogsBtn.
  ///
  /// In zh, this message translates to:
  /// **'查看最近日志'**
  String get settingsViewLogsBtn;

  /// No description provided for @settingsLogsDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'最近诊断日志'**
  String get settingsLogsDialogTitle;

  /// No description provided for @settingsLogsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前暂无异常日志记录。'**
  String get settingsLogsEmpty;

  /// No description provided for @settingsLogsCopyBtn.
  ///
  /// In zh, this message translates to:
  /// **'复制日志'**
  String get settingsLogsCopyBtn;

  /// No description provided for @settingsLogsCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制诊断日志到剪贴板'**
  String get settingsLogsCopiedToast;

  /// No description provided for @settingsUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'检查应用更新'**
  String get settingsUpdateTitle;

  /// No description provided for @settingsUpdateSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'点击手动检查官方 GitHub Releases 是否有新版本（启动时不自动联网）'**
  String get settingsUpdateSubtitle;

  /// No description provided for @settingsUpdateSourcePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'如 owner/MediaNook 或自定义 releases JSON 地址'**
  String get settingsUpdateSourcePlaceholder;

  /// No description provided for @settingsCheckUpdateBtn.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get settingsCheckUpdateBtn;

  /// No description provided for @settingsCheckingUpdate.
  ///
  /// In zh, this message translates to:
  /// **'正在检查…'**
  String get settingsCheckingUpdate;

  /// No description provided for @settingsUpdateRepoRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先填写 GitHub 仓库或自定义版本 JSON 地址'**
  String get settingsUpdateRepoRequired;

  /// No description provided for @settingsUpdateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本 (v{version})'**
  String settingsUpdateUpToDate(String version);

  /// No description provided for @settingsUpdateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{latest}（当前 v{current}）'**
  String settingsUpdateAvailable(String latest, String current);

  /// No description provided for @settingsUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败：{error}'**
  String settingsUpdateFailed(String error);

  /// No description provided for @settingsUpdateOpenReleaseBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开发布页'**
  String get settingsUpdateOpenReleaseBtn;

  /// No description provided for @settingsAboutGithubBtn.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 仓库'**
  String get settingsAboutGithubBtn;

  /// No description provided for @settingsAboutLicenseBadge.
  ///
  /// In zh, this message translates to:
  /// **'开源协议：{license}'**
  String settingsAboutLicenseBadge(String license);

  /// No description provided for @settingsAboutDisclaimerTitle.
  ///
  /// In zh, this message translates to:
  /// **'免责声明'**
  String get settingsAboutDisclaimerTitle;

  /// No description provided for @settingsAboutDisclaimerBody.
  ///
  /// In zh, this message translates to:
  /// **'MediaNook 仅为纯本地媒体管理、阅读与播放工具，软件本身不内置、不提供亦不分发任何媒体内容或在线规则源。用户自行导入的本地文件、第三方插件/规则源、自建服务及外部 AI / 语音接口均由用户自行负责并遵守当地法律法规与版权条款。'**
  String get settingsAboutDisclaimerBody;

  /// No description provided for @audioCategoryAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get audioCategoryAll;

  /// No description provided for @audioCategoryMusic.
  ///
  /// In zh, this message translates to:
  /// **'音乐'**
  String get audioCategoryMusic;

  /// No description provided for @audioCategoryAudiobook.
  ///
  /// In zh, this message translates to:
  /// **'有声书'**
  String get audioCategoryAudiobook;

  /// No description provided for @audioCategoryAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动识别'**
  String get audioCategoryAuto;

  /// No description provided for @audioCategoryLabel.
  ///
  /// In zh, this message translates to:
  /// **'音频分类'**
  String get audioCategoryLabel;

  /// No description provided for @shelfStatusAll.
  ///
  /// In zh, this message translates to:
  /// **'全部状态'**
  String get shelfStatusAll;

  /// No description provided for @shelfStatusUnread.
  ///
  /// In zh, this message translates to:
  /// **'未读'**
  String get shelfStatusUnread;

  /// No description provided for @shelfStatusReading.
  ///
  /// In zh, this message translates to:
  /// **'在读'**
  String get shelfStatusReading;

  /// No description provided for @shelfStatusCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已读'**
  String get shelfStatusCompleted;

  /// No description provided for @shelfStatusOnHold.
  ///
  /// In zh, this message translates to:
  /// **'搁置'**
  String get shelfStatusOnHold;

  /// No description provided for @shelfStatusLabel.
  ///
  /// In zh, this message translates to:
  /// **'书架状态'**
  String get shelfStatusLabel;

  /// No description provided for @userRatingLabel.
  ///
  /// In zh, this message translates to:
  /// **'我的评分'**
  String get userRatingLabel;

  /// No description provided for @userRatingAll.
  ///
  /// In zh, this message translates to:
  /// **'全部评分'**
  String get userRatingAll;

  /// No description provided for @userRatingStarsPlus.
  ///
  /// In zh, this message translates to:
  /// **'{stars}★ 及以上'**
  String userRatingStarsPlus(int stars);

  /// No description provided for @userRatingClear.
  ///
  /// In zh, this message translates to:
  /// **'清除评分'**
  String get userRatingClear;

  /// No description provided for @tagsLabel.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get tagsLabel;

  /// No description provided for @tagsAll.
  ///
  /// In zh, this message translates to:
  /// **'全部标签'**
  String get tagsAll;

  /// No description provided for @tagAddPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入新标签名后回车或点击添加'**
  String get tagAddPlaceholder;

  /// No description provided for @tagAddBtn.
  ///
  /// In zh, this message translates to:
  /// **'添加标签'**
  String get tagAddBtn;

  /// No description provided for @tagManageTitle.
  ///
  /// In zh, this message translates to:
  /// **'管理标签'**
  String get tagManageTitle;

  /// No description provided for @tagEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'暂无自定义标签，可随时创建并批量归类作品'**
  String get tagEmptyHint;

  /// No description provided for @organizeItemAction.
  ///
  /// In zh, this message translates to:
  /// **'状态、评分与标签'**
  String get organizeItemAction;

  /// No description provided for @batchTagAction.
  ///
  /// In zh, this message translates to:
  /// **'批量打标签'**
  String get batchTagAction;

  /// No description provided for @batchStatusAction.
  ///
  /// In zh, this message translates to:
  /// **'批量改状态'**
  String get batchStatusAction;

  /// No description provided for @clearAllFilters.
  ///
  /// In zh, this message translates to:
  /// **'清除筛选'**
  String get clearAllFilters;

  /// No description provided for @filterSourceAll.
  ///
  /// In zh, this message translates to:
  /// **'全部来源'**
  String get filterSourceAll;

  /// No description provided for @filterYearAll.
  ///
  /// In zh, this message translates to:
  /// **'全部年份'**
  String get filterYearAll;

  /// No description provided for @batchUpdatedToast.
  ///
  /// In zh, this message translates to:
  /// **'已批量更新 {count} 项'**
  String batchUpdatedToast(int count);

  /// No description provided for @odOfflineSelectChaptersHint.
  ///
  /// In zh, this message translates to:
  /// **'勾选要缓存或清理的章节 / 剧集 / 曲目'**
  String get odOfflineSelectChaptersHint;

  /// No description provided for @odOfflineSelectUncachedBtn.
  ///
  /// In zh, this message translates to:
  /// **'全选未缓存'**
  String get odOfflineSelectUncachedBtn;

  /// No description provided for @odOfflineClearSelectionBtn.
  ///
  /// In zh, this message translates to:
  /// **'取消选择'**
  String get odOfflineClearSelectionBtn;

  /// No description provided for @odOfflineDownloadSelectedBtn.
  ///
  /// In zh, this message translates to:
  /// **'缓存所选 ({count})'**
  String odOfflineDownloadSelectedBtn(int count);

  /// No description provided for @odOfflineRemoveSelectedBtn.
  ///
  /// In zh, this message translates to:
  /// **'删除所选缓存 ({count})'**
  String odOfflineRemoveSelectedBtn(int count);

  /// No description provided for @odOfflineCachedBadge.
  ///
  /// In zh, this message translates to:
  /// **'已缓存'**
  String get odOfflineCachedBadge;

  /// No description provided for @odOfflineCacheThisTooltip.
  ///
  /// In zh, this message translates to:
  /// **'缓存此章/此集'**
  String get odOfflineCacheThisTooltip;

  /// No description provided for @settingsOnlineCacheSummaryAll.
  ///
  /// In zh, this message translates to:
  /// **'图书 {books} 章 · 漫画 {comics} 话 · 视频 {videos} 集 · 音频 {audios} 轨 · 占用 {size}'**
  String settingsOnlineCacheSummaryAll(
    int books,
    int comics,
    int videos,
    int audios,
    String size,
  );

  /// No description provided for @navStats.
  ///
  /// In zh, this message translates to:
  /// **'统计报告'**
  String get navStats;

  /// No description provided for @statsTitle.
  ///
  /// In zh, this message translates to:
  /// **'年度阅读与媒体报告'**
  String get statsTitle;

  /// No description provided for @statsRangeYear.
  ///
  /// In zh, this message translates to:
  /// **'年度'**
  String get statsRangeYear;

  /// No description provided for @statsRange30Days.
  ///
  /// In zh, this message translates to:
  /// **'近 30 天'**
  String get statsRange30Days;

  /// No description provided for @statsRangeAllTime.
  ///
  /// In zh, this message translates to:
  /// **'全部时间'**
  String get statsRangeAllTime;

  /// No description provided for @statsExportPosterBtn.
  ///
  /// In zh, this message translates to:
  /// **'导出分享长图'**
  String get statsExportPosterBtn;

  /// No description provided for @statsExportingPoster.
  ///
  /// In zh, this message translates to:
  /// **'正在生成长图…'**
  String get statsExportingPoster;

  /// No description provided for @statsExportPosterSuccess.
  ///
  /// In zh, this message translates to:
  /// **'分享长图已保存：{path}'**
  String statsExportPosterSuccess(String path);

  /// No description provided for @statsExportPosterFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出分享长图失败：{error}'**
  String statsExportPosterFailed(String error);

  /// No description provided for @statsHeroSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'收录 {works} 部作品 · 累计活跃 {days} 天 · 最长连续 {streak} 天'**
  String statsHeroSubtitle(int works, int days, int streak);

  /// No description provided for @statsMetricHours.
  ///
  /// In zh, this message translates to:
  /// **'累计时长'**
  String get statsMetricHours;

  /// No description provided for @statsMetricHoursValue.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时'**
  String statsMetricHoursValue(String hours);

  /// No description provided for @statsMetricCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已完成作品'**
  String get statsMetricCompleted;

  /// No description provided for @statsMetricStreak.
  ///
  /// In zh, this message translates to:
  /// **'连续打卡'**
  String get statsMetricStreak;

  /// No description provided for @statsMetricStreakValue.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天'**
  String statsMetricStreakValue(int days);

  /// No description provided for @statsMetricAvgRating.
  ///
  /// In zh, this message translates to:
  /// **'个人均分'**
  String get statsMetricAvgRating;

  /// No description provided for @statsDistributionTitle.
  ///
  /// In zh, this message translates to:
  /// **'媒体分类与完成度分布'**
  String get statsDistributionTitle;

  /// No description provided for @statsHeatmapTitle.
  ///
  /// In zh, this message translates to:
  /// **'每日阅读与观影热力图'**
  String get statsHeatmapTitle;

  /// No description provided for @statsHeatmapLess.
  ///
  /// In zh, this message translates to:
  /// **'少'**
  String get statsHeatmapLess;

  /// No description provided for @statsHeatmapMore.
  ///
  /// In zh, this message translates to:
  /// **'多'**
  String get statsHeatmapMore;

  /// No description provided for @statsTopAuthorsTitle.
  ///
  /// In zh, this message translates to:
  /// **'最常阅读 / 观看作者'**
  String get statsTopAuthorsTitle;

  /// No description provided for @statsTopTagsTitle.
  ///
  /// In zh, this message translates to:
  /// **'高频自定义标签'**
  String get statsTopTagsTitle;

  /// No description provided for @statsRecentlyCompletedTitle.
  ///
  /// In zh, this message translates to:
  /// **'近期完结作品墙'**
  String get statsRecentlyCompletedTitle;

  /// No description provided for @statsAiCommentaryTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 年度评语'**
  String get statsAiCommentaryTitle;

  /// No description provided for @statsEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'开始阅读、看番或听歌后，这里会自动沉淀你的专属年度报告。'**
  String get statsEmptyHint;

  /// No description provided for @openInNewWindow.
  ///
  /// In zh, this message translates to:
  /// **'在独立新窗口打开'**
  String get openInNewWindow;

  /// No description provided for @openSideBySideReader.
  ///
  /// In zh, this message translates to:
  /// **'双窗口对照阅读…'**
  String get openSideBySideReader;

  /// No description provided for @openInDetachedPlayer.
  ///
  /// In zh, this message translates to:
  /// **'在独立播放窗口打开'**
  String get openInDetachedPlayer;

  /// No description provided for @sideBySidePickSecondTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择另一部对照阅读的作品'**
  String get sideBySidePickSecondTitle;

  /// No description provided for @sideBySidePickSecondHint.
  ///
  /// In zh, this message translates to:
  /// **'系统将在屏幕左右半屏同时打开两部作品，适合文献对照与双语校译'**
  String get sideBySidePickSecondHint;

  /// No description provided for @detachedWindowNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到目标作品，可能已被移出索引。'**
  String get detachedWindowNotFound;

  /// No description provided for @aiAssistantTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 助手'**
  String get aiAssistantTitle;

  /// No description provided for @aiAssistantTooltip.
  ///
  /// In zh, this message translates to:
  /// **'打开 / 收起 AI 助手（Ctrl+Shift+A）'**
  String get aiAssistantTooltip;

  /// No description provided for @aiNewChat.
  ///
  /// In zh, this message translates to:
  /// **'新对话'**
  String get aiNewChat;

  /// No description provided for @aiHistoryTitle.
  ///
  /// In zh, this message translates to:
  /// **'历史会话'**
  String get aiHistoryTitle;

  /// No description provided for @aiHistoryEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无历史会话'**
  String get aiHistoryEmpty;

  /// No description provided for @aiSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 助手配置'**
  String get aiSettingsTitle;

  /// No description provided for @aiSettingsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'模型、语音识别与语音回复设置'**
  String get aiSettingsTooltip;

  /// No description provided for @aiSettingsTabLlm.
  ///
  /// In zh, this message translates to:
  /// **'LLM 模型'**
  String get aiSettingsTabLlm;

  /// No description provided for @aiSettingsTabAsr.
  ///
  /// In zh, this message translates to:
  /// **'ASR 语音识别'**
  String get aiSettingsTabAsr;

  /// No description provided for @aiSettingsTabTts.
  ///
  /// In zh, this message translates to:
  /// **'TTS 语音回复'**
  String get aiSettingsTabTts;

  /// No description provided for @aiProfileSelect.
  ///
  /// In zh, this message translates to:
  /// **'模型配置方案'**
  String get aiProfileSelect;

  /// No description provided for @aiProfileAdd.
  ///
  /// In zh, this message translates to:
  /// **'新建方案'**
  String get aiProfileAdd;

  /// No description provided for @aiProfileDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除方案'**
  String get aiProfileDelete;

  /// No description provided for @aiProfileNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'方案名称'**
  String get aiProfileNameLabel;

  /// No description provided for @aiBaseUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'接口地址（OpenAI 兼容 Base URL）'**
  String get aiBaseUrlLabel;

  /// No description provided for @aiApiKeyLabel.
  ///
  /// In zh, this message translates to:
  /// **'API Key（本机 DPAPI 加密，不随备份外传）'**
  String get aiApiKeyLabel;

  /// No description provided for @aiModelLabel.
  ///
  /// In zh, this message translates to:
  /// **'模型名称'**
  String get aiModelLabel;

  /// No description provided for @aiFetchModels.
  ///
  /// In zh, this message translates to:
  /// **'拉取模型'**
  String get aiFetchModels;

  /// No description provided for @aiFetchingModels.
  ///
  /// In zh, this message translates to:
  /// **'拉取中…'**
  String get aiFetchingModels;

  /// No description provided for @aiTemperatureLabel.
  ///
  /// In zh, this message translates to:
  /// **'生成温度（Temperature）'**
  String get aiTemperatureLabel;

  /// No description provided for @aiSystemPromptLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义系统提示词（选填）'**
  String get aiSystemPromptLabel;

  /// No description provided for @aiIncludeContextTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动携带当前页面 / 阅读与播放上下文'**
  String get aiIncludeContextTitle;

  /// No description provided for @aiIncludeContextSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许 AI 感知你正在看的书/章节片段或正在播放的音视频，提问无需重复粘贴背景'**
  String get aiIncludeContextSubtitle;

  /// No description provided for @aiAsrEnableTitle.
  ///
  /// In zh, this message translates to:
  /// **'启用语音输入（OpenAI 兼容 /audio/transcriptions）'**
  String get aiAsrEnableTitle;

  /// No description provided for @aiAsrMicLabel.
  ///
  /// In zh, this message translates to:
  /// **'录音麦克风设备'**
  String get aiAsrMicLabel;

  /// No description provided for @aiAsrDefaultMic.
  ///
  /// In zh, this message translates to:
  /// **'Windows 默认麦克风'**
  String get aiAsrDefaultMic;

  /// No description provided for @aiAsrBaseUrlHint.
  ///
  /// In zh, this message translates to:
  /// **'留空则自动复用当前 LLM 接口地址'**
  String get aiAsrBaseUrlHint;

  /// No description provided for @aiAsrApiKeyHint.
  ///
  /// In zh, this message translates to:
  /// **'留空则自动复用当前 LLM API Key'**
  String get aiAsrApiKeyHint;

  /// No description provided for @aiAsrModelLabel.
  ///
  /// In zh, this message translates to:
  /// **'语音识别模型（如 whisper-1 / SenseVoice）'**
  String get aiAsrModelLabel;

  /// No description provided for @aiAsrLanguageLabel.
  ///
  /// In zh, this message translates to:
  /// **'识别语言（如 zh / en / auto）'**
  String get aiAsrLanguageLabel;

  /// No description provided for @aiAsrAutoSendTitle.
  ///
  /// In zh, this message translates to:
  /// **'语音转文字完成后自动发送'**
  String get aiAsrAutoSendTitle;

  /// No description provided for @aiTtsAutoSpeakTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动语音朗读 AI 回复（流式逐句播报）'**
  String get aiTtsAutoSpeakTitle;

  /// No description provided for @aiTtsReuseBookTitle.
  ///
  /// In zh, this message translates to:
  /// **'复用图书朗读（TTS）配置'**
  String get aiTtsReuseBookTitle;

  /// No description provided for @aiTtsReuseBookSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'开启后直接使用当前已配置的 Windows 离线语音 / OpenAI / Fish Audio / 开源阅读 TTS'**
  String get aiTtsReuseBookSubtitle;

  /// No description provided for @aiTtsVoiceLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义音色（如 alloy / nova）'**
  String get aiTtsVoiceLabel;

  /// No description provided for @aiTtsRateLabel.
  ///
  /// In zh, this message translates to:
  /// **'语音回复语速'**
  String get aiTtsRateLabel;

  /// No description provided for @aiContextBadgePrefix.
  ///
  /// In zh, this message translates to:
  /// **'当前上下文：'**
  String get aiContextBadgePrefix;

  /// No description provided for @aiInputPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'问我任何事，或直接下达应用操作指令…'**
  String get aiInputPlaceholder;

  /// No description provided for @aiVoiceRecordTooltip.
  ///
  /// In zh, this message translates to:
  /// **'开始语音输入'**
  String get aiVoiceRecordTooltip;

  /// No description provided for @aiVoiceStopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'结束录音并转写'**
  String get aiVoiceStopTooltip;

  /// No description provided for @aiVoiceCancelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消录音'**
  String get aiVoiceCancelTooltip;

  /// No description provided for @aiVoiceRecordingHint.
  ///
  /// In zh, this message translates to:
  /// **'正在聆听… 点击麦克风结束并识别'**
  String get aiVoiceRecordingHint;

  /// No description provided for @aiVoiceTranscribingHint.
  ///
  /// In zh, this message translates to:
  /// **'正在识别语音…'**
  String get aiVoiceTranscribingHint;

  /// No description provided for @aiStopSpeakingTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止语音播报'**
  String get aiStopSpeakingTooltip;

  /// No description provided for @aiAutoSpeakToggleTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换自动语音回复'**
  String get aiAutoSpeakToggleTooltip;

  /// No description provided for @aiSpeakMessageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'朗读此回复'**
  String get aiSpeakMessageTooltip;

  /// No description provided for @aiCopyMessageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制内容'**
  String get aiCopyMessageTooltip;

  /// No description provided for @aiCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get aiCopiedToast;

  /// No description provided for @aiToolExecutedBadge.
  ///
  /// In zh, this message translates to:
  /// **'已执行 {count} 项操作'**
  String aiToolExecutedBadge(int count);

  /// No description provided for @aiConfirmActionTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全确认 · 高风险操作'**
  String get aiConfirmActionTitle;

  /// No description provided for @aiConfirmApprove.
  ///
  /// In zh, this message translates to:
  /// **'确认执行'**
  String get aiConfirmApprove;

  /// No description provided for @aiConfirmReject.
  ///
  /// In zh, this message translates to:
  /// **'取消操作'**
  String get aiConfirmReject;

  /// No description provided for @aiStarterSummary.
  ///
  /// In zh, this message translates to:
  /// **'总结我当前媒体库与年度阅读数据'**
  String get aiStarterSummary;

  /// No description provided for @aiStarterOrganize.
  ///
  /// In zh, this message translates to:
  /// **'帮我找出未读的高分图书并批量打上必读标签'**
  String get aiStarterOrganize;

  /// No description provided for @aiStarterAudio.
  ///
  /// In zh, this message translates to:
  /// **'播放我最近收听的有声书并定时 30 分钟'**
  String get aiStarterAudio;

  /// No description provided for @aiStarterReport.
  ///
  /// In zh, this message translates to:
  /// **'为我的年度报告撰写一段个性化评语'**
  String get aiStarterReport;

  /// No description provided for @aiNotConfiguredHint.
  ///
  /// In zh, this message translates to:
  /// **'尚未配置 AI 接口，点击右上角设置按钮填入任意 OpenAI 兼容服务（OpenAI / DeepSeek / 通义 / Ollama 等）即可开启全应用操控。'**
  String get aiNotConfiguredHint;

  /// No description provided for @aiSaveSuccessToast.
  ///
  /// In zh, this message translates to:
  /// **'AI 配置已加密保存'**
  String get aiSaveSuccessToast;

  /// No description provided for @aiTestModelBtn.
  ///
  /// In zh, this message translates to:
  /// **'测试模型'**
  String get aiTestModelBtn;

  /// No description provided for @aiTestingModel.
  ///
  /// In zh, this message translates to:
  /// **'测试中…'**
  String get aiTestingModel;

  /// No description provided for @aiTestModelSuccess.
  ///
  /// In zh, this message translates to:
  /// **'连接成功 · {ms} ms{preview}'**
  String aiTestModelSuccess(int ms, String preview);

  /// No description provided for @aiTestModelFailed.
  ///
  /// In zh, this message translates to:
  /// **'测试失败：{error}'**
  String aiTestModelFailed(String error);

  /// No description provided for @aiFilterModelsPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索筛选模型（共 {count} 个）…'**
  String aiFilterModelsPlaceholder(int count);

  /// No description provided for @statsSavePosterDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择年度报告长图保存位置'**
  String get statsSavePosterDialogTitle;

  /// No description provided for @detachTabToNewWindow.
  ///
  /// In zh, this message translates to:
  /// **'在独立新窗口打开'**
  String get detachTabToNewWindow;

  /// No description provided for @detachTabDragHint.
  ///
  /// In zh, this message translates to:
  /// **'松开以在独立新窗口打开'**
  String get detachTabDragHint;

  /// No description provided for @vpFilterAdsTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动过滤插播广告'**
  String get vpFilterAdsTitle;

  /// No description provided for @vpFilterAdsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'剔除 HLS 切片中的非连续插播广告分段，减少进度条跳变'**
  String get vpFilterAdsSubtitle;

  /// No description provided for @vpOsdFilterAdsOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启插播广告过滤（重播或切集生效）'**
  String get vpOsdFilterAdsOn;

  /// No description provided for @vpOsdFilterAdsOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭插播广告过滤'**
  String get vpOsdFilterAdsOff;

  /// No description provided for @vpOsdAdsFiltered.
  ///
  /// In zh, this message translates to:
  /// **'已自动过滤 {count} 段插播广告 · 约 {seconds} 秒'**
  String vpOsdAdsFiltered(int count, int seconds);

  /// No description provided for @vpRestoreJumpPositionBtn.
  ///
  /// In zh, this message translates to:
  /// **'回到跳变前进度 {time}'**
  String vpRestoreJumpPositionBtn(String time);

  /// No description provided for @audioQualityMenuTitle.
  ///
  /// In zh, this message translates to:
  /// **'切换在线音质'**
  String get audioQualityMenuTitle;

  /// No description provided for @audioQualitySwitching.
  ///
  /// In zh, this message translates to:
  /// **'正在切换音质…'**
  String get audioQualitySwitching;

  /// No description provided for @audioQualitySwitchedToast.
  ///
  /// In zh, this message translates to:
  /// **'已切换至 {quality} 并从原进度续播'**
  String audioQualitySwitchedToast(String quality);

  /// No description provided for @audioQualitySingleRateNotice.
  ///
  /// In zh, this message translates to:
  /// **'当前来源仅提供单一固定音质，可启用落雪音源脚本或切换其他来源'**
  String get audioQualitySingleRateNotice;

  /// No description provided for @audioQualityOptionAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动最高'**
  String get audioQualityOptionAuto;

  /// No description provided for @audioQualityOptionHiRes.
  ///
  /// In zh, this message translates to:
  /// **'Hi-Res 母带'**
  String get audioQualityOptionHiRes;

  /// No description provided for @audioQualityOptionFlac.
  ///
  /// In zh, this message translates to:
  /// **'无损 FLAC'**
  String get audioQualityOptionFlac;

  /// No description provided for @audioQualityOption320k.
  ///
  /// In zh, this message translates to:
  /// **'高品质 320k'**
  String get audioQualityOption320k;

  /// No description provided for @audioQualityOption128k.
  ///
  /// In zh, this message translates to:
  /// **'标准 128k'**
  String get audioQualityOption128k;

  /// No description provided for @continueHide.
  ///
  /// In zh, this message translates to:
  /// **'从继续列表移除'**
  String get continueHide;

  /// No description provided for @continueNext.
  ///
  /// In zh, this message translates to:
  /// **'下一集'**
  String get continueNext;

  /// No description provided for @continueEpisode.
  ///
  /// In zh, this message translates to:
  /// **'第 {num} 集'**
  String continueEpisode(int num);

  /// No description provided for @continueLeft.
  ///
  /// In zh, this message translates to:
  /// **'剩余 {time}'**
  String continueLeft(String time);

  /// No description provided for @continuePage.
  ///
  /// In zh, this message translates to:
  /// **'第 {page}/{total} 页'**
  String continuePage(int page, int total);

  /// No description provided for @continueChapter.
  ///
  /// In zh, this message translates to:
  /// **'本章 {percent}%'**
  String continueChapter(int percent);

  /// No description provided for @continueTrack.
  ///
  /// In zh, this message translates to:
  /// **'第 {num} 轨'**
  String continueTrack(int num);

  /// No description provided for @organizeSeries.
  ///
  /// In zh, this message translates to:
  /// **'整理系列作品'**
  String get organizeSeries;

  /// No description provided for @organizeAdjust.
  ///
  /// In zh, this message translates to:
  /// **'调整季与集'**
  String get organizeAdjust;

  /// No description provided for @organizeSplit.
  ///
  /// In zh, this message translates to:
  /// **'拆为独立作品'**
  String get organizeSplit;

  /// No description provided for @organizeMerge.
  ///
  /// In zh, this message translates to:
  /// **'合入另一部作品'**
  String get organizeMerge;

  /// No description provided for @organizeLink.
  ///
  /// In zh, this message translates to:
  /// **'关联系列作品'**
  String get organizeLink;

  /// No description provided for @organizeReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复自动归类'**
  String get organizeReset;

  /// No description provided for @organizeLock.
  ///
  /// In zh, this message translates to:
  /// **'锁定手动归类，重扫时保留'**
  String get organizeLock;

  /// No description provided for @organizeTitle.
  ///
  /// In zh, this message translates to:
  /// **'独立作品名称'**
  String get organizeTitle;

  /// No description provided for @organizeHint.
  ///
  /// In zh, this message translates to:
  /// **'只调整片库记录，保留原文件和播放进度。'**
  String get organizeHint;

  /// No description provided for @organizeTarget.
  ///
  /// In zh, this message translates to:
  /// **'选择同一媒体源内的作品'**
  String get organizeTarget;

  /// No description provided for @organizeNoTarget.
  ///
  /// In zh, this message translates to:
  /// **'当前媒体源中没有其他视频'**
  String get organizeNoTarget;

  /// No description provided for @organizeChoose.
  ///
  /// In zh, this message translates to:
  /// **'选择分集'**
  String get organizeChoose;

  /// No description provided for @organizeRole.
  ///
  /// In zh, this message translates to:
  /// **'作品类型'**
  String get organizeRole;

  /// No description provided for @organizeStart.
  ///
  /// In zh, this message translates to:
  /// **'起始集号'**
  String get organizeStart;

  /// No description provided for @organizeSeason.
  ///
  /// In zh, this message translates to:
  /// **'季号（0 为特别篇）'**
  String get organizeSeason;

  /// No description provided for @organizeInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请核对所选分集、作品名称和季集编号。'**
  String get organizeInvalid;

  /// No description provided for @organizeConfirmReset.
  ///
  /// In zh, this message translates to:
  /// **'清除该系列的手动归类，重新按文件和目录识别。'**
  String get organizeConfirmReset;

  /// No description provided for @organizeBusy.
  ///
  /// In zh, this message translates to:
  /// **'请等待扫描结束后再整理'**
  String get organizeBusy;

  /// No description provided for @organizeScanError.
  ///
  /// In zh, this message translates to:
  /// **'媒体源不可读，未能完成整理。请检查目录后重试。'**
  String get organizeScanError;

  /// No description provided for @organizeWhole.
  ///
  /// In zh, this message translates to:
  /// **'合并当前作品的所有分集。目标作品保留原有信息。'**
  String get organizeWhole;

  /// No description provided for @organizeLinked.
  ///
  /// In zh, this message translates to:
  /// **'将当前作品关联到所选系列。两部作品仍可单独搜索。'**
  String get organizeLinked;

  /// No description provided for @organizeLocked.
  ///
  /// In zh, this message translates to:
  /// **'已锁定归类'**
  String get organizeLocked;

  /// No description provided for @organizeOnce.
  ///
  /// In zh, this message translates to:
  /// **'本次调整将在下次自动扫描时重置。'**
  String get organizeOnce;

  /// No description provided for @organizeMain.
  ///
  /// In zh, this message translates to:
  /// **'正篇'**
  String get organizeMain;

  /// No description provided for @organizeSingle.
  ///
  /// In zh, this message translates to:
  /// **'一部剧场版只能选择一个文件，至少保留一集在原作品中。'**
  String get organizeSingle;

  /// No description provided for @organizeSpecial.
  ///
  /// In zh, this message translates to:
  /// **'特别篇'**
  String get organizeSpecial;

  /// No description provided for @navDownloads.
  ///
  /// In zh, this message translates to:
  /// **'下载管理'**
  String get navDownloads;

  /// No description provided for @dlActive.
  ///
  /// In zh, this message translates to:
  /// **'进行中'**
  String get dlActive;

  /// No description provided for @dlPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get dlPaused;

  /// No description provided for @dlCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get dlCompleted;

  /// No description provided for @dlFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get dlFailed;

  /// No description provided for @dlPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get dlPause;

  /// No description provided for @dlResume.
  ///
  /// In zh, this message translates to:
  /// **'恢复'**
  String get dlResume;

  /// No description provided for @dlPauseAll.
  ///
  /// In zh, this message translates to:
  /// **'全部暂停'**
  String get dlPauseAll;

  /// No description provided for @dlResumeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部恢复'**
  String get dlResumeAll;

  /// No description provided for @dlRetryAll.
  ///
  /// In zh, this message translates to:
  /// **'重试全部失败项'**
  String get dlRetryAll;

  /// No description provided for @dlMissing.
  ///
  /// In zh, this message translates to:
  /// **'来源已停用或移除'**
  String get dlMissing;

  /// No description provided for @dlEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有下载任务'**
  String get dlEmpty;

  /// No description provided for @dlEmptyDetail.
  ///
  /// In zh, this message translates to:
  /// **'从在线作品详情选择「离线缓存」，在这里管理进度。'**
  String get dlEmptyDetail;

  /// No description provided for @dlClear.
  ///
  /// In zh, this message translates to:
  /// **'移除任务和缓存'**
  String get dlClear;

  /// No description provided for @dlClearHint.
  ///
  /// In zh, this message translates to:
  /// **'会删除该任务的本地缓存，保留在线收藏和阅读进度。'**
  String get dlClearHint;

  /// No description provided for @dlNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'此分类暂无任务'**
  String get dlNoMatches;

  /// No description provided for @dlUsage.
  ///
  /// In zh, this message translates to:
  /// **'缓存占用 {size}'**
  String dlUsage(String size);

  /// No description provided for @dlRemaining.
  ///
  /// In zh, this message translates to:
  /// **'可用空间 {size}'**
  String dlRemaining(String size);

  /// No description provided for @dlDetails.
  ///
  /// In zh, this message translates to:
  /// **'任务详情'**
  String get dlDetails;

  /// No description provided for @dlStopped.
  ///
  /// In zh, this message translates to:
  /// **'已停止'**
  String get dlStopped;

  /// No description provided for @dlWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待中'**
  String get dlWaiting;

  /// No description provided for @dlStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get dlStop;

  /// No description provided for @dlOffline.
  ///
  /// In zh, this message translates to:
  /// **'当前无法读取任务，请检查缓存目录。'**
  String get dlOffline;

  /// No description provided for @organizeOverlap.
  ///
  /// In zh, this message translates to:
  /// **'季集编号与现有分集重复，请修改季号或起始集号。'**
  String get organizeOverlap;

  /// No description provided for @cacheClearScope.
  ///
  /// In zh, this message translates to:
  /// **'将删除所选类型的离线文件和下载任务，保留收藏和进度。清理后需重新下载。'**
  String get cacheClearScope;

  /// No description provided for @cacheClearEstimate.
  ///
  /// In zh, this message translates to:
  /// **'预计释放 {size}'**
  String cacheClearEstimate(String size);

  /// No description provided for @cacheClearActive.
  ///
  /// In zh, this message translates to:
  /// **'所选类型仍有下载任务正在运行，请先暂停。'**
  String get cacheClearActive;

  /// No description provided for @cacheClearError.
  ///
  /// In zh, this message translates to:
  /// **'部分文件未能清理，请关闭正在使用的文件后重试。'**
  String get cacheClearError;

  /// No description provided for @dlOpen.
  ///
  /// In zh, this message translates to:
  /// **'离线打开'**
  String get dlOpen;

  /// No description provided for @dlUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'此内容未完整下载，请联网后重试。'**
  String get dlUnavailable;

  /// No description provided for @dlOfflineOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前仅显示已下载的内容'**
  String get dlOfflineOnly;

  /// No description provided for @moveRoot.
  ///
  /// In zh, this message translates to:
  /// **'重新关联目录'**
  String get moveRoot;

  /// No description provided for @moveOffline.
  ///
  /// In zh, this message translates to:
  /// **'目录失联，点击重新关联'**
  String get moveOffline;

  /// No description provided for @moveInvalid.
  ///
  /// In zh, this message translates to:
  /// **'目录不可用、已关联或预览已过期，请重新选择。'**
  String get moveInvalid;

  /// No description provided for @moveSummary.
  ///
  /// In zh, this message translates to:
  /// **'共 {total} 部，完整匹配 {exact} 部，大小变化 {changed} 项，缺失 {missing} 项'**
  String moveSummary(int total, int exact, int changed, int missing);

  /// No description provided for @moveNone.
  ///
  /// In zh, this message translates to:
  /// **'未找到原目录中的文件，请选择正确的上级目录。'**
  String get moveNone;

  /// No description provided for @moveHint.
  ///
  /// In zh, this message translates to:
  /// **'按相对路径和大小核对。只更新目录位置，保留进度和整理记录。'**
  String get moveHint;

  /// No description provided for @moveMissing.
  ///
  /// In zh, this message translates to:
  /// **'缺失 · {file}'**
  String moveMissing(String file);

  /// No description provided for @moveChanged.
  ///
  /// In zh, this message translates to:
  /// **'大小变化 · {file}'**
  String moveChanged(String file);

  /// No description provided for @moveReview.
  ///
  /// In zh, this message translates to:
  /// **'我已核对差异，了解缺失项在下次扫描后可能隐藏。'**
  String get moveReview;

  /// No description provided for @moveDone.
  ///
  /// In zh, this message translates to:
  /// **'已更新媒体源位置。可重新扫描核对内容。'**
  String get moveDone;

  /// No description provided for @checkLibrary.
  ///
  /// In zh, this message translates to:
  /// **'分集检查'**
  String get checkLibrary;

  /// No description provided for @checkHint.
  ///
  /// In zh, this message translates to:
  /// **'按季核对已入库的正篇集号。操作只修改片库记录，原文件保持不变。'**
  String get checkHint;

  /// No description provided for @checkShowReviewed.
  ///
  /// In zh, this message translates to:
  /// **'显示已忽略和多版本记录'**
  String get checkShowReviewed;

  /// No description provided for @checkClear.
  ///
  /// In zh, this message translates to:
  /// **'没有待处理的分集问题'**
  String get checkClear;

  /// No description provided for @checkVersions.
  ///
  /// In zh, this message translates to:
  /// **'标为多版本'**
  String get checkVersions;

  /// No description provided for @checkVersioned.
  ///
  /// In zh, this message translates to:
  /// **'已标为多版本'**
  String get checkVersioned;

  /// No description provided for @checkIgnored.
  ///
  /// In zh, this message translates to:
  /// **'已忽略'**
  String get checkIgnored;

  /// No description provided for @checkGap.
  ///
  /// In zh, this message translates to:
  /// **'可能缺集'**
  String get checkGap;

  /// No description provided for @checkDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'集号重复'**
  String get checkDuplicate;

  /// No description provided for @checkAdjacent.
  ///
  /// In zh, this message translates to:
  /// **'相邻分集'**
  String get checkAdjacent;

  /// No description provided for @checkIgnore.
  ///
  /// In zh, this message translates to:
  /// **'忽略'**
  String get checkIgnore;

  /// No description provided for @checkRestore.
  ///
  /// In zh, this message translates to:
  /// **'恢复提示'**
  String get checkRestore;

  /// No description provided for @checkCount.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 处集号需要核对'**
  String checkCount(int count);

  /// No description provided for @healthTitle.
  ///
  /// In zh, this message translates to:
  /// **'来源健康度'**
  String get healthTitle;

  /// No description provided for @healthNotes.
  ///
  /// In zh, this message translates to:
  /// **'每项保留最近 30 次结果。响应时间取请求平均值，空结果也算响应。播放进度开始推进时记为启动成功，抽检单独统计。'**
  String get healthNotes;

  /// No description provided for @healthSpeed.
  ///
  /// In zh, this message translates to:
  /// **'平均响应时间'**
  String get healthSpeed;

  /// No description provided for @healthRequests.
  ///
  /// In zh, this message translates to:
  /// **'请求成功率'**
  String get healthRequests;

  /// No description provided for @healthPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放成功率'**
  String get healthPlayback;

  /// No description provided for @healthProbe.
  ///
  /// In zh, this message translates to:
  /// **'播放抽检'**
  String get healthProbe;

  /// No description provided for @healthSelect.
  ///
  /// In zh, this message translates to:
  /// **'定位到来源'**
  String get healthSelect;

  /// No description provided for @downloadFind.
  ///
  /// In zh, this message translates to:
  /// **'搜索作品或章节'**
  String get downloadFind;

  /// No description provided for @downloadFinished.
  ///
  /// In zh, this message translates to:
  /// **'清理已看完的作品'**
  String get downloadFinished;

  /// No description provided for @downloadFinishedHint.
  ///
  /// In zh, this message translates to:
  /// **'将清理以下 {count} 部已读完、看完或听完作品的离线文件与任务，保留进度和收藏。'**
  String downloadFinishedHint(int count);

  /// No description provided for @downloadNoFinished.
  ///
  /// In zh, this message translates to:
  /// **'没有已完成阅读或播放的缓存作品'**
  String get downloadNoFinished;

  /// No description provided for @downloadPromote.
  ///
  /// In zh, this message translates to:
  /// **'优先下载'**
  String get downloadPromote;

  /// No description provided for @downloadCleared.
  ///
  /// In zh, this message translates to:
  /// **'已清理 {count} 部作品的离线缓存'**
  String downloadCleared(int count);

  /// No description provided for @downloadNextOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭自动缓存'**
  String get downloadNextOff;

  /// No description provided for @downloadNextCount.
  ///
  /// In zh, this message translates to:
  /// **'自动缓存后续 {count} 项'**
  String downloadNextCount(int count);

  /// No description provided for @downloadNextHint.
  ///
  /// In zh, this message translates to:
  /// **'打开本作品的在线章节时，自动下载其后的内容。可能占用网络和磁盘空间。'**
  String get downloadNextHint;

  /// No description provided for @downloadTime.
  ///
  /// In zh, this message translates to:
  /// **'约剩 {time}'**
  String downloadTime(String time);

  /// No description provided for @downloadUsed.
  ///
  /// In zh, this message translates to:
  /// **'占用 {size}'**
  String downloadUsed(String size);

  /// No description provided for @downloadWait.
  ///
  /// In zh, this message translates to:
  /// **'正在排队'**
  String get downloadWait;

  /// No description provided for @downloadBytes.
  ///
  /// In zh, this message translates to:
  /// **'已传输 {size}'**
  String downloadBytes(String size);

  /// No description provided for @downloadNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，请检查来源或代理'**
  String get downloadNetwork;

  /// No description provided for @downloadTimeout.
  ///
  /// In zh, this message translates to:
  /// **'请求超时，请稍后重试'**
  String get downloadTimeout;

  /// No description provided for @downloadDisk.
  ///
  /// In zh, this message translates to:
  /// **'磁盘空间不足或无法写入'**
  String get downloadDisk;

  /// No description provided for @downloadInvalid.
  ///
  /// In zh, this message translates to:
  /// **'内容不完整或格式无效'**
  String get downloadInvalid;

  /// No description provided for @downloadUnknown.
  ///
  /// In zh, this message translates to:
  /// **'无法获取内容，请检查来源'**
  String get downloadUnknown;

  /// No description provided for @downloadStatusCode.
  ///
  /// In zh, this message translates to:
  /// **'服务器返回 HTTP {code}'**
  String downloadStatusCode(String code);

  /// No description provided for @vpEpisodeSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索集号或标题'**
  String get vpEpisodeSearch;

  /// No description provided for @vpLocateCurrent.
  ///
  /// In zh, this message translates to:
  /// **'定位当前集'**
  String get vpLocateCurrent;

  /// No description provided for @vpHoldBoost.
  ///
  /// In zh, this message translates to:
  /// **'长按空格或画面临时 3 倍速'**
  String get vpHoldBoost;

  /// No description provided for @vpStepKeys.
  ///
  /// In zh, this message translates to:
  /// **'每次 1 秒，长按连续跳转'**
  String get vpStepKeys;

  /// No description provided for @vpFastStep.
  ///
  /// In zh, this message translates to:
  /// **'每次 30 秒'**
  String get vpFastStep;

  /// No description provided for @vpCountdown.
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒后播放'**
  String vpCountdown(int seconds);

  /// No description provided for @vpPlayNow.
  ///
  /// In zh, this message translates to:
  /// **'立即播放'**
  String get vpPlayNow;

  /// No description provided for @vpCancelNext.
  ///
  /// In zh, this message translates to:
  /// **'取消本次连播'**
  String get vpCancelNext;

  /// No description provided for @vpNextCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已取消本次连播'**
  String get vpNextCancelled;

  /// No description provided for @vpErrorDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看错误详情'**
  String get vpErrorDetails;

  /// No description provided for @vpCollapseError.
  ///
  /// In zh, this message translates to:
  /// **'收起详情'**
  String get vpCollapseError;

  /// No description provided for @vpOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'打开失败，请检查文件或解码支持。'**
  String get vpOpenFailed;

  /// No description provided for @vpRemoteFailed.
  ///
  /// In zh, this message translates to:
  /// **'播放中断，请重试或选择其他可用线路。'**
  String get vpRemoteFailed;

  /// No description provided for @vpBoostActive.
  ///
  /// In zh, this message translates to:
  /// **'临时 3 倍速 · 松开恢复'**
  String get vpBoostActive;

  /// No description provided for @vpSeekNotice.
  ///
  /// In zh, this message translates to:
  /// **'{delta} 秒  ·  {time}'**
  String vpSeekNotice(String delta, String time);

  /// No description provided for @vpNoEpisodeMatches.
  ///
  /// In zh, this message translates to:
  /// **'未找到符合条件的分集'**
  String get vpNoEpisodeMatches;

  /// No description provided for @vpSeen.
  ///
  /// In zh, this message translates to:
  /// **'已看完'**
  String get vpSeen;

  /// No description provided for @vpPlayingNow.
  ///
  /// In zh, this message translates to:
  /// **'正在播放'**
  String get vpPlayingNow;

  /// No description provided for @vpMissingEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'缺集 · {range}'**
  String vpMissingEpisodes(String range);

  /// No description provided for @vpOpenFolderFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开所在目录，请检查磁盘连接。'**
  String get vpOpenFolderFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
