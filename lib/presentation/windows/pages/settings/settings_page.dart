import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/online/online_download_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/constants/app_info.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/datasources/desktop_host_service.dart';
import '../../../../domain/datasources/online_offline_cache_service.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/online_source_entities.dart';
import '../../../../domain/entities/reader_settings.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desktop_horizontal_scroll.dart';
import '../../widgets/modern_ui.dart';
import '../online/online_source_manager_dialog.dart';
import '../video_player/video_player_dialogs.dart';
import '../../widgets/sky_glass_background.dart';

enum _SettingsCategory {
  general,
  video,
  audio,
  online,
  scraper,
  storage,
  about,
}

/// v2.0 Two-pane modern grouped Settings page with left category navigation
/// (auto-collapsing to top pills on narrow viewports), segmented selectors,
/// frosted modals, and bottom-right toast feedback.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  _SettingsCategory _category = _SettingsCategory.general;
  final TextEditingController _playerController = TextEditingController();
  final TextEditingController _tmdbKeyController = TextEditingController();
  final TextEditingController _tmdbMirrorController = TextEditingController();
  final TextEditingController _httpProxyController = TextEditingController();
  final TextEditingController _openSubKeyController = TextEditingController();
  final TextEditingController _customSubApiController = TextEditingController();
  final TextEditingController _webDavUrlController = TextEditingController();
  final TextEditingController _webDavUserController = TextEditingController();
  final TextEditingController _webDavPassController = TextEditingController();
  final TextEditingController _webDavDirController = TextEditingController();
  bool _controllersInitialized = false;
  bool _webDavControllersSeeded = false;
  bool _webDavObscurePass = true;
  bool _webDavTesting = false;
  bool _webDavSyncing = false;
  String? _webDavStatusMessage;
  bool _webDavStatusOk = false;
  bool _checkingUpdate = false;
  AppUpdateCheckResult? _lastUpdateResult;
  String? _updateStatusMessage;
  bool _updateStatusIsError = false;
  OnlineOfflineCacheStats? _onlineCacheStats;
  bool _clearingOnlineCache = false;
  bool _obscureTmdbKey = true;
  bool _migratingStorage = false;
  bool _backupBusy = false;
  bool _cleaningOrphans = false;
  bool _testingTmdb = false;
  String? _tmdbTestMessage;
  bool _tmdbTestOk = false;
  double? _coverCacheDragIndex;
  bool _draggingCoverCache = false;

  /// Discrete slider stops (MB) for cover cache capacity; last entry `0` means unlimited.
  static const List<int> _coverCacheLimitStopsMb = [
    128,
    256,
    512,
    768,
    1024,
    1536,
    2048,
    3072,
    4096,
    0,
  ];

  int _coverCacheStopIndexForMb(int mb) {
    if (mb <= 0) return _coverCacheLimitStopsMb.length - 1;
    var bestIdx = 0;
    var bestDiff = 1 << 30;
    for (var i = 0; i < _coverCacheLimitStopsMb.length - 1; i++) {
      final diff = (_coverCacheLimitStopsMb[i] - mb).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  String _formatCoverCacheLimitMb(int mb, AppLocalizations l10n) {
    if (mb <= 0) return l10n.coverCacheUnlimited;
    if (mb >= 1024) {
      final gb = mb / 1024.0;
      return gb == gb.roundToDouble()
          ? '${gb.toInt()} GB'
          : '${gb.toStringAsFixed(1)} GB';
    }
    return '$mb MB';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_refreshOnlineCacheStats());
  }

  Future<void> _chooseCacheToClear() async {
    final l = AppLocalizations.of(context);
    setState(() => _clearingOnlineCache = true);
    try {
      final stats = await ref
          .read(onlineOfflineCacheServiceProvider)
          .getStats();
      if (!mounted) return;
      setState(() {
        _clearingOnlineCache = false;
        _onlineCacheStats = stats;
      });
      final selected = <MediaType>{};
      final labels = {
        MediaType.book: l.navBooks,
        MediaType.comic: l.navComics,
        MediaType.video: l.navVideos,
        MediaType.audio: l.navAudio,
      };
      final confirmed = await showModernModalDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) {
            final bytes = selected.fold<int>(
              0,
              (sum, t) => sum + (stats.bytesByType[t] ?? 0),
            );
            return ModernModalDialog(
              title: l.settingsOnlineCacheClearBtn,
              subtitle: l.cacheClearEstimate(_formatBytes(bytes)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.cacheClearScope),
                  for (final e in labels.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Checkbox(
                        key: ValueKey('clear_cache_${e.key.name}'),
                        checked: selected.contains(e.key),
                        content: Text(
                          '${e.value}  ·  ${_formatBytes(stats.bytesByType[e.key] ?? 0)}',
                        ),
                        onChanged: (v) => refresh(() {
                          if (v == true) {
                            selected.add(e.key);
                          } else {
                            selected.remove(e.key);
                          }
                        }),
                      ),
                    ),
                ],
              ),
              actions: [
                ModernPillButton(
                  label: l.cancel,
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
                ModernPillButton(
                  key: const Key('confirm_cache_clear'),
                  label: l.clear,
                  variant: ModernButtonVariant.danger,
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.of(ctx).pop(true),
                ),
              ],
            );
          },
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _clearingOnlineCache = true);
      final cleared = await ref
          .read(onlineOfflineDownloadProvider.notifier)
          .clearTypes(selected);
      if (mounted) {
        showModernToast(
          context,
          title: l.settingsOnlineCacheTitle,
          message: cleared
              ? l.settingsOnlineCacheClearedMsg
              : l.cacheClearActive,
          severity: cleared
              ? ModernToastSeverity.success
              : ModernToastSeverity.warning,
        );
      }
    } catch (_) {
      if (mounted) {
        showModernToast(
          context,
          title: l.settingsOnlineCacheTitle,
          message: l.cacheClearError,
          severity: ModernToastSeverity.error,
        );
      }
    } finally {
      if (mounted && _clearingOnlineCache) {
        setState(() => _clearingOnlineCache = false);
        await _refreshOnlineCacheStats();
      }
    }
  }

  Future<void> _refreshOnlineCacheStats() async {
    try {
      final stats =
          await ref.read(onlineOfflineCacheServiceProvider).getStats();
      if (mounted) setState(() => _onlineCacheStats = stats);
    } catch (_) {}
  }

  @override
  void dispose() {
    _playerController.dispose();
    _tmdbKeyController.dispose();
    _tmdbMirrorController.dispose();
    _httpProxyController.dispose();
    _openSubKeyController.dispose();
    _customSubApiController.dispose();
    _webDavUrlController.dispose();
    _webDavUserController.dispose();
    _webDavPassController.dispose();
    _webDavDirController.dispose();
    super.dispose();
  }

  WidgetStateProperty<BoxDecoration> _softInputDecoration(AppPalette pal) =>
      modernInputDecoration(pal);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final settingsAsync = ref.watch(appSettingsProvider);
    final settings = settingsAsync.asData?.value ?? const AppSettings();
    final scraper = settings.videoScraperSettings;
    final storageService = ref.watch(storageModeServiceProvider);
    final cacheSizeBytes = ref.watch(coverCacheSizeBytesProvider).asData?.value;

    if (!_controllersInitialized) {
      _playerController.text = settings.customVideoPlayerPath;
      _tmdbKeyController.text = scraper.tmdbApiKey;
      _tmdbMirrorController.text = scraper.tmdbApiBaseUrl;
      _httpProxyController.text = scraper.httpProxy;
      _openSubKeyController.text =
          settings.videoPlayerSettings.openSubtitlesApiKey;
      _customSubApiController.text =
          settings.videoPlayerSettings.customSubtitleApiUrl;
      _controllersInitialized = true;
    }
    if (!_webDavControllersSeeded && settingsAsync.hasValue) {
      final dav = settings.webDavSyncSettings;
      _webDavUrlController.text = dav.serverUrl;
      _webDavUserController.text = dav.username;
      _webDavPassController.text = dav.password;
      _webDavDirController.text = dav.remoteDir;
      _webDavControllersSeeded = true;
    }

    final navItems = [
      (
        cat: _SettingsCategory.general,
        icon: AppIcons.palette,
        label: l10n.settingsTabGeneral,
      ),
      (
        cat: _SettingsCategory.video,
        icon: AppIcons.play,
        label: l10n.settingsTabVideo,
      ),
      (
        cat: _SettingsCategory.audio,
        icon: AppIcons.audio,
        label: l10n.settingsTabAudio,
      ),
      (
        cat: _SettingsCategory.online,
        icon: AppIcons.globe,
        label: l10n.settingsTabOnline,
      ),
      (
        cat: _SettingsCategory.scraper,
        icon: AppIcons.cloudSync,
        label: l10n.settingsTabScraper,
      ),
      (
        cat: _SettingsCategory.storage,
        icon: AppIcons.hardDrive,
        label: l10n.settingsTabStorage,
      ),
      (
        cat: _SettingsCategory.about,
        icon: AppIcons.info,
        label: l10n.settingsTabAbout,
      ),
    ];

    final categoryBody = switch (_category) {
      _SettingsCategory.general => _buildGeneralSection(l10n, pal, settings),
      _SettingsCategory.video => _buildVideoSection(l10n, pal, settings),
      _SettingsCategory.audio => _buildAudioSection(l10n, settings),
      _SettingsCategory.online => _buildOnlineSection(l10n, pal, settings),
      _SettingsCategory.scraper => _buildScraperSection(l10n, pal, scraper),
      _SettingsCategory.storage => _buildStorageSection(
          l10n,
          pal,
          settings,
          storageService,
          cacheSizeBytes,
        ),
      _SettingsCategory.about => _buildAboutSection(l10n, pal, settings),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 16),
          child: Text(
            l10n.settingsTitle,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final twoPane = constraints.maxWidth >= 780;
              if (!twoPane) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DesktopHorizontalScrollView(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
                      arrowSize: 28,
                      arrowInset: 4,
                      fadeWidth: 36,
                      minStep: 200,
                      wheelWithoutShift: true,
                      child: ModernSegmentedControl<_SettingsCategory>(
                        value: _category,
                        compact: true,
                        onChanged: (c) => setState(() => _category = c),
                        options: [
                          for (final item in navItems)
                            ModernOption(
                              value: item.cat,
                              label: item.label,
                              icon: item.icon,
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(32, 4, 32, 36),
                        child: AnimatedSwitcher(
                          duration: AppDurations.fast,
                          child: KeyedSubtree(
                            key: ValueKey(_category),
                            child: categoryBody,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Settings Category Nav
                    SizedBox(
                      width: 204,
                      child: ListView(
                        children: [
                          for (final item in navItems)
                            _SettingsNavTile(
                              icon: item.icon,
                              label: item.label,
                              selected: _category == item.cat,
                              onTap: () => setState(() => _category = item.cat),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 28),
                    // Right Content Panel
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 40),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 740),
                          child: AnimatedSwitcher(
                            duration: AppDurations.fast,
                            child: KeyedSubtree(
                              key: ValueKey(_category),
                              child: categoryBody,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGeneralSection(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    return _SettingsSection(
      title: l10n.settingsAppearance,
      children: [
        _SettingsRow(
          icon: AppIcons.palette,
          title: l10n.settingsThemeMode,
          trailing: ModernSegmentedControl<AppThemePreference>(
            value: settings.themePreference,
            compact: true,
            onChanged: (v) =>
                ref.read(appSettingsProvider.notifier).setTheme(v),
            options: [
              ModernOption(
                value: AppThemePreference.system,
                label: l10n.themeSystem,
              ),
              ModernOption(
                value: AppThemePreference.light,
                label: l10n.themeModeLight,
              ),
              ModernOption(
                value: AppThemePreference.dark,
                label: l10n.themeModeDark,
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.globe,
          title: l10n.settingsLanguage,
          trailing: ModernDropdownPill<AppLocalePreference>(
            value: settings.localePreference,
            compact: true,
            onChanged: (v) =>
                ref.read(appSettingsProvider.notifier).setLocale(v),
            options: [
              ModernOption(
                value: AppLocalePreference.system,
                label: l10n.languageSystem,
              ),
              ModernOption(
                value: AppLocalePreference.zh,
                label: l10n.languageZh,
              ),
              ModernOption(
                value: AppLocalePreference.en,
                label: l10n.languageEn,
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.desktop,
          title: l10n.settingsCloseBehaviorTitle,
          subtitle: l10n.settingsCloseBehaviorSubtitle,
          trailing: ModernSegmentedControl<WindowCloseBehavior>(
            key: const Key('settings_close_behavior_segment'),
            value: settings.windowCloseBehavior,
            compact: true,
            onChanged: (v) => ref
                .read(appSettingsProvider.notifier)
                .setWindowCloseBehavior(v),
            options: [
              ModernOption(
                value: WindowCloseBehavior.exit,
                label: l10n.settingsCloseExit,
              ),
              ModernOption(
                value: WindowCloseBehavior.trayWhenPlaying,
                label: l10n.settingsCloseTrayWhenPlaying,
              ),
              ModernOption(
                value: WindowCloseBehavior.alwaysTray,
                label: l10n.settingsCloseAlwaysTray,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVideoSection(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    final vp = settings.videoPlayerSettings;
    final notifier = ref.read(appSettingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsSection(
          title: l10n.stVideoSectionTitle,
          children: [
            _SettingsRow(
              icon: AppIcons.play,
              title: l10n.stVideoUseBuiltInTitle,
              subtitle: l10n.stVideoUseBuiltInSubtitle,
              trailing: ToggleSwitch(
                checked: vp.useBuiltInPlayer,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  vp.copyWith(useBuiltInPlayer: v),
                ),
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.history,
              title: l10n.stVideoRememberProgressTitle,
              subtitle: l10n.stVideoRememberProgressSubtitle,
              trailing: ToggleSwitch(
                checked: vp.rememberPlaybackProgress,
                onChanged: (v) => notifier.updateVideoPlayerSettings(
                  vp.copyWith(rememberPlaybackProgress: v),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SettingsSection(
          title: l10n.settingsVideoExtras,
          children: [
            _SettingsRow(
              icon: AppIcons.danmaku,
              title: l10n.stDanmakuSourcesTitle,
              subtitle: vp.danmakuSources.isEmpty
                  ? l10n.stDanmakuSourcesEmpty
                  : l10n.stDanmakuSourcesSummary(
                      vp.danmakuSources.length,
                      vp.enabledDanmakuSources.length,
                    ),
              trailing: ModernPillButton(
                icon: AppIcons.settings,
                label: l10n.stDanmakuManageBtn,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: () => showDanmakuSourcesManagerDialog(context, ref),
              ),
            ),
            const _SoftInsetDivider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.stSubtitleConfigHint,
                    style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: TextBox(
                      controller: _openSubKeyController,
                      maxLines: 1,
                      obscureText: true,
                      unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      decoration: _softInputDecoration(pal),
                      placeholder: l10n.stSubtitleOpenSubPlaceholder,
                      onChanged: (v) => notifier.updateVideoPlayerSettings(
                        vp.copyWith(openSubtitlesApiKey: v.trim()),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: TextBox(
                      controller: _customSubApiController,
                      maxLines: 1,
                      unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      decoration: _softInputDecoration(pal),
                      placeholder: l10n.stSubtitleCustomApiHint(
                        '{lang}',
                        '{query}',
                      ),
                      onChanged: (v) => notifier.updateVideoPlayerSettings(
                        vp.copyWith(customSubtitleApiUrl: v.trim()),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SettingsSection(
          title: l10n.settingsVideoPlayer,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsVideoPlayerHint,
                    style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 38,
                          child: TextBox(
                            controller: _playerController,
                            maxLines: 1,
                            unfocusedColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            decoration: _softInputDecoration(pal),
                            placeholder:
                                'C:\\Program Files\\DAUM\\PotPlayer\\PotPlayerMini64.exe',
                            onChanged: (v) => ref
                                .read(appSettingsProvider.notifier)
                                .setCustomVideoPlayerPath(v),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ModernPillButton(
                        label: l10n.chooseExecutable,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: () async {
                          final file = await openFile(
                            acceptedTypeGroups: const [
                              XTypeGroup(
                                label: 'Executable',
                                extensions: ['exe', 'bat', 'cmd'],
                              ),
                            ],
                          );
                          if (file != null) {
                            _playerController.text = file.path;
                            await ref
                                .read(appSettingsProvider.notifier)
                                .setCustomVideoPlayerPath(file.path);
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ModernPillButton(
                        label: l10n.clearCustomPlayer,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: () async {
                          _playerController.clear();
                          await ref
                              .read(appSettingsProvider.notifier)
                              .setCustomVideoPlayerPath('');
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAudioSection(AppLocalizations l10n, AppSettings settings) {
    return _SettingsSection(
          title: l10n.stAudioSectionTitle,
          children: [
            _SettingsRow(
              icon: AppIcons.clock,
              title: l10n.stAudioRememberTitle,
              subtitle: l10n.stAudioRememberSubtitle,
              trailing: ToggleSwitch(
                checked: settings.audioPlayerSettings.rememberPlaybackProgress,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .updateAudioPlayerSettings(
                      settings.audioPlayerSettings
                          .copyWith(rememberPlaybackProgress: v),
                    ),
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.headphones,
              title: l10n.stAudioResumeThresholdTitle,
              subtitle: l10n.stAudioResumeThresholdSubtitle,
              trailing: ModernDropdownPill<int>(
                value: const [0, 180, 600, 1800].contains(
                  settings.audioPlayerSettings.autoResumeMinDurationSec,
                )
                    ? settings.audioPlayerSettings.autoResumeMinDurationSec
                    : 180,
                compact: true,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .updateAudioPlayerSettings(
                      settings.audioPlayerSettings
                          .copyWith(autoResumeMinDurationSec: v),
                    ),
                options: [
                  ModernOption(value: 0, label: l10n.stAudioResumeAll),
                  ModernOption(value: 180, label: l10n.stAudioResume3Min),
                  ModernOption(value: 600, label: l10n.stAudioResume10Min),
                  ModernOption(value: 1800, label: l10n.stAudioResume30Min),
                ],
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.lyrics,
              title: l10n.stAudioMiniLyricsTitle,
              subtitle: l10n.stAudioMiniLyricsSubtitle,
              trailing: ToggleSwitch(
                checked: settings.audioPlayerSettings.showMiniPlayerLyrics,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .updateAudioPlayerSettings(
                      settings.audioPlayerSettings
                          .copyWith(showMiniPlayerLyrics: v),
                    ),
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.audio,
              title: l10n.stOnlineAudioQualityTitle,
              subtitle: l10n.stOnlineAudioQualitySubtitle,
              trailing: ModernDropdownPill<OnlineAudioQuality>(
                key: const Key('settings_online_audio_quality_dropdown'),
                value: settings.onlineSourceSettings.preferredAudioQuality,
                compact: true,
                minWidth: 168,
                maxWidth: 230,
                options: [
                  ModernOption(
                    value: OnlineAudioQuality.auto,
                    label: l10n.stAudioQualityAuto,
                  ),
                  ModernOption(
                    value: OnlineAudioQuality.flac24bit,
                    label: l10n.stAudioQualityFlac24,
                  ),
                  ModernOption(
                    value: OnlineAudioQuality.flac,
                    label: l10n.stAudioQualityFlac,
                  ),
                  ModernOption(
                    value: OnlineAudioQuality.k320,
                    label: l10n.stAudioQuality320k,
                  ),
                  ModernOption(
                    value: OnlineAudioQuality.k128,
                    label: l10n.stAudioQuality128k,
                  ),
                ],
                onChanged: (q) => ref
                    .read(appSettingsProvider.notifier)
                    .updateOnlineSourceSettings(
                      settings.onlineSourceSettings
                          .copyWith(preferredAudioQuality: q),
                    ),
              ),
            ),
          ],
        );
  }

  Widget _buildOnlineSection(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    return _SettingsSection(
          title: l10n.onlineSourcesManageTitle,
          children: [
            _SettingsRow(
              icon: AppIcons.globe,
              title: l10n.onlineSourcesManageTitle,
              subtitle: l10n.onlineSourcesManageSubtitle,
              trailing: ModernPillButton(
                icon: AppIcons.code,
                label: l10n.onlineSourcesManageTitle,
                compact: true,
                onPressed: () => showOnlineSourceManagerDialog(
                  context: context,
                  ref: ref,
                ),
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.code,
              title: l10n.stOnlineJsSandboxTitle,
              subtitle: l10n.stOnlineJsSandboxSubtitle,
              trailing: ToggleSwitch(
                key: const Key('settings_js_sandbox_toggle'),
                checked: settings.onlineSourceSettings.enableJsSandbox,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .updateOnlineSourceSettings(
                      settings.onlineSourceSettings
                          .copyWith(enableJsSandbox: v),
                    ),
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.link,
              title: l10n.stOnlineJsAjaxTitle,
              subtitle: l10n.stOnlineJsAjaxSubtitle,
              trailing: ToggleSwitch(
                key: const Key('settings_js_network_toggle'),
                checked: settings.onlineSourceSettings.allowJsNetwork,
                onChanged: settings.onlineSourceSettings.enableJsSandbox
                    ? (v) => ref
                        .read(appSettingsProvider.notifier)
                        .updateOnlineSourceSettings(
                          settings.onlineSourceSettings
                              .copyWith(allowJsNetwork: v),
                        )
                    : null,
              ),
            ),
            const _SoftInsetDivider(),
            _SettingsRow(
              icon: AppIcons.cloudSync,
              title: l10n.stOnlineSystemProxyTitle,
              subtitle: l10n.stOnlineSystemProxySubtitle,
              trailing: ToggleSwitch(
                key: const Key('settings_follow_system_proxy_toggle'),
                checked: settings.onlineSourceSettings.followSystemProxy,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .updateOnlineSourceSettings(
                      settings.onlineSourceSettings
                          .copyWith(followSystemProxy: v),
                    ),
              ),
            ),
            const _SoftInsetDivider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.optionalHttpProxyEGHttp}${l10n.stProxyAutoFollowSuffix}',
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 38,
                    child: TextBox(
                      controller: _httpProxyController,
                      maxLines: 1,
                      unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      decoration: _softInputDecoration(pal),
                      placeholder: 'http://127.0.0.1:7890',
                      onChanged: (v) => ref
                          .read(appSettingsProvider.notifier)
                          .updateVideoScraperSettings(
                            settings.videoScraperSettings.copyWith(httpProxy: v.trim()),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
  }

  Widget _buildScraperSection(
    AppLocalizations l10n,
    AppPalette pal,
    VideoScraperSettings scraper,
  ) {
    return _SettingsSection(
      title: l10n.videoScraperPosterWall,
      children: [
        _SettingsRow(
          icon: AppIcons.cloudSync,
          title: l10n.defaultScraperSource,
          subtitle: l10n.autoTriesTmdbFirstAndFalls,
          trailing: ModernDropdownPill<VideoScraperSource>(
            value: scraper.preferredSource,
            compact: true,
            onChanged: (v) => ref
                .read(appSettingsProvider.notifier)
                .updateVideoScraperSettings(
                  scraper.copyWith(preferredSource: v),
                ),
            options: [
              ModernOption(
                value: VideoScraperSource.auto,
                label: l10n.autoTmdbBangumi,
              ),
              const ModernOption(
                value: VideoScraperSource.tmdb,
                label: 'TMDB',
              ),
              const ModernOption(
                value: VideoScraperSource.bangumi,
                label: 'Bangumi',
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tmdbApiKeyOrReadAccess,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.pasteEitherYour32CharApi,
                style: TextStyle(fontSize: 12, color: pal.textSecondary),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: TextBox(
                        controller: _tmdbKeyController,
                        obscureText: _obscureTmdbKey,
                        maxLines: 1,
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: _softInputDecoration(pal),
                        placeholder: l10n.pasteTmdbApiKeyOrRead,
                        onChanged: (v) => ref
                            .read(appSettingsProvider.notifier)
                            .updateVideoScraperSettings(
                              scraper.copyWith(tmdbApiKey: v.trim()),
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ModernIconButton(
                    icon: AppIcons.eye,
                    subtleBackground: true,
                    active: !_obscureTmdbKey,
                    onPressed: () =>
                        setState(() => _obscureTmdbKey = !_obscureTmdbKey),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l10n.optionalTmdbApiProxyMirrorUrl,
                style: TextStyle(fontSize: 12, color: pal.textSecondary),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 38,
                child: TextBox(
                  controller: _tmdbMirrorController,
                  maxLines: 1,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: _softInputDecoration(pal),
                  placeholder: 'https://api.themoviedb.org/3',
                  onChanged: (v) => ref
                      .read(appSettingsProvider.notifier)
                      .updateVideoScraperSettings(
                        scraper.copyWith(tmdbApiBaseUrl: v.trim()),
                      ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  ModernPillButton(
                    icon: AppIcons.globe,
                    loading: _testingTmdb,
                    label: l10n.testTmdbConnection,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: _testingTmdb
                        ? null
                        : () async {
                            setState(() {
                              _testingTmdb = true;
                              _tmdbTestMessage = null;
                            });
                            try {
                              await ref
                                  .read(videoScraperServiceProvider)
                                  .testTmdbConnection(scraper);
                              if (!mounted) return;
                              setState(() {
                                _tmdbTestOk = true;
                                _tmdbTestMessage = l10n.tmdbConnectionSucceeded;
                              });
                            } catch (e) {
                              if (!mounted) return;
                              setState(() {
                                _tmdbTestOk = false;
                                _tmdbTestMessage = e
                                    .toString()
                                    .replaceFirst('Bad state: ', '');
                              });
                            } finally {
                              if (mounted) {
                                setState(() => _testingTmdb = false);
                              }
                            }
                          },
                  ),
                  if (_tmdbTestMessage != null) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _tmdbTestMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _tmdbTestOk ? pal.success : pal.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.document,
          title: l10n.exportNfoPosterJpgToVideo,
          subtitle: l10n.whenOffOriginalFoldersRemainUntouched,
          trailing: ToggleSwitch(
            checked: scraper.exportNfoAndPoster,
            onChanged: (v) async {
              if (!v) {
                ref
                    .read(appSettingsProvider.notifier)
                    .updateVideoScraperSettings(
                      scraper.copyWith(exportNfoAndPoster: false),
                    );
                return;
              }
              final confirmed = await showModernModalDialog<bool>(
                context: context,
                builder: (ctx) => ModernModalDialog(
                  title: l10n.nfoExportConfirmTitle,
                  icon: AppIcons.document,
                  maxWidth: 440,
                  content: Text(
                    l10n.nfoExportConfirmBody,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: ctx.palette.textSecondary,
                    ),
                  ),
                  actions: [
                    ModernPillButton(
                      label: l10n.cancel,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () => Navigator.of(ctx).pop(false),
                    ),
                    ModernPillButton(
                      label: l10n.nfoExportConfirmEnableBtn,
                      variant: ModernButtonVariant.primary,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
                  ],
                ),
              );
              if (confirmed == true && mounted) {
                ref
                    .read(appSettingsProvider.notifier)
                    .updateVideoScraperSettings(
                      scraper.copyWith(exportNfoAndPoster: true),
                    );
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStorageSection(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
    dynamic storageService,
    int? cacheSizeBytes,
  ) {
    return _SettingsSection(
      title: l10n.settingsStorage,
      children: [
        _SettingsRow(
          icon: AppIcons.hardDrive,
          title: l10n.dataStorageLocation,
          subtitle: storageService.currentDataDirectoryPath as String,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ModernPillButton(
                label: l10n.openFolder,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: () => ref
                    .read(externalPlayerLauncherProvider)
                    .openFolderInExplorer(
                      storageService.currentDataDirectoryPath as String,
                    ),
              ),
              ModernPillButton(
                label: _migratingStorage ? l10n.migrating : l10n.changeFolder,
                loading: _migratingStorage,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _migratingStorage
                    ? null
                    : () async {
                        final chosen = await getDirectoryPath(
                          initialDirectory:
                              storageService.currentDataDirectoryPath as String,
                          confirmButtonText: l10n.select,
                        );
                        if (chosen == null || chosen.trim().isEmpty) return;
                        setState(() => _migratingStorage = true);
                        try {
                          await storageService.setCustomDataDirectory(chosen);
                          if (!mounted) return;
                          setState(() {});
                          showModernToast(
                            context,
                            title: l10n.settingsStorage,
                            message: l10n.dataMigratedRestartMedianookToApply,
                            severity: ModernToastSeverity.success,
                            duration: const Duration(seconds: 4),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.settingsStorage,
                            message: '$e',
                            severity: ModernToastSeverity.error,
                          );
                        } finally {
                          if (mounted) {
                            setState(() => _migratingStorage = false);
                          }
                        }
                      },
              ),
              if (storageService.isCustomDataDirectory as bool)
                ModernPillButton(
                  label: l10n.resetDefault,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: _migratingStorage
                      ? null
                      : () async {
                          setState(() => _migratingStorage = true);
                          try {
                            await storageService.resetToDefaultDataDirectory();
                            if (!mounted) return;
                            setState(() {});
                            showModernToast(
                              context,
                              title: l10n.settingsStorage,
                              message:
                                  l10n.resetToDefaultFolderRestartMedianook,
                              severity: ModernToastSeverity.info,
                              duration: const Duration(seconds: 4),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _migratingStorage = false);
                            }
                          }
                        },
                ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.archive,
          title: l10n.backupSectionTitle,
          subtitle: l10n.backupSectionSubtitle,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ModernPillButton(
                label: l10n.backupExportBtn,
                loading: _backupBusy,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _backupBusy
                    ? null
                    : () async {
                        final now = DateTime.now();
                        final stamp =
                            '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
                        final loc = await getSaveLocation(
                          suggestedName: 'MediaNook-backup-$stamp.zip',
                          acceptedTypeGroups: const [
                            XTypeGroup(
                              label: 'ZIP Archive',
                              extensions: ['zip'],
                            ),
                          ],
                        );
                        if (loc == null || loc.path.trim().isEmpty) return;
                        setState(() => _backupBusy = true);
                        try {
                          await storageService.exportBackupZip(loc.path);
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.backupSectionTitle,
                            message: l10n.backupExportSuccess(loc.path),
                            severity: ModernToastSeverity.success,
                            duration: const Duration(seconds: 4),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.backupSectionTitle,
                            message: '$e',
                            severity: ModernToastSeverity.error,
                          );
                        } finally {
                          if (mounted) setState(() => _backupBusy = false);
                        }
                      },
              ),
              ModernPillButton(
                label: l10n.backupImportBtn,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _backupBusy
                    ? null
                    : () async {
                        final file = await openFile(
                          acceptedTypeGroups: const [
                            XTypeGroup(
                              label: 'ZIP Archive',
                              extensions: ['zip'],
                            ),
                          ],
                        );
                        if (file == null || !mounted) return;
                        final confirmed = await showModernModalDialog<bool>(
                          context: context,
                          builder: (ctx) => ModernModalDialog(
                            title: l10n.backupImportConfirmTitle,
                            icon: AppIcons.archive,
                            maxWidth: 430,
                            content: Text(
                              l10n.backupImportConfirmBody,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: ctx.palette.textSecondary,
                              ),
                            ),
                            actions: [
                              ModernPillButton(
                                label: l10n.cancel,
                                variant: ModernButtonVariant.subtle,
                                onPressed: () => Navigator.of(ctx).pop(false),
                              ),
                              ModernPillButton(
                                label: l10n.confirm,
                                variant: ModernButtonVariant.primary,
                                onPressed: () => Navigator.of(ctx).pop(true),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !mounted) return;
                        setState(() => _backupBusy = true);
                        try {
                          await storageService.stageRestoreBackupZip(file.path);
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.backupSectionTitle,
                            message: l10n.backupImportSuccess,
                            severity: ModernToastSeverity.success,
                            duration: const Duration(seconds: 5),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.backupSectionTitle,
                            message: '$e',
                            severity: ModernToastSeverity.error,
                          );
                        } finally {
                          if (mounted) setState(() => _backupBusy = false);
                        }
                      },
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _buildCoverCacheLimitSliderRow(l10n, pal, settings),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.broom,
          title: l10n.clearCoverCache,
          subtitle: cacheSizeBytes != null
              ? '${l10n.used} ${_formatBytes(cacheSizeBytes)}  ·  ${storageService.coverCacheDirectoryPath}'
              : storageService.coverCacheDirectoryPath as String,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ModernPillButton(
                label: l10n.cleanOrphanCoversBtn,
                loading: _cleaningOrphans,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: _cleaningOrphans
                    ? null
                    : () async {
                        setState(() => _cleaningOrphans = true);
                        try {
                          final referenced = await ref
                              .read(mediaLibraryRepositoryProvider)
                              .getAllReferencedCoverKeys();
                          final res = await ref
                              .read(coverStorageProvider)
                              .cleanOrphanCovers(referenced);
                          ref.read(coverCacheVersionProvider.notifier).bump();
                          if (!mounted) return;
                          showModernToast(
                            context,
                            title: l10n.cleanOrphanCoversBtn,
                            message: res.removedCount > 0
                                ? l10n.cleanOrphanCoversResult(
                                    res.removedCount,
                                    _formatBytes(res.freedBytes),
                                  )
                                : l10n.cleanOrphanCoversNone,
                            severity: ModernToastSeverity.success,
                          );
                        } finally {
                          if (mounted) {
                            setState(() => _cleaningOrphans = false);
                          }
                        }
                      },
              ),
              ModernPillButton(
                label: l10n.clearCoverCache,
                compact: true,
                variant: ModernButtonVariant.subtleDanger,
                onPressed: () async {
                  await ref.read(coverStorageProvider).clearAllCovers();
                  ref.read(coverCacheVersionProvider.notifier).bump();
                  if (!mounted) return;
                  showModernToast(
                    context,
                    title: l10n.clearCoverCache,
                    message: l10n.coverCacheCleared,
                    severity: ModernToastSeverity.success,
                  );
                },
              ),
            ],
          ),
        ),
        const _SoftInsetDivider(),
        _SettingsRow(
          icon: AppIcons.download,
          title: l10n.settingsOnlineCacheTitle,
          subtitle: l10n.settingsOnlineCacheSummaryAll(
            _onlineCacheStats?.cachedBookChapters ?? 0,
            _onlineCacheStats?.cachedComicChapters ?? 0,
            _onlineCacheStats?.cachedVideoEpisodes ?? 0,
            _onlineCacheStats?.cachedAudioTracks ?? 0,
            _formatBytes(_onlineCacheStats?.totalBytes ?? 0),
          ),
          trailing: ModernPillButton(
            key: const Key('settings_clear_online_cache_btn'),
            label: l10n.settingsOnlineCacheClearBtn,
            compact: true,
            loading: _clearingOnlineCache,
            variant: ModernButtonVariant.subtleDanger,
            onPressed: _clearingOnlineCache ? null : _chooseCacheToClear,
          ),
        ),
        const _SoftInsetDivider(),
        _buildWebDavSyncBlock(l10n, pal, settings),
      ],
    );
  }

  WebDavSyncSettings _currentDraftWebDav(AppSettings settings) {
    return settings.webDavSyncSettings.copyWith(
      serverUrl: _webDavUrlController.text.trim(),
      username: _webDavUserController.text.trim(),
      password: _webDavPassController.text,
      remoteDir: _webDavDirController.text.trim().isEmpty
          ? '/MediaNook'
          : _webDavDirController.text.trim(),
    );
  }

  Widget _buildWebDavSyncBlock(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    final dav = settings.webDavSyncSettings;
    final notifier = ref.read(appSettingsProvider.notifier);
    final proxy = settings.videoScraperSettings.httpProxy;
    final followSys = settings.onlineSourceSettings.followSystemProxy;

    return Padding(
      key: const Key('settings_webdav_section'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(AppIcons.cloudSync, size: 17, color: pal.accentText),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.webDavSectionTitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.webDavSectionSubtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: pal.textTertiary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ToggleSwitch(
                key: const Key('settings_webdav_enable_toggle'),
                checked: dav.enabled,
                onChanged: (v) => notifier.updateWebDavSyncSettings(
                  _currentDraftWebDav(settings).copyWith(enabled: v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.webDavServerUrlLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SizedBox(
                      height: 36,
                      child: TextBox(
                        key: const Key('settings_webdav_url_input'),
                        controller: _webDavUrlController,
                        placeholder: 'https://dav.example.com/dav/',
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: _softInputDecoration(pal),
                        onSubmitted: (_) => notifier.updateWebDavSyncSettings(
                          _currentDraftWebDav(settings),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 180,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.webDavRemoteDirLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SizedBox(
                      height: 36,
                      child: TextBox(
                        key: const Key('settings_webdav_dir_input'),
                        controller: _webDavDirController,
                        placeholder: '/MediaNook',
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: _softInputDecoration(pal),
                        onSubmitted: (_) => notifier.updateWebDavSyncSettings(
                          _currentDraftWebDav(settings),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.webDavUsernameLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SizedBox(
                      height: 36,
                      child: TextBox(
                        key: const Key('settings_webdav_user_input'),
                        controller: _webDavUserController,
                        placeholder: 'user@example.com',
                        unfocusedColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        decoration: _softInputDecoration(pal),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.webDavPasswordLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: TextBox(
                              key: const Key('settings_webdav_pass_input'),
                              controller: _webDavPassController,
                              obscureText: _webDavObscurePass,
                              placeholder: '••••••••',
                              unfocusedColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              decoration: _softInputDecoration(pal),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ModernIconButton(
                          icon: AppIcons.eye,
                          subtleBackground: true,
                          active: !_webDavObscurePass,
                          onPressed: () => setState(
                            () => _webDavObscurePass = !_webDavObscurePass,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ToggleSwitch(
                    key: const Key('settings_webdav_auto_toggle'),
                    checked: dav.autoSyncOnStartup,
                    onChanged: (v) => notifier.updateWebDavSyncSettings(
                      _currentDraftWebDav(settings)
                          .copyWith(autoSyncOnStartup: v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.webDavAutoSyncLabel,
                    style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                  ),
                ],
              ),
              ModernPillButton(
                key: const Key('settings_webdav_test_btn'),
                label: l10n.webDavTestBtn,
                compact: true,
                loading: _webDavTesting,
                variant: ModernButtonVariant.subtle,
                onPressed: _webDavTesting || _webDavSyncing
                    ? null
                    : () async {
                        final draft = _currentDraftWebDav(settings);
                        await notifier.updateWebDavSyncSettings(draft);
                        setState(() {
                          _webDavTesting = true;
                          _webDavStatusMessage = null;
                        });
                        try {
                          await ref
                              .read(webDavSyncServiceProvider)
                              .testConnection(
                                draft,
                                httpProxy: proxy,
                                followSystemProxy: followSys,
                              );
                          if (!mounted) return;
                          setState(() {
                            _webDavStatusOk = true;
                            _webDavStatusMessage = l10n.webDavTestSuccess;
                          });
                        } catch (e) {
                          if (!mounted) return;
                          setState(() {
                            _webDavStatusOk = false;
                            _webDavStatusMessage = l10n.webDavTestFailed('$e');
                          });
                        } finally {
                          if (mounted) setState(() => _webDavTesting = false);
                        }
                      },
              ),
              ModernPillButton(
                key: const Key('settings_webdav_sync_btn'),
                icon: AppIcons.refresh,
                label: _webDavSyncing
                    ? l10n.webDavSyncingLabel
                    : l10n.webDavSyncNowBtn,
                compact: true,
                loading: _webDavSyncing,
                variant: ModernButtonVariant.subtle,
                onPressed: _webDavSyncing || _webDavTesting
                    ? null
                    : () async {
                        final draft = _currentDraftWebDav(settings);
                        await notifier.updateWebDavSyncSettings(draft);
                        setState(() {
                          _webDavSyncing = true;
                          _webDavStatusMessage = null;
                        });
                        try {
                          final res = await ref
                              .read(webDavSyncServiceProvider)
                              .syncNow(
                                draft,
                                httpProxy: proxy,
                                followSystemProxy: followSys,
                              );
                          final summary = [
                            l10n.webDavSyncSuccess(
                              res.appliedFromRemote,
                              res.pushedToRemote,
                            ),
                            if (res.unresolved > 0)
                              l10n.webDavUnresolved(res.unresolved),
                          ].join(' ');
                          await notifier.updateWebDavSyncSettings(
                            draft.copyWith(
                              enabled: true,
                              lastSyncedAtMs:
                                  res.syncedAt.millisecondsSinceEpoch,
                              lastSyncSummary: summary,
                            ),
                          );
                          if (!mounted) return;
                          setState(() {
                            _webDavStatusOk = true;
                            _webDavStatusMessage = summary;
                          });
                        } catch (e) {
                          if (!mounted) return;
                          setState(() {
                            _webDavStatusOk = false;
                            _webDavStatusMessage = l10n.webDavSyncFailed('$e');
                          });
                        } finally {
                          if (mounted) setState(() => _webDavSyncing = false);
                        }
                      },
              ),
            ],
          ),
          if (_webDavStatusMessage != null ||
              dav.lastSyncSummary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _webDavStatusMessage ?? l10n.webDavLastSynced(dav.lastSyncSummary),
              key: const Key('settings_webdav_status_text'),
              style: TextStyle(
                fontSize: 12,
                color: _webDavStatusMessage != null
                    ? (_webDavStatusOk ? pal.success : pal.danger)
                    : pal.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _commitCoverCacheLimitMb(int mb) async {
    await ref.read(appSettingsProvider.notifier).setCoverCacheMaxSizeMb(mb);
    if (mb > 0) {
      await ref
          .read(coverStorageProvider)
          .enforceCacheSizeLimit(mb * 1024 * 1024);
      ref.read(coverCacheVersionProvider.notifier).bump();
    }
  }

  Widget _buildCoverCacheLimitSliderRow(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    final maxIdx = _coverCacheLimitStopsMb.length - 1;
    final persistedIdx = _coverCacheStopIndexForMb(settings.coverCacheMaxSizeMb);
    final activeIdx =
        (_coverCacheDragIndex?.round() ?? persistedIdx).clamp(0, maxIdx);
    final activeMb = _coverCacheLimitStopsMb[activeIdx];
    final activeLabel = _formatCoverCacheLimitMb(activeMb, l10n);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadii.smAll,
                ),
                alignment: Alignment.center,
                child: Icon(AppIcons.image, size: 17, color: pal.accentText),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.coverCacheLimitTitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.coverCacheLimitSubtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: pal.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                key: const Key('settings_cover_cache_limit_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadii.fullAll,
                  border: Border.all(
                    color: pal.accent.withValues(alpha: pal.isDark ? 0.28 : 0.18),
                  ),
                ),
                child: Text(
                  activeLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.accentText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 48, top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Slider(
                  key: const Key('settings_cover_cache_limit_slider'),
                  value: (_coverCacheDragIndex ?? persistedIdx.toDouble())
                      .clamp(0.0, maxIdx.toDouble()),
                  min: 0,
                  max: maxIdx.toDouble(),
                  divisions: maxIdx,
                  label: activeLabel,
                  onChangeStart: (v) {
                    setState(() {
                      _draggingCoverCache = true;
                      _coverCacheDragIndex = v;
                    });
                  },
                  onChanged: (v) {
                    final idx = v.round().clamp(0, maxIdx);
                    setState(() => _coverCacheDragIndex = idx.toDouble());
                    if (!_draggingCoverCache) {
                      _commitCoverCacheLimitMb(_coverCacheLimitStopsMb[idx]);
                    }
                  },
                  onChangeEnd: (v) {
                    final idx = v.round().clamp(0, maxIdx);
                    setState(() {
                      _draggingCoverCache = false;
                      _coverCacheDragIndex = null;
                    });
                    _commitCoverCacheLimitMb(_coverCacheLimitStopsMb[idx]);
                  },
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final tickLabel in [
                      '128 MB',
                      '512 MB',
                      '1 GB',
                      '2 GB',
                      l10n.coverCacheUnlimited,
                    ])
                      Text(
                        tickLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: pal.textTertiary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showDiagnosticLogsDialog(AppLocalizations l10n) async {
    final host = ref.read(desktopHostServiceProvider);
    final logText = await host.readRecentLogTail();
    if (!mounted) return;
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) {
        final pal = ctx.palette;
        final display = logText.trim().isEmpty ? l10n.settingsLogsEmpty : logText;
        return ModernModalDialog(
          maxWidth: 660,
          icon: AppIcons.document,
          title: l10n.settingsLogsDialogTitle,
          subtitle: host.logFilePath.isNotEmpty ? host.logFilePath : null,
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pal.surface2,
                borderRadius: AppRadii.smAll,
                border: Border.all(color: pal.borderSubtle),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  display,
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 11.5,
                    height: 1.45,
                    color: pal.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          actions: [
            if (logText.trim().isNotEmpty)
              ModernPillButton(
                key: const Key('settings_logs_copy_btn'),
                icon: AppIcons.copy,
                label: l10n.settingsLogsCopyBtn,
                variant: ModernButtonVariant.subtle,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: logText));
                  if (!mounted) return;
                  showModernToast(
                    context,
                    title: l10n.settingsLogsDialogTitle,
                    message: l10n.settingsLogsCopiedToast,
                    severity: ModernToastSeverity.success,
                  );
                },
              ),
            ModernPillButton(
              label: l10n.close,
              variant: ModernButtonVariant.primary,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );
  }

  Future<void> _runUpdateCheck(
    AppLocalizations l10n,
    AppSettings settings,
  ) async {
    setState(() {
      _checkingUpdate = true;
      _updateStatusMessage = null;
      _updateStatusIsError = false;
    });
    try {
      final result = await ref.read(desktopHostServiceProvider).checkForUpdate(
            currentVersion: kAppVersion,
            source: kAppRepositorySlug,
            httpProxy: settings.videoScraperSettings.httpProxy,
            followSystemProxy: settings.onlineSourceSettings.followSystemProxy,
          );
      if (!mounted) return;
      setState(() {
        _lastUpdateResult = result;
        _updateStatusIsError = false;
        _updateStatusMessage = result.hasUpdate
            ? l10n.settingsUpdateAvailable(
                result.latestVersion,
                result.currentVersion,
              )
            : l10n.settingsUpdateUpToDate(result.currentVersion);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lastUpdateResult = null;
        _updateStatusIsError = true;
        _updateStatusMessage = l10n.settingsUpdateFailed('$e');
      });
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Widget _buildAboutSection(
    AppLocalizations l10n,
    AppPalette pal,
    AppSettings settings,
  ) {
    final desktopHost = ref.watch(desktopHostServiceProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsSection(
          title: l10n.settingsAbout,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const AppBrandIcon(size: 48, withShadow: true),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MediaNook v$kAppVersion',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: pal.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.aboutDescription,
                          style: TextStyle(
                            fontSize: 13,
                            color: pal.textSecondary,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: pal.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                l10n.settingsAboutLicenseBadge(kAppLicenseName),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: pal.accentText,
                                ),
                              ),
                            ),
                            ModernPillButton(
                              key: const Key('settings_about_github_btn'),
                              icon: AppIcons.openExternal,
                              label: l10n.settingsAboutGithubBtn,
                              compact: true,
                              variant: ModernButtonVariant.subtle,
                              onPressed: () => unawaited(
                                desktopHost.openExternalUrl(kAppRepositoryUrl),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const _SoftInsetDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsAboutDisclaimerTitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.settingsAboutDisclaimerBody,
                    style: TextStyle(
                      fontSize: 12,
                      color: pal.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SettingsSection(
          key: const Key('settings_diagnostics_section'),
          title: l10n.settingsDiagnosticsSectionTitle,
          children: [
            _SettingsRow(
              icon: AppIcons.document,
              title: l10n.settingsDiagnosticsLogTitle,
              subtitle: desktopHost.logFilePath.isNotEmpty
                  ? desktopHost.logFilePath
                  : l10n.settingsDiagnosticsLogSubtitle,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ModernPillButton(
                    key: const Key('settings_view_logs_btn'),
                    icon: AppIcons.eye,
                    label: l10n.settingsViewLogsBtn,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () => unawaited(_showDiagnosticLogsDialog(l10n)),
                  ),
                  ModernPillButton(
                    key: const Key('settings_open_logs_btn'),
                    icon: AppIcons.folderOpen,
                    label: l10n.settingsOpenLogsFolderBtn,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () => unawaited(desktopHost.openLogsFolder()),
                  ),
                ],
              ),
            ),
            const _SoftInsetDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(AppIcons.cloudSync, size: 16, color: pal.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.settingsUpdateTitle,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: pal.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.settingsUpdateSubtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: pal.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ModernPillButton(
                        key: const Key('settings_check_update_btn'),
                        icon: AppIcons.refresh,
                        label: _checkingUpdate
                            ? l10n.settingsCheckingUpdate
                            : l10n.settingsCheckUpdateBtn,
                        compact: true,
                        loading: _checkingUpdate,
                        variant: ModernButtonVariant.subtle,
                        onPressed: _checkingUpdate
                            ? null
                            : () => unawaited(_runUpdateCheck(l10n, settings)),
                      ),
                    ],
                  ),
                  if (_updateStatusMessage != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _updateStatusMessage!,
                            key: const Key('settings_update_status_text'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: _updateStatusIsError
                                  ? pal.danger
                                  : (_lastUpdateResult?.hasUpdate == true
                                      ? pal.accent
                                      : pal.success),
                            ),
                          ),
                        ),
                        if (_lastUpdateResult?.hasUpdate == true &&
                            _lastUpdateResult?.releaseUrl != null) ...[
                          const SizedBox(width: 8),
                          ModernPillButton(
                            key: const Key('settings_update_open_release_btn'),
                            icon: AppIcons.openExternal,
                            label: l10n.settingsUpdateOpenReleaseBtn,
                            compact: true,
                            variant: ModernButtonVariant.primary,
                            onPressed: () => unawaited(
                              desktopHost.openExternalUrl(
                                _lastUpdateResult!.releaseUrl!,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class _SettingsNavTile extends StatefulWidget {
  const _SettingsNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SettingsNavTile> createState() => _SettingsNavTileState();
}

class _SettingsNavTileState extends State<_SettingsNavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          margin: const EdgeInsets.only(bottom: 4),
          decoration: BoxDecoration(
            color: widget.selected
                ? pal.accentSoft
                : (_hovered ? pal.surface2 : Colors.transparent),
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 17,
                color: widget.selected ? pal.accentText : pal.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                    color: widget.selected ? pal.accentText : pal.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoftInsetDivider extends StatelessWidget {
  const _SoftInsetDivider();

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(height: 1, color: pal.borderSubtle),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: pal.textTertiary,
              letterSpacing: 0.3,
            ),
          ),
        ),
        Container(
          decoration: skyGlassCardDecoration(
            isDark: pal.isDark,
            radius: AppRadii.md,
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: pal.accentSoft,
              borderRadius: AppRadii.smAll,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: pal.accentText),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12,
                      color: pal.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 14),
            trailing!,
          ],
        ],
      ),
    );
  }
}
