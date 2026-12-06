import 'dart:convert';
import 'dart:typed_data';

enum SpeechEngine { system, openAi, legado }

typedef LegadoSpeechRule = ({
  String name,
  bool enabled,
  Map<String, dynamic> raw,
});

class SpeechProfile {
  const SpeechProfile({
    this.engine = SpeechEngine.system,
    this.endpoint = '',
    this.model = 'tts-1',
    this.voice = 'alloy',
    this.systemVoice = '',
    this.apiKey = '',
    this.legado = '',
    this.legadoRule = '',
    this.dictionary = '',
    this.replace = true,
    this.rate = 1.0,
    this.volume = 100.0,
  });

  final SpeechEngine engine;
  final String endpoint,
      model,
      voice,
      systemVoice,
      apiKey,
      legado,
      legadoRule,
      dictionary;
  final bool replace;
  final double rate;
  final double volume;

  SpeechProfile copyWith({
    SpeechEngine? engine,
    String? endpoint,
    String? model,
    String? voice,
    String? systemVoice,
    String? apiKey,
    String? legado,
    String? legadoRule,
    String? dictionary,
    bool? replace,
    double? rate,
    double? volume,
  }) => SpeechProfile(
    engine: engine ?? this.engine,
    endpoint: endpoint ?? this.endpoint,
    model: model ?? this.model,
    voice: voice ?? this.voice,
    systemVoice: systemVoice ?? this.systemVoice,
    apiKey: apiKey ?? this.apiKey,
    legado: legado ?? this.legado,
    legadoRule: legadoRule ?? this.legadoRule,
    dictionary: dictionary ?? this.dictionary,
    replace: replace ?? this.replace,
    rate: rate ?? this.rate,
    volume: volume ?? this.volume,
  );

  Map<String, dynamic> toJson() => {
    'engine': engine.name,
    'endpoint': endpoint,
    'model': model,
    'voice': voice,
    'systemVoice': systemVoice,
    'apiKey': apiKey,
    'legado': legado,
    'legadoRule': legadoRule,
    'dictionary': dictionary,
    'replace': replace,
    'rate': rate,
    'volume': volume,
  };

  factory SpeechProfile.fromJson(Map<String, dynamic> map) => SpeechProfile(
    engine: SpeechEngine.values.byName(
      (map['engine'] as String?) ?? SpeechEngine.system.name,
    ),
    endpoint: map['endpoint'] as String? ?? '',
    model: map['model'] as String? ?? 'tts-1',
    voice: map['voice'] as String? ?? 'alloy',
    systemVoice: map['systemVoice'] as String? ?? '',
    apiKey: map['apiKey'] as String? ?? '',
    legado: map['legado'] as String? ?? '',
    legadoRule: map['legadoRule'] as String? ?? '',
    dictionary: map['dictionary'] as String? ?? '',
    replace: map['replace'] as bool? ?? true,
    rate: ((map['rate'] as num?)?.toDouble() ?? 1.0).clamp(0.75, 2.0),
    volume: ((map['volume'] as num?)?.toDouble() ?? 100.0).clamp(0.0, 100.0),
  );
}

class SpeechCancellation {
  bool cancelled = false;
  final _listeners = <void Function()>[];
  void onCancel(void Function() listener) {
    if (cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    cancelled = true;
    for (final listener in _listeners) {
      listener();
    }
    _listeners.clear();
  }

  void remove(void Function() listener) => _listeners.remove(listener);
}

abstract interface class BookSpeechBackend {
  Future<List<String>> voices();
  Future<Uint8List> synthesize(
    String text,
    SpeechProfile profile,
    SpeechCancellation token,
  );
}

abstract interface class BookSpeechOutput {
  Stream<bool> get completed;
  Stream<String> get errors;
  Future<void> open(Uint8List bytes);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> setRate(double rate);
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

abstract interface class BookSpeechStoreContract {
  Future<SpeechProfile> load();
  Future<void> save(SpeechProfile value);
  Future<void> savePlaybackPrefs({double? rate, double? volume});
  Future<void> mark(String id, int chapter, int block, int offset);
  Future<List<int>?> position(String id);
}

class SpeechCatalog {
  const SpeechCatalog({
    this.models = const [],
    this.voices = const [],
    this.voiceLabels = const {},
    this.modelsFromServer = false,
    this.voicesFromServer = false,
  });

  final List<String> models;
  final List<String> voices;

  /// Optional human-readable display labels keyed by voice ID (e.g. Fish Audio
  /// `title` for a 32-char `_id`), while [voices] stores exact API identifiers.
  final Map<String, String> voiceLabels;
  final bool modelsFromServer;
  final bool voicesFromServer;

  static const List<String> openAiPresetModels = [
    'tts-1',
    'tts-1-hd',
    'gpt-4o-mini-tts',
  ];

  static const List<String> fishAudioPresetModels = [
    's3-pro',
    's3-pro-free',
    's2.1-pro',
    's2.1-pro-free',
    'drama-3',
    's2-pro',
    's1',
  ];

  static const List<String> openAiPresetVoices = [
    'alloy',
    'ash',
    'ballad',
    'coral',
    'echo',
    'fable',
    'nova',
    'onyx',
    'sage',
    'shimmer',
    'verse',
  ];
}

abstract interface class RemoteSpeechDiscoveryService {
  Future<SpeechCatalog> discover({
    required String endpoint,
    String apiKey = '',
  });
}

class SpeechRequest {
  SpeechRequest(this.uri, this.method, this.headers, this.body);
  final Uri uri;
  final String method;
  final Map<String, String> headers;
  final String? body;

  static Uri validateEndpoint(String raw) {
    final uri = Uri.parse(raw.trim());
    if (!{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const FormatException('Expected an absolute HTTP(S) endpoint');
    }
    return uri;
  }

  /// Returns whether [uri] targets the official Fish Audio API host.
  static bool isOfficialFishAudioHost(Uri uri) {
    final host = uri.host.toLowerCase();
    return host == 'api.fish.audio' || host.endsWith('.fish.audio');
  }

  /// Detects Fish Audio / self-hosted Fish Speech endpoints by official host
  /// (`api.fish.audio`) or standard `/v1/tts` path suffix.
  static bool isFishAudioEndpoint(Uri uri) {
    if (isOfficialFishAudioHost(uri)) return true;
    final p = uri.path.replaceFirst(RegExp(r'/+$'), '').toLowerCase();
    return p == '/v1/tts' || p.endsWith('/v1/tts');
  }

  /// Safe string convenience wrapper around [isFishAudioEndpoint].
  static bool isFishAudioEndpointString(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    try {
      return isFishAudioEndpoint(validateEndpoint(trimmed));
    } catch (_) {
      return false;
    }
  }

  /// Normalizes a Fish Audio base URL (`https://api.fish.audio` or `.../v1`)
  /// to the concrete `/v1/tts` synthesis endpoint while preserving custom paths.
  static Uri normalizeFishAudioTtsUri(Uri uri) {
    final p = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (p.isEmpty) {
      return uri.replace(path: '/v1/tts');
    }
    if (p.toLowerCase().endsWith('/v1')) {
      return uri.replace(path: '$p/tts');
    }
    return uri;
  }

  /// Derives the root base URI for Fish Audio metadata endpoints such as
  /// `GET /model` (preserving any reverse-proxy prefix before `/v1/tts`).
  static Uri deriveFishAudioOrigin(String rawEndpoint) {
    final uri = validateEndpoint(rawEndpoint);
    var p = uri.path.replaceFirst(RegExp(r'/+$'), '');
    for (final suffix in const ['/v1/tts', '/tts', '/v1']) {
      if (p.toLowerCase().endsWith(suffix)) {
        p = p.substring(0, p.length - suffix.length);
        break;
      }
    }
    return uri.replace(path: p, query: null, fragment: null);
  }

  /// Derives the OpenAI-compatible API base URI (e.g. `https://host/v1`) from
  /// a full speech synthesis endpoint (`https://host/v1/audio/speech`) or a
  /// user-supplied base URL (`https://host/v1` / `https://host`).
  static Uri deriveDiscoveryBase(String rawEndpoint) {
    final uri = validateEndpoint(rawEndpoint);
    var p = uri.path.replaceFirst(RegExp(r'/+$'), '');
    for (final suffix in const ['/audio/speech', '/speech']) {
      if (p.toLowerCase().endsWith(suffix)) {
        p = p.substring(0, p.length - suffix.length);
        break;
      }
    }
    if (p.isEmpty) {
      p = '/v1';
    }
    return uri.replace(path: p, query: null, fragment: null);
  }

  /// Extracts a short human-readable detail from remote JSON/plain-text error
  /// bodies (OpenAI `error.message`, Fish Audio / FastAPI `message` / `detail`)
  /// while ignoring raw HTML error pages.
  static String? extractErrorDetail(String rawBody) {
    final trimmed = rawBody.trim();
    if (trimmed.isEmpty) return null;
    if (RegExp(r'^\s*<(!doctype|html|head|body)\b', caseSensitive: false)
        .hasMatch(trimmed)) {
      return null;
    }
    String? detail;
    try {
      final decoded = jsonDecode(trimmed);
      detail = _extractErrorFromJson(decoded);
    } catch (_) {
      detail = trimmed;
    }
    if (detail == null) return null;
    final singleLine = detail.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.isEmpty) return null;
    if (singleLine.length <= 180) return singleLine;
    return '${singleLine.substring(0, 177)}...';
  }

  static String? _extractErrorFromJson(Object? decoded) {
    if (decoded is String) return decoded;
    if (decoded is Map) {
      final error = decoded['error'];
      if (error is Map) {
        final msg = error['message'] ?? error['detail'] ?? error['code'];
        if (msg != null && msg.toString().trim().isNotEmpty) {
          return msg.toString();
        }
      } else if (error is String && error.trim().isNotEmpty) {
        return error;
      }
      for (final key in const ['message', 'msg']) {
        final value = decoded[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
      final detail = decoded['detail'];
      if (detail is String && detail.trim().isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) {
        final parts = <String>[];
        for (final entry in detail.take(2)) {
          if (entry is Map) {
            final msg = entry['msg']?.toString().trim() ?? '';
            final loc = entry['loc'];
            final field = loc is List && loc.isNotEmpty
                ? loc.last.toString().trim()
                : '';
            if (field.isNotEmpty && msg.isNotEmpty) {
              parts.add('$field: $msg');
            } else if (msg.isNotEmpty) {
              parts.add(msg);
            }
          } else if (entry != null) {
            final s = entry.toString().trim();
            if (s.isNotEmpty) parts.add(s);
          }
        }
        if (parts.isNotEmpty) return parts.join('; ');
      }
    }
    return null;
  }

  /// Parses model IDs from OpenAI-compatible `/models` JSON responses, placing
  /// speech/TTS-oriented models first while retaining all discovered models.
  static List<String> parseDiscoveredModels(Object? decoded) {
    final rawItems = switch (decoded) {
      {'data': final List items} => items,
      {'models': final List items} => items,
      final List items => items,
      _ => const <Object?>[],
    };
    final seen = <String>{};
    final ttsModels = <String>[];
    final otherModels = <String>[];
    final ttsHint = RegExp(
      r'tts|speech|kokoro|cosyvoice|fish|edge|sovits|bark|piper|chattts|orpheus|audio',
      caseSensitive: false,
    );
    for (final item in rawItems) {
      final id = switch (item) {
        final String s => s.trim(),
        {'id': final Object v} => v.toString().trim(),
        {'model': final Object v} => v.toString().trim(),
        {'name': final Object v} => v.toString().trim(),
        _ => '',
      };
      if (id.isEmpty || !seen.add(id)) continue;
      if (ttsHint.hasMatch(id)) {
        ttsModels.add(id);
      } else {
        otherModels.add(id);
      }
    }
    return [...ttsModels, ...otherModels];
  }

  /// Parses voice identifiers from OpenAI-compatible `/audio/voices` or
  /// `/voices` JSON responses.
  static List<String> parseDiscoveredVoices(Object? decoded) =>
      parseDiscoveredVoicesWithLabels(decoded).voices;

  /// Parses OpenAI-compatible `/audio/voices` or `/voices` JSON responses into
  /// voice IDs plus optional human-readable display labels.
  static ({List<String> voices, Map<String, String> labels})
  parseDiscoveredVoicesWithLabels(Object? decoded) {
    final rawItems = switch (decoded) {
      {'voices': final List items} => items,
      {'data': final List items} => items,
      final List items => items,
      _ => const <Object?>[],
    };
    final seen = <String>{};
    final voices = <String>[];
    final labels = <String, String>{};
    for (final item in rawItems) {
      final id = switch (item) {
        final String s => s.trim(),
        {'id': final Object v} => v.toString().trim(),
        {'voice_id': final Object v} => v.toString().trim(),
        {'voice': final Object v} => v.toString().trim(),
        {'shortName': final Object v} => v.toString().trim(),
        {'ShortName': final Object v} => v.toString().trim(),
        {'name': final Object v} => v.toString().trim(),
        {'display_name': final Object v} => v.toString().trim(),
        _ => '',
      };
      if (id.isEmpty || !seen.add(id)) continue;
      voices.add(id);
      if (item is Map) {
        final label = (item['display_name'] ?? item['title'] ?? item['name'])
            ?.toString()
            .trim();
        if (label != null && label.isNotEmpty && label != id) {
          labels[id] = label;
        }
      }
    }
    return (voices: voices, labels: labels);
  }

  /// Parses Fish Audio `GET /model` (`items[].{_id, title, type}`) or
  /// self-hosted Fish Speech `GET /v1/references/list` (`reference_ids[]`)
  /// responses into ordered voice IDs and human-readable display labels.
  static ({List<String> voices, Map<String, String> labels})
  parseFishAudioVoices(Object? decoded) {
    final rawItems = switch (decoded) {
      {'items': final List items} => items,
      {'reference_ids': final List items} => items,
      {'data': final List items} => items,
      final List items => items,
      _ => const <Object?>[],
    };
    final entries = <({String id, String title})>[];
    final seenIds = <String>{};
    final titleCounts = <String, int>{};

    for (final item in rawItems) {
      if (item is String) {
        final id = item.trim();
        if (id.isEmpty || !seenIds.add(id)) continue;
        entries.add((id: id, title: id));
        continue;
      }
      if (item is! Map) continue;
      final type = item['type']?.toString().trim().toLowerCase();
      if (type != null && type.isNotEmpty && type != 'tts') continue;
      final id = (item['_id'] ??
              item['id'] ??
              item['reference_id'] ??
              item['voice_id'])
          ?.toString()
          .trim();
      if (id == null || id.isEmpty || !seenIds.add(id)) continue;
      final rawTitle = (item['title'] ?? item['name'] ?? item['display_name'])
          ?.toString()
          .trim();
      final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : id;
      entries.add((id: id, title: title));
      titleCounts[title] = (titleCounts[title] ?? 0) + 1;
    }

    final voices = <String>[];
    final labels = <String, String>{};
    for (final entry in entries) {
      voices.add(entry.id);
      if (entry.title != entry.id) {
        final duplicate = (titleCounts[entry.title] ?? 0) > 1;
        final suffix = entry.id.length > 6 ? entry.id.substring(0, 6) : entry.id;
        labels[entry.id] = duplicate ? '${entry.title} ($suffix)' : entry.title;
      }
    }
    return (voices: voices, labels: labels);
  }

  /// Parses a single Legado `httpTTS` JSON object or a multi-entry JSON array
  /// into named declarative rules.
  static List<LegadoSpeechRule> parseLegadoRules(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Legado httpTTS JSON is empty');
    }
    final decoded = jsonDecode(trimmed);
    final rawList = switch (decoded) {
      Map() => [decoded],
      List() when decoded.isNotEmpty => decoded,
      _ => throw const FormatException(
        'Expected a Legado httpTTS JSON object or non-empty array',
      ),
    };
    final rules = <LegadoSpeechRule>[];
    final seenNames = <String, int>{};
    for (var i = 0; i < rawList.length; i++) {
      final entry = rawList[i];
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final url = map['url'];
      if (url is! String || url.trim().isEmpty) continue;
      final baseName =
          (map['name']?.toString().trim().isNotEmpty ?? false)
              ? map['name'].toString().trim()
              : 'Rule #${rules.length + 1}';
      final count = (seenNames[baseName] ?? 0) + 1;
      seenNames[baseName] = count;
      final name = count == 1 ? baseName : '$baseName ($count)';
      final enabled = map['enabled'] != false;
      rules.add((name: name, enabled: enabled, raw: map));
    }
    if (rules.isEmpty) {
      throw const FormatException(
        'No valid Legado httpTTS entry with a non-empty url field was found',
      );
    }
    return rules;
  }

  static SpeechRequest build(SpeechProfile profile, String text) {
    final headers = <String, String>{};
    if (profile.engine == SpeechEngine.openAi) {
      final uri = validateEndpoint(profile.endpoint);
      final apiKey = profile.apiKey.trim();
      if (apiKey.isNotEmpty) {
        headers['Authorization'] = 'Bearer $apiKey';
      }
      headers['Content-Type'] = 'application/json';
      if (isFishAudioEndpoint(uri)) {
        final targetUri = normalizeFishAudioTtsUri(uri);
        final model = profile.model.trim();
        if (model.isNotEmpty &&
            !SpeechCatalog.openAiPresetModels.contains(model)) {
          headers['model'] = model;
        }
        final payload = <String, Object?>{
          'text': text,
          'format': 'mp3',
        };
        final voice = profile.voice.trim();
        final isLeftoverOpenAiVoice =
            isOfficialFishAudioHost(uri) &&
            SpeechCatalog.openAiPresetVoices.contains(voice);
        if (voice.isNotEmpty && !isLeftoverOpenAiVoice) {
          payload['reference_id'] = voice;
        }
        return SpeechRequest(
          targetUri,
          'POST',
          headers,
          jsonEncode(payload),
        );
      }
      return SpeechRequest(
        uri,
        'POST',
        headers,
        jsonEncode({
          'model': profile.model,
          'voice': profile.voice,
          'input': text,
          'response_format': 'mp3',
        }),
      );
    }

    final rules = parseLegadoRules(profile.legado);
    final selected =
        (profile.legadoRule.isNotEmpty
            ? rules.where((r) => r.name == profile.legadoRule).firstOrNull
            : null) ??
        rules.where((r) => r.enabled).firstOrNull ??
        rules.first;
    final rule = selected.raw;
    final raw = rule['url'] as String;
    if (RegExp(r'@js:|<js>|javascript:', caseSensitive: false).hasMatch(raw)) {
      throw const FormatException('JavaScript TTS rules are not supported');
    }
    final split = RegExp(r',\s*(?=\{)').firstMatch(raw);
    final options = split == null
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(
            jsonDecode(raw.substring(split.end)) as Map,
          );
    final template = split == null ? raw : raw.substring(0, split.start);

    final variable = RegExp(r'\{\{\s*([^{}]+?)\s*\}\}');
    String expand(
      String value,
      String speechText, {
      required bool escapeJsonString,
    }) => value.replaceAllMapped(variable, (match) {
      final expr = match[1]!.trim();
      if (expr == 'speakText') return speechText;
      if (expr == 'java.encodeURI(speakText)' ||
          expr == 'encodeURI(speakText)' ||
          expr == 'encodeURIComponent(speakText)') {
        final encoded = Uri.encodeComponent(text);
        if (escapeJsonString) {
          final quoted = jsonEncode(encoded);
          return quoted.substring(1, quoted.length - 1);
        }
        return encoded;
      }
      if (expr == 'speakSpeed') return '50';
      final speedValue = _tryEvaluateSpeedExpr(expr, 50.0);
      if (speedValue != null) return speedValue;
      throw FormatException('Unsupported httpTTS variable: $expr');
    });

    for (final source in [rule['header'], options['headers']]) {
      if (source == null || source == '') continue;
      final values = source is String
          ? jsonDecode(source) as Map
          : source as Map;
      for (final entry in values.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value == null) continue;
        headers[key] = entry.value.toString();
      }
    }

    final method = (options['method'] ?? 'GET').toString().toUpperCase();
    if (!{'GET', 'POST'}.contains(method)) {
      throw FormatException('Only GET/POST supported, got $method');
    }

    final rawBody = options['body'];
    final body = rawBody is String
        ? rawBody
        : rawBody == null
        ? null
        : jsonEncode(rawBody);
    final isJson = body != null && RegExp(r'^\s*[\[{]').hasMatch(body);
    final quoted = jsonEncode(text);
    if (!headers.keys.any((key) => key.toLowerCase() == 'content-type') &&
        body != null) {
      headers['Content-Type'] = isJson
          ? 'application/json'
          : 'application/x-www-form-urlencoded';
    }

    return SpeechRequest(
      validateEndpoint(
        expand(template, Uri.encodeComponent(text), escapeJsonString: false),
      ),
      method,
      headers,
      body == null
          ? null
          : expand(
              body,
              isJson
                  ? quoted.substring(1, quoted.length - 1)
                  : Uri.encodeQueryComponent(text),
              escapeJsonString: isJson,
            ),
    );
  }

  /// Safely evaluates simple declarative arithmetic expressions involving
  /// `speakSpeed` (e.g. `speakSpeed * 4`, `(speakSpeed - 50) * 2`) with zero
  /// dynamic script execution.
  static String? _tryEvaluateSpeedExpr(String expr, double speakSpeed) {
    if (!expr.contains('speakSpeed')) return null;
    final normalized = expr.replaceAll('speakSpeed', speakSpeed.toString());
    if (!RegExp(r'^[\d.+\-*/()\s]+$').hasMatch(normalized)) return null;
    try {
      final parser = _SpeechArithmeticParser(normalized);
      final value = parser.parse();
      if (!value.isFinite) return null;
      if ((value - value.roundToDouble()).abs() < 1e-9) {
        return value.round().toString();
      }
      return value
          .toStringAsFixed(3)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    } catch (_) {
      return null;
    }
  }
}

class _SpeechArithmeticParser {
  _SpeechArithmeticParser(this._input);
  final String _input;
  int _pos = 0;

  double parse() {
    final result = _parseAddSub();
    _skipSpaces();
    if (_pos != _input.length) {
      throw const FormatException('Unexpected token');
    }
    return result;
  }

  void _skipSpaces() {
    while (_pos < _input.length && _input.codeUnitAt(_pos) <= 32) {
      _pos++;
    }
  }

  double _parseAddSub() {
    var left = _parseMulDiv();
    while (true) {
      _skipSpaces();
      if (_pos >= _input.length) break;
      final ch = _input[_pos];
      if (ch == '+') {
        _pos++;
        left += _parseMulDiv();
      } else if (ch == '-') {
        _pos++;
        left -= _parseMulDiv();
      } else {
        break;
      }
    }
    return left;
  }

  double _parseMulDiv() {
    var left = _parseUnary();
    while (true) {
      _skipSpaces();
      if (_pos >= _input.length) break;
      final ch = _input[_pos];
      if (ch == '*') {
        _pos++;
        left *= _parseUnary();
      } else if (ch == '/') {
        _pos++;
        final right = _parseUnary();
        if (right == 0) throw const FormatException('Division by zero');
        left /= right;
      } else {
        break;
      }
    }
    return left;
  }

  double _parseUnary() {
    _skipSpaces();
    if (_pos < _input.length && _input[_pos] == '+') {
      _pos++;
      return _parseUnary();
    }
    if (_pos < _input.length && _input[_pos] == '-') {
      _pos++;
      return -_parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    _skipSpaces();
    if (_pos >= _input.length) {
      throw const FormatException('Unexpected end of expression');
    }
    if (_input[_pos] == '(') {
      _pos++;
      final val = _parseAddSub();
      _skipSpaces();
      if (_pos >= _input.length || _input[_pos] != ')') {
        throw const FormatException('Missing closing parenthesis');
      }
      _pos++;
      return val;
    }
    final start = _pos;
    var hasDot = false;
    while (_pos < _input.length) {
      final c = _input.codeUnitAt(_pos);
      if (c >= 48 && c <= 57) {
        _pos++;
      } else if (c == 46 && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) {
      throw const FormatException('Expected number');
    }
    return double.parse(_input.substring(start, _pos));
  }
}
