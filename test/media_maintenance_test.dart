import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:media_nook/application/library/episode_check.dart';
import 'package:media_nook/application/online/source_health.dart';
import 'package:media_nook/application/online/download_metrics.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/repositories/media_preferences.dart';
import 'package:media_nook/data/repositories/source_relocation.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_chapter.dart';
import 'package:media_nook/domain/entities/download_task.dart';
import 'package:media_nook/domain/entities/online_source_entities.dart';
import 'package:media_nook/domain/entities/online_reading_progress.dart';
import 'package:media_nook/presentation/windows/widgets/episode_check_dialog.dart';
import 'package:media_nook/presentation/windows/widgets/source_health_dialog.dart';

final _now = DateTime.utc(2026);

class _Directory implements MediaFileSource {
  final files = <String, int>{'a.mp4': 10, 'b.mp4': 20};
  @override
  Future<MediaFsStat> stat(String root, String path) async => MediaFsStat(
    exists: root == 'F:\\New' && (path.isEmpty || files.containsKey(path)),
    isDirectory: path.isEmpty,
    size: files[path] ?? 0,
    modifiedAt: _now,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaChapter ep(
  String name,
  int number, {
  int season = 1,
  String? seasonName,
}) => MediaChapter(
  uuid: name,
  mediaItemUuid: 'series',
  title: name,
  relativePath: 'Example/$name.mkv',
  containerType: ChapterContainerType.videoFile,
  sortIndex: 0,
  fileSize: 10,
  fileModifiedAt: _now,
  seasonNumber: season,
  episodeNumber: number,
  seasonName: seasonName,
  createdAt: _now,
  updatedAt: _now,
);

Future<void> seed(AppDatabase db, String sourceId) async {
  await db
      .into(db.mediaItemsTable)
      .insert(
        MediaItemsTableCompanion.insert(
          uuid: 'series',
          sourceUuid: sourceId,
          mediaType: 'video',
          subType: 'video_collection',
          title: 'Sample',
          relativePath: 'Sample',
          fileModifiedAt: 1,
          createdAt: 1,
          updatedAt: 1,
        ),
      );
  for (final (file, size, n) in [('a.mp4', 10, 1), ('b.mp4', 20, 3)]) {
    await db
        .into(db.mediaChaptersTable)
        .insert(
          MediaChaptersTableCompanion.insert(
            uuid: file,
            mediaItemUuid: 'series',
            title: file,
            relativePath: file,
            containerType: 'video_file',
            fileSize: Value(size),
            seasonNumber: const Value(1),
            episodeNumber: Value(n),
            fileModifiedAt: 1,
            createdAt: 1,
            updatedAt: 1,
          ),
        );
  }
}

void main() {
  test(
    'episode inspection keeps seasons separate and never guesses an ending',
    () {
      final issues = checkEpisodes([
        ep('S01E01', 1),
        ep('S01E04', 4),
        ep('S01E04-copy', 4),
        ep('OVA 02', 2),
        ep('Movie 03', 3),
        ep('Other', 3, seasonName: 'Extra'),
        ep('SP', 4, season: 0),
        ep('S02E02', 2, season: 2),
        ep('S02E03', 3, season: 2),
      ]);
      expect(issues.map((i) => i.code), ['S01E02–E03', 'S01E04']);
      expect(issues.first.duplicate, isFalse);
      expect(issues.last.duplicate, isTrue);
      expect(checkEpisodes([ep('one', 1), ep('last', 999999)]), hasLength(1));
      expect(checkEpisodes([ep('S01E03', 3), ep('S01E04', 4)]), isEmpty);
    },
  );

  test('relink checks changes again and preserves original ids, locks, and progress', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = DriftMediaSourceRepository(db);
    final src = await repo.addSource(
      name: 'A',
      rootPath: r'E:\Old',
      mediaType: MediaType.video,
    );
    await seed(db, src.uuid);
    final progress = DriftReadingProgressRepository(db);
    await progress.saveProgress(
      mediaItemUuid: 'series',
      chapterUuid: 'b.mp4',
      pageIndex: 1,
      totalPages: 2,
      scrollFraction: .25,
      progressRatio: .625,
    );
    final prefs = MediaPreferences(db);
    await prefs.put('video.grouping.v1.${src.uuid}', {'a.mp4': 'lock'});
    final dir = _Directory();
    final move = SourceRelocation(db, dir);
    expect(await move.reachable(src.rootPath), isFalse);
    final plan = await move.preview(src, r'F:\New');
    expect(plan.exact, 1);
    dir.files.remove('a.mp4');
    dir.files['b.mp4'] = 30;
    await expectLater(move.apply(plan), throwsStateError);
    final partial = await move.preview(src, r'F:\New');
    expect(partial.changed, ['b.mp4']);
    expect(partial.missing, ['a.mp4']);
    await expectLater(move.apply(partial), throwsStateError);
    dir.files['b.mp4'] = 40;
    await expectLater(
      move.apply(partial, acceptDifferences: true),
      throwsStateError,
    );
    dir.files.clear();
    final none = await move.preview(src, r'F:\New');
    await expectLater(
      move.apply(none, acceptDifferences: true),
      throwsStateError,
    );
    expect((await repo.getByUuid(src.uuid))!.rootPath, src.rootPath);
    dir.files.addAll({'a.mp4': 10, 'b.mp4': 20});
    await move.apply(plan);
    expect((await repo.getByUuid(src.uuid))!.rootPath, r'F:\New');
    expect((await progress.getProgress('series'))!.chapterUuid, 'b.mp4');
    expect(await prefs.get('video.grouping.v1.${src.uuid}'), {'a.mp4': 'lock'});
    expect(
      (await DriftMediaLibraryRepository(db).getChaptersForItem('series'))
          .map((c) => c.uuid),
      unorderedEquals(['a.mp4', 'b.mp4']),
    );
    await expectLater(move.apply(plan), throwsStateError);
  });

  test(
    'relink rejects a duplicate root and accepts only reviewed differences',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftMediaSourceRepository(db);
      final src = await repo.addSource(
        name: 'Source',
        rootPath: r'E:\Old',
        mediaType: MediaType.video,
      );
      await seed(db, src.uuid);
      final dir = _Directory()..files.remove('a.mp4');
      final relocation = SourceRelocation(db, dir);
      final plan = await relocation.preview(src, r'F:\New');
      final duplicate = await repo.addSource(
        name: 'Duplicate',
        rootPath: r'F:\New',
        mediaType: MediaType.video,
      );
      await expectLater(
        relocation.apply(plan, acceptDifferences: true),
        throwsStateError,
      );
      expect((await repo.getByUuid(src.uuid))!.rootPath, src.rootPath);
      await repo.softDeleteSource(duplicate.uuid);
      await relocation.apply(plan, acceptDifferences: true);
      expect((await repo.getByUuid(src.uuid))!.rootPath, r'F:\New');
      expect(
        await DriftMediaLibraryRepository(db).getChaptersForItem('series'),
        hasLength(2),
      );
    },
  );

  test('health keeps a rolling sample, separated by kind and source', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MediaPreferences(db);
    final recorder = HealthRecorder(store);
    for (var i = 0; i < 31; i++) {
      await store.append('source.health.request.src', [i == 0 ? 0 : 1, i]);
    }
    final sample = SourceHealth.from(
      await store.get('source.health.request.src'),
    );
    expect(sample.count, 30);
    expect(sample.percent, 100);
    expect(sample.latencyMs, 16);
    final observation = PlaybackObservation()..begin('src');
    observation.position(const Duration(seconds: 2), () => recorder);
    observation.opening();
    observation.position(const Duration(seconds: 2), () => recorder);
    observation.finish(false, () => recorder);
    final values = await store
        .watch('source.health.')
        .firstWhere((m) => m.containsKey('playback.src'));
    expect(SourceHealth.from(values['playback.src']).hits, 1);
    expect(SourceHealth.from(values['probe.src']).percent, isNull);
  });

  test(
    'cache ahead is opt in, bounded and does not start from offline directory',
    () {
      const source = OnlineRuleSource(
        uuid: 's',
        name: 'Example',
        mediaType: MediaType.book,
        baseUrl: '',
      );
      final chapters = List.generate(
        12,
        (i) => OnlineChapter(index: i, title: '$i', url: 'c$i'),
      );
      OnlineWorkDetail work([int? count]) => OnlineWorkDetail(
        source: source,
        title: 'Example',
        detailUrl: 'work',
        chapters: chapters,
        offlineTotalChapters: count,
      );
      expect(cacheAheadSelection(work(), 1, 3), chapters.sublist(2, 5));
      expect(cacheAheadSelection(work(), 1, 10), hasLength(5));
      expect(cacheAheadSelection(work(), 1, 0), isEmpty);
      expect(cacheAheadSelection(work(12), 1, 5), isEmpty);
      expect(cacheAheadSelection(work(), 10, 3), [chapters.last]);
      expect(
        downloadFailure(
          Exception('HTTP 403 https://example.invalid/?key=abcd'),
        ),
        '403',
      );
      expect(downloadFailure(const FormatException('invalid')), 'invalid');
    },
  );

  test('cleanup requires a matching completed final chapter, not a completed transfer alone', () {
    const task = DownloadTask(
      sourceUuid: 's',
      detailUrl: 'w',
      title: 'Example',
      mediaType: MediaType.video,
      status: DownloadStatus.completed,
      totalChapters: 3,
      chapters: [OnlineChapter(index: 2, url: 'c', title: 'Three')],
    );
    OnlineReadingProgress at(int index, int position, [int count = 3]) =>
        OnlineReadingProgress(
          uuid: 'progress',
          sourceUuid: 's',
          workKey: 'w',
          mediaType: MediaType.video,
          chapterIndex: index,
          chapterKey: 'c',
          totalPages: count,
          positionMs: position,
          durationMs: 100000,
          lastReadAt: _now,
          createdAt: _now,
          updatedAt: _now,
        );
    expect(finishedDownload(task, null), isFalse);
    expect(finishedDownload(task, at(2, 42000)), isFalse);
    expect(finishedDownload(task, at(1, 99999)), isFalse);
    expect(finishedDownload(task, at(2, 99999)), isTrue);
    expect(finishedDownload(task, at(2, 99999, 4)), isFalse);
    expect(
      finishedDownload(task.withStatus(DownloadStatus.active), at(2, 99999)),
      isFalse,
    );
  });

  testWidgets(
    'library review dismisses and restores warnings and opens source stats',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = DriftMediaSourceRepository(db);
      final src = await repo.addSource(
        name: 'A',
        rootPath: r'E:\Old',
        mediaType: MediaType.video,
      );
      await seed(db, src.uuid);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Column(
                children: [
                  Button(
                    onPressed: () => showEpisodeCheck(context),
                    child: const Text('Check'),
                  ),
                  Button(
                    onPressed: () => showSourceHealth(context, const [
                      OnlineRuleSource(
                        uuid: 's',
                        name: 'Sample',
                        mediaType: MediaType.video,
                        baseUrl: '',
                      ),
                    ]),
                    child: const Text('Health'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();
      expect(find.textContaining('S01E02'), findsOneWidget);
      await tester.tap(find.text('忽略'));
      await tester.pumpAndSettle();
      expect(find.textContaining('S01E02'), findsNothing);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复提示'));
      await tester.pumpAndSettle();
      expect(find.text('忽略'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Health'));
      await tester.pumpAndSettle();
      expect(find.textContaining('播放成功率'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
