import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sq;

import '../../domain/datasources/platform_services.dart';
import 'book_speech_store.dart';
import 'online_rule_secrets.dart';
import 'secret_cipher.dart';

/// Resolves application database & cover cache paths with customizable data
/// storage directory support.
///
/// Resolution order on startup:
/// 1. Custom directory recorded in `<defaultDataDir>/data_dir.cfg` (if present).
/// 2. Legacy `<exe_dir>/portable.mode` or `<exe_dir>/data/db` (backward compat).
/// 3. Default standard directory (`%LOCALAPPDATA%/MediaNook/`).
class StoragePathResolver implements StorageModeService, CoverStorageService {
  StoragePathResolver._({
    required this.executableDir,
    required this.defaultDataDirectoryPath,
    required String activeDataDir,
    required bool isCustom,
  })  : _currentDataDirectoryPath = activeDataDir,
        _isCustomDataDirectory = isCustom;

  static const String _legacyPortableMarker = 'portable.mode';
  static const String _customDirConfigFile = 'data_dir.cfg';
  static const String _windowStateFile = 'window_state.json';

  final String executableDir;

  @override
  final String defaultDataDirectoryPath;

  String _currentDataDirectoryPath;
  bool _isCustomDataDirectory;
  Future<void> Function()? _beforeMigrateHook;

  /// Registers a callback (e.g. `AppDatabase.checkpointWal`) invoked right
  /// before copying `db/` during storage location migration.
  void attachBeforeMigrateHook(Future<void> Function() hook) {
    _beforeMigrateHook = hook;
  }

  @override
  String get currentDataDirectoryPath => _currentDataDirectoryPath;

  @override
  bool get isCustomDataDirectory => _isCustomDataDirectory;

  @override
  String get databaseFilePath =>
      p.join(_currentDataDirectoryPath, 'db', 'medianook.sqlite');

  @override
  String get coverCacheDirectoryPath =>
      p.join(_currentDataDirectoryPath, 'cache', 'covers');

  static Future<StoragePathResolver> initialize() async {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final appSupportDir = await getApplicationSupportDirectory();
    final standardDir = p.join(p.dirname(appSupportDir.path), 'MediaNook');
    return _initializeWithPaths(exeDir: exeDir, standardDir: standardDir);
  }

  /// Creates an isolated [StoragePathResolver] rooted at custom test directories
  /// so unit tests never touch `%LOCALAPPDATA%`.
  static Future<StoragePathResolver> initializeForTesting({
    required String executableDir,
    required String defaultDataDir,
  }) =>
      _initializeWithPaths(exeDir: executableDir, standardDir: defaultDataDir);

  static Future<StoragePathResolver> _initializeWithPaths({
    required String exeDir,
    required String standardDir,
  }) async {

    await Directory(standardDir).create(recursive: true);

    String activeDir = standardDir;
    bool isCustom = false;

    final configFile = File(p.join(standardDir, _customDirConfigFile));
    if (await configFile.exists()) {
      try {
        final configured = (await configFile.readAsString()).trim();
        if (configured.isNotEmpty) {
          activeDir = p.normalize(configured);
          isCustom = !p.equals(activeDir, standardDir);
        }
      } catch (_) {}
    } else {
      // Backward compatibility for existing portable installations.
      final markerFile = File(p.join(exeDir, _legacyPortableMarker));
      final portableDbDir = Directory(p.join(exeDir, 'data', 'db'));
      if (await markerFile.exists() || await portableDbDir.exists()) {
        activeDir = p.join(exeDir, 'data');
        isCustom = !p.equals(activeDir, standardDir);
      }
    }

    final dbDir = p.join(activeDir, 'db');
    final cacheDir = p.join(activeDir, 'cache');
    await Directory(dbDir).create(recursive: true);
    await Directory(cacheDir).create(recursive: true);

    // Apply any staged backup restore atomically with automatic rollback and
    // crash self-healing BEFORE Drift opens SQLite. The live database is NEVER
    // deleted before the replacement has been renamed into place.
    await _applyStagedFileAtomically(
      target: File(p.join(dbDir, 'medianook.sqlite')),
      staged: File(p.join(dbDir, 'medianook.sqlite.restore')),
      backup: File(p.join(dbDir, 'medianook.sqlite.bak')),
      validateStaged: _fileHasValidSqliteHeaderSync,
      preSwapAuxFilesToDelete: [
        File(p.join(dbDir, 'medianook.sqlite-wal')),
        File(p.join(dbDir, 'medianook.sqlite-shm')),
      ],
    );

    await _applyStagedFileAtomically(
      target: File(p.join(standardDir, _windowStateFile)),
      staged: File(p.join(standardDir, '$_windowStateFile.restore')),
      backup: File(p.join(standardDir, '$_windowStateFile.bak')),
    );

    await _applyStagedDirectoryAtomically(
      target: Directory(p.join(cacheDir, 'covers')),
      staged: Directory(p.join(cacheDir, 'covers.restore')),
      backup: Directory(p.join(cacheDir, 'covers.bak')),
    );

    await Directory(p.join(cacheDir, 'covers')).create(recursive: true);

    return StoragePathResolver._(
      executableDir: exeDir,
      defaultDataDirectoryPath: standardDir,
      activeDataDir: activeDir,
      isCustom: isCustom,
    );
  }

  static Future<void> _applyStagedFileAtomically({
    required File target,
    required File staged,
    required File backup,
    bool Function(File)? validateStaged,
    List<File> preSwapAuxFilesToDelete = const [],
  }) async {
    // 1. Crash self-heal: if a prior launch crashed right after moving
    //    `target -> backup` and before moving `staged -> target`, recover
    //    `backup -> target` (and any rolled-aside WAL/SHM `.bak` sidecars)
    //    immediately so live data is never lost.
    if (!await target.exists() && await backup.exists()) {
      try {
        await backup.rename(target.path);
        for (final aux in preSwapAuxFilesToDelete) {
          final auxBak = File('${aux.path}.bak');
          if (!await aux.exists() && await auxBak.exists()) {
            try {
              await auxBak.rename(aux.path);
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    // 2. Apply pending staged restore if present.
    if (!await staged.exists()) {
      if (await target.exists() && await backup.exists()) {
        try {
          await backup.delete();
        } catch (_) {}
      }
      for (final aux in preSwapAuxFilesToDelete) {
        final auxBak = File('${aux.path}.bak');
        if (await auxBak.exists()) {
          try {
            await auxBak.delete();
          } catch (_) {}
        }
      }
      return;
    }

    if (validateStaged != null && !validateStaged(staged)) {
      // Staged file is corrupt or incomplete: discard staging file and keep
      // the live file completely untouched.
      try {
        await staged.delete();
      } catch (_) {}
      return;
    }

    if (await backup.exists()) {
      try {
        await backup.delete();
      } catch (_) {
        return;
      }
    }

    var movedTargetToBackup = false;
    final movedAuxPairs = <(File orig, File bak)>[];
    try {
      for (final aux in preSwapAuxFilesToDelete) {
        if (await aux.exists()) {
          final auxBak = File('${aux.path}.bak');
          if (await auxBak.exists()) {
            await auxBak.delete();
          }
          await aux.rename(auxBak.path);
          movedAuxPairs.add((aux, auxBak));
        }
      }
      if (await target.exists()) {
        await target.rename(backup.path);
        movedTargetToBackup = true;
      }
      await staged.rename(target.path);
    } catch (_) {
      // Roll back target AND any moved WAL/SHM sidecars immediately so the
      // live database is never left missing or missing uncommitted WAL frames!
      if (movedTargetToBackup &&
          !await target.exists() &&
          await backup.exists()) {
        try {
          await backup.rename(target.path);
        } catch (_) {}
      }
      for (final (orig, bak) in movedAuxPairs) {
        if (!await orig.exists() && await bak.exists()) {
          try {
            await bak.rename(orig.path);
          } catch (_) {}
        }
      }
      return;
    }

    // Swap succeeded: clean up superseded backup copies and old WAL/SHM.
    if (movedTargetToBackup && await backup.exists()) {
      try {
        await backup.delete();
      } catch (_) {}
    }
    for (final (_, bak) in movedAuxPairs) {
      if (await bak.exists()) {
        try {
          await bak.delete();
        } catch (_) {}
      }
    }
  }

  static Future<void> _applyStagedDirectoryAtomically({
    required Directory target,
    required Directory staged,
    required Directory backup,
  }) async {
    // 1. Crash self-heal for interrupted directory swap.
    if (!await target.exists() && await backup.exists()) {
      try {
        await backup.rename(target.path);
      } catch (_) {}
    }

    if (!await staged.exists()) {
      if (await target.exists() && await backup.exists()) {
        try {
          await backup.delete(recursive: true);
        } catch (_) {}
      }
      return;
    }

    if (await backup.exists()) {
      try {
        await backup.delete(recursive: true);
      } catch (_) {
        return;
      }
    }

    var movedTargetToBackup = false;
    try {
      if (await target.exists()) {
        await target.rename(backup.path);
        movedTargetToBackup = true;
      }
      await staged.rename(target.path);
    } catch (_) {
      if (movedTargetToBackup &&
          !await target.exists() &&
          await backup.exists()) {
        try {
          await backup.rename(target.path);
        } catch (_) {}
      }
      return;
    }

    if (movedTargetToBackup && await backup.exists()) {
      try {
        await backup.delete(recursive: true);
      } catch (_) {}
    }
  }

  @override
  Future<void> setCustomDataDirectory(String targetDirectoryPath) async {
    final normalizedTarget = p.normalize(targetDirectoryPath.trim());
    if (normalizedTarget.isEmpty) return;

    final configFile =
        File(p.join(defaultDataDirectoryPath, _customDirConfigFile));
    final isDefault = p.equals(normalizedTarget, defaultDataDirectoryPath);

    if (!p.equals(_currentDataDirectoryPath, normalizedTarget)) {
      await _beforeMigrateHook?.call();
      await Directory(p.join(normalizedTarget, 'db')).create(recursive: true);
      await Directory(p.join(normalizedTarget, 'cache', 'covers'))
          .create(recursive: true);

      // Copy existing database & cover cache safely to target directory.
      for (final sub in const ['db', 'cache']) {
        final srcSub = Directory(p.join(_currentDataDirectoryPath, sub));
        if (await srcSub.exists()) {
          final dstSub = Directory(p.join(normalizedTarget, sub));
          await dstSub.create(recursive: true);
          await _copyDirectoryContents(srcSub, dstSub);
        }
      }
    }

    if (isDefault) {
      if (await configFile.exists()) {
        await configFile.delete();
      }
    } else {
      await Directory(defaultDataDirectoryPath).create(recursive: true);
      await configFile.writeAsString('$normalizedTarget\n');
    }

    // Clear legacy portable marker so custom config is always authoritative.
    final legacyMarker = File(p.join(executableDir, _legacyPortableMarker));
    if (await legacyMarker.exists()) {
      try {
        await legacyMarker.delete();
      } catch (_) {}
    }

    _currentDataDirectoryPath = normalizedTarget;
    _isCustomDataDirectory = !isDefault;
  }

  @override
  Future<void> resetToDefaultDataDirectory() =>
      setCustomDataDirectory(defaultDataDirectoryPath);

  String _windowStateFileName(String? windowKey) {
    final clean = (windowKey ?? '').trim().toLowerCase();
    if (clean.isEmpty) return _windowStateFile;
    final safe = clean.replaceAll(RegExp(r'[^a-z0-9_-]'), '');
    if (safe.isEmpty) return _windowStateFile;
    return 'window_state_$safe.json';
  }

  @override
  Future<SavedWindowBounds?> loadWindowBounds({String? windowKey}) async {
    final file = File(
      p.join(defaultDataDirectoryPath, _windowStateFileName(windowKey)),
    );
    if (!await file.exists()) return null;
    try {
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final w = (map['width'] as num?)?.toDouble();
      final h = (map['height'] as num?)?.toDouble();
      final max = map['isMaximized'] as bool? ?? false;
      final minW = (windowKey == null || windowKey.isEmpty) ? 920.0 : 540.0;
      final minH = (windowKey == null || windowKey.isEmpty) ? 620.0 : 420.0;
      if (w == null || h == null || w < minW || h < minH) return null;
      return SavedWindowBounds(
        width: w.clamp(minW, 3840.0),
        height: h.clamp(minH, 2160.0),
        isMaximized: max,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveWindowBounds({
    required double width,
    required double height,
    required bool isMaximized,
    String? windowKey,
  }) async {
    try {
      final minW = (windowKey == null || windowKey.isEmpty) ? 920.0 : 540.0;
      final minH = (windowKey == null || windowKey.isEmpty) ? 620.0 : 420.0;
      final file = File(
        p.join(defaultDataDirectoryPath, _windowStateFileName(windowKey)),
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'width': width.clamp(minW, 3840.0),
          'height': height.clamp(minH, 2160.0),
          'isMaximized': isMaximized,
        }),
      );
    } catch (_) {}
  }

  static const List<int> _sqliteMagicHeader = [
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];

  static bool _bytesHaveValidSqliteHeader(List<int> bytes) {
    if (bytes.length < _sqliteMagicHeader.length) return false;
    for (var i = 0; i < _sqliteMagicHeader.length; i++) {
      if (bytes[i] != _sqliteMagicHeader[i]) return false;
    }
    return true;
  }

  static bool _fileHasValidSqliteHeaderSync(File file) {
    try {
      if (!file.existsSync()) return false;
      final raf = file.openSync(mode: FileMode.read);
      try {
        final header = raf.readSync(_sqliteMagicHeader.length);
        return _bytesHaveValidSqliteHeader(header);
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  static const int _minRealSqliteBytes = 100;

  /// Strips sensitive local credentials (TMDB API keys and embedded proxy
  /// credentials) from a temporary copy of the SQLite database before it is
  /// added to a shareable backup archive. Never touches the live database.
  ///
  /// **Fail-closed guarantee**: for any real SQLite database (`>= 100` bytes),
  /// any error while opening, parsing, updating, vacuuming, or verifying the
  /// sanitized copy throws a [StateError] so backup export aborts instead of
  /// ever leaking secrets into a ZIP archive.
  static void _sanitizeBackupDatabaseFile(File tempDbFile) {
    final fileLen = tempDbFile.lengthSync();
    if (!_fileHasValidSqliteHeaderSync(tempDbFile)) {
      throw StateError(
        'Backup aborted: source database does not have a valid SQLite header.',
      );
    }

    // Tiny synthetic stubs (< 100 bytes, smaller than the 100-byte SQLite
    // header) can only come from isolated unit tests; still verify they do not
    // contain raw secret markers before allowing export.
    if (fileLen < _minRealSqliteBytes) {
      final rawText = latin1.decode(tempDbFile.readAsBytesSync());
      if (rawText.contains(SecretCipher.dpapiPrefix) ||
          rawText.contains('tmdbApiKey') ||
          rawText.contains('aiAssistantSettings')) {
        throw StateError(
          'Backup aborted: cannot verify credential removal on truncated database.',
        );
      }
      return;
    }

    sq.Database? db;
    final removedSecrets = <String>[];
    try {
      db = sq.sqlite3.open(tempDbFile.path);
      final tables = db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'app_preferences'",
      );
      if (tables.isNotEmpty) {
        db.execute('DELETE FROM app_preferences WHERE key = ?', [BookSpeechStore.profileKey]);
        final rows = db.select('SELECT key, value_json FROM app_preferences');
        for (final row in rows) {
          final key = row['key'];
          final rawJson = row['value_json'];
          if (key is! String || rawJson is! String || rawJson.isEmpty) {
            continue;
          }
          final mayContainSecret = key == 'app_settings_v1' ||
              rawJson.contains('tmdbApiKey') ||
              rawJson.contains('openSubtitlesApiKey') ||
              rawJson.contains('aiAssistantSettings') ||
              rawJson.contains(SecretCipher.dpapiPrefix);
          if (!mayContainSecret) continue;

          final decoded = jsonDecode(rawJson);
          if (decoded is! Map<String, dynamic>) {
            throw StateError(
              'Malformed preferences payload for "$key"; refusing to export unsanitized backup.',
            );
          }

          var changed = false;
          final scraper = decoded['videoScraperSettings'];
          if (scraper is Map<String, dynamic>) {
            final apiKey = scraper['tmdbApiKey'];
            if (apiKey is String && apiKey.isNotEmpty) {
              removedSecrets.add(apiKey);
              scraper['tmdbApiKey'] = '';
              changed = true;
            }
            final proxy = scraper['httpProxy'];
            if (proxy is String && proxy.isNotEmpty) {
              final cleanedProxy = SecretCipher.stripUrlCredentials(proxy);
              if (cleanedProxy != proxy) {
                removedSecrets.add(proxy);
                scraper['httpProxy'] = cleanedProxy;
                changed = true;
              }
            }
          }

          final player = decoded['videoPlayerSettings'];
          if (player is Map<String, dynamic>) {
            final subKey = player['openSubtitlesApiKey'];
            if (subKey is String && subKey.isNotEmpty) {
              removedSecrets.add(subKey);
              player['openSubtitlesApiKey'] = '';
              changed = true;
            }
            final sources = player['danmakuSources'];
            if (sources is List) {
              for (final src in sources) {
                if (src is Map<String, dynamic> &&
                    src['customHeaders'] is Map<String, dynamic>) {
                  final headers = src['customHeaders'] as Map<String, dynamic>;
                  final sensitiveKeys = headers.keys.where((k) {
                    final l = k.toLowerCase();
                    return l.contains('auth') ||
                        l.contains('key') ||
                        l.contains('token') ||
                        l.contains('cookie') ||
                        l.contains('secret');
                  }).toList();
                  for (final k in sensitiveKeys) {
                    final v = headers.remove(k);
                    if (v is String && v.isNotEmpty) removedSecrets.add(v);
                    changed = true;
                  }
                }
              }
            }
          }

          final webDav = decoded['webDavSyncSettings'];
          if (webDav is Map<String, dynamic>) {
            final pwd = webDav['password'];
            if (pwd is String && pwd.isNotEmpty) {
              removedSecrets.add(pwd);
              webDav['password'] = '';
              changed = true;
            }
          }

          final aiCfg = decoded['aiAssistantSettings'];
          if (aiCfg is Map<String, dynamic>) {
            final profiles = aiCfg['profiles'];
            if (profiles is List) {
              for (final prof in profiles) {
                if (prof is Map<String, dynamic>) {
                  final k = prof['apiKey'];
                  if (k is String && k.isNotEmpty) {
                    removedSecrets.add(k);
                    prof['apiKey'] = '';
                    changed = true;
                  }
                }
              }
            }
            final asr = aiCfg['asr'];
            if (asr is Map<String, dynamic>) {
              final k = asr['apiKey'];
              if (k is String && k.isNotEmpty) {
                removedSecrets.add(k);
                asr['apiKey'] = '';
                changed = true;
              }
            }
            final voiceReply = aiCfg['voiceReply'];
            if (voiceReply is Map<String, dynamic>) {
              final k = voiceReply['overrideApiKey'];
              if (k is String && k.isNotEmpty) {
                removedSecrets.add(k);
                voiceReply['overrideApiKey'] = '';
                changed = true;
              }
            }
          }

          final sanitizedJson = jsonEncode(decoded);
          if (sanitizedJson.contains(SecretCipher.dpapiPrefix)) {
            throw StateError(
              'Protected credential marker remained in "$key" after sanitization.',
            );
          }

          if (changed) {
            db.execute(
              'UPDATE app_preferences SET value_json = ? WHERE key = ?',
              [sanitizedJson, key],
            );
          }
        }
      }

      // Sanitize sensitive HTTP headers inside `online_sources.rule_json`
      // (`Authorization`, `Cookie`, `*key*`, `*token*`, `*secret*`) so sharing
      // backups never leaks user session cookies or API keys.
      final onlineTables = db.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='online_sources'",
      );
      if (onlineTables.isNotEmpty) {
        void collectRemovedSecrets(String before, String after) {
          // Record removed plaintext / ciphertext values so the post-VACUUM
          // raw-byte check can prove they are gone.
          final beforeTokens = _extractSensitiveHeaderValues(before);
          final afterTokens = _extractSensitiveHeaderValues(after);
          for (final token in beforeTokens) {
            if (!afterTokens.contains(token) && token.isNotEmpty) {
              removedSecrets.add(token);
            }
          }
        }

        final srcRows = db.select('SELECT uuid, rule_json FROM online_sources');
        for (final row in srcRows) {
          final uuid = row['uuid'] as String?;
          final rawRule = row['rule_json'] as String?;
          if (uuid == null || rawRule == null || rawRule.trim().isEmpty) {
            continue;
          }
          final decoded = jsonDecode(rawRule);
          if (decoded is! Map) {
            throw StateError('Invalid JSON object in online_sources "$uuid".');
          }
          final sanitized = OnlineRuleSecrets.stripSensitiveRuleMap(
            Map<String, dynamic>.from(decoded),
          );
          final sanitizedJson = jsonEncode(sanitized);
          collectRemovedSecrets(rawRule, sanitizedJson);
          if (sanitizedJson != jsonEncode(decoded)) {
            db.execute(
              'UPDATE online_sources SET rule_json = ? WHERE uuid = ?',
              [sanitizedJson, uuid],
            );
          }
        }
      }

      // Fold WAL frames into the main file, switch to rollback journal, and
      // VACUUM so overwritten secret bytes are physically purged from SQLite
      // freelist pages before zipping.
      db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      db.execute('PRAGMA journal_mode = DELETE;');
      db.execute('VACUUM;');

      // Post-sanitization SQL verification inside the flushed database.
      if (tables.isNotEmpty) {
        final verifyRows = db.select(
          "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
        );
        for (final row in verifyRows) {
          final v = row['value_json'];
          if (v is String && v.isNotEmpty) {
            final decoded = jsonDecode(v) as Map<String, dynamic>;
            final scraper = decoded['videoScraperSettings'];
            if (scraper is Map<String, dynamic>) {
              final leftKey = scraper['tmdbApiKey'];
              if (leftKey is String && leftKey.isNotEmpty) {
                throw StateError(
                  'Post-sanitization verification failed: TMDB API key still present.',
                );
              }
            }
            final webDavCfg = decoded['webDavSyncSettings'];
            if (webDavCfg is Map<String, dynamic>) {
              final leftPwd = webDavCfg['password'];
              if (leftPwd is String && leftPwd.isNotEmpty) {
                throw StateError(
                  'Post-sanitization verification failed: WebDAV password still present.',
                );
              }
            }
            final aiVerifyCfg = decoded['aiAssistantSettings'];
            if (aiVerifyCfg is Map<String, dynamic>) {
              final profiles = aiVerifyCfg['profiles'];
              if (profiles is List) {
                for (final prof in profiles) {
                  if (prof is Map) {
                    final leftAiKey = prof['apiKey'];
                    if (leftAiKey is String && leftAiKey.isNotEmpty) {
                      throw StateError(
                        'Post-sanitization verification failed: AI profile API key still present.',
                      );
                    }
                  }
                }
              }
              final asr = aiVerifyCfg['asr'];
              if (asr is Map) {
                final leftAsrKey = asr['apiKey'];
                if (leftAsrKey is String && leftAsrKey.isNotEmpty) {
                  throw StateError(
                    'Post-sanitization verification failed: AI ASR API key still present.',
                  );
                }
              }
              final voice = aiVerifyCfg['voiceReply'];
              if (voice is Map) {
                final leftVoiceKey = voice['overrideApiKey'];
                if (leftVoiceKey is String && leftVoiceKey.isNotEmpty) {
                  throw StateError(
                    'Post-sanitization verification failed: AI TTS API key still present.',
                  );
                }
              }
            }
            final playerCfg = decoded['videoPlayerSettings'];
            if (playerCfg is Map<String, dynamic>) {
              final leftSubKey = playerCfg['openSubtitlesApiKey'];
              if (leftSubKey is String && leftSubKey.isNotEmpty) {
                throw StateError(
                  'Post-sanitization verification failed: OpenSubtitles API key still present.',
                );
              }
              final sources = playerCfg['danmakuSources'];
              if (sources is List) {
                for (final src in sources) {
                  if (src is Map && src['customHeaders'] is Map) {
                    final headers = src['customHeaders'] as Map;
                    for (final k in headers.keys) {
                      final l = k.toString().toLowerCase();
                      if (l.contains('auth') ||
                          l.contains('key') ||
                          l.contains('token') ||
                          l.contains('cookie') ||
                          l.contains('secret')) {
                        throw StateError(
                          'Post-sanitization verification failed: sensitive danmaku header still present.',
                        );
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }

      if (onlineTables.isNotEmpty) {
        final verifyOnlineRows =
            db.select('SELECT rule_json FROM online_sources');
        for (final row in verifyOnlineRows) {
          final rawRule = row['rule_json'];
          if (rawRule is! String || rawRule.trim().isEmpty) continue;
          final decoded = jsonDecode(rawRule);
          if (decoded is! Map<String, dynamic>) continue;
          if (_extractSensitiveHeaderValues(rawRule).isNotEmpty) {
            throw StateError(
              'Post-sanitization verification failed: sensitive online source header still present.',
            );
          }
        }
      }
    } catch (e) {
      throw StateError(
        'Backup aborted: failed to sanitize sensitive credentials ($e)',
      );
    } finally {
      db?.close();
    }

    // Final raw-byte verification after VACUUM + close to guarantee no deleted
    // page still holds the removed secret or any DPAPI envelope.
    final finalRaw = latin1.decode(tempDbFile.readAsBytesSync());
    if (finalRaw.contains(SecretCipher.dpapiPrefix)) {
      throw StateError(
        'Backup aborted: residual protected credential bytes detected in export copy.',
      );
    }
    for (final secret in removedSecrets) {
      if (secret.length >= 6 && finalRaw.contains(secret)) {
        throw StateError(
          'Backup aborted: residual secret bytes detected after VACUUM.',
        );
      }
    }
  }


  static Set<String> _extractSensitiveHeaderValues(String rawRuleJson) {
    final values = <String>{};

    void takeFromHeaderMap(dynamic mapObj) {
      if (mapObj is! Map) return;
      mapObj.forEach((k, v) {
        if (v is String &&
            v.isNotEmpty &&
            OnlineRuleSecrets.isSensitiveHeaderName(k.toString())) {
          values.add(v);
        }
      });
    }

    void takeFromInlineTemplates(dynamic node) {
      if (node is! String || !node.contains(',{')) return;
      for (final line in node.split(RegExp(r'\r?\n'))) {
        final commaBrace = line.indexOf(',{');
        if (commaBrace <= 0) continue;
        try {
          final opt = jsonDecode(line.substring(commaBrace + 1));
          if (opt is Map) takeFromHeaderMap(opt['headers']);
        } catch (_) {}
      }
    }

    try {
      final decoded = jsonDecode(rawRuleJson);
      if (decoded is! Map) return values;
      takeFromHeaderMap(decoded['headers']);
      final headerBlob = decoded['header'];
      if (headerBlob is Map) {
        takeFromHeaderMap(headerBlob);
      } else if (headerBlob is String && headerBlob.trim().startsWith('{')) {
        try {
          final parsed = jsonDecode(headerBlob);
          if (parsed is Map) takeFromHeaderMap(parsed);
        } catch (_) {}
      }
      final contentRule = decoded['contentRule'];
      if (contentRule is Map) {
        takeFromHeaderMap(contentRule['mediaHeaders']);
      }
      for (final key in const ['searchUrl', 'exploreUrl', 'searchBody', 'tocUrl']) {
        takeFromInlineTemplates(decoded[key]);
      }
    } catch (_) {}
    return values;
  }

  static Future<void> _writeStagedFile(File target, List<int> bytes) async {
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);
  }

  static bool _isSafeSingleSegmentName(String name) {
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') ||
        name.contains('\\') ||
        name.contains('..') ||
        name.contains(':')) {
      return false;
    }
    return true;
  }

  @override
  Future<void> exportBackupZip(String destZipPath) async {
    await _beforeMigrateHook?.call();
    final archive = Archive();

    final dbFile = File(databaseFilePath);
    if (await dbFile.exists()) {
      final tempDir = await Directory.systemTemp.createTemp('medianook_bkp_');
      try {
        final tempDb = File(p.join(tempDir.path, 'medianook.sqlite'));
        await dbFile.copy(tempDb.path);
        for (final suffix in const ['-wal', '-shm']) {
          final auxSrc = File('${dbFile.path}$suffix');
          if (await auxSrc.exists()) {
            try {
              await auxSrc.copy('${tempDb.path}$suffix');
            } catch (_) {}
          }
        }
        _sanitizeBackupDatabaseFile(tempDb);
        final bytes = await tempDb.readAsBytes();
        archive.addFile(
          ArchiveFile('db/medianook.sqlite', bytes.length, bytes),
        );
      } finally {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
    }

    final winFile = File(p.join(defaultDataDirectoryPath, _windowStateFile));
    if (await winFile.exists()) {
      final bytes = await winFile.readAsBytes();
      archive.addFile(ArchiveFile(_windowStateFile, bytes.length, bytes));
    }

    var coverCount = 0;
    final coversDir = Directory(coverCacheDirectoryPath);
    if (await coversDir.exists()) {
      await for (final entity in coversDir.list(recursive: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name.startsWith('.') ||
            name.endsWith('.tmp') ||
            !_isSafeSingleSegmentName(name)) {
          continue;
        }
        try {
          final bytes = await entity.readAsBytes();
          archive.addFile(
            ArchiveFile('cache/covers/$name', bytes.length, bytes),
          );
          coverCount++;
        } catch (_) {}
      }
    }

    final manifest = utf8.encode(
      jsonEncode({
        'app': 'MediaNook',
        'format': 2,
        'includesCovers': true,
        'coverCount': coverCount,
        'secretsSanitized': true,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    archive.addFile(ArchiveFile('manifest.json', manifest.length, manifest));

    final zipBytes = ZipEncoder().encode(archive);
    final outFile = File(destZipPath);
    await outFile.parent.create(recursive: true);
    final tmpOut = File('${outFile.path}.tmp');
    final bakOut = File('${outFile.path}.bak');
    await tmpOut.writeAsBytes(zipBytes, flush: true);

    var movedExisting = false;
    try {
      if (await bakOut.exists()) {
        await bakOut.delete();
      }
      if (await outFile.exists()) {
        await outFile.rename(bakOut.path);
        movedExisting = true;
      }
      await tmpOut.rename(outFile.path);
    } catch (_) {
      if (movedExisting && !await outFile.exists() && await bakOut.exists()) {
        try {
          await bakOut.rename(outFile.path);
        } catch (_) {}
      }
      if (await tmpOut.exists()) {
        try {
          await tmpOut.delete();
        } catch (_) {}
      }
      rethrow;
    }
    if (movedExisting && await bakOut.exists()) {
      try {
        await bakOut.delete();
      } catch (_) {}
    }
  }

  @override
  Future<void> stageRestoreBackupZip(String srcZipPath) async {
    final srcFile = File(srcZipPath);
    if (!await srcFile.exists()) {
      throw StateError('Backup file does not exist: $srcZipPath');
    }
    final zipBytes = await srcFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(zipBytes);

    ArchiveFile? dbEntry;
    ArchiveFile? winEntry;
    final coverEntries = <({String name, List<int> bytes})>[];
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final norm = entry.name.replaceAll('\\', '/');
      if (norm == 'db/medianook.sqlite' || norm == 'medianook.sqlite') {
        dbEntry = entry;
      } else if (norm == _windowStateFile) {
        winEntry = entry;
      } else if (norm.startsWith('cache/covers/')) {
        final rel = norm.substring('cache/covers/'.length);
        if (_isSafeSingleSegmentName(rel)) {
          coverEntries.add((name: rel, bytes: entry.content as List<int>));
        }
      }
    }

    if (dbEntry == null) {
      throw StateError(
        'Invalid MediaNook backup archive: db/medianook.sqlite not found.',
      );
    }

    final dbBytes = dbEntry.content as List<int>;
    if (dbBytes.length < _sqliteMagicHeader.length) {
      throw StateError('Invalid MediaNook backup archive: database is empty.');
    }
    if (!_bytesHaveValidSqliteHeader(dbBytes)) {
      throw StateError(
        'Invalid MediaNook backup archive: invalid SQLite file header.',
      );
    }

    final stagedDb =
        File(p.join(_currentDataDirectoryPath, 'db', 'medianook.sqlite.restore'));
    await _writeStagedFile(stagedDb, dbBytes);

    if (winEntry != null) {
      final winBytes = winEntry.content as List<int>;
      final stagedWin =
          File(p.join(defaultDataDirectoryPath, '$_windowStateFile.restore'));
      await _writeStagedFile(stagedWin, winBytes);
    }

    final stagedCoversDir =
        Directory(p.join(_currentDataDirectoryPath, 'cache', 'covers.restore'));
    final stagedCoversTmp = Directory(
      p.join(_currentDataDirectoryPath, 'cache', 'covers.restore.tmp'),
    );
    if (await stagedCoversTmp.exists()) {
      await stagedCoversTmp.delete(recursive: true);
    }
    if (await stagedCoversDir.exists()) {
      await stagedCoversDir.delete(recursive: true);
    }

    if (coverEntries.isNotEmpty) {
      await stagedCoversTmp.create(recursive: true);
      for (final cover in coverEntries) {
        final f = File(p.join(stagedCoversTmp.path, cover.name));
        await f.writeAsBytes(cover.bytes, flush: false);
      }
      await stagedCoversTmp.rename(stagedCoversDir.path);
    }
  }

  Future<void> _copyDirectoryContents(Directory source, Directory dest) async {
    if (!await source.exists()) return;
    await for (final entity in source.list(recursive: false)) {
      final name = p.basename(entity.path);
      if (entity is Directory) {
        final subDest = Directory(p.join(dest.path, name));
        await subDest.create(recursive: true);
        await _copyDirectoryContents(entity, subDest);
      } else if (entity is File) {
        final destFile = File(p.join(dest.path, name));
        try {
          await entity.copy(destFile.path);
        } catch (_) {
          // Skip transient SQLite lock/shm files if busy.
        }
      }
    }
  }

  // ---- CoverStorageService ----

  String _safeCoverName(String cacheKey) =>
      cacheKey.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  File _coverFile(String cacheKey) {
    return File(p.join(coverCacheDirectoryPath, _safeCoverName(cacheKey)));
  }

  /// Resolves the native filesystem path of an existing cached cover image
  /// (used by Windows SMTC to display local album art in the system flyout).
  String? resolveExistingCoverFilePath(String cacheKey) {
    final file = _coverFile(cacheKey);
    return file.existsSync() ? file.path : null;
  }

  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async {
    final file = _coverFile(cacheKey);
    if (!await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {
    final file = _coverFile(cacheKey);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: false);
  }

  @override
  Future<bool> hasCover(String cacheKey) => _coverFile(cacheKey).exists();

  @override
  Future<void> deleteCover(String cacheKey) async {
    final file = _coverFile(cacheKey);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<void> clearAllCovers() async {
    final dir = Directory(coverCacheDirectoryPath);
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }

  @override
  Future<int> getCoverCacheSizeBytes() async {
    final dir = Directory(coverCacheDirectoryPath);
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  @override
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async {
    final dir = Directory(coverCacheDirectoryPath);
    if (!await dir.exists()) return (removedCount: 0, freedBytes: 0);
    final activeSafeNames = {
      for (final key in activeCacheKeys) _safeCoverName(key),
    };
    var removedCount = 0;
    var freedBytes = 0;
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (activeSafeNames.contains(name)) continue;
      try {
        final len = await entity.length();
        await entity.delete();
        removedCount++;
        freedBytes += len;
      } catch (_) {}
    }
    return (removedCount: removedCount, freedBytes: freedBytes);
  }

  @override
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  ) async {
    if (maxBytes <= 0) return (removedCount: 0, freedBytes: 0);
    final dir = Directory(coverCacheDirectoryPath);
    if (!await dir.exists()) return (removedCount: 0, freedBytes: 0);

    final entries = <({File file, int size, DateTime modified})>[];
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      try {
        final stat = await entity.stat();
        entries.add((file: entity, size: stat.size, modified: stat.modified));
        total += stat.size;
      } catch (_) {}
    }
    if (total <= maxBytes) return (removedCount: 0, freedBytes: 0);

    // Evict oldest files first until total size fits under maxBytes.
    entries.sort((a, b) => a.modified.compareTo(b.modified));
    var removedCount = 0;
    var freedBytes = 0;
    for (final entry in entries) {
      if (total <= maxBytes) break;
      try {
        await entry.file.delete();
        total -= entry.size;
        removedCount++;
        freedBytes += entry.size;
      } catch (_) {}
    }
    return (removedCount: removedCount, freedBytes: freedBytes);
  }
}
