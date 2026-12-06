import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/ai/ai_assistant_controller.dart';
import '../../../application/ai/ai_context_provider.dart';
import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/library_organization.dart';
import '../../../domain/entities/reader_settings.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'ai_assistant_settings_dialog.dart';
import 'modern_ui.dart';

/// Right-side collapsible Sky-Glass Copilot drawer for MediaNook V5.0.
///
/// Supports streaming LLM answers, collapsible full-app Tool Calling traces,
/// amber high-risk confirmation cards, SQLite multi-session history, live
/// context badge, Win32 microphone ASR voice input with animated RMS waveform,
/// and streaming sentence-by-sentence TTS voice replies.
class AiAssistantDrawer extends ConsumerStatefulWidget {
  const AiAssistantDrawer({
    super.key,
    this.dialogContextResolver,
  });

  final BuildContext? Function()? dialogContextResolver;

  static const double panelWidth = 392.0;

  @override
  ConsumerState<AiAssistantDrawer> createState() => _AiAssistantDrawerState();
}

class _AiAssistantDrawerState extends ConsumerState<AiAssistantDrawer> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _inputFocus = FocusNode();
  final FocusNode _keyListenerFocus = FocusNode(skipTraversal: true);
  bool _showHistory = false;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    _keyListenerFocus.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _submitText([String? overrideText]) {
    final text = (overrideText ?? _inputCtrl.text).trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();
    unawaited(ref.read(aiAssistantProvider.notifier).sendMessage(text));
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final aiState = ref.watch(aiAssistantProvider);
    final appSettings =
        ref.watch(appSettingsProvider).asData?.value ?? const AppSettings();
    final aiCfg = appSettings.aiAssistantSettings;
    final activeCtx = ref.watch(aiActiveContextProvider);
    final conversations = ref.watch(aiConversationsStreamProvider).asData?.value ??
        const <AiConversationRecord>[];

    ref.listen<AiAssistantState>(aiAssistantProvider, (prev, next) {
      if (next.draftInput != null &&
          next.draftInput!.isNotEmpty &&
          next.draftInput != prev?.draftInput) {
        _inputCtrl.text = next.draftInput!;
        _inputCtrl.selection = TextSelection.collapsed(
          offset: _inputCtrl.text.length,
        );
        ref.read(aiAssistantProvider.notifier).clearDraftInput();
      }
      if (next.messages.length != prev?.messages.length ||
          (next.messages.isNotEmpty &&
              prev?.messages.isNotEmpty == true &&
              next.messages.last.content.length !=
                  prev!.messages.last.content.length) ||
          next.pendingConfirmation != prev?.pendingConfirmation) {
        _scrollToBottom();
      }
    });

    return Container(
      key: const Key('ai_assistant_drawer'),
      width: AiAssistantDrawer.panelWidth,
      decoration: BoxDecoration(
        color: pal.sidebar,
        border: Border(
          left: BorderSide(color: pal.borderSubtle, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pal.isDark ? 0.28 : 0.08),
            blurRadius: 24,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(l10n, pal, aiState, aiCfg),
          _buildContextStrip(l10n, pal, aiCfg, activeCtx),
          Expanded(
            child: _showHistory
                ? _buildHistoryView(l10n, pal, aiState, conversations)
                : _buildMessagesArea(l10n, pal, aiState, aiCfg),
          ),
          if (aiState.pendingConfirmation != null)
            _buildConfirmationCard(l10n, pal, aiState.pendingConfirmation!),
          if (aiState.errorMessage != null && aiState.errorMessage!.isNotEmpty)
            _buildErrorBanner(pal, aiState.errorMessage!),
          _buildComposer(l10n, pal, aiState),
        ],
      ),
    );
  }

  Widget _buildHeader(
    AppLocalizations l10n,
    AppPalette pal,
    AiAssistantState aiState,
    AiAssistantSettings aiCfg,
  ) {
    final autoSpeak = aiCfg.voiceReply.autoSpeakReplies;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: pal.borderSubtle, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: pal.accentSoft,
              borderRadius: AppRadii.smAll,
            ),
            child: Icon(AppIcons.botFilled, size: 16, color: pal.accent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.aiAssistantTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: pal.textPrimary,
                  ),
                ),
                Text(
                  '${aiCfg.activeProfile.name} · ${aiCfg.activeProfile.model}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: pal.textTertiary),
                ),
              ],
            ),
          ),
          ModernIconButton(
            key: const Key('ai_history_toggle_btn'),
            icon: AppIcons.history,
            tooltip: l10n.aiHistoryTitle,
            active: _showHistory,
            size: 30,
            iconSize: 16,
            onPressed: () => setState(() => _showHistory = !_showHistory),
          ),
          const SizedBox(width: 2),
          ModernIconButton(
            key: const Key('ai_new_chat_btn'),
            icon: AppIcons.add,
            tooltip: l10n.aiNewChat,
            size: 30,
            iconSize: 16,
            onPressed: () {
              setState(() => _showHistory = false);
              ref.read(aiAssistantProvider.notifier).startNewConversation();
            },
          ),
          const SizedBox(width: 2),
          ModernIconButton(
            key: const Key('ai_auto_speak_toggle_btn'),
            icon: autoSpeak ? AppIcons.volume : AppIcons.volumeMute,
            tooltip: l10n.aiAutoSpeakToggleTooltip,
            active: autoSpeak,
            size: 30,
            iconSize: 16,
            onPressed: () {
              unawaited(
                ref.read(appSettingsProvider.notifier).updateAiAssistantSettings(
                      aiCfg.copyWith(
                        voiceReply: aiCfg.voiceReply.copyWith(
                          autoSpeakReplies: !autoSpeak,
                        ),
                      ),
                    ),
              );
            },
          ),
          const SizedBox(width: 2),
          ModernIconButton(
            key: const Key('ai_settings_open_btn'),
            icon: AppIcons.settings,
            tooltip: l10n.aiSettingsTooltip,
            size: 30,
            iconSize: 16,
            onPressed: () => showAiAssistantSettingsDialog(
              context: widget.dialogContextResolver?.call() ?? context,
              ref: ref,
            ),
          ),
          const SizedBox(width: 2),
          ModernIconButton(
            key: const Key('ai_drawer_close_btn'),
            icon: AppIcons.close,
            tooltip: l10n.close,
            size: 30,
            iconSize: 16,
            onPressed: () =>
                ref.read(aiAssistantProvider.notifier).closeDrawer(),
          ),
        ],
      ),
    );
  }

  Widget _buildContextStrip(
    AppLocalizations l10n,
    AppPalette pal,
    AiAssistantSettings aiCfg,
    AiActiveContextSnapshot ctx,
  ) {
    final enabled = aiCfg.includeActiveContext;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: pal.surface1.withValues(alpha: 0.65),
        border: Border(bottom: BorderSide(color: pal.borderSubtle, width: 1)),
      ),
      child: Row(
        children: [
          Icon(
            AppIcons.sparkles,
            size: 13.5,
            color: enabled ? pal.accent : pal.textTertiary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${l10n.aiContextBadgePrefix}${ctx.displaySummary}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: enabled ? pal.textSecondary : pal.textTertiary,
                decoration: enabled ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
          const SizedBox(width: 6),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () {
                unawaited(
                  ref
                      .read(appSettingsProvider.notifier)
                      .updateAiAssistantSettings(
                        aiCfg.copyWith(includeActiveContext: !enabled),
                      ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: enabled ? pal.accentSoft : pal.surface2,
                  borderRadius: AppRadii.fullAll,
                ),
                child: Text(
                  enabled ? 'ON' : 'OFF',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: enabled ? pal.accentText : pal.textTertiary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryView(
    AppLocalizations l10n,
    AppPalette pal,
    AiAssistantState aiState,
    List<AiConversationRecord> conversations,
  ) {
    if (conversations.isEmpty) {
      return Center(
        child: Text(
          l10n.aiHistoryEmpty,
          style: TextStyle(fontSize: 12.5, color: pal.textTertiary),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: conversations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final conv = conversations[i];
        final isActive = conv.uuid == aiState.activeConversationUuid;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              setState(() => _showHistory = false);
              unawaited(
                ref
                    .read(aiAssistantProvider.notifier)
                    .selectConversation(conv.uuid),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: isActive ? pal.accentSoft : pal.surface1,
                borderRadius: AppRadii.smAll,
                border: Border.all(
                  color: isActive
                      ? pal.accent.withValues(alpha: 0.4)
                      : pal.borderSubtle,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    AppIcons.chat,
                    size: 14,
                    color: isActive ? pal.accent : pal.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      conv.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                        color: pal.textPrimary,
                      ),
                    ),
                  ),
                  ModernIconButton(
                    icon: AppIcons.delete,
                    size: 24,
                    iconSize: 13.5,
                    onPressed: () => unawaited(
                      ref
                          .read(aiAssistantProvider.notifier)
                          .deleteConversation(conv.uuid),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessagesArea(
    AppLocalizations l10n,
    AppPalette pal,
    AiAssistantState aiState,
    AiAssistantSettings aiCfg,
  ) {
    if (aiState.messages.isEmpty) {
      final starters = <String>[
        l10n.aiStarterSummary,
        l10n.aiStarterOrganize,
        l10n.aiStarterAudio,
        l10n.aiStarterReport,
      ];
      final hasKey = aiCfg.activeProfile.apiKey.trim().isNotEmpty ||
          aiCfg.activeProfile.baseUrl.contains('127.0.0.1') ||
          aiCfg.activeProfile.baseUrl.contains('localhost');

      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadii.mdAll,
                ),
                child: Icon(AppIcons.botFilled, size: 26, color: pal.accent),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.aiAssistantTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: pal.textPrimary,
              ),
            ),
            if (!hasKey) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                  borderRadius: AppRadii.smAll,
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.aiNotConfiguredHint,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: pal.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ModernPillButton(
                        label: l10n.aiSettingsTitle,
                        icon: AppIcons.settings,
                        compact: true,
                        variant: ModernButtonVariant.primary,
                        onPressed: () => showAiAssistantSettingsDialog(
                          context: context,
                          ref: ref,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            for (final prompt in starters)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _submitText(prompt),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: pal.surface1,
                        borderRadius: AppRadii.smAll,
                        border: Border.all(color: pal.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.sparkles,
                            size: 14,
                            color: pal.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              prompt,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                          Icon(
                            AppIcons.chevronRight,
                            size: 14,
                            color: pal.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return ListView.separated(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: aiState.messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _AiMessageBubble(
        message: aiState.messages[index],
        onCopy: (text) {
          unawaited(Clipboard.setData(ClipboardData(text: text)));
          showModernToast(
            context,
            title: l10n.aiAssistantTitle,
            message: l10n.aiCopiedToast,
          );
        },
        onSpeak: (text) =>
            unawaited(ref.read(aiAssistantProvider.notifier).speakMessage(text)),
      ),
    );
  }

  Widget _buildConfirmationCard(
    AppLocalizations l10n,
    AppPalette pal,
    AiPendingConfirmation pending,
  ) {
    return Container(
      key: const Key('ai_confirmation_card'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: pal.isDark ? 0.16 : 0.10),
        borderRadius: AppRadii.mdAll,
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                AppIcons.warning,
                size: 16,
                color: Color(0xFFF59E0B),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.aiConfirmActionTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD97706),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pending.title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            pending.description,
            style: TextStyle(fontSize: 12, color: pal.textSecondary),
          ),
          if (pending.affectedItems.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final item in pending.affectedItems)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: pal.surface1,
                      borderRadius: AppRadii.xsAll,
                      border: Border.all(color: pal.borderSubtle),
                    ),
                    child: Text(
                      item,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: pal.textPrimary),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ModernPillButton(
                key: const Key('ai_confirm_reject_btn'),
                label: l10n.aiConfirmReject,
                compact: true,
                variant: ModernButtonVariant.ghost,
                onPressed: () => unawaited(
                  ref.read(aiAssistantProvider.notifier).rejectConfirmation(),
                ),
              ),
              const SizedBox(width: 8),
              ModernPillButton(
                key: const Key('ai_confirm_approve_btn'),
                label: l10n.aiConfirmApprove,
                icon: AppIcons.check,
                compact: true,
                variant: ModernButtonVariant.primary,
                onPressed: () => unawaited(
                  ref.read(aiAssistantProvider.notifier).approveConfirmation(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(AppPalette pal, String error) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.12),
        borderRadius: AppRadii.smAll,
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(AppIcons.warning, size: 15, color: Color(0xFFEF4444)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: pal.textPrimary),
            ),
          ),
          ModernIconButton(
            icon: AppIcons.close,
            size: 22,
            iconSize: 13,
            onPressed: () => ref.read(aiAssistantProvider.notifier).clearError(),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(
    AppLocalizations l10n,
    AppPalette pal,
    AiAssistantState aiState,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: pal.borderSubtle, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (aiState.isRecording || aiState.isTranscribing || aiState.isSpeaking)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: aiState.isRecording
                      ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                      : pal.accentSoft,
                  borderRadius: AppRadii.smAll,
                ),
                child: Row(
                  children: [
                    if (aiState.isRecording) ...[
                      _VoiceWaveformBars(amplitude: aiState.recordingAmplitude),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.aiVoiceRecordingHint,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ),
                      ModernIconButton(
                        icon: AppIcons.close,
                        tooltip: l10n.aiVoiceCancelTooltip,
                        size: 24,
                        iconSize: 14,
                        onPressed: () => unawaited(
                          ref
                              .read(aiAssistantProvider.notifier)
                              .cancelVoiceInput(),
                        ),
                      ),
                    ] else if (aiState.isTranscribing) ...[
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: ProgressRing(strokeWidth: 2, activeColor: pal.accent),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.aiVoiceTranscribingHint,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: pal.accentText,
                          ),
                        ),
                      ),
                    ] else if (aiState.isSpeaking) ...[
                      Icon(AppIcons.volume, size: 14, color: pal.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.aiStopSpeakingTooltip,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: pal.accentText,
                          ),
                        ),
                      ),
                      ModernPillButton(
                        label: l10n.onlineStopSearch,
                        icon: AppIcons.volumeMute,
                        compact: true,
                        onPressed: () => unawaited(
                          ref.read(aiAssistantProvider.notifier).stopSpeaking(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ModernIconButton(
                key: const Key('ai_voice_record_btn'),
                icon: aiState.isRecording ? AppIcons.micOff : AppIcons.mic,
                tooltip: aiState.isRecording
                    ? l10n.aiVoiceStopTooltip
                    : l10n.aiVoiceRecordTooltip,
                active: aiState.isRecording,
                size: 34,
                iconSize: 17,
                onPressed: aiState.isTranscribing
                    ? null
                    : () {
                        final ctrl = ref.read(aiAssistantProvider.notifier);
                        if (aiState.isRecording) {
                          unawaited(ctrl.stopVoiceInputAndTranscribe());
                        } else {
                          unawaited(ctrl.startVoiceInput());
                        }
                      },
              ),
              const SizedBox(width: 6),
              Expanded(
                child: KeyboardListener(
                  focusNode: _keyListenerFocus,
                  onKeyEvent: (event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.enter) {
                      final keys = HardwareKeyboard.instance.logicalKeysPressed;
                      final shiftHeld =
                          keys.contains(LogicalKeyboardKey.shiftLeft) ||
                              keys.contains(LogicalKeyboardKey.shiftRight);
                      if (!shiftHeld && !aiState.isGenerating) {
                        _submitText();
                      }
                    }
                  },
                  child: TextBox(
                    key: const Key('ai_chat_input_box'),
                    controller: _inputCtrl,
                    focusNode: _inputFocus,
                    placeholder: l10n.aiInputPlaceholder,
                    minLines: 1,
                    maxLines: 4,
                    unfocusedColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    decoration: modernInputDecoration(pal),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) {
                      if (!aiState.isGenerating) _submitText();
                    },
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (aiState.isGenerating)
                ModernIconButton(
                  key: const Key('ai_stop_gen_btn'),
                  icon: AppIcons.close,
                  tooltip: l10n.onlineStopSearch,
                  active: true,
                  size: 34,
                  iconSize: 17,
                  onPressed: () =>
                      ref.read(aiAssistantProvider.notifier).cancelGeneration(),
                )
              else
                ModernIconButton(
                  key: const Key('ai_send_btn'),
                  icon: AppIcons.send,
                  tooltip: l10n.aiAssistantTitle,
                  active: true,
                  size: 34,
                  iconSize: 17,
                  onPressed: () => _submitText(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AiMessageBubble extends StatefulWidget {
  const _AiMessageBubble({
    required this.message,
    required this.onCopy,
    required this.onSpeak,
  });

  final AiUiMessage message;
  final ValueChanged<String> onCopy;
  final ValueChanged<String> onSpeak;

  @override
  State<_AiMessageBubble> createState() => _AiMessageBubbleState();
}

class _AiMessageBubbleState extends State<_AiMessageBubble> {
  bool _tracesExpanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;
    final msg = widget.message;
    final isUser = msg.role == 'user';

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 344),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isUser ? pal.accentSoft : pal.surface1,
            borderRadius: AppRadii.mdAll,
            border: Border.all(
              color: isUser
                  ? pal.accent.withValues(alpha: 0.35)
                  : pal.borderSubtle,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isUser && msg.toolTraces.isNotEmpty) ...[
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _tracesExpanded = !_tracesExpanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pal.surface2,
                        borderRadius: AppRadii.xsAll,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(AppIcons.flash, size: 12.5, color: pal.accent),
                          const SizedBox(width: 5),
                          Text(
                            l10n.aiToolExecutedBadge(msg.toolTraces.length),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: pal.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _tracesExpanded
                                ? AppIcons.expandUp
                                : AppIcons.chevronDown,
                            size: 12,
                            color: pal.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_tracesExpanded) ...[
                  const SizedBox(height: 6),
                  for (final tr in msg.toolTraces)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            tr.ok ? AppIcons.checkCircle : AppIcons.warning,
                            size: 13,
                            color: tr.ok
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${tr.toolName}: ${tr.resultSummary}',
                              style: TextStyle(
                                fontSize: 11,
                                color: pal.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (msg.content.isNotEmpty) const SizedBox(height: 6),
              ],
              if (msg.content.isNotEmpty)
                SelectableText(
                  msg.content,
                  style: TextStyle(
                    fontSize: 12.8,
                    height: 1.5,
                    color: pal.textPrimary,
                  ),
                )
              else if (msg.isStreaming)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: ProgressRing(strokeWidth: 2, activeColor: pal.accent),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '…',
                      style: TextStyle(fontSize: 12, color: pal.textTertiary),
                    ),
                  ],
                ),
              if (!isUser && !msg.isStreaming && msg.content.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ModernIconButton(
                      icon: AppIcons.copy,
                      tooltip: l10n.aiCopyMessageTooltip,
                      size: 24,
                      iconSize: 13.5,
                      onPressed: () => widget.onCopy(msg.content),
                    ),
                    const SizedBox(width: 2),
                    ModernIconButton(
                      icon: AppIcons.volume,
                      tooltip: l10n.aiSpeakMessageTooltip,
                      size: 24,
                      iconSize: 13.5,
                      onPressed: () => widget.onSpeak(msg.content),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceWaveformBars extends StatelessWidget {
  const _VoiceWaveformBars({required this.amplitude});

  final double amplitude;

  @override
  Widget build(BuildContext context) {
    final factors = const [0.45, 0.85, 1.0, 0.72, 0.5];
    final clamped = amplitude.clamp(0.08, 1.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (final f in factors)
          AnimatedContainer(
            duration: const Duration(milliseconds: 60),
            width: 3,
            height: (4 + 14 * clamped * f).clamp(4.0, 18.0),
            margin: const EdgeInsets.symmetric(horizontal: 1.2),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              borderRadius: AppRadii.fullAll,
            ),
          ),
      ],
    );
  }
}
