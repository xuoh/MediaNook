import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/book_reader/reading_notes_exporter.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/reading_progress.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Opens a Sky-Glass modal dialog allowing the user to preview and export a
/// book's highlights & bookmarks to Markdown (`.md`), JSON (`.json`), or
/// copy Markdown directly to the system clipboard.
Future<void> showReadingNotesExportDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String bookTitle,
  String? author,
  required List<BookBookmark> bookmarks,
  Map<int, String> chapterTitles = const {},
  bool isPdf = false,
}) {
  return showModernModalDialog<void>(
    context: context,
    builder: (_) => _ReadingNotesExportDialog(
      ref: ref,
      bookTitle: bookTitle,
      author: author,
      bookmarks: bookmarks,
      chapterTitles: chapterTitles,
      isPdf: isPdf,
    ),
  );
}

class _ReadingNotesExportDialog extends StatefulWidget {
  const _ReadingNotesExportDialog({
    required this.ref,
    required this.bookTitle,
    this.author,
    required this.bookmarks,
    this.chapterTitles = const {},
    this.isPdf = false,
  });

  final WidgetRef ref;
  final String bookTitle;
  final String? author;
  final List<BookBookmark> bookmarks;
  final Map<int, String> chapterTitles;
  final bool isPdf;

  @override
  State<_ReadingNotesExportDialog> createState() =>
      _ReadingNotesExportDialogState();
}

class _ReadingNotesExportDialogState extends State<_ReadingNotesExportDialog> {
  bool _saving = false;

  bool get _isZh =>
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

  String _buildMarkdown() => ReadingNotesExporter.formatMarkdown(
        bookTitle: widget.bookTitle,
        author: widget.author,
        bookmarks: widget.bookmarks,
        chapterTitles: widget.chapterTitles,
        isPdf: widget.isPdf,
        isZh: _isZh,
      );

  String _buildJson() => ReadingNotesExporter.formatJson(
        bookTitle: widget.bookTitle,
        author: widget.author,
        bookmarks: widget.bookmarks,
        chapterTitles: widget.chapterTitles,
        isPdf: widget.isPdf,
      );

  Future<void> _saveToFile({required bool asJson}) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final stem = ReadingNotesExporter.sanitizeFileName(widget.bookTitle);
    final ext = asJson ? 'json' : 'md';
    final suffix = _isZh ? '_读书笔记' : '_notes';
    final loc = await getSaveLocation(
      suggestedName: '$stem$suffix.$ext',
      acceptedTypeGroups: [
        XTypeGroup(
          label: asJson ? 'JSON' : 'Markdown',
          extensions: [ext],
        ),
      ],
    );
    if (loc == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final content = asJson ? _buildJson() : _buildMarkdown();
      await widget.ref
          .read(desktopFileExportServiceProvider)
          .writeUtf8File(loc.path, content);
      if (!mounted) return;
      Navigator.of(context).pop();
      showModernToast(
        context,
        title: l10n.readerExportSuccessTitle,
        message: l10n.readerExportSuccessMsg(loc.path),
        severity: ModernToastSeverity.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showModernToast(
        context,
        title: l10n.readerExportFailedTitle,
        message: '$e',
        severity: ModernToastSeverity.error,
      );
    }
  }

  Future<void> _copyMarkdown() async {
    final l10n = AppLocalizations.of(context);
    final md = _buildMarkdown();
    await Clipboard.setData(ClipboardData(text: md));
    if (!mounted) return;
    Navigator.of(context).pop();
    showModernToast(
      context,
      title: l10n.readerExportCopiedTitle,
      message: l10n.readerExportCopiedMsg(widget.bookmarks.length),
      severity: ModernToastSeverity.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final summary = ReadingNotesExporter.summarize(
      widget.bookmarks,
      isPdf: widget.isPdf,
    );
    final preview = _buildMarkdown();

    return ModernModalDialog(
      title: l10n.readerExportNotesTitle,
      subtitle: l10n.readerExportNotesSubtitle(
        summary.totalCount,
        summary.highlightCount,
        summary.bookmarkCount,
      ),
      icon: AppIcons.share,
      maxWidth: 580,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 220,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: pal.surface1,
              borderRadius: AppRadii.smAll,
              border: Border.all(color: pal.borderSubtle),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                preview,
                key: const Key('reading_notes_export_preview'),
                style: TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 12,
                  height: 1.5,
                  color: pal.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              ModernPillButton(
                key: const Key('reading_notes_copy_md_btn'),
                icon: AppIcons.copy,
                label: l10n.readerCopyMarkdownBtn,
                variant: ModernButtonVariant.subtle,
                onPressed: _saving ? null : () => _copyMarkdown(),
              ),
              ModernPillButton(
                key: const Key('reading_notes_export_json_btn'),
                icon: AppIcons.code,
                label: l10n.readerExportJsonBtn,
                variant: ModernButtonVariant.subtle,
                onPressed: _saving ? null : () => _saveToFile(asJson: true),
              ),
              ModernPillButton(
                key: const Key('reading_notes_export_md_btn'),
                icon: AppIcons.download,
                label: l10n.readerExportMarkdownBtn,
                variant: ModernButtonVariant.primary,
                loading: _saving,
                onPressed: _saving ? null : () => _saveToFile(asJson: false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
