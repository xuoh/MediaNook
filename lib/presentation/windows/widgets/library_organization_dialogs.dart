import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/library_organization.dart';
import '../../../domain/entities/media_enums.dart';
import '../../../domain/entities/media_item.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Parses `#RRGGBB` / `#AARRGGBB` hex colors safely with accent fallback.
Color parseTagHexColor(String hex, Color fallback) {
  final clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) {
    final v = int.tryParse('FF$clean', radix: 16);
    if (v != null) return Color(v);
  } else if (clean.length == 8) {
    final v = int.tryParse(clean, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

String shelfStatusLabel(ShelfStatus status, AppLocalizations l10n) =>
    switch (status) {
      ShelfStatus.unread => l10n.shelfStatusUnread,
      ShelfStatus.reading => l10n.shelfStatusReading,
      ShelfStatus.completed => l10n.shelfStatusCompleted,
      ShelfStatus.onHold => l10n.shelfStatusOnHold,
    };

/// Opens a unified Sky-Glass modal for editing an item's shelf status,
/// personal star rating (1–5), audio sub-category (Music / Audiobook), and tags.
Future<void> showItemOrganizationDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaItemWithProgress entry,
}) async {
  final l10n = AppLocalizations.of(context);
  final item = entry.item;
  var status = resolveEffectiveShelfStatus(entry);
  var userRating = item.userRating;
  var audioCategory = item.audioCategory;
  final selectedTags = List<String>.of(item.tags);
  final newTagController = TextEditingController();
  var pickedColor = kDefaultTagColorPalette.first;
  var saving = false;

  try {
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dlgRef, _) {
          final pal = ctx.palette;
          final allTags = dlgRef.watch(mediaTagsStreamProvider).asData?.value ??
              const <MediaTag>[];

          return StatefulBuilder(
            builder: (ctx, setModalState) {
              Future<void> addInlineTag() async {
                final clean = newTagController.text.trim();
                if (clean.isEmpty) return;
                await dlgRef.read(libraryOrganizationRepositoryProvider).upsertTag(
                      name: clean,
                      colorHex: pickedColor,
                    );
                setModalState(() {
                  if (!selectedTags
                      .any((t) => t.toLowerCase() == clean.toLowerCase())) {
                    selectedTags.add(clean);
                  }
                  newTagController.clear();
                });
              }

              return ModernModalDialog(
                icon: AppIcons.tag,
                title: l10n.organizeItemAction,
                subtitle: item.title,
                maxWidth: 520,
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.shelfStatusLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ModernSegmentedControl<ShelfStatus>(
                        key: const Key('organize_shelf_status_segment'),
                        value: status,
                        compact: true,
                        onChanged: (v) => setModalState(() => status = v),
                        options: [
                          for (final s in ShelfStatus.values)
                            ModernOption(
                              value: s,
                              label: shelfStatusLabel(s, l10n),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            l10n.userRatingLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: pal.textSecondary,
                            ),
                          ),
                          const Spacer(),
                          if (userRating > 0)
                            ModernPillButton(
                              label: l10n.userRatingClear,
                              compact: true,
                              variant: ModernButtonVariant.ghost,
                              onPressed: () =>
                                  setModalState(() => userRating = 0),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var star = 1; star <= 5; star++)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  key: Key('organize_star_$star'),
                                  onTap: () => setModalState(
                                    () => userRating =
                                        userRating == star ? 0 : star,
                                  ),
                                  child: Icon(
                                    star <= userRating
                                        ? AppIcons.star
                                        : AppIcons.starOutline,
                                    size: 24,
                                    color: star <= userRating
                                        ? const Color(0xFFF5B731)
                                        : pal.textTertiary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (item.mediaType == MediaType.audio) ...[
                        const SizedBox(height: 16),
                        Text(
                          l10n.audioCategoryLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: pal.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ModernSegmentedControl<AudioCategory>(
                          key: const Key('organize_audio_category_segment'),
                          value: audioCategory,
                          compact: true,
                          onChanged: (v) =>
                              setModalState(() => audioCategory = v),
                          options: [
                            ModernOption(
                              value: AudioCategory.auto,
                              label: l10n.audioCategoryAuto,
                            ),
                            ModernOption(
                              value: AudioCategory.music,
                              label: l10n.audioCategoryMusic,
                            ),
                            ModernOption(
                              value: AudioCategory.audiobook,
                              label: l10n.audioCategoryAudiobook,
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        l10n.tagsLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (allTags.isEmpty && selectedTags.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            l10n.tagEmptyHint,
                            style: TextStyle(
                              fontSize: 12,
                              color: pal.textTertiary,
                            ),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in allTags)
                              _SelectableTagChip(
                                name: tag.name,
                                color: parseTagHexColor(
                                  tag.colorHex,
                                  pal.accent,
                                ),
                                selected: selectedTags.any(
                                  (t) =>
                                      t.toLowerCase() ==
                                      tag.name.toLowerCase(),
                                ),
                                onTap: () {
                                  setModalState(() {
                                    final idx = selectedTags.indexWhere(
                                      (t) =>
                                          t.toLowerCase() ==
                                          tag.name.toLowerCase(),
                                    );
                                    if (idx >= 0) {
                                      selectedTags.removeAt(idx);
                                    } else {
                                      selectedTags.add(tag.name);
                                    }
                                  });
                                },
                              ),
                            for (final extra in selectedTags.where(
                              (t) => !allTags.any(
                                (m) => m.name.toLowerCase() == t.toLowerCase(),
                              ),
                            ))
                              _SelectableTagChip(
                                name: extra,
                                color: pal.accent,
                                selected: true,
                                onTap: () => setModalState(
                                  () => selectedTags.remove(extra),
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 34,
                              child: TextBox(
                                key: const Key('organize_new_tag_input'),
                                controller: newTagController,
                                placeholder: l10n.tagAddPlaceholder,
                                unfocusedColor: Colors.transparent,
                                highlightColor: Colors.transparent,
                                decoration: modernInputDecoration(pal),
                                onSubmitted: (_) => unawaited(addInlineTag()),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ModernPillButton(
                            key: const Key('organize_add_tag_btn'),
                            icon: AppIcons.add,
                            label: l10n.tagAddBtn,
                            compact: true,
                            variant: ModernButtonVariant.subtle,
                            onPressed: () => unawaited(addInlineTag()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final hex in kDefaultTagColorPalette)
                            GestureDetector(
                              onTap: () =>
                                  setModalState(() => pickedColor = hex),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: parseTagHexColor(hex, pal.accent),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: pickedColor == hex
                                        ? pal.textPrimary
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                actions: [
                  ModernPillButton(
                    label: l10n.cancel,
                    variant: ModernButtonVariant.subtle,
                    onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  ),
                  ModernPillButton(
                    key: const Key('organize_save_btn'),
                    label: l10n.save,
                    loading: saving,
                    variant: ModernButtonVariant.primary,
                    onPressed: saving
                        ? null
                        : () async {
                            setModalState(() => saving = true);
                            final libRepo =
                                dlgRef.read(mediaLibraryRepositoryProvider);
                            await libRepo.updateItemShelfStatus(
                              item.uuid,
                              status,
                            );
                            await libRepo.updateItemUserRating(
                              item.uuid,
                              userRating,
                            );
                            if (item.mediaType == MediaType.audio) {
                              await libRepo.updateItemAudioCategory(
                                item.uuid,
                                audioCategory,
                              );
                            }
                            await libRepo.updateItemTags(
                              item.uuid,
                              selectedTags,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  } finally {
    newTagController.dispose();
  }
}

/// Batch dialog for adding a tag to multiple selected items.
Future<void> showBatchTagDialog({
  required BuildContext context,
  required WidgetRef ref,
  required List<String> mediaItemUuids,
}) async {
  if (mediaItemUuids.isEmpty) return;
  final l10n = AppLocalizations.of(context);
  final ctrl = TextEditingController();
  var pickedColor = kDefaultTagColorPalette.first;

  try {
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dlgRef, _) {
          final pal = ctx.palette;
          final allTags = dlgRef.watch(mediaTagsStreamProvider).asData?.value ??
              const <MediaTag>[];
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              Future<void> applyTag(String name) async {
                final clean = name.trim();
                if (clean.isEmpty) return;
                await dlgRef.read(libraryOrganizationRepositoryProvider).upsertTag(
                      name: clean,
                      colorHex: pickedColor,
                    );
                await dlgRef
                    .read(mediaLibraryRepositoryProvider)
                    .batchAddTag(mediaItemUuids, clean);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  showModernToast(
                    ctx,
                    title: l10n.batchTagAction,
                    message: l10n.batchUpdatedToast(mediaItemUuids.length),
                    severity: ModernToastSeverity.success,
                  );
                }
              }

              return ModernModalDialog(
                icon: AppIcons.tag,
                title: l10n.batchTagAction,
                subtitle: l10n.selectedCount(mediaItemUuids.length),
                maxWidth: 440,
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (allTags.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in allTags)
                            _SelectableTagChip(
                              name: t.name,
                              color: parseTagHexColor(t.colorHex, pal.accent),
                              selected: false,
                              onTap: () => unawaited(applyTag(t.name)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 34,
                            child: TextBox(
                              controller: ctrl,
                              placeholder: l10n.tagAddPlaceholder,
                              unfocusedColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              decoration: modernInputDecoration(pal),
                              onSubmitted: (v) => unawaited(applyTag(v)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ModernPillButton(
                          label: l10n.tagAddBtn,
                          compact: true,
                          variant: ModernButtonVariant.primary,
                          onPressed: () => unawaited(applyTag(ctrl.text)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final hex in kDefaultTagColorPalette)
                          GestureDetector(
                            onTap: () => setModalState(() => pickedColor = hex),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: parseTagHexColor(hex, pal.accent),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: pickedColor == hex
                                      ? pal.textPrimary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                actions: [
                  ModernPillButton(
                    label: l10n.close,
                    variant: ModernButtonVariant.subtle,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  } finally {
    ctrl.dispose();
  }
}

/// Batch dialog for updating shelf status across multiple selected items.
Future<void> showBatchShelfStatusDialog({
  required BuildContext context,
  required WidgetRef ref,
  required List<String> mediaItemUuids,
}) async {
  if (mediaItemUuids.isEmpty) return;
  final l10n = AppLocalizations.of(context);
  var chosen = ShelfStatus.completed;

  await showModernModalDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => ModernModalDialog(
        icon: AppIcons.checkboxMultiple,
        title: l10n.batchStatusAction,
        subtitle: l10n.selectedCount(mediaItemUuids.length),
        maxWidth: 440,
        content: ModernSegmentedControl<ShelfStatus>(
          value: chosen,
          compact: true,
          onChanged: (v) => setModalState(() => chosen = v),
          options: [
            for (final s in ShelfStatus.values)
              ModernOption(value: s, label: shelfStatusLabel(s, l10n)),
          ],
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.subtle,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          ModernPillButton(
            label: l10n.save,
            variant: ModernButtonVariant.primary,
            onPressed: () async {
              await ref
                  .read(mediaLibraryRepositoryProvider)
                  .batchUpdateShelfStatus(mediaItemUuids, chosen);
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
                showModernToast(
                  ctx,
                  title: l10n.batchStatusAction,
                  message: l10n.batchUpdatedToast(mediaItemUuids.length),
                  severity: ModernToastSeverity.success,
                );
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// Modal dialog for saving current filters as a named persistent [SmartView].
Future<void> showSaveSmartViewDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MediaType mediaType,
  required SmartViewRule initialRule,
}) async {
  final l10n = AppLocalizations.of(context);
  final nameCtrl = TextEditingController();
  final seriesCtrl = TextEditingController(
    text: initialRule.seriesOrTitleContains,
  );
  var pickedColor = kDefaultTagColorPalette.first;

  try {
    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final pal = ctx.palette;
          return ModernModalDialog(
            icon: AppIcons.filter,
            title: l10n.smartViewSaveTitle,
            maxWidth: 460,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextBox(
                  key: const Key('smart_view_name_input'),
                  controller: nameCtrl,
                  placeholder: l10n.smartViewNamePlaceholder,
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                ),
                const SizedBox(height: 10),
                TextBox(
                  controller: seriesCtrl,
                  placeholder: '${l10n.searchPlaceholder} (${l10n.series})',
                  unfocusedColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  decoration: modernInputDecoration(pal),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final hex in kDefaultTagColorPalette)
                      GestureDetector(
                        onTap: () => setModalState(() => pickedColor = hex),
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: parseTagHexColor(hex, pal.accent),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: pickedColor == hex
                                  ? pal.textPrimary
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.subtle,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                key: const Key('smart_view_save_confirm_btn'),
                label: l10n.save,
                variant: ModernButtonVariant.primary,
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final finalRule = SmartViewRule(
                    mediaType: mediaType,
                    shelfStatuses: initialRule.shelfStatuses,
                    requiredTags: initialRule.requiredTags,
                    authorContains: initialRule.authorContains,
                    seriesOrTitleContains: seriesCtrl.text.trim(),
                    sourceUuid: initialRule.sourceUuid,
                    yearFrom: initialRule.yearFrom,
                    yearTo: initialRule.yearTo,
                    minUserRating: initialRule.minUserRating,
                    audioCategory: initialRule.audioCategory,
                  );
                  await ref
                      .read(libraryOrganizationRepositoryProvider)
                      .upsertSmartView(
                        name: name,
                        rule: finalRule,
                        mediaType: mediaType,
                        colorHex: pickedColor,
                      );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                    showModernToast(
                      ctx,
                      title: l10n.smartViewsLabel,
                      message: l10n.smartViewSavedToast(name),
                      severity: ModernToastSeverity.success,
                    );
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  } finally {
    nameCtrl.dispose();
    seriesCtrl.dispose();
  }
}

class _SelectableTagChip extends StatelessWidget {
  const _SelectableTagChip({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.22) : pal.surface2,
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: selected ? color : pal.borderSubtle,
              width: selected ? 1.2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? pal.textPrimary : pal.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
