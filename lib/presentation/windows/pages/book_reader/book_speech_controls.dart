import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/book_reader/tts_playback_controller.dart';
import '../../../../application/providers/app_providers.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../domain/entities/media_enums.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/modern_ui.dart';
import '../../widgets/reader_workbench_shell.dart';
import '../online/online_cover_image.dart';

String _formatSpeechError(Object error) {
  final raw = error.toString().trim();
  for (final prefix in const [
    'Bad state: ',
    'FormatException: ',
    'StateError: ',
  ]) {
    if (raw.startsWith(prefix)) {
      return raw.substring(prefix.length).trim();
    }
  }
  return raw;
}

WidgetStateProperty<BoxDecoration> _speechInputDecoration(AppPalette pal) {
  return WidgetStateProperty.resolveWith((states) {
    final focused = states.isFocused;
    return BoxDecoration(
      color: focused ? pal.surface1 : pal.surface2,
      borderRadius: AppRadii.smAll,
      border: Border.all(
        color: focused ? pal.accent.withValues(alpha: 0.65) : pal.borderSubtle,
        width: 1,
      ),
    );
  });
}

Future<void> showSpeechSettings(BuildContext context) =>
    showModernModalDialog<void>(
      context: context,
      builder: (_) => const _SpeechSettings(),
    );

class _SpeechSettings extends ConsumerStatefulWidget {
  const _SpeechSettings();
  @override
  ConsumerState<_SpeechSettings> createState() => _SpeechSettingsState();
}

class _SpeechSettingsState extends ConsumerState<_SpeechSettings> {
  final _endpointCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _voiceCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _legadoCtrl = TextEditingController();
  final _dictCtrl = TextEditingController();

  SpeechEngine _engine = SpeechEngine.system;
  String _systemVoice = '';
  String _legadoRule = '';
  List<String> _legadoRuleNames = const [];
  List<String> _systemVoices = const [];
  List<String> _discoveredModels = SpeechCatalog.openAiPresetModels;
  List<String> _discoveredVoices = SpeechCatalog.openAiPresetVoices;
  Map<String, String> _voiceLabels = const {};
  bool _wasFishEndpoint = false;
  bool _updatingFields = false;
  String? _fetchStatusMessage;
  bool _fetchStatusIsError = false;
  bool _fetchingCatalog = false;
  bool _loadingSystemVoices = false;
  bool _obscureApiKey = true;
  bool _replace = true;
  bool _busy = true;
  String? _errorDetail;

  @override
  void initState() {
    super.initState();
    _endpointCtrl.addListener(_onEndpointChanged);
    _legadoCtrl.addListener(_syncLegadoRuleOptions);
    _modelCtrl.addListener(_onTextFieldChanged);
    _voiceCtrl.addListener(_onTextFieldChanged);
    _load();
  }

  void _onTextFieldChanged() {
    if (_updatingFields || !mounted) return;
    setState(() {});
  }

  void _onEndpointChanged() {
    if (_updatingFields || !mounted) return;
    final isFish = SpeechRequest.isFishAudioEndpointString(_endpointCtrl.text);
    if (isFish != _wasFishEndpoint) {
      _wasFishEndpoint = isFish;
      _voiceLabels = const {};
      _fetchStatusMessage = null;
      _fetchStatusIsError = false;
      _updatingFields = true;
      try {
        if (isFish) {
          _discoveredModels = SpeechCatalog.fishAudioPresetModels;
          _discoveredVoices = const [];
          if (_modelCtrl.text.trim().isEmpty ||
              SpeechCatalog.openAiPresetModels.contains(
                _modelCtrl.text.trim(),
              )) {
            _modelCtrl.text = SpeechCatalog.fishAudioPresetModels.first;
          }
          if (SpeechCatalog.openAiPresetVoices.contains(
            _voiceCtrl.text.trim(),
          )) {
            _voiceCtrl.text = '';
          }
        } else {
          _discoveredModels = SpeechCatalog.openAiPresetModels;
          _discoveredVoices = SpeechCatalog.openAiPresetVoices;
          if (_modelCtrl.text.trim().isEmpty ||
              SpeechCatalog.fishAudioPresetModels.contains(
                _modelCtrl.text.trim(),
              )) {
            _modelCtrl.text = SpeechCatalog.openAiPresetModels.first;
          }
          if (_voiceCtrl.text.trim().isEmpty) {
            _voiceCtrl.text = SpeechCatalog.openAiPresetVoices.first;
          }
        }
      } finally {
        _updatingFields = false;
      }
    }
    setState(() {});
  }

  void _syncLegadoRuleOptions() {
    final raw = _legadoCtrl.text.trim();
    if (raw.isEmpty) {
      if (_legadoRuleNames.isNotEmpty) {
        setState(() {
          _legadoRuleNames = const [];
          _legadoRule = '';
        });
      }
      return;
    }
    try {
      final rules = SpeechRequest.parseLegadoRules(raw);
      final names = rules.map((r) => r.name).toList();
      final nextSelected = names.contains(_legadoRule)
          ? _legadoRule
          : (rules.where((r) => r.enabled).firstOrNull?.name ?? names.first);
      if (names.join('\u0000') != _legadoRuleNames.join('\u0000') ||
          nextSelected != _legadoRule) {
        setState(() {
          _legadoRuleNames = names;
          _legadoRule = nextSelected;
        });
      }
    } catch (_) {
      if (_legadoRuleNames.isNotEmpty) {
        setState(() => _legadoRuleNames = const []);
      }
    }
  }

  Future<void> _load() async {
    try {
      final profile = await ref
          .read(ttsPlaybackProvider.notifier)
          .loadProfile();
      if (!mounted) return;
      _engine = profile.engine;
      _replace = profile.replace;
      _systemVoice = profile.systemVoice;
      _legadoRule = profile.legadoRule;
      _updatingFields = true;
      try {
        _endpointCtrl.text = profile.endpoint;
        _modelCtrl.text = profile.model;
        _voiceCtrl.text = profile.voice;
        _apiKeyCtrl.text = profile.apiKey;
        _legadoCtrl.text = profile.legado;
        _dictCtrl.text = profile.dictionary;
      } finally {
        _updatingFields = false;
      }
      _wasFishEndpoint = SpeechRequest.isFishAudioEndpointString(
        profile.endpoint,
      );
      _discoveredModels = _wasFishEndpoint
          ? SpeechCatalog.fishAudioPresetModels
          : SpeechCatalog.openAiPresetModels;
      _discoveredVoices = _wasFishEndpoint
          ? const []
          : SpeechCatalog.openAiPresetVoices;
      _voiceLabels = const {};
      _syncLegadoRuleOptions();
    } catch (error) {
      _errorDetail = _formatSpeechError(error);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _refreshSystemVoices();
  }

  Future<void> _refreshSystemVoices() async {
    if (_loadingSystemVoices) return;
    setState(() => _loadingSystemVoices = true);
    try {
      final voices = await ref.read(systemSpeechProvider).voices();
      if (mounted) {
        setState(() {
          _systemVoices = voices;
          _loadingSystemVoices = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSystemVoices = false);
    }
  }

  Future<void> _fetchCatalog() async {
    final text = AppLocalizations.of(context);
    final endpoint = _endpointCtrl.text.trim();
    if (endpoint.isEmpty) {
      setState(() {
        _fetchStatusIsError = true;
        _fetchStatusMessage = const FormatException(
          'Expected an absolute HTTP(S) endpoint',
        ).message;
      });
      return;
    }
    setState(() {
      _fetchingCatalog = true;
      _fetchStatusMessage = null;
      _fetchStatusIsError = false;
      _errorDetail = null;
    });
    try {
      final catalog = await ref
          .read(remoteSpeechDiscoveryProvider)
          .discover(endpoint: endpoint, apiKey: _apiKeyCtrl.text.trim());
      if (!mounted) return;
      setState(() {
        _discoveredModels = catalog.models;
        _discoveredVoices = catalog.voices;
        _voiceLabels = catalog.voiceLabels;
        _updatingFields = true;
        try {
          if (catalog.models.isNotEmpty &&
              (_modelCtrl.text.trim().isEmpty ||
                  !catalog.models.contains(_modelCtrl.text.trim()))) {
            _modelCtrl.text = catalog.models.first;
          }
          if (catalog.voices.isNotEmpty &&
              (_voiceCtrl.text.trim().isEmpty ||
                  (catalog.voicesFromServer &&
                      !catalog.voices.contains(_voiceCtrl.text.trim())))) {
            _voiceCtrl.text = catalog.voices.first;
          }
        } finally {
          _updatingFields = false;
        }
        _fetchStatusIsError = false;
        if (catalog.modelsFromServer && catalog.voicesFromServer) {
          _fetchStatusMessage = text.ttsFetchSummaryServer(
            catalog.models.length,
            catalog.voices.length,
          );
        } else if (!catalog.modelsFromServer && catalog.voicesFromServer) {
          _fetchStatusMessage = text.ttsFetchSummaryServerVoices(
            catalog.voices.length,
            catalog.models.length,
          );
        } else if (catalog.modelsFromServer && !catalog.voicesFromServer) {
          _fetchStatusMessage = text.ttsFetchSummaryPresetVoices(
            catalog.models.length,
          );
        } else {
          _fetchStatusMessage = text.ttsFetchSummaryNoVoices;
        }
        _fetchingCatalog = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _fetchStatusIsError = true;
        _fetchStatusMessage = _formatSpeechError(error);
        _fetchingCatalog = false;
      });
    }
  }

  @override
  void dispose() {
    _endpointCtrl.removeListener(_onEndpointChanged);
    _legadoCtrl.removeListener(_syncLegadoRuleOptions);
    _modelCtrl.removeListener(_onTextFieldChanged);
    _voiceCtrl.removeListener(_onTextFieldChanged);
    _endpointCtrl.dispose();
    _modelCtrl.dispose();
    _voiceCtrl.dispose();
    _apiKeyCtrl.dispose();
    _legadoCtrl.dispose();
    _dictCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _errorDetail = null;
    });
    try {
      await ref
          .read(ttsPlaybackProvider.notifier)
          .configure(
            SpeechProfile(
              engine: _engine,
              endpoint: _endpointCtrl.text.trim(),
              model: _modelCtrl.text.trim(),
              voice: _voiceCtrl.text.trim(),
              apiKey: _apiKeyCtrl.text.trim(),
              legado: _legadoCtrl.text.trim(),
              legadoRule: _legadoRule,
              dictionary: _dictCtrl.text,
              replace: _replace,
              systemVoice: _systemVoice,
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorDetail = _formatSpeechError(error);
          _busy = false;
        });
      }
    }
  }

  Future<void> _importLegado() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Legado httpTTS', extensions: ['json']),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 1024 * 1024) {
        throw const FormatException('Rule file exceeds 1 MiB');
      }
      final raw = await file.readAsString();
      if (mounted) {
        setState(() {
          _legadoCtrl.text = raw;
          _errorDetail = null;
        });
        _syncLegadoRuleOptions();
      }
    } catch (error) {
      if (mounted) setState(() => _errorDetail = _formatSpeechError(error));
    }
  }

  Widget _buildSectionCard(AppPalette pal, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.surface1,
        borderRadius: AppRadii.mdAll,
        border: Border.all(color: pal.borderSubtle),
      ),
      child: child,
    );
  }

  Widget _buildInfoBanner(
    AppPalette pal, {
    required IconData icon,
    required String message,
    bool warning = false,
    bool accent = false,
  }) {
    final color = warning
        ? pal.warning
        : (accent ? pal.accentText : pal.textSecondary);
    final bg = warning
        ? pal.warning.withValues(alpha: pal.isDark ? 0.14 : 0.10)
        : (accent
            ? pal.accentSoft
            : pal.surface2.withValues(alpha: pal.isDark ? 0.72 : 0.92));
    final border = warning
        ? pal.warning.withValues(alpha: 0.42)
        : (accent ? pal.accent.withValues(alpha: 0.28) : pal.borderSubtle);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.smAll,
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: color, height: 1.42),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(AppPalette pal, String label, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: pal.textSecondary,
            ),
          ),
          if (trailing != null) ...[
            const Spacer(),
            trailing,
          ],
        ],
      ),
    );
  }

  Widget _buildSoftTextBox(
    AppPalette pal, {
    Key? key,
    required TextEditingController controller,
    String? placeholder,
    bool obscureText = false,
    int maxLines = 1,
    IconData? prefixIcon,
    bool monospace = false,
  }) {
    final box = TextBox(
      key: key,
      controller: controller,
      obscureText: obscureText,
      maxLines: maxLines,
      unfocusedColor: Colors.transparent,
      highlightColor: Colors.transparent,
      decoration: _speechInputDecoration(pal),
      padding: EdgeInsets.symmetric(
        horizontal: prefixIcon != null ? 8 : 11,
        vertical: maxLines > 1 ? 9 : 7,
      ),
      prefix: prefixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 10, right: 2),
              child: Icon(prefixIcon, size: 14.5, color: pal.textTertiary),
            ),
      placeholder: placeholder,
      placeholderStyle: TextStyle(color: pal.textTertiary, fontSize: 12.5),
      style: TextStyle(
        fontSize: monospace ? 12 : 13,
        fontFamily: monospace ? 'Consolas' : null,
        color: pal.textPrimary,
        height: monospace ? 1.4 : null,
      ),
    );
    if (maxLines == 1) {
      return SizedBox(height: 36, child: box);
    }
    return box;
  }

  Widget _buildComboSelector({
    required AppPalette pal,
    required String label,
    required TextEditingController controller,
    required List<String> options,
    Map<String, String> optionLabels = const {},
    required String hint,
    required String searchPlaceholder,
    required String emptySearchLabel,
    required Key inputKey,
    required Key pickerKey,
  }) {
    final current = controller.text.trim();
    final uniqueOptions = <String>[
      if (current.isNotEmpty && !options.contains(current)) current,
      ...options,
    ];
    final dropdownValue = uniqueOptions.contains(current)
        ? current
        : (uniqueOptions.isNotEmpty ? uniqueOptions.first : '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFieldLabel(pal, label),
        if (uniqueOptions.isNotEmpty) ...[
          ModernDropdownPill<String>(
            key: pickerKey,
            value: dropdownValue,
            expand: true,
            searchable: uniqueOptions.length > 5,
            searchPlaceholder: searchPlaceholder,
            emptySearchLabel: emptySearchLabel,
            onChanged: (selected) {
              controller.text = selected;
              setState(() {});
            },
            options: [
              for (final item in uniqueOptions)
                ModernOption<String>(
                  value: item,
                  label: (optionLabels[item]?.isNotEmpty ?? false)
                      ? optionLabels[item]!
                      : item,
                  tooltip: (optionLabels[item]?.isNotEmpty ?? false) &&
                          optionLabels[item] != item
                      ? item
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        _buildSoftTextBox(
          pal,
          key: inputKey,
          controller: controller,
          placeholder: hint,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final pal = context.palette;

    return ModernModalDialog(
      title: text.ttsTitle,
      subtitle: text.ttsSettingsSubtitle,
      icon: AppIcons.headphones,
      maxWidth: 590,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ---- Section 1: Segmented Engine Picker ----
            _buildFieldLabel(pal, text.ttsEngineSection),
            Align(
              alignment: Alignment.centerLeft,
              child: ModernSegmentedControl<SpeechEngine>(
                compact: true,
                value: _engine,
                onChanged: (value) => setState(() {
                  _engine = value;
                  _errorDetail = null;
                }),
                options: [
                  ModernOption(
                    value: SpeechEngine.system,
                    icon: AppIcons.volume,
                    label: text.ttsEngineWindowsShort,
                  ),
                  ModernOption(
                    value: SpeechEngine.openAi,
                    icon: AppIcons.globe,
                    label: text.ttsEngineOpenAiShort,
                  ),
                  ModernOption(
                    value: SpeechEngine.legado,
                    icon: AppIcons.code,
                    label: text.ttsEngineLegadoShort,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ---- Section 2: Active Engine Card ----
            _buildSectionCard(
              pal,
              child: switch (_engine) {
                SpeechEngine.system => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildFieldLabel(pal, text.ttsVoiceLabel),
                      Row(
                        children: [
                          Expanded(
                            child: ModernDropdownPill<String>(
                              value: _systemVoice,
                              expand: true,
                              searchable: _systemVoices.length > 6,
                              searchPlaceholder: text.ttsSearchVoices,
                              emptySearchLabel: text.ttsNoMatchingItems,
                              leadingIcon: AppIcons.volume,
                              onChanged: (value) =>
                                  setState(() => _systemVoice = value),
                              options: [
                                ModernOption(
                                  value: '',
                                  label: text.ttsSystemDefault,
                                ),
                                for (final name in {
                                  ..._systemVoices,
                                  if (_systemVoice.isNotEmpty) _systemVoice,
                                })
                                  ModernOption(value: name, label: name),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ModernIconButton(
                            icon: AppIcons.refresh,
                            subtleBackground: true,
                            tooltip: text.ttsRefreshVoices,
                            onPressed:
                                _loadingSystemVoices ? null : _refreshSystemVoices,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildInfoBanner(
                        pal,
                        icon: AppIcons.info,
                        message: text.ttsVoiceHelp,
                      ),
                    ],
                  ),
                SpeechEngine.openAi => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildInfoBanner(
                        pal,
                        icon: AppIcons.info,
                        message: text.ttsRemoteNotice,
                      ),
                      const SizedBox(height: 12),
                      _buildFieldLabel(
                        pal,
                        text.ttsEndpointLabel,
                        trailing: _endpointCtrl.text.trim().isEmpty
                            ? null
                            : Container(
                                key: const Key('tts_protocol_badge'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _wasFishEndpoint
                                      ? pal.accentSoft
                                      : pal.surface2,
                                  borderRadius: AppRadii.fullAll,
                                  border: Border.all(
                                    color: _wasFishEndpoint
                                        ? pal.accent.withValues(alpha: 0.35)
                                        : pal.borderSubtle,
                                  ),
                                ),
                                child: Text(
                                  _wasFishEndpoint
                                      ? text.ttsProtocolFishAudio
                                      : text.ttsProtocolOpenAi,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _wasFishEndpoint
                                        ? pal.accentText
                                        : pal.textSecondary,
                                  ),
                                ),
                              ),
                      ),
                      _buildSoftTextBox(
                        pal,
                        key: const Key('tts_endpoint_input'),
                        controller: _endpointCtrl,
                        prefixIcon: AppIcons.globe,
                        placeholder:
                            'https://api.example.com/v1/audio/speech  |  https://api.fish.audio/v1/tts',
                      ),
                      const SizedBox(height: 10),
                      _buildFieldLabel(pal, text.ttsApiKeyLabel),
                      Row(
                        children: [
                          Expanded(
                            child: _buildSoftTextBox(
                              pal,
                              key: const Key('tts_apikey_input'),
                              controller: _apiKeyCtrl,
                              obscureText: _obscureApiKey,
                              placeholder: 'sk-...',
                            ),
                          ),
                          const SizedBox(width: 8),
                          ModernIconButton(
                            icon: AppIcons.eye,
                            subtleBackground: true,
                            active: !_obscureApiKey,
                            onPressed: () => setState(
                              () => _obscureApiKey = !_obscureApiKey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          ModernPillButton(
                            key: const Key('tts_fetch_catalog_btn'),
                            icon: AppIcons.cloudSync,
                            loading: _fetchingCatalog,
                            compact: true,
                            variant: ModernButtonVariant.subtle,
                            label: _fetchingCatalog
                                ? text.ttsFetching
                                : text.ttsFetchModelsVoices,
                            onPressed: _fetchingCatalog ? null : _fetchCatalog,
                          ),
                          if (_fetchStatusMessage != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildInfoBanner(
                                pal,
                                icon: _fetchStatusIsError
                                    ? AppIcons.warning
                                    : AppIcons.checkCircle,
                                message: _fetchStatusMessage!,
                                warning: _fetchStatusIsError,
                                accent: !_fetchStatusIsError,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildComboSelector(
                              pal: pal,
                              label: text.ttsModelLabel,
                              controller: _modelCtrl,
                              options: _discoveredModels,
                              hint: _wasFishEndpoint
                                  ? text.ttsFishModelHint
                                  : text.ttsCustomModelHint,
                              searchPlaceholder: text.ttsSearchModels,
                              emptySearchLabel: text.ttsNoMatchingItems,
                              inputKey: const Key('tts_model_input'),
                              pickerKey: const Key('tts_model_picker'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildComboSelector(
                              pal: pal,
                              label: text.ttsVoiceLabel,
                              controller: _voiceCtrl,
                              options: _discoveredVoices,
                              optionLabels: _voiceLabels,
                              hint: _wasFishEndpoint
                                  ? text.ttsFishVoiceHint
                                  : text.ttsCustomVoiceHint,
                              searchPlaceholder: text.ttsSearchVoices,
                              emptySearchLabel: text.ttsNoMatchingItems,
                              inputKey: const Key('tts_voice_input'),
                              pickerKey: const Key('tts_voice_picker'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                SpeechEngine.legado => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildInfoBanner(
                        pal,
                        icon: AppIcons.info,
                        message: text.ttsRemoteNotice,
                      ),
                      const SizedBox(height: 12),
                      _buildFieldLabel(
                        pal,
                        text.ttsLegado,
                        trailing: ModernPillButton(
                          icon: AppIcons.upload,
                          compact: true,
                          variant: ModernButtonVariant.subtle,
                          label: text.osmImportFileBtn,
                          onPressed: _importLegado,
                        ),
                      ),
                      _buildSoftTextBox(
                        pal,
                        controller: _legadoCtrl,
                        maxLines: 5,
                        monospace: true,
                        placeholder:
                            '{"name":"Voice","url":"https://speech.example/tts?text={{speakText}}"}',
                      ),
                      if (_legadoRuleNames.length > 1) ...[
                        const SizedBox(height: 10),
                        _buildFieldLabel(
                          pal,
                          text.ttsLegadoRuleLabel,
                          trailing: Text(
                            text.ttsLegadoRuleCount(_legadoRuleNames.length),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: pal.accentText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        ModernDropdownPill<String>(
                          value: _legadoRuleNames.contains(_legadoRule)
                              ? _legadoRule
                              : _legadoRuleNames.first,
                          expand: true,
                          searchable: _legadoRuleNames.length > 6,
                          searchPlaceholder: text.ttsSearchVoices,
                          emptySearchLabel: text.ttsNoMatchingItems,
                          onChanged: (value) =>
                              setState(() => _legadoRule = value),
                          options: [
                            for (final name in _legadoRuleNames)
                              ModernOption(value: name, label: name),
                          ],
                        ),
                      ],
                    ],
                  ),
              },
            ),
            const SizedBox(height: 12),

            // ---- Section 3: Pronunciation Replacement Dictionary ----
            _buildSectionCard(
              pal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        AppIcons.translate,
                        size: 15,
                        color: pal.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text.ttsDictionary,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      ToggleSwitch(
                        checked: _replace,
                        onChanged: (value) => setState(() => _replace = value),
                      ),
                    ],
                  ),
                  if (_replace) ...[
                    const SizedBox(height: 8),
                    Text(
                      text.ttsRules,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: pal.textSecondary,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildSoftTextBox(
                      pal,
                      controller: _dictCtrl,
                      maxLines: 3,
                      monospace: true,
                      placeholder: '原文 => 读音',
                    ),
                  ],
                ],
              ),
            ),

            if (_errorDetail != null) ...[
              const SizedBox(height: 12),
              _buildInfoBanner(
                pal,
                icon: AppIcons.warning,
                warning: true,
                message: '${text.ttsConfigError}\n$_errorDetail',
              ),
            ],
          ],
        ),
      ),
      actions: [
        ModernPillButton(
          label: text.cancel,
          variant: ModernButtonVariant.subtle,
          onPressed: () => Navigator.pop(context),
        ),
        ModernPillButton(
          key: const Key('tts_settings_save_btn'),
          label: text.save,
          variant: ModernButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
    );
  }
}

/// Ergonomic Sky-Glass docked TTS playback bar shared between
/// `ReflowReaderPage` (adapts to [readerPalette]) and `AudioMiniPlayerBar`.
class BookSpeechControls extends ConsumerWidget {
  const BookSpeechControls({
    super.key,
    this.onReturn,
    this.readerPalette,
  });

  final VoidCallback? onReturn;
  final ReaderWorkbenchPalette? readerPalette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ttsPlaybackProvider);
    final ctrl = ref.read(ttsPlaybackProvider.notifier);
    final text = AppLocalizations.of(context);
    final entry = state.entry;
    if (entry == null) return const SizedBox.shrink();

    final appPal = context.palette;
    final rp = readerPalette;
    final bgColor = rp?.ribbonBg ?? appPal.surface1;
    final fgColor = rp?.foreground ?? appPal.textPrimary;
    final mutedColor = rp?.muted ?? appPal.textSecondary;
    final borderColor = rp?.border ?? appPal.borderSubtle;
    final accentColor = rp?.accent ?? appPal.accent;
    final hoverColor = rp?.hoverBg ?? appPal.surface2;
    final activeBg = rp?.activeItemBg ?? appPal.accentSoft;
    final isDark = rp?.isDark ?? appPal.isDark;

    final coverBytes = entry.item.coverCacheKey != null
        ? ref.watch(coverBytesProvider(entry.item.coverCacheKey!)).asData?.value
        : null;
    final onlineCoverUrl = state.online?.coverUrl;

    final errorDetail = state.error == null
        ? null
        : _formatSpeechError(state.error!);
    final isPreparing = errorDetail == null && state.chunk == null;
    final primaryLine = errorDetail != null
        ? '${text.ttsFailure} · $errorDetail'
        : (state.chunk?.original ?? text.ttsPreparing);
    final metaLine = state.chapterTitle.trim().isNotEmpty
        ? '${entry.item.title} · ${state.chapterTitle.trim()}'
        : entry.item.title;

    final volumePresets = <double>{
      0.0,
      25.0,
      50.0,
      75.0,
      100.0,
      state.volume.roundToDouble().clamp(0.0, 100.0),
    }.toList()
      ..sort();

    return Container(
      key: const Key('book_speech_controls_bar'),
      height: 64,
      decoration: BoxDecoration(
        color: bgColor,
        border: rp == null
            ? Border(top: BorderSide(color: borderColor, width: 1))
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          // ---- Left Zone: Cover + Live Spoken Sentence + Book Meta ----
          Expanded(
            flex: 5,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.smAll,
                    color: activeBg,
                    border: Border.all(
                      color: state.playing
                          ? accentColor.withValues(alpha: 0.55)
                          : borderColor,
                      width: state.playing ? 1.4 : 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: coverBytes != null && coverBytes.isNotEmpty
                      ? Image.memory(
                          coverBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : (onlineCoverUrl != null &&
                              onlineCoverUrl.trim().isNotEmpty)
                          ? OnlineCoverImage(
                              url: onlineCoverUrl,
                              mediaType: MediaType.book,
                              iconSize: 18,
                            )
                          : Center(
                              child: Icon(
                                AppIcons.book,
                                size: 18,
                                color: accentColor,
                              ),
                            ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: primaryLine,
                        child: Row(
                          children: [
                            if (isPreparing) ...[
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: ProgressRing(strokeWidth: 2),
                              ),
                              const SizedBox(width: 6),
                            ] else if (errorDetail != null) ...[
                              Icon(
                                AppIcons.warning,
                                size: 13.5,
                                color: appPal.warning,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                primaryLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: errorDetail != null
                                      ? appPal.warning
                                      : fgColor,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              metaLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: mutedColor,
                                height: 1.2,
                              ),
                            ),
                          ),
                          if (onReturn != null) ...[
                            const SizedBox(width: 8),
                            _SpeechInlinePillBtn(
                              key: const Key('tts_return_btn'),
                              icon: AppIcons.book,
                              label: text.ttsReturn,
                              accentColor: accentColor,
                              activeBg: activeBg,
                              onPressed: onReturn!,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // ---- Center Zone: Primary Transport Controls ----
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SpeechRoundIconBtn(
                key: const Key('tts_prev_btn'),
                icon: AppIcons.skipPrev,
                tooltip: text.ttsPrevious,
                size: 32,
                iconSize: 16,
                fgColor: fgColor,
                hoverBg: hoverColor,
                onPressed: () => ctrl.skip(-1),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: text.ttsToggle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: const Key('tts_play_pause_btn'),
                    onTap: ctrl.toggle,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withValues(
                              alpha: isDark ? 0.38 : 0.30,
                            ),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        state.playing ? AppIcons.pause : AppIcons.play,
                        size: 17,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SpeechRoundIconBtn(
                key: const Key('tts_next_btn'),
                icon: AppIcons.skipNext,
                tooltip: text.ttsNext,
                size: 32,
                iconSize: 16,
                fgColor: fgColor,
                hoverBg: hoverColor,
                onPressed: () => ctrl.skip(1),
              ),
            ],
          ),

          const SizedBox(width: 12),

          // ---- Right Zone: Speed, Volume, Sleep, Offline Fallback, Settings & Close ----
          Expanded(
            flex: 5,
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.error != null &&
                        ctrl.profile.engine != SpeechEngine.system) ...[
                      ModernPillButton(
                        icon: AppIcons.volume,
                        compact: true,
                        variant: ModernButtonVariant.subtle,
                        label: text.ttsOffline,
                        onPressed: () => ctrl.offline(autoPlay: true),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Tooltip(
                      message: text.ttsRateTooltip,
                      child: ModernDropdownPill<double>(
                        value: state.rate,
                        compact: true,
                        onChanged: ctrl.setRate,
                        options: [
                          for (final rate in [0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
                            ModernOption(value: rate, label: '$rate×'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: text.ttsVolumeTooltip,
                      child: Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            final delta = event.scrollDelta.dy < 0 ? 5.0 : -5.0;
                            unawaited(
                              ctrl.setVolume(
                                (state.volume + delta).clamp(0.0, 100.0),
                              ),
                            );
                          }
                        },
                        child: ModernDropdownPill<double>(
                          value: state.volume.roundToDouble().clamp(0.0, 100.0),
                          compact: true,
                          leadingIcon: state.volume <= 0.01
                              ? AppIcons.volumeMute
                              : AppIcons.volume,
                          onChanged: ctrl.setVolume,
                          options: [
                            for (final volume in volumePresets)
                              ModernOption(
                                value: volume,
                                label: '${volume.round()}%',
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: text.ttsSleepTooltip,
                      child: ModernDropdownPill<int>(
                        value: state.sleep,
                        compact: true,
                        leadingIcon: AppIcons.sleepTimer,
                        onChanged: ctrl.setSleep,
                        options: [
                          ModernOption(value: 0, label: text.ttsTimerOff),
                          for (final minutes in [15, 30, 45, 60])
                            ModernOption(
                              value: minutes,
                              label: text.ttsMinutes(minutes),
                            ),
                          ModernOption(value: -1, label: text.ttsEndChapter),
                        ],
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 18,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: borderColor,
                    ),
                    _SpeechRoundIconBtn(
                      key: const Key('tts_settings_btn'),
                      icon: AppIcons.settings,
                      tooltip: text.ttsOpenSettings,
                      size: 30,
                      iconSize: 15,
                      fgColor: mutedColor,
                      hoverFgColor: fgColor,
                      hoverBg: hoverColor,
                      onPressed: () => showSpeechSettings(context),
                    ),
                    const SizedBox(width: 4),
                    _SpeechRoundIconBtn(
                      key: const Key('tts_stop_btn'),
                      icon: AppIcons.close,
                      tooltip: text.ttsStop,
                      size: 30,
                      iconSize: 15,
                      fgColor: mutedColor,
                      hoverFgColor: const Color(0xFFE11D48),
                      hoverBg: const Color(0xFFE11D48).withValues(alpha: 0.14),
                      onPressed: ctrl.stop,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeechRoundIconBtn extends StatefulWidget {
  const _SpeechRoundIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.iconSize,
    required this.fgColor,
    required this.hoverBg,
    required this.onPressed,
    this.hoverFgColor,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final double iconSize;
  final Color fgColor;
  final Color? hoverFgColor;
  final Color hoverBg;
  final VoidCallback onPressed;

  @override
  State<_SpeechRoundIconBtn> createState() => _SpeechRoundIconBtnState();
}

class _SpeechRoundIconBtnState extends State<_SpeechRoundIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hovered
                  ? (widget.hoverFgColor ?? widget.fgColor)
                  : widget.fgColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeechInlinePillBtn extends StatefulWidget {
  const _SpeechInlinePillBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.activeBg,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final Color activeBg;
  final VoidCallback onPressed;

  @override
  State<_SpeechInlinePillBtn> createState() => _SpeechInlinePillBtnState();
}

class _SpeechInlinePillBtnState extends State<_SpeechInlinePillBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.accentColor.withValues(alpha: 0.22)
                : widget.activeBg,
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: widget.accentColor.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 11, color: widget.accentColor),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: widget.accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
