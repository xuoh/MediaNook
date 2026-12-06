import 'package:fluent_ui/fluent_ui.dart';

import '../../../core/l10n/app_localizations.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Clickable `current / total` page indicator that opens a modern numeric jump
/// dialog when tapped, allowing exact navigation in 200+ page comics and PDFs.
class ClickablePageJumpLabel extends StatefulWidget {
  const ClickablePageJumpLabel({
    super.key,
    required this.currentPageOneBased,
    required this.totalPages,
    required this.onJumpToOneBasedPage,
    this.textStyle,
  });

  final int currentPageOneBased;
  final int totalPages;
  final ValueChanged<int> onJumpToOneBasedPage;
  final TextStyle? textStyle;

  @override
  State<ClickablePageJumpLabel> createState() => _ClickablePageJumpLabelState();
}

class _ClickablePageJumpLabelState extends State<ClickablePageJumpLabel> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final canJump = widget.totalPages > 1;
    final label = widget.totalPages <= 0
        ? '0 / 0'
        : '${widget.currentPageOneBased} / ${widget.totalPages}';

    return Tooltip(
      message: AppLocalizations.of(context).clickToJumpToPage,
      child: MouseRegion(
        cursor: canJump ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: canJump ? _openDialog : null,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _hovered && canJump
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: AppRadii.xsAll,
            ),
            child: Text(label, style: widget.textStyle),
          ),
        ),
      ),
    );
  }

  Future<void> _openDialog() async {
    final target = await showPageJumpDialog(
      context,
      currentPage: widget.currentPageOneBased,
      totalPages: widget.totalPages,
    );
    if (target != null && mounted) {
      widget.onJumpToOneBasedPage(target);
    }
  }
}

/// Shows a modern modal dialog prompting for a 1-based page number.
Future<int?> showPageJumpDialog(
  BuildContext context, {
  required int currentPage,
  required int totalPages,
}) {
  return showModernModalDialog<int>(
    context: context,
    builder: (ctx) => _FluentPageJumpDialog(
      currentPage: currentPage,
      totalPages: totalPages,
    ),
  );
}

class _FluentPageJumpDialog extends StatefulWidget {
  const _FluentPageJumpDialog({
    required this.currentPage,
    required this.totalPages,
  });

  final int currentPage;
  final int totalPages;

  @override
  State<_FluentPageJumpDialog> createState() => _FluentPageJumpDialogState();
}

class _FluentPageJumpDialogState extends State<_FluentPageJumpDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.currentPage}',
  );
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > widget.totalPages) {
      setState(() {
        _errorText = l10n.pageJumpRangeError(widget.totalPages);
      });
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    return ModernModalDialog(
      title: l10n.jumpToPage,
      subtitle: l10n.pageJumpRangeHint(widget.totalPages),
      icon: AppIcons.forward,
      maxWidth: 380,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 40,
            child: TextBox(
              controller: _controller,
              autofocus: true,
              maxLines: 1,
              unfocusedColor: Colors.transparent,
              highlightColor: Colors.transparent,
              decoration: modernInputDecoration(pal),
              keyboardType: TextInputType.number,
              onSubmitted: (_) => _submit(),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: TextStyle(fontSize: 12, color: pal.danger),
            ),
          ],
        ],
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        ModernPillButton(
          label: l10n.go,
          variant: ModernButtonVariant.primary,
          onPressed: _submit,
        ),
      ],
    );
  }
}
