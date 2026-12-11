import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/app_providers.dart';
import '../../../application/book_reader/bookmarks_provider.dart';
import '../../../domain/entities/reading_progress.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/book_collection.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'desktop_horizontal_scroll.dart';

class CommandPaletteAction {
  const CommandPaletteAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onExecute,
    this.shortcutHint,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onExecute;
  final String? shortcutHint;
}

enum _PaletteScope {
  all,
  book,
  comic,
  video,
  audio,
  collection,
  action,
  bookmark;

  String labelOf(AppLocalizations l10n) => switch (this) {
    _PaletteScope.all => l10n.all,
    _PaletteScope.book => l10n.mediaTypeBook,
    _PaletteScope.comic => l10n.mediaTypeComic,
    _PaletteScope.video => l10n.mediaTypeVideo,
    _PaletteScope.audio => l10n.mediaTypeAudio,
    _PaletteScope.collection => l10n.cpScopeCollections,
    _PaletteScope.action => l10n.cpScopeActions,
    _PaletteScope.bookmark => l10n.cpExcerpts,
  };
}

sealed class _PaletteRow {
  const _PaletteRow();
}

final class _PaletteHeaderRow extends _PaletteRow {
  const _PaletteHeaderRow(this.label, this.count);
  final String label;
  final int count;
}

final class _PaletteEntryRow extends _PaletteRow {
  const _PaletteEntryRow({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.onActivate,
    this.trailingBadge,
    this.coverCacheKey,
    this.isSquareCover = false,
    this.progressRatio = 0.0,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onActivate;
  final String? trailingBadge;
  final String? coverCacheKey;
  final bool isSquareCover;
  final double progressRatio;
}

/// Formats a [MediaSubType] into a crisp user-facing label (never raw snake_case).
String formatMediaSubTypeLabel(
  MediaSubType subType, [
  AppLocalizations? l10n,
]) =>
    switch (subType) {
      MediaSubType.pdf => 'PDF',
      MediaSubType.epub => 'EPUB',
      MediaSubType.mobi => 'MOBI',
      MediaSubType.azw3 => 'AZW3',
      MediaSubType.txt => 'TXT',
      MediaSubType.comicSingle => l10n?.cpSubTypeComicSingle ?? 'One-shot',
      MediaSubType.comicSeries => l10n?.cpSubTypeComicSeries ?? 'Series',
      MediaSubType.videoSingle => l10n?.cpSubTypeVideoSingle ?? 'Movie',
      MediaSubType.videoCollection =>
        l10n?.cpSubTypeVideoCollection ?? 'Series',
      MediaSubType.audioSingle => l10n?.cpSubTypeAudioSingle ?? 'Single',
      MediaSubType.audioAlbum => l10n?.cpSubTypeAudioAlbum ?? 'Album',
    };

/// Sky-Glass Spotlight/Raycast-style `Ctrl+K` Command Palette for instant search
/// across library items (with cached cover thumbnails & scope filters),
/// collections, and quick actions.
Future<void> showCommandPalette({
  required BuildContext context,
  required List<MediaItemWithProgress> items,
  required List<BookCollectionWithItems> collections,
  required List<CommandPaletteAction> actions,
  required ValueChanged<MediaItemWithProgress> onOpenItem,
  required ValueChanged<BookCollectionWithItems> onOpenCollection,
  ValueChanged<BookmarkSearchHit>? onOpenBookmark,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.24),
    transitionDuration: const Duration(milliseconds: 170),
    pageBuilder: (ctx, anim, secAnim) => _CommandPaletteDialog(
      items: items,
      collections: collections,
      actions: actions,
      onOpenItem: onOpenItem,
      onOpenCollection: onOpenCollection,
      onOpenBookmark: onOpenBookmark,
    ),
    transitionBuilder: (ctx, anim, secAnim, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _CommandPaletteDialog extends ConsumerStatefulWidget {
  const _CommandPaletteDialog({
    required this.items,
    required this.collections,
    required this.actions,
    required this.onOpenItem,
    required this.onOpenCollection,
    this.onOpenBookmark,
  });

  final List<MediaItemWithProgress> items;
  final List<BookCollectionWithItems> collections;
  final List<CommandPaletteAction> actions;
  final ValueChanged<MediaItemWithProgress> onOpenItem;
  final ValueChanged<BookCollectionWithItems> onOpenCollection;
  final ValueChanged<BookmarkSearchHit>? onOpenBookmark;

  @override
  ConsumerState<_CommandPaletteDialog> createState() =>
      _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends ConsumerState<_CommandPaletteDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final FocusNode _keyboardFocusNode = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();
  String _query = '';
  _PaletteScope _scope = _PaletteScope.all;
  int _selectedIdx = 0;
  bool _activating = false;

  void _activate(_PaletteEntryRow entry) {
    if (_activating) return;
    _activating = true;
    entry.onActivate();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _keyboardFocusNode.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  bool _matchesScope(MediaType type) => switch (_scope) {
    _PaletteScope.all => true,
    _PaletteScope.book => type == MediaType.book,
    _PaletteScope.comic => type == MediaType.comic,
    _PaletteScope.video => type == MediaType.video,
    _PaletteScope.audio => type == MediaType.audio,
    _PaletteScope.collection ||
    _PaletteScope.action ||
    _PaletteScope.bookmark => false,
  };

  List<_PaletteRow> _buildRows(BuildContext context, AppPalette p) {
    final l10n = AppLocalizations.of(context);
    final q = _query.trim().toLowerCase();
    final rows = <_PaletteRow>[];

    // 1. Matching media items
    if (_scope != _PaletteScope.collection && _scope != _PaletteScope.action) {
      final matchedAll = widget.items.where((e) {
        if (!_matchesScope(e.item.mediaType)) return false;
        if (q.isEmpty) return true;
        final it = e.item;
        return it.title.toLowerCase().contains(q) ||
            (it.originalTitle?.toLowerCase().contains(q) ?? false) ||
            (it.author?.toLowerCase().contains(q) ?? false) ||
            (it.publisher?.toLowerCase().contains(q) ?? false) ||
            (it.summary?.toLowerCase().contains(q) ?? false);
      }).toList();

      final limit = _scope == _PaletteScope.all
          ? (q.isEmpty ? 8 : 14)
          : (q.isEmpty ? 16 : 24);
      final matchedItems = matchedAll.take(limit).toList();

      if (matchedItems.isNotEmpty) {
        rows.add(
          _PaletteHeaderRow(l10n.commandPaletteItemsGroup, matchedAll.length),
        );
        for (final entry in matchedItems) {
          final (icon, color) = switch (entry.item.mediaType) {
            MediaType.book => (AppIcons.book, const Color(0xFF3B82F6)),
            MediaType.comic => (AppIcons.comic, const Color(0xFF8B5CF6)),
            MediaType.video => (AppIcons.video, const Color(0xFFF59E0B)),
            MediaType.audio => (AppIcons.audio, const Color(0xFF10B981)),
          };
          final badge = formatMediaSubTypeLabel(entry.item.subType, l10n);
          final ratio = entry.progress?.progressRatio ?? 0.0;
          final pct = (ratio * 100).round();
          final subParts = <String>[
            if (entry.item.author != null &&
                entry.item.author!.trim().isNotEmpty)
              entry.item.author!.trim()
            else if (entry.item.originalTitle != null &&
                entry.item.originalTitle!.trim().isNotEmpty)
              entry.item.originalTitle!.trim(),
            if (entry.item.year != null && entry.item.year! > 0)
              '${entry.item.year}',
            if (entry.item.rating != null && entry.item.rating! > 0)
              '★ ${entry.item.rating!.toStringAsFixed(1)}',
            if (entry.item.publisher != null &&
                entry.item.publisher!.trim().isNotEmpty &&
                q.isNotEmpty &&
                entry.item.publisher!.toLowerCase().contains(q))
              entry.item.publisher!.trim(),
            if (q.isNotEmpty &&
                !entry.item.title.toLowerCase().contains(q) &&
                (entry.item.summary?.toLowerCase().contains(q) ?? false)) ...[
              () {
                final raw =
                    entry.item.summary!.replaceAll(RegExp(r'\s+'), ' ').trim();
                final hit = raw.toLowerCase().indexOf(q);
                final s = (hit - 14).clamp(0, raw.length);
                final e = (hit + q.length + 34).clamp(s, raw.length);
                return '${s > 0 ? '…' : ''}${raw.substring(s, e)}${e < raw.length ? '…' : ''}';
              }(),
            ],
            if (pct > 0) '$pct%',
          ];
          rows.add(
            _PaletteEntryRow(
              title: entry.item.title,
              subtitle: subParts.isEmpty ? null : subParts.join(' · '),
              icon: icon,
              iconColor: color,
              trailingBadge: badge,
              coverCacheKey: entry.item.coverCacheKey,
              isSquareCover: entry.item.mediaType == MediaType.audio,
              progressRatio: ratio,
              onActivate: () {
                Navigator.of(context).pop();
                widget.onOpenItem(entry);
              },
            ),
          );
        }
      }
    }

    final openBookmark = widget.onOpenBookmark;
    if (openBookmark != null &&
        (_scope == _PaletteScope.bookmark ||
            (_scope == _PaletteScope.all && q.isNotEmpty))) {
      final hits =
          ref.watch(bookmarkSearchProvider(q)).asData?.value ?? const [];
      if (hits.isNotEmpty) {
        rows.add(_PaletteHeaderRow(l10n.cpExcerpts, hits.length));
        for (final hit in hits.take(_scope == _PaletteScope.all ? 8 : 80)) {
          final note = hit.bookmark;
          rows.add(
            _PaletteEntryRow(
              title: [
                hit.workTitle,
                if (note.title.isNotEmpty) note.title,
              ].join(' · '),
              subtitle: note.excerpt,
              icon: AppIcons.bookmark,
              iconColor: p.accent,
              onActivate: () {
                Navigator.of(context).pop();
                openBookmark(hit);
              },
            ),
          );
        }
      }
    }

    // 2. Matching collections
    if (_scope == _PaletteScope.all || _scope == _PaletteScope.collection) {
      final matchedColsAll = widget.collections.where((c) {
        if (q.isEmpty) return true;
        return c.collection.title.toLowerCase().contains(q);
      }).toList();
      final matchedCols = matchedColsAll
          .take(_scope == _PaletteScope.collection ? 20 : (q.isEmpty ? 4 : 6))
          .toList();

      if (matchedCols.isNotEmpty) {
        rows.add(
          _PaletteHeaderRow(
            l10n.commandPaletteCollectionsGroup,
            matchedColsAll.length,
          ),
        );
        for (final col in matchedCols) {
          final colType = col.items.isNotEmpty
              ? col.items.first.item.mediaType
              : col.collection.mediaType;
          final countLabel = switch (colType) {
            MediaType.video => l10n.bcCountVideo(col.items.length),
            MediaType.comic => l10n.bcCountComic(col.items.length),
            MediaType.audio => l10n.bcCountAudio(col.items.length),
            MediaType.book => l10n.cpCollectionCountBooks(col.items.length),
          };
          rows.add(
            _PaletteEntryRow(
              title: col.collection.title,
              subtitle: countLabel,
              icon: AppIcons.collection,
              iconColor: p.accent,
              coverCacheKey: col.effectiveCoverKey,
              isSquareCover: colType == MediaType.audio,
              trailingBadge: l10n.cpCollectionBadge,
              onActivate: () {
                Navigator.of(context).pop();
                widget.onOpenCollection(col);
              },
            ),
          );
        }
      }
    }

    // 3. Quick actions
    if (_scope == _PaletteScope.all || _scope == _PaletteScope.action) {
      final matchedActions = widget.actions.where((a) {
        if (q.isEmpty) return true;
        return a.label.toLowerCase().contains(q);
      }).toList();

      if (matchedActions.isNotEmpty) {
        rows.add(
          _PaletteHeaderRow(
            l10n.commandPaletteActionsGroup,
            matchedActions.length,
          ),
        );
        for (final act in matchedActions) {
          rows.add(
            _PaletteEntryRow(
              title: act.label,
              icon: act.icon,
              iconColor: p.textSecondary,
              trailingBadge: act.shortcutHint,
              onActivate: () {
                Navigator.of(context).pop();
                act.onExecute();
              },
            ),
          );
        }
      }
    }

    return rows;
  }

  void _handleKey(KeyEvent event, List<_PaletteEntryRow> entries) {
    if (event is! KeyDownEvent) return;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final scopes = _PaletteScope.values;
      final next = (scopes.indexOf(_scope) + 1) % scopes.length;
      setState(() {
        _scope = scopes[next];
        _selectedIdx = 0;
      });
      _focusNode.requestFocus();
      return;
    }
    if (entries.isEmpty) return;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _selectedIdx = (_selectedIdx + 1) % entries.length);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selectedIdx = (_selectedIdx - 1 + entries.length) % entries.length,
      );
    } else if (event.logicalKey == LogicalKeyboardKey.enter) {
      final target = entries[_selectedIdx.clamp(0, entries.length - 1)];
      _activate(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final maxW = math.min(screenSize.width - 48, 700.0).clamp(440.0, 700.0);
    final maxH = math.min(screenSize.height * 0.72, 600.0).clamp(360.0, 600.0);

    final rows = _buildRows(context, p);
    final selectableEntries = rows.whereType<_PaletteEntryRow>().toList();
    final safeIdx = selectableEntries.isEmpty
        ? 0
        : _selectedIdx.clamp(0, selectableEntries.length - 1);

    const paletteRadius = BorderRadius.all(Radius.circular(20));
    final panelGradient = p.isDark
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xE0161D2C), Color(0xEC111622)],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xEAF3F9FF), Color(0xF5FFFFFF)],
          );

    return Align(
      alignment: const Alignment(0, -0.26),
      child: KeyboardListener(
        focusNode: _keyboardFocusNode,
        onKeyEvent: (e) => _handleKey(e, selectableEntries),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: paletteRadius,
                boxShadow: [
                  BoxShadow(
                    color: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.10),
                    blurRadius: 44,
                    spreadRadius: 2,
                    offset: const Offset(0, 16),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.16),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: paletteRadius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: panelGradient,
                      borderRadius: paletteRadius,
                      border: Border.all(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.13)
                            : p.accent.withValues(alpha: 0.22),
                        width: 1.1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // ---- Search Header Input ----
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: p.accentSoft,
                                  borderRadius: AppRadii.smAll,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  AppIcons.search,
                                  size: 17,
                                  color: p.accent,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextBox(
                                  key: const Key('command_palette_input'),
                                  controller: _controller,
                                  focusNode: _focusNode,
                                  placeholder: l10n.commandPalettePlaceholder,
                                  decoration: WidgetStateProperty.all(
                                    const BoxDecoration(
                                      color: Colors.transparent,
                                    ),
                                  ),
                                  unfocusedColor: Colors.transparent,
                                  highlightColor: Colors.transparent,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w500,
                                    color: p.textPrimary,
                                  ),
                                  onChanged: (v) => setState(() {
                                    _query = v;
                                    _selectedIdx = 0;
                                  }),
                                  onSubmitted: (_) {
                                    if (selectableEntries.isNotEmpty) {
                                      _activate(selectableEntries[safeIdx]);
                                    }
                                  },
                                ),
                              ),
                              if (_query.isNotEmpty) ...[
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () {
                                      _controller.clear();
                                      setState(() {
                                        _query = '';
                                        _selectedIdx = 0;
                                      });
                                      _focusNode.requestFocus();
                                    },
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: p.surface2,
                                        borderRadius: AppRadii.fullAll,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        AppIcons.close,
                                        size: 13,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surface2.withValues(alpha: 0.8),
                                  borderRadius: AppRadii.xsAll,
                                  border: Border.all(color: p.borderSubtle),
                                ),
                                child: Text(
                                  'ESC',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ---- Scope Filter Pills ----
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                          child: DesktopHorizontalScrollView(
                            arrowSize: 26,
                            arrowInset: 2,
                            fadeWidth: 32,
                            fadeColor: p.elevatedSurface,
                            minStep: 180,
                            wheelWithoutShift: true,
                            child: Row(
                              children: [
                                for (final scope in _PaletteScope.values) ...[
                                  _ScopeChip(
                                    label: scope.labelOf(l10n),
                                    selected: _scope == scope,
                                    onTap: () => setState(() {
                                      _scope = scope;
                                      _selectedIdx = 0;
                                    }),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ],
                            ),
                          ),
                        ),

                        Container(height: 1, color: p.borderSubtle),

                        // ---- Results List ----
                        if (selectableEntries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  AppIcons.search,
                                  size: 28,
                                  color: p.textTertiary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.commandPaletteNoResults,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Flexible(
                            child: ListView.builder(
                              controller: _scrollCtrl,
                              shrinkWrap: true,
                              padding:
                                  const EdgeInsets.fromLTRB(10, 8, 10, 10),
                              itemCount: rows.length,
                              itemBuilder: (context, index) {
                                final row = rows[index];
                                if (row is _PaletteHeaderRow) {
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      12,
                                      5,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          row.label,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.3,
                                            color: p.textTertiary,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${row.count}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: p.textTertiary
                                                .withValues(alpha: 0.75),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                final entry = row as _PaletteEntryRow;
                                final entryIndex =
                                    selectableEntries.indexOf(entry);
                                final selected = entryIndex == safeIdx;
                                return _PaletteResultTile(
                                  entry: entry,
                                  selected: selected,
                                  onHover: () {
                                    if (_selectedIdx != entryIndex) {
                                      setState(
                                        () => _selectedIdx = entryIndex,
                                      );
                                    }
                                  },
                                );
                              },
                            ),
                          ),

                        // ---- Keyboard Hint Footer ----
                        Container(height: 1, color: p.borderSubtle),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 9,
                          ),
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.03)
                              : p.accent.withValues(alpha: 0.035),
                          child: Row(
                            children: [
                              _KeyHint(keys: '↑↓', label: l10n.cpHintSelect),
                              const SizedBox(width: 14),
                              _KeyHint(keys: 'Enter', label: l10n.cpHintOpen),
                              const SizedBox(width: 14),
                              _KeyHint(keys: 'Tab', label: l10n.cpHintSwitchTab),
                              const Spacer(),
                              Text(
                                l10n.cpShowingCount(selectableEntries.length),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: p.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
          decoration: BoxDecoration(
            color: selected
                ? p.accent
                : p.surface2.withValues(alpha: p.isDark ? 0.7 : 0.9),
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: selected ? p.accent : p.borderSubtle,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.keys, required this.label});
  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
          decoration: BoxDecoration(
            color: p.surface2,
            borderRadius: AppRadii.xsAll,
            border: Border.all(color: p.borderSubtle),
          ),
          child: Text(
            keys,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: p.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: p.textTertiary),
        ),
      ],
    );
  }
}

class _PaletteResultTile extends ConsumerWidget {
  const _PaletteResultTile({
    required this.entry,
    required this.selected,
    required this.onHover,
  });

  final _PaletteEntryRow entry;
  final bool selected;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final coverBytes = entry.coverCacheKey != null
        ? ref.watch(coverBytesProvider(entry.coverCacheKey!)).asData?.value
        : null;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(),
      child: GestureDetector(
        onTap: entry.onActivate,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8.5),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : Colors.transparent,
            borderRadius: AppRadii.mdAll,
            border: Border.all(
              color: selected
                  ? p.accent.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              // Mini cover thumbnail or crisp icon badge
              ClipRRect(
                borderRadius: AppRadii.xsAll,
                child: SizedBox(
                  width: entry.isSquareCover ? 38 : 34,
                  height: entry.isSquareCover ? 38 : 46,
                  child: hasCover
                      ? Image.memory(
                          coverBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : Container(
                          color: entry.iconColor.withValues(alpha: 0.14),
                          alignment: Alignment.center,
                          child: Icon(
                            entry.icon,
                            size: 17,
                            color: entry.iconColor,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? p.accentText : p.textPrimary,
                      ),
                    ),
                    if (entry.subtitle != null &&
                        entry.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        entry.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.progressRatio > 0.01) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 44,
                  child: ClipRRect(
                    borderRadius: AppRadii.fullAll,
                    child: Container(
                      height: 4,
                      color: p.surface3,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: entry.progressRatio.clamp(0.06, 1.0),
                        child: Container(color: p.accent),
                      ),
                    ),
                  ),
                ),
              ],
              if (entry.trailingBadge != null &&
                  entry.trailingBadge!.isNotEmpty) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.5,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? p.accent.withValues(alpha: 0.14)
                        : p.surface2,
                    borderRadius: AppRadii.fullAll,
                  ),
                  child: Text(
                    entry.trailingBadge!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: selected ? p.accentText : p.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
