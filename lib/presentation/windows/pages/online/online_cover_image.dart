import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/providers/app_providers.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';

/// Small bounded in-memory LRU cache for online cover images fetched with
/// custom HTTP headers / Referer / proxy via [OnlineSourceService].
final class OnlineCoverMemoryCache {
  OnlineCoverMemoryCache._();

  static const int _maxEntries = 100;
  static final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();

  static Uint8List? get(String url) {
    final hit = _cache.remove(url);
    if (hit != null) {
      _cache[url] = hit;
    }
    return hit;
  }

  static void put(String url, Uint8List bytes) {
    if (bytes.isEmpty) return;
    _cache.remove(url);
    _cache[url] = bytes;
    while (_cache.length > _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  static void clear() => _cache.clear();
}

/// Header-aware, proxy-aware, LRU-cached network cover widget backed by
/// [onlineSourceServiceProvider.fetchImageBytes] (zero direct `dart:io` in UI).
class OnlineCoverImage extends ConsumerStatefulWidget {
  const OnlineCoverImage({
    super.key,
    required this.url,
    this.headers = const {},
    this.mediaType = MediaType.book,
    this.fit = BoxFit.cover,
    this.iconSize = 28,
    this.onLoadedBytes,
  });

  final String? url;
  final Map<String, String> headers;
  final MediaType mediaType;
  final BoxFit fit;
  final double iconSize;
  final ValueChanged<Uint8List>? onLoadedBytes;

  @override
  ConsumerState<OnlineCoverImage> createState() => _OnlineCoverImageState();
}

class _OnlineCoverImageState extends ConsumerState<OnlineCoverImage> {
  Uint8List? _bytes;
  String? _loadedUrl;

  int _requestGen = 0;

  @override
  void initState() {
    super.initState();
    _kickLoad();
  }

  @override
  void didUpdateWidget(covariant OnlineCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urlChanged = oldWidget.url?.trim() != widget.url?.trim();
    final headersChanged = !mapEquals(oldWidget.headers, widget.headers);
    if (urlChanged || (_bytes == null && headersChanged)) {
      _kickLoad();
    }
  }

  void _kickLoad() {
    final url = widget.url?.trim() ?? '';
    if (url.isEmpty) {
      _requestGen++;
      _bytes = null;
      _loadedUrl = null;
      return;
    }
    final cached = OnlineCoverMemoryCache.get(url);
    if (cached != null) {
      _bytes = cached;
      _loadedUrl = url;
      return;
    }
    _bytes = null;
    _loadedUrl = url;
    final gen = ++_requestGen;
    unawaited(_fetch(url, gen));
  }

  Future<void> _fetch(String url, int gen) async {
    try {
      final proxy = ref
          .read(appSettingsProvider)
          .asData
          ?.value
          .videoScraperSettings
          .httpProxy;
      final bytes = await ref.read(onlineSourceServiceProvider).fetchImageBytes(
            url: url,
            headers: widget.headers,
            httpProxy: proxy,
          );
      if (!mounted || _loadedUrl != url || gen != _requestGen) return;
      if (bytes != null && bytes.isNotEmpty) {
        OnlineCoverMemoryCache.put(url, bytes);
        setState(() => _bytes = bytes);
        widget.onLoadedBytes?.call(bytes);
      }
    } catch (_) {}
  }

  IconData _fallbackIcon() => switch (widget.mediaType) {
        MediaType.book => AppIcons.bookFilled,
        MediaType.comic => AppIcons.comicFilled,
        MediaType.video => AppIcons.videoFilled,
        MediaType.audio => AppIcons.audioFilled,
      };

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(context),
      );
    }
    return _placeholder(context);
  }

  Widget _placeholder(BuildContext context) {
    final pal = context.palette;
    return Container(
      color: pal.surface2,
      alignment: Alignment.center,
      child: Icon(
        _fallbackIcon(),
        size: widget.iconSize,
        color: pal.accent.withValues(alpha: 0.65),
      ),
    );
  }
}
