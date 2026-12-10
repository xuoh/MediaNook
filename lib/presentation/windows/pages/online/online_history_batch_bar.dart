import 'package:fluent_ui/fluent_ui.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/online_reading_progress.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';

/// Stable composite key uniquely identifying an [OnlineReadingProgress] row.
String onlineHistoryCompositeKey(OnlineReadingProgress item) =>
    '${item.sourceUuid}::${item.workKey}';

/// Shared confirmation dialog for deleting a user-selected subset of online
/// history records.
Future<bool> confirmDeleteSelectedOnlineHistory(
  BuildContext context,
  int count,
) async {
  if (count <= 0) return false;
  final l10n = AppLocalizations.of(context);
  final confirmed = await showModernModalDialog<bool>(
    context: context,
    builder: (ctx) => ModernModalDialog(
      title: l10n.onlineHistoryDeleteSelectedConfirmTitle,
      icon: AppIcons.delete,
      maxWidth: 420,
      content: Text(
        l10n.onlineHistoryDeleteSelectedConfirmBody(count),
        style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.subtle,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        ModernPillButton(
          key: const Key('online_history_delete_selected_confirm_btn'),
          label: l10n.delete,
          variant: ModernButtonVariant.danger,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Elevated Sky-Glass multi-select toolbar shared between `RecentPage` (Online
/// tab) and `OnlineDiscoverPage` (History tab).
class OnlineHistoryBatchBar extends StatelessWidget {
  const OnlineHistoryBatchBar({
    super.key,
    required this.selectedCount,
    required this.totalCount,
    required this.onSelectAll,
    required this.onClearSelection,
    required this.onDeleteSelected,
    required this.onExit,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;
  final VoidCallback onDeleteSelected;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final allSelected = totalCount > 0 && selectedCount >= totalCount;
    final hasSelection = selectedCount > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
      child: Container(
        key: const Key('online_history_batch_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: pal.elevatedSurface,
          borderRadius: AppRadii.lgAll,
          border: Border.all(color: pal.accent.withValues(alpha: 0.30)),
          boxShadow: pal.restingShadow(tint: pal.accent),
        ),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: pal.accentSoft,
                    borderRadius: AppRadii.fullAll,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.checkboxMultiple,
                        size: 15,
                        color: pal.accentText,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        l10n.selectedCount(selectedCount),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.accentText,
                        ),
                      ),
                    ],
                  ),
                ),
                ModernPillButton(
                  key: const Key('online_history_select_all_btn'),
                  icon: allSelected ? AppIcons.close : AppIcons.check,
                  label: allSelected ? l10n.clearSelection : l10n.selectAll,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: totalCount > 0
                      ? (allSelected ? onClearSelection : onSelectAll)
                      : null,
                ),
                if (hasSelection && !allSelected)
                  ModernPillButton(
                    icon: AppIcons.close,
                    label: l10n.clearSelection,
                    compact: true,
                    variant: ModernButtonVariant.subtle,
                    onPressed: onClearSelection,
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ModernPillButton(
                  key: const Key('online_history_delete_selected_btn'),
                  icon: AppIcons.delete,
                  label: l10n.onlineHistoryDeleteSelectedBtn(selectedCount),
                  compact: true,
                  variant: ModernButtonVariant.danger,
                  onPressed: hasSelection ? onDeleteSelected : null,
                ),
                ModernPillButton(
                  key: const Key('online_history_exit_select_btn'),
                  label: l10n.cancel,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: onExit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Circular top-right selection indicator overlaid on online history cards
/// while multi-select mode is active.
class OnlineHistorySelectionBadge extends StatelessWidget {
  const OnlineHistorySelectionBadge({
    super.key,
    required this.selected,
  });

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return AnimatedContainer(
      duration: AppDurations.fast,
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: selected ? pal.accent : Colors.black.withValues(alpha: 0.52),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? pal.accent : Colors.white.withValues(alpha: 0.85),
          width: 1.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: selected
          ? const Icon(AppIcons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}
