import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/app_providers.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/datasources/ai_assistant_service.dart';
import '../../../domain/entities/reader_settings.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Sky-Glass 3-tab modal dialog configuring MediaNook V5.0 AI Assistant:
/// 1. LLM Model Profiles (OpenAI-compatible Base URL, API Key, full /models
///    search + live Test Model connection check)
/// 2. Voice Input / ASR (Win32 microphone device + /audio/transcriptions)
/// 3. Voice Reply / TTS (streaming sentence playback reusing Book TTS or HTTP)
Future<void> showAiAssistantSettingsDialog({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final current =
      ref.read(appSettingsProvider).asData?.value.aiAssistantSettings ??
          const AiAssistantSettings();

  await showModernModalDialog<void>(
    context: context,
    builder: (_) => _AiAssistantSettingsDialog(initialSettings: current),
  );
}

class _AiAssistantSettingsDialog extends ConsumerStatefulWidget {
  const _AiAssistantSettingsDialog({required this.initialSettings});

  final AiAssistantSettings initialSettings;

  @override
  ConsumerState<_AiAssistantSettingsDialog> createState() =>
      _AiAssistantSettingsDialogState();
}

class _AiAssistantSettingsDialogState
    extends ConsumerState<_AiAssistantSettingsDialog> {
  int _tab = 0; // 0: LLM, 1: ASR, 2: TTS
  late List<AiModelProfile> _profiles;
  late String _activeProfileId;
  late bool _includeContext;
  late AiAsrConfig _asr;
  late AiVoiceReplyConfig _voiceReply;

  // LLM form controllers
  late TextEditingController _nameCtrl;
  late TextEditingController _baseUrlCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _modelCtrl;
  late TextEditingController _modelFilterCtrl;
  late TextEditingController _sysPromptCtrl;
  double _temperature = 0.4;
  bool _obscureLlmKey = true;
  bool _fetchingModels = false;
  List<String> _fetchedModels = const <String>[];
  String? _fetchModelsError;
  bool _testingModel = false;
  AiModelTestResult? _testModelResult;

  // ASR form controllers
  late TextEditingController _asrBaseUrlCtrl;
  late TextEditingController _asrApiKeyCtrl;
  late TextEditingController _asrModelCtrl;
  late TextEditingController _asrLangCtrl;
  bool _obscureAsrKey = true;
  List<String> _micDevices = const <String>[];

  // TTS override controllers
  late TextEditingController _ttsBaseUrlCtrl;
  late TextEditingController _ttsApiKeyCtrl;
  late TextEditingController _ttsModelCtrl;
  late TextEditingController _ttsVoiceCtrl;
  bool _obscureTtsKey = true;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initialSettings;
    _profiles = List<AiModelProfile>.of(init.profiles);
    if (_profiles.isEmpty) {
      _profiles.add(const AiModelProfile(id: 'default', name: 'Default'));
    }
    _activeProfileId = init.activeProfile.id;
    _includeContext = init.includeActiveContext;
    _asr = init.asr;
    _voiceReply = init.voiceReply;

    _nameCtrl = TextEditingController();
    _baseUrlCtrl = TextEditingController();
    _apiKeyCtrl = TextEditingController();
    _modelCtrl = TextEditingController();
    _modelFilterCtrl = TextEditingController();
    _sysPromptCtrl = TextEditingController();
    _loadProfileIntoForm(_activeProfile);

    _asrBaseUrlCtrl = TextEditingController(text: _asr.baseUrl);
    _asrApiKeyCtrl = TextEditingController(text: _asr.apiKey);
    _asrModelCtrl = TextEditingController(text: _asr.model);
    _asrLangCtrl = TextEditingController(text: _asr.language);

    _ttsBaseUrlCtrl = TextEditingController(text: _voiceReply.overrideBaseUrl);
    _ttsApiKeyCtrl = TextEditingController(text: _voiceReply.overrideApiKey);
    _ttsModelCtrl = TextEditingController(text: _voiceReply.overrideModel);
    _ttsVoiceCtrl = TextEditingController(text: _voiceReply.overrideVoice);

    unawaited(_loadMicDevices());
  }

  AiModelProfile get _activeProfile => _profiles.firstWhere(
        (p) => p.id == _activeProfileId,
        orElse: () => _profiles.first,
      );

  void _loadProfileIntoForm(AiModelProfile p) {
    _nameCtrl.text = p.name;
    _baseUrlCtrl.text = p.baseUrl;
    _apiKeyCtrl.text = p.apiKey;
    _modelCtrl.text = p.model;
    _modelFilterCtrl.clear();
    _sysPromptCtrl.text = p.systemPrompt;
    _temperature = p.temperature;
    _fetchedModels = const <String>[];
    _fetchModelsError = null;
    _testModelResult = null;
  }

  void _commitCurrentProfileEdits() {
    final idx = _profiles.indexWhere((p) => p.id == _activeProfileId);
    if (idx < 0) return;
    _profiles[idx] = _profiles[idx].copyWith(
      name: _nameCtrl.text.trim().isEmpty ? 'Default' : _nameCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      model: _modelCtrl.text.trim(),
      temperature: _temperature,
      systemPrompt: _sysPromptCtrl.text.trim(),
    );
  }

  Future<void> _loadMicDevices() async {
    try {
      final list = await ref.read(audioRecorderServiceProvider).listInputDevices();
      if (mounted) {
        setState(() => _micDevices = list);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    _modelFilterCtrl.dispose();
    _sysPromptCtrl.dispose();
    _asrBaseUrlCtrl.dispose();
    _asrApiKeyCtrl.dispose();
    _asrModelCtrl.dispose();
    _asrLangCtrl.dispose();
    _ttsBaseUrlCtrl.dispose();
    _ttsApiKeyCtrl.dispose();
    _ttsModelCtrl.dispose();
    _ttsVoiceCtrl.dispose();
    super.dispose();
  }

  void _switchProfile(String nextId) {
    _commitCurrentProfileEdits();
    setState(() {
      _activeProfileId = nextId;
      _loadProfileIntoForm(_activeProfile);
    });
  }

  void _addNewProfile() {
    _commitCurrentProfileEdits();
    final id = 'profile_${DateTime.now().millisecondsSinceEpoch}';
    final created = AiModelProfile(
      id: id,
      name: 'Profile ${_profiles.length + 1}',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
    );
    setState(() {
      _profiles.add(created);
      _activeProfileId = id;
      _loadProfileIntoForm(created);
    });
  }

  void _deleteActiveProfile() {
    if (_profiles.length <= 1) return;
    setState(() {
      _profiles.removeWhere((p) => p.id == _activeProfileId);
      _activeProfileId = _profiles.first.id;
      _loadProfileIntoForm(_profiles.first);
    });
  }

  void _applyProviderPreset({
    required String name,
    required String baseUrl,
    required String model,
  }) {
    setState(() {
      _nameCtrl.text = name;
      _baseUrlCtrl.text = baseUrl;
      _modelCtrl.text = model;
      _testModelResult = null;
    });
  }

  Future<void> _fetchRemoteModels() async {
    final baseUrl = _baseUrlCtrl.text.trim();
    if (baseUrl.isEmpty || _fetchingModels) return;
    setState(() {
      _fetchingModels = true;
      _fetchModelsError = null;
      _modelFilterCtrl.clear();
    });
    try {
      final appSettings = ref.read(appSettingsProvider).asData?.value;
      final models = await ref.read(aiChatServiceProvider).fetchModels(
            baseUrl: baseUrl,
            apiKey: _apiKeyCtrl.text.trim(),
            httpProxy: appSettings?.videoScraperSettings.httpProxy,
            followSystemProxy:
                appSettings?.onlineSourceSettings.followSystemProxy ?? true,
          );
      if (!mounted) return;
      setState(() {
        _fetchingModels = false;
        _fetchedModels = models;
        if (models.isNotEmpty && _modelCtrl.text.trim().isEmpty) {
          _modelCtrl.text = models.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetchingModels = false;
        _fetchModelsError = e.toString();
      });
    }
  }

  Future<void> _testActiveModel() async {
    final baseUrl = _baseUrlCtrl.text.trim();
    final model = _modelCtrl.text.trim();
    if (baseUrl.isEmpty || model.isEmpty || _testingModel) return;
    setState(() {
      _testingModel = true;
      _testModelResult = null;
    });
    try {
      final appSettings = ref.read(appSettingsProvider).asData?.value;
      final draftProfile = AiModelProfile(
        id: _activeProfileId,
        name: _nameCtrl.text.trim(),
        baseUrl: baseUrl,
        apiKey: _apiKeyCtrl.text.trim(),
        model: model,
        temperature: _temperature,
      );
      final res = await ref.read(aiChatServiceProvider).testModelConnection(
            profile: draftProfile,
            httpProxy: appSettings?.videoScraperSettings.httpProxy,
            followSystemProxy:
                appSettings?.onlineSourceSettings.followSystemProxy ?? true,
          );
      if (!mounted) return;
      setState(() {
        _testingModel = false;
        _testModelResult = res;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingModel = false;
        _testModelResult = AiModelTestResult(
          ok: false,
          latencyMs: 0,
          error: e.toString(),
        );
      });
    }
  }

  Future<void> _saveAndClose() async {
    if (_saving) return;
    setState(() => _saving = true);
    _commitCurrentProfileEdits();
    final updated = widget.initialSettings.copyWith(
      profiles: List<AiModelProfile>.of(_profiles),
      activeProfileId: _activeProfileId,
      includeActiveContext: _includeContext,
      asr: _asr.copyWith(
        baseUrl: _asrBaseUrlCtrl.text.trim(),
        apiKey: _asrApiKeyCtrl.text.trim(),
        model: _asrModelCtrl.text.trim().isEmpty
            ? 'whisper-1'
            : _asrModelCtrl.text.trim(),
        language: _asrLangCtrl.text.trim(),
      ),
      voiceReply: _voiceReply.copyWith(
        overrideBaseUrl: _ttsBaseUrlCtrl.text.trim(),
        overrideApiKey: _ttsApiKeyCtrl.text.trim(),
        overrideModel: _ttsModelCtrl.text.trim().isEmpty
            ? 'tts-1'
            : _ttsModelCtrl.text.trim(),
        overrideVoice: _ttsVoiceCtrl.text.trim().isEmpty
            ? 'alloy'
            : _ttsVoiceCtrl.text.trim(),
      ),
    );
    await ref
        .read(appSettingsProvider.notifier)
        .updateAiAssistantSettings(updated);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    Navigator.of(context).pop();
    showModernToast(
      context,
      title: l10n.aiAssistantTitle,
      message: l10n.aiSaveSuccessToast,
      severity: ModernToastSeverity.success,
    );
  }

  Widget _styledInput({
    Key? key,
    required AppPalette pal,
    required TextEditingController controller,
    String? placeholder,
    bool obscureText = false,
    int maxLines = 1,
    int? minLines,
    Widget? prefix,
    Widget? suffix,
    ValueChanged<String>? onChanged,
  }) {
    return TextBox(
      key: key,
      controller: controller,
      placeholder: placeholder,
      obscureText: obscureText,
      maxLines: maxLines,
      minLines: minLines,
      prefix: prefix,
      suffix: suffix,
      onChanged: onChanged,
      unfocusedColor: Colors.transparent,
      highlightColor: Colors.transparent,
      decoration: modernInputDecoration(pal),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pal = context.palette;

    return ModernModalDialog(
      icon: AppIcons.botFilled,
      title: l10n.aiSettingsTitle,
      maxWidth: 640,
      content: SizedBox(
        height: 490,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ModernSegmentedControl<int>(
              key: const Key('ai_settings_tab_segment'),
              value: _tab,
              compact: true,
              onChanged: (v) => setState(() => _tab = v),
              options: [
                ModernOption(
                  value: 0,
                  label: l10n.aiSettingsTabLlm,
                  icon: AppIcons.bot,
                ),
                ModernOption(
                  value: 1,
                  label: l10n.aiSettingsTabAsr,
                  icon: AppIcons.mic,
                ),
                ModernOption(
                  value: 2,
                  label: l10n.aiSettingsTabTts,
                  icon: AppIcons.volume,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 14, bottom: 4),
                child: switch (_tab) {
                  0 => _buildLlmTab(l10n, pal),
                  1 => _buildAsrTab(l10n, pal),
                  _ => _buildTtsTab(l10n, pal),
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        ModernPillButton(
          label: l10n.cancel,
          variant: ModernButtonVariant.ghost,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        ModernPillButton(
          key: const Key('ai_settings_save_btn'),
          label: l10n.save,
          icon: AppIcons.check,
          variant: ModernButtonVariant.primary,
          onPressed: _saving ? null : _saveAndClose,
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String label, AppPalette pal) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: pal.textSecondary,
          ),
        ),
      );

  Widget _buildLlmTab(AppLocalizations l10n, AppPalette pal) {
    final filterQuery = _modelFilterCtrl.text.trim().toLowerCase();
    final visibleModels = filterQuery.isEmpty
        ? _fetchedModels
        : _fetchedModels
            .where((m) => m.toLowerCase().contains(filterQuery))
            .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Profile Selector Row
        Row(
          children: [
            Expanded(
              child: ModernDropdownPill<String>(
                key: const Key('ai_profile_dropdown'),
                value: _activeProfileId,
                onChanged: _switchProfile,
                options: [
                  for (final p in _profiles)
                    ModernOption(value: p.id, label: p.name),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ModernPillButton(
              label: l10n.aiProfileAdd,
              icon: AppIcons.add,
              compact: true,
              onPressed: _addNewProfile,
            ),
            if (_profiles.length > 1) ...[
              const SizedBox(width: 6),
              ModernIconButton(
                icon: AppIcons.delete,
                tooltip: l10n.aiProfileDelete,
                onPressed: _deleteActiveProfile,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        // Quick provider presets
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ModernPillButton(
              label: 'OpenAI',
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: () => _applyProviderPreset(
                name: 'OpenAI',
                baseUrl: 'https://api.openai.com/v1',
                model: 'gpt-4o-mini',
              ),
            ),
            ModernPillButton(
              label: 'DeepSeek',
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: () => _applyProviderPreset(
                name: 'DeepSeek',
                baseUrl: 'https://api.deepseek.com/v1',
                model: 'deepseek-chat',
              ),
            ),
            ModernPillButton(
              label: 'Ollama (Local)',
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: () => _applyProviderPreset(
                name: 'Ollama',
                baseUrl: 'http://127.0.0.1:11434/v1',
                model: 'qwen2.5:7b',
              ),
            ),
            ModernPillButton(
              label: 'OpenRouter',
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: () => _applyProviderPreset(
                name: 'OpenRouter',
                baseUrl: 'https://openrouter.ai/api/v1',
                model: 'openai/gpt-4o-mini',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildFieldLabel(l10n.aiProfileNameLabel, pal),
        _styledInput(pal: pal, controller: _nameCtrl),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiBaseUrlLabel, pal),
        _styledInput(
          key: const Key('ai_base_url_input'),
          pal: pal,
          controller: _baseUrlCtrl,
          placeholder: 'https://api.openai.com/v1',
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiApiKeyLabel, pal),
        _styledInput(
          key: const Key('ai_api_key_input'),
          pal: pal,
          controller: _apiKeyCtrl,
          obscureText: _obscureLlmKey,
          placeholder: 'sk-...',
          suffix: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ModernIconButton(
              icon: AppIcons.eye,
              size: 26,
              iconSize: 15,
              active: !_obscureLlmKey,
              onPressed: () => setState(() => _obscureLlmKey = !_obscureLlmKey),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiModelLabel, pal),
        Row(
          children: [
            Expanded(
              child: _styledInput(
                key: const Key('ai_model_input'),
                pal: pal,
                controller: _modelCtrl,
                placeholder: 'gpt-4o-mini / deepseek-chat',
              ),
            ),
            const SizedBox(width: 8),
            ModernPillButton(
              key: const Key('ai_fetch_models_btn'),
              label:
                  _fetchingModels ? l10n.aiFetchingModels : l10n.aiFetchModels,
              icon: AppIcons.refresh,
              loading: _fetchingModels,
              compact: true,
              onPressed: _fetchingModels ? null : _fetchRemoteModels,
            ),
            const SizedBox(width: 6),
            ModernPillButton(
              key: const Key('ai_test_model_btn'),
              label: _testingModel ? l10n.aiTestingModel : l10n.aiTestModelBtn,
              icon: AppIcons.flash,
              loading: _testingModel,
              compact: true,
              variant: ModernButtonVariant.subtle,
              onPressed: _testingModel ? null : _testActiveModel,
            ),
          ],
        ),
        if (_testModelResult != null) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('ai_test_model_result_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: (_testModelResult!.ok ? pal.success : pal.danger)
                  .withValues(alpha: 0.12),
              borderRadius: AppRadii.smAll,
              border: Border.all(
                color: (_testModelResult!.ok ? pal.success : pal.danger)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _testModelResult!.ok ? AppIcons.checkCircle : AppIcons.warning,
                  size: 14,
                  color: _testModelResult!.ok ? pal.success : pal.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _testModelResult!.ok
                        ? l10n.aiTestModelSuccess(
                            _testModelResult!.latencyMs,
                            _testModelResult!.replyPreview.isNotEmpty
                                ? ' · ${_testModelResult!.replyPreview}'
                                : '',
                          )
                        : l10n.aiTestModelFailed(
                            _testModelResult!.error ?? 'Unknown error',
                          ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _testModelResult!.ok ? pal.success : pal.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_fetchModelsError != null) ...[
          const SizedBox(height: 6),
          Text(
            _fetchModelsError!,
            style: TextStyle(fontSize: 11.5, color: pal.danger),
          ),
        ],
        if (_fetchedModels.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: pal.surface1,
              borderRadius: AppRadii.smAll,
              border: Border.all(color: pal.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _styledInput(
                  key: const Key('ai_models_filter_input'),
                  pal: pal,
                  controller: _modelFilterCtrl,
                  placeholder:
                      l10n.aiFilterModelsPlaceholder(_fetchedModels.length),
                  prefix: Padding(
                    padding: const EdgeInsets.only(left: 9),
                    child: Icon(
                      AppIcons.search,
                      size: 13.5,
                      color: pal.textTertiary,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 168),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: visibleModels.length,
                    separatorBuilder: (_, _) =>
                        Container(height: 1, color: pal.borderSubtle),
                    itemBuilder: (_, idx) {
                      final m = visibleModels[idx];
                      final selected = _modelCtrl.text.trim() == m;
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            _modelCtrl.text = m;
                            _testModelResult = null;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            color: selected ? pal.accentSoft : Colors.transparent,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    m,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: selected
                                          ? pal.accentText
                                          : pal.textPrimary,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    AppIcons.check,
                                    size: 14,
                                    color: pal.accent,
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
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              '${l10n.aiTemperatureLabel}: ${_temperature.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: pal.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Slider(
                value: _temperature,
                min: 0.0,
                max: 1.5,
                divisions: 30,
                onChanged: (v) => setState(() => _temperature = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiSystemPromptLabel, pal),
        _styledInput(
          pal: pal,
          controller: _sysPromptCtrl,
          maxLines: 3,
          minLines: 2,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.aiIncludeContextTitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.aiIncludeContextSubtitle,
                    style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ToggleSwitch(
              checked: _includeContext,
              onChanged: (v) => setState(() => _includeContext = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAsrTab(AppLocalizations l10n, AppPalette pal) {
    final validMicIndex =
        (_asr.inputDeviceIndex >= 0 && _asr.inputDeviceIndex < _micDevices.length)
            ? _asr.inputDeviceIndex
            : -1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.aiAsrEnableTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
            ),
            ToggleSwitch(
              checked: _asr.enabled,
              onChanged: (v) => setState(() => _asr = _asr.copyWith(enabled: v)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _buildFieldLabel(l10n.aiAsrMicLabel, pal),
        ModernDropdownPill<int>(
          value: validMicIndex,
          onChanged: (v) =>
              setState(() => _asr = _asr.copyWith(inputDeviceIndex: v)),
          options: [
            ModernOption(value: -1, label: l10n.aiAsrDefaultMic),
            for (var i = 0; i < _micDevices.length; i++)
              ModernOption(value: i, label: _micDevices[i]),
          ],
        ),
        const SizedBox(height: 12),
        _buildFieldLabel(l10n.aiBaseUrlLabel, pal),
        _styledInput(
          pal: pal,
          controller: _asrBaseUrlCtrl,
          placeholder: l10n.aiAsrBaseUrlHint,
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiApiKeyLabel, pal),
        _styledInput(
          pal: pal,
          controller: _asrApiKeyCtrl,
          obscureText: _obscureAsrKey,
          placeholder: l10n.aiAsrApiKeyHint,
          suffix: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ModernIconButton(
              icon: AppIcons.eye,
              size: 26,
              iconSize: 15,
              active: !_obscureAsrKey,
              onPressed: () => setState(() => _obscureAsrKey = !_obscureAsrKey),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiAsrModelLabel, pal),
        _styledInput(
          pal: pal,
          controller: _asrModelCtrl,
          placeholder: 'whisper-1',
        ),
        const SizedBox(height: 10),
        _buildFieldLabel(l10n.aiAsrLanguageLabel, pal),
        _styledInput(pal: pal, controller: _asrLangCtrl, placeholder: 'zh'),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.aiAsrAutoSendTitle,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
            ),
            ToggleSwitch(
              checked: _asr.autoSendAfterTranscribe,
              onChanged: (v) => setState(
                () => _asr = _asr.copyWith(autoSendAfterTranscribe: v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTtsTab(AppLocalizations l10n, AppPalette pal) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.aiTtsAutoSpeakTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: pal.textPrimary,
                ),
              ),
            ),
            ToggleSwitch(
              checked: _voiceReply.autoSpeakReplies,
              onChanged: (v) => setState(
                () => _voiceReply = _voiceReply.copyWith(autoSpeakReplies: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.aiTtsReuseBookTitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.aiTtsReuseBookSubtitle,
                    style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ToggleSwitch(
              checked: _voiceReply.useBookSpeechTts,
              onChanged: (v) => setState(
                () => _voiceReply = _voiceReply.copyWith(useBookSpeechTts: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              '${l10n.aiTtsRateLabel}: ${_voiceReply.speechRate.toStringAsFixed(2)}x',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: pal.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Slider(
                value: _voiceReply.speechRate,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                onChanged: (v) => setState(
                  () => _voiceReply = _voiceReply.copyWith(speechRate: v),
                ),
              ),
            ),
          ],
        ),
        if (!_voiceReply.useBookSpeechTts) ...[
          const SizedBox(height: 12),
          _buildFieldLabel(l10n.aiBaseUrlLabel, pal),
          _styledInput(
            pal: pal,
            controller: _ttsBaseUrlCtrl,
            placeholder: l10n.aiAsrBaseUrlHint,
          ),
          const SizedBox(height: 10),
          _buildFieldLabel(l10n.aiApiKeyLabel, pal),
          _styledInput(
            pal: pal,
            controller: _ttsApiKeyCtrl,
            obscureText: _obscureTtsKey,
            placeholder: l10n.aiAsrApiKeyHint,
            suffix: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ModernIconButton(
                icon: AppIcons.eye,
                size: 26,
                iconSize: 15,
                active: !_obscureTtsKey,
                onPressed: () =>
                    setState(() => _obscureTtsKey = !_obscureTtsKey),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildFieldLabel(l10n.aiModelLabel, pal),
          _styledInput(pal: pal, controller: _ttsModelCtrl, placeholder: 'tts-1'),
          const SizedBox(height: 10),
          _buildFieldLabel(l10n.aiTtsVoiceLabel, pal),
          _styledInput(pal: pal, controller: _ttsVoiceCtrl, placeholder: 'alloy'),
        ],
      ],
    );
  }
}
