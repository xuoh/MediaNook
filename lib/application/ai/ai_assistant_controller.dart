import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/datasources/ai_assistant_service.dart';
import '../../domain/datasources/book_speech.dart';
import '../../domain/entities/reader_settings.dart';
import '../providers/app_providers.dart';
import 'ai_context_provider.dart';
import 'ai_tool_registry.dart';

const Object _aiUnset = Object();

/// Single executed (or rejected) tool call displayed inside an assistant message.
class AiToolTraceItem {
  const AiToolTraceItem({
    required this.toolName,
    required this.argumentsSummary,
    required this.resultSummary,
    required this.ok,
    this.wasConfirmed = false,
    this.wasRejected = false,
  });

  final String toolName;
  final String argumentsSummary;
  final String resultSummary;
  final bool ok;
  final bool wasConfirmed;
  final bool wasRejected;
}

/// UI-ready chat bubble model rendered inside `AiAssistantDrawer`.
class AiUiMessage {
  const AiUiMessage({
    required this.id,
    required this.role,
    required this.content,
    this.toolTraces = const <AiToolTraceItem>[],
    this.isStreaming = false,
    this.error,
    required this.createdAt,
  });

  final String id;
  final String role; // user | assistant
  final String content;
  final List<AiToolTraceItem> toolTraces;
  final bool isStreaming;
  final String? error;
  final DateTime createdAt;

  AiUiMessage copyWith({
    String? content,
    List<AiToolTraceItem>? toolTraces,
    bool? isStreaming,
    Object? error = _aiUnset,
  }) =>
      AiUiMessage(
        id: id,
        role: role,
        content: content ?? this.content,
        toolTraces: toolTraces ?? this.toolTraces,
        isStreaming: isStreaming ?? this.isStreaming,
        error: identical(error, _aiUnset) ? this.error : error as String?,
        createdAt: createdAt,
      );
}

/// Immutable state snapshot for the right-side collapsible AI Assistant panel.
class AiAssistantState {
  const AiAssistantState({
    this.isDrawerOpen = false,
    this.activeConversationUuid,
    this.messages = const <AiUiMessage>[],
    this.isGenerating = false,
    this.isRecording = false,
    this.isTranscribing = false,
    this.isSpeaking = false,
    this.recordingAmplitude = 0.0,
    this.pendingConfirmation,
    this.errorMessage,
    this.draftInput,
  });

  final bool isDrawerOpen;
  final String? activeConversationUuid;
  final List<AiUiMessage> messages;
  final bool isGenerating;
  final bool isRecording;
  final bool isTranscribing;
  final bool isSpeaking;
  final double recordingAmplitude;
  final AiPendingConfirmation? pendingConfirmation;
  final String? errorMessage;
  final String? draftInput;

  AiAssistantState copyWith({
    bool? isDrawerOpen,
    Object? activeConversationUuid = _aiUnset,
    List<AiUiMessage>? messages,
    bool? isGenerating,
    bool? isRecording,
    bool? isTranscribing,
    bool? isSpeaking,
    double? recordingAmplitude,
    Object? pendingConfirmation = _aiUnset,
    Object? errorMessage = _aiUnset,
    Object? draftInput = _aiUnset,
  }) =>
      AiAssistantState(
        isDrawerOpen: isDrawerOpen ?? this.isDrawerOpen,
        activeConversationUuid: identical(activeConversationUuid, _aiUnset)
            ? this.activeConversationUuid
            : activeConversationUuid as String?,
        messages: messages ?? this.messages,
        isGenerating: isGenerating ?? this.isGenerating,
        isRecording: isRecording ?? this.isRecording,
        isTranscribing: isTranscribing ?? this.isTranscribing,
        isSpeaking: isSpeaking ?? this.isSpeaking,
        recordingAmplitude: recordingAmplitude ?? this.recordingAmplitude,
        pendingConfirmation: identical(pendingConfirmation, _aiUnset)
            ? this.pendingConfirmation
            : pendingConfirmation as AiPendingConfirmation?,
        errorMessage: identical(errorMessage, _aiUnset)
            ? this.errorMessage
            : errorMessage as String?,
        draftInput: identical(draftInput, _aiUnset)
            ? this.draftInput
            : draftInput as String?,
      );
}

class _PausedToolExecution {
  _PausedToolExecution({
    required this.conversationUuid,
    required this.assistantMsgId,
    required this.history,
    required this.remainingCalls,
    required this.round,
    required this.maxRounds,
    required this.autoSpeak,
  });

  final String conversationUuid;
  final String assistantMsgId;
  final List<AiChatTurnMessage> history;
  final List<AiToolCall> remainingCalls;
  final int round;
  final int maxRounds;
  final bool autoSpeak;
}

/// Manages persistent multi-session AI conversations, SSE streaming, full-app
/// tool calling with tiered safety confirmations, native Win32 microphone ASR
/// recording, and streaming sentence-by-sentence TTS voice replies.
class AiAssistantController extends Notifier<AiAssistantState> {
  final List<AiChatTurnMessage> _turnHistory = <AiChatTurnMessage>[];
  bool _cancelRequested = false;
  int _msgSeq = 0;
  _PausedToolExecution? _paused;
  StreamSubscription<double>? _amplitudeSub;

  // Voice-reply streaming TTS queue state
  final Queue<String> _speechQueue = Queue<String>();
  bool _speechPumpRunning = false;
  int _speechEpoch = 0;
  SpeechCancellation? _speechCancel;
  BookSpeechOutput? _speechOutput;

  @override
  AiAssistantState build() {
    ref.onDispose(() {
      _cancelRequested = true;
      unawaited(_amplitudeSub?.cancel());
      unawaited(stopSpeaking());
      final out = _speechOutput;
      _speechOutput = null;
      if (out != null) {
        unawaited(out.dispose());
      }
    });
    return const AiAssistantState();
  }

  void toggleDrawer() {
    state = state.copyWith(isDrawerOpen: !state.isDrawerOpen);
  }

  void openDrawer() {
    if (!state.isDrawerOpen) {
      state = state.copyWith(isDrawerOpen: true);
    }
  }

  void closeDrawer() {
    if (state.isDrawerOpen) {
      state = state.copyWith(isDrawerOpen: false);
    }
  }

  void clearDraftInput() {
    if (state.draftInput != null) {
      state = state.copyWith(draftInput: null);
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  void startNewConversation() {
    cancelGeneration();
    unawaited(stopSpeaking());
    _paused = null;
    _turnHistory.clear();
    state = state.copyWith(
      activeConversationUuid: null,
      messages: const <AiUiMessage>[],
      pendingConfirmation: null,
      errorMessage: null,
    );
  }

  Future<void> selectConversation(String conversationUuid) async {
    cancelGeneration();
    unawaited(stopSpeaking());
    _paused = null;
    _turnHistory.clear();

    final rows = await ref
        .read(libraryOrganizationRepositoryProvider)
        .getAiMessages(conversationUuid);
    if (!ref.mounted) return;

    final uiMessages = <AiUiMessage>[];
    final pendingTraces = <AiToolTraceItem>[];

    for (final row in rows) {
      if (row.role == 'user') {
        _turnHistory.add(AiChatTurnMessage(role: 'user', content: row.content));
        uiMessages.add(
          AiUiMessage(
            id: row.uuid,
            role: 'user',
            content: row.content,
            createdAt: row.createdAt,
          ),
        );
      } else if (row.role == 'assistant') {
        final calls = _decodeToolCalls(row.toolCallsJson);
        _turnHistory.add(
          AiChatTurnMessage(
            role: 'assistant',
            content: row.content,
            toolCalls: calls,
          ),
        );
        if (row.content.trim().isNotEmpty || calls.isEmpty) {
          uiMessages.add(
            AiUiMessage(
              id: row.uuid,
              role: 'assistant',
              content: row.content,
              toolTraces: List<AiToolTraceItem>.from(pendingTraces),
              createdAt: row.createdAt,
            ),
          );
          pendingTraces.clear();
        }
      } else if (row.role == 'tool') {
        _turnHistory.add(
          AiChatTurnMessage(
            role: 'tool',
            content: row.content,
            toolCallId: row.toolCallId,
            toolName: row.toolName,
          ),
        );
        final parsed = _tryDecodeMap(row.content);
        final ok = parsed['ok'] as bool? ?? !parsed.containsKey('error');
        final summary = (parsed['summary'] as String?) ??
            (parsed['error'] as String?) ??
            (row.toolName ?? 'tool');
        pendingTraces.add(
          AiToolTraceItem(
            toolName: row.toolName ?? 'tool',
            argumentsSummary: '',
            resultSummary: summary,
            ok: ok,
          ),
        );
      }
    }

    if (pendingTraces.isNotEmpty) {
      if (uiMessages.isNotEmpty && uiMessages.last.role == 'assistant') {
        final last = uiMessages.removeLast();
        uiMessages.add(
          last.copyWith(toolTraces: [...last.toolTraces, ...pendingTraces]),
        );
      } else {
        uiMessages.add(
          AiUiMessage(
            id: _nextLocalId(),
            role: 'assistant',
            content: '',
            toolTraces: pendingTraces,
            createdAt: DateTime.now(),
          ),
        );
      }
    }

    state = state.copyWith(
      activeConversationUuid: conversationUuid,
      messages: uiMessages,
      pendingConfirmation: null,
      errorMessage: null,
    );
  }

  Future<void> deleteConversation(String conversationUuid) async {
    await ref
        .read(libraryOrganizationRepositoryProvider)
        .deleteAiConversation(conversationUuid);
    if (!ref.mounted) return;
    if (state.activeConversationUuid == conversationUuid) {
      startNewConversation();
    }
  }

  void cancelGeneration() {
    _cancelRequested = true;
    _paused = null;
    if (state.isGenerating || state.pendingConfirmation != null) {
      final updated = [
        for (final m in state.messages)
          m.isStreaming ? m.copyWith(isStreaming: false) : m,
      ];
      state = state.copyWith(
        messages: updated,
        isGenerating: false,
        pendingConfirmation: null,
      );
    }
  }

  /// Sends a text prompt, streams LLM output, executes safe tools automatically,
  /// pauses for high-risk confirmations, and optionally voices replies via TTS.
  Future<void> sendMessage(
    String rawText, {
    bool? forceAutoSpeak,
  }) async {
    final text = rawText.trim();
    if (text.isEmpty || state.isGenerating) return;

    final appSettings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final aiSettings = appSettings.aiAssistantSettings;
    final profile = aiSettings.activeProfile;
    if (!profile.isConfigured) {
      state = state.copyWith(
        errorMessage: '请先在 AI 设置中配置接口地址（Base URL）与模型名称。',
      );
      return;
    }

    unawaited(stopSpeaking());
    _cancelRequested = false;
    _paused = null;

    final orgRepo = ref.read(libraryOrganizationRepositoryProvider);
    var convUuid = state.activeConversationUuid;
    if (convUuid == null || convUuid.isEmpty) {
      final title = text.length > 28 ? '${text.substring(0, 28)}…' : text;
      final created = await orgRepo.createAiConversation(
        title: title,
        profileId: profile.id,
        systemPrompt: profile.systemPrompt,
      );
      if (!ref.mounted) return;
      convUuid = created.uuid;
    }

    final userRecord = await orgRepo.appendAiMessage(
      conversationUuid: convUuid,
      role: 'user',
      content: text,
    );
    if (!ref.mounted) return;

    _turnHistory.add(AiChatTurnMessage(role: 'user', content: text));
    final assistantMsgId = _nextLocalId();

    state = state.copyWith(
      activeConversationUuid: convUuid,
      isGenerating: true,
      pendingConfirmation: null,
      errorMessage: null,
      draftInput: null,
      messages: [
        ...state.messages,
        AiUiMessage(
          id: userRecord.uuid,
          role: 'user',
          content: text,
          createdAt: userRecord.createdAt,
        ),
        AiUiMessage(
          id: assistantMsgId,
          role: 'assistant',
          content: '',
          isStreaming: true,
          createdAt: DateTime.now(),
        ),
      ],
    );

    final autoSpeak = forceAutoSpeak ?? aiSettings.voiceReply.autoSpeakReplies;
    await _runAgentLoop(
      conversationUuid: convUuid,
      assistantMsgId: assistantMsgId,
      round: 0,
      maxRounds: aiSettings.maxToolRounds,
      autoSpeak: autoSpeak,
    );
  }

  /// Executes the currently paused high-risk tool call and resumes the agent.
  Future<void> approveConfirmation() async {
    final pending = state.pendingConfirmation;
    final paused = _paused;
    if (pending == null || paused == null) return;

    _paused = null;
    state = state.copyWith(
      pendingConfirmation: null,
      isGenerating: true,
      errorMessage: null,
    );

    final exec = await AiToolRegistry.execute(ref, pending.toolCall);
    if (!ref.mounted) return;

    await _recordToolOutcome(
      conversationUuid: paused.conversationUuid,
      assistantMsgId: paused.assistantMsgId,
      call: pending.toolCall,
      exec: exec,
      wasConfirmed: true,
      wasRejected: false,
    );

    await _processToolCallsQueue(
      conversationUuid: paused.conversationUuid,
      assistantMsgId: paused.assistantMsgId,
      calls: paused.remainingCalls,
      round: paused.round,
      maxRounds: paused.maxRounds,
      autoSpeak: paused.autoSpeak,
    );
  }

  /// Rejects the paused high-risk tool call and lets the LLM respond cleanly.
  Future<void> rejectConfirmation() async {
    final pending = state.pendingConfirmation;
    final paused = _paused;
    if (pending == null || paused == null) return;

    _paused = null;
    state = state.copyWith(
      pendingConfirmation: null,
      isGenerating: true,
      errorMessage: null,
    );

    const exec = (
      ok: false,
      summary: '用户取消了此操作',
      data: <String, dynamic>{'ok': false, 'cancelledByUser': true},
    );
    await _recordToolOutcome(
      conversationUuid: paused.conversationUuid,
      assistantMsgId: paused.assistantMsgId,
      call: pending.toolCall,
      exec: exec,
      wasConfirmed: false,
      wasRejected: true,
    );

    await _processToolCallsQueue(
      conversationUuid: paused.conversationUuid,
      assistantMsgId: paused.assistantMsgId,
      calls: paused.remainingCalls,
      round: paused.round,
      maxRounds: paused.maxRounds,
      autoSpeak: paused.autoSpeak,
    );
  }

  Future<void> _runAgentLoop({
    required String conversationUuid,
    required String assistantMsgId,
    required int round,
    required int maxRounds,
    required bool autoSpeak,
  }) async {
    final appSettings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final aiSettings = appSettings.aiAssistantSettings;
    final profile = aiSettings.activeProfile;
    final chatService = ref.read(aiChatServiceProvider);
    final orgRepo = ref.read(libraryOrganizationRepositoryProvider);

    var currentRound = round;
    try {
      while (currentRound < maxRounds) {
        if (_cancelRequested || !ref.mounted) break;

        final systemPrompt = _buildSystemPrompt(aiSettings);
        final requestMessages = <AiChatTurnMessage>[
          AiChatTurnMessage(role: 'system', content: systemPrompt),
          ..._turnHistory,
        ];

        final textBuffer = StringBuffer();
        var speechCarry = '';
        var assembledCalls = const <AiToolCall>[];

        await for (final delta in chatService.streamChatCompletion(
          profile: profile,
          messages: requestMessages,
          tools: AiToolRegistry.openAiToolSchemas,
          httpProxy: appSettings.videoScraperSettings.httpProxy,
          followSystemProxy: appSettings.onlineSourceSettings.followSystemProxy,
          isCancelled: () => _cancelRequested || !ref.mounted,
        )) {
          if (_cancelRequested || !ref.mounted) break;

          if (delta.textDelta.isNotEmpty) {
            textBuffer.write(delta.textDelta);
            _appendAssistantText(assistantMsgId, delta.textDelta);

            if (autoSpeak) {
              speechCarry += delta.textDelta;
              while (true) {
                final extracted = extractCompleteSpeechSentence(speechCarry);
                if (extracted == null) break;
                _enqueueSpeech(extracted.sentence);
                speechCarry = extracted.remaining;
              }
            }
          }

          if (delta.isDone && delta.toolCalls.isNotEmpty) {
            assembledCalls = delta.toolCalls;
          }
        }

        if (_cancelRequested || !ref.mounted) break;

        final fullRoundText = textBuffer.toString();

        // Flush any remaining unspoken trailing text if this was a final reply.
        if (autoSpeak && assembledCalls.isEmpty && speechCarry.trim().isNotEmpty) {
          _enqueueSpeech(speechCarry.trim());
        }

        _turnHistory.add(
          AiChatTurnMessage(
            role: 'assistant',
            content: fullRoundText,
            toolCalls: assembledCalls,
          ),
        );
        await orgRepo.appendAiMessage(
          conversationUuid: conversationUuid,
          role: 'assistant',
          content: fullRoundText,
          toolCallsJson: assembledCalls.isEmpty
              ? null
              : jsonEncode([for (final c in assembledCalls) c.toOpenAiJson()]),
        );
        if (!ref.mounted) return;

        if (assembledCalls.isEmpty) {
          break;
        }

        final paused = await _processToolCallsQueue(
          conversationUuid: conversationUuid,
          assistantMsgId: assistantMsgId,
          calls: assembledCalls,
          round: currentRound + 1,
          maxRounds: maxRounds,
          autoSpeak: autoSpeak,
          resumeLoopWhenDone: false,
        );
        if (paused || _cancelRequested || !ref.mounted) {
          return;
        }

        // Insert a visual separator if assistant already spoke text before tool calls.
        if (fullRoundText.trim().isNotEmpty) {
          _appendAssistantText(assistantMsgId, '\n\n');
        }
        currentRound++;
      }

      if (ref.mounted) {
        _finishAssistantMessage(assistantMsgId);
      }
    } catch (e) {
      if (!ref.mounted) return;
      _finishAssistantMessage(assistantMsgId, error: e.toString());
    }
  }

  /// Processes a queue of tool calls; pauses immediately and returns `true`
  /// when encountering a high-risk tool requiring user confirmation.
  Future<bool> _processToolCallsQueue({
    required String conversationUuid,
    required String assistantMsgId,
    required List<AiToolCall> calls,
    required int round,
    required int maxRounds,
    required bool autoSpeak,
    bool resumeLoopWhenDone = true,
  }) async {
    for (var i = 0; i < calls.length; i++) {
      if (_cancelRequested || !ref.mounted) return false;
      final call = calls[i];

      final confirmation = await AiToolRegistry.buildConfirmation(ref, call);
      if (confirmation != null) {
        _paused = _PausedToolExecution(
          conversationUuid: conversationUuid,
          assistantMsgId: assistantMsgId,
          history: _turnHistory,
          remainingCalls: calls.sublist(i + 1),
          round: round,
          maxRounds: maxRounds,
          autoSpeak: autoSpeak,
        );
        if (ref.mounted) {
          state = state.copyWith(
            isGenerating: false,
            pendingConfirmation: confirmation,
          );
        }
        return true;
      }

      final exec = await AiToolRegistry.execute(ref, call);
      if (!ref.mounted) return false;
      await _recordToolOutcome(
        conversationUuid: conversationUuid,
        assistantMsgId: assistantMsgId,
        call: call,
        exec: exec,
        wasConfirmed: false,
        wasRejected: false,
      );
    }

    if (resumeLoopWhenDone && !_cancelRequested && ref.mounted) {
      await _runAgentLoop(
        conversationUuid: conversationUuid,
        assistantMsgId: assistantMsgId,
        round: round,
        maxRounds: maxRounds,
        autoSpeak: autoSpeak,
      );
    }
    return false;
  }

  Future<void> _recordToolOutcome({
    required String conversationUuid,
    required String assistantMsgId,
    required AiToolCall call,
    required AiToolExecResult exec,
    required bool wasConfirmed,
    required bool wasRejected,
  }) async {
    final toolPayload = jsonEncode({
      'ok': exec.ok,
      'summary': exec.summary,
      'data': exec.data,
    });
    _turnHistory.add(
      AiChatTurnMessage(
        role: 'tool',
        content: toolPayload,
        toolCallId: call.id,
        toolName: call.name,
      ),
    );
    await ref.read(libraryOrganizationRepositoryProvider).appendAiMessage(
          conversationUuid: conversationUuid,
          role: 'tool',
          content: toolPayload,
          toolCallId: call.id,
          toolName: call.name,
        );
    if (!ref.mounted) return;

    final trace = AiToolTraceItem(
      toolName: call.name,
      argumentsSummary: _compactArgs(call.argumentsJson),
      resultSummary: exec.summary,
      ok: exec.ok,
      wasConfirmed: wasConfirmed,
      wasRejected: wasRejected,
    );
    state = state.copyWith(
      messages: [
        for (final m in state.messages)
          if (m.id == assistantMsgId)
            m.copyWith(toolTraces: [...m.toolTraces, trace])
          else
            m,
      ],
    );
  }

  // ---- Voice Input (Native Win32 Mic -> OpenAI-Compatible ASR) ----

  Future<void> startVoiceInput() async {
    if (state.isRecording || state.isTranscribing) return;
    // Barge-in: silence any currently speaking AI voice immediately.
    await stopSpeaking();

    final settings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final asr = settings.aiAssistantSettings.asr;
    final recorder = ref.read(audioRecorderServiceProvider);

    try {
      await _amplitudeSub?.cancel();
      _amplitudeSub = recorder.amplitudeStream.listen((rms) {
        if (ref.mounted && state.isRecording) {
          state = state.copyWith(recordingAmplitude: rms);
        }
      });
      await recorder.startRecording(deviceIndex: asr.inputDeviceIndex);
      if (!ref.mounted) return;
      state = state.copyWith(
        isRecording: true,
        recordingAmplitude: 0.0,
        errorMessage: null,
      );
    } catch (e) {
      await _amplitudeSub?.cancel();
      _amplitudeSub = null;
      if (ref.mounted) {
        state = state.copyWith(
          isRecording: false,
          errorMessage: '无法启动麦克风录音：$e',
        );
      }
    }
  }

  Future<void> stopVoiceInputAndTranscribe() async {
    if (!state.isRecording) return;
    final recorder = ref.read(audioRecorderServiceProvider);
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;

    state = state.copyWith(
      isRecording: false,
      isTranscribing: true,
      recordingAmplitude: 0.0,
      errorMessage: null,
    );

    try {
      final wavBytes = await recorder.stopRecording();
      if (!ref.mounted) return;
      if (wavBytes.length <= 44) {
        state = state.copyWith(
          isTranscribing: false,
          errorMessage: '未检测到有效语音输入，请重试。',
        );
        return;
      }

      final appSettings =
          ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
      final aiCfg = appSettings.aiAssistantSettings;
      final transcript = await ref.read(aiChatServiceProvider).transcribeAudio(
            asr: aiCfg.asr,
            fallbackProfile: aiCfg.activeProfile,
            wavBytes: wavBytes,
            httpProxy: appSettings.videoScraperSettings.httpProxy,
            followSystemProxy:
                appSettings.onlineSourceSettings.followSystemProxy,
          );
      if (!ref.mounted) return;

      final clean = transcript.trim();
      state = state.copyWith(isTranscribing: false);
      if (clean.isEmpty) {
        state = state.copyWith(errorMessage: '语音识别结果为空，请重新录制。');
        return;
      }

      if (aiCfg.asr.autoSendAfterTranscribe) {
        await sendMessage(clean);
      } else {
        state = state.copyWith(draftInput: clean);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isTranscribing: false,
          errorMessage: '语音识别失败：$e',
        );
      }
    }
  }

  Future<void> cancelVoiceInput() async {
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    await ref.read(audioRecorderServiceProvider).cancelRecording();
    if (ref.mounted) {
      state = state.copyWith(
        isRecording: false,
        isTranscribing: false,
        recordingAmplitude: 0.0,
      );
    }
  }

  // ---- Spoken Voice Replies (Streaming Sentence-by-Sentence TTS) ----

  Future<void> speakMessage(String rawText) async {
    final cleaned = _cleanMarkdownForSpeech(rawText);
    if (cleaned.isEmpty) return;
    await stopSpeaking();
    var remaining = cleaned;
    while (remaining.isNotEmpty) {
      final split = extractCompleteSpeechSentence(remaining, minLength: 8);
      if (split == null) {
        _enqueueSpeech(remaining);
        break;
      }
      _enqueueSpeech(split.sentence);
      remaining = split.remaining;
    }
  }

  Future<void> stopSpeaking() async {
    _speechEpoch++;
    _speechQueue.clear();
    _speechCancel?.cancel();
    _speechCancel = null;
    final out = _speechOutput;
    if (out != null) {
      try {
        await out.stop();
      } catch (_) {}
    }
    if (ref.mounted && state.isSpeaking) {
      state = state.copyWith(isSpeaking: false);
    }
  }

  void _enqueueSpeech(String rawSentence) {
    final clean = _cleanMarkdownForSpeech(rawSentence);
    if (clean.isEmpty) return;
    _speechQueue.add(clean);
    if (!_speechPumpRunning) {
      unawaited(_pumpSpeechQueue());
    }
  }

  Future<void> _pumpSpeechQueue() async {
    if (_speechPumpRunning) return;
    _speechPumpRunning = true;
    final epoch = _speechEpoch;
    var playedAny = false;
    String? lastTtsError;

    try {
      if (ref.mounted) {
        state = state.copyWith(isSpeaking: true);
      }

      final appSettings =
          ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
      final aiCfg = appSettings.aiAssistantSettings;
      final voiceCfg = aiCfg.voiceReply;

      SpeechProfile speechProfile;
      BookSpeechBackend backend;
      if (voiceCfg.useBookSpeechTts) {
        speechProfile = await ref.read(speechStoreProvider).load();
        speechProfile = speechProfile.copyWith(rate: voiceCfg.speechRate);
        if (speechProfile.engine == SpeechEngine.system ||
            (speechProfile.engine == SpeechEngine.openAi &&
                speechProfile.endpoint.trim().isEmpty)) {
          speechProfile = speechProfile.copyWith(engine: SpeechEngine.system);
          backend = ref.read(systemSpeechProvider);
        } else {
          backend = ref.read(httpSpeechProvider);
        }
      } else {
        final effectiveBase = voiceCfg.overrideBaseUrl.trim().isNotEmpty
            ? voiceCfg.overrideBaseUrl.trim()
            : aiCfg.activeProfile.baseUrl.trim();
        final effectiveKey = voiceCfg.overrideApiKey.trim().isNotEmpty
            ? voiceCfg.overrideApiKey.trim()
            : aiCfg.activeProfile.apiKey.trim();
        if (effectiveBase.isEmpty) {
          speechProfile = SpeechProfile(
            engine: SpeechEngine.system,
            rate: voiceCfg.speechRate,
          );
          backend = ref.read(systemSpeechProvider);
        } else {
          final endpoint =
              resolveOpenAiCompatibleUri(effectiveBase, '/audio/speech')
                  .toString();
          speechProfile = SpeechProfile(
            engine: SpeechEngine.openAi,
            endpoint: endpoint,
            apiKey: effectiveKey,
            model: voiceCfg.overrideModel.trim().isEmpty
                ? 'tts-1'
                : voiceCfg.overrideModel.trim(),
            voice: voiceCfg.overrideVoice.trim().isEmpty
                ? 'alloy'
                : voiceCfg.overrideVoice.trim(),
            rate: voiceCfg.speechRate,
          );
          backend = ref.read(httpSpeechProvider);
        }
      }

      _speechOutput ??= ref.read(speechOutputProvider)();
      final output = _speechOutput!;
      await output.setRate(speechProfile.rate.clamp(0.5, 2.0));
      await output.setVolume(speechProfile.volume.clamp(0.0, 100.0));

      while (_speechQueue.isNotEmpty) {
        if (!ref.mounted || epoch != _speechEpoch) break;
        final sentence = _speechQueue.removeFirst();

        // Retry once on transient network / synthesis blips so one sentence
        // error never silently kills the entire voice reply queue.
        Uint8List? audioBytes;
        for (var attempt = 0; attempt < 2; attempt++) {
          if (!ref.mounted || epoch != _speechEpoch) break;
          final cancelToken = SpeechCancellation();
          _speechCancel = cancelToken;
          try {
            final bytes = await backend.synthesize(
              sentence,
              speechProfile,
              cancelToken,
            );
            if (!ref.mounted || epoch != _speechEpoch || cancelToken.cancelled) {
              audioBytes = null;
              break;
            }
            if (bytes.isNotEmpty) {
              audioBytes = bytes;
              break;
            }
          } catch (e) {
            lastTtsError = e.toString();
            if (attempt == 0 && ref.mounted && epoch == _speechEpoch) {
              await Future<void>.delayed(const Duration(milliseconds: 350));
            }
          }
        }

        if (!ref.mounted || epoch != _speechEpoch) break;
        if (audioBytes == null || audioBytes.isEmpty) continue;

        try {
          // Open BEFORE attaching the `completed` listener so any stale
          // completion signal from the prior clip or media_kit open phase
          // cannot prematurely skip this sentence!
          await output.open(audioBytes);
          if (!ref.mounted || epoch != _speechEpoch) break;

          final done = Completer<void>();
          final subComplete = output.completed.listen((completed) {
            if (completed && !done.isCompleted) done.complete();
          });
          final subErr = output.errors.listen((err) {
            if (err.trim().isNotEmpty) lastTtsError = err;
            if (!done.isCompleted) done.complete();
          });
          try {
            await output.play();
            playedAny = true;
            await done.future.timeout(
              const Duration(seconds: 45),
              onTimeout: () {},
            );
          } finally {
            await subComplete.cancel();
            await subErr.cancel();
          }
        } catch (e) {
          lastTtsError = e.toString();
        }
      }
    } catch (e) {
      lastTtsError = e.toString();
    } finally {
      _speechPumpRunning = false;
      _speechCancel = null;
      if (ref.mounted && epoch == _speechEpoch) {
        final showTtsWarn =
            !playedAny && lastTtsError != null && state.errorMessage == null;
        state = state.copyWith(
          isSpeaking: false,
          errorMessage: showTtsWarn ? '语音朗读失败：$lastTtsError' : _aiUnset,
        );
      }
      // If a new sentence arrived during final teardown, restart cleanly.
      if (ref.mounted && epoch == _speechEpoch && _speechQueue.isNotEmpty) {
        unawaited(_pumpSpeechQueue());
      }
    }
  }

  // ---- Helpers ----

  String _buildSystemPrompt(AiAssistantSettings settings) {
    final buf = StringBuffer()
      ..writeln(
        'You are the built-in AI Assistant of MediaNook, a local-first Windows desktop media library & reader for Books, Comics, Videos, and Audio (Music & Audiobooks).',
      )
      ..writeln(
        'You can inspect the library, summarize or discuss what the user is reading/playing, organize tags/ratings/shelf statuses/smart views/collections, open single or side-by-side windows, control audio/TTS playback, change app & reader settings, search/cache online chapters, and generate Annual Report commentary using your function tools.',
      )
      ..writeln(
        'Guidelines: Be concise, helpful, and reply in the same language the user speaks (Chinese by default). Never fabricate library items—call tools when needed. For destructive or batch operations, invoke the dedicated tool; the host will prompt the user with a safety confirmation card automatically.',
      );

    final custom = settings.activeProfile.systemPrompt.trim();
    if (custom.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('User custom instructions:')
        ..writeln(custom);
    }

    if (settings.includeActiveContext) {
      final ctx = ref.read(aiActiveContextProvider);
      buf
        ..writeln()
        ..writeln('Current live MediaNook context:')
        ..writeln(jsonEncode(ctx.toPromptMap()));
    }
    return buf.toString();
  }

  void _appendAssistantText(String msgId, String delta) {
    state = state.copyWith(
      messages: [
        for (final m in state.messages)
          if (m.id == msgId) m.copyWith(content: m.content + delta) else m,
      ],
    );
  }

  void _finishAssistantMessage(String msgId, {String? error}) {
    state = state.copyWith(
      isGenerating: false,
      errorMessage: error,
      messages: [
        for (final m in state.messages)
          if (m.id == msgId)
            m.copyWith(isStreaming: false, error: error)
          else
            m,
      ],
    );
  }

  String _nextLocalId() => 'ai_msg_${++_msgSeq}';

  static List<AiToolCall> _decodeToolCalls(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const <AiToolCall>[];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        return [
          for (final item in decoded)
            if (item is Map<String, dynamic>) AiToolCall.fromOpenAiJson(item),
        ];
      }
    } catch (_) {}
    return const <AiToolCall>[];
  }

  static Map<String, dynamic> _tryDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const <String, dynamic>{};
  }

  static String _compactArgs(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '{}') return '';
    return trimmed.length > 90 ? '${trimmed.substring(0, 90)}…' : trimmed;
  }

  static String _cleanMarkdownForSpeech(String raw) {
    var text = raw;
    text = text.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
    text = text.replaceAll(RegExp(r'`([^`]+)`'), r'$1');
    text = text.replaceAll(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), r'$1');
    text = text.replaceAll(RegExp(r'[#*_~>|]+'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }
}

final aiAssistantProvider =
    NotifierProvider<AiAssistantController, AiAssistantState>(
  AiAssistantController.new,
);
