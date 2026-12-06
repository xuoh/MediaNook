import 'dart:convert';

import 'media_enums.dart';

/// A user-configured OpenAI-compatible LLM provider profile (OpenAI, DeepSeek,
/// Qwen, SiliconFlow, OpenRouter, Ollama, LM Studio, or any relay).
class AiModelProfile {
  const AiModelProfile({
    required this.id,
    required this.name,
    this.baseUrl = 'https://api.openai.com/v1',
    this.apiKey = '',
    this.model = 'gpt-4o-mini',
    this.temperature = 0.4,
    this.systemPrompt = '',
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final String model;
  final double temperature;
  final String systemPrompt;

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  AiModelProfile copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    double? temperature,
    String? systemPrompt,
  }) =>
      AiModelProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        temperature: (temperature ?? this.temperature).clamp(0.0, 2.0),
        systemPrompt: systemPrompt ?? this.systemPrompt,
      );

  Map<String, dynamic> toJson({bool redactSecrets = false}) => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl.trim(),
        'apiKey': redactSecrets ? '' : apiKey,
        'model': model.trim(),
        'temperature': temperature,
        'systemPrompt': systemPrompt,
      };

  factory AiModelProfile.fromJson(Map<String, dynamic> json) => AiModelProfile(
        id: (json['id'] as String?)?.trim().isNotEmpty == true
            ? (json['id'] as String).trim()
            : 'default',
        name: (json['name'] as String?)?.trim().isNotEmpty == true
            ? (json['name'] as String).trim()
            : 'Default',
        baseUrl: json['baseUrl'] as String? ?? 'https://api.openai.com/v1',
        apiKey: json['apiKey'] as String? ?? '',
        model: json['model'] as String? ?? 'gpt-4o-mini',
        temperature: ((json['temperature'] as num?)?.toDouble() ?? 0.4)
            .clamp(0.0, 2.0),
        systemPrompt: json['systemPrompt'] as String? ?? '',
      );
}

/// OpenAI-compatible Speech-to-Text (ASR) configuration (`/v1/audio/transcriptions`).
class AiAsrConfig {
  const AiAsrConfig({
    this.enabled = false,
    this.baseUrl = '',
    this.apiKey = '',
    this.model = 'whisper-1',
    this.language = 'zh',
    this.autoSendAfterTranscribe = true,
    this.inputDeviceIndex = -1,
  });

  final bool enabled;

  /// When empty, inherits the active [AiModelProfile.baseUrl].
  final String baseUrl;

  /// When empty, inherits the active [AiModelProfile.apiKey].
  final String apiKey;
  final String model;
  final String language;
  final bool autoSendAfterTranscribe;

  /// `-1` uses the Windows default recording device (`WAVE_MAPPER`).
  final int inputDeviceIndex;

  AiAsrConfig copyWith({
    bool? enabled,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? language,
    bool? autoSendAfterTranscribe,
    int? inputDeviceIndex,
  }) =>
      AiAsrConfig(
        enabled: enabled ?? this.enabled,
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        language: language ?? this.language,
        autoSendAfterTranscribe:
            autoSendAfterTranscribe ?? this.autoSendAfterTranscribe,
        inputDeviceIndex: inputDeviceIndex ?? this.inputDeviceIndex,
      );

  Map<String, dynamic> toJson({bool redactSecrets = false}) => {
        'enabled': enabled,
        'baseUrl': baseUrl.trim(),
        'apiKey': redactSecrets ? '' : apiKey,
        'model': model.trim(),
        'language': language.trim(),
        'autoSendAfterTranscribe': autoSendAfterTranscribe,
        'inputDeviceIndex': inputDeviceIndex,
      };

  factory AiAsrConfig.fromJson(Map<String, dynamic> json) => AiAsrConfig(
        enabled: json['enabled'] as bool? ?? false,
        baseUrl: json['baseUrl'] as String? ?? '',
        apiKey: json['apiKey'] as String? ?? '',
        model: json['model'] as String? ?? 'whisper-1',
        language: json['language'] as String? ?? 'zh',
        autoSendAfterTranscribe:
            json['autoSendAfterTranscribe'] as bool? ?? true,
        inputDeviceIndex: (json['inputDeviceIndex'] as num?)?.toInt() ?? -1,
      );
}

/// Spoken reply (TTS) configuration for conversational voice interaction with AI.
class AiVoiceReplyConfig {
  const AiVoiceReplyConfig({
    this.autoSpeakReplies = false,
    this.useBookSpeechTts = true,
    this.overrideBaseUrl = '',
    this.overrideApiKey = '',
    this.overrideModel = 'tts-1',
    this.overrideVoice = 'alloy',
    this.speechRate = 1.0,
  });

  final bool autoSpeakReplies;

  /// When true, reuses MediaNook's configured Book TTS engine (Windows offline /
  /// OpenAI / Fish Audio / Legado). When false, calls the dedicated override
  /// HTTP TTS endpoint configured below.
  final bool useBookSpeechTts;
  final String overrideBaseUrl;
  final String overrideApiKey;
  final String overrideModel;
  final String overrideVoice;
  final double speechRate;

  AiVoiceReplyConfig copyWith({
    bool? autoSpeakReplies,
    bool? useBookSpeechTts,
    String? overrideBaseUrl,
    String? overrideApiKey,
    String? overrideModel,
    String? overrideVoice,
    double? speechRate,
  }) =>
      AiVoiceReplyConfig(
        autoSpeakReplies: autoSpeakReplies ?? this.autoSpeakReplies,
        useBookSpeechTts: useBookSpeechTts ?? this.useBookSpeechTts,
        overrideBaseUrl: overrideBaseUrl ?? this.overrideBaseUrl,
        overrideApiKey: overrideApiKey ?? this.overrideApiKey,
        overrideModel: overrideModel ?? this.overrideModel,
        overrideVoice: overrideVoice ?? this.overrideVoice,
        speechRate: (speechRate ?? this.speechRate).clamp(0.5, 2.0),
      );

  Map<String, dynamic> toJson({bool redactSecrets = false}) => {
        'autoSpeakReplies': autoSpeakReplies,
        'useBookSpeechTts': useBookSpeechTts,
        'overrideBaseUrl': overrideBaseUrl.trim(),
        'overrideApiKey': redactSecrets ? '' : overrideApiKey,
        'overrideModel': overrideModel.trim(),
        'overrideVoice': overrideVoice.trim(),
        'speechRate': speechRate,
      };

  factory AiVoiceReplyConfig.fromJson(Map<String, dynamic> json) =>
      AiVoiceReplyConfig(
        autoSpeakReplies: json['autoSpeakReplies'] as bool? ?? false,
        useBookSpeechTts: json['useBookSpeechTts'] as bool? ?? true,
        overrideBaseUrl: json['overrideBaseUrl'] as String? ?? '',
        overrideApiKey: json['overrideApiKey'] as String? ?? '',
        overrideModel: json['overrideModel'] as String? ?? 'tts-1',
        overrideVoice: json['overrideVoice'] as String? ?? 'alloy',
        speechRate: ((json['speechRate'] as num?)?.toDouble() ?? 1.0)
            .clamp(0.5, 2.0),
      );
}

/// Top-level persisted AI Assistant configuration inside [AppSettings].
class AiAssistantSettings {
  const AiAssistantSettings({
    this.profiles = const <AiModelProfile>[
      AiModelProfile(
        id: 'default',
        name: 'Default',
        baseUrl: 'https://api.openai.com/v1',
        model: 'gpt-4o-mini',
      ),
    ],
    this.activeProfileId = 'default',
    this.asr = const AiAsrConfig(),
    this.voiceReply = const AiVoiceReplyConfig(),
    this.includeActiveContext = true,
    this.maxToolRounds = 8,
  });

  final List<AiModelProfile> profiles;
  final String activeProfileId;
  final AiAsrConfig asr;
  final AiVoiceReplyConfig voiceReply;
  final bool includeActiveContext;
  final int maxToolRounds;

  AiModelProfile get activeProfile {
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return profiles.isNotEmpty
        ? profiles.first
        : const AiModelProfile(id: 'default', name: 'Default');
  }

  AiAssistantSettings copyWith({
    List<AiModelProfile>? profiles,
    String? activeProfileId,
    AiAsrConfig? asr,
    AiVoiceReplyConfig? voiceReply,
    bool? includeActiveContext,
    int? maxToolRounds,
  }) =>
      AiAssistantSettings(
        profiles: profiles ?? this.profiles,
        activeProfileId: activeProfileId ?? this.activeProfileId,
        asr: asr ?? this.asr,
        voiceReply: voiceReply ?? this.voiceReply,
        includeActiveContext: includeActiveContext ?? this.includeActiveContext,
        maxToolRounds: (maxToolRounds ?? this.maxToolRounds).clamp(1, 16),
      );

  Map<String, dynamic> toJson({bool redactSecrets = false}) => {
        'profiles': [
          for (final p in profiles) p.toJson(redactSecrets: redactSecrets),
        ],
        'activeProfileId': activeProfileId,
        'asr': asr.toJson(redactSecrets: redactSecrets),
        'voiceReply': voiceReply.toJson(redactSecrets: redactSecrets),
        'includeActiveContext': includeActiveContext,
        'maxToolRounds': maxToolRounds,
      };

  factory AiAssistantSettings.fromJson(Map<String, dynamic> json) {
    final rawProfiles = json['profiles'];
    final parsedProfiles = <AiModelProfile>[];
    if (rawProfiles is List) {
      for (final item in rawProfiles) {
        if (item is Map<String, dynamic>) {
          parsedProfiles.add(AiModelProfile.fromJson(item));
        }
      }
    }
    if (parsedProfiles.isEmpty) {
      parsedProfiles.add(
        const AiModelProfile(id: 'default', name: 'Default'),
      );
    }
    final activeId = (json['activeProfileId'] as String?)?.trim() ??
        parsedProfiles.first.id;
    return AiAssistantSettings(
      profiles: parsedProfiles,
      activeProfileId: parsedProfiles.any((p) => p.id == activeId)
          ? activeId
          : parsedProfiles.first.id,
      asr: json['asr'] is Map<String, dynamic>
          ? AiAsrConfig.fromJson(json['asr'] as Map<String, dynamic>)
          : const AiAsrConfig(),
      voiceReply: json['voiceReply'] is Map<String, dynamic>
          ? AiVoiceReplyConfig.fromJson(
              json['voiceReply'] as Map<String, dynamic>,
            )
          : const AiVoiceReplyConfig(),
      includeActiveContext: json['includeActiveContext'] as bool? ?? true,
      maxToolRounds: ((json['maxToolRounds'] as num?)?.toInt() ?? 8).clamp(1, 16),
    );
  }
}

/// A structured tool call requested by the LLM.
class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  final String id;
  final String name;
  final String argumentsJson;

  Map<String, dynamic> get parsedArguments {
    try {
      final decoded = jsonDecode(argumentsJson);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const <String, dynamic>{};
  }

  Map<String, dynamic> toOpenAiJson() => {
        'id': id,
        'type': 'function',
        'function': {
          'name': name,
          'arguments': argumentsJson,
        },
      };

  factory AiToolCall.fromOpenAiJson(Map<String, dynamic> json) {
    final fn = json['function'] is Map<String, dynamic>
        ? json['function'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return AiToolCall(
      id: json['id'] as String? ?? '',
      name: fn['name'] as String? ?? json['name'] as String? ?? '',
      argumentsJson: fn['arguments'] as String? ??
          json['argumentsJson'] as String? ??
          '{}',
    );
  }
}

/// Incremental SSE event emitted while streaming an LLM completion.
class AiStreamDelta {
  const AiStreamDelta({
    this.textDelta = '',
    this.toolCalls = const <AiToolCall>[],
    this.isDone = false,
  });

  final String textDelta;
  final List<AiToolCall> toolCalls;
  final bool isDone;
}

/// One message turn sent to or received from the OpenAI-compatible chat API.
class AiChatTurnMessage {
  const AiChatTurnMessage({
    required this.role,
    this.content = '',
    this.toolCalls = const <AiToolCall>[],
    this.toolCallId,
    this.toolName,
  });

  final String role; // system | user | assistant | tool
  final String content;
  final List<AiToolCall> toolCalls;
  final String? toolCallId;
  final String? toolName;

  Map<String, dynamic> toOpenAiJson() {
    if (role == 'tool') {
      return {
        'role': 'tool',
        'tool_call_id': toolCallId ?? '',
        'content': content,
      };
    }
    if (role == 'assistant' && toolCalls.isNotEmpty) {
      return {
        'role': 'assistant',
        'content': content.isEmpty ? null : content,
        'tool_calls': [for (final tc in toolCalls) tc.toOpenAiJson()],
      };
    }
    return {
      'role': role,
      'content': content,
    };
  }
}

/// High-risk tool invocation paused for explicit user confirmation.
class AiPendingConfirmation {
  const AiPendingConfirmation({
    required this.toolCall,
    required this.title,
    required this.description,
    this.affectedItems = const <String>[],
  });

  final AiToolCall toolCall;
  final String title;
  final String description;
  final List<String> affectedItems;
}

/// Live snapshot of what page, work, chapter excerpt, or playback session the
/// user currently has open in MediaNook.
class AiActiveContextSnapshot {
  const AiActiveContextSnapshot({
    this.activePage = 'home',
    this.mediaItemUuid,
    this.mediaType,
    this.title,
    this.author,
    this.chapterTitle,
    this.chapterExcerpt,
    this.selectedText,
    this.nowPlayingTitle,
    this.isPlayingAudio = false,
  });

  final String activePage;
  final String? mediaItemUuid;
  final MediaType? mediaType;
  final String? title;
  final String? author;
  final String? chapterTitle;
  final String? chapterExcerpt;
  final String? selectedText;
  final String? nowPlayingTitle;
  final bool isPlayingAudio;

  bool get hasWorkContext =>
      (title != null && title!.trim().isNotEmpty) ||
      (nowPlayingTitle != null && nowPlayingTitle!.trim().isNotEmpty);

  String get displaySummary {
    if (title != null && title!.trim().isNotEmpty) {
      if (chapterTitle != null && chapterTitle!.trim().isNotEmpty) {
        return '${title!.trim()} · ${chapterTitle!.trim()}';
      }
      return title!.trim();
    }
    if (nowPlayingTitle != null && nowPlayingTitle!.trim().isNotEmpty) {
      return nowPlayingTitle!.trim();
    }
    return activePage;
  }

  Map<String, dynamic> toPromptMap() => {
        'activePage': activePage,
        if (mediaItemUuid != null) 'mediaItemUuid': mediaItemUuid,
        if (mediaType != null) 'mediaType': mediaType!.value,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (author != null && author!.isNotEmpty) 'author': author,
        if (chapterTitle != null && chapterTitle!.isNotEmpty)
          'chapterTitle': chapterTitle,
        if (selectedText != null && selectedText!.isNotEmpty)
          'selectedText': selectedText!.length > 1200
              ? '${selectedText!.substring(0, 1200)}…'
              : selectedText,
        if (chapterExcerpt != null && chapterExcerpt!.isNotEmpty)
          'chapterExcerpt': chapterExcerpt!.length > 2600
              ? '${chapterExcerpt!.substring(0, 2600)}…'
              : chapterExcerpt,
        if (nowPlayingTitle != null && nowPlayingTitle!.isNotEmpty)
          'nowPlayingTitle': nowPlayingTitle,
        'isPlayingAudio': isPlayingAudio,
      };
}
