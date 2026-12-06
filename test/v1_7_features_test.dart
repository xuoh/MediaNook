import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/library/book_collections_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/storage/storage_path_resolver.dart';
import 'package:media_nook/domain/entities/book_collection.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:path/path.dart' as p;

Uint8List _fakeSqlitePayload(String marker) {
  final magic = 'SQLite format 3\x00'.codeUnits;
  final tail = marker.codeUnits;
  return Uint8List.fromList([...magic, ...tail]);
}

void main() {
  group('Backup & Restore ZIP (StoragePathResolver)', () {
    test('exports DB + manifest, stages restore, and applies atomically on startup',
        () async {
      final tmp = await Directory.systemTemp.createTemp('medianook_backup_');
      addTearDown(() => tmp.delete(recursive: true));

      final exeDir = p.join(tmp.path, 'exe');
      final dataDir = p.join(tmp.path, 'data');
      await Directory(exeDir).create(recursive: true);

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );

      // Write an original SQLite payload + window state
      final origBytes = _fakeSqlitePayload('ORIGINAL_V1');
      await File(resolver.databaseFilePath).writeAsBytes(origBytes);
      await resolver.saveWindowBounds(
        width: 1440,
        height: 900,
        isMaximized: true,
      );

      var checkpointCalled = false;
      resolver.attachBeforeMigrateHook(() async {
        checkpointCalled = true;
      });

      final zipPath = p.join(tmp.path, 'backup.zip');
      await resolver.exportBackupZip(zipPath);
      expect(checkpointCalled, isTrue);
      expect(await File(zipPath).exists(), isTrue);

      // Mutate current database & leave stale WAL/SHM files around
      await File(resolver.databaseFilePath)
          .writeAsBytes(_fakeSqlitePayload('CORRUPTED_OR_NEWER'));
      final walFile = File('${resolver.databaseFilePath}-wal');
      final shmFile = File('${resolver.databaseFilePath}-shm');
      await walFile.writeAsBytes([1, 2, 3, 4]);
      await shmFile.writeAsBytes([5, 6, 7, 8]);

      // Stage restore from backup ZIP
      await resolver.stageRestoreBackupZip(zipPath);
      expect(
        await File('${resolver.databaseFilePath}.restore').exists(),
        isTrue,
      );

      // Simulate next application launch -> atomic swap before Drift opens
      final nextResolver = await StoragePathResolver.initializeForTesting(
        executableDir: exeDir,
        defaultDataDir: dataDir,
      );
      expect(
        await File(nextResolver.databaseFilePath).readAsBytes(),
        equals(origBytes),
      );
      expect(await walFile.exists(), isFalse);
      expect(await shmFile.exists(), isFalse);
      expect(
        await File('${nextResolver.databaseFilePath}.restore').exists(),
        isFalse,
      );
      final bounds = await nextResolver.loadWindowBounds();
      expect(bounds?.width, 1440);
      expect(bounds?.isMaximized, isTrue);
    });

    test('rejects invalid ZIP archives without a valid SQLite header',
        () async {
      final tmp = await Directory.systemTemp.createTemp('medianook_badzip_');
      addTearDown(() => tmp.delete(recursive: true));

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmp.path, 'exe'),
        defaultDataDir: p.join(tmp.path, 'data'),
      );

      final badArchive = Archive()
        ..addFile(ArchiveFile('db/medianook.sqlite', 5, [1, 2, 3, 4, 5]));
      final badZip = p.join(tmp.path, 'bad.zip');
      await File(badZip).writeAsBytes(ZipEncoder().encode(badArchive));

      await expectLater(
        () => resolver.stageRestoreBackupZip(badZip),
        throwsStateError,
      );
    });
  });

  group('Cover Cache Orphan Cleanup & Size Limit Enforcement', () {
    test('cleanOrphanCovers keeps referenced keys and deletes unreferenced files',
        () async {
      final tmp = await Directory.systemTemp.createTemp('medianook_covers_');
      addTearDown(() => tmp.delete(recursive: true));

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmp.path, 'exe'),
        defaultDataDir: p.join(tmp.path, 'data'),
      );

      await resolver.writeCoverBytes('item-1.jpg', Uint8List(100));
      await resolver.writeCoverBytes('item-1_backdrop.jpg', Uint8List(200));
      await resolver.writeCoverBytes('orphan-old.jpg', Uint8List(350));
      await resolver.writeCoverBytes('orphan-extra.png', Uint8List(150));

      final res = await resolver.cleanOrphanCovers({
        'item-1.jpg',
        'item-1_backdrop.jpg',
      });

      expect(res.removedCount, 2);
      expect(res.freedBytes, 500);
      expect(await resolver.hasCover('item-1.jpg'), isTrue);
      expect(await resolver.hasCover('item-1_backdrop.jpg'), isTrue);
      expect(await resolver.hasCover('orphan-old.jpg'), isFalse);
      expect(await resolver.hasCover('orphan-extra.png'), isFalse);
      expect(await resolver.getCoverCacheSizeBytes(), 300);
    });

    test('enforceCacheSizeLimit evicts oldest files until within budget',
        () async {
      final tmp = await Directory.systemTemp.createTemp('medianook_lru_');
      addTearDown(() => tmp.delete(recursive: true));

      final resolver = await StoragePathResolver.initializeForTesting(
        executableDir: p.join(tmp.path, 'exe'),
        defaultDataDir: p.join(tmp.path, 'data'),
      );

      await resolver.writeCoverBytes('oldest.jpg', Uint8List(400));
      await resolver.writeCoverBytes('middle.jpg', Uint8List(400));
      await resolver.writeCoverBytes('newest.jpg', Uint8List(400));

      final base = DateTime.utc(2026, 1, 1);
      await File(p.join(resolver.coverCacheDirectoryPath, 'oldest.jpg'))
          .setLastModified(base);
      await File(p.join(resolver.coverCacheDirectoryPath, 'middle.jpg'))
          .setLastModified(base.add(const Duration(minutes: 10)));
      await File(p.join(resolver.coverCacheDirectoryPath, 'newest.jpg'))
          .setLastModified(base.add(const Duration(minutes: 20)));

      // Unlimited (<= 0) does nothing
      final noop = await resolver.enforceCacheSizeLimit(0);
      expect(noop.removedCount, 0);

      // Cap to 600 bytes -> must evict oldest (400) and middle (400), keeping newest (400)
      final res = await resolver.enforceCacheSizeLimit(600);
      expect(res.removedCount, 2);
      expect(res.freedBytes, 800);
      expect(await resolver.hasCover('oldest.jpg'), isFalse);
      expect(await resolver.hasCover('middle.jpg'), isFalse);
      expect(await resolver.hasCover('newest.jpg'), isTrue);
      expect(await resolver.getCoverCacheSizeBytes(), 400);
    });
  });

  group('Referenced Cover Keys & Multi-Type Collections', () {
    test(
        'getAllReferencedCoverKeys collects active covers and mediaLibraryEntriesProvider groups comics & videos independently',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final srcRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final colRepo = DriftBookCollectionRepository(db);

      final comicSrc = await srcRepo.addSource(
        name: 'Comics',
        rootPath: 'C:\\Comics',
        mediaType: MediaType.comic,
      );
      final videoSrc = await srcRepo.addSource(
        name: 'Videos',
        rootPath: 'C:\\Videos',
        mediaType: MediaType.video,
      );

      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'c-1',
              sourceUuid: comicSrc.uuid,
              mediaType: MediaType.comic.value,
              subType: MediaSubType.comicSingle.value,
              title: 'Comic Vol 1',
              relativePath: 'vol1.cbz',
              fileModifiedAt: now,
              coverCacheKey: const Value('c-1.jpg'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'c-2',
              sourceUuid: comicSrc.uuid,
              mediaType: MediaType.comic.value,
              subType: MediaSubType.comicSingle.value,
              title: 'Comic Vol 2',
              relativePath: 'vol2.cbz',
              fileModifiedAt: now,
              coverCacheKey: const Value('c-2.jpg'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'v-1',
              sourceUuid: videoSrc.uuid,
              mediaType: MediaType.video.value,
              subType: MediaSubType.videoCollection.value,
              title: 'Anime S1',
              relativePath: 'AnimeS1',
              fileModifiedAt: now,
              coverCacheKey: const Value('v-1.jpg'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.mediaChaptersTable).insert(
            MediaChaptersTableCompanion.insert(
              uuid: 'ep-1',
              mediaItemUuid: 'v-1',
              title: 'EP 01',
              relativePath: 'AnimeS1/01.mkv',
              containerType: ChapterContainerType.videoFile.value,
              fileModifiedAt: now,
              coverCacheKey: const Value('ep-1.jpg'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final comicCol = await colRepo.createCollection(
        title: 'My Comic Box',
        mediaItemUuids: ['c-1', 'c-2'],
      );
      await (db.update(db.bookCollectionsTable)
            ..where((t) => t.uuid.equals(comicCol.uuid)))
          .write(
        const BookCollectionsTableCompanion(
          coverCacheKey: Value('col-custom.jpg'),
        ),
      );

      final referenced = await libRepo.getAllReferencedCoverKeys();
      expect(
        referenced,
        containsAll([
          'c-1.jpg',
          'c-2.jpg',
          'v-1.jpg',
          'video_backdrop_v-1.jpg',
          'ep-1.jpg',
          'col-custom.jpg',
        ]),
      );

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final subComic = container.listen(
        mediaLibraryEntriesProvider(MediaType.comic),
        (_, _) {},
      );
      final subVideo = container.listen(
        mediaLibraryEntriesProvider(MediaType.video),
        (_, _) {},
      );
      addTearDown(subComic.close);
      addTearDown(subVideo.close);

      for (var i = 0; i < 40; i++) {
        if (container
                .read(mediaLibraryEntriesProvider(MediaType.comic))
                .hasValue &&
            container
                .read(mediaLibraryEntriesProvider(MediaType.video))
                .hasValue) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final comicEntries =
          container.read(mediaLibraryEntriesProvider(MediaType.comic)).value!;
      final videoEntries =
          container.read(mediaLibraryEntriesProvider(MediaType.video)).value!;

      // Comics: c-1 and c-2 grouped into 1 collection card, zero standalone cards
      expect(comicEntries.length, 1);
      expect(comicEntries.first, isA<CollectionBookEntry>());
      expect(
        (comicEntries.first as CollectionBookEntry)
            .collectionWithItems
            .items
            .length,
        2,
      );

      // Videos: v-1 remains standalone, comic collection does NOT bleed into video tab
      expect(videoEntries.length, 1);
      expect(videoEntries.first, isA<StandaloneBookEntry>());
      expect(
        (videoEntries.first as StandaloneBookEntry).book.item.uuid,
        'v-1',
      );
    });
  });
}
