import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/audio_player/audio_playback_controller.dart';
import '../../../application/library/media_item_actions.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/datasources/desktop_host_service.dart';
import '../../../domain/entities/book_collection.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'library_organization_dialogs.dart';
import 'modern_ui.dart';
import 'video_scrape_dialog.dart';

/// Reliable desktop right-click wrapper backed directly by [Listener] on
/// [kSecondaryMouseButton] instead of `GestureDetector.onSecondaryTapUp`,
/// bypassing `GestureArena` contention with surrounding `GridView`/`ListView`
/// scrollables and tolerating slight high-DPI pointer micro-movement.
class RightClickDetector extends StatefulWidget {
  const RightClickDetector({
    super.key,
    required this.onRightClick,
    required this.child,
  });

  final ValueChanged<Offset> onRightClick;
  final Widget child;

  @override
  State<RightClickDetector> createState() => _RightClickDetectorState();
}

class _RightClickDetectorState extends State<RightClickDetector> {
  Offset? _downGlobalPos;
  int? _downPointer;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.buttons == kSecondaryMouseButton) {
          _downPointer = event.pointer;
          _downGlobalPos = event.position;
        }
      },
      onPointerUp: (event) {
        if (_downPointer == event.pointer && _downGlobalPos != null) {
          final delta = (event.position - _downGlobalPos!).distance;
          _downPointer = null;
          _downGlobalPos = null;
          if (delta <= 20.0) {
            widget.onRightClick(event.position);
          }
        }
      },
      onPointerCancel: (event) {
        if (_downPointer == event.pointer) {
          _downPointer = null;
          _downGlobalPos = null;
        }
      },
      child: widget.child,
    );
  }
}

class _ContextMenuAction {
  const _ContextMenuAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isDividerBefore = false,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isDividerBefore;
  final bool isDestructive;
}

Future<void> showContinueMenu(
  BuildContext context, Offset position, VoidCallback open, VoidCallback dismiss,
) {
  final l = AppLocalizations.of(context);
  return _showFloatingContextMenu(
    context: context,
    globalPosition: position,
    actions: [
      _ContextMenuAction(icon: AppIcons.play, label: l.homeContinueResume, onPressed: open),
      _ContextMenuAction(icon: AppIcons.close, label: l.continueHide, onPressed: dismiss),
    ],
  );
}

Future<void> _showFloatingContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required List<_ContextMenuAction> actions,
}) async {
  const menuWidth = 228.0;
  final estimatedHeight = actions.length * 38.0 + 28.0;

  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'DismissContextMenu',
    barrierColor: Colors.transparent,
    transitionDuration: AppDurations.fast,
    pageBuilder: (dialogCtx, _, _) {
      final pal = dialogCtx.palette;
      final screen = MediaQuery.sizeOf(dialogCtx);
      final left = math.max(
        8.0,
        math.min(globalPosition.dx, screen.width - menuWidth - 8.0),
      );
      final top = math.max(
        8.0,
        math.min(globalPosition.dy, screen.height - estimatedHeight - 8.0),
      );

      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => Navigator.of(dialogCtx).pop(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: menuWidth,
            child: ClipRRect(
              borderRadius: AppRadii.mdAll,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: pal.elevatedSurface,
                    borderRadius: AppRadii.mdAll,
                    border: Border.all(color: pal.borderHover),
                    boxShadow: pal.overlayShadow(),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final action in actions) ...[
                        if (action.isDividerBefore)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Container(
                              height: 1,
                              color: pal.borderSubtle,
                            ),
                          ),
                        _ContextMenuRow(
                          action: action,
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            action.onPressed();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: AppDurations.curve),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: anim, curve: AppDurations.curve),
        ),
        child: child,
      ),
    ),
  );
}

class _ContextMenuRow extends StatefulWidget {
  const _ContextMenuRow({
    required this.action,
    required this.onTap,
  });

  final _ContextMenuAction action;
  final VoidCallback onTap;

  @override
  State<_ContextMenuRow> createState() => _ContextMenuRowState();
}

class _ContextMenuRowState extends State<_ContextMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final destructive = widget.action.isDestructive;
    final hoverBg = destructive
        ? pal.danger.withValues(alpha: 0.14)
        : pal.surface2;
    final iconColor = destructive
        ? pal.danger
        : (_hovered ? pal.accentText : pal.textSecondary);
    final labelColor = destructive ? pal.danger : pal.textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          height: 35,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : Colors.transparent,
            borderRadius: AppRadii.smAll,
          ),
          child: Row(
            children: [
              Icon(widget.action.icon, size: 15.5, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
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

/// Displays a modern frosted right-click context menu at [globalPosition]
/// (clamped inside window bounds) for any book, comic, or video item.
Future<void> showMediaItemContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
  required Offset globalPosition,
  required VoidCallback onOpen,
  ({IconData icon, String label, VoidCallback onPressed})? extraAction,
}) async {
  final l10n = AppLocalizations.of(context);
  final actions = <_ContextMenuAction>[
    _ContextMenuAction(
      icon: entry.item.mediaType == MediaType.video ||
              entry.item.mediaType == MediaType.audio
          ? AppIcons.play
          : AppIcons.book,
      label: entry.item.mediaType == MediaType.video
          ? l10n.playVideo
          : (entry.item.mediaType == MediaType.audio
              ? l10n.audioPlayNow
              : l10n.uiOpen2),
      onPressed: onOpen,
    ),
    _ContextMenuAction(
      icon: AppIcons.windowMultiple,
      label: (entry.item.mediaType == MediaType.video ||
              entry.item.mediaType == MediaType.audio)
          ? l10n.openInDetachedPlayer
          : l10n.openInNewWindow,
      onPressed: () {
        final role = (entry.item.mediaType == MediaType.video ||
                entry.item.mediaType == MediaType.audio)
            ? DetachedWindowRole.player
            : DetachedWindowRole.reader;
        ref.read(desktopHostServiceProvider).openDetachedWindow(
              DetachedWindowLaunchSpec(
                role: role,
                itemUuid: entry.item.uuid,
              ),
            );
      },
    ),
    if (entry.item.mediaType == MediaType.book ||
        entry.item.mediaType == MediaType.comic)
      _ContextMenuAction(
        icon: AppIcons.layoutTwoCol,
        label: l10n.openSideBySideReader,
        onPressed: () {
          _showSideBySidePickerDialog(
            context: context,
            ref: ref,
            primaryEntry: entry,
          );
        },
      ),
    if (entry.item.mediaType == MediaType.audio) ...[
      _ContextMenuAction(
        icon: AppIcons.playRegular,
        label: l10n.audioPlayNext,
        onPressed: () async {
          final chapters = await ref
              .read(mediaLibraryRepositoryProvider)
              .getChaptersForItem(entry.item.uuid);
          final tracks =
              AudioPlaybackController.buildTracksForItem(entry, chapters);
          await ref
              .read(audioPlaybackProvider.notifier)
              .enqueueTracks(tracks, playNext: true);
          if (context.mounted) {
            showModernToast(
              context,
              title: l10n.audioPlayNext,
              message: l10n.audioAddedToQueueToast,
              severity: ModernToastSeverity.success,
            );
          }
        },
      ),
      _ContextMenuAction(
        icon: AppIcons.queue,
        label: l10n.audioAddToQueue,
        onPressed: () async {
          final chapters = await ref
              .read(mediaLibraryRepositoryProvider)
              .getChaptersForItem(entry.item.uuid);
          final tracks =
              AudioPlaybackController.buildTracksForItem(entry, chapters);
          await ref.read(audioPlaybackProvider.notifier).enqueueTracks(tracks);
          if (context.mounted) {
            showModernToast(
              context,
              title: l10n.audioAddToQueue,
              message: l10n.audioAddedToQueueToast,
              severity: ModernToastSeverity.success,
            );
          }
        },
      ),
    ],
    if (entry.item.mediaType == MediaType.video &&
        entry.item.subType == MediaSubType.videoSingle)
      _ContextMenuAction(
        icon: AppIcons.openExternal,
        label: l10n.playExternal,
        onPressed: () async {
          final customPath =
              ref.read(appSettingsProvider).asData?.value.customVideoPlayerPath;
          final nativePath = ref
              .read(mediaFileSourceProvider)
              .resolveNativePath(entry.sourceRootPath, entry.item.relativePath);
          try {
            await ref.read(externalPlayerLauncherProvider).launchVideo(
                  nativePath,
                  customPlayerExecutable: customPath,
                );
          } catch (e) {
            if (!context.mounted) return;
            showModernToast(
              context,
              title: l10n.playExternal,
              message: l10n.errorOpenExternalPlayer('$e'),
              severity: ModernToastSeverity.error,
            );
          }
        },
      ),
    _ContextMenuAction(
      icon: AppIcons.tag,
      label: l10n.organizeItemAction,
      isDividerBefore: true,
      onPressed: () {
        showItemOrganizationDialog(
          context: context,
          ref: ref,
          entry: entry,
        );
      },
    ),
    if (entry.item.mediaType == MediaType.video)
      _ContextMenuAction(
        icon: AppIcons.cloudSync,
        label: l10n.scrapeMatchMetadata,
        onPressed: () {
          showVideoScrapeDialog(
            context: context,
            ref: ref,
            entry: entry,
          );
        },
      ),
    _ContextMenuAction(
      icon: AppIcons.image,
      label: l10n.changeCoverImage,
      isDividerBefore: entry.item.mediaType != MediaType.video,
      onPressed: () {
        pickAndApplyCustomCover(
          context: context,
          ref: ref,
          entry: entry,
        );
      },
    ),
    _ContextMenuAction(
      icon: AppIcons.edit,
      label: l10n.editMetadata,
      onPressed: () {
        showEditMediaMetadataDialog(
          context: context,
          ref: ref,
          entry: entry,
        );
      },
    ),
    _ContextMenuAction(
      icon: AppIcons.info,
      label: l10n.viewMetadata,
      onPressed: () {
        showMediaMetadataDialog(
          context: context,
          ref: ref,
          entry: entry,
        );
      },
    ),
    _ContextMenuAction(
      icon: AppIcons.folderOpen,
      label: l10n.revealInExplorer,
      onPressed: () {
        ref.read(mediaItemActionsProvider).revealInFolder(entry);
      },
    ),
    if (extraAction != null)
      _ContextMenuAction(
        icon: extraAction.icon,
        label: extraAction.label,
        isDividerBefore: true,
        onPressed: extraAction.onPressed,
      ),
    _ContextMenuAction(
      icon: AppIcons.prohibited,
      label: l10n.removeFromIndex,
      isDividerBefore: true,
      isDestructive: true,
      onPressed: () {
        confirmAndExcludeMediaItem(
          context: context,
          ref: ref,
          entry: entry,
        );
      },
    ),
  ];

  await _showFloatingContextMenu(
    context: context,
    globalPosition: globalPosition,
    actions: actions,
  );
}

/// Displays a right-click context menu for a grouped Collection card.
Future<void> showBookCollectionContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required BookCollectionWithItems collectionWithItems,
  required Offset globalPosition,
  required VoidCallback onOpen,
}) async {
  final l10n = AppLocalizations.of(context);
  final firstVolume = collectionWithItems.items.firstOrNull;

  final actions = <_ContextMenuAction>[
    _ContextMenuAction(
      icon: AppIcons.collection,
      label: l10n.openCollection,
      onPressed: onOpen,
    ),
    if (firstVolume != null)
      _ContextMenuAction(
        icon: AppIcons.image,
        label: l10n.changeCoverImage,
        isDividerBefore: true,
        onPressed: () {
          pickAndApplyCustomCover(
            context: context,
            ref: ref,
            entry: firstVolume,
          );
        },
      ),
    _ContextMenuAction(
      icon: AppIcons.edit,
      label: l10n.renameCollection,
      isDividerBefore: firstVolume == null,
      onPressed: () => _showCollectionRenameDialog(
        context: context,
        ref: ref,
        col: collectionWithItems,
      ),
    ),
    if (firstVolume != null)
      _ContextMenuAction(
        icon: AppIcons.folderOpen,
        label: l10n.revealInExplorer,
        onPressed: () {
          ref.read(mediaItemActionsProvider).revealInFolder(firstVolume);
        },
      ),
    _ContextMenuAction(
      icon: AppIcons.delete,
      label: l10n.dissolveCollection,
      isDividerBefore: true,
      isDestructive: true,
      onPressed: () => _confirmCollectionDissolve(
        context: context,
        ref: ref,
        col: collectionWithItems,
      ),
    ),
  ];

  await _showFloatingContextMenu(
    context: context,
    globalPosition: globalPosition,
    actions: actions,
  );
}

Future<void> _showCollectionRenameDialog({
  required BuildContext context,
  required WidgetRef ref,
  required BookCollectionWithItems col,
}) async {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController(text: col.collection.title);

  Future<void> submit(BuildContext ctx) async {
    final next = controller.text.trim();
    if (next.isEmpty) return;
    Navigator.of(ctx).pop();
    await ref.read(bookCollectionRepositoryProvider).renameCollection(
          collectionUuid: col.collection.uuid,
          newTitle: next,
        );
  }

  await showModernModalDialog<void>(
    context: context,
    builder: (ctx) => ModernModalDialog(
      title: l10n.renameCollection,
      icon: AppIcons.edit,
      maxWidth: 420,
      content: SizedBox(
        height: 40,
        child: TextBox(
          controller: controller,
          placeholder: l10n.collectionNamePlaceholder,
          maxLines: 1,
          autofocus: true,
          unfocusedColor: Colors.transparent,
          highlightColor: Colors.transparent,
          decoration: modernInputDecoration(ctx.palette),
          onSubmitted: (_) => submit(ctx),
        ),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
        ModernPillButton(
          label: l10n.save,
          variant: ModernButtonVariant.primary,
          onPressed: () => submit(ctx),
        ),
      ],
    ),
  );
  controller.dispose();
}

Future<void> _confirmCollectionDissolve({
  required BuildContext context,
  required WidgetRef ref,
  required BookCollectionWithItems col,
}) async {
  final l10n = AppLocalizations.of(context);
  final ok = await showModernModalDialog<bool>(
    context: context,
    builder: (ctx) => ModernModalDialog(
      title: l10n.dissolveCollection,
      icon: AppIcons.delete,
      maxWidth: 420,
      content: Text(
        l10n.dissolveCollectionConfirm(col.collection.title),
        style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        ModernPillButton(
          label: l10n.confirm,
          variant: ModernButtonVariant.danger,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  if (ok == true) {
    await ref
        .read(bookCollectionRepositoryProvider)
        .softDeleteCollection(col.collection.uuid);
  }
}

/// Opens the native Windows image picker and updates the custom preview cover
/// for [entry].
Future<void> pickAndApplyCustomCover({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  const typeGroup = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
  );
  final file = await openFile(acceptedTypeGroups: const [typeGroup]);
  if (file == null) return;

  try {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    await ref.read(mediaItemActionsProvider).updateCustomCover(entry, bytes);
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    showModernToast(
      context,
      title: l10n.coverUpdated,
      message: l10n.customCoverSavedMsg(entry.item.title),
      severity: ModernToastSeverity.success,
    );
  } catch (e) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    showModernToast(
      context,
      title: l10n.failedToUpdateCover,
      message: e.toString(),
      severity: ModernToastSeverity.error,
    );
  }
}

/// Shows a modal dialog to manually edit an item's title, author, and summary.
/// Saved edits are locked in `media_items.user_edited_fields` so subsequent
/// library rescans preserve them automatically.
Future<bool> showEditMediaMetadataDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  final l10n = AppLocalizations.of(context);
  final item = entry.item;
  final titleCtrl = TextEditingController(text: item.title);
  final authorCtrl = TextEditingController(text: item.author ?? '');
  final summaryCtrl = TextEditingController(text: item.summary ?? '');
  var saved = false;
  var resetRequested = false;

  await showModernModalDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) {
        final pal = ctx.palette;
        final softInput = WidgetStateProperty.resolveWith<BoxDecoration>(
          (states) => BoxDecoration(
            color: states.isFocused ? pal.surface1 : pal.surface2,
            borderRadius: AppRadii.smAll,
            border: Border.all(
              color: states.isFocused
                  ? pal.accent.withValues(alpha: 0.6)
                  : pal.borderSubtle,
              width: 1,
            ),
          ),
        );
        final canSubmit = titleCtrl.text.trim().isNotEmpty;

        Future<void> submit() async {
          if (!canSubmit) return;
          saved = true;
          Navigator.of(ctx).pop();
        }

        return ModernModalDialog(
          title: l10n.editMetadataTitle,
          subtitle: l10n.editMetadataPersistHint,
          icon: AppIcons.edit,
          maxWidth: 480,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.editMetadataTitleLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: TextBox(
                  controller: titleCtrl,
                  maxLines: 1,
                  autofocus: true,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: softInput,
                  onChanged: (_) => setDlgState(() {}),
                  onSubmitted: (_) => submit(),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.editMetadataAuthorLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: TextBox(
                  controller: authorCtrl,
                  maxLines: 1,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: softInput,
                  placeholder: l10n.editMetadataAuthorPlaceholder,
                  onSubmitted: (_) => submit(),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.editMetadataSummaryLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextBox(
                controller: summaryCtrl,
                minLines: 4,
                maxLines: 7,
                unfocusedColor: Colors.transparent,
                highlightColor: Colors.transparent,
                decoration: softInput,
                placeholder: l10n.editMetadataSummaryPlaceholder,
              ),
            ],
          ),
          actions: [
            if (item.userEditedFields.isNotEmpty)
              ModernPillButton(
                label: l10n.editMetadataResetBtn,
                variant: ModernButtonVariant.ghost,
                onPressed: () {
                  resetRequested = true;
                  Navigator.of(ctx).pop();
                },
              ),
            ModernPillButton(
              label: l10n.cancel,
              variant: ModernButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            ModernPillButton(
              label: l10n.save,
              variant: ModernButtonVariant.primary,
              onPressed: canSubmit ? submit : null,
            ),
          ],
        );
      },
    ),
  );

  final nextTitle = titleCtrl.text.trim();
  final nextAuthor = authorCtrl.text.trim();
  final nextSummary = summaryCtrl.text.trim();
  titleCtrl.dispose();
  authorCtrl.dispose();
  summaryCtrl.dispose();

  if (resetRequested) {
    await ref.read(mediaLibraryRepositoryProvider).updateItemMetadata(
          mediaItemUuid: item.uuid,
          resetUserEditedFields: true,
        );
    if (context.mounted) {
      showModernToast(
        context,
        title: l10n.editMetadata,
        message: l10n.editMetadataResetToast,
        severity: ModernToastSeverity.info,
      );
    }
    return true;
  }

  if (saved && nextTitle.isNotEmpty) {
    await ref.read(mediaItemActionsProvider).saveManualMetadata(
          mediaItemUuid: item.uuid,
          title: nextTitle,
          author: nextAuthor,
          summary: nextSummary,
        );
    if (context.mounted) {
      showModernToast(
        context,
        title: l10n.editMetadata,
        message: l10n.editMetadataSavedToast,
        severity: ModernToastSeverity.success,
      );
    }
    return true;
  }
  return false;
}

/// Prompts for confirmation and excludes a single work from MediaNook's index
/// without touching local disk files or excluding sibling files in its folder.
Future<bool> confirmAndExcludeMediaItem({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showModernModalDialog<bool>(
    context: context,
    builder: (ctx) => ModernModalDialog(
      title: l10n.removeFromIndexConfirmTitle,
      icon: AppIcons.prohibited,
      maxWidth: 440,
      content: Text(
        l10n.removeFromIndexConfirmBody(entry.item.title),
        style: TextStyle(
          fontSize: 13.5,
          height: 1.5,
          color: ctx.palette.textSecondary,
        ),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        ModernPillButton(
          label: l10n.removeFromIndex,
          variant: ModernButtonVariant.danger,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  await ref.read(mediaItemActionsProvider).excludeFromIndex(entry);
  if (context.mounted) {
    showModernToast(
      context,
      title: l10n.removeFromIndex,
      message: l10n.removeFromIndexSuccessToast(entry.item.title),
      severity: ModernToastSeverity.info,
    );
  }
  return true;
}

/// Shows a modern structured metadata detail modal for [entry].
Future<void> showMediaMetadataDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  final wantEdit = await showModernModalDialog<bool>(
    context: context,
    builder: (ctx) => _MediaMetadataDialog(entry: entry),
  );
  if (wantEdit == true && context.mounted) {
    await showEditMediaMetadataDialog(
      context: context,
      ref: ref,
      entry: entry,
    );
  }
}

class _MediaMetadataDialog extends ConsumerStatefulWidget {
  const _MediaMetadataDialog({required this.entry});

  final MediaItemWithProgress entry;

  @override
  ConsumerState<_MediaMetadataDialog> createState() =>
      _MediaMetadataDialogState();
}

class _MediaMetadataDialogState extends ConsumerState<_MediaMetadataDialog> {
  late Future<MediaDetailMetadata> _metaFuture;

  @override
  void initState() {
    super.initState();
    _metaFuture =
        ref.read(mediaItemActionsProvider).loadMetadata(widget.entry);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final item = widget.entry.item;
    final coverBytes = item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(item.coverCacheKey!)).asData?.value
        : null;

    return ModernModalDialog(
      title: l10n.metadataDetails,
      icon: AppIcons.info,
      maxWidth: 560,
      content: FutureBuilder<MediaDetailMetadata>(
        future: _metaFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 180,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ModernSkeletonBox(width: 132, height: 180, radius: AppRadii.md),
                  SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ModernSkeletonBox(width: 220, height: 18, radius: AppRadii.xs),
                        SizedBox(height: 14),
                        ModernSkeletonBox(width: 160, height: 12, radius: AppRadii.xs),
                        SizedBox(height: 10),
                        ModernSkeletonBox(width: 260, height: 12, radius: AppRadii.xs),
                        SizedBox(height: 10),
                        ModernSkeletonBox(width: 200, height: 12, radius: AppRadii.xs),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final meta = snapshot.data;
          if (meta == null) {
            return Text(l10n.unableToLoadMetadata);
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 132,
                    height: 188,
                    decoration: BoxDecoration(
                      borderRadius: AppRadii.mdAll,
                      boxShadow: pal.restingShadow(),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: coverBytes != null
                        ? Image.memory(coverBytes, fit: BoxFit.cover)
                        : Container(
                            color: pal.accentSoft,
                            alignment: Alignment.center,
                            child: Icon(
                              AppIcons.image,
                              size: 32,
                              color: pal.accentText,
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  ModernPillButton(
                    label: l10n.changeCover,
                    icon: AppIcons.image,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () async {
                      await pickAndApplyCustomCover(
                        context: context,
                        ref: ref,
                        entry: widget.entry,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(width: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meta.title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: pal.textPrimary,
                        letterSpacing: -0.25,
                      ),
                    ),
                    if (meta.originalTitle != null &&
                        meta.originalTitle!.isNotEmpty &&
                        meta.originalTitle != meta.title) ...[
                      const SizedBox(height: 3),
                      Text(
                        meta.originalTitle!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (meta.authors.isNotEmpty)
                      _MetaFieldRow(
                        label: l10n.author,
                        value: meta.authors.join(' / '),
                      ),
                    if (meta.publisher != null)
                      _MetaFieldRow(
                        label: l10n.publisher,
                        value: meta.publisher!,
                      ),
                    if (meta.publishDate != null)
                      _MetaFieldRow(
                        label: l10n.date,
                        value: meta.publishDate!,
                      ),
                    if (meta.year != null)
                      _MetaFieldRow(
                        label: l10n.year,
                        value: '${meta.year}',
                      ),
                    if (meta.rating != null && meta.rating! > 0)
                      _MetaFieldRow(
                        label: l10n.rating,
                        value: '★ ${meta.rating!.toStringAsFixed(1)}',
                      ),
                    if (meta.language != null)
                      _MetaFieldRow(
                        label: l10n.language,
                        value: meta.language!,
                      ),
                    if (meta.subjects.isNotEmpty)
                      _MetaFieldRow(
                        label: l10n.subjects,
                        value: meta.subjects.join(' · '),
                      ),
                    _MetaFieldRow(
                      label: l10n.format,
                      value: _formatSubType(meta.subType, l10n),
                    ),
                    _MetaFieldRow(
                      label: l10n.size2,
                      value: _formatBytes(meta.fileSize),
                    ),
                    _MetaFieldRow(
                      label: l10n.modified,
                      value: _formatDateTime(meta.modifiedAt),
                    ),
                    _MetaFieldRow(
                      label: l10n.location,
                      value: meta.nativePath,
                      copyable: true,
                    ),
                    if (meta.description != null &&
                        meta.description!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.summary,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: pal.surface2,
                          borderRadius: AppRadii.smAll,
                          border: Border.all(color: pal.borderSubtle),
                        ),
                        child: SelectableText(
                          meta.description!,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.55,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
      actions: [
        ModernPillButton(
          icon: AppIcons.edit,
          label: l10n.editMetadata,
          variant: ModernButtonVariant.subtle,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        ModernPillButton(
          icon: AppIcons.folderOpen,
          label: l10n.revealInExplorer,
          variant: ModernButtonVariant.subtle,
          onPressed: () {
            ref.read(mediaItemActionsProvider).revealInFolder(widget.entry);
          },
        ),
        ModernPillButton(
          label: l10n.close,
          variant: ModernButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }

  String _formatSubType(MediaSubType sub, AppLocalizations l10n) => switch (sub) {
        MediaSubType.epub => l10n.subTypeEpub,
        MediaSubType.mobi => l10n.subTypeMobi,
        MediaSubType.azw3 => l10n.subTypeAzw3,
        MediaSubType.txt => l10n.subTypeTxt,
        MediaSubType.pdf => l10n.subTypePdf,
        MediaSubType.comicSingle => l10n.singleComic,
        MediaSubType.comicSeries => l10n.multiChapterComic,
        MediaSubType.videoSingle => l10n.singleVideo,
        MediaSubType.videoCollection => l10n.videoSeries,
        MediaSubType.audioSingle => l10n.singleAudio,
        MediaSubType.audioAlbum => l10n.audioAlbum,
      };

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '-';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}

class _MetaFieldRow extends StatelessWidget {
  const _MetaFieldRow({
    required this.label,
    required this.value,
    this.copyable = false,
  });

  final String label;
  final String value;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(
              label,
              style: TextStyle(
                color: pal.textTertiary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                fontSize: 12.5,
                color: pal.textPrimary,
              ),
            ),
          ),
          if (copyable)
            ModernIconButton(
              icon: AppIcons.document,
              size: 24,
              iconSize: 13,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
              },
            ),
        ],
      ),
    );
  }
}

Future<void> _showSideBySidePickerDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress primaryEntry,
}) async {
  final l10n = AppLocalizations.of(context);
  final allItems = await ref.read(mediaLibraryRepositoryProvider).getAllActiveItems();
  final candidates = allItems
      .where(
        (e) =>
            e.item.uuid != primaryEntry.item.uuid &&
            (e.item.mediaType == MediaType.book ||
                e.item.mediaType == MediaType.comic),
      )
      .toList();
  if (!context.mounted) return;
  final searchCtrl = TextEditingController();

  try {
    final chosen = await showModernModalDialog<MediaItemWithProgress>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? candidates
              : candidates
                  .where(
                    (e) =>
                        e.item.title.toLowerCase().contains(q) ||
                        (e.item.author?.toLowerCase().contains(q) ?? false),
                  )
                  .toList();
          return ModernModalDialog(
            icon: AppIcons.layoutTwoCol,
            title: l10n.sideBySidePickSecondTitle,
            subtitle: l10n.sideBySidePickSecondHint,
            maxWidth: 500,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextBox(
                  controller: searchCtrl,
                  placeholder: l10n.searchPlaceholder,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                  onChanged: (_) => setDlgState(() {}),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Center(
                            child: Text(
                              l10n.emptyLibraryTitle,
                              style: TextStyle(color: pal.textSecondary),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              Container(height: 1, color: pal.borderSubtle),
                          itemBuilder: (_, idx) {
                            final item = filtered[idx];
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => Navigator.of(ctx).pop(item),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        item.item.mediaType == MediaType.comic
                                            ? AppIcons.comic
                                            : AppIcons.book,
                                        size: 15,
                                        color: pal.accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          item.item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: pal.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.subtle,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          );
        },
      ),
    );
    if (chosen == null || !context.mounted) return;
    final host = ref.read(desktopHostServiceProvider);
    await host.openDetachedWindow(
      DetachedWindowLaunchSpec(
        role: DetachedWindowRole.reader,
        itemUuid: primaryEntry.item.uuid,
        side: DetachedWindowSide.leftHalf,
      ),
    );
    await host.openDetachedWindow(
      DetachedWindowLaunchSpec(
        role: DetachedWindowRole.reader,
        itemUuid: chosen.item.uuid,
        side: DetachedWindowSide.rightHalf,
      ),
    );
  } finally {
    searchCtrl.dispose();
  }
}
