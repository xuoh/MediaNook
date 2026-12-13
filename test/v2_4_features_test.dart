import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_source_watcher.dart';
import 'package:media_nook/data/datasources/remote/video_scraper_client.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/video_scrape_result.dart';
import 'package:media_nook/presentation/windows/widgets/reader_selection_toolbar.dart';
import 'package:media_nook/presentation/windows/widgets/reader_workbench_shell.dart';

Uint8List _fakeSqliteBytes(String tag) {
  final header = <int>[
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];
  return Uint8List.fromList([...header, ...utf8.encode(tag)]);
}

void main() {
  group('1. Selection-Anchored Floating Toolbar & Right-Click Suppression', () {
    test('positions toolbar centered directly above selection bounds', () {
      final offset = computeSelectionToolbarOffset(
        viewportSize: const Size(1200, 800),
        barSize: const Size(300, 40),
        selectionBounds: const Rect.fromLTWH(400, 320, 200, 24),
      );
      expect(offset.dx, closeTo(350, 0.1));
      expect(offset.dy, closeTo(270, 0.1));
    });

    test('flips toolbar below selection when too close to top edge', () {
      final offset = computeSelectionToolbarOffset(
        viewportSize: const Size(1200, 800),
        barSize: const Size(300, 40),
        selectionBounds: const Rect.fromLTWH(400, 20, 200, 24),
      );
      expect(offset.dx, closeTo(350, 0.1));
      expect(offset.dy, closeTo(54, 0.1));
    });

    test('uses fallback pointer anchor for tall viewport-spanning selection', () {
      final offset = computeSelectionToolbarOffset(
        viewportSize: const Size(1000, 600),
        barSize: const Size(260, 40),
        selectionBounds: const Rect.fromLTWH(200, 15, 500, 565),
        fallbackAnchor: const Offset(480, 420),
      );
      expect(offset.dx, closeTo(350, 0.1));
      expect(offset.dy, closeTo(370, 0.1));
    });

    test('clamps toolbar cleanly within viewport edges', () {
      final leftClamped = computeSelectionToolbarOffset(
        viewportSize: const Size(800, 600),
        barSize: const Size(300, 40),
        selectionBounds: const Rect.fromLTWH(10, 200, 40, 20),
      );
      expect(leftClamped.dx, 12.0);

      final rightClamped = computeSelectionToolbarOffset(
        viewportSize: const Size(800, 600),
        barSize: const Size(300, 40),
        selectionBounds: const Rect.fromLTWH(760, 200, 30, 20),
      );
      expect(rightClamped.dx, 488.0);
    });

    testWidgets(
      'AnchoredSelectionToolbar places single bar near selection and right-click pops no duplicate menu',
      (tester) async {
        final palette =
            ReaderWorkbenchPalette.forPreset(ReaderThemePreset.light);

        await tester.pumpWidget(
          FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SizedBox(
              width: 900,
              height: 600,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: SelectionArea(
                      contextMenuBuilder: (_, _) => const SizedBox.shrink(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onSecondaryTapDown: (_) {},
                        onSecondaryTapUp: (_) {},
                        onSecondaryTap: () {},
                        child: const Center(
                          child: Text('Sample reader prose line for selection'),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: AnchoredSelectionToolbar(
                      selectionBounds: const Rect.fromLTWH(300, 300, 200, 24),
                      child: ReaderSelectionActionBar(
                        palette: palette,
                        onCopy: () {},
                        onToggleHighlight: () {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final barFinder = find.byType(ReaderSelectionActionBar);
        expect(barFinder, findsOneWidget);
        final barRect = tester.getRect(barFinder);
        // Anchored directly above y=300 (NOT fixed near top y=14).
        expect(barRect.bottom, lessThanOrEqualTo(300));
        expect(barRect.top, greaterThan(200));

        // Secondary mouse click must NOT spawn any duplicate action bar.
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.addPointer(location: const Offset(400, 310));
        await gesture.down(const Offset(400, 310));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.byType(ReaderSelectionActionBar), findsOneWidget);
      },
    );
  });

  group('2. SecretCipher DPAPI Encryption & Settings At-Rest Protection', () {
    test('protects and unprotects secret keys cleanly via Windows DPAPI', () {
      const secret = 'tmdb_demo_secret_token_abc1234567890';
      final protected = SecretCipher.protect(secret);
      if (Platform.isWindows) {
        expect(SecretCipher.isProtected(protected), isTrue);
        expect(protected, isNot(contains(secret)));
      }
      expect(SecretCipher.unprotect(protected), secret);
      // Idempotent protection on already-protected strings.
      expect(SecretCipher.protect(protected), protected);
      // Legacy plaintext passes through unprotect untouched.
      expect(SecretCipher.unprotect('legacy_plain_key_001'), 'legacy_plain_key_001');
      // Corrupted DPAPI blob safely yields empty string.
      expect(SecretCipher.unprotect('dpapi:!!!not-valid-base64!!!'), isEmpty);
      expect(SecretCipher.unprotect(''), isEmpty);
    });

    test('stripUrlCredentials removes user:pass while preserving host and port', () {
      expect(
        SecretCipher.stripUrlCredentials('http://alice:s3cr3t@127.0.0.1:7890'),
        'http://127.0.0.1:7890',
      );
      expect(
        SecretCipher.stripUrlCredentials('http://127.0.0.1:7890'),
        'http://127.0.0.1:7890',
      );
    });

    test('DriftSettingsRepository encrypts TMDB key at rest and auto-migrates legacy plaintext', () async {
      final db = AppDatabase.inMemory();
      addTearDown(() async => db.close());
      final repo = DriftSettingsRepository(db);

      const rawKey = 'demo_api_key_9876543210abcdef123456';
      await repo.saveSettings(
        const AppSettings(
          videoScraperSettings: VideoScraperSettings(tmdbApiKey: rawKey),
        ),
      );

      final rawRow = await (db.select(db.appPreferencesTable)
            ..where((t) => t.key.equals('app_settings_v1')))
          .getSingle();
      if (Platform.isWindows) {
        expect(rawRow.valueJson, isNot(contains(rawKey)));
        expect(rawRow.valueJson, contains('dpapi:'));
      }

      final reloaded = await repo.loadSettings();
      expect(reloaded.videoScraperSettings.tmdbApiKey, rawKey);

      // Simulate a legacy plaintext row from an older MediaNook version.
      const legacyKey = 'legacy_plaintext_tmdb_key_77777777';
      await db.into(db.appPreferencesTable).insertOnConflictUpdate(
            AppPreferencesTableCompanion.insert(
              key: 'app_settings_v1',
              valueJson: jsonEncode({
                'videoScraperSettings': {'tmdbApiKey': legacyKey},
              }),
              updatedAt: 1,
            ),
          );

      final migrated = await repo.loadSettings();
      expect(migrated.videoScraperSettings.tmdbApiKey, legacyKey);

      if (Platform.isWindows) {
        final afterMigrate = await (db.select(db.appPreferencesTable)
              ..where((t) => t.key.equals('app_settings_v1')))
            .getSingle();
        expect(afterMigrate.valueJson, isNot(contains(legacyKey)));
        expect(afterMigrate.valueJson, contains('dpapi:'));
      }
    });
  });

  group('3. Hardened Atomic Backup, Cover Packaging & Secret Sanitization', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v24_backup_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('exports covers, strips secrets from backup DB without altering live DB, and restores both DB and covers', () async {
      final exeDir = p.join(tempRoot.path, 'app');
      final dataDir = p.join(tempRoot.path, 'data');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );

      final db = AppDatabase(
        NativeDatabase(File(resolver.databaseFilePath)),
      );
      resolver.attachBeforeMigrateHook(db.checkpointWal);
      final settingsRepo = DriftSettingsRepository(db);

      const secretKey = 'demo_super_secret_tmdb_key_12345678';
      await settingsRepo.saveSettings(
        const AppSettings(
          themePreference: AppThemePreference.dark,
          videoScraperSettings: VideoScraperSettings(
            tmdbApiKey: secretKey,
            httpProxy: 'http://user1:pass1@127.0.0.1:7890',
          ),
        ),
      );

      // Write two cover files to cache/covers/.
      final coverA = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
      final coverB = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 5, 6, 7, 8]);
      await resolver.writeCoverBytes('cover_alpha.jpg', coverA);
      await resolver.writeCoverBytes('cover_beta.png', coverB);

      final backupZipPath = p.join(tempRoot.path, 'backup_v2.zip');
      await resolver.exportBackupZip(backupZipPath);

      // Verify live DB still has the intact TMDB key!
      final liveAfterExport = await settingsRepo.loadSettings();
      expect(liveAfterExport.videoScraperSettings.tmdbApiKey, secretKey);

      // Inspect backup ZIP contents directly.
      final archive = ZipDecoder().decodeBytes(
        await File(backupZipPath).readAsBytes(),
      );
      final names = archive.map((e) => e.name).toSet();
      expect(names, contains('db/medianook.sqlite'));
      expect(names, contains('manifest.json'));
      expect(names, contains('cache/covers/cover_alpha.jpg'));
      expect(names, contains('cache/covers/cover_beta.png'));

      final manifestEntry = archive.firstWhere((e) => e.name == 'manifest.json');
      final manifest =
          jsonDecode(utf8.decode(manifestEntry.content as List<int>))
              as Map<String, dynamic>;
      expect(manifest['format'], 2);
      expect(manifest['includesCovers'], isTrue);
      expect(manifest['coverCount'], 2);
      expect(manifest['secretsSanitized'], isTrue);

      // Verify exported SQLite DB has empty tmdbApiKey & stripped proxy creds.
      final exportedDbFile = File(p.join(tempRoot.path, 'inspect.sqlite'));
      final dbEntry =
          archive.firstWhere((e) => e.name == 'db/medianook.sqlite');
      await exportedDbFile.writeAsBytes(dbEntry.content as List<int>);
      final inspected = sq.sqlite3.open(exportedDbFile.path);
      try {
        final rows = inspected.select(
          "SELECT value_json FROM app_preferences WHERE key = 'app_settings_v1'",
        );
        expect(rows, isNotEmpty);
        final json =
            jsonDecode(rows.first['value_json'] as String) as Map<String, dynamic>;
        final scraper = json['videoScraperSettings'] as Map<String, dynamic>;
        expect(scraper['tmdbApiKey'], isEmpty);
        expect(scraper['httpProxy'], 'http://127.0.0.1:7890');
        expect(json['themePreference'], 'dark');
      } finally {
        inspected.close();
      }

      // Now mutate live state (wipe covers + switch theme to light), close DB,
      // stage restore, and simulate restart.
      await settingsRepo.saveSettings(
        const AppSettings(themePreference: AppThemePreference.light),
      );
      await resolver.clearAllCovers();
      expect(await resolver.hasCover('cover_alpha.jpg'), isFalse);
      await db.close();

      await resolver.stageRestoreBackupZip(backupZipPath);

      final restarted = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      expect(await restarted.readCoverBytes('cover_alpha.jpg'), equals(coverA));
      expect(await restarted.readCoverBytes('cover_beta.png'), equals(coverB));
      // No leftover .bak or .restore files remain after clean swap.
      expect(
        await File(p.join(dataDir, 'db', 'medianook.sqlite.bak')).exists(),
        isFalse,
      );
      expect(
        await Directory(p.join(dataDir, 'cache', 'covers.bak')).exists(),
        isFalse,
      );

      final restoredDb = AppDatabase(
        NativeDatabase(File(restarted.databaseFilePath)),
      );
      addTearDown(() async => restoredDb.close());
      final restoredSettings =
          await DriftSettingsRepository(restoredDb).loadSettings();
      expect(restoredSettings.themePreference, AppThemePreference.dark);
      expect(restoredSettings.videoScraperSettings.tmdbApiKey, isEmpty);
    });

    test('self-heals live database from .bak if a previous swap crashed mid-way', () async {
      final exeDir = p.join(tempRoot.path, 'app_heal');
      final dataDir = p.join(tempRoot.path, 'data_heal');
      await Directory(exeDir).create(recursive: true);
      await Directory(p.join(dataDir, 'db')).create(recursive: true);

      final originalBytes = _fakeSqliteBytes('LIVE_DB_SAFE');
      // Simulate crash right after moving medianook.sqlite -> .bak, with no
      // live file and no .restore file left.
      await File(p.join(dataDir, 'db', 'medianook.sqlite.bak'))
          .writeAsBytes(originalBytes);

      final recovered = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      expect(
        await File(recovered.databaseFilePath).readAsBytes(),
        equals(originalBytes),
      );
      expect(
        await File(p.join(dataDir, 'db', 'medianook.sqlite.bak')).exists(),
        isFalse,
      );
    });

    test('rejects corrupt staged .restore file and preserves live database untouched', () async {
      final exeDir = p.join(tempRoot.path, 'app_corrupt');
      final dataDir = p.join(tempRoot.path, 'data_corrupt');
      await Directory(exeDir).create(recursive: true);
      await Directory(p.join(dataDir, 'db')).create(recursive: true);

      final liveBytes = _fakeSqliteBytes('LIVE_GOOD_DB');
      await File(p.join(dataDir, 'db', 'medianook.sqlite'))
          .writeAsBytes(liveBytes);
      await File(p.join(dataDir, 'db', 'medianook.sqlite.restore'))
          .writeAsString('CORRUPT_TRUNCATED_GARBAGE');

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      expect(
        await File(resolver.databaseFilePath).readAsBytes(),
        equals(liveBytes),
      );
      expect(
        await File(p.join(dataDir, 'db', 'medianook.sqlite.restore')).exists(),
        isFalse,
      );
    });

    test('blocks path traversal cover entries in untrusted backup ZIPs', () async {
      final exeDir = p.join(tempRoot.path, 'app_trav');
      final dataDir = p.join(tempRoot.path, 'data_trav');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );

      final maliciousArchive = Archive()
        ..addFile(
          ArchiveFile(
            'db/medianook.sqlite',
            _fakeSqliteBytes('SAFE').length,
            _fakeSqliteBytes('SAFE'),
          ),
        )
        ..addFile(ArchiveFile('cache/covers/../../escaped.txt', 4, [1, 2, 3, 4]))
        ..addFile(ArchiveFile('cache/covers/legit.jpg', 3, [9, 8, 7]));

      final zipPath = p.join(tempRoot.path, 'traversal.zip');
      await File(zipPath).writeAsBytes(ZipEncoder().encode(maliciousArchive));

      await resolver.stageRestoreBackupZip(zipPath);
      final restarted = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );

      expect(await restarted.readCoverBytes('legit.jpg'), equals([9, 8, 7]));
      expect(await File(p.join(dataDir, 'escaped.txt')).exists(), isFalse);
    });
  });

  group('4. Safe Non-Overwrite NFO & Poster Sidecar Export', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mn_v24_nfo_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    const sampleMeta = VideoScrapeCandidate(
      provider: 'tmdb',
      providerId: '999',
      mediaKind: 'movie',
      title: 'SampleFilm',
      originalTitle: 'SampleFilm Original',
      year: 2024,
      rating: 8.5,
      summary: 'Generated overview text.',
    );

    test('skips pre-existing .nfo and poster files for single videos while writing missing fanart', () async {
      final videoFile = File(p.join(tempDir.path, 'SampleFilm.mkv'));
      await videoFile.writeAsBytes(const [0, 1, 2, 3]);

      final existingNfo = File(p.join(tempDir.path, 'SampleFilm.nfo'));
      const userNfoContent = '<movie><title>My Hand-Crafted NFO</title></movie>';
      await existingNfo.writeAsString(userNfoContent);

      final existingPoster =
          File(p.join(tempDir.path, 'SampleFilm-poster.jpg'));
      final userPosterBytes = Uint8List.fromList([11, 22, 33, 44]);
      await existingPoster.writeAsBytes(userPosterBytes);

      final client = DualSourceVideoScraperClient();
      await client.exportNfoAndPoster(
        sourceRootPath: tempDir.path,
        relativePath: 'SampleFilm.mkv',
        isCollection: false,
        metadata: sampleMeta,
        posterBytes: Uint8List.fromList([99, 98, 97]),
        backdropBytes: Uint8List.fromList([55, 66, 77]),
      );

      expect(await existingNfo.readAsString(), userNfoContent);
      expect(await existingPoster.readAsBytes(), equals(userPosterBytes));
      final createdFanart = File(p.join(tempDir.path, 'SampleFilm-fanart.jpg'));
      expect(await createdFanart.exists(), isTrue);
      expect(await createdFanart.readAsBytes(), equals([55, 66, 77]));
    });

    test('skips pre-existing tvshow.nfo for series folders while writing missing artwork', () async {
      final seriesDir = Directory(p.join(tempDir.path, 'SeriesAlpha'));
      await seriesDir.create(recursive: true);
      final existingTvNfo = File(p.join(seriesDir.path, 'tvshow.nfo'));
      const customTvNfo = '<tvshow><title>Custom Series NFO</title></tvshow>';
      await existingTvNfo.writeAsString(customTvNfo);

      final client = DualSourceVideoScraperClient();
      await client.exportNfoAndPoster(
        sourceRootPath: tempDir.path,
        relativePath: 'SeriesAlpha',
        isCollection: true,
        metadata: sampleMeta,
        posterBytes: Uint8List.fromList([1, 2, 3]),
        backdropBytes: Uint8List.fromList([4, 5, 6]),
      );

      expect(await existingTvNfo.readAsString(), customTvNfo);
      expect(
        await File(p.join(seriesDir.path, 'poster.jpg')).readAsBytes(),
        equals([1, 2, 3]),
      );
      expect(
        await File(p.join(seriesDir.path, 'fanart.jpg')).readAsBytes(),
        equals([4, 5, 6]),
      );
    });
  });

  group('5. Auto-Reconnecting Directory Watcher for Offline/Reconnected Drives', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v24_watch_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('auto-attaches and emits change event when an initially offline source folder mounts', () async {
      final mountPath = p.join(tempRoot.path, 'cloud_drive');
      final watcher = LocalMediaSourceWatcher(
        debounceDuration: const Duration(milliseconds: 40),
        healthCheckInterval: const Duration(hours: 1),
      );
      addTearDown(watcher.dispose);

      final events = <String>[];
      final sub = watcher.changes.listen((e) => events.add(e.sourceUuid));
      addTearDown(sub.cancel);

      watcher.syncWatchedSources({'src-cloud': mountPath});
      expect(watcher.activeSourceUuids, isEmpty);
      expect(watcher.offlineSourceUuids, contains('src-cloud'));

      // Simulate cloud drive coming online.
      await Directory(mountPath).create(recursive: true);
      await watcher.checkHealthNow();

      expect(watcher.activeSourceUuids, contains('src-cloud'));
      expect(watcher.offlineSourceUuids, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(events, contains('src-cloud'));
    });

    test('detects silent disconnect and stream error, then auto-reconnects when drive returns', () async {
      var online = true;
      var attachCount = 0;
      StreamController<FileSystemEvent>? currentStream;

      final watcher = LocalMediaSourceWatcher(
        debounceDuration: const Duration(milliseconds: 30),
        healthCheckInterval: const Duration(hours: 1),
        checkDirectoryExists: (_) async => online,
        checkDirectoryExistsSync: (_) => online,
        watchDirectory: (_) {
          attachCount++;
          currentStream = StreamController<FileSystemEvent>.broadcast();
          return currentStream!.stream;
        },
      );
      addTearDown(() async {
        await watcher.dispose();
        await currentStream?.close();
      });

      final events = <String>[];
      final sub = watcher.changes.listen((e) => events.add(e.sourceUuid));
      addTearDown(sub.cancel);

      watcher.syncWatchedSources({'src-usb': r'Z:\RemovableMedia'});
      expect(attachCount, 1);
      expect(watcher.activeSourceUuids, contains('src-usb'));

      // Case A: Silent drive disconnect (no OS stream error fired).
      online = false;
      await watcher.checkHealthNow();
      expect(watcher.activeSourceUuids, isEmpty);
      expect(watcher.offlineSourceUuids, contains('src-usb'));

      // Drive reconnects.
      final firstReconnect = watcher.changes.first;
      online = true;
      await watcher.checkHealthNow();
      expect(attachCount, 2);
      expect(watcher.activeSourceUuids, contains('src-usb'));
      expect(watcher.offlineSourceUuids, isEmpty);

      await firstReconnect.timeout(const Duration(seconds: 5));
      expect(events.length, 1);
      expect(events.first, 'src-usb');

      // Case B: OS stream emits an error (e.g. handle invalidated on unplug).
      currentStream!.addError(const FileSystemException('Drive disconnected'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(watcher.activeSourceUuids, isEmpty);
      expect(watcher.offlineSourceUuids, contains('src-usb'));

      // Health check re-attaches once reachable again.
      final secondReconnect = watcher.changes.first;
      await watcher.checkHealthNow();
      expect(attachCount, 3);
      expect(watcher.activeSourceUuids, contains('src-usb'));
      await secondReconnect.timeout(const Duration(seconds: 5));
      expect(events, ['src-usb', 'src-usb']);
    });
  });
}
