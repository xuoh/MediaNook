import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/application/stats/annual_report_provider.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/library_organization.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/presentation/windows/pages/home/annual_report_page.dart';

class _FakeExportService implements DesktopFileExportService {
  Uint8List? savedPng;
  String? savedBaseName;

  @override
  String get defaultScreenshotDirectory => 'X:/Pictures/MediaNook';

  @override
  Future<String> saveVideoScreenshot({
    required Uint8List pngBytes,
    required String suggestedBaseName,
    String? customDirectory,
  }) async {
    savedPng = pngBytes;
    savedBaseName = suggestedBaseName;
    return 'X:/Pictures/MediaNook/$suggestedBaseName.png';
  }

  @override
  Future<void> writeUtf8File(String nativeFilePath, String content) async {}

  @override
  Future<void> saveBinaryFile(String nativeFilePath, Uint8List bytes) async {
    savedPng = bytes;
    savedBaseName = nativeFilePath;
  }
}

void main() {
  group('v5.0 M3: Annual Reading & Media Report + Shareable PNG Export', () {
    test('computeAnnualReportSummary calculates totals, streaks, heatmap, top authors & tags', () {
      final now = DateTime(2026, 12, 6);
      final items = [
        MediaItemWithProgress(
          sourceRootPath: 'X:/Books',
          item: MediaItem(
            uuid: 'b1',
            sourceUuid: 's1',
            mediaType: MediaType.book,
            subType: MediaSubType.epub,
            title: '示例小说甲',
            relativePath: 'a.epub',
            fileSize: 1000,
            fileModifiedAt: now,
            author: '作者甲',
            shelfStatus: ShelfStatus.completed,
            userRating: 5,
            tags: const ['科幻', '年度推荐'],
            createdAt: now,
            updatedAt: now,
          ),
        ),
        MediaItemWithProgress(
          sourceRootPath: 'X:/Comics',
          item: MediaItem(
            uuid: 'c1',
            sourceUuid: 's2',
            mediaType: MediaType.comic,
            subType: MediaSubType.comicSeries,
            title: '示例漫画乙',
            relativePath: 'b.cbz',
            fileSize: 2000,
            fileModifiedAt: now,
            author: '作者甲',
            shelfStatus: ShelfStatus.reading,
            userRating: 4,
            tags: const ['科幻'],
            createdAt: now,
            updatedAt: now,
          ),
        ),
      ];
      final logs = [
        ReadingActivityEntry(
          uuid: 'l1',
          dateKey: '2026-12-04',
          mediaType: MediaType.book,
          durationSec: 1800,
          unitsCompleted: 20,
          createdAt: now,
          updatedAt: now,
        ),
        ReadingActivityEntry(
          uuid: 'l2',
          dateKey: '2026-12-05',
          mediaType: MediaType.comic,
          durationSec: 1800,
          unitsCompleted: 15,
          createdAt: now,
          updatedAt: now,
        ),
        ReadingActivityEntry(
          uuid: 'l3',
          dateKey: '2026-12-06',
          mediaType: MediaType.book,
          durationSec: 3600,
          unitsCompleted: 40,
          worksCompleted: 1,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final report = computeAnnualReportSummary(
        query: const AnnualReportQuery(kind: AnnualReportRangeKind.year, year: 2026),
        items: items,
        activityLogs: logs,
        nowOverride: now,
      );

      expect(report.totalWorks, 2);
      expect(report.completedWorks, 1);
      expect(report.inProgressWorks, 1);
      expect(report.totalHours, closeTo(2.0, 0.01));
      expect(report.activeDaysCount, 3);
      expect(report.currentStreakDays, 3);
      expect(report.longestStreakDays, 3);
      expect(report.averageUserRating, closeTo(4.5, 0.01));
      expect(report.topAuthors.first.name, '作者甲');
      expect(report.topAuthors.first.count, 2);
      expect(report.topTags.first.name, '科幻');
      expect(report.toSummaryMap()['longestStreakDays'], 3);
    });

    testWidgets('AnnualReportPage renders heatmap, AI commentary, and exports PNG poster', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final src = await DriftMediaSourceRepository(db).addSource(
        name: 'Books',
        rootPath: 'X:/Books',
        mediaType: MediaType.book,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.into(db.mediaItemsTable).insert(
            MediaItemsTableCompanion.insert(
              uuid: 'rep-b1',
              sourceUuid: src.uuid,
              mediaType: MediaType.book.value,
              subType: MediaSubType.epub.value,
              title: '示例年度代表作',
              relativePath: 'rep.epub',
              shelfStatus: const Value('completed'),
              userRating: const Value(5),
              author: const Value('示例名家'),
              tagsJson: const Value('["必读"]'),
              fileModifiedAt: nowMs,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final exporter = _FakeExportService();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          desktopFileExportServiceProvider.overrideWithValue(exporter),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(aiAnnualCommentaryProvider.notifier)
          .setCommentary('今年你在科幻与人文之间保持了极佳的阅读节奏！');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FluentApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AnnualReportPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('annual_report_poster_canvas')), findsOneWidget);
      expect(find.byKey(const Key('stats_activity_heatmap')), findsOneWidget);
      expect(find.byKey(const Key('stats_ai_commentary_card')), findsOneWidget);
      expect(find.text('示例年度代表作'), findsOneWidget);

      await tester.tap(find.byKey(const Key('stats_export_poster_btn')));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (exporter.savedPng == null && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump(const Duration(milliseconds: 250));

      expect(exporter.savedPng, isNotNull);
      expect(exporter.savedPng!.length, greaterThan(100));
      expect(exporter.savedBaseName, contains('MediaNook_Report_'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
