import 'package:fluent_ui/fluent_ui.dart';

import '../../../application/sources/sources_controller.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/repositories/repositories.dart';
import 'modern_ui.dart';

/// Formats a live human-readable label for the active scan stage, including
/// real-time cover extraction progress (`X / Y`) when available.
String formatScanPhaseLabel(ScanUiState state, AppLocalizations l10n) {
  return switch (state.phase) {
    ScanPhase.walking => l10n.scanPhaseWalking,
    ScanPhase.indexing => l10n.scanPhaseIndexing,
    ScanPhase.covers when state.coverTotal > 0 =>
      l10n.scanPhaseCovers(state.coverProcessed, state.coverTotal),
    _ => l10n.scanning,
  };
}

/// Presents an informative scan completion toast that surfaces root failures,
/// skipped unreadable subdirectories, and cross-source duplicate skips instead
/// of silently showing only added/updated/removed counts.
void showScanResultToast(
  BuildContext context,
  ScanResult result, {
  String? sourceName,
}) {
  final l10n = AppLocalizations.of(context);
  final prefix =
      (sourceName != null && sourceName.trim().isNotEmpty) ? '$sourceName · ' : '';

  if (result.rootError != null &&
      result.added == 0 &&
      result.updated == 0 &&
      result.removed == 0 &&
      result.sourceErrors.length <= 1) {
    showModernToast(
      context,
      title: '$prefix${l10n.scanFailedTitle}',
      message: result.rootError!,
      severity: ModernToastSeverity.error,
      duration: const Duration(seconds: 6),
    );
    return;
  }

  final parts = <String>[
    l10n.scanSummary(result.added, result.updated, result.removed),
    if (result.skippedDuplicates > 0)
      l10n.scanSkippedDuplicates(result.skippedDuplicates),
  ];

  if (result.sourceErrors.isNotEmpty) {
    parts.add(result.sourceErrors.take(2).join('；'));
  }
  if (result.failedDirs.isNotEmpty) {
    final preview = result.failedDirs.take(2).join('、') +
        (result.failedDirs.length > 2 ? '…' : '');
    parts.add(l10n.scanFailedDirsWarning(result.failedDirs.length, preview));
  }

  final hasErrors = result.sourceErrors.isNotEmpty || result.rootError != null;
  final hasWarnings = result.failedDirs.isNotEmpty || hasErrors;

  showModernToast(
    context,
    title: hasWarnings
        ? '$prefix${l10n.scanCompleteWithWarnings}'
        : '$prefix${l10n.scanComplete}',
    message: parts.join(' · '),
    severity: hasErrors
        ? ModernToastSeverity.error
        : (hasWarnings
            ? ModernToastSeverity.warning
            : ModernToastSeverity.success),
    duration: Duration(seconds: hasWarnings ? 6 : 4),
  );
}
