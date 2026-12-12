// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get ttsTitle => '听书';

  @override
  String get ttsFromHere => '从此处朗读';

  @override
  String get ttsResume => '继续上次听书';

  @override
  String get ttsReturn => '回到朗读位置';

  @override
  String get ttsOffline => '使用 Windows 离线语音';

  @override
  String get ttsSystemDefault => '系统默认音色';

  @override
  String get ttsRemoteNotice =>
      '使用 HTTP 后端会将当前及接下来两句正文发送到所填地址。请只使用可信服务；密钥和规则不进入备份。';

  @override
  String get ttsLegado => '粘贴一条 Legado httpTTS JSON（声明式 GET / POST，不执行脚本）';

  @override
  String get ttsDictionary => '启用发音替换词典';

  @override
  String get ttsRules => '每行：原文 => 读音，或 re:正则 => 替换；替换值为空即跳过。';

  @override
  String get ttsEndChapter => '读完本章停止';

  @override
  String get ttsTimerOff => '不定时';

  @override
  String get ttsPrevious => '上一句';

  @override
  String get ttsNext => '下一句';

  @override
  String get ttsToggle => '暂停 / 继续朗读';

  @override
  String get ttsStop => '结束听书';

  @override
  String get ttsPreparing => '正在准备语音…';

  @override
  String get ttsVoiceHelp => '缺少合适的音色？请在 Windows 语言设置中安装对应的语音包。';

  @override
  String get ttsConfigError => '无法读取或保存语音设置，请检查端点、规则、词典和系统加密权限。';

  @override
  String get ttsFailure => '合成或播放失败，可重试或切换至系统语音。';

  @override
  String ttsMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get ttsEngineOpenAi => 'OpenAI / Fish Audio';

  @override
  String get ttsEngineLegado => 'Legado httpTTS 规则';

  @override
  String get ttsEndpointLabel => '接口地址 (Endpoint)';

  @override
  String get ttsModelLabel => '模型 (Model)';

  @override
  String get ttsVoiceLabel => '音色 (Voice)';

  @override
  String get ttsApiKeyLabel => 'API 密钥 (API Key)';

  @override
  String get ttsLegadoRuleLabel => '选择规则 / 音色';

  @override
  String get ttsSettingsSubtitle => '配置离线或在线语音引擎、音色与发音规则';

  @override
  String get ttsFetchModelsVoices => '拉取模型与音色';

  @override
  String get ttsFetching => '正在拉取…';

  @override
  String ttsFetchSummaryServer(int models, int voices) {
    return '已拉取 $models 个模型 · $voices 个音色';
  }

  @override
  String ttsFetchSummaryPresetVoices(int models) {
    return '已拉取 $models 个模型 · 服务端未提供音色接口，已载入常用预设';
  }

  @override
  String ttsFetchSummaryServerVoices(int voices, int models) {
    return '已拉取 $voices 个音色 · 载入 $models 个预设模型';
  }

  @override
  String get ttsFetchSummaryNoVoices =>
      '接口已连通 · 暂未返回音色（可手填 reference_id 或留空使用默认音色）';

  @override
  String get ttsProtocolFishAudio => '已自动识别：Fish Audio';

  @override
  String get ttsProtocolOpenAi => '协议：OpenAI 兼容';

  @override
  String get ttsSelectFromList => '快速选择';

  @override
  String get ttsSearchModels => '筛选模型…';

  @override
  String get ttsSearchVoices => '筛选音色…';

  @override
  String get ttsNoMatchingItems => '无匹配项';

  @override
  String get ttsStartFromCurrent => '从当前页开始朗读';

  @override
  String get ttsPauseReading => '暂停朗读';

  @override
  String get ttsResumeReading => '继续朗读';

  @override
  String get ttsOpenSettings => '语音与引擎设置';

  @override
  String get ttsRefreshVoices => '刷新系统音色';

  @override
  String get ttsEngineSection => '语音引擎';

  @override
  String get ttsEngineWindowsShort => 'Windows 离线';

  @override
  String get ttsEngineOpenAiShort => 'OpenAI / Fish';

  @override
  String get ttsEngineLegadoShort => 'Legado 规则';

  @override
  String get ttsCustomModelHint => '输入或选择模型，例如 tts-1';

  @override
  String get ttsCustomVoiceHint => '输入或选择音色，例如 alloy';

  @override
  String get ttsFishModelHint => '输入或选择模型，例如 s3-pro';

  @override
  String get ttsFishVoiceHint => '粘贴音色 reference_id 或留空使用默认音色';

  @override
  String ttsLegadoRuleCount(int count) {
    return '共检测到 $count 个音色规则';
  }

  @override
  String get ttsVolumeTooltip => '朗读音量（滚轮可调）';

  @override
  String get ttsRateTooltip => '朗读倍速';

  @override
  String get ttsSleepTooltip => '定时停止';

  @override
  String get appTitle => 'MediaNook';

  @override
  String get navComics => '漫画';

  @override
  String get navBooks => '图书';

  @override
  String get navVideos => '视频';

  @override
  String get navSources => '媒体源';

  @override
  String get navSettings => '设置';

  @override
  String get searchPlaceholder => '搜索标题、作者、出版社或简介...';

  @override
  String get refreshScan => '增量刷新';

  @override
  String get scanning => '正在扫描...';

  @override
  String get scanComplete => '扫描完成';

  @override
  String scanSummary(int added, int updated, int removed) {
    return '新增 $added 项，更新 $updated 项，移除 $removed 项';
  }

  @override
  String get sortTitleAsc => '名称 (A-Z)';

  @override
  String get sortTitleDesc => '名称 (Z-A)';

  @override
  String get sortAddedDesc => '最近添加';

  @override
  String get sortRecentRead => '最近阅读';

  @override
  String get viewGrid => '网格视图';

  @override
  String get viewList => '列表视图';

  @override
  String get emptyLibraryTitle => '媒体库暂无内容';

  @override
  String get libraryNoResultsTitle => '没有符合条件的作品';

  @override
  String get libraryNoResultsHint => '试试其他关键词，或清除筛选后查看媒体库。';

  @override
  String get libraryResetSearch => '清除搜索和筛选';

  @override
  String get emptyLibrarySubtitle => '前往“媒体源”添加本地文件夹并扫描，即可开始管理与阅读。';

  @override
  String get goToSources => '前往添加媒体源';

  @override
  String get sourcesTitle => '媒体源管理';

  @override
  String get addSource => '添加媒体源';

  @override
  String get sourceName => '名称';

  @override
  String get sourcePath => '目录路径';

  @override
  String get sourceType => '媒体类型';

  @override
  String get chooseFolder => '选择文件夹';

  @override
  String get deleteSource => '移除媒体源';

  @override
  String deleteSourceConfirm(String name) {
    return '确定要移除媒体源“$name”吗？这不会删除本地磁盘文件，仅从媒体库移除索引。';
  }

  @override
  String get scanSource => '扫描此源';

  @override
  String get scanAllSources => '全部增量刷新';

  @override
  String lastScanned(String time) {
    return '上次扫描：$time';
  }

  @override
  String get neverScanned => '尚未扫描';

  @override
  String get mediaTypeComic => '漫画';

  @override
  String get mediaTypeBook => '图书';

  @override
  String get mediaTypeVideo => '视频';

  @override
  String chaptersCount(int count) {
    return '$count 话';
  }

  @override
  String episodesCount(int count) {
    return '$count 集';
  }

  @override
  String pagesCount(int count) {
    return '$count 页';
  }

  @override
  String get continueReading => '继续阅读';

  @override
  String get startReading => '开始阅读';

  @override
  String get playExternal => '外部播放';

  @override
  String get openFolder => '打开所在目录';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '确定';

  @override
  String get save => '保存';

  @override
  String get delete => '删除';

  @override
  String get close => '关闭';

  @override
  String get back => '返回';

  @override
  String get readerChapters => '目录';

  @override
  String get readerBookmarks => '书签';

  @override
  String get readerSettings => '排版与视图';

  @override
  String get readerAddBookmark => '添加书签';

  @override
  String get readerNoBookmarks => '暂无书签';

  @override
  String get readerNoToc => '暂无目录';

  @override
  String get readerFullscreen => '全屏 (F11)';

  @override
  String get readerExitFullscreen => '退出全屏 (F11)';

  @override
  String get readerModeSingle => '单页模式';

  @override
  String get readerModeDouble => '双页模式';

  @override
  String get readerModeWebtoon => '条漫卷轴';

  @override
  String get readerDirectionLtr => '从左向右 (LTR)';

  @override
  String get readerDirectionRtl => '从右向左 (RTL 日漫)';

  @override
  String get readerCoverOffset => '首页封面单页偏移';

  @override
  String get readerWideSpreadSingle => '跨页宽图自动独占整屏';

  @override
  String get readerFitWidth => '适应宽度';

  @override
  String get readerFitHeight => '适应高度';

  @override
  String get readerFitContain => '适应窗口';

  @override
  String get readerFitOriginal => '原始尺寸';

  @override
  String get readerPrevChapter => '上一章';

  @override
  String get readerNextChapter => '下一章';

  @override
  String get readerFirstChapterHint => '已是第一章';

  @override
  String get readerLastChapterHint => '已是最后一章';

  @override
  String get bookModeScroll => '连续滚动';

  @override
  String get bookModeSinglePage => '左右单栏分页';

  @override
  String get bookModeDoublePage => '左右双栏分页';

  @override
  String get pdfModeContinuous => '连续滚动';

  @override
  String get pdfModeSingle => '单页视图';

  @override
  String get pdfModeDouble => '双页视图';

  @override
  String get fontFamily => '字体';

  @override
  String get fontSize => '字号';

  @override
  String get lineHeight => '行距';

  @override
  String get readerTheme => '背景主题';

  @override
  String get themeLight => '明亮白';

  @override
  String get themeSepia => '护眼纸张';

  @override
  String get themeDarkGray => '柔光暗灰';

  @override
  String get themePureBlack => '深邃纯黑';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsAppearance => '外观与语言';

  @override
  String get settingsThemeMode => '颜色模式';

  @override
  String sidebarThemeCycle(String mode) {
    return '颜色模式：$mode。点击切换。';
  }

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeModeLight => '浅色';

  @override
  String get themeModeDark => '深色';

  @override
  String get settingsLanguage => '界面语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageEn => 'English';

  @override
  String get settingsVideoPlayer => '视频外部播放器';

  @override
  String get settingsVideoPlayerHint =>
      '留空则使用 Windows 系统默认播放器；也可指定 PotPlayer、MPV、VLC 等可执行文件路径。';

  @override
  String get chooseExecutable => '选择播放器程序';

  @override
  String get clearCustomPlayer => '恢复系统默认';

  @override
  String get settingsStorage => '数据存储与便携模式';

  @override
  String get storageModePortable => '便携模式（程序目录 data/）';

  @override
  String get storageModeStandard => '标准模式（系统应用数据目录）';

  @override
  String get storageCurrentPath => '当前数据目录';

  @override
  String get storageEnablePortable => '启用便携模式';

  @override
  String get storageDisablePortable => '切换为标准模式';

  @override
  String get storageModeRestartHint => '已迁移数据并更新模式标记，重启应用后生效。';

  @override
  String get clearCoverCache => '清理封面缓存';

  @override
  String get coverCacheCleared => '封面缓存已清理，刷新扫描后将按需重新生成。';

  @override
  String get settingsAbout => '关于';

  @override
  String get aboutDescription => 'Windows 11 现代风格本地漫画、图书与视频管理工具。';

  @override
  String errorOpenExternalPlayer(String error) {
    return '无法启动外部播放器：$error';
  }

  @override
  String errorLoadContent(String error) {
    return '加载内容失败：$error';
  }

  @override
  String get toggleNavigationPane => '展开 / 收起导航栏';

  @override
  String get multiSelect => '多选整理';

  @override
  String get exitMultiSelect => '退出多选';

  @override
  String selectedCount(int count) {
    return '已选 $count 本';
  }

  @override
  String get selectAll => '全选';

  @override
  String get clearSelection => '清空选择';

  @override
  String get addToCollection => '添加到合集';

  @override
  String get createCollection => '新建合集';

  @override
  String get existingCollection => '加入已有合集';

  @override
  String get collectionName => '合集名称';

  @override
  String get collectionNamePlaceholder => '例如：轻小说合集 / 系列作品';

  @override
  String collectionBadge(int count) {
    return '合集 · $count 卷';
  }

  @override
  String volumesCount(int count) {
    return '$count 卷';
  }

  @override
  String get renameCollection => '重命名合集';

  @override
  String get dissolveCollection => '解散合集';

  @override
  String dissolveCollectionConfirm(String name) {
    return '确定要解散合集“$name”吗？合集内的图书将恢复为独立展示，不会删除本地文件。';
  }

  @override
  String get removeFromCollection => '移出合集';

  @override
  String collectionUpdated(String name) {
    return '已添加到合集“$name”';
  }

  @override
  String get addMoreBooks => '添加图书';

  @override
  String get noAvailableBooksToAdd => '暂无可添加的独立图书';

  @override
  String get navHome => '首页';

  @override
  String get navRecent => '最近阅读';

  @override
  String get globalSearchPlaceholder => '搜索书籍、漫画或视频...';

  @override
  String get homeGreeting => '你好，欢迎回来！';

  @override
  String get homeSubtitle => '在这里管理你的多媒体世界 ✨';

  @override
  String totalBooksCount(int count) {
    return '共 $count 本';
  }

  @override
  String totalComicsCount(int count) {
    return '共 $count 部';
  }

  @override
  String totalVideosCount(int count) {
    return '共 $count 个';
  }

  @override
  String get recentlyAdded => '最近添加';

  @override
  String get recentlyRead => '最近阅读';

  @override
  String get viewMore => '查看更多';

  @override
  String get noRecentItems => '暂无媒体内容，点击左侧“媒体源”添加本地文件夹吧';

  @override
  String get openBookInNewTab => '在新标签页中打开书籍';

  @override
  String get filterBooks => '筛选书库中的图书...';

  @override
  String get noMatchingBooks => '暂无可打开的图书';

  @override
  String get uiOpen => '已打开';

  @override
  String get openBookInNewTab2 => '新增标签页打开其他书籍';

  @override
  String get previousPage => '上一页';

  @override
  String get nextPage => '下一页';

  @override
  String get pinAutoHideOutline => '固定/自动隐藏目录栏';

  @override
  String get pinAutoHideInspector => '固定/自动隐藏辅助栏';

  @override
  String get zoomOut => '缩小页面';

  @override
  String get zoomIn => '放大页面';

  @override
  String get theme => '背景配色';

  @override
  String get customColorPickerThemes => '自由调色器与保存新主题';

  @override
  String get focusViewEsc => '专注无栏视图 (Esc)';

  @override
  String get toggleDayNight => '切换日间 / 夜间主题';

  @override
  String get pinUnpinOutline => '固定/取消固定目录栏';

  @override
  String get stats => '阅读统计';

  @override
  String get pinUnpinInspector => '固定/取消固定辅助栏';

  @override
  String get myBookmarks => '我的书签';

  @override
  String get add => '添加书签';

  @override
  String get currentPage => '当前页码';

  @override
  String get closeEsc => '关闭 (Esc)';

  @override
  String get zoomOut2 => '缩小';

  @override
  String get zoomIn2 => '放大';

  @override
  String get reset100 => '重置 100%';

  @override
  String get autoDetect => '自动识别编码';

  @override
  String get pinAutoHideContents => '固定/自动隐藏目录栏';

  @override
  String get font => '字体';

  @override
  String get size => '字号';

  @override
  String get fontSize2 => '正文字号';

  @override
  String get line => '行距';

  @override
  String get lineHeight2 => '正文行高倍数';

  @override
  String get tracking => '字间距';

  @override
  String get letterSpacing => '字符间距';

  @override
  String get ui00 => '紧凑 0';

  @override
  String get ui03 => '标准 0.3';

  @override
  String get ui08 => '舒展 0.8';

  @override
  String get ui14 => '宽松 1.4';

  @override
  String get para => '段落间距';

  @override
  String get paragraphSpacing => '段落间距';

  @override
  String get ui10 => '紧凑 10';

  @override
  String get ui16 => '标准 16';

  @override
  String get ui22 => '舒朗 22';

  @override
  String get ui28 => '留白 28';

  @override
  String get width => '阅读宽度';

  @override
  String get readingWidth => '阅读版心宽度（单/双栏均生效）';

  @override
  String get ui580 => '紧凑 580';

  @override
  String get ui780 => '标准 780';

  @override
  String get ui980 => '宽栏 980';

  @override
  String get ui1200 => '超宽 1200';

  @override
  String get encoding => '编码';

  @override
  String get focusView => '专注无栏视图 (顶部悬停可切换全屏/退出)';

  @override
  String get toggleDayNight2 => '切换日间 / 夜间模式';

  @override
  String get search => '全文搜索';

  @override
  String get bookDetails => '全书章节与字数详情';

  @override
  String get currentChapter => '当前章节';

  @override
  String get estLength => '全书估算字数';

  @override
  String get readLength => '已读估算字数';

  @override
  String get estRemaining => '预计剩余时间';

  @override
  String get ui1Min => '即将读完';

  @override
  String get encoding2 => '文件编码';

  @override
  String get searchInBook => '输入关键词搜索全书...';

  @override
  String get searchAllChapters => '搜索全书正文';

  @override
  String get pressEnterToSearchAcrossChapters => '输入词语并按回车检索全书章节';

  @override
  String get noMatchesFound => '未找到匹配内容';

  @override
  String get clearHighlight => '清除高亮';

  @override
  String get previousChapter => '↑ 返回上一章';

  @override
  String get endOfBook => '— 全书完 —';

  @override
  String get failedToLoadNextChapterRetry => '衔接下一章失败，点击重试';

  @override
  String get loadingNextChapter => '正在衔接下一章...';

  @override
  String get openComicInNewTab => '在新标签页中打开漫画';

  @override
  String get filterComics => '筛选漫画库...';

  @override
  String get noMatchingComics => '暂无可打开的漫画';

  @override
  String get openComicInNewTab2 => '新增标签页打开其他漫画';

  @override
  String get pinAutoHideChapters => '固定/自动隐藏章节栏';

  @override
  String get pinAutoHideStats => '固定/自动隐藏阅读统计栏';

  @override
  String get soloCover => '封面独占';

  @override
  String get soloWide => '宽图独占';

  @override
  String get saveDefault => '设为默认';

  @override
  String get saveCurrentComicSettingsAsGlobal => '将当前漫画阅读设置保存为全局默认';

  @override
  String get savedAsGlobalDefaultComicSettings => '已保存为全局默认漫画阅读设置';

  @override
  String get zoomOut3 => '缩小 (-)';

  @override
  String get zoomIn3 => '放大 (+)';

  @override
  String get focusCanvasEsc => '专注无栏画布 (Esc)';

  @override
  String get pinUnpinChapters => '固定/取消固定章节栏';

  @override
  String get readingOverview => '阅读统计';

  @override
  String get pinUnpinStats => '固定/取消固定统计栏';

  @override
  String get nextChapter => '下一话';

  @override
  String get nextVolume => '下一卷';

  @override
  String get endOfChapter => '本章已读完';

  @override
  String get readNext => '立即前往';

  @override
  String get clearRecentlyRead => '清空最近阅读记录';

  @override
  String get thisClearsTheRecentlyReadList =>
      '将清空「最近阅读」列表及对应阅读进度记录，但不会删除任何本地媒体文件。确定继续吗？';

  @override
  String get clear => '清空';

  @override
  String get clearHistory => '清空记录';

  @override
  String get removeFromRecent => '从最近阅读移除';

  @override
  String get allVideosAlreadyHaveMetadata => '所有视频均已具备完整元数据，无需重复刮削';

  @override
  String get videoScrapingComplete => '视频海报墙刮削完成';

  @override
  String get ratingHighToLow => '评分从高到低';

  @override
  String get releaseYear => '上映年份';

  @override
  String get scrapeWall => '刮削海报墙';

  @override
  String get scrapeUnmatchedVideos => '一键刮削未匹配视频';

  @override
  String get reScrapeAllVideos => '重新刮削全部视频';

  @override
  String get all => '全部';

  @override
  String get unscraped => '未刮削';

  @override
  String get movies => '电影';

  @override
  String get series => '剧集 / 番剧';

  @override
  String get scrapeMatch => '刮削 / 匹配';

  @override
  String get noSynopsisYetClickScrapeMatch =>
      '暂无剧情简介，可点击下方「刮削 / 重新匹配」自动从 TMDB 或 Bangumi 拉取海报、评分与简介。';

  @override
  String get playEp1 => '播放第 1 集';

  @override
  String get playNow => '立即播放';

  @override
  String get scrapeMatch2 => '刮削 / 重新匹配';

  @override
  String get videoScraperPosterWall => '视频刮削与海报墙 (TMDB + Bangumi)';

  @override
  String get defaultScraperSource => '默认刮削数据源';

  @override
  String get autoTriesTmdbFirstAndFalls => '自动模式优先查 TMDB，未命中或未填密钥时自动回退 Bangumi';

  @override
  String get autoTmdbBangumi => '自动 (TMDB + Bangumi)';

  @override
  String get tmdbApiKeyOrReadAccess =>
      'TMDB API 密钥 / Read Access Token（两者自动兼容）';

  @override
  String get pasteEitherYour32CharApi =>
      '可直接粘贴 32 位 API Key 或 eyJ... 开头的读访问令牌；本机经 Windows DPAPI 加密存储，且不会随备份包导出。';

  @override
  String get pasteTmdbApiKeyOrRead => '粘贴 TMDB API Key 或 Read Access Token...';

  @override
  String get optionalTmdbApiProxyMirrorUrl => 'TMDB API 代理/镜像地址（选填，留空使用官方地址）';

  @override
  String get optionalHttpProxyEGHttp =>
      'HTTP 代理（选填，供 TMDB / 海报下载走本地代理，如 http://127.0.0.1:7890）';

  @override
  String get tmdbConnectionSucceeded => 'TMDB 连接成功，可正常刮削海报与简介';

  @override
  String get testTmdbConnection => '测试 TMDB 连接';

  @override
  String get exportNfoPosterJpgToVideo => '同时导出 .nfo 与 poster.jpg 到视频目录';

  @override
  String get whenOffOriginalFoldersRemainUntouched =>
      '关闭时仅保存内部缓存，不触碰原文件夹；开启后在刮削时补充写入侧车文件，已存在的同名文件将自动跳过绝不覆盖';

  @override
  String get dataStorageLocation => '数据存储位置';

  @override
  String get select => '选择此文件夹';

  @override
  String get dataMigratedRestartMedianookToApply =>
      '数据已迁移至新位置，重启 MediaNook 后生效。';

  @override
  String get migrating => '迁移中...';

  @override
  String get changeFolder => '更改位置...';

  @override
  String get resetToDefaultFolderRestartMedianook =>
      '已恢复默认数据位置，重启 MediaNook 后生效。';

  @override
  String get resetDefault => '恢复默认';

  @override
  String get used => '当前占用';

  @override
  String get playVideo => '播放视频';

  @override
  String get uiOpen2 => '打开阅读';

  @override
  String get scrapeMatchMetadata => '刮削 / 匹配海报与简介...';

  @override
  String get changeCoverImage => '修改预览图片...';

  @override
  String get viewMetadata => '查看元数据详情';

  @override
  String get revealInExplorer => '在文件夹中定位';

  @override
  String get openCollection => '打开合集';

  @override
  String get coverUpdated => '预览图片已更新';

  @override
  String get failedToUpdateCover => '更新预览图片失败';

  @override
  String get metadataDetails => '元数据详情';

  @override
  String get unableToLoadMetadata => '无法读取元数据';

  @override
  String get changeCover => '修改预览图';

  @override
  String get author => '作者';

  @override
  String get publisher => '出版商';

  @override
  String get date => '出版日期';

  @override
  String get year => '年份';

  @override
  String get rating => '评分';

  @override
  String get language => '语言';

  @override
  String get subjects => '标签';

  @override
  String get format => '格式';

  @override
  String get size2 => '文件大小';

  @override
  String get modified => '修改时间';

  @override
  String get location => '文件路径';

  @override
  String get summary => '简介';

  @override
  String get singleComic => '单卷漫画';

  @override
  String get multiChapterComic => '多话漫画合集';

  @override
  String get singleVideo => '独立视频';

  @override
  String get videoRelatedWorks => '系列作品';

  @override
  String get videoMainWork => '正篇';

  @override
  String get videoSpinoffWork => '外传';

  @override
  String get videoMovieWork => '剧场版';

  @override
  String get videoSeries => '视频剧集合集';

  @override
  String get clickToJumpToPage => '点击输入页码跳转';

  @override
  String get jumpToPage => '跳转到指定页';

  @override
  String get go => '跳转';

  @override
  String get backgroundCustomThemes => '背景与自定义主题';

  @override
  String get aaPreview => 'Aa 阅读预览';

  @override
  String get presets => '预设主题';

  @override
  String get eyeGreen => '护眼豆沙绿';

  @override
  String get savedCustomThemes => '我保存的主题';

  @override
  String get background => '调配背景色';

  @override
  String get textColor => '调配文字色';

  @override
  String get autoText => '恢复自动字色';

  @override
  String get newThemeName => '输入新主题名（如：午后暖茶）';

  @override
  String get saveTheme => '保存新主题';

  @override
  String get exitFullscreen => '退出全屏';

  @override
  String get fullscreen => '全屏显示';

  @override
  String get exitFocusEsc => '退出专注 (Esc)';

  @override
  String get backToLibrary => '返回书库主页';

  @override
  String get closeTab => '关闭此标签页';

  @override
  String get readTime => '已读时长';

  @override
  String get progress => '阅读进度';

  @override
  String get speed => '阅读速度';

  @override
  String get bookmarks => '累计书签';

  @override
  String get deleteBookmark => '删除书签';

  @override
  String get ui1Min2 => '< 1 分钟';

  @override
  String get scrapeMatchVideoMetadata => '刮削与匹配影视元数据';

  @override
  String get exportNfoPoster => '同时导出 .nfo & 海报';

  @override
  String get movieAnimeTitle => '输入片名 / 番剧名...';

  @override
  String get autoDual => '自动 (双源)';

  @override
  String get search2 => '搜索';

  @override
  String get tipTmdbApiKeyNotSet =>
      '提示：尚未在「设置 → 视频刮削与海报墙」填写 TMDB API Key，当前自动模式将使用 Bangumi 搜索。';

  @override
  String get downloadingPosterSavingMetadata => '正在下载高清海报并写入元数据...';

  @override
  String get noMatchesFoundTryAShorter => '未找到匹配结果，可尝试简化片名或切换数据源';

  @override
  String get apply => '应用';

  @override
  String pdfPageNumber(int page) {
    return '第 $page 页';
  }

  @override
  String pdfPageOfTotal(int page, int total) {
    return 'P.$page / $total';
  }

  @override
  String pdfSpeedPagesPerHour(int speed) {
    return '约 $speed 页 / 小时';
  }

  @override
  String bookmarksCountShort(int count) {
    return '$count 条';
  }

  @override
  String pdfBookmarkMeta(int page, String time) {
    return '$page 页 · $time';
  }

  @override
  String txtEncodingDetected(String encoding) {
    return '文本编码（识别：$encoding）';
  }

  @override
  String reflowSpeedCharsPerMin(int speed) {
    return '约 $speed 字 / 分钟';
  }

  @override
  String reflowBookmarkChapterPage(int chapter, int page) {
    return '第 $chapter 章 · 第 $page 页';
  }

  @override
  String reflowBookmarkChapter(int chapter) {
    return '第 $chapter 章';
  }

  @override
  String reflowTotalCharsWan(String wan, int total) {
    return '约 $wan 万字';
  }

  @override
  String reflowReadChars(int count) {
    return '$count 字';
  }

  @override
  String reflowEstRemainingMin(int minutes) {
    return '约 $minutes 分钟';
  }

  @override
  String searchMatchesFound(int count) {
    return '找到 $count 处匹配';
  }

  @override
  String chapterIndexLabel(int chapter) {
    return '第 $chapter 章';
  }

  @override
  String comicChapterFooterStatus(int page, int total, int chapters) {
    return '本话第 $page / $total 页 · 共 $chapters 话';
  }

  @override
  String comicChaptersShort(int count) {
    return '$count 话';
  }

  @override
  String videoScrapeCancelledSummary(int total, int succeeded, int failed) {
    return '已取消刮削（已完成 $total 部：成功 $succeeded 部，未匹配 $failed 部）';
  }

  @override
  String videoScrapeCompletedSummary(int total, int succeeded, int failed) {
    return '共处理 $total 部：成功 $succeeded 部，未匹配 $failed 部';
  }

  @override
  String videoScrapingButtonLabel(int processed, int total) {
    return '刮削中 ($processed/$total)';
  }

  @override
  String videoScrapingBannerTitle(int current, int total, String title) {
    return '正在刮削 ($current/$total)：$title';
  }

  @override
  String videoScrapingBannerStats(int succeeded, int failed) {
    return '成功 $succeeded · 跳过 $failed';
  }

  @override
  String videoEpisodeListHeader(int count) {
    return '分集列表（共 $count 集）';
  }

  @override
  String videoEpisodeCountChip(int count) {
    return '共 $count 集';
  }

  @override
  String customCoverSavedMsg(String title) {
    return '已为《$title》保存自定义封面（后续重新扫描会自动保留）。';
  }

  @override
  String pageJumpRangeError(int total) {
    return '请输入 1 到 $total 之间的页码';
  }

  @override
  String pageJumpRangeHint(int total) {
    return '范围：1 ~ $total';
  }

  @override
  String customThemeDefaultName(String hex) {
    return '主题 $hex';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String durationHours(int hours) {
    return '$hours 小时';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String timestampToday(String time) {
    return '今天 $time';
  }

  @override
  String timestampYesterday(String time) {
    return '昨天 $time';
  }

  @override
  String timestampTwoDaysAgo(String time) {
    return '前天 $time';
  }

  @override
  String get readerAutoLabel => '自动';

  @override
  String get backupExportBtn => '导出备份...';

  @override
  String get backupImportBtn => '从备份恢复...';

  @override
  String get backupSectionTitle => '数据备份与恢复';

  @override
  String get backupSectionSubtitle =>
      '将数据库、封面缓存、阅读进度、书签、合集与设置打包导出为 ZIP（自动剔除 API 密钥等敏感凭据）';

  @override
  String backupExportSuccess(String path) {
    return '备份已导出至：$path';
  }

  @override
  String get backupImportConfirmTitle => '确认从备份恢复';

  @override
  String get backupImportConfirmBody =>
      '恢复备份将在下次重启 MediaNook 时安全替换数据库与封面缓存（替换前保留回滚副本，且不会改动本地媒体文件）。确定继续吗？';

  @override
  String get backupImportSuccess => '备份已就绪，请重启 MediaNook 完成恢复。';

  @override
  String get coverCacheLimitTitle => '封面缓存容量上限';

  @override
  String get coverCacheLimitSubtitle => '超过上限后按最久未使用顺序自动清理多余缓存';

  @override
  String get coverCacheUnlimited => '不限制';

  @override
  String get cleanOrphanCoversBtn => '清理残留缓存';

  @override
  String cleanOrphanCoversResult(int count, String size) {
    return '已清理 $count 个残留封面，释放 $size';
  }

  @override
  String get cleanOrphanCoversNone => '未发现多余的残留封面缓存';

  @override
  String get dropSourceDialogTitle => '添加拖拽的文件夹为媒体源';

  @override
  String get dropSourceFolderHint => '检测到拖入文件夹，请选择该目录对应的媒体类型：';

  @override
  String get dropSourceUnsupported => '未检测到可导入的文件夹或受支持的媒体文件';

  @override
  String get autoScrollLabel => '自动滚屏';

  @override
  String get autoScrollTooltip => '开启/暂停自动平滑滚屏 (A)';

  @override
  String get autoScrollSpeedTitle => '自动滚屏速度';

  @override
  String get autoScrollSlow => '慢速';

  @override
  String get autoScrollMedium => '适中';

  @override
  String get autoScrollFast => '较快';

  @override
  String get autoScrollTurbo => '极快';

  @override
  String get comicNudgeSpreadLabel => '微调配对';

  @override
  String get comicNudgeSpreadTooltip => '单步偏移双页配对以对齐跨页 (O)';

  @override
  String get comicNudgeSpreadToast => '已切换双页配对偏移';

  @override
  String comicResumeProgress(int pct) {
    return '已读 $pct%';
  }

  @override
  String get comicCurrentChapterBadge => '上次读到';

  @override
  String collectionItemsCount(int count) {
    return '共 $count 项';
  }

  @override
  String get addMoreItems => '添加作品';

  @override
  String get noAvailableItemsToAdd => '暂无可添加的独立作品';

  @override
  String selectionCountItems(int count) {
    return '已选 $count 项';
  }

  @override
  String videoSeasonTab(int season) {
    return '第 $season 季';
  }

  @override
  String get videoSpecialsTab => '特别篇 / OVA';

  @override
  String get videoAllEpisodesTab => '全部';

  @override
  String get videoMediaInfoTitle => '媒体文件信息';

  @override
  String get videoFilePathLabel => '相对路径';

  @override
  String get videoFileSizeLabel => '文件大小';

  @override
  String get videoFormatLabel => '媒体标签';

  @override
  String get videoMoreMoviesTitle => '同库其他影视';

  @override
  String get videoSynopsisTitle => '剧情简介';

  @override
  String get videoLayoutCardsTooltip => '图文剧照卡片视图';

  @override
  String get videoLayoutCompactTooltip => '紧凑选集矩阵视图';

  @override
  String videoSeasonsEpisodesChip(int seasons, int episodes) {
    return '$seasons 季 · 共 $episodes 集';
  }

  @override
  String get editEpisodeAction => '编辑 / 匹配此集';

  @override
  String get editEpisodeDialogTitle => '编辑与匹配单集';

  @override
  String get episodeSeasonLabel => '所属季';

  @override
  String get episodeNumberLabel => '集号';

  @override
  String get episodeTitleLabel => '单集标题';

  @override
  String get episodeSummaryLabel => '单集简介';

  @override
  String get episodeOnlineMatchHeader => '从 TMDB / Bangumi 在线匹配';

  @override
  String get episodeSearchSeriesPlaceholder => '输入剧名关键词...';

  @override
  String get episodeFetchListBtn => '拉取分集';

  @override
  String get episodeApplySingleBtn => '套用此集';

  @override
  String episodeApplyWholeSeasonBtn(int count) {
    return '一键套用到当前季 ($count 集)';
  }

  @override
  String get episodeAppliedToast => '已更新单集元数据';

  @override
  String episodeBatchAppliedToast(int count) {
    return '已为当前季更新 $count 集元数据';
  }

  @override
  String get episodeNoRemoteList => '未拉取到该季分集，请尝试更换剧名、数据源或季号';

  @override
  String get homeContinueSection => '继续';

  @override
  String get homeContinueResume => '继续';

  @override
  String get homeContinueOnlineUnavailable => '上次打开的章节或其来源已不可用。';

  @override
  String get homeRecentBooks => '最近图书';

  @override
  String get homeRecentComics => '最近漫画';

  @override
  String get homeRecentVideos => '最近视频';

  @override
  String get sidebarCollectionsHeader => '合集';

  @override
  String get cpExcerpts => '书签与摘录';

  @override
  String get commandPalettePlaceholder => '搜索标题、作者、简介、摘录、合集或快捷操作…';

  @override
  String get cpExcerptUnavailable => '找不到这条摘录对应的作品或章节。';

  @override
  String get commandPaletteItemsGroup => '媒体库作品';

  @override
  String get commandPaletteCollectionsGroup => '合集';

  @override
  String get commandPaletteActionsGroup => '快捷操作';

  @override
  String get commandPaletteActionScan => '增量扫描全部媒体源';

  @override
  String get commandPaletteActionToggleTheme => '切换深色 / 浅色外观';

  @override
  String get commandPaletteActionGoSources => '管理媒体源';

  @override
  String get commandPaletteActionGoSettings => '打开应用设置';

  @override
  String get commandPaletteNoResults => '未找到匹配的作品或命令';

  @override
  String get subTypeEpub => 'EPUB 电子书';

  @override
  String get subTypeMobi => 'MOBI 电子书';

  @override
  String get subTypeAzw3 => 'AZW3 电子书';

  @override
  String get subTypeTxt => 'TXT 纯文本';

  @override
  String get subTypePdf => 'PDF 文档';

  @override
  String get settingsTabGeneral => '通用与外观';

  @override
  String get settingsTabScraper => '影片元数据';

  @override
  String get settingsTabStorage => '存储与同步';

  @override
  String get settingsTabVideo => '视频播放';

  @override
  String get settingsTabAudio => '音频播放';

  @override
  String get settingsTabOnline => '在线来源与网络';

  @override
  String get settingsVideoExtras => '字幕与弹幕';

  @override
  String get settingsTabAbout => '关于';

  @override
  String get episodeCustomSeasonOption => '+ 自定义季名称…';

  @override
  String get episodeCustomSeasonLabel => '自定义季名称';

  @override
  String get episodeCustomSeasonPlaceholder => '例如：最终季、剧场版、外传篇…';

  @override
  String episodeApplySeasonToFolder(int count) {
    return '同时将同目录的 $count 集移至该所属季';
  }

  @override
  String get episodeChangeCoverBtn => '更换剧照';

  @override
  String get videoMovieTab => '剧场版';

  @override
  String get scanPhaseWalking => '正在扫描目录…';

  @override
  String get scanPhaseIndexing => '正在更新索引…';

  @override
  String scanPhaseCovers(int done, int total) {
    return '提取封面 $done / $total';
  }

  @override
  String scanSkippedDuplicates(int count) {
    return '跳过 $count 个跨源重复';
  }

  @override
  String scanFailedDirsWarning(int count, String dirs) {
    return '跳过 $count 个无法读取的目录：$dirs';
  }

  @override
  String get scanCompleteWithWarnings => '扫描完成（含警告）';

  @override
  String get scanFailedTitle => '扫描失败';

  @override
  String get scanWarningDetailsTitle => '扫描警告与跳过目录';

  @override
  String get viewDetails => '查看详情';

  @override
  String get editSource => '配置与排除目录';

  @override
  String get excludedSubdirsLabel => '排除子目录';

  @override
  String get excludedSubdirsHint => '输入目录名（如 花絮、Sample）或相对路径（如 电影/花絮）';

  @override
  String get excludedSubdirsAddBtn => '添加';

  @override
  String get excludedSubdirsPickBtn => '选择子目录';

  @override
  String excludedSubdirsCount(int count) {
    return '已排除 $count 项';
  }

  @override
  String get excludedSubdirsOutsideRoot => '所选文件夹必须位于当前媒体源路径内部';

  @override
  String get excludedSubdirsPresetsLabel => '常用排除：';

  @override
  String get saveAndRescan => '保存并重新扫描';

  @override
  String get allAuthors => '全部作者';

  @override
  String get filterByAuthor => '按作者筛选';

  @override
  String get clearFilter => '清除筛选';

  @override
  String get scrapeSelectedVideos => '刮削所选';

  @override
  String get readerCopyText => '复制';

  @override
  String get readerHighlightText => '高亮';

  @override
  String get readerRemoveHighlight => '取消高亮';

  @override
  String get readerSearchSelected => '搜全书';

  @override
  String get readerBookmarkSelected => '摘录书签';

  @override
  String get readerSelectAll => '全选';

  @override
  String get readerCopiedToast => '已复制到剪贴板';

  @override
  String get readerHighlightAddedToast => '已添加高亮摘录';

  @override
  String get readerHighlightBadge => '高亮';

  @override
  String get nfoExportConfirmTitle => '确认开启 .nfo 与海报导出';

  @override
  String get nfoExportConfirmBody =>
      '开启后，执行视频刮削时会在原视频所在目录生成 .nfo、poster.jpg 与 fanart.jpg 侧车文件（兼容 Kodi / Emby / Jellyfin）。\n\n为保护原有文件，若目录中已存在同名文件将自动跳过，绝不覆盖。确定开启吗？';

  @override
  String get nfoExportConfirmEnableBtn => '确认开启';

  @override
  String get editMetadata => '编辑元数据';

  @override
  String get editMetadataTitle => '编辑作品信息';

  @override
  String get editMetadataTitleLabel => '标题';

  @override
  String get editMetadataAuthorLabel => '作者';

  @override
  String get editMetadataAuthorPlaceholder => '输入作者名（留空则清除）';

  @override
  String get editMetadataSummaryLabel => '简介';

  @override
  String get editMetadataSummaryPlaceholder => '输入作品简介（留空则清除）';

  @override
  String get editMetadataPersistHint => '手动修改的标题、作者与简介将在重新扫描时自动保留';

  @override
  String get editMetadataResetBtn => '恢复默认识别';

  @override
  String get editMetadataSavedToast => '已保存元数据修改（重扫自动保留）';

  @override
  String get editMetadataResetToast => '已清除手动锁定，重新扫描将恢复原始元数据';

  @override
  String get removeFromIndex => '移出索引';

  @override
  String get removeFromIndexConfirmTitle => '将作品移出索引';

  @override
  String removeFromIndexConfirmBody(String title) {
    return '确定将《$title》单独移出 MediaNook 索引吗？\n\n本地文件不会被删除，同目录的其他作品不受影响；后续重新扫描也不会自动重新收录（可随时在媒体源设置中恢复）。';
  }

  @override
  String removeFromIndexSuccessToast(String title) {
    return '已将《$title》移出索引（本地文件已保留）';
  }

  @override
  String get excludedItemsLabel => '已单独移出索引的作品';

  @override
  String excludedItemsCount(int count) {
    return '已移出 $count 部';
  }

  @override
  String get importFilesBtn => '导入文件';

  @override
  String get importFilesDialogTitle => '导入单个媒体文件';

  @override
  String get importFilesPdfChoiceHint => '检测到 PDF 文件，请选择将其归入的媒体库类型：';

  @override
  String get dropFilesDialogTitle => '导入拖入的媒体文件';

  @override
  String get dropFilesHint => '检测到拖入的本地媒体文件，确认后立即加入索引：';

  @override
  String get dropMixedDialogTitle => '导入拖入的文件夹与文件';

  @override
  String importFilesSuccessToast(int count) {
    return '已导入 $count 个媒体文件';
  }

  @override
  String importFilesPartialToast(int imported, int skipped) {
    return '已导入 $imported 个文件，跳过 $skipped 个不支持的文件';
  }

  @override
  String singleFileSourceBadge(int count) {
    return '单文件 · $count 项';
  }

  @override
  String get includedFilesLabel => '已导入的单文件';

  @override
  String get addMoreFilesBtn => '继续添加文件';

  @override
  String get videoPlaybackErrorTitle => '无法播放';

  @override
  String get videoPlaybackErrorFileMissing => '找不到视频文件，可能已被移动、重命名，或所在磁盘已断开。';

  @override
  String videoPlaybackErrorFailed(String detail) {
    return '视频无法播放。文件可能已损坏，或当前格式/解码不受支持。$detail';
  }

  @override
  String get videoPlaybackRetry => '重试';

  @override
  String get videoPlaybackOpenExternal => '用外部播放器打开';

  @override
  String get navAudio => '音频';

  @override
  String get mediaTypeAudio => '音频';

  @override
  String totalAudiosCount(int count) {
    return '$count 张 / 首音频';
  }

  @override
  String tracksCount(int count) {
    return '$count 首 / 集';
  }

  @override
  String get singleAudio => '单曲 / 单集音频';

  @override
  String get audioAlbum => '专辑 / 有声书合集';

  @override
  String get emptyAudiosTitle => '还没有音频资源';

  @override
  String get emptyAudiosSubtitle =>
      '前往「媒体源」添加本地音乐或有声书/播客文件夹（支持 MP3、FLAC、M4A、M4B、OGG、OPUS、WAV 等）';

  @override
  String get audioPlayNow => '立即播放';

  @override
  String get audioPlayNext => '下一首播放';

  @override
  String get audioAddToQueue => '加入播放队列';

  @override
  String get audioAddedToQueueToast => '已加入播放队列';

  @override
  String get navOnline => '在线发现';

  @override
  String get onlineSourcesBtn => '在线源';

  @override
  String get onlineSourcesManageTitle => '在线规则源管理';

  @override
  String get onlineSourcesManageSubtitle =>
      '配置图书、漫画、视频、音频的自定义 JSON 规则与 Legado 兼容书源';

  @override
  String get commandPaletteActionGoOnline => '前往在线发现';

  @override
  String get scrollLeft => '向左滚动';

  @override
  String get scrollRight => '向右滚动';

  @override
  String get audioNowPlayingTitle => '正在播放';

  @override
  String get audioQueueEmpty => '当前播放队列为空';

  @override
  String get audioLoopAll => '列表循环';

  @override
  String get audioLoopOne => '单曲循环';

  @override
  String get audioLoopOff => '顺序播放';

  @override
  String get audioSleepAfterTrackShort => '本曲后停';

  @override
  String get audioSourceOnline => '在线音频';

  @override
  String get audioSourceLocal => '本地音频';

  @override
  String get audioRewind15s => '快退 15 秒';

  @override
  String get audioForward30s => '快进 30 秒';

  @override
  String get audioPreviousTrack => '上一首';

  @override
  String get audioNextTrack => '下一首';

  @override
  String get audioPlay => '播放';

  @override
  String get audioPause => '暂停';

  @override
  String get audioSpeedTooltip => '倍速（点击切换常用倍速）';

  @override
  String get audioSleepActiveTooltip => '定时关闭已开启（点击打开设置）';

  @override
  String get audioShuffleOn => '随机播放（开）';

  @override
  String get audioShuffleOff => '随机播放（关）';

  @override
  String get audioShuffle => '随机播放';

  @override
  String get audioMute => '静音';

  @override
  String get audioUnmute => '取消静音';

  @override
  String get audioLyricsAndNowPlaying => '歌词与正在播放';

  @override
  String audioQueueCount(int count) {
    return '播放队列 ($count)';
  }

  @override
  String get audioStopAndClose => '停止并关闭播放条';

  @override
  String audioPlaybackSpeed(String speed) {
    return '播放倍速 · $speed';
  }

  @override
  String get audioSetDefaultSpeed => '设为默认';

  @override
  String get audioSleepTimer => '定时关闭';

  @override
  String get audioSleepTimerAfterTrack => '定时关闭 · 播完本曲后停止';

  @override
  String audioSleepTimerRemaining(String remaining) {
    return '定时关闭 · 剩余 $remaining';
  }

  @override
  String get audioSleepOff => '关闭';

  @override
  String audioSleepMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get audioSleepAfterCurrentTrack => '播完本曲';

  @override
  String get audioLyricsTab => '歌词';

  @override
  String audioLyricsTabWithSource(String source) {
    return '歌词 ($source)';
  }

  @override
  String get audioEmbeddedLyrics => '内嵌歌词';

  @override
  String get audioClearQueue => '清空队列';

  @override
  String get audioNoLyricsTitle => '未检测到歌词文件或内嵌歌词';

  @override
  String get audioNoLyricsHint => '将同名 .lrc 文件放在音频同目录即可自动同步滚动';

  @override
  String get audioAllTracks => '全部曲目';

  @override
  String get audioPlayAll => '全部播放';

  @override
  String audioResumeTrack(int track, String time) {
    return '继续收听 · 第 $track 轨 · $time';
  }

  @override
  String audioResumeSingle(String time) {
    return '继续收听 · $time';
  }

  @override
  String get audioLyricsAndDetail => '歌词 / 详情';

  @override
  String get audioQueueTitle => '播放队列';

  @override
  String audioAddedTracksToQueue(int count) {
    return '已将 $count 首音频加入播放队列';
  }

  @override
  String audioInsertedNextToast(String title) {
    return '已插入「$title」到下一首';
  }

  @override
  String audioAddedTrackToast(String title) {
    return '已加入「$title」';
  }

  @override
  String get onlineSectionDiscover => '发现与搜索';

  @override
  String get onlineSectionFavorites => '在线收藏';

  @override
  String get onlineSectionHistory => '最近记录';

  @override
  String get onlineFavoriteAdd => '收藏';

  @override
  String get onlineFavoriteAdded => '已收藏';

  @override
  String get onlineFavoriteAddedToast => '已加入在线收藏';

  @override
  String get onlineFavoriteRemovedToast => '已取消收藏';

  @override
  String get onlineFavoritesEmptyTitle => '还没有在线收藏';

  @override
  String get onlineFavoritesEmptySubtitle =>
      '在任意在线图书、漫画、视频或音频详情页点击「收藏」，即可在此跨类型集中管理与一键直达';

  @override
  String get onlineHistoryEmptyTitle => '暂无在线浏览记录';

  @override
  String get onlineHistoryEmptySubtitle =>
      '阅读在线图书/漫画或播放在线视频/音频后，进度会自动保存于此，随时无缝续看';

  @override
  String get onlineHistoryClearAll => '清空记录';

  @override
  String get onlineHistorySelectDeleteBtn => '选择删除';

  @override
  String onlineHistoryDeleteSelectedBtn(int count) {
    return '删除所选 ($count)';
  }

  @override
  String get onlineHistoryDeleteSelectedConfirmTitle => '删除所选在线记录';

  @override
  String onlineHistoryDeleteSelectedConfirmBody(int count) {
    return '确定删除已选中的 $count 条在线浏览记录吗？（不影响在线收藏与本地媒体库）';
  }

  @override
  String onlineHistoryDeletedSelectedToast(int count) {
    return '已删除 $count 条在线记录';
  }

  @override
  String get onlineHistoryClearConfirmTitle => '清空在线浏览记录';

  @override
  String get onlineHistoryClearConfirmBody =>
      '将清除当前筛选范围内的在线阅读、观看与收听进度记录（不影响在线收藏与本地媒体库）。';

  @override
  String get onlineHistoryRemovedToast => '已移出在线记录';

  @override
  String get onlineHistoryClearedToast => '已清空在线浏览记录';

  @override
  String get onlineSourceMissingToast => '原在线规则源已被删除，无法打开该作品';

  @override
  String onlineSearchingProgress(int done, int total, int count) {
    return '正在检索 $done / $total 个规则源（已返回 $count 条）…';
  }

  @override
  String get onlineStopSearch => '停止';

  @override
  String get onlineRemoveFavoriteTooltip => '取消收藏';

  @override
  String get onlineRemoveHistoryTooltip => '移除记录';

  @override
  String get recentSourceLocal => '本地媒体库';

  @override
  String get recentSourceOnline => '在线记录';

  @override
  String readerChapterNumber(int num) {
    return '第 $num 章';
  }

  @override
  String videoResumeWithBadge(String badge, String time) {
    return '继续播放 · $badge $time';
  }

  @override
  String videoResumeWithTime(String time) {
    return '继续播放 · $time';
  }

  @override
  String get bcSortRatingDesc => '评分最高';

  @override
  String get bcSortYearDesc => '上映年份';

  @override
  String get bcBadgeVideo => '影视合集';

  @override
  String get bcBadgeComic => '漫画合集';

  @override
  String get bcBadgeAudio => '音频合集';

  @override
  String get bcBadgeBook => '图书合集';

  @override
  String bcCountVideo(int count) {
    return '$count 部影片';
  }

  @override
  String bcCountComic(int count) {
    return '$count 部漫画';
  }

  @override
  String bcCountAudio(int count) {
    return '$count 张音频';
  }

  @override
  String get bcActionContinueWatch => '继续观看';

  @override
  String get bcActionStartWatch => '开始观看';

  @override
  String get bcActionContinueListen => '继续收听';

  @override
  String get bcActionStartListen => '开始收听';

  @override
  String bcProgressWatched(int percent) {
    return '已看 $percent%';
  }

  @override
  String bcLastProgressTitle(String title) {
    return '上次进度：$title';
  }

  @override
  String bcFirstItemTitle(String title) {
    return '首部作品：$title';
  }

  @override
  String get bcViewGridTooltip => '海报墙视图';

  @override
  String get bcViewListTooltip => '列表视图';

  @override
  String get cpScopeCollections => '合集';

  @override
  String get cpScopeActions => '操作';

  @override
  String get cpSubTypeComicSingle => '单话漫画';

  @override
  String get cpSubTypeComicSeries => '连载漫画';

  @override
  String get cpSubTypeVideoSingle => '电影';

  @override
  String get cpSubTypeVideoCollection => '剧集';

  @override
  String get cpSubTypeAudioSingle => '单曲';

  @override
  String get cpSubTypeAudioAlbum => '专辑';

  @override
  String cpCollectionCountBooks(int count) {
    return '$count 册图书';
  }

  @override
  String get cpCollectionBadge => '合集';

  @override
  String get cpHintSelect => '选择';

  @override
  String get cpHintOpen => '打开';

  @override
  String get cpHintSwitchTab => '切换分类';

  @override
  String cpShowingCount(int count) {
    return '显示 $count 项';
  }

  @override
  String get stVideoSectionTitle => '播放与进度';

  @override
  String get stVideoUseBuiltInTitle => '默认使用内置视频播放器';

  @override
  String get stVideoUseBuiltInSubtitle =>
      '开启后直接应用内播放（支持倍速、自动连播、弹幕与字幕等播放器内设置）；关闭则调用外部播放器';

  @override
  String get stVideoRememberProgressTitle => '记住视频播放进度与断点续播';

  @override
  String get stVideoRememberProgressSubtitle => '自动保存当前播放时间与集数，下次打开无缝续播';

  @override
  String get stDanmakuSourcesTitle => '自定义弹幕源管理';

  @override
  String get stDanmakuSourcesEmpty =>
      '尚未添加在线弹幕源（兼容弹弹play v2 接口、自定义 JSON/XML API 或直链）';

  @override
  String stDanmakuSourcesSummary(int total, int enabled) {
    return '已配置 $total 个弹幕源（已启用 $enabled 个）';
  }

  @override
  String get stDanmakuManageBtn => '管理弹幕源';

  @override
  String get stSubtitleConfigHint =>
      '网络字幕搜索配置（选填，OpenSubtitles API Key 经本机 DPAPI 加密存储且不随备份外传）';

  @override
  String get stSubtitleOpenSubPlaceholder => 'OpenSubtitles.com API Key（选填）...';

  @override
  String stSubtitleCustomApiHint(Object lang, Object query) {
    return '自定义字幕搜索 API 地址（选填，如 https://sub.example.com/search?query=$query&lang=$lang）';
  }

  @override
  String get stAudioSectionTitle => '本地音频与有声书播放';

  @override
  String get stAudioRememberTitle => '记住音频与有声书播放进度';

  @override
  String get stAudioRememberSubtitle => '为长音频、播客与多轨有声书专辑自动保存上次收听的轨次与时间点';

  @override
  String get stAudioResumeThresholdTitle => '单曲自动断点续听阈值';

  @override
  String get stAudioResumeThresholdSubtitle =>
      '超过该时长的单音频（如播客/单文件有声书）重开时自动续听，短歌曲则从头播放';

  @override
  String get stAudioResumeAll => '全部音频自动续听';

  @override
  String get stAudioResume3Min => '超过 3 分钟（推荐）';

  @override
  String get stAudioResume10Min => '超过 10 分钟';

  @override
  String get stAudioResume30Min => '超过 30 分钟';

  @override
  String get stAudioMiniLyricsTitle => '底部迷你播放条显示实时歌词';

  @override
  String get stAudioMiniLyricsSubtitle =>
      '检测到同名 .lrc 或内嵌同步歌词时，在底部播放条副标题滚动展示当前句';

  @override
  String get stOnlineJsSandboxTitle => '启用沙箱 JS 规则引擎（QuickJS）';

  @override
  String get stOnlineJsSandboxSubtitle =>
      '在隔离且无本机文件/系统权限的 QuickJS 沙箱中执行 Legado @js: / <js> 与 AES/DES/3DES 解密规则（3 秒超时 / 32 MB 内存上限）';

  @override
  String get stOnlineJsAjaxTitle => '允许 JS 沙箱发起二次网络请求（java.ajax）';

  @override
  String get stOnlineJsAjaxSubtitle =>
      '仅允许公开 http/https 地址，自动拦截本机与内网 IP 防 SSRF，且限制单次规则最多 5 次子请求';

  @override
  String get stOnlineSystemProxyTitle => '未手动填写代理时自动跟随 Windows 系统代理';

  @override
  String get stOnlineSystemProxySubtitle =>
      'HTTP 代理留空时自动读取系统代理（在线规则源、TMDB 刮削、弹幕源与网络字幕共用，本机环回地址始终直连）';

  @override
  String get stProxyAutoFollowSuffix => '（留空将自动跟随 Windows 系统代理）';

  @override
  String get odNoExploreTitle => '暂无可发现源';

  @override
  String get odNoSearchTitle => '暂无可用搜索源';

  @override
  String get odNoExploreMessage => '当前筛选下没有配置 exploreUrl 的规则源，请输入关键词搜索';

  @override
  String get odNoSearchMessage => '请先添加并启用支持搜索的在线规则源';

  @override
  String odEnabledSourcesBadge(int count) {
    return '已启用 $count 个规则源';
  }

  @override
  String get odManageSourcesBtn => '管理在线源';

  @override
  String get odAllEnabledSourcesOption => '全部已启用源';

  @override
  String get odSearchPlaceholder => '输入关键词跨源搜索图书、漫画、视频或音频…';

  @override
  String get odSearchBtn => '搜索';

  @override
  String get odExploreBtn => '发现';

  @override
  String get odExploreResultsTitle => '发现浏览';

  @override
  String get odSearchResultsTitle => '搜索结果';

  @override
  String odPageResultSummary(int page, int count) {
    return '第 $page 页 · $count 条';
  }

  @override
  String get odPrevPage => '上一页';

  @override
  String get odNextPage => '下一页';

  @override
  String odPartialSourceError(String errors) {
    return '部分规则源请求失败：$errors';
  }

  @override
  String get odEmptyFirstSourceTitle => '添加你的第一个在线规则源';

  @override
  String get odEmptyFirstSourceSubtitle =>
      '支持自定义 JSON 规则（JSONPath / CSS / 正则）与 Legado 书源格式，覆盖图书、漫画、视频与音频在线阅读及流式播放。';

  @override
  String get odEmptyManageBtn => '导入 / 管理在线源';

  @override
  String get odEmptyNoMatches => '未搜索到匹配结果';

  @override
  String get odEmptyPrompt => '输入关键词搜索，或点击“发现”浏览在线源内容';

  @override
  String get odAllDisabledHint => '所有规则源当前已停用，请在“管理在线源”中启用至少一条规则';

  @override
  String odEnabledReadyHint(int count) {
    return '当前共有 $count 条已启用规则源待命';
  }

  @override
  String odDetailLoadFailed(String error) {
    return '加载详情与目录失败：$error';
  }

  @override
  String get odAudioPlayToastTitle => '开始播放在线音频';

  @override
  String odResumeRead(String title) {
    return '继续阅读 · $title';
  }

  @override
  String odResumeWatch(String title) {
    return '继续观看 · $title';
  }

  @override
  String odResumePlay(String title) {
    return '继续播放 · $title';
  }

  @override
  String get odActionStartRead => '开始阅读';

  @override
  String get odActionWatchNow => '立即观看';

  @override
  String get odActionPlayAll => '全部播放';

  @override
  String get odUnitBook => '章';

  @override
  String get odUnitComic => '话';

  @override
  String get odUnitVideo => '集';

  @override
  String get odUnitAudio => '轨';

  @override
  String get odRefreshToc => '刷新目录';

  @override
  String odTocHeaderCount(int count, String unit) {
    return '目录 · 共 $count $unit';
  }

  @override
  String get odFilterChaptersPlaceholder => '筛选章节…';

  @override
  String get odSortDesc => '倒序';

  @override
  String get odSortAsc => '正序';

  @override
  String get odTocEmptyRuleHint => '未解析到章节/剧集，请检查规则的 tocRule 配置';

  @override
  String get odTocEmptyFilterHint => '没有匹配的章节';

  @override
  String odBookChapterLoadFailed(String error) {
    return '章节加载失败：$error';
  }

  @override
  String get odBookDecreaseFont => '减小字号';

  @override
  String get odBookIncreaseFont => '增大字号';

  @override
  String get odBookSwitchTheme => '切换纸张配色';

  @override
  String get odBookReload => '重新加载';

  @override
  String get odBookEmptyContent => '本章正文为空，请检查规则的 contentRule.content 配置。';

  @override
  String get odBookPrevChapter => '上一章';

  @override
  String get odBookNextChapter => '下一章';

  @override
  String odBookTocTitle(int count) {
    return '目录 ($count)';
  }

  @override
  String odComicChapterLoadFailed(String error) {
    return '漫画章节加载失败：$error';
  }

  @override
  String odComicPageLoadFailed(int page) {
    return '第 $page 页图片加载失败';
  }

  @override
  String odComicPageLoading(int page) {
    return '正在加载第 $page 页…';
  }

  @override
  String odComicTotalPages(int count) {
    return '共 $count 页';
  }

  @override
  String get odComicSwitchSingle => '切换为单页模式';

  @override
  String get odComicSwitchWebtoon => '切换为条漫下拉模式';

  @override
  String get odComicEmptyImages => '本话未解析到图片链接，请检查 contentRule.images 规则';

  @override
  String get odComicPrevChapter => '上一话';

  @override
  String get odComicNextChapter => '下一话';

  @override
  String odComicPageProgress(int current, int total) {
    return '第 $current / $total 页';
  }

  @override
  String odComicTocTitle(int count) {
    return '章节目录 ($count)';
  }

  @override
  String get osmDefaultSampleQuery => '示例';

  @override
  String get osmBatchEnableDone => '批量启用完成';

  @override
  String get osmBatchDisableDone => '批量停用完成';

  @override
  String osmBatchEnableMsg(int count) {
    return '已启用 $count 条在线规则源';
  }

  @override
  String osmBatchDisableMsg(int count) {
    return '已停用 $count 条在线规则源';
  }

  @override
  String get osmBatchDeleteTitle => '批量删除在线规则源';

  @override
  String osmBatchDeleteBody(int count) {
    return '确定要删除选中的 $count 条在线规则源吗？此操作无法撤销。';
  }

  @override
  String osmConfirmDeleteCount(int count) {
    return '确认删除 ($count)';
  }

  @override
  String get osmBatchDeleteDone => '批量删除完成';

  @override
  String osmBatchDeleteMsg(int count) {
    return '已删除 $count 条在线规则源';
  }

  @override
  String get osmErrJsonEmpty => '规则 JSON 不能为空';

  @override
  String get osmErrSingleObject => '单条编辑需为 JSON 对象（批量导入请点击上方“粘贴 JSON”）';

  @override
  String get osmErrMissingBaseUrl => '缺少 baseUrl（或 Legado 的 bookSourceUrl）';

  @override
  String osmErrJsonSyntax(String error) {
    return 'JSON 语法错误：$error';
  }

  @override
  String get osmSavedTitle => '在线源已保存';

  @override
  String osmSavedMsg(String name) {
    return '「$name」已写入本地规则库';
  }

  @override
  String osmSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String get osmPasteTitle => '粘贴导入 JSON 规则';

  @override
  String get osmPasteSubtitle =>
      '支持 MediaNook 标准 JSON 或 Legado/阅读 书源 JSON（单条或数组）';

  @override
  String get osmPastePlaceholder => '在此粘贴 JSON 对象或规则数组 [...] ...';

  @override
  String get osmImportRulesBtn => '导入规则';

  @override
  String get osmErrNoValidBaseUrl => '未解析到包含有效 baseUrl 的规则项';

  @override
  String get osmImportDoneTitle => '导入完成';

  @override
  String osmImportDoneMsg(int count) {
    return '已成功导入/更新 $count 条在线规则源';
  }

  @override
  String osmJsonParseFailed(String error) {
    return 'JSON 解析失败：$error';
  }

  @override
  String get osmImportFailedTitle => '导入失败';

  @override
  String get osmFileNoValidSources => '文件中未发现有效的在线规则源';

  @override
  String get osmFileImportOkTitle => '文件导入成功';

  @override
  String osmFileImportOkMsg(String fileName, int count) {
    return '已从 $fileName 导入/更新 $count 条规则源';
  }

  @override
  String get osmFileImportFailedTitle => '文件导入失败';

  @override
  String get osmUrlTitle => '从网络 URL 导入规则包';

  @override
  String get osmUrlSubtitle => '输入公开的规则 JSON 地址，自动拉取并合并去重';

  @override
  String get osmFetchAndImportBtn => '拉取并导入';

  @override
  String get osmErrInvalidUrl => '请输入有效的 URL';

  @override
  String get osmErrUrlNoValidList => '该地址未返回有效的规则列表';

  @override
  String get osmUrlImportDoneTitle => '网络导入完成';

  @override
  String osmUrlImportDoneMsg(int count) {
    return '已导入/更新 $count 条在线规则源';
  }

  @override
  String osmUrlFetchFailed(String error) {
    return '拉取失败：$error';
  }

  @override
  String get osmExportEmptyTitle => '无可导出规则';

  @override
  String get osmExportEmptyMsg => '当前筛选下没有可导出的在线规则源';

  @override
  String get osmExportCopiedTitle => '已复制规则 JSON';

  @override
  String osmExportCopiedMsg(int count) {
    return '已将 $count 条规则复制到剪贴板（敏感请求头已脱敏）';
  }

  @override
  String get osmDialogTitle => '在线规则源管理';

  @override
  String get osmDialogSubtitle => '支持图书、漫画、视频、音频的自定义 JSON 规则与 Legado 兼容书源导入';

  @override
  String get osmPasteJsonBtn => '粘贴 JSON';

  @override
  String get osmImportFileBtn => '导入文件';

  @override
  String get osmImportUrlBtn => '从 URL 导入';

  @override
  String get osmExportCopyBtn => '导出复制';

  @override
  String get osmNewTemplateBtn => '新建模板';

  @override
  String get osmBatchFinishBtn => '完成批量';

  @override
  String get osmBatchManageBtn => '批量管理';

  @override
  String osmBatchSelectedCount(int selected, int total) {
    return '已选 $selected / $total 条';
  }

  @override
  String get osmDeselectAll => '取消全选';

  @override
  String osmSelectAllVisible(int count) {
    return '全选当前 ($count)';
  }

  @override
  String get osmInvertSelection => '反选';

  @override
  String get osmBatchEnableBtn => '批量启用';

  @override
  String get osmBatchDisableBtn => '批量停用';

  @override
  String osmDeleteSelectedBtn(int count) {
    return '删除所选 ($count)';
  }

  @override
  String get osmEmptyTitle => '暂无在线规则源';

  @override
  String get osmEmptySubtitle => '点击上方“粘贴 JSON”或“新建模板”开始配置';

  @override
  String get osmEditorNewTitle => '新建规则（JSON）';

  @override
  String get osmEditorTitle => '规则 JSON 编辑器';

  @override
  String osmTemplateSuffix(String type) {
    return '$type模板';
  }

  @override
  String get osmEditorPlaceholder =>
      '选择左侧规则源，或点击右上角“图书/漫画/视频/音频模板”开始编写 JSON 规则…';

  @override
  String get osmTestQueryPlaceholder => '测试关键词（留空则测 exploreUrl）';

  @override
  String get osmTestRuleBtn => '测试规则';

  @override
  String get osmSaveRuleBtn => '保存规则';

  @override
  String osmTestFirstHit(String title) {
    return '首条命中：$title';
  }

  @override
  String osmTestFirstChapter(String title) {
    return ' · 首章：$title';
  }

  @override
  String osmTestPreview(String preview) {
    return '提取预览：$preview';
  }

  @override
  String osmJsTooltipAndroidOnly(String fields) {
    return '此规则调用了仅限安卓原生的 JVM/系统接口，桌面端沙箱暂不支持（字段：$fields）';
  }

  @override
  String osmJsTooltipSandboxEnabled(String fields) {
    return '此规则含 JS 脚本（字段：$fields），将通过隔离 QuickJS 安全沙箱执行';
  }

  @override
  String osmJsTooltipSandboxDisabled(String fields) {
    return '此规则含 JS 脚本（字段：$fields），当前已在设置中关闭 QuickJS 沙箱，开启后即可运行';
  }

  @override
  String get osmDeleteSourceTooltip => '删除规则源';

  @override
  String vpOsdResumed(String time) {
    return '已从 $time 恢复播放';
  }

  @override
  String vpErrOnlineStreamResolve(String error) {
    return '在线流地址解析失败：$error';
  }

  @override
  String get vpErrOnlineStreamEmpty => '未提取到可播放的视频流地址';

  @override
  String get vpOnlineSubtitleLabel => '在线字幕';

  @override
  String get vpOnlineDanmakuSourceLabel => '在线源弹幕';

  @override
  String vpOsdOnlineDanmakuLoaded(int count) {
    return '已加载 $count 条在线弹幕';
  }

  @override
  String vpOsdLocalDanmakuLoaded(int count) {
    return '已自动加载本地弹幕（$count 条）';
  }

  @override
  String vpOsdAutoDanmakuLoaded(int count) {
    return '已自动匹配 $count 条弹幕';
  }

  @override
  String get vpOsdAutoNextEpisode => '即将自动播放下一集…';

  @override
  String vpOsdSpeed(String speed) {
    return '倍速 $speed';
  }

  @override
  String vpOsdUnmuted(int percent) {
    return '取消静音 ($percent%)';
  }

  @override
  String get vpOsdMuted => '已静音';

  @override
  String get vpOsdSubReadFailed => '无法读取字幕文件';

  @override
  String vpOsdSubLoaded(String name) {
    return '已加载字幕：$name';
  }

  @override
  String get vpOsdSubEmpty => '字幕文件为空或无法解码';

  @override
  String vpOsdLocalSubLoaded(String name) {
    return '已加载本地字幕：$name';
  }

  @override
  String get vpOsdSubSavedAndLoaded => '字幕已保存并加载';

  @override
  String vpOsdOnlineSubLoaded(String name) {
    return '已加载网络字幕：$name';
  }

  @override
  String vpOsdDanmakuLoaded(int count) {
    return '已加载 $count 条弹幕';
  }

  @override
  String get vpOsdOnlineExternalUnsupported => '在线流媒体暂仅支持内置播放器播放';

  @override
  String vpOsdVolume(int percent) {
    return '音量 $percent%';
  }

  @override
  String get vpOsdDanmakuOn => '弹幕已开启';

  @override
  String get vpOsdDanmakuOff => '弹幕已关闭';

  @override
  String get vpBack => '返回';

  @override
  String get vpExternalPlay => '外部播放';

  @override
  String get vpAspectFill => '铺满';

  @override
  String get vpAspectStretch => '拉伸';

  @override
  String get vpAspectAuto => '原始比例';

  @override
  String get vpPauseTooltip => '暂停 (Space)';

  @override
  String get vpPlayTooltip => '播放 (Space)';

  @override
  String get vpPrevEpisode => '上一集';

  @override
  String get vpNextEpisode => '下一集';

  @override
  String get vpSeekBack10 => '快退 10 秒';

  @override
  String get vpSeekForward10 => '快进 10 秒';

  @override
  String get vpDanmakuLabel => '弹幕';

  @override
  String vpDanmakuLabelCount(int count) {
    return '弹幕 ($count)';
  }

  @override
  String get vpSubtitlesLabel => '字幕';

  @override
  String vpEpisodesLabelCount(int current, int total) {
    return '选集 ($current/$total)';
  }

  @override
  String get vpSettingsLabel => '设置';

  @override
  String get vpQuickSpeed => '播放速度';

  @override
  String get vpNormalSpeed => '正常';

  @override
  String get vpUnmute => '取消静音 (M)';

  @override
  String get vpHideComments => '关闭弹幕 (D)';

  @override
  String get vpShowComments => '开启弹幕 (D)';

  @override
  String get vpEpisodePicker => '选集';

  @override
  String get vpMuteTooltip => '静音 (M)';

  @override
  String get vpExitFullscreenTooltip => '退出全屏 (F)';

  @override
  String get vpFullscreenTooltip => '全屏 (F)';

  @override
  String get vpDrawerSettingsTitle => '播放设置';

  @override
  String get vpDrawerSettingsSubtitle => '连播、画面比例、音轨与快捷键';

  @override
  String get vpDrawerDanmakuTitle => '弹幕设置与弹幕源';

  @override
  String get vpDrawerDanmakuTabTip => '弹幕设置';

  @override
  String vpDrawerDanmakuOnlineCount(int count) {
    return '已启用 $count 个在线源';
  }

  @override
  String vpDrawerDanmakuLoadedCount(int count) {
    return '已加载 $count 条弹幕';
  }

  @override
  String get vpDrawerSubtitlesTitle => '字幕与音轨';

  @override
  String get vpDrawerSubtitlesSubtitleDefault => '外挂 / 网络字幕与样式';

  @override
  String vpDrawerSubtitlesTracksSummary(int embedded, int local) {
    return '内嵌 $embedded 轨 · 本地 $local 轨';
  }

  @override
  String get vpDrawerSpeedTitle => '自定义倍速';

  @override
  String vpDrawerSpeedSubtitle(String speed) {
    return '当前 $speed · 支持 0.25x – 4.0x';
  }

  @override
  String vpDrawerEpisodesTitle(int count) {
    return '剧集列表 ($count)';
  }

  @override
  String get vpDrawerEpisodesTabTip => '剧集列表';

  @override
  String vpDrawerEpisodesSubtitle(int current, int total) {
    return '正在播放第 $current / $total 集';
  }

  @override
  String get vpSecBehavior => '播放行为';

  @override
  String get vpAutoNextTitle => '剧集播完自动连播下一集';

  @override
  String get vpAutoNextSubtitle => '多集剧集或番剧播至片尾时自动切换至下一集';

  @override
  String get vpAutoNextShortTitle => '播完自动连播下一集';

  @override
  String get vpOsdAutoNextOn => '已开启自动连播下一集';

  @override
  String get vpOsdAutoNextOff => '已关闭自动连播下一集';

  @override
  String get vpRememberProgressTitle => '记住播放进度与断点续播';

  @override
  String get vpRememberProgressSubtitle => '自动保存当前时间与集数，下次打开无缝续播';

  @override
  String get vpOsdRememberOn => '已开启进度记忆';

  @override
  String get vpOsdRememberOff => '已关闭进度记忆';

  @override
  String get vpSecAspect => '画面比例';

  @override
  String vpOsdAspectChanged(String mode) {
    return '画面比例：$mode';
  }

  @override
  String get vpSecAudioTracks => '音频轨道';

  @override
  String get vpAudioDefaultTrack => '当前使用默认音轨（自动选择）';

  @override
  String vpAudioTrackNumber(String id) {
    return '音轨 #$id';
  }

  @override
  String vpOsdAudioSwitched(String name) {
    return '已切换音轨：$name';
  }

  @override
  String get vpSecQuickTools => '快捷操作与快捷键';

  @override
  String vpSpeedBtnLabel(String speed) {
    return '倍速 $speed';
  }

  @override
  String get vpOpenExternalBtn => '外部播放器打开';

  @override
  String get vpShortcutPlayPause => '播放/暂停';

  @override
  String get vpShortcutSeek => '快退/快进';

  @override
  String get vpShortcutVolume => '音量';

  @override
  String get vpShortcutDanmaku => '开关弹幕';

  @override
  String get vpShortcutFullscreen => '全屏';

  @override
  String get vpShortcutSpeed => '重置/调速';

  @override
  String get vpSecCurrentSpeed => '当前倍速';

  @override
  String get vpSpeedPresetsHint => '快捷预设（点击切换，× 删除自定义项）';

  @override
  String get vpSecCustomSpeed => '自定义数值（0.25 ~ 4.0）';

  @override
  String get vpCustomSpeedPlaceholder => '例如 1.35 或 2.25';

  @override
  String get vpApply => '应用';

  @override
  String get vpInvalidSpeedRange => '请输入 0.25 ~ 4.0 之间的数字';

  @override
  String get vpSavePresetBtn => '+ 存预设';

  @override
  String vpSetDefaultSpeedBtn(String speed) {
    return '设为默认播放倍速 ($speed)';
  }

  @override
  String get vpSecDanmakuToggle => '弹幕开关与来源';

  @override
  String get vpEnableDanmakuTitle => '启用弹幕层 (D)';

  @override
  String vpDanmakuEmptyStatus(int count) {
    return '当前未加载弹幕 · 已配置 $count 个在线源';
  }

  @override
  String vpDanmakuLoadedStatus(int count, String source) {
    return '已加载 $count 条 · 来源：$source';
  }

  @override
  String get vpUnknownSource => '未知';

  @override
  String get vpMatchLoadDanmakuBtn => '匹配/加载弹幕';

  @override
  String get vpSecAppearance => '显示外观';

  @override
  String get vpDanmakuOffset => '时间轴偏移';

  @override
  String get vpDanmakuOpacity => '不透明度';

  @override
  String get vpDanmakuFontSize => '弹幕字号';

  @override
  String get vpDanmakuArea => '显示区域';

  @override
  String get vpDanmakuScrollSpeed => '滚动时长（越小越快）';

  @override
  String get vpSecFilters => '过滤与屏蔽';

  @override
  String get vpBlockTop => '屏蔽顶部';

  @override
  String get vpBlockBottom => '屏蔽底部';

  @override
  String get vpBlockKeywordPlaceholder => '输入屏蔽词后回车...';

  @override
  String get vpSecSubLoadSwitch => '加载与切换字幕';

  @override
  String get vpLoadLocalSubBtn => '加载本地字幕...';

  @override
  String get vpSearchOnlineSubBtn => '查找网络字幕';

  @override
  String get vpDisableSubBtn => '关闭字幕';

  @override
  String get vpOsdSubDisabled => '已关闭字幕';

  @override
  String vpActiveExternalSub(String name) {
    return '当前外挂字幕：$name';
  }

  @override
  String get vpSecLocalAndEmbeddedSubs => '本地同目录与内嵌字幕';

  @override
  String get vpLocalSameDirSubs => '本地同目录字幕';

  @override
  String get vpLocalNoSubsFound => '同目录未检测到 .srt / .ass / .vtt 字幕文件';

  @override
  String get vpEmbeddedSubs => '视频内嵌字幕轨';

  @override
  String get vpEmbeddedNoSubs => '当前视频无内嵌字幕轨';

  @override
  String vpSubTrackNumber(String id) {
    return '字幕轨 #$id';
  }

  @override
  String get vpSecSubStyle => '字幕样式';

  @override
  String get vpSubOriginal => '原始样式';

  @override
  String get vpSubScaled => '原样缩放';

  @override
  String get vpSubCustom => '自定义';

  @override
  String get vpSubOriginalHint => '保留 ASS / SSA 的字体、颜色、位置和特效。普通文本字幕沿用自定义设置。';

  @override
  String get vpSubScaledHint => '保留原有样式并调整字幕大小。定位特效可能受缩放影响。';

  @override
  String get vpSubCustomHint => '统一文字字幕的样式和位置，忽略原有排版与特效。图片字幕保留原貌。';

  @override
  String get vpSubScale => '整体缩放';

  @override
  String get vpSubOutline => '黑色描边';

  @override
  String get vpSubColor => '文字颜色';

  @override
  String get vpSubWhite => '白色';

  @override
  String get vpSubGold => '金黄';

  @override
  String get vpSubMint => '薄荷绿';

  @override
  String get vpSubSky => '天蓝';

  @override
  String get vpSubRose => '粉色';

  @override
  String get vpSubFontYaHei => '微软雅黑';

  @override
  String get vpSubFontSong => '宋体';

  @override
  String get vpSubFontHei => '黑体';

  @override
  String get vpSubFontKai => '楷体';

  @override
  String get vpSubFontSize => '字幕字号';

  @override
  String get vpSubBottomMargin => '字幕底部边距';

  @override
  String get vpSecAutoPlay => '连播设置';

  @override
  String get vpDlgCustomDanmakuDefaultName => '自定义弹幕源';

  @override
  String get vpDlgAddDanmakuTitle => '添加自定义弹幕源';

  @override
  String get vpDlgEditDanmakuTitle => '编辑弹幕源';

  @override
  String get vpDlgDanmakuEditorSubtitle =>
      '兼容弹弹play v2 接口、自定义 JSON/XML API 或直链模板';

  @override
  String get vpDlgProtocolType => '协议类型';

  @override
  String get vpDlgProtoDandan => '弹弹play 协议';

  @override
  String get vpDlgProtoDandanShort => '弹弹play';

  @override
  String get vpDlgProtoGeneric => '通用 JSON/XML';

  @override
  String get vpDlgProtoGenericShort => '自定义 API';

  @override
  String get vpDlgProtoDirect => '直链模板';

  @override
  String get vpDlgDanmakuName => '弹幕源名称';

  @override
  String get vpDlgDanmakuNamePlaceholder => '例如：自建弹幕服务';

  @override
  String get vpDlgDanmakuUrl => '服务器地址 / 模板 URL';

  @override
  String get vpDlgSearchPathOpt => '搜索路径（选填）';

  @override
  String get vpDlgCommentPathOpt => '弹幕路径（选填）';

  @override
  String get vpDlgCustomHeadersOpt => '自定义请求头（选填，导出备份时会自动脱敏）';

  @override
  String get vpDlgHeaderNamePlaceholder => 'Header 名（如 Authorization）';

  @override
  String get vpDlgHeaderValuePlaceholder => 'Header 值';

  @override
  String get vpDlgDanmakuManagerSubtitle =>
      '添加弹弹play 兼容接口或自定义弹幕服务器，支持多源匹配与开关切换';

  @override
  String get vpDlgNoDanmakuSourcesTitle => '尚未添加在线弹幕源';

  @override
  String get vpDlgNoDanmakuSourcesHint =>
      '点击下方「添加弹幕源」填入服务器地址，也可随时在播放器内直接加载本地 .xml / .ass 弹幕文件。';

  @override
  String get vpDlgAddDanmakuBtn => '添加弹幕源';

  @override
  String get vpDlgErrNoEnabledDanmaku => '尚未启用在线弹幕源，请先点击「管理弹幕源」添加。';

  @override
  String vpDlgErrFetchDanmaku(String error) {
    return '拉取弹幕失败：$error';
  }

  @override
  String vpDlgErrParseLocalDanmaku(String error) {
    return '解析本地弹幕失败：$error';
  }

  @override
  String vpDlgErrDirectDanmaku(String error) {
    return '加载直链弹幕失败：$error';
  }

  @override
  String get vpDlgDanmakuPickerTitle => '匹配与加载弹幕';

  @override
  String vpDlgDanmakuPickerSubEnabled(int count) {
    return '已启用 $count 个在线弹幕源，同时支持本地 XML/ASS/JSON 与直链加载';
  }

  @override
  String get vpDlgDanmakuPickerSubNone =>
      '支持本地 .xml/.ass 弹幕、直链 URL，或添加自定义在线弹幕源';

  @override
  String get vpDlgLoadLocalDanmakuBtn => '加载本地弹幕...';

  @override
  String vpDlgManageDanmakuCountBtn(int count) {
    return '管理弹幕源 ($count)';
  }

  @override
  String get vpDlgAutoMatchFileBtn => '按文件自动匹配';

  @override
  String get vpDlgDanmakuSearchPlaceholder => '输入番剧/影片关键词搜索在线弹幕...';

  @override
  String get vpDlgSearchDanmakuBtn => '搜索弹幕';

  @override
  String get vpDlgDirectUrlPlaceholder => '或粘贴弹幕直链 URL（XML / JSON / ASS）...';

  @override
  String get vpDlgLoadDirectBtn => '加载直链';

  @override
  String get vpDlgParsingDanmaku => '正在解析弹幕数据...';

  @override
  String get vpDlgSearchingDanmaku => '正在匹配与搜索在线弹幕...';

  @override
  String get vpDlgTestDanmakuBtn => '测试';

  @override
  String vpDlgTestDanmakuOk(String seconds, int count) {
    return '连接正常（${seconds}s · 返回 $count 条候选）';
  }

  @override
  String vpDlgTestDanmakuFail(String error) {
    return '连接失败：$error';
  }

  @override
  String get vpDlgDanmakuEmptyNoSource =>
      '尚未添加在线弹幕源，可点击上方「管理弹幕源」添加，或直接加载本地/直链弹幕。';

  @override
  String get vpDlgDanmakuEmptyNoMatch => '暂无匹配结果，可尝试简化片名后点击「搜索弹幕」。';

  @override
  String get vpDlgLoadBtn => '加载';

  @override
  String get vpDlgSubErrNoConfig =>
      '请先填写 OpenSubtitles API Key 或自定义字幕搜索 API 地址。';

  @override
  String get vpDlgSubErrEmptyContent => '未能下载到有效字幕内容';

  @override
  String vpDlgSubErrDownload(String error) {
    return '下载字幕失败：$error';
  }

  @override
  String get vpDlgSubSearchSubtitle =>
      '支持 OpenSubtitles REST API v1 与自定义字幕搜索源，保存时绝不覆盖原文件';

  @override
  String get vpDlgSubQueryPlaceholder => '输入影片名或剧集名（如 SeriesName S01E01）...';

  @override
  String get vpDlgLangZhCn => '简体中文';

  @override
  String get vpDlgLangZhTw => '繁体中文';

  @override
  String get vpDlgLangJa => '日本語';

  @override
  String get vpDlgLangAll => '全部语言';

  @override
  String get vpDlgSubConfigTooltip => '配置字幕源 / API Key';

  @override
  String get vpDlgOpenSubKeyLabel =>
      'OpenSubtitles API Key（选填，本机经 DPAPI 加密存储且不随备份外传）';

  @override
  String get vpDlgOpenSubKeyPlaceholder => '粘贴 OpenSubtitles.com API Key...';

  @override
  String vpDlgCustomSubApiLabel(Object lang, Object query) {
    return '自定义字幕搜索 API 地址（选填，支持 $query 与 $lang 占位符）';
  }

  @override
  String get vpDlgSaveConfigAndSearch => '保存配置并搜索';

  @override
  String get vpDlgDownloadingSub => '正在下载并解码字幕...';

  @override
  String get vpDlgSubIdleHint => '输入关键词并点击「搜索」获取网络字幕候选';

  @override
  String vpDlgSubDownloadsCount(int count) {
    return ' · $count 次下载';
  }

  @override
  String get vpDlgSaveAndLoadBtn => '保存并加载';

  @override
  String get retry => '重试';

  @override
  String get edit => '编辑';

  @override
  String get done => '完成';

  @override
  String get odNextChapterPreloaded => '下一章已预加载';

  @override
  String get odChapterCachedTag => '已缓存';

  @override
  String get sidebarCollectionsCollapse => '收起合集';

  @override
  String get sidebarCollectionsExpand => '展开合集';

  @override
  String get sidebarCollectionDragHint => '拖动调整顺序';

  @override
  String get sidebarCollectionMoveUp => '上移';

  @override
  String get sidebarCollectionMoveDown => '下移';

  @override
  String get sidebarCollectionMoveTop => '置顶';

  @override
  String get osmValidateSourcesBtn => '检验源';

  @override
  String get osmStopValidateBtn => '停止检验';

  @override
  String osmValidateProgress(int completed, int total, int valid, int invalid) {
    return '正在快速检验 $completed / $total（列表通过 $valid · 失效 $invalid）…';
  }

  @override
  String osmValidateSummary(int valid, int invalid) {
    return '快速检验完成：列表通过 $valid · 失效 $invalid（视频可播性请用「抽检播放」）';
  }

  @override
  String osmValidateAllHealthy(int count) {
    return '全部 $count 个规则源列表/搜索快速检验通过';
  }

  @override
  String get osmValidateStatusValid => '正常';

  @override
  String get osmValidateStatusInvalid => '失效';

  @override
  String osmValidateValidTooltip(int hits, int ms) {
    return '检验通过：命中 $hits 条结果（耗时 $ms ms）';
  }

  @override
  String get osmValidateErrUnconfigured => '未配置 searchUrl 或 exploreUrl';

  @override
  String osmValidateErrAndroidOnly(String fields) {
    return '依赖仅限安卓原生接口（$fields）';
  }

  @override
  String get osmValidateErrJsDisabled => '需要 QuickJS 沙箱（当前已在设置中关闭）';

  @override
  String get osmValidateErrTimeout => '请求超时';

  @override
  String get osmValidateErrNoResults => '发现与搜索均未返回有效结果';

  @override
  String osmValidatePrevErrorTooltip(String error) {
    return '上次记录异常：$error';
  }

  @override
  String osmRemoveInvalidBtn(int count) {
    return '一键移除失效源 ($count)';
  }

  @override
  String get osmDisableInvalidBtn => '仅停用失效源';

  @override
  String get osmRemoveInvalidTitle => '移除失效规则源';

  @override
  String osmRemoveInvalidBody(int count) {
    return '以下 $count 个规则源未能通过可用性检验，确认一键移除？移除后可在需要时重新导入。';
  }

  @override
  String osmConfirmRemoveInvalidBtn(int count) {
    return '确认移除 $count 个失效源';
  }

  @override
  String get osmRemoveInvalidDoneTitle => '已移除失效源';

  @override
  String osmRemoveInvalidDoneMsg(int count) {
    return '已清理 $count 个失效规则源';
  }

  @override
  String get osmDisableInvalidDoneTitle => '已停用失效源';

  @override
  String osmDisableInvalidDoneMsg(int count) {
    return '已停用 $count 个失效规则源';
  }

  @override
  String get osmValidateClearTooltip => '收起检验结果';

  @override
  String get osmConnectServerBtn => '连接服务/播客';

  @override
  String get osmConnectServerTitle => '连接自建服务或播客 RSS';

  @override
  String get osmConnectServerSubtitle =>
      '支持 Jellyfin、Emby、Navidrome / Subsonic、Calibre (OPDS) 自建媒体库与标准 Podcast RSS 订阅，凭据本机 DPAPI 加密存储且不随备份外传';

  @override
  String get osmServerTypeJellyfin => 'Jellyfin';

  @override
  String get osmServerTypeEmby => 'Emby';

  @override
  String get osmServerTypeSubsonic => 'Navidrome / Subsonic';

  @override
  String get osmServerTypeOpds => 'Calibre OPDS';

  @override
  String get osmServerTypePodcast => '播客 RSS';

  @override
  String get osmServerNameLabel => '显示名称（选填）';

  @override
  String get osmServerUrlLabel => '服务地址 / Feed URL';

  @override
  String get osmServerApiKeyLabel => 'API Key / 访问令牌（选填）';

  @override
  String get osmServerUserIdLabel => '用户 ID（选填，留空自动识别）';

  @override
  String get osmServerUsernameLabel => '用户名（选填）';

  @override
  String get osmServerPasswordLabel => '密码（选填）';

  @override
  String get osmServerMediaTypeLabel => '媒体分类';

  @override
  String get osmServerConnectSaveBtn => '连接并保存';

  @override
  String get osmServerSavedTitle => '已添加服务源';

  @override
  String osmServerSavedMsg(String name) {
    return '「$name」已保存并启用';
  }

  @override
  String osmImportSkippedMsg(int count, int skipped) {
    return '成功导入 $count 个源，已自动跳过 $skipped 个仅限安卓端的爬虫项';
  }

  @override
  String get osmMultiFormatHint =>
      '支持 MediaNook/Legado/异次元 JSON、Venera / MusicFree / 落雪(LX) .js、TVBox 配置、OPML 及 RSS/OPDS';

  @override
  String get osmImportMenuBtn => '导入';

  @override
  String get osmImportMenuPasteDesc =>
      '粘贴 JSON / TVBox / DRPY / 直播 .m3u / Venera / MusicFree / 落雪 .js';

  @override
  String get osmImportMenuFileDesc =>
      '选择本地 .json / .js / .m3u / .txt / .opml / .xml 文件';

  @override
  String get osmImportMenuUrlDesc =>
      '从 TVBox 远程配置（含加密/图片壳）、直播源、Venera 或 MusicFree 链接拉取';

  @override
  String get osmImportMenuServerDesc =>
      '配置 Jellyfin、Emby、Navidrome/Subsonic、OPDS 或播客';

  @override
  String get osmSelectiveImportTitle => '选择要导入的规则源';

  @override
  String osmSelectiveImportSubtitle(int total) {
    return '已解析 $total 个规则源，请勾选需要导入的条目';
  }

  @override
  String osmSelectiveImportSubtitleSkipped(int total, int skipped) {
    return '已解析 $total 个规则源（已跳过 $skipped 个仅限安卓端爬虫），请勾选需要导入的条目';
  }

  @override
  String get osmSelectiveImportSearchPlaceholder => '按名称、域名或分组筛选...';

  @override
  String osmSelectiveImportCount(int selected, int total) {
    return '已选 $selected / $total';
  }

  @override
  String osmSelectiveImportFilteredCount(int shown, int selected, int total) {
    return '筛选 $shown 项 · 已选 $selected / $total';
  }

  @override
  String get osmSelectiveImportSelectAll => '全选';

  @override
  String get osmSelectiveImportClearAll => '全不选';

  @override
  String get osmSelectiveImportInvert => '反选';

  @override
  String get osmSelectiveImportOnlyNew => '仅选新增';

  @override
  String get osmSelectiveImportExistingBadge => '已存在';

  @override
  String osmSelectiveImportConfirmBtn(int count) {
    return '导入选中 ($count)';
  }

  @override
  String get osmSelectiveImportNoMatch => '当前筛选条件下没有匹配的规则源';

  @override
  String get stOnlineAudioQualityTitle => '在线音频偏好音质';

  @override
  String get stOnlineAudioQualitySubtitle => '播放在线音频时优先尝试的音质档位，目标源不支持时自动平滑降级';

  @override
  String get stAudioQualityAuto => '自动（最高可用）';

  @override
  String get stAudioQualityFlac24 => '无损母带 (FLAC 24bit)';

  @override
  String get stAudioQualityFlac => '无损 (FLAC)';

  @override
  String get stAudioQuality320k => '高品质 (320k)';

  @override
  String get stAudioQuality128k => '标准 (128k)';

  @override
  String get stOnlineLxResolverTitle => '启用落雪（LX Music）换源与无损解析';

  @override
  String get stOnlineLxResolverSubtitle =>
      '播放在线音频遇到受限/解析失败或选择无损音质时，自动调用已启用的落雪 .js 自定义源解析直链';

  @override
  String get osmSearchSourcesPlaceholder => '搜索源名称、域名或引擎…';

  @override
  String get osmSearchNoMatchTitle => '没有匹配的规则源';

  @override
  String get osmSearchNoMatchSubtitle => '尝试更换关键词或清除筛选条件';

  @override
  String get odSearchSourceDropdownPlaceholder => '搜索已启用源…';

  @override
  String get odDropdownNoMatch => '没有匹配的选项';

  @override
  String odLxResolverReadyPill(int count) {
    return 'LX 解析源 ($count)';
  }

  @override
  String get odLxResolverReadyTooltip =>
      '落雪（LX Music）自定义源仅负责音频直链解析与无损换源，不提供搜索接口。请配合 MusicFree / 自建服 / 规则音频源搜索音乐，播放时将自动联动落雪源解析。';

  @override
  String get odNoSearchLxOnlyMessage =>
      '当前仅启用了落雪（LX Music）解析源，它不包含搜索接口；请同时启用至少一个 MusicFree 或其他支持搜索的音频源，搜索并播放时会自动联动落雪源解析';

  @override
  String audioQualityTooltip(String details) {
    return '音质规格：$details';
  }

  @override
  String audioBufferedLabel(int percent) {
    return '已缓冲 $percent%';
  }

  @override
  String odMultiSourceBadge(int count) {
    return '$count 个源';
  }

  @override
  String odAggregatedPageResultSummary(
    int page,
    int workCount,
    int sourceHits,
  ) {
    return '第 $page 页 · $workCount 部作品（聚合 $sourceHits 条来源）';
  }

  @override
  String get odSwitchSourceBtn => '换源';

  @override
  String odSwitchSourceCountBtn(int count) {
    return '换源 ($count)';
  }

  @override
  String odAvailableSourcesTitle(int count) {
    return '可用来源 ($count)';
  }

  @override
  String get odSwitchSourceModalTitle => '切换来源';

  @override
  String odSwitchSourceModalSubtitle(String title) {
    return '为《$title》选择或搜索其他可用源';
  }

  @override
  String get odSwitchSourceSearchMoreBtn => '搜索更多源';

  @override
  String get odSwitchSourceSearchingMore => '正在并发搜索其他启用源…';

  @override
  String get odSwitchSourceCurrentBadge => '当前源';

  @override
  String odSwitchSourceSwitchedToast(String sourceName) {
    return '已切换至「$sourceName」';
  }

  @override
  String get odSwitchSourceNoMoreFound => '其他启用源中暂未找到同名作品';

  @override
  String get odSwitchSourceTryAnotherBtn => '切换其他源';

  @override
  String get vpSwitchSourceBtn => '换源';

  @override
  String vpSwitchSourceCountBtn(int count) {
    return '换源 ($count)';
  }

  @override
  String get vpDrawerSourcesTitle => '切换视频源';

  @override
  String vpDrawerSourcesSubtitle(int count) {
    return '共 $count 个可用来源';
  }

  @override
  String vpCurrentResolutionLabel(String resolution) {
    return '当前画面：$resolution';
  }

  @override
  String vpOsdSwitchedSource(String sourceName, String episodeTitle) {
    return '已切换至「$sourceName」· $episodeTitle';
  }

  @override
  String vpOsdSwitchSourceFailed(String error) {
    return '换源失败：$error';
  }

  @override
  String vpDanmakuHeatmapTooltip(String time, int count) {
    return '$time · $count 条弹幕';
  }

  @override
  String get vpDanmakuHeatmapToggleTitle => '进度条弹幕热力图';

  @override
  String get vpDanmakuHeatmapToggleSubtitle => '在进度条上方以曲线展示全片弹幕密度分布';

  @override
  String get qualityTagBlueRay => '蓝光';

  @override
  String get qualityTagHd => '高清';

  @override
  String get qualityTagSd => '标清';

  @override
  String get qualityTagCam => '枪版';

  @override
  String get qualityTagLossless => '无损';

  @override
  String get qualityTagLive => '直播';

  @override
  String get osmBrowseOnlyBadge => '仅浏览';

  @override
  String get osmBrowseOnlyTooltip =>
      '该源配置为仅浏览（searchable: false），不参与关键词搜索，仍可在「发现」页面浏览并播放';

  @override
  String get odNoSearchBrowseOnlyMessage =>
      '当前所选规则源均为「仅浏览」源（不支持关键词搜索），请点击「发现」浏览列表或切换其他源';

  @override
  String get osmValidateStatusExploreOk => '发现页可用';

  @override
  String get osmValidateStatusSearchOk => '搜索有结果';

  @override
  String get osmValidateStatusLxOk => 'LX 就绪';

  @override
  String osmValidateExploreOkTooltip(int hits, int ms) {
    return '发现页可用：命中 $hits 条（$ms ms）· 仅验证列表可达，视频拉流请用「抽检播放」';
  }

  @override
  String osmValidateSearchOkTooltip(int hits, int ms) {
    return '搜索有结果：命中 $hits 条（$ms ms）· 仅验证搜索列表，视频拉流请用「抽检播放」';
  }

  @override
  String osmValidateLxOkTooltip(int hits, int ms) {
    return '落雪解析就绪：支持 $hits 个平台（$ms ms）';
  }

  @override
  String get osmSpotCheckPlaybackBtn => '抽检播放';

  @override
  String get osmSpotCheckPlaybackTooltip =>
      '按播放器相同代理与请求头依次抽检：列表 → 详情目录 → 播放清单 → 首分片/前段字节（单条坏链不计入失效源）';

  @override
  String get osmSpotCheckStageList => '列表阶段';

  @override
  String get osmSpotCheckStageDetail => '详情目录阶段';

  @override
  String get osmSpotCheckStageResolve => '解析地址阶段';

  @override
  String get osmSpotCheckStageManifest => '播放清单阶段';

  @override
  String get osmSpotCheckStageSegment => '首分片阶段';

  @override
  String get osmSpotCheckStageDirect => '直链字节阶段';

  @override
  String osmSpotCheckOkSummary(String title, String route, String kb, int ms) {
    return '抽检可播：$title（$route · 已读 $kb KB · $ms ms）';
  }

  @override
  String get vpSwitchRouteBtn => '换线路';

  @override
  String vpSwitchRouteNextBtn(String routeName) {
    return '换线路（$routeName）';
  }

  @override
  String get vpSwitchSameWorkSourceBtn => '换同作品源';

  @override
  String get vpDrawerRoutesTitle => '当前源线路';

  @override
  String get vpDrawerOtherSourcesTitle => '同作品其他源';

  @override
  String vpOsdSwitchedRoute(String routeName) {
    return '已切换至线路「$routeName」';
  }

  @override
  String get odClearResultsBtn => '清除结果';

  @override
  String get odClearResultsTooltip => '清除当前搜索与发现结果并返回初始视图';

  @override
  String get readerAudioCollapseOrbTooltip => '收起为悬浮圆球（可拖拽 · 滚轮调音量）';

  @override
  String get readerAudioExpandTooltip => '展开迷你音频播放器（可拖拽 · 滚轮调音量）';

  @override
  String get readerAudioWheelVolumeHint => '滚轮调节音量';

  @override
  String get readerAudioNoLyrics => '暂无歌词';

  @override
  String readerAudioVolumeBadge(int percent) {
    return '音量 $percent%';
  }

  @override
  String get vpSecSubDelay => '字幕时间轴偏移';

  @override
  String get vpSubDelayReset => '重置';

  @override
  String vpOsdSubDelay(String seconds) {
    return '字幕偏移：$seconds 秒';
  }

  @override
  String get vpScreenshotBtn => '截图';

  @override
  String get vpOpenScreenshotFolderBtn => '打开截图目录';

  @override
  String vpOsdScreenshotSaved(String fileName) {
    return '截图已保存：$fileName';
  }

  @override
  String vpOsdScreenshotFailed(String error) {
    return '截图失败：$error';
  }

  @override
  String get vpOsdScreenshotUnavailable => '当前无可截取的视频画面';

  @override
  String get vpSecDecode => '视频解码';

  @override
  String get vpDecodeAuto => '自动硬解';

  @override
  String get vpDecodeAutoSafe => '安全硬解';

  @override
  String get vpDecodeSoftware => '纯软解 (CPU)';

  @override
  String get vpDecodeHint => '若出现绿屏、花屏或 10-bit 动画卡顿，可切至「安全硬解」或「纯软解」';

  @override
  String vpOsdDecodeSwitched(String mode) {
    return '解码模式已切换：$mode';
  }

  @override
  String get vpSecSkipIntroOutro => '跳过片头 / 片尾（按本作品记忆）';

  @override
  String get vpSkipIntroLabel => '跳过片头';

  @override
  String get vpSkipOutroLabel => '跳过片尾';

  @override
  String get vpSkipOff => '关闭';

  @override
  String get vpSkipSetHere => '设为当前时间';

  @override
  String get vpSkipClear => '清除';

  @override
  String vpOsdSkippedIntro(String time) {
    return '已自动跳过片头（$time）';
  }

  @override
  String get vpOsdSkippedOutro => '已跳过片尾，即将播放下一集';

  @override
  String vpOsdSkipUpdated(String intro, String outro) {
    return '已更新跳过设置：片头 $intro · 片尾 $outro';
  }

  @override
  String get vpShortcutScreenshot => '截图';

  @override
  String get vpShortcutSubDelay => '字幕偏移';

  @override
  String get readerExportNotesBtn => '导出';

  @override
  String get readerExportNotesTitle => '导出读书笔记与书签';

  @override
  String readerExportNotesSubtitle(int total, int highlights, int bookmarks) {
    return '共 $total 条记录（$highlights 条高亮 · $bookmarks 条书签），可直接导入 Obsidian、Notion 等笔记软件';
  }

  @override
  String get readerExportMarkdownBtn => '导出为 Markdown (.md)';

  @override
  String get readerExportJsonBtn => '导出为 JSON (.json)';

  @override
  String get readerCopyMarkdownBtn => '复制 Markdown 到剪贴板';

  @override
  String get readerExportSuccessTitle => '导出成功';

  @override
  String readerExportSuccessMsg(String path) {
    return '已保存至 $path';
  }

  @override
  String get readerExportCopiedTitle => '已复制 Markdown';

  @override
  String readerExportCopiedMsg(int count) {
    return '已将 $count 条读书笔记与书签复制到剪贴板';
  }

  @override
  String get readerExportFailedTitle => '导出失败';

  @override
  String get odOfflineCacheBtn => '离线缓存';

  @override
  String odOfflineCacheFailedCount(int count) {
    return '$count 项缓存失败';
  }

  @override
  String get odOfflineCacheShowFailures => '查看失败项';

  @override
  String get odOfflineCacheRetryFailed => '重试失败项';

  @override
  String odOfflineCachePartialResult(int done, int failed) {
    return '已缓存 $done 项，失败 $failed 项。';
  }

  @override
  String odOfflineCachedCount(int cached, int total) {
    return '已缓存 $cached/$total';
  }

  @override
  String get odOfflineCacheDialogTitle => '离线缓存章节';

  @override
  String odOfflineCacheDialogSubtitle(int cached, int total) {
    return '已缓存 $cached / $total 章；断网或源站异常时自动优先读取本地缓存';
  }

  @override
  String get odOfflineCacheNext50 => '缓存后续 50 章';

  @override
  String odOfflineCacheAll(int count) {
    return '缓存全部 ($count 章)';
  }

  @override
  String get odOfflineCacheClearWork => '清除本作品缓存';

  @override
  String odOfflineCacheProgress(int done, int total) {
    return '正在缓存 $done/$total…';
  }

  @override
  String get odOfflineCacheCancelBtn => '停止缓存';

  @override
  String odOfflineCacheDoneToast(int done, String failedPart) {
    return '离线缓存完成：已缓存 $done 章$failedPart';
  }

  @override
  String get odOfflineCacheClearedToast => '已清除该作品的离线缓存';

  @override
  String get settingsOnlineCacheTitle => '在线媒体离线缓存与下载任务';

  @override
  String settingsOnlineCacheSummary(int books, int comics, String size) {
    return '已缓存 $books 章图书 · $comics 话漫画（$size）';
  }

  @override
  String get settingsOnlineCacheClearBtn => '清理在线缓存';

  @override
  String get settingsOnlineCacheClearedMsg => '已清理所选类型的缓存和下载任务';

  @override
  String get webDavSectionTitle => 'WebDAV 云同步';

  @override
  String get webDavSectionSubtitle =>
      '通过坚果云、Nextcloud、Alist 等标准 WebDAV 自动合并阅读进度、书签高亮与在线收藏（密码经 DPAPI 加密，不上传任何密钥）';

  @override
  String get webDavEnableLabel => '启用 WebDAV 同步';

  @override
  String get webDavAutoSyncLabel => '启动应用时自动同步';

  @override
  String get webDavServerUrlLabel => 'WebDAV 地址';

  @override
  String get webDavUsernameLabel => '用户名';

  @override
  String get webDavPasswordLabel => '密码 / 应用专用密码';

  @override
  String get webDavRemoteDirLabel => '远端同步目录';

  @override
  String get webDavTestBtn => '测试连接';

  @override
  String get webDavSyncNowBtn => '立即同步';

  @override
  String get webDavSyncingLabel => '正在同步…';

  @override
  String get webDavTestSuccess => 'WebDAV 连接成功';

  @override
  String webDavTestFailed(String error) {
    return '连接失败：$error';
  }

  @override
  String webDavUnresolved(int count) {
    return '有 $count 条远端记录尚未匹配本地作品，已保留在云端。';
  }

  @override
  String webDavSyncSuccess(int applied, int pushed) {
    return '同步完成：应用远端 $applied 条 · 推送 $pushed 条';
  }

  @override
  String webDavSyncFailed(String error) {
    return '同步失败：$error';
  }

  @override
  String webDavLastSynced(String summary) {
    return '上次同步：$summary';
  }

  @override
  String get vpPipBtn => '小窗置顶';

  @override
  String get vpPipExitBtn => '还原窗口';

  @override
  String get vpOsdPipOn => '已切换至置顶小窗（按 P 还原）';

  @override
  String get vpOsdPipOff => '已还原主窗口';

  @override
  String get vpShortcutPip => '置顶小窗';

  @override
  String get pdfTtsEmptyPage => '当前 PDF 页面无可提取文本（可能为纯图片扫描件）';

  @override
  String get audioEqBtn => '音效 / 均衡器';

  @override
  String get audioEqTitle => '音频均衡器与响度平衡';

  @override
  String get audioEqSubtitle => '实时调节 5 段频响曲线与 ReplayGain 响度标准化';

  @override
  String get audioEqPresetLabel => '均衡器预设';

  @override
  String get audioEqPresetFlat => '原声';

  @override
  String get audioEqPresetBass => '重低音';

  @override
  String get audioEqPresetVocal => '人声增强';

  @override
  String get audioEqPresetTreble => '高音清亮';

  @override
  String get audioEqPresetRock => '摇滚';

  @override
  String get audioEqPresetClassical => '古典';

  @override
  String get audioEqPresetCustom => '自定义';

  @override
  String get audioEqResetBtn => '重置为原声';

  @override
  String get audioReplayGainLabel => '响度标准化 (ReplayGain)';

  @override
  String get audioReplayGainOff => '关闭';

  @override
  String get audioReplayGainTrack => '按单曲';

  @override
  String get audioReplayGainAlbum => '按专辑';

  @override
  String get audioLyricOffsetLabel => '歌词偏移';

  @override
  String get settingsCloseBehaviorTitle => '关闭主窗口行为';

  @override
  String get settingsCloseBehaviorSubtitle =>
      '在后台听歌或听书时缩至 Windows 系统托盘，避免误关中断播放';

  @override
  String get settingsCloseExit => '直接退出';

  @override
  String get settingsCloseTrayWhenPlaying => '后台播放时缩至托盘';

  @override
  String get settingsCloseAlwaysTray => '始终缩至托盘';

  @override
  String get trayShowWindow => '显示 MediaNook';

  @override
  String get trayPlayPause => '播放 / 暂停';

  @override
  String get trayPrevious => '上一曲 / 上一句';

  @override
  String get trayNext => '下一曲 / 下一句';

  @override
  String get trayExit => '退出 MediaNook';

  @override
  String get cliOpenUnsupportedTitle => '无法打开文件';

  @override
  String cliOpenUnsupportedMsg(String name) {
    return '暂不支持直接打开此文件类型：$name';
  }

  @override
  String cliOpenFileMissingMsg(String path) {
    return '目标文件不存在或无法访问：$path';
  }

  @override
  String get settingsDiagnosticsSectionTitle => '诊断日志与更新';

  @override
  String get settingsDiagnosticsLogTitle => '崩溃与运行诊断日志';

  @override
  String get settingsDiagnosticsLogSubtitle => '自动将未捕获异常与错误堆栈写入本地滚动日志（自动剔除凭据）';

  @override
  String get settingsOpenLogsFolderBtn => '打开日志目录';

  @override
  String get settingsViewLogsBtn => '查看最近日志';

  @override
  String get settingsLogsDialogTitle => '最近诊断日志';

  @override
  String get settingsLogsEmpty => '当前暂无异常日志记录。';

  @override
  String get settingsLogsCopyBtn => '复制日志';

  @override
  String get settingsLogsCopiedToast => '已复制诊断日志到剪贴板';

  @override
  String get settingsUpdateTitle => '检查应用更新';

  @override
  String get settingsUpdateSubtitle =>
      '点击手动检查官方 GitHub Releases 是否有新版本（启动时不自动联网）';

  @override
  String get settingsUpdateSourcePlaceholder =>
      '如 owner/MediaNook 或自定义 releases JSON 地址';

  @override
  String get settingsCheckUpdateBtn => '检查更新';

  @override
  String get settingsCheckingUpdate => '正在检查…';

  @override
  String get settingsUpdateRepoRequired => '请先填写 GitHub 仓库或自定义版本 JSON 地址';

  @override
  String settingsUpdateUpToDate(String version) {
    return '当前已是最新版本 (v$version)';
  }

  @override
  String settingsUpdateAvailable(String latest, String current) {
    return '发现新版本 v$latest（当前 v$current）';
  }

  @override
  String settingsUpdateFailed(String error) {
    return '检查更新失败：$error';
  }

  @override
  String get settingsUpdateOpenReleaseBtn => '打开发布页';

  @override
  String get settingsAboutGithubBtn => 'GitHub 仓库';

  @override
  String settingsAboutLicenseBadge(String license) {
    return '开源协议：$license';
  }

  @override
  String get settingsAboutDisclaimerTitle => '免责声明';

  @override
  String get settingsAboutDisclaimerBody =>
      'MediaNook 仅为纯本地媒体管理、阅读与播放工具，软件本身不内置、不提供亦不分发任何媒体内容或在线规则源。用户自行导入的本地文件、第三方插件/规则源、自建服务及外部 AI / 语音接口均由用户自行负责并遵守当地法律法规与版权条款。';

  @override
  String get audioCategoryAll => '全部';

  @override
  String get audioCategoryMusic => '音乐';

  @override
  String get audioCategoryAudiobook => '有声书';

  @override
  String get audioCategoryAuto => '自动识别';

  @override
  String get audioCategoryLabel => '音频分类';

  @override
  String get shelfStatusAll => '全部状态';

  @override
  String get shelfStatusUnread => '未读';

  @override
  String get shelfStatusReading => '在读';

  @override
  String get shelfStatusCompleted => '已读';

  @override
  String get shelfStatusOnHold => '搁置';

  @override
  String get shelfStatusLabel => '书架状态';

  @override
  String get userRatingLabel => '我的评分';

  @override
  String get userRatingAll => '全部评分';

  @override
  String userRatingStarsPlus(int stars) {
    return '$stars★ 及以上';
  }

  @override
  String get userRatingClear => '清除评分';

  @override
  String get tagsLabel => '标签';

  @override
  String get tagsAll => '全部标签';

  @override
  String get tagAddPlaceholder => '输入新标签名后回车或点击添加';

  @override
  String get tagAddBtn => '添加标签';

  @override
  String get tagManageTitle => '管理标签';

  @override
  String get tagEmptyHint => '暂无自定义标签，可随时创建并批量归类作品';

  @override
  String get organizeItemAction => '状态、评分与标签';

  @override
  String get batchTagAction => '批量打标签';

  @override
  String get batchStatusAction => '批量改状态';

  @override
  String get clearAllFilters => '清除筛选';

  @override
  String get filterSourceAll => '全部来源';

  @override
  String get filterYearAll => '全部年份';

  @override
  String batchUpdatedToast(int count) {
    return '已批量更新 $count 项';
  }

  @override
  String get odOfflineSelectChaptersHint => '勾选要缓存或清理的章节 / 剧集 / 曲目';

  @override
  String get odOfflineSelectUncachedBtn => '全选未缓存';

  @override
  String get odOfflineClearSelectionBtn => '取消选择';

  @override
  String odOfflineDownloadSelectedBtn(int count) {
    return '缓存所选 ($count)';
  }

  @override
  String odOfflineRemoveSelectedBtn(int count) {
    return '删除所选缓存 ($count)';
  }

  @override
  String get odOfflineCachedBadge => '已缓存';

  @override
  String get odOfflineCacheThisTooltip => '缓存此章/此集';

  @override
  String settingsOnlineCacheSummaryAll(
    int books,
    int comics,
    int videos,
    int audios,
    String size,
  ) {
    return '图书 $books 章 · 漫画 $comics 话 · 视频 $videos 集 · 音频 $audios 轨 · 占用 $size';
  }

  @override
  String get navStats => '统计报告';

  @override
  String get statsTitle => '年度阅读与媒体报告';

  @override
  String get statsRangeYear => '年度';

  @override
  String get statsRange30Days => '近 30 天';

  @override
  String get statsRangeAllTime => '全部时间';

  @override
  String get statsExportPosterBtn => '导出分享长图';

  @override
  String get statsExportingPoster => '正在生成长图…';

  @override
  String statsExportPosterSuccess(String path) {
    return '分享长图已保存：$path';
  }

  @override
  String statsExportPosterFailed(String error) {
    return '导出分享长图失败：$error';
  }

  @override
  String statsHeroSubtitle(int works, int days, int streak) {
    return '收录 $works 部作品 · 累计活跃 $days 天 · 最长连续 $streak 天';
  }

  @override
  String get statsMetricHours => '累计时长';

  @override
  String statsMetricHoursValue(String hours) {
    return '$hours 小时';
  }

  @override
  String get statsMetricCompleted => '已完成作品';

  @override
  String get statsMetricStreak => '连续打卡';

  @override
  String statsMetricStreakValue(int days) {
    return '$days 天';
  }

  @override
  String get statsMetricAvgRating => '个人均分';

  @override
  String get statsDistributionTitle => '媒体分类与完成度分布';

  @override
  String get statsHeatmapTitle => '每日阅读与观影热力图';

  @override
  String get statsHeatmapLess => '少';

  @override
  String get statsHeatmapMore => '多';

  @override
  String get statsTopAuthorsTitle => '最常阅读 / 观看作者';

  @override
  String get statsTopTagsTitle => '高频自定义标签';

  @override
  String get statsRecentlyCompletedTitle => '近期完结作品墙';

  @override
  String get statsAiCommentaryTitle => 'AI 年度评语';

  @override
  String get statsEmptyHint => '开始阅读、看番或听歌后，这里会自动沉淀你的专属年度报告。';

  @override
  String get openInNewWindow => '在独立新窗口打开';

  @override
  String get openSideBySideReader => '双窗口对照阅读…';

  @override
  String get openInDetachedPlayer => '在独立播放窗口打开';

  @override
  String get sideBySidePickSecondTitle => '选择另一部对照阅读的作品';

  @override
  String get sideBySidePickSecondHint => '系统将在屏幕左右半屏同时打开两部作品，适合文献对照与双语校译';

  @override
  String get detachedWindowNotFound => '未找到目标作品，可能已被移出索引。';

  @override
  String get aiAssistantTitle => 'AI 助手';

  @override
  String get aiAssistantTooltip => '打开 / 收起 AI 助手（Ctrl+Shift+A）';

  @override
  String get aiNewChat => '新对话';

  @override
  String get aiHistoryTitle => '历史会话';

  @override
  String get aiHistoryEmpty => '暂无历史会话';

  @override
  String get aiSettingsTitle => 'AI 助手配置';

  @override
  String get aiSettingsTooltip => '模型、语音识别与语音回复设置';

  @override
  String get aiSettingsTabLlm => 'LLM 模型';

  @override
  String get aiSettingsTabAsr => 'ASR 语音识别';

  @override
  String get aiSettingsTabTts => 'TTS 语音回复';

  @override
  String get aiProfileSelect => '模型配置方案';

  @override
  String get aiProfileAdd => '新建方案';

  @override
  String get aiProfileDelete => '删除方案';

  @override
  String get aiProfileNameLabel => '方案名称';

  @override
  String get aiBaseUrlLabel => '接口地址（OpenAI 兼容 Base URL）';

  @override
  String get aiApiKeyLabel => 'API Key（本机 DPAPI 加密，不随备份外传）';

  @override
  String get aiModelLabel => '模型名称';

  @override
  String get aiFetchModels => '拉取模型';

  @override
  String get aiFetchingModels => '拉取中…';

  @override
  String get aiTemperatureLabel => '生成温度（Temperature）';

  @override
  String get aiSystemPromptLabel => '自定义系统提示词（选填）';

  @override
  String get aiIncludeContextTitle => '自动携带当前页面 / 阅读与播放上下文';

  @override
  String get aiIncludeContextSubtitle =>
      '允许 AI 感知你正在看的书/章节片段或正在播放的音视频，提问无需重复粘贴背景';

  @override
  String get aiAsrEnableTitle => '启用语音输入（OpenAI 兼容 /audio/transcriptions）';

  @override
  String get aiAsrMicLabel => '录音麦克风设备';

  @override
  String get aiAsrDefaultMic => 'Windows 默认麦克风';

  @override
  String get aiAsrBaseUrlHint => '留空则自动复用当前 LLM 接口地址';

  @override
  String get aiAsrApiKeyHint => '留空则自动复用当前 LLM API Key';

  @override
  String get aiAsrModelLabel => '语音识别模型（如 whisper-1 / SenseVoice）';

  @override
  String get aiAsrLanguageLabel => '识别语言（如 zh / en / auto）';

  @override
  String get aiAsrAutoSendTitle => '语音转文字完成后自动发送';

  @override
  String get aiTtsAutoSpeakTitle => '自动语音朗读 AI 回复（流式逐句播报）';

  @override
  String get aiTtsReuseBookTitle => '复用图书朗读（TTS）配置';

  @override
  String get aiTtsReuseBookSubtitle =>
      '开启后直接使用当前已配置的 Windows 离线语音 / OpenAI / Fish Audio / 开源阅读 TTS';

  @override
  String get aiTtsVoiceLabel => '自定义音色（如 alloy / nova）';

  @override
  String get aiTtsRateLabel => '语音回复语速';

  @override
  String get aiContextBadgePrefix => '当前上下文：';

  @override
  String get aiInputPlaceholder => '问我任何事，或直接下达应用操作指令…';

  @override
  String get aiVoiceRecordTooltip => '开始语音输入';

  @override
  String get aiVoiceStopTooltip => '结束录音并转写';

  @override
  String get aiVoiceCancelTooltip => '取消录音';

  @override
  String get aiVoiceRecordingHint => '正在聆听… 点击麦克风结束并识别';

  @override
  String get aiVoiceTranscribingHint => '正在识别语音…';

  @override
  String get aiStopSpeakingTooltip => '停止语音播报';

  @override
  String get aiAutoSpeakToggleTooltip => '切换自动语音回复';

  @override
  String get aiSpeakMessageTooltip => '朗读此回复';

  @override
  String get aiCopyMessageTooltip => '复制内容';

  @override
  String get aiCopiedToast => '已复制到剪贴板';

  @override
  String aiToolExecutedBadge(int count) {
    return '已执行 $count 项操作';
  }

  @override
  String get aiConfirmActionTitle => '安全确认 · 高风险操作';

  @override
  String get aiConfirmApprove => '确认执行';

  @override
  String get aiConfirmReject => '取消操作';

  @override
  String get aiStarterSummary => '总结我当前媒体库与年度阅读数据';

  @override
  String get aiStarterOrganize => '帮我找出未读的高分图书并批量打上必读标签';

  @override
  String get aiStarterAudio => '播放我最近收听的有声书并定时 30 分钟';

  @override
  String get aiStarterReport => '为我的年度报告撰写一段个性化评语';

  @override
  String get aiNotConfiguredHint =>
      '尚未配置 AI 接口，点击右上角设置按钮填入任意 OpenAI 兼容服务（OpenAI / DeepSeek / 通义 / Ollama 等）即可开启全应用操控。';

  @override
  String get aiSaveSuccessToast => 'AI 配置已加密保存';

  @override
  String get aiTestModelBtn => '测试模型';

  @override
  String get aiTestingModel => '测试中…';

  @override
  String aiTestModelSuccess(int ms, String preview) {
    return '连接成功 · $ms ms$preview';
  }

  @override
  String aiTestModelFailed(String error) {
    return '测试失败：$error';
  }

  @override
  String aiFilterModelsPlaceholder(int count) {
    return '搜索筛选模型（共 $count 个）…';
  }

  @override
  String get statsSavePosterDialogTitle => '选择年度报告长图保存位置';

  @override
  String get detachTabToNewWindow => '在独立新窗口打开';

  @override
  String get detachTabDragHint => '松开以在独立新窗口打开';

  @override
  String get vpFilterAdsTitle => '自动过滤插播广告';

  @override
  String get vpFilterAdsSubtitle => '剔除 HLS 切片中的非连续插播广告分段，减少进度条跳变';

  @override
  String get vpOsdFilterAdsOn => '已开启插播广告过滤（重播或切集生效）';

  @override
  String get vpOsdFilterAdsOff => '已关闭插播广告过滤';

  @override
  String vpOsdAdsFiltered(int count, int seconds) {
    return '已自动过滤 $count 段插播广告 · 约 $seconds 秒';
  }

  @override
  String vpRestoreJumpPositionBtn(String time) {
    return '回到跳变前进度 $time';
  }

  @override
  String get audioQualityMenuTitle => '切换在线音质';

  @override
  String get audioQualitySwitching => '正在切换音质…';

  @override
  String audioQualitySwitchedToast(String quality) {
    return '已切换至 $quality 并从原进度续播';
  }

  @override
  String get audioQualitySingleRateNotice => '当前来源仅提供单一固定音质，可启用落雪音源脚本或切换其他来源';

  @override
  String get audioQualityOptionAuto => '自动最高';

  @override
  String get audioQualityOptionHiRes => 'Hi-Res 母带';

  @override
  String get audioQualityOptionFlac => '无损 FLAC';

  @override
  String get audioQualityOption320k => '高品质 320k';

  @override
  String get audioQualityOption128k => '标准 128k';

  @override
  String get continueHide => '从继续列表移除';

  @override
  String get continueNext => '下一集';

  @override
  String continueEpisode(int num) {
    return '第 $num 集';
  }

  @override
  String continueLeft(String time) {
    return '剩余 $time';
  }

  @override
  String continuePage(int page, int total) {
    return '第 $page/$total 页';
  }

  @override
  String continueChapter(int percent) {
    return '本章 $percent%';
  }

  @override
  String continueTrack(int num) {
    return '第 $num 轨';
  }

  @override
  String get organizeSeries => '整理系列作品';

  @override
  String get organizeAdjust => '调整季与集';

  @override
  String get organizeSplit => '拆为独立作品';

  @override
  String get organizeMerge => '合入另一部作品';

  @override
  String get organizeLink => '关联系列作品';

  @override
  String get organizeReset => '恢复自动归类';

  @override
  String get organizeLock => '锁定手动归类，重扫时保留';

  @override
  String get organizeTitle => '独立作品名称';

  @override
  String get organizeHint => '只调整片库记录，保留原文件和播放进度。';

  @override
  String get organizeTarget => '选择同一媒体源内的作品';

  @override
  String get organizeNoTarget => '当前媒体源中没有其他视频';

  @override
  String get organizeChoose => '选择分集';

  @override
  String get organizeRole => '作品类型';

  @override
  String get organizeStart => '起始集号';

  @override
  String get organizeSeason => '季号（0 为特别篇）';

  @override
  String get organizeInvalid => '请核对所选分集、作品名称和季集编号。';

  @override
  String get organizeConfirmReset => '清除该系列的手动归类，重新按文件和目录识别。';

  @override
  String get organizeBusy => '请等待扫描结束后再整理';

  @override
  String get organizeScanError => '媒体源不可读，未能完成整理。请检查目录后重试。';

  @override
  String get organizeWhole => '合并当前作品的所有分集。目标作品保留原有信息。';

  @override
  String get organizeLinked => '将当前作品关联到所选系列。两部作品仍可单独搜索。';

  @override
  String get organizeLocked => '已锁定归类';

  @override
  String get organizeOnce => '本次调整将在下次自动扫描时重置。';

  @override
  String get organizeMain => '正篇';

  @override
  String get organizeSingle => '一部剧场版只能选择一个文件，至少保留一集在原作品中。';

  @override
  String get organizeSpecial => '特别篇';

  @override
  String get navDownloads => '下载管理';

  @override
  String get dlActive => '进行中';

  @override
  String get dlPaused => '已暂停';

  @override
  String get dlCompleted => '已完成';

  @override
  String get dlFailed => '失败';

  @override
  String get dlPause => '暂停';

  @override
  String get dlResume => '恢复';

  @override
  String get dlPauseAll => '全部暂停';

  @override
  String get dlResumeAll => '全部恢复';

  @override
  String get dlRetryAll => '重试全部失败项';

  @override
  String get dlMissing => '来源已停用或移除';

  @override
  String get dlEmpty => '还没有下载任务';

  @override
  String get dlEmptyDetail => '从在线作品详情选择「离线缓存」，在这里管理进度。';

  @override
  String get dlClear => '移除任务和缓存';

  @override
  String get dlClearHint => '会删除该任务的本地缓存，保留在线收藏和阅读进度。';

  @override
  String get dlNoMatches => '此分类暂无任务';

  @override
  String dlUsage(String size) {
    return '缓存占用 $size';
  }

  @override
  String dlRemaining(String size) {
    return '可用空间 $size';
  }

  @override
  String get dlDetails => '任务详情';

  @override
  String get dlStopped => '已停止';

  @override
  String get dlWaiting => '等待中';

  @override
  String get dlStop => '停止';

  @override
  String get dlOffline => '当前无法读取任务，请检查缓存目录。';

  @override
  String get organizeOverlap => '季集编号与现有分集重复，请修改季号或起始集号。';

  @override
  String get cacheClearScope => '将删除所选类型的离线文件和下载任务，保留收藏和进度。清理后需重新下载。';

  @override
  String cacheClearEstimate(String size) {
    return '预计释放 $size';
  }

  @override
  String get cacheClearActive => '所选类型仍有下载任务正在运行，请先暂停。';

  @override
  String get cacheClearError => '部分文件未能清理，请关闭正在使用的文件后重试。';

  @override
  String get dlOpen => '离线打开';

  @override
  String get dlUnavailable => '此内容未完整下载，请联网后重试。';

  @override
  String get dlOfflineOnly => '当前仅显示已下载的内容';

  @override
  String get moveRoot => '重新关联目录';

  @override
  String get moveOffline => '目录失联，点击重新关联';

  @override
  String get moveInvalid => '目录不可用、已关联或预览已过期，请重新选择。';

  @override
  String moveSummary(int total, int exact, int changed, int missing) {
    return '共 $total 部，完整匹配 $exact 部，大小变化 $changed 项，缺失 $missing 项';
  }

  @override
  String get moveNone => '未找到原目录中的文件，请选择正确的上级目录。';

  @override
  String get moveHint => '按相对路径和大小核对。只更新目录位置，保留进度和整理记录。';

  @override
  String moveMissing(String file) {
    return '缺失 · $file';
  }

  @override
  String moveChanged(String file) {
    return '大小变化 · $file';
  }

  @override
  String get moveReview => '我已核对差异，了解缺失项在下次扫描后可能隐藏。';

  @override
  String get moveDone => '已更新媒体源位置。可重新扫描核对内容。';

  @override
  String get checkLibrary => '分集检查';

  @override
  String get checkHint => '按季核对已入库的正篇集号。操作只修改片库记录，原文件保持不变。';

  @override
  String get checkShowReviewed => '显示已忽略和多版本记录';

  @override
  String get checkClear => '没有待处理的分集问题';

  @override
  String get checkVersions => '标为多版本';

  @override
  String get checkVersioned => '已标为多版本';

  @override
  String get checkIgnored => '已忽略';

  @override
  String get checkGap => '可能缺集';

  @override
  String get checkDuplicate => '集号重复';

  @override
  String get checkAdjacent => '相邻分集';

  @override
  String get checkIgnore => '忽略';

  @override
  String get checkRestore => '恢复提示';

  @override
  String checkCount(int count) {
    return '有 $count 处集号需要核对';
  }

  @override
  String get healthTitle => '来源健康度';

  @override
  String get healthNotes =>
      '每项保留最近 30 次结果。响应时间取请求平均值，空结果也算响应。播放进度开始推进时记为启动成功，抽检单独统计。';

  @override
  String get healthSpeed => '平均响应时间';

  @override
  String get healthRequests => '请求成功率';

  @override
  String get healthPlayback => '播放成功率';

  @override
  String get healthProbe => '播放抽检';

  @override
  String get healthSelect => '定位到来源';

  @override
  String get downloadFind => '搜索作品或章节';

  @override
  String get downloadFinished => '清理已看完的作品';

  @override
  String downloadFinishedHint(int count) {
    return '将清理以下 $count 部已读完、看完或听完作品的离线文件与任务，保留进度和收藏。';
  }

  @override
  String get downloadNoFinished => '没有已完成阅读或播放的缓存作品';

  @override
  String get downloadPromote => '优先下载';

  @override
  String downloadCleared(int count) {
    return '已清理 $count 部作品的离线缓存';
  }

  @override
  String get downloadNextOff => '关闭自动缓存';

  @override
  String downloadNextCount(int count) {
    return '自动缓存后续 $count 项';
  }

  @override
  String get downloadNextHint => '打开本作品的在线章节时，自动下载其后的内容。可能占用网络和磁盘空间。';

  @override
  String downloadTime(String time) {
    return '约剩 $time';
  }

  @override
  String downloadUsed(String size) {
    return '占用 $size';
  }

  @override
  String get downloadWait => '正在排队';

  @override
  String downloadBytes(String size) {
    return '已传输 $size';
  }

  @override
  String get downloadNetwork => '网络连接失败，请检查来源或代理';

  @override
  String get downloadTimeout => '请求超时，请稍后重试';

  @override
  String get downloadDisk => '磁盘空间不足或无法写入';

  @override
  String get downloadInvalid => '内容不完整或格式无效';

  @override
  String get downloadUnknown => '无法获取内容，请检查来源';

  @override
  String downloadStatusCode(String code) {
    return '服务器返回 HTTP $code';
  }

  @override
  String get vpEpisodeSearch => '搜索集号或标题';

  @override
  String get vpLocateCurrent => '定位当前集';

  @override
  String get vpHoldBoost => '长按空格或画面临时 3 倍速';

  @override
  String get vpStepKeys => '每次 1 秒，长按连续跳转';

  @override
  String get vpFastStep => '每次 30 秒';

  @override
  String vpCountdown(int seconds) {
    return '$seconds 秒后播放';
  }

  @override
  String get vpPlayNow => '立即播放';

  @override
  String get vpCancelNext => '取消本次连播';

  @override
  String get vpNextCancelled => '已取消本次连播';

  @override
  String get vpErrorDetails => '查看错误详情';

  @override
  String get vpCollapseError => '收起详情';

  @override
  String get vpOpenFailed => '打开失败，请检查文件或解码支持。';

  @override
  String get vpRemoteFailed => '播放中断，请重试或选择其他可用线路。';

  @override
  String get vpBoostActive => '临时 3 倍速 · 松开恢复';

  @override
  String vpSeekNotice(String delta, String time) {
    return '$delta 秒  ·  $time';
  }

  @override
  String get vpNoEpisodeMatches => '未找到符合条件的分集';

  @override
  String get vpSeen => '已看完';

  @override
  String get vpPlayingNow => '正在播放';

  @override
  String vpMissingEpisodes(String range) {
    return '缺集 · $range';
  }

  @override
  String get vpOpenFolderFailed => '无法打开所在目录，请检查磁盘连接。';
}
