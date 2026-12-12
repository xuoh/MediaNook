import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../../../../application/sources/sources_controller.dart';
import '../../../../core/constants/media_constants.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/utils/path_exclusion.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../../../domain/entities/media_source.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/scan_feedback_helper.dart';
import '../../widgets/sky_glass_background.dart';
import '../online/online_source_manager_dialog.dart';

const List<String> _commonExcludePresets = [
  '花絮',
  'Sample',
  'Extras',
  'Trailers',
  '广告',
];

/// Media Sources management page allowing users to mount multiple local folders
/// with explicit media type assignment (Comic / Book / Video), configure
/// excluded subdirectories, monitor live scan/cover progress, and inspect
/// unreadable directory warnings.
class SourcesPage extends ConsumerWidget {
  const SourcesPage({super.key});

  Future<void> _relocate(
    BuildContext context,
    WidgetRef ref,
    MediaSource source,
  ) async {
    final l = AppLocalizations.of(context);
    final target = await getDirectoryPath();
    if (target == null || !context.mounted) return;
    final operation = ref
        .read(sourceRelocationProvider)
        .preview(source, target);
    try {
      final accepted = await showModernModalDialog<bool>(
        context: context,
        builder: (ctx) => FutureBuilder(
          future: operation,
          builder: (ctx, result) {
            final plan = result.data;
            var reviewed = false;
            return StatefulBuilder(
              builder: (ctx, refresh) => ModernModalDialog(
                title: l.moveRoot,
                icon: AppIcons.link,
                maxWidth: 580,
                subtitle: source.name,
                content: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(source.rootPath),
                      const SizedBox(height: 4),
                      Text(
                        '→ $target',
                        style: TextStyle(color: ctx.palette.accentText),
                      ),
                      const SizedBox(height: 16),
                      if (result.hasError)
                        Text(l.moveInvalid)
                      else if (plan == null)
                        const Center(child: ProgressRing())
                      else ...[
                        Text(
                          l.moveSummary(
                            plan.total,
                            plan.exact,
                            plan.changed.length,
                            plan.missing.length,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (!plan.canApply)
                          Text(l.moveNone)
                        else
                          Text(l.moveHint),
                        if (plan.needsReview) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 132,
                            child: ListView.builder(
                              itemCount:
                                  plan.missing.length + plan.changed.length,
                              itemBuilder: (_, i) => Text(
                                i < plan.missing.length
                                    ? l.moveMissing(plan.missing[i])
                                    : l.moveChanged(
                                        plan.changed[i - plan.missing.length],
                                      ),
                                style: TextStyle(
                                  color: ctx.palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          if (plan.canApply)
                            Checkbox(
                              checked: reviewed,
                              content: Text(l.moveReview),
                              onChanged: (value) =>
                                  refresh(() => reviewed = value == true),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
                actions: [
                  ModernPillButton(
                    label: l.cancel,
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                  ModernPillButton(
                    label: l.confirm,
                    variant: ModernButtonVariant.primary,
                    onPressed:
                        plan != null &&
                            plan.canApply &&
                            (!plan.needsReview || reviewed)
                        ? () => Navigator.of(ctx).pop(true)
                        : null,
                  ),
                ],
              ),
            );
          },
        ),
      );
      if (accepted != true || !context.mounted) return;
      final plan = await operation;
      if (!context.mounted) return;
      await ref
          .read(scanControllerProvider.notifier)
          .relocate(plan, acceptDifferences: plan.needsReview);
      if (context.mounted) {
        showModernToast(
          context,
          title: l.moveRoot,
          message: l.moveDone,
          severity: ModernToastSeverity.success,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showModernToast(
          context,
          title: l.moveRoot,
          message: l.moveInvalid,
          severity: ModernToastSeverity.error,
        );
      }
    }
  }

  Future<void> _showAddSourceDialog(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final nameController = TextEditingController();
    final pathController = TextEditingController();
    final excludeInputController = TextEditingController();
    var selectedType = MediaType.comic;
    final excluded = <String>[];

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          final softInput = _softInputDecoration(pal);

          void addRule(String raw) {
            final clean = normalizeExcludePattern(raw);
            if (clean.isEmpty) return;
            if (excluded.any((e) => e.toLowerCase() == clean.toLowerCase())) {
              return;
            }
            setDlgState(() {
              excluded.add(clean);
              excludeInputController.clear();
            });
          }

          Future<void> submit() async {
            final path = pathController.text.trim();
            if (path.isEmpty) return;
            final pendingRule = normalizeExcludePattern(excludeInputController.text);
            final allExcludes = normalizeExcludePatterns([
              ...excluded,
              if (pendingRule.isNotEmpty) pendingRule,
            ]);
            final name = nameController.text.trim().isEmpty
                ? p.basename(path)
                : nameController.text.trim();
            Navigator.of(ctx).pop();
            await ref.read(scanControllerProvider.notifier).addAndScanSource(
                  name: name,
                  rootPath: path,
                  mediaType: selectedType,
                  excludedSubdirs: allExcludes,
                );
          }

          return ModernModalDialog(
            title: l10n.addSource,
            icon: AppIcons.folderAdd,
            maxWidth: 460,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.sourceType,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                ModernSegmentedControl<MediaType>(
                  value: selectedType,
                  compact: true,
                  onChanged: (v) => setDlgState(() => selectedType = v),
                  options: [
                    ModernOption(
                      value: MediaType.comic,
                      label: l10n.mediaTypeComic,
                      icon: AppIcons.comic,
                    ),
                    ModernOption(
                      value: MediaType.book,
                      label: l10n.mediaTypeBook,
                      icon: AppIcons.book,
                    ),
                    ModernOption(
                      value: MediaType.video,
                      label: l10n.mediaTypeVideo,
                      icon: AppIcons.video,
                    ),
                    ModernOption(
                      value: MediaType.audio,
                      label: l10n.mediaTypeAudio,
                      icon: AppIcons.audio,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.sourcePath,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: TextBox(
                          controller: pathController,
                          maxLines: 1,
                          unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                          decoration: softInput,
                          placeholder: 'D:\\Media\\Library',
                          onSubmitted: (_) => submit(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ModernPillButton(
                      icon: AppIcons.folderOpen,
                      label: l10n.chooseFolder,
                      compact: true,
                      variant: ModernButtonVariant.subtle,
                      onPressed: () async {
                        final dirPath = await getDirectoryPath();
                        if (dirPath != null && dirPath.isNotEmpty) {
                          setDlgState(() {
                            pathController.text = dirPath;
                            if (nameController.text.trim().isEmpty) {
                              nameController.text = p.basename(dirPath);
                            }
                          });
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.sourceName,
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
                    controller: nameController,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                    decoration: softInput,
                    placeholder: l10n.sourceName,
                    onSubmitted: (_) => submit(),
                  ),
                ),
                const SizedBox(height: 14),
                _ExcludedSubdirsEditor(
                  sourceRootPath: pathController.text.trim(),
                  excluded: excluded,
                  inputController: excludeInputController,
                  softInput: softInput,
                  onAddRule: addRule,
                  onRemoveRule: (rule) =>
                      setDlgState(() => excluded.remove(rule)),
                ),
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                label: l10n.confirm,
                variant: ModernButtonVariant.primary,
                onPressed: submit,
              ),
            ],
          );
        },
      ),
    );
    nameController.dispose();
    pathController.dispose();
    excludeInputController.dispose();
  }

  static List<String> get _supportedMediaFileExtensions => [
        for (final ext in [
          ...MediaConstants.bookExtensions,
          ...MediaConstants.comicArchiveExtensions,
          ...MediaConstants.videoExtensions,
          ...MediaConstants.audioExtensions,
        ])
          ext.replaceFirst('.', ''),
      ];

  Future<void> _importSingleFiles(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final picked = await openFiles(
      acceptedTypeGroups: [
        XTypeGroup(
          label: 'Media Files',
          extensions: _supportedMediaFileExtensions,
        ),
      ],
    );
    if (picked.isEmpty || !context.mounted) return;
    final paths = [
      for (final f in picked)
        if (f.path.trim().isNotEmpty) f.path.trim(),
    ];
    if (paths.isEmpty) return;

    var pdfType = MediaType.book;
    final hasPdf =
        paths.any((fp) => isAmbiguousSingleFileExtension(p.extension(fp)));
    if (hasPdf) {
      final chosen = await showModernModalDialog<MediaType>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlgState) => ModernModalDialog(
            title: l10n.importFilesDialogTitle,
            subtitle: l10n.importFilesPdfChoiceHint,
            icon: AppIcons.document,
            maxWidth: 420,
            content: ModernSegmentedControl<MediaType>(
              value: pdfType,
              onChanged: (v) => setDlgState(() => pdfType = v),
              options: [
                ModernOption(
                  value: MediaType.book,
                  label: l10n.mediaTypeBook,
                  icon: AppIcons.book,
                ),
                ModernOption(
                  value: MediaType.comic,
                  label: l10n.mediaTypeComic,
                  icon: AppIcons.comic,
                ),
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                label: l10n.confirm,
                variant: ModernButtonVariant.primary,
                onPressed: () => Navigator.of(ctx).pop(pdfType),
              ),
            ],
          ),
        ),
      );
      if (chosen == null || !context.mounted) return;
      pdfType = chosen;
    }

    final res = await ref
        .read(scanControllerProvider.notifier)
        .importSingleFiles(filePaths: paths, pdfFallbackType: pdfType);
    if (!context.mounted) return;
    if (res.importedCount == 0) {
      showModernToast(
        context,
        title: l10n.importFilesBtn,
        message: l10n.dropSourceUnsupported,
        severity: ModernToastSeverity.warning,
      );
      return;
    }
    showModernToast(
      context,
      title: l10n.importFilesBtn,
      message: res.skippedCount > 0
          ? l10n.importFilesPartialToast(res.importedCount, res.skippedCount)
          : l10n.importFilesSuccessToast(res.importedCount),
      severity: ModernToastSeverity.success,
    );
  }

  Future<void> _showEditSourceDialog(
    BuildContext context,
    WidgetRef ref,
    MediaSource source,
  ) async {
    final l10n = AppLocalizations.of(context);
    final nameController = TextEditingController(text: source.name);
    final excludeInputController = TextEditingController();
    final excluded = List<String>.of(source.excludedSubdirs);
    final excludedItems = List<String>.of(source.excludedItems);
    final includedFiles = List<String>.of(source.includedFiles);

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pal = ctx.palette;
          final softInput = _softInputDecoration(pal);

          void addRule(String raw) {
            final clean = normalizeExcludePattern(raw);
            if (clean.isEmpty) return;
            if (excluded.any((e) => e.toLowerCase() == clean.toLowerCase())) {
              return;
            }
            setDlgState(() {
              excluded.add(clean);
              excludeInputController.clear();
            });
          }

          Future<void> save({required bool rescan}) async {
            final pendingRule =
                normalizeExcludePattern(excludeInputController.text);
            final finalExcludes = normalizeExcludePatterns([
              ...excluded,
              if (pendingRule.isNotEmpty) pendingRule,
            ]);
            final nextName = nameController.text.trim();
            Navigator.of(ctx).pop();
            if (source.isSingleFileSource && includedFiles.isEmpty) {
              await ref
                  .read(scanControllerProvider.notifier)
                  .removeSource(source.uuid);
              return;
            }
            await ref.read(scanControllerProvider.notifier).updateSourceConfig(
                  uuid: source.uuid,
                  name: nextName.isNotEmpty ? nextName : source.name,
                  excludedSubdirs:
                      source.isSingleFileSource ? null : finalExcludes,
                  excludedItems:
                      source.isSingleFileSource ? null : excludedItems,
                  includedFiles:
                      source.isSingleFileSource ? includedFiles : null,
                  triggerRescan: rescan,
                );
          }

          return ModernModalDialog(
            title: l10n.editSource,
            subtitle: source.rootPath,
            icon: AppIcons.edit,
            maxWidth: 480,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.sourceName,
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
                    controller: nameController,
                    maxLines: 1,
                    unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                    decoration: softInput,
                    placeholder: l10n.sourceName,
                  ),
                ),
                if (source.isSingleFileSource) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        l10n.includedFilesLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      ModernPillButton(
                        icon: AppIcons.add,
                        label: l10n.addMoreFilesBtn,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        onPressed: () async {
                          final picked = await openFiles(
                            initialDirectory: source.rootPath,
                            acceptedTypeGroups: [
                              XTypeGroup(
                                label: 'Media Files',
                                extensions: _supportedMediaFileExtensions,
                              ),
                            ],
                          );
                          if (picked.isEmpty) return;
                          setDlgState(() {
                            for (final f in picked) {
                              if (p.equals(
                                p.normalize(p.dirname(f.path)),
                                p.normalize(source.rootPath),
                              )) {
                                final base = p.basename(f.path);
                                if (!includedFiles.any(
                                  (e) => e.toLowerCase() == base.toLowerCase(),
                                )) {
                                  includedFiles.add(base);
                                }
                              }
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final file in includedFiles)
                        _RemovableChip(
                          icon: AppIcons.document,
                          label: file,
                          onRemove: () =>
                              setDlgState(() => includedFiles.remove(file)),
                        ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 14),
                  _ExcludedSubdirsEditor(
                    sourceRootPath: source.rootPath,
                    excluded: excluded,
                    inputController: excludeInputController,
                    softInput: softInput,
                    onAddRule: addRule,
                    onRemoveRule: (rule) =>
                        setDlgState(() => excluded.remove(rule)),
                  ),
                  if (excludedItems.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      l10n.excludedItemsLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final itemPath in excludedItems)
                          _RemovableChip(
                            icon: AppIcons.prohibited,
                            label: itemPath,
                            onRemove: () => setDlgState(
                              () => excludedItems.remove(itemPath),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
            actions: [
              ModernPillButton(
                label: l10n.cancel,
                variant: ModernButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              ModernPillButton(
                label: l10n.save,
                variant: ModernButtonVariant.subtle,
                onPressed: () => save(rescan: false),
              ),
              ModernPillButton(
                label: l10n.saveAndRescan,
                variant: ModernButtonVariant.primary,
                onPressed: () => save(rescan: true),
              ),
            ],
          );
        },
      ),
    );
    nameController.dispose();
    excludeInputController.dispose();
  }

  Future<void> _showScanWarningDetails(
    BuildContext context,
    MediaSource source,
  ) async {
    final l10n = AppLocalizations.of(context);
    final rawError = source.lastScanError?.trim() ?? '';
    if (rawError.isEmpty) return;

    await showModernModalDialog<void>(
      context: context,
      builder: (ctx) {
        final pal = ctx.palette;
        return ModernModalDialog(
          title: l10n.scanWarningDetailsTitle,
          subtitle: '${source.name} · ${source.rootPath}',
          icon: AppIcons.warning,
          maxWidth: 480,
          content: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 280),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: pal.warning.withValues(alpha: 0.08),
              borderRadius: AppRadii.smAll,
              border: Border.all(color: pal.warning.withValues(alpha: 0.3)),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                rawError,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: pal.textPrimary,
                ),
              ),
            ),
          ),
          actions: [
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

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    MediaSource source,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showModernModalDialog<bool>(
      context: context,
      builder: (ctx) => ModernModalDialog(
        title: l10n.deleteSource,
        icon: AppIcons.delete,
        maxWidth: 420,
        content: Text(
          l10n.deleteSourceConfirm(source.name),
          style: TextStyle(fontSize: 13.5, color: ctx.palette.textSecondary),
        ),
        actions: [
          ModernPillButton(
            label: l10n.cancel,
            variant: ModernButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ModernPillButton(
            label: l10n.delete,
            variant: ModernButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(scanControllerProvider.notifier).removeSource(source.uuid);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final sourcesAsync = ref.watch(mediaSourcesProvider);
    final scanState = ref.watch(scanControllerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 14),
          child: Row(
            children: [
              Text(
                l10n.sourcesTitle,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: pal.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const Spacer(),
              ModernPillButton(
                icon: AppIcons.add,
                label: l10n.addSource,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: () => _showAddSourceDialog(context, ref),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.globe,
                label: l10n.onlineSourcesManageTitle,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: () => showOnlineSourceManagerDialog(
                  context: context,
                  ref: ref,
                ),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.document,
                label: l10n.importFilesBtn,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: () => _importSingleFiles(context, ref),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                icon: AppIcons.refresh,
                loading: scanState.isScanning,
                label: scanState.isScanning
                    ? formatScanPhaseLabel(scanState, l10n)
                    : l10n.scanAllSources,
                compact: true,
                variant: ModernButtonVariant.subtle,
                onPressed: scanState.isScanning
                    ? null
                    : () async {
                        final res = await ref
                            .read(scanControllerProvider.notifier)
                            .scanAll();
                        if (!context.mounted || res == null) return;
                        showScanResultToast(context, res);
                      },
              ),
            ],
          ),
        ),
        if (scanState.isScanning)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: pal.accentSoft,
                borderRadius: AppRadii.mdAll,
                border: Border.all(color: pal.accent.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: ProgressRing(
                          strokeWidth: 2,
                          activeColor: pal.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          scanState.currentSourceName.isNotEmpty
                              ? '${scanState.currentSourceName} · ${formatScanPhaseLabel(scanState, l10n)}'
                              : formatScanPhaseLabel(scanState, l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      if (scanState.coverTotal > 0)
                        Text(
                          '${((scanState.coverFraction ?? 0) * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: pal.accentText,
                          ),
                        ),
                    ],
                  ),
                  if (scanState.coverFraction != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: AppRadii.fullAll,
                      child: Container(
                        height: 4,
                        color: pal.surface3,
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor:
                              scanState.coverFraction!.clamp(0.02, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: pal.accent,
                              borderRadius: AppRadii.fullAll,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        Expanded(
          child: sourcesAsync.when(
            loading: () => Padding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              child: Column(
                children: const [
                  ModernSkeletonBox(height: 76, radius: AppRadii.md),
                  SizedBox(height: 12),
                  ModernSkeletonBox(height: 76, radius: AppRadii.md),
                  SizedBox(height: 12),
                  ModernSkeletonBox(height: 76, radius: AppRadii.md),
                ],
              ),
            ),
            error: (err, _) =>
                Center(child: Text(l10n.errorLoadContent(err.toString()))),
            data: (sources) {
              if (sources.isEmpty) {
                return EmptyStateView(
                  icon: AppIcons.sources,
                  title: l10n.sourcesTitle,
                  subtitle: l10n.emptyLibrarySubtitle,
                  actionLabel: l10n.addSource,
                  onAction: () => _showAddSourceDialog(context, ref),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(32, 6, 32, 32),
                itemCount: sources.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final source = sources[index];
                  final isScanningThis = scanState.isScanning &&
                      (scanState.scanningSourceUuid == null ||
                          scanState.scanningSourceUuid == source.uuid);
                  return _SourceCard(
                    source: source,
                    isScanning: isScanningThis,
                    scanPhaseLabel: isScanningThis
                        ? formatScanPhaseLabel(scanState, l10n)
                        : null,
                    onScan: () async {
                      final res = await ref
                          .read(scanControllerProvider.notifier)
                          .scanSource(source.uuid);
                      if (!context.mounted || res == null) return;
                      showScanResultToast(
                        context,
                        res,
                        sourceName: source.name,
                      );
                    },
                    onRelocate: scanState.isScanning
                        ? null
                        : () => _relocate(context, ref, source),
                    onEdit: () => _showEditSourceDialog(context, ref, source),
                    onShowWarning: () =>
                        _showScanWarningDetails(context, source),
                    onDelete: () => _confirmDelete(context, ref, source),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip({
    required this.icon,
    required this.label,
    required this.onRemove,
  });

  final IconData icon;
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
      decoration: BoxDecoration(
        color: pal.accentSoft,
        borderRadius: AppRadii.fullAll,
        border: Border.all(
          color: pal.accent.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: pal.accentText),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: pal.accentText,
              ),
            ),
          ),
          const SizedBox(width: 4),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onRemove,
              child: Icon(
                AppIcons.close,
                size: 12,
                color: pal.accentText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

WidgetStateProperty<BoxDecoration> _softInputDecoration(AppPalette pal) =>
    WidgetStateProperty.resolveWith<BoxDecoration>(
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

class _ExcludedSubdirsEditor extends StatelessWidget {
  const _ExcludedSubdirsEditor({
    required this.sourceRootPath,
    required this.excluded,
    required this.inputController,
    required this.softInput,
    required this.onAddRule,
    required this.onRemoveRule,
  });

  final String sourceRootPath;
  final List<String> excluded;
  final TextEditingController inputController;
  final WidgetStateProperty<BoxDecoration> softInput;
  final ValueChanged<String> onAddRule;
  final ValueChanged<String> onRemoveRule;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.excludedSubdirsLabel,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: pal.textSecondary,
              ),
            ),
            const Spacer(),
            if (sourceRootPath.isNotEmpty)
              ModernPillButton(
                icon: AppIcons.folderOpen,
                label: l10n.excludedSubdirsPickBtn,
                compact: true,
                variant: ModernButtonVariant.ghost,
                onPressed: () async {
                  final picked = await getDirectoryPath(
                    initialDirectory: sourceRootPath,
                  );
                  if (picked == null || picked.isEmpty) return;
                  final rel = tryRelativeSubdirPath(sourceRootPath, picked);
                  if (rel != null) {
                    onAddRule(rel);
                  } else if (context.mounted) {
                    showModernToast(
                      context,
                      title: l10n.excludedSubdirsLabel,
                      message: l10n.excludedSubdirsOutsideRoot,
                      severity: ModernToastSeverity.warning,
                    );
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextBox(
                  controller: inputController,
                  maxLines: 1,
                  unfocusedColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                  decoration: softInput,
                  placeholder: l10n.excludedSubdirsHint,
                  onSubmitted: onAddRule,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ModernPillButton(
              icon: AppIcons.add,
              label: l10n.excludedSubdirsAddBtn,
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: () => onAddRule(inputController.text),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.excludedSubdirsPresetsLabel,
              style: TextStyle(fontSize: 11.5, color: pal.textTertiary),
            ),
            for (final preset in _commonExcludePresets)
              if (!excluded.any(
                (e) => e.toLowerCase() == preset.toLowerCase(),
              ))
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => onAddRule(preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: pal.surface2,
                        borderRadius: AppRadii.fullAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Text(
                        '+ $preset',
                        style: TextStyle(
                          fontSize: 11,
                          color: pal.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
        if (excluded.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final rule in excluded)
                Container(
                  padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
                  decoration: BoxDecoration(
                    color: pal.accentSoft,
                    borderRadius: AppRadii.fullAll,
                    border: Border.all(
                      color: pal.accent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.prohibited,
                        size: 12,
                        color: pal.accentText,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        rule,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: pal.accentText,
                        ),
                      ),
                      const SizedBox(width: 4),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => onRemoveRule(rule),
                          child: Icon(
                            AppIcons.close,
                            size: 12,
                            color: pal.accentText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SourceCard extends StatefulWidget {
  const _SourceCard({
    required this.source,
    required this.isScanning,
    this.scanPhaseLabel,
    required this.onScan,
    required this.onEdit,
    required this.onRelocate,
    required this.onShowWarning,
    required this.onDelete,
  });

  final MediaSource source;
  final bool isScanning;
  final String? scanPhaseLabel;
  final VoidCallback onScan;
  final VoidCallback onEdit;
  final VoidCallback? onRelocate;
  final VoidCallback onShowWarning;
  final VoidCallback onDelete;

  @override
  State<_SourceCard> createState() => _SourceCardState();
}

class _SourceCardState extends State<_SourceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    final (IconData icon, String typeLabel, Color tint) =
        switch (widget.source.mediaType) {
      MediaType.comic => (
          AppIcons.comicFilled,
          l10n.mediaTypeComic,
          const Color(0xFF8B5CF6),
        ),
      MediaType.book => (
          AppIcons.bookFilled,
          l10n.mediaTypeBook,
          const Color(0xFF3B82F6),
        ),
      MediaType.video => (
          AppIcons.videoFilled,
          l10n.mediaTypeVideo,
          const Color(0xFFF59E0B),
        ),
      MediaType.audio => (
          AppIcons.audioFilled,
          l10n.mediaTypeAudio,
          const Color(0xFF10B981),
        ),
    };

    final lastScannedText = widget.source.lastScannedAt != null
        ? l10n.lastScanned(
            DateFormat('yyyy-MM-dd HH:mm')
                .format(widget.source.lastScannedAt!.toLocal()),
          )
        : l10n.neverScanned;
    final hasScanWarning = widget.source.lastScanError != null &&
        widget.source.lastScanError!.trim().isNotEmpty;
    final warningFirstLine = hasScanWarning
        ? widget.source.lastScanError!.trim().split('\n').first
        : '';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: const EdgeInsets.all(16),
        decoration: skyGlassCardDecoration(
          isDark: pal.isDark,
          hovered: _hovered,
          accentColor: tint,
          radius: AppRadii.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: pal.isDark ? 0.18 : 0.12),
                    borderRadius: AppRadii.smAll,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 21, color: tint),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            widget.source.name,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: pal.textPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tint.withValues(alpha: 0.13),
                              borderRadius: AppRadii.fullAll,
                            ),
                            child: Text(
                              typeLabel,
                              style: TextStyle(
                                fontSize: 11,
                                color: tint,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (widget.source.isSingleFileSource)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pal.accentSoft,
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(
                                  color: pal.accent.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    AppIcons.document,
                                    size: 11,
                                    color: pal.accentText,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l10n.singleFileSourceBadge(
                                      widget.source.includedFiles.length,
                                    ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: pal.accentText,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.source.excludedSubdirs.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pal.surface2,
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(color: pal.borderSubtle),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    AppIcons.prohibited,
                                    size: 11,
                                    color: pal.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l10n.excludedSubdirsCount(
                                      widget.source.excludedSubdirs.length,
                                    ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: pal.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.source.excludedItems.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pal.surface2,
                                borderRadius: AppRadii.fullAll,
                                border: Border.all(color: pal.borderSubtle),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    AppIcons.prohibited,
                                    size: 11,
                                    color: pal.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l10n.excludedItemsCount(
                                      widget.source.excludedItems.length,
                                    ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: pal.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.source.isSingleFileSource &&
                                widget.source.includedFiles.isNotEmpty
                            ? '${widget.source.rootPath} · ${widget.source.includedFiles.take(3).join(', ')}${widget.source.includedFiles.length > 3 ? '…' : ''}'
                            : widget.source.rootPath,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: pal.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lastScannedText,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: pal.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Consumer(
                  builder: (context, ref, _) {
                    final lost =
                        ref
                            .watch(
                              rootReachableProvider(widget.source.rootPath),
                            )
                            .asData
                            ?.value ==
                        false;
                    return ModernIconButton(
                      key: ValueKey('relocate_${widget.source.uuid}'),
                      icon: lost ? AppIcons.warning : AppIcons.link,
                      tooltip: lost ? l10n.moveOffline : l10n.moveRoot,
                      onPressed: widget.onRelocate,
                    );
                  },
                ),
                const SizedBox(width: 6),
                ModernIconButton(
                  icon: AppIcons.edit,
                  tooltip: l10n.editSource,
                  onPressed: widget.onEdit,
                ),
                const SizedBox(width: 6),
                ModernPillButton(
                  icon: AppIcons.refresh,
                  loading: widget.isScanning,
                  label: widget.isScanning
                      ? (widget.scanPhaseLabel ?? l10n.scanning)
                      : l10n.scanSource,
                  compact: true,
                  variant: ModernButtonVariant.subtle,
                  onPressed: widget.isScanning ? null : widget.onScan,
                ),
                const SizedBox(width: 6),
                ModernIconButton(
                  icon: AppIcons.delete,
                  tooltip: l10n.deleteSource,
                  color: pal.danger,
                  onPressed: widget.onDelete,
                ),
              ],
            ),
            if (hasScanWarning) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: pal.warning.withValues(alpha: 0.11),
                  borderRadius: AppRadii.smAll,
                  border:
                      Border.all(color: pal.warning.withValues(alpha: 0.32)),
                ),
                child: Row(
                  children: [
                    Icon(
                      AppIcons.warning,
                      size: 14.5,
                      color: pal.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warningFirstLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: pal.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ModernPillButton(
                      label: l10n.viewDetails,
                      compact: true,
                      variant: ModernButtonVariant.ghost,
                      onPressed: widget.onShowWarning,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
