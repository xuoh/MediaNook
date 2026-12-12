import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/sources/sources_controller.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/core/utils/path_exclusion.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/datasources/local/local_media_source_watcher.dart';
import 'package:media_nook/data/datasources/local/windows_folder_drop_service.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/data/storage/secret_cipher.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/datasources/media_source_watcher.dart';
import 'package:media_nook/domain/repositories/repositories.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/media_source.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/presentation/windows/widgets/media_item_context_menu.dart';

Uint8List _buildMinimalEpub({
  required String title,
  required String author,
  required String description,
}) {
  final archive = Archive();
  archive.addFile(ArchiveFile.bytes('mimetype', utf8.encode('application/epub+zip')));
  const containerXml = '''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
  archive.addFile(ArchiveFile.bytes('META-INF/container.xml', utf8.encode(containerXml)));

  final opf = '''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>$title</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:publisher>SamplePress</dc:publisher>
    <dc:description>$description</dc:description>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine><itemref idref="ch1"/></spine>
</package>''';
  archive.addFile(ArchiveFile.bytes('OEBPS/content.opf', utf8.encode(opf)));
  const ch1 = '<html><body><p>Sample chapter body text.</p></body></html>';
  archive.addFile(ArchiveFile.bytes('OEBPS/ch1.xhtml', utf8.encode(ch1)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _fakeSqliteBytes(String tag) {
  final header = <int>[
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];
  return Uint8List.fromList([...header, ...utf8.encode(tag)]);
}

class _NoOpCoverStorage implements CoverStorageService {
  @override
  Future<void> clearAllCovers() async {}
  @override
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<void> deleteCover(String cacheKey) async {}
  @override
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<int> getCoverCacheSizeBytes() async => 0;
  @override
  Future<bool> hasCover(String cacheKey) async => false;
  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => null;
  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {}
}

class _NoOpVideoThumb implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      null;
}

class _TestWatcher implements MediaSourceWatcher {
  final events = StreamController<MediaSourceChangeEvent>.broadcast(sync: true);

  @override
  Stream<MediaSourceChangeEvent> get changes => events.stream;

  @override
  Future<void> dispose() => events.close();

  @override
  void syncWatchedSources(
    Map<String, String> sources, {
    Map<String, List<String>> excludedBySource = const {},
    Map<String, List<String>> includedFilesBySource = const {},
  }) {}
}

class _QueuedScanner implements LibraryScanService {
  final all = Completer<ScanResult>();
  final calls = <String>[];
  final first = Completer<ScanResult>();

  @override
  Future<ScanResult> scanAllSources({
    MediaType? filterType,
    void Function(ScanProgressUpdate)? onProgress,
  }) => all.future;

  @override
  Future<ScanResult> scanSource(
    String sourceUuid, {
    void Function(ScanProgressUpdate)? onProgress,
  }) async {
    calls.add(sourceUuid);
    if (calls.length == 1) return first.future;
    return const ScanResult(added: 1);
  }
}

void main() {
  test('watch changes coalesce and drain across failed and active scans', () async {
    final scanner = _QueuedScanner();
    final watcher = _TestWatcher();
    addTearDown(watcher.dispose);
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      libraryScanServiceProvider.overrideWithValue(scanner),
      mediaSourceWatcherProvider.overrideWithValue(watcher),
      mediaSourcesProvider.overrideWith((ref) => const Stream.empty()),
    ]);
    addTearDown(container.dispose);
    container.read(sourceAutoWatchLifecycleProvider);
    final ctl = container.read(scanControllerProvider.notifier);
    final all = ctl.scanAll();
    void change(String id) => watcher.events.add(
      MediaSourceChangeEvent(sourceUuid: id, rootPath: id),
    );
    change('a');
    change('a');
    change('b');
    expect(scanner.calls, isEmpty);
    scanner.all.completeError(StateError('offline'));
    expect(await all, isNull);
    expect(scanner.calls, ['a']);
    change('a');
    final last = ctl.scanSource('a');
    scanner.first.complete(const ScanResult());
    expect((await last)?.added, 1);
    expect(scanner.calls, ['a', 'b', 'a']);
    expect(container.read(scanControllerProvider).isScanning, isFalse);
  });

  group('1. Fail-Closed Backup Secret Sanitization & WAL Self-Heal', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v25_bkp_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('VACUUM physically erases secret bytes from exported SQLite pages', () async {
      final exeDir = p.join(tempRoot.path, 'app');
      final dataDir = p.join(tempRoot.path, 'data');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      final db = AppDatabase(NativeDatabase(File(resolver.databaseFilePath)));
      addTearDown(db.close);
      resolver.attachBeforeMigrateHook(db.checkpointWal);

      const secretKey = 'SUPER_SECRET_TMDB_KEY_9999988888';
      await DriftSettingsRepository(db).saveSettings(
        const AppSettings(
          videoScraperSettings: VideoScraperSettings(tmdbApiKey: secretKey),
        ),
      );

      final outZip = p.join(tempRoot.path, 'clean_backup.zip');
      await resolver.exportBackupZip(outZip);

      final archive = ZipDecoder().decodeBytes(await File(outZip).readAsBytes());
      final dbBytes =
          archive.firstWhere((e) => e.name == 'db/medianook.sqlite').content
              as List<int>;
      final rawText = latin1.decode(dbBytes);
      expect(rawText, isNot(contains(SecretCipher.dpapiPrefix)));
      expect(rawText, isNot(contains(secretKey)));
    });

    test('aborts exportBackupZip fail-closed when preferences payload cannot be sanitized', () async {
      final exeDir = p.join(tempRoot.path, 'app_fail');
      final dataDir = p.join(tempRoot.path, 'data_fail');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      final db = AppDatabase(NativeDatabase(File(resolver.databaseFilePath)));
      await db.customStatement('SELECT 1');
      await db.close();

      // Inject a malformed preferences JSON containing a secret key so
      // sanitization MUST fail closed and refuse to write the ZIP!
      final rawDb = sq.sqlite3.open(resolver.databaseFilePath);
      try {
        rawDb.execute(
          'INSERT OR REPLACE INTO app_preferences (key, value_json, updated_at) VALUES (?, ?, ?)',
          [
            'app_settings_v1',
            '{malformed_json "tmdbApiKey": "DO_NOT_LEAK_KEY_12345"}',
            1,
          ],
        );
      } finally {
        rawDb.close();
      }

      final outZip = p.join(tempRoot.path, 'must_not_exist.zip');
      await expectLater(
        () => resolver.exportBackupZip(outZip),
        throwsStateError,
      );
      expect(await File(outZip).exists(), isFalse);
    });

    test('self-heals both main DB and WAL sidecar from .bak after mid-swap crash', () async {
      final exeDir = p.join(tempRoot.path, 'app_wal');
      final dataDir = p.join(tempRoot.path, 'data_wal');
      await Directory(exeDir).create(recursive: true);
      await Directory(p.join(dataDir, 'db')).create(recursive: true);

      final liveDbBytes = _fakeSqliteBytes('LIVE_DB_WITH_WAL');
      final walBytes = Uint8List.fromList(utf8.encode('WAL_FRAMES_DATA'));
      await File(p.join(dataDir, 'db', 'medianook.sqlite.bak'))
          .writeAsBytes(liveDbBytes);
      await File(p.join(dataDir, 'db', 'medianook.sqlite-wal.bak'))
          .writeAsBytes(walBytes);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      expect(
        await File(resolver.databaseFilePath).readAsBytes(),
        equals(liveDbBytes),
      );
      expect(
        await File('${resolver.databaseFilePath}-wal').readAsBytes(),
        equals(walBytes),
      );
    });
  });

  group('2. Manual Metadata Edits (Title, Author, Summary) Preserved on Rescan', () {
    late Directory tempRoot;
    late AppDatabase db;
    late DriftMediaSourceRepository sourceRepo;
    late DriftMediaLibraryRepository libRepo;
    late MediaLibraryScanner scanner;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v25_meta_');
      db = AppDatabase.inMemory();
      sourceRepo = DriftMediaSourceRepository(db);
      libRepo = DriftMediaLibraryRepository(db);
      scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _NoOpCoverStorage(),
        videoThumbnailExtractor: _NoOpVideoThumb(),
        sourceRepository: sourceRepo,
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('preserves manual title, author, summary (including explicit clears) across rescans and supports reset', () async {
      final epubFile = File(p.join(tempRoot.path, 'SampleNovel.epub'));
      await epubFile.writeAsBytes(
        _buildMinimalEpub(
          title: 'Embedded Opf Title',
          author: 'Original Author',
          description: 'Original embedded synopsis.',
        ),
      );

      final src = await sourceRepo.addSource(
        name: 'Books',
        rootPath: tempRoot.path,
        mediaType: MediaType.book,
      );
      await scanner.scanSource(src.uuid);

      final initial = await libRepo.watchItemsByType(MediaType.book).first;
      expect(initial.length, 1);
      final itemUuid = initial.first.item.uuid;
      expect(initial.first.item.title, 'SampleNovel');
      expect(initial.first.item.author, 'Original Author');
      expect(initial.first.item.summary, 'Original embedded synopsis.');

      // User manually edits title, author, and summary.
      await libRepo.updateItemMetadata(
        mediaItemUuid: itemUuid,
        title: 'My Custom Title',
        author: 'Custom Author Name',
        summary: 'Custom hand-written summary.',
        markUserEdited: true,
      );

      // Modify file timestamp on disk and rescan to prove edits survive full rescan.
      await epubFile.setLastModified(
        DateTime.now().add(const Duration(seconds: 5)),
      );
      await scanner.scanSource(src.uuid);

      final afterRescan = await libRepo.getItemByUuid(itemUuid);
      expect(afterRescan, isNotNull);
      expect(afterRescan!.item.title, 'My Custom Title');
      expect(afterRescan.item.author, 'Custom Author Name');
      expect(afterRescan.item.summary, 'Custom hand-written summary.');
      expect(
        afterRescan.item.userEditedFields,
        containsAll([
          UserEditableField.title,
          UserEditableField.author,
          UserEditableField.summary,
        ]),
      );

      // Explicitly clearing author locks it to null across rescans.
      await libRepo.updateItemMetadata(
        mediaItemUuid: itemUuid,
        clearAuthor: true,
        markUserEdited: true,
      );
      await scanner.scanSource(src.uuid);
      final afterClear = await libRepo.getItemByUuid(itemUuid);
      expect(afterClear!.item.author, isNull);
      expect(afterClear.item.title, 'My Custom Title');

      // Resetting custom locks lets the next rescan restore file metadata.
      await libRepo.updateItemMetadata(
        mediaItemUuid: itemUuid,
        resetUserEditedFields: true,
      );
      await scanner.scanSource(src.uuid);
      final afterReset = await libRepo.getItemByUuid(itemUuid);
      expect(afterReset!.item.title, 'SampleNovel');
      expect(afterReset.item.author, 'Original Author');
      expect(afterReset.item.summary, 'Original embedded synopsis.');
      expect(afterReset.item.userEditedFields, isEmpty);
    });
  });

  group('3. Single-File Import & Drag-and-Drop', () {
    late Directory tempRoot;
    late AppDatabase db;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v25_single_');
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('WindowsFolderDropService classifies folders, supported media files, and unsupported files', () async {
      final folder = Directory(p.join(tempRoot.path, 'ComicDir'));
      await folder.create(recursive: true);
      final epub = File(p.join(tempRoot.path, 'BookOne.epub'));
      final mp4 = File(p.join(tempRoot.path, 'ClipOne.mp4'));
      final doc = File(p.join(tempRoot.path, 'Notes.docx'));
      await epub.writeAsBytes(const [1, 2, 3]);
      await mp4.writeAsBytes(const [4, 5, 6]);
      await doc.writeAsBytes(const [7, 8, 9]);

      final event = WindowsFolderDropService.classifyDroppedPaths([
        folder.path,
        epub.path,
        mp4.path,
        doc.path,
      ]);
      expect(event.folders, [folder.path]);
      expect(event.files, [epub.path, mp4.path]);
      expect(event.unsupportedPaths, [doc.path]);
      expect(event.hasImportablePaths, isTrue);
    });

    test('importSingleFiles indexes only selected files without scanning sibling files in the same folder', () async {
      final targetBook = File(p.join(tempRoot.path, 'TargetBook.epub'));
      final siblingBook = File(p.join(tempRoot.path, 'UnrelatedBook.epub'));
      final targetVideo = File(p.join(tempRoot.path, 'ClipAlpha.mp4'));
      await targetBook.writeAsBytes(
        _buildMinimalEpub(
          title: 'TargetBook',
          author: 'AuthorA',
          description: 'DescA',
        ),
      );
      await siblingBook.writeAsBytes(
        _buildMinimalEpub(
          title: 'UnrelatedBook',
          author: 'AuthorB',
          description: 'DescB',
        ),
      );
      await targetVideo.writeAsBytes(const [0, 0, 0, 24, 102, 116, 121, 112]);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _NoOpCoverStorage(),
        videoThumbnailExtractor: _NoOpVideoThumb(),
        sourceRepository: sourceRepo,
      );

      final container = ProviderContainer(
        overrides: [
          mediaSourceRepositoryProvider.overrideWithValue(sourceRepo),
          mediaLibraryRepositoryProvider.overrideWithValue(libRepo),
          libraryScanServiceProvider.overrideWithValue(scanner),
          coverStorageProvider.overrideWithValue(_NoOpCoverStorage()),
        ],
      );
      addTearDown(container.dispose);

      final res = await container
          .read(scanControllerProvider.notifier)
          .importSingleFiles(
            filePaths: [targetBook.path, targetVideo.path],
          );
      expect(res.importedCount, 2);
      expect(res.skippedCount, 0);

      final books = await libRepo.watchItemsByType(MediaType.book).first;
      expect(books.map((e) => e.item.title).toList(), ['TargetBook']);

      final videos = await libRepo.watchItemsByType(MediaType.video).first;
      expect(videos.map((e) => e.item.title).toList(), ['ClipAlpha']);

      final sources = await sourceRepo.getActiveSources();
      expect(sources.length, 2);
      expect(sources.every((s) => s.isSingleFileSource), isTrue);
    });

    test('LocalMediaSourceWatcher ignores unrelated files in a single-file source folder', () async {
      final watchDir = Directory(p.join(tempRoot.path, 'downloads_sim'));
      await watchDir.create(recursive: true);
      final trackedFile = File(p.join(watchDir.path, 'TrackedBook.epub'));
      await trackedFile.writeAsString('v1');

      final watcher = LocalMediaSourceWatcher(
        debounceDuration: const Duration(milliseconds: 60),
        healthCheckInterval: const Duration(hours: 1),
      );
      addTearDown(watcher.dispose);

      final events = <String>[];
      final sub = watcher.changes.listen((e) => events.add(e.sourceUuid));
      addTearDown(sub.cancel);

      watcher.syncWatchedSources(
        {'src-single': watchDir.path},
        includedFilesBySource: {
          'src-single': ['TrackedBook.epub'],
        },
      );

      // Unrelated file change in the same folder must NOT trigger rescan.
      await File(p.join(watchDir.path, 'RandomFile.txt')).writeAsString('noise');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(events, isEmpty);

      // Tracked single file change MUST trigger rescan.
      await trackedFile.writeAsString('v2-updated');
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(events, contains('src-single'));
    });
  });

  group('4. Single-Item Removal from Index (Without Excluding Folder)', () {
    late Directory tempRoot;
    late AppDatabase db;
    late DriftMediaSourceRepository sourceRepo;
    late DriftMediaLibraryRepository libRepo;
    late DriftBookCollectionRepository colRepo;
    late MediaLibraryScanner scanner;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v25_exclude_');
      db = AppDatabase.inMemory();
      sourceRepo = DriftMediaSourceRepository(db);
      libRepo = DriftMediaLibraryRepository(db);
      colRepo = DriftBookCollectionRepository(db);
      scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _NoOpCoverStorage(),
        videoThumbnailExtractor: _NoOpVideoThumb(),
        sourceRepository: sourceRepo,
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('excludes a single work permanently across rescans while preserving local file, sibling works, and restore path', () async {
      final keepFile = File(p.join(tempRoot.path, 'KeepMe.epub'));
      final removeFile = File(p.join(tempRoot.path, 'RemoveMe.epub'));
      await keepFile.writeAsBytes(
        _buildMinimalEpub(title: 'KeepMe', author: 'A', description: 'D1'),
      );
      await removeFile.writeAsBytes(
        _buildMinimalEpub(title: 'RemoveMe', author: 'B', description: 'D2'),
      );

      final src = await sourceRepo.addSource(
        name: 'BooksFolder',
        rootPath: tempRoot.path,
        mediaType: MediaType.book,
      );
      await scanner.scanSource(src.uuid);

      final initial = await libRepo.watchItemsByType(MediaType.book).first;
      expect(initial.length, 2);
      final removeItem =
          initial.firstWhere((e) => e.item.title == 'RemoveMe').item;

      // Put RemoveMe into a collection to verify collection link is also cleaned.
      final col = await colRepo.createCollection(
        title: 'TestShelf',
        mediaItemUuids: [removeItem.uuid],
        mediaType: MediaType.book,
      );

      await libRepo.excludeItemFromIndex(removeItem.uuid);

      // Local file MUST still exist on disk!
      expect(await removeFile.exists(), isTrue);

      // Only KeepMe remains in library & collection has 0 members.
      final afterExclude = await libRepo.watchItemsByType(MediaType.book).first;
      expect(afterExclude.map((e) => e.item.title).toList(), ['KeepMe']);
      final colAfter =
          await colRepo.watchCollectionByUuid(col.uuid).first;
      expect(colAfter?.items ?? const [], isEmpty);

      // Parent source recorded exact excludedItems without touching excludedSubdirs.
      final updatedSrc = await sourceRepo.getByUuid(src.uuid);
      expect(updatedSrc!.excludedItems, ['RemoveMe.epub']);
      expect(updatedSrc.excludedSubdirs, isEmpty);

      // Rescanning MUST NOT bring RemoveMe back, and MUST keep KeepMe intact.
      await scanner.scanSource(src.uuid);
      final afterRescan = await libRepo.watchItemsByType(MediaType.book).first;
      expect(afterRescan.map((e) => e.item.title).toList(), ['KeepMe']);

      // Removing RemoveMe from source.excludedItems & rescanning restores it.
      await sourceRepo.updateSourceConfig(
        uuid: src.uuid,
        excludedItems: const [],
      );
      await scanner.scanSource(src.uuid);
      final afterRestore = await libRepo.watchItemsByType(MediaType.book).first;
      expect(
        afterRestore.map((e) => e.item.title).toSet(),
        {'KeepMe', 'RemoveMe'},
      );
    });

    test('excluding the last item of a single-file source soft-deletes the empty single-file source', () async {
      final onlyBook = File(p.join(tempRoot.path, 'SoloBook.epub'));
      await onlyBook.writeAsBytes(
        _buildMinimalEpub(title: 'SoloBook', author: 'A', description: 'D'),
      );

      final src = await sourceRepo.addSource(
        name: 'SoloBook',
        rootPath: tempRoot.path,
        mediaType: MediaType.book,
        providerType: MediaSource.providerLocalFiles,
        includedFiles: ['SoloBook.epub'],
      );
      await scanner.scanSource(src.uuid);

      final items = await libRepo.watchItemsByType(MediaType.book).first;
      expect(items.length, 1);

      await libRepo.excludeItemFromIndex(items.first.item.uuid);
      expect(await onlyBook.exists(), isTrue);
      expect(await libRepo.watchItemsByType(MediaType.book).first, isEmpty);
      expect(await sourceRepo.getActiveSources(), isEmpty);
    });

    testWidgets(
      'right-click context menu shows both Edit Metadata and Remove from Index actions',
      (tester) async {
        final now = DateTime.utc(2026, 11, 29);
        final entry = MediaItemWithProgress(
          sourceRootPath: r'D:\SampleBooks',
          item: MediaItem(
            uuid: 'item-1',
            sourceUuid: 'src-1',
            mediaType: MediaType.book,
            subType: MediaSubType.epub,
            title: 'SampleWork',
            relativePath: 'SampleWork.epub',
            fileSize: 1024,
            fileModifiedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: FluentApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Consumer(
                builder: (ctx, ref, _) => Center(
                  child: Button(
                    child: const Text('OpenMenu'),
                    onPressed: () => showMediaItemContextMenu(
                      context: ctx,
                      ref: ref,
                      entry: entry,
                      globalPosition: const Offset(200, 200),
                      onOpen: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('OpenMenu'));
        await tester.pumpAndSettle();

        expect(find.text('编辑元数据'), findsOneWidget);
        expect(find.text('移出索引'), findsOneWidget);
      },
    );
  });
}
