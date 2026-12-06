import 'dart:convert';

import '../../domain/datasources/book_speech.dart';
import '../database/app_database.dart';
import 'secret_cipher.dart';

class BookSpeechStore implements BookSpeechStoreContract {
  BookSpeechStore(this.db);
  final AppDatabase db;

  /// DPAPI-encrypted remote credentials & rules (stripped from backup ZIPs).
  static const profileKey = 'book_speech_private_v1';

  /// Non-sensitive TTS preferences (voice, dictionary, rate, volume) preserved
  /// across backup & restore.
  static const prefsKey = 'book_speech_prefs_v1';

  Future<String?> _read(String key) async => (await (db.select(
    db.appPreferencesTable,
  )..where((row) => row.key.equals(key))).getSingleOrNull())?.valueJson;

  Future<void> _write(String key, String value) => db
      .into(db.appPreferencesTable)
      .insertOnConflictUpdate(
        AppPreferencesTableCompanion.insert(
          key: key,
          valueJson: value,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

  @override
  Future<SpeechProfile> load() async {
    final prefsRaw = await _read(prefsKey);
    final secretRaw = await _read(profileKey);
    if (prefsRaw == null && secretRaw == null) {
      return const SpeechProfile();
    }

    Map<String, dynamic> prefsMap = const {};
    if (prefsRaw != null) {
      final decoded = jsonDecode(prefsRaw);
      if (decoded is Map) {
        prefsMap = Map<String, dynamic>.from(decoded);
      }
    }

    Map<String, dynamic> secretMap = const {};
    if (secretRaw != null) {
      final encrypted = jsonDecode(secretRaw) as String;
      if (!SecretCipher.isProtected(encrypted)) {
        throw StateError('Invalid TTS settings');
      }
      final plain = SecretCipher.unprotect(encrypted);
      if (plain.isEmpty) throw StateError('TTS settings cannot be decrypted');
      final decoded = jsonDecode(plain);
      if (decoded is Map) {
        secretMap = Map<String, dynamic>.from(decoded);
      }
    }

    final engineName =
        (prefsMap['engine'] as String?) ??
        (secretMap['engine'] as String?) ??
        SpeechEngine.system.name;
    var engine = SpeechEngine.values.byName(engineName);
    // After a backup restore strips `book_speech_private_v1`, safely fall back
    // to Windows offline speech while preserving dictionary, voice, rate & volume.
    if (engine != SpeechEngine.system && secretRaw == null) {
      engine = SpeechEngine.system;
    }

    return SpeechProfile(
      engine: engine,
      endpoint: secretMap['endpoint'] as String? ?? '',
      model: secretMap['model'] as String? ?? 'tts-1',
      voice: secretMap['voice'] as String? ?? 'alloy',
      apiKey: secretMap['apiKey'] as String? ?? '',
      legado: secretMap['legado'] as String? ?? '',
      systemVoice:
          (prefsMap['systemVoice'] as String?) ??
          (secretMap['systemVoice'] as String?) ??
          '',
      legadoRule:
          (prefsMap['legadoRule'] as String?) ??
          (secretMap['legadoRule'] as String?) ??
          '',
      dictionary:
          (prefsMap['dictionary'] as String?) ??
          (secretMap['dictionary'] as String?) ??
          '',
      replace:
          (prefsMap['replace'] as bool?) ??
          (secretMap['replace'] as bool?) ??
          true,
      rate: ((prefsMap['rate'] as num?)?.toDouble() ??
              (secretMap['rate'] as num?)?.toDouble() ??
              1.0)
          .clamp(0.75, 2.0),
      volume: ((prefsMap['volume'] as num?)?.toDouble() ??
              (secretMap['volume'] as num?)?.toDouble() ??
              100.0)
          .clamp(0.0, 100.0),
    );
  }

  @override
  Future<void> save(SpeechProfile value) async {
    final secretPayload = {
      'endpoint': value.endpoint,
      'model': value.model,
      'voice': value.voice,
      'apiKey': value.apiKey,
      'legado': value.legado,
    };
    final secured = SecretCipher.protect(jsonEncode(secretPayload));
    if (!SecretCipher.isProtected(secured)) {
      throw StateError('DPAPI encryption unavailable');
    }

    final prefsPayload = {
      'engine': value.engine.name,
      'systemVoice': value.systemVoice,
      'legadoRule': value.legadoRule,
      'dictionary': value.dictionary,
      'replace': value.replace,
      'rate': value.rate.clamp(0.75, 2.0),
      'volume': value.volume.clamp(0.0, 100.0),
    };

    await _write(profileKey, jsonEncode(secured));
    await _write(prefsKey, jsonEncode(prefsPayload));
  }

  @override
  Future<void> savePlaybackPrefs({double? rate, double? volume}) async {
    final existingRaw = await _read(prefsKey);
    final prefs = <String, dynamic>{};
    if (existingRaw != null) {
      try {
        final decoded = jsonDecode(existingRaw);
        if (decoded is Map) {
          prefs.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }
    if (rate != null) prefs['rate'] = rate.clamp(0.75, 2.0);
    if (volume != null) prefs['volume'] = volume.clamp(0.0, 100.0);
    await _write(prefsKey, jsonEncode(prefs));
  }

  @override
  Future<void> mark(String id, int chapter, int block, int offset) =>
      _write('speech_pos:$id', jsonEncode([chapter, block, offset]));

  @override
  Future<List<int>?> position(String id) async {
    final raw = await _read('speech_pos:$id');
    return raw == null ? null : (jsonDecode(raw) as List).cast<int>();
  }
}
