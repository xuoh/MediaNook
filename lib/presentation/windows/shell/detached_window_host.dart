import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../../../application/audio_player/audio_playback_controller.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/datasources/desktop_host_service.dart';
import '../../../domain/entities/media_chapter.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../pages/audio_player/audio_now_playing_page.dart';
import '../pages/book_reader/pdf_reader_page.dart';
import '../pages/book_reader/reflow_reader_page.dart';
import '../pages/comic_reader/comic_reader_page.dart';
import '../pages/video_player/video_player_page.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/modern_ui.dart';
import '../widgets/sky_glass_background.dart';
import 'custom_title_bar.dart';
import 'window_geometry_guard.dart';

/// Root host for an independent detached reader or player desktop sub-window.
/// Shares the live SQLite WAL database while persisting its own per-role window
/// bounds independently of the main library shell.
class DetachedWindowHost extends ConsumerStatefulWidget {
  const DetachedWindowHost({
    super.key,
    required this.spec,
  });

  final DetachedWindowLaunchSpec spec;

  @override
  ConsumerState<DetachedWindowHost> createState() => _DetachedWindowHostState();
}

class _DetachedWindowHostState extends ConsumerState<DetachedWindowHost> {
  MediaItemWithProgress? _entry;
  List<MediaChapter> _chapters = const [];
  bool _loading = true;
  bool _audioStarted = false;
  ListenerId? _windowListenerId;
  Timer? _boundsSaveDebounce;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _attachBoundsPersistence();
    unawaited(_loadTarget());
  }

  void _attachBoundsPersistence() {
    if (_isWidgetTest) return;
    final win = WindowManager.instance.getCurrent();
    if (win == null) return;
    _windowListenerId = win.addListener((event) {
      if (event is WindowResizedEvent ||
          event is WindowMaximizedEvent ||
          event is WindowRestoredEvent) {
        _boundsSaveDebounce?.cancel();
        _boundsSaveDebounce = Timer(const Duration(milliseconds: 400), () {
          if (!mounted || activeVideoPipMode.value) return;
          final cur = WindowManager.instance.getCurrent();
          if (cur == null) return;
          final isMax = cur.isMaximized;
          final isMin = cur.isMinimized;
          final isFs = cur.isFullScreen;
          if (isMin || isFs) return;

          final view = View.maybeOf(context);
          final screenW = view != null
              ? (view.display.size.width / view.display.devicePixelRatio)
              : 1920.0;
          final screenH = view != null
              ? (view.display.size.height / view.display.devicePixelRatio)
              : 1080.0;
          final curSize = Size(
            cur.size.width.toDouble(),
            cur.size.height.toDouble(),
          );
          if (isPersistableNormalWindowSize(
            size: curSize,
            isMaximized: isMax,
            isMinimized: isMin,
            isFullScreen: isFs,
            isPip: activeVideoPipMode.value,
            logicalScreenWidth: screenW,
            logicalScreenHeight: screenH,
            minWidth: 540.0,
            minHeight: 420.0,
          )) {
            lastNormalWindowSize.value = curSize;
          }
          final fallback = widget.spec.role == DetachedWindowRole.player
              ? const Size(1120, 680)
              : const Size(920, 860);
          final saveSize = lastNormalWindowSize.value ?? fallback;
          unawaited(
            ref.read(storageModeServiceProvider).saveWindowBounds(
                  width: saveSize.width,
                  height: saveSize.height,
                  isMaximized: isMax,
                  windowKey: widget.spec.role.value,
                ),
          );
        });
      }
    });
  }

  @override
  void dispose() {
    _boundsSaveDebounce?.cancel();
    if (_windowListenerId != null) {
      WindowManager.instance.getCurrent()?.removeListener(_windowListenerId!);
    }
    super.dispose();
  }

  Future<void> _loadTarget() async {
    try {
      final lib = ref.read(mediaLibraryRepositoryProvider);
      final entry = await lib.getItemByUuid(widget.spec.itemUuid);
      final chapters = entry != null
          ? await lib.getChaptersForItem(entry.item.uuid)
          : const <MediaChapter>[];
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _chapters = chapters;
        _loading = false;
      });
      if (entry != null &&
          entry.item.mediaType == MediaType.audio &&
          !_audioStarted) {
        _audioStarted = true;
        unawaited(ref.read(audioPlaybackProvider.notifier).playItem(entry));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    if (_loading) {
      return const SkyGlassBackground(
        child: Center(child: ProgressRing()),
      );
    }

    final entry = _entry;
    if (entry == null) {
      return SkyGlassBackground(
        child: Column(
          children: [
            CustomTitleBar(title: 'MediaNook', leading: const SizedBox.shrink()),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.warning, size: 32, color: pal.textTertiary),
                    const SizedBox(height: 12),
                    Text(
                      l10n.detachedWindowNotFound,
                      style: TextStyle(color: pal.textSecondary, fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    ModernPillButton(
                      label: l10n.close,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () =>
                          WindowManager.instance.getCurrent()?.close(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final item = entry.item;
    switch (item.mediaType) {
      case MediaType.book:
        if (item.subType == MediaSubType.pdf) {
          return PdfReaderPage(entry: entry);
        }
        return ReflowReaderPage(entry: entry);

      case MediaType.comic:
        final safeIdx = _chapters.isEmpty
            ? 0
            : widget.spec.chapterIndex.clamp(0, _chapters.length - 1);
        return ComicReaderPage(
          entry: entry,
          chapters: _chapters,
          initialChapterIndex: safeIdx,
        );

      case MediaType.video:
        final playlist = _chapters.isNotEmpty
            ? [
                for (final ch in _chapters)
                  VideoPlaylistItem(
                    title: ch.title,
                    relativePath: ch.relativePath,
                    chapterUuid: ch.uuid,
                    season: ch.seasonNumber,
                    seasonName: ch.seasonName,
                    episode: ch.episodeNumber,
                    stillKey: ch.coverCacheKey,
                    badge: ch.episodeNumber != null
                        ? 'E${ch.episodeNumber}'
                        : '${ch.sortIndex + 1}',
                  ),
              ]
            : [
                VideoPlaylistItem(
                  title: item.title,
                  relativePath: item.relativePath,
                ),
              ];
        final safeIdx = widget.spec.chapterIndex.clamp(0, playlist.length - 1);
        return VideoPlayerPage(
          entry: entry,
          playlist: playlist,
          initialIndex: safeIdx,
        );

      case MediaType.audio:
        return const AudioNowPlayingPage();
    }
  }
}
