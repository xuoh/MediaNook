import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/entities/library_organization.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/presentation/windows/pages/library/media_library_page.dart';

MediaItem _sampleAudioItem({
  required String uuid,
  required String title,
  required String relativePath,
  MediaSubType subType = MediaSubType.audioAlbum,
  int unitCount = 8,
  int fileSize = 5 * 1024 * 1024,
  AudioCategory audioCategory = AudioCategory.auto,
  ShelfStatus shelfStatus = ShelfStatus.unread,
  int userRating = 0,
  List<String> tags = const [],
}) {
  final now = DateTime.utc(2026, 12, 6);
  return MediaItem(
    uuid: uuid,
    sourceUuid: 'src-1',
    mediaType: MediaType.audio,
    subType: subType,
    title: title,
    relativePath: relativePath,
    fileSize: fileSize,
    fileModifiedAt: now,
    unitCount: unitCount,
    audioCategory: audioCategory,
    shelfStatus: shelfStatus,
    userRating: userRating,
    tags: tags,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('v5.0 M1 (1): Audio Category Classification (Music vs Audiobook)', () {
    test('infers audiobook from .m4b, keywords, chapter count, and respects manual override', () {
      final musicAlbum = _sampleAudioItem(
        uuid: 'a1',
        title: 'Acoustic Sessions',
        relativePath: 'Music/Acoustic Sessions',
        unitCount: 10,
      );
      expect(resolveEffectiveAudioCategory(musicAlbum), AudioCategory.music);

      final m4bBook = _sampleAudioItem(
        uuid: 'a2',
        title: 'Sample Chronicle',
        relativePath: 'Books/Sample Chronicle.m4b',
        subType: MediaSubType.audioSingle,
      );
      expect(resolveEffectiveAudioCategory(m4bBook), AudioCategory.audiobook);

      final keywordBook = _sampleAudioItem(
        uuid: 'a3',
        title: '奇幻有声小说 全本演播',
        relativePath: 'Audio/奇幻有声小说',
        unitCount: 12,
      );
      expect(
        resolveEffectiveAudioCategory(keywordBook),
        AudioCategory.audiobook,
      );

      final longSerial = _sampleAudioItem(
        uuid: 'a4',
        title: 'SeriesAlpha',
        relativePath: 'Audio/SeriesAlpha',
        unitCount: 120,
      );
      expect(
        resolveEffectiveAudioCategory(longSerial),
        AudioCategory.audiobook,
      );

      final forcedMusic = _sampleAudioItem(
        uuid: 'a5',
        title: 'Massive Classical Boxset',
        relativePath: 'Audio/Classical',
        unitCount: 60,
        audioCategory: AudioCategory.music,
      );
      expect(resolveEffectiveAudioCategory(forcedMusic), AudioCategory.music);
    });
  });

  group('v5.0 M1 (2): Schema v14 Shelf Status, Rating, Tags, SmartViews & Activity', () {
    test('persists tags, shelf status, ratings, smart views, activity logs, and AI chats', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libRepo = DriftMediaLibraryRepository(db);
      final progressRepo = DriftReadingProgressRepository(db);
      final orgRepo = DriftLibraryOrganizationRepository(db);

      final src = await sourceRepo.addSource(
        name: 'Sample Books',
        rootPath: 'X:/Books',
        mediaType: MediaType.book,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'book-1',
              sourceUuid: src.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例科幻长篇',
              relativePath: 'sci_fi.epub',
              fileModifiedAt: nowMs,
              year: const Value(2025),
              author: const Value('示例作者'),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      // 1. Progress automatically transitions unread -> reading -> completed & records activity
      await progressRepo.saveProgress(
        mediaItemUuid: 'book-1',
        pageIndex: 5,
        totalPages: 100,
        scrollFraction: 0.05,
        progressRatio: 0.25,
      );
      var loaded = await libRepo.getItemByUuid('book-1');
      expect(loaded!.item.shelfStatus, ShelfStatus.reading);

      await progressRepo.saveProgress(
        mediaItemUuid: 'book-1',
        pageIndex: 99,
        totalPages: 100,
        scrollFraction: 1.0,
        progressRatio: 0.99,
      );
      loaded = await libRepo.getItemByUuid('book-1');
      expect(loaded!.item.shelfStatus, ShelfStatus.completed);

      final activity = await orgRepo.getActivityLogs();
      expect(activity, isNotEmpty);
      expect(activity.first.mediaType, MediaType.book);
      expect(activity.first.worksCompleted, greaterThanOrEqualTo(1));

      // 2. Rating, On Hold override, Tags CRUD + rename propagation + delete cleanup
      await libRepo.updateItemUserRating('book-1', 5);
      await libRepo.updateItemShelfStatus('book-1', ShelfStatus.onHold);
      final tag = await orgRepo.upsertTag(name: '科幻', colorHex: '#8B5CF6');
      await libRepo.batchAddTag(['book-1'], tag.name);

      loaded = await libRepo.getItemByUuid('book-1');
      expect(loaded!.item.userRating, 5);
      expect(loaded.item.shelfStatus, ShelfStatus.onHold);
      expect(loaded.item.tags, contains('科幻'));

      await orgRepo.renameTag(tag.uuid, '硬科幻');
      loaded = await libRepo.getItemByUuid('book-1');
      expect(loaded!.item.tags, contains('硬科幻'));
      expect(loaded.item.tags, isNot(contains('科幻')));

      // 3. Smart View persistence & matching
      final smartView = await orgRepo.upsertSmartView(
        name: '高分硬科幻',
        mediaType: MediaType.book,
        rule: const SmartViewRule(
          mediaType: MediaType.book,
          requiredTags: ['硬科幻'],
          minUserRating: 4,
          yearFrom: 2024,
          yearTo: 2026,
        ),
      );
      final views = await orgRepo.getSmartViews();
      expect(views.any((v) => v.uuid == smartView.uuid), isTrue);
      expect(smartView.rule.matches(loaded), isTrue);

      await orgRepo.deleteTag(tag.uuid);
      loaded = await libRepo.getItemByUuid('book-1');
      expect(loaded!.item.tags, isEmpty);

      // 4. Persistent AI conversation & message storage
      final conv = await orgRepo.createAiConversation(title: '测试对话');
      await orgRepo.appendAiMessage(
        conversationUuid: conv.uuid,
        role: 'user',
        content: '帮我找高分书',
      );
      final msgs = await orgRepo.getAiMessages(conv.uuid);
      expect(msgs.length, 1);
      expect(msgs.first.content, '帮我找高分书');
    });
  });

  group('v5.0 M1 (3): Audio Library Music/Audiobook Filter & Smart Filter Bar UI', () {
    testWidgets('Audio library filters music vs audiobook and exposes smart filter bar', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final sourceRepo = DriftMediaSourceRepository(db);
      final src = await sourceRepo.addSource(
        name: 'Audio Root',
        rootPath: 'X:/Audio',
        mediaType: MediaType.audio,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'aud-music',
              sourceUuid: src.uuid,
              mediaType: MediaType.audio.value,
              subType: MediaSubType.audioAlbum.value,
              title: 'Piano Concerto',
              relativePath: 'Piano Concerto',
              unitCount: const Value(8),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'aud-book',
              sourceUuid: src.uuid,
              mediaType: MediaType.audio.value,
              subType: MediaSubType.audioAlbum.value,
              title: '示例有声书 全本',
              relativePath: '示例有声书',
              unitCount: const Value(80),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(appSettingsProvider.future));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaLibraryPage(
              mediaType: MediaType.audio,
              onGoToSources: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const Key('audio_category_filter_segment')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('audio_play_all_btn')), findsOneWidget);
      expect(find.byKey(const Key('library_smart_filter_bar')), findsOneWidget);
      expect(find.byKey(const Key('library_smart_view_dropdown')), findsNothing);
      expect(find.byKey(const Key('library_save_smart_view_btn')), findsNothing);
      expect(find.byKey(const Key('library_clear_filters_btn')), findsNothing);
      expect(find.text('Piano Concerto'), findsOneWidget);
      expect(find.text('示例有声书 全本'), findsOneWidget);

      // Switch to Audiobook filter -> only audiobook stays visible, no Clear Filters button
      await tester.tap(find.text('有声书 (1)'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('示例有声书 全本'), findsOneWidget);
      expect(find.text('Piano Concerto'), findsNothing);
      expect(find.byKey(const Key('library_clear_filters_btn')), findsNothing);

      // Switch to Music filter -> only music album stays visible, no Clear Filters button
      await tester.tap(find.text('音乐 (1)'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Piano Concerto'), findsOneWidget);
      expect(find.text('示例有声书 全本'), findsNothing);
      expect(find.byKey(const Key('library_clear_filters_btn')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
