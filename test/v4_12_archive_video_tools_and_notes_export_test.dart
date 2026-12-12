import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:media_nook/application/book_reader/reading_notes_exporter.dart';
import 'package:media_nook/application/book_reader/reflow_paginator.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/datasources/local/windows_file_export_service.dart';
import 'package:media_nook/data/parsers/comic_content_provider.dart';
import 'package:media_nook/data/parsers/external_archive_reader.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/media_chapter.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/media_item.dart';
import 'package:media_nook/domain/entities/reading_progress.dart';
import 'package:media_nook/domain/entities/video_player_entities.dart';
import 'package:media_nook/presentation/windows/pages/video_player/video_player_page.dart';
import 'package:media_nook/presentation/windows/widgets/reading_notes_export_dialog.dart';
import 'package:path/path.dart' as p;

class _MemoryCoverStorage implements CoverStorageService {
  final Map<String, Uint8List> covers = {};

  @override
  Future<void> clearAllCovers() async => covers.clear();

  @override
  Future<({int freedBytes, int removedCount})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<void> deleteCover(String cacheKey) async => covers.remove(cacheKey);

  @override
  Future<({int freedBytes, int removedCount})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<int> getCoverCacheSizeBytes() async =>
      covers.values.fold<int>(0, (s, b) => s + b.length);

  @override
  Future<bool> hasCover(String cacheKey) async => covers.containsKey(cacheKey);

  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => covers[cacheKey];

  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async {
    covers[cacheKey] = bytes;
  }
}

class _NoopVideoThumb implements VideoThumbnailExtractor {
  @override
  Future<Uint8List?> extractVideoThumbnail(
    String nativeFilePath, {
    int maxWidth = 400,
    int maxHeight = 400,
  }) async =>
      null;
}

Uint8List _makePng(int width, int height, int r, int g, int b) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodePng(image));
}

MediaItemWithProgress _dummyVideoEntry() {
  final now = DateTime.utc(2026, 12, 6);
  return MediaItemWithProgress(
    sourceRootPath: r'C:\ExampleVideos',
    item: MediaItem(
      uuid: 'video-series-alpha',
      sourceUuid: 'src-videos',
      mediaType: MediaType.video,
      subType: MediaSubType.videoCollection,
      title: '示例剧集 Alpha',
      relativePath: 'SeriesAlpha',
      fileSize: 1024,
      fileModifiedAt: now,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

void main() {
  group('v4.12.0 (1): CBR / RAR / CB7 / 7Z Comic Archive Support', () {
    test('detects magic bytes, parses 7z -slt & bsdtar lists, and escapes globs', () {
      expect(
        detectComicArchiveMagic(Uint8List.fromList([0x50, 0x4B, 0x03, 0x04])),
        ComicArchiveMagic.zip,
      );
      expect(
        detectComicArchiveMagic(
          Uint8List.fromList([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00]),
        ),
        ComicArchiveMagic.rar,
      );
      expect(
        detectComicArchiveMagic(
          Uint8List.fromList([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]),
        ),
        ComicArchiveMagic.sevenZ,
      );
      expect(
        ExternalArchiveReader.escapeBsdtarPattern('./Ch01 [Test]/001*.jpg'),
        r'./Ch01 \[Test\]/001\*.jpg',
      );

      const slt = '''
----------
Path = SeriesAlpha\\Ch01
Folder = +
Size = 0

Path = SeriesAlpha\\Ch01\\001.jpg
Folder = -
Size = 4096
''';
      final parsed = ExternalArchiveReader.parseSevenZipSltOutput(slt);
      expect(parsed.length, 2);
      expect(parsed[0].isDirectory, isTrue);
      expect(parsed[0].name, 'SeriesAlpha/Ch01');
      expect(parsed[1].isDirectory, isFalse);
      expect(parsed[1].name, 'SeriesAlpha/Ch01/001.jpg');
      expect(parsed[1].size, 4096);
    });

    test(
      'scans multi-chapter .cb7 with ComicInfo.xml, extracts cover, opens chapters, and cleans up temp dir',
      () async {
        if (!Platform.isWindows) {
          return;
        }
        String? findSevenZip() {
          for (final candidate in const [
            r'C:\Program Files\7-Zip\7z.exe',
            r'C:\Program Files (x86)\7-Zip\7z.exe',
          ]) {
            if (File(candidate).existsSync()) return candidate;
          }
          final pathEnv = Platform.environment['PATH'] ?? '';
          for (final dir in pathEnv.split(';')) {
            final t = dir.trim();
            if (t.isEmpty) continue;
            for (final name in const ['7z.exe', '7za.exe']) {
              final c = p.join(t, name);
              if (File(c).existsSync()) return c;
            }
          }
          return null;
        }

        final sevenZipExe = findSevenZip();
        final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
        final tarExe = p.join(sysRoot, 'System32', 'tar.exe');
        if (sevenZipExe == null && !File(tarExe).existsSync()) {
          return;
        }

        final tempRoot = await Directory.systemTemp.createTemp('mn_cb7_test_');
        addTearDown(() async {
          if (await tempRoot.exists()) {
            await tempRoot.delete(recursive: true);
          }
        });

        final srcDir = Directory(p.join(tempRoot.path, 'staging'));
        final ch1Dir = Directory(p.join(srcDir.path, '示例长篇', '第01话 [序章]'));
        final ch2Dir = Directory(p.join(srcDir.path, '示例长篇', '第02话'));
        await ch1Dir.create(recursive: true);
        await ch2Dir.create(recursive: true);

        final png1 = _makePng(32, 48, 220, 40, 40);
        final png2 = _makePng(48, 32, 40, 200, 80);
        final png3 = _makePng(32, 48, 40, 80, 220);
        await File(p.join(ch1Dir.path, '001.png')).writeAsBytes(png1);
        await File(p.join(ch1Dir.path, '002.png')).writeAsBytes(png2);
        await File(p.join(ch2Dir.path, '001.png')).writeAsBytes(png3);
        await File(p.join(srcDir.path, 'ComicInfo.xml')).writeAsString('''
<ComicInfo>
  <Series>示例奇幻画集</Series>
  <Title>第一卷</Title>
  <Writer>作者甲</Writer>
</ComicInfo>
''');

        final libDir = Directory(p.join(tempRoot.path, 'library'));
        await libDir.create(recursive: true);
        final cb7Path = p.join(libDir.path, 'demo_series.cb7');

        // Prefer 7z.exe when available (full Win32 UTF-16 Unicode support on
        // en-US Windows Server / CI runners where bsdtar's CP1252 ACP rejects
        // CJK filenames or lacks `--format=7zip`); fall back to Windows 11 bsdtar.
        final createRes = sevenZipExe != null
            ? await Process.run(
                sevenZipExe,
                ['a', '-t7z', '-y', '--', cb7Path, '*'],
                workingDirectory: srcDir.path,
              )
            : await Process.run(
                tarExe,
                ['-a', '--format=7zip', '-cf', cb7Path, '-C', srcDir.path, '.'],
              );
        expect(createRes.exitCode, 0, reason: '${createRes.stderr}');

        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final sourceRepo = DriftMediaSourceRepository(db);
        final libraryRepo = DriftMediaLibraryRepository(db);
        final covers = _MemoryCoverStorage();
        final scanner = MediaLibraryScanner(
          db: db,
          fileSource: const LocalMediaFileSource(),
          coverStorage: covers,
          videoThumbnailExtractor: _NoopVideoThumb(),
          sourceRepository: sourceRepo,
        );

        final source = await sourceRepo.addSource(
          name: 'Comic CB7 Library',
          rootPath: libDir.path,
          mediaType: MediaType.comic,
        );
        final summary = await scanner.scanSource(source.uuid);
        expect(summary.added, 1);

        final items =
            await libraryRepo.watchItemsByType(MediaType.comic).first;
        expect(items.length, 1);
        final comic = items.first;
        expect(comic.item.subType, MediaSubType.comicSeries);
        expect(comic.item.title, '示例奇幻画集');
        expect(comic.item.author, '作者甲');
        expect(comic.item.coverCacheKey, isNotNull);
        expect(covers.covers.containsKey(comic.item.coverCacheKey), isTrue);

        final chapters = await libraryRepo.getChaptersForItem(comic.item.uuid);
        expect(chapters.length, 2);
        expect(chapters[0].containerType, ChapterContainerType.cb7);
        expect(chapters[0].pageCount, 2);
        expect(chapters[1].pageCount, 1);

        final session = await ComicChapterSession.open(
          fileSource: const LocalMediaFileSource(),
          sourceRoot: libDir.path,
          chapter: chapters[0],
        );
        final sandboxDir = session.externalArchiveSession?.tempDirPath;
        expect(sandboxDir, isNotNull);
        expect(Directory(sandboxDir!).existsSync(), isTrue);
        expect(session.pageCount, 2);

        final loaded1 = await session.loadPageBytes(0);
        final loaded2 = await session.loadPageBytes(1);
        expect(loaded1, png1);
        expect(loaded2, png2);
        expect(session.getCachedDimensions(0)?.width, 32);
        expect(session.getCachedDimensions(1)?.isWideSpread, isTrue);

        await session.close();
        expect(Directory(sandboxDir).existsSync(), isFalse);
      },
    );

    test('opens renamed .cbr file containing ZIP payload transparently via ZipRandomAccessReader', () async {
      final tempRoot = await Directory.systemTemp.createTemp('mn_cbr_zip_');
      addTearDown(() async {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      });

      final png = _makePng(24, 36, 100, 140, 210);
      final archive = Archive()..addFile(ArchiveFile('001.png', png.length, png));
      final zipBytes = ZipEncoder().encode(archive);
      final cbrFile = File(p.join(tempRoot.path, 'renamed_zip.cbr'));
      await cbrFile.writeAsBytes(zipBytes);

      final now = DateTime.utc(2026);
      final session = await ComicChapterSession.open(
        fileSource: const LocalMediaFileSource(),
        sourceRoot: tempRoot.path,
        chapter: MediaChapter(
          uuid: 'ch-renamed-cbr',
          mediaItemUuid: 'comic-renamed-cbr',
          title: 'Vol 1',
          relativePath: 'renamed_zip.cbr',
          containerType: ChapterContainerType.cbr,
          sortIndex: 0,
          fileSize: zipBytes.length,
          fileModifiedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      addTearDown(session.close);

      expect(session.zipReader, isNotNull);
      expect(session.externalArchiveSession, isNull);
      expect(session.pageCount, 1);
      expect(await session.loadPageBytes(0), png);
    });
  });

  group('v4.12.0 (2): Video Subtitle Delay, Screenshot, HWDec & Per-Work Skip Intro/Outro', () {
    test('VideoPlayerSettings round-trips hwdecMode, screenshotDirectory, and skipIntroOutroByWork', () {
      const base = VideoPlayerSettings();
      final updated = base
          .copyWith(
            hwdecMode: 'auto-safe',
            screenshotDirectory: r'D:\Captures\MediaNook',
          )
          .withWorkSkipConfig(
            'series-alpha',
            const VideoSkipConfig(introSeconds: 90, outroSeconds: 75),
          );

      final restored = VideoPlayerSettings.fromJson(updated.toJson());
      expect(restored.hwdecMode, 'auto-safe');
      expect(restored.screenshotDirectory, r'D:\Captures\MediaNook');
      expect(
        restored.skipConfigForWork('series-alpha'),
        const VideoSkipConfig(introSeconds: 90, outroSeconds: 75),
      );

      // Invalid hwdec normalizes back to 'auto', empty skip config removes key.
      final cleaned = VideoPlayerSettings.fromJson({
        ...updated.toJson(),
        'hwdecMode': 'invalid-mode',
      }).withWorkSkipConfig('series-alpha', const VideoSkipConfig());
      expect(cleaned.hwdecMode, 'auto');
      expect(cleaned.skipIntroOutroByWork.containsKey('series-alpha'), isFalse);
    });

    test('evaluateVideoSkipTiming handles intro skip, resume guard, and outro advance', () {
      const cfg = VideoSkipConfig(introSeconds: 90, outroSeconds: 60);

      // Fresh start inside intro -> skipIntro.
      expect(
        evaluateVideoSkipTiming(
          config: cfg,
          position: const Duration(seconds: 3),
          duration: const Duration(minutes: 24),
          appliedIntroSkip: false,
          appliedOutroSkip: false,
          hasSavedResumeBeyondIntro: false,
          hasNextEpisode: true,
          autoPlayNextEpisode: true,
        ),
        VideoSkipTrigger.skipIntro,
      );

      // Already skipped intro once -> user rewinding into intro is respected.
      expect(
        evaluateVideoSkipTiming(
          config: cfg,
          position: const Duration(seconds: 10),
          duration: const Duration(minutes: 24),
          appliedIntroSkip: true,
          appliedOutroSkip: false,
          hasSavedResumeBeyondIntro: false,
          hasNextEpisode: true,
          autoPlayNextEpisode: true,
        ),
        VideoSkipTrigger.none,
      );

      // Saved resume beyond intro -> do not override resume seek.
      expect(
        evaluateVideoSkipTiming(
          config: cfg,
          position: const Duration(seconds: 2),
          duration: const Duration(minutes: 24),
          appliedIntroSkip: false,
          appliedOutroSkip: false,
          hasSavedResumeBeyondIntro: true,
          hasNextEpisode: true,
          autoPlayNextEpisode: true,
        ),
        VideoSkipTrigger.none,
      );

      // Entering outro with next episode & auto-next enabled -> skipOutroToNext.
      expect(
        evaluateVideoSkipTiming(
          config: cfg,
          position: const Duration(minutes: 23, seconds: 5),
          duration: const Duration(minutes: 24),
          appliedIntroSkip: true,
          appliedOutroSkip: false,
          hasSavedResumeBeyondIntro: false,
          hasNextEpisode: true,
          autoPlayNextEpisode: true,
        ),
        VideoSkipTrigger.skipOutroToNext,
      );

      // Last episode -> let outro finish naturally.
      expect(
        evaluateVideoSkipTiming(
          config: cfg,
          position: const Duration(minutes: 23, seconds: 5),
          duration: const Duration(minutes: 24),
          appliedIntroSkip: true,
          appliedOutroSkip: false,
          hasSavedResumeBeyondIntro: false,
          hasNextEpisode: false,
          autoPlayNextEpisode: true,
        ),
        VideoSkipTrigger.none,
      );
    });

    test('WindowsFileExportService saves sanitized PNG screenshots and UTF-8 files cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('mn_export_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final svc = WindowsFileExportService(fallbackDataDir: tempDir.path);
      final png = _makePng(16, 16, 10, 20, 30);
      final shotPath = await svc.saveVideoScreenshot(
        pngBytes: png,
        suggestedBaseName: 'Series:Alpha/Ep*01?01-23',
        customDirectory: p.join(tempDir.path, 'shots'),
      );
      expect(File(shotPath).existsSync(), isTrue);
      expect(await File(shotPath).readAsBytes(), png);
      expect(p.basename(shotPath), startsWith('Series_Alpha_Ep_01_01-23_'));

      final mdPath = p.join(tempDir.path, 'notes', 'book_notes.md');
      await svc.writeUtf8File(mdPath, '# 示例书名\n\n> 摘录内容\n');
      expect(await File(mdPath).readAsString(), contains('摘录内容'));
    });

    testWidgets(
      'VideoPlayerPage exposes screenshot button, subtitle delay controls, hwdec toggle, and per-work skip intro/outro',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: FluentApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              home: VideoPlayerPage(
                entry: _dummyVideoEntry(),
                playlist: const [
                  VideoPlaylistItem(
                    title: '第01集',
                    relativePath: 'SeriesAlpha/ep01.mp4',
                  ),
                  VideoPlaylistItem(
                    title: '第02集',
                    relativePath: 'SeriesAlpha/ep02.mp4',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top bar Screenshot button exists.
        expect(find.byKey(const Key('video_player_screenshot_btn')), findsOneWidget);

        // Open Settings drawer -> check Skip Intro/Outro & HWDec controls.
        await tester.tap(find.byKey(const Key('video_player_settings_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('video_player_skip_section')), findsOneWidget);
        expect(find.byKey(const Key('video_player_hwdec_section')), findsOneWidget);

        // Increase Intro skip by +15s and switch decode mode to Software CPU ('no').
        final introPlus = find.descendant(
          of: find.byKey(const Key('video_player_skip_intro_row')),
          matching: find.text('+15s'),
        );
        await tester.ensureVisible(introPlus);
        await tester.tap(introPlus);
        await tester.pumpAndSettle();

        final swBtn = find.byKey(const Key('video_player_hwdec_no'));
        await tester.ensureVisible(swBtn);
        await tester.tap(swBtn);
        await tester.pumpAndSettle();

        final savedSettings =
            (await container.read(appSettingsProvider.future)).videoPlayerSettings;
        expect(savedSettings.hwdecMode, 'no');
        expect(
          savedSettings.skipConfigForWork('video-series-alpha').introSeconds,
          15,
        );

        // Switch to Subtitles drawer -> test Subtitle Timing Offset (+0.5s & Reset).
        await tester.tap(find.byKey(const Key('vp_settings_subtitles')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('video_player_sub_delay_section')),
          findsOneWidget,
        );
        final plus05 = find.byKey(const Key('video_player_sub_delay_plus_05'));
        await tester.ensureVisible(plus05);
        await tester.tap(plus05);
        await tester.pumpAndSettle();
        expect(find.text('+0.5s'), findsWidgets);
        final delayVal = tester.widget<Text>(
          find.byKey(const Key('video_player_sub_delay_value')),
        );
        expect(delayVal.data, '+0.5s');

        await tester.tap(find.byKey(const Key('video_player_sub_delay_reset')));
        await tester.pumpAndSettle();
        final resetVal = tester.widget<Text>(
          find.byKey(const Key('video_player_sub_delay_value')),
        );
        expect(resetVal.data, '0.0s');
      },
    );
  });

  group('v4.12.0 (3): Reading Notes / Highlights / Bookmarks Export', () {
    test('formats highlights and bookmarks into chapter-ordered Markdown and JSON', () {
      final t1 = DateTime.utc(2026, 12, 1, 10, 0);
      final t2 = DateTime.utc(2026, 12, 2, 14, 30);
      final bookmarks = [
        BookBookmark(
          uuid: 'bm-2',
          mediaItemUuid: 'book-1',
          title: '第二章书签',
          excerpt: '后文摘录段落。',
          pageIndex: 1,
          locatorJson: const ReflowBookLocator(
            chapterIndex: 1,
            blockIndex: 4,
            charOffset: 0,
            isHighlight: false,
          ).toJsonString(),
          createdAt: t2,
          updatedAt: t2,
        ),
        BookBookmark(
          uuid: 'bm-1',
          mediaItemUuid: 'book-1',
          title: '高亮摘录',
          excerpt: '第一行高亮。\n第二行高亮。',
          pageIndex: 0,
          locatorJson: const ReflowBookLocator(
            chapterIndex: 0,
            blockIndex: 2,
            charOffset: 10,
            isHighlight: true,
          ).toJsonString(),
          createdAt: t1,
          updatedAt: t1,
        ),
      ];

      final md = ReadingNotesExporter.formatMarkdown(
        bookTitle: '示例图书 Alpha',
        author: '作者乙',
        bookmarks: bookmarks,
        chapterTitles: const {0: '第一章 · 启程', 1: '第二章 · 远航'},
        isZh: true,
        exportedAt: t2,
      );

      expect(md, contains('# 示例图书 Alpha'));
      expect(md, contains('作者乙'));
      expect(md, contains('高亮 1 · 书签 1'));
      expect(md, contains('## 第一章 · 启程'));
      expect(md, contains('## 第二章 · 远航'));
      // Chapter 1 must appear before Chapter 2 even though bookmarks list was reversed.
      expect(md.indexOf('## 第一章 · 启程'), lessThan(md.indexOf('## 第二章 · 远航')));
      expect(md, contains('> 第一行高亮。\n> 第二行高亮。'));
      expect(md, contains('**[高亮]**'));
      expect(md, contains('**[书签]**'));

      final jsonStr = ReadingNotesExporter.formatJson(
        bookTitle: '示例图书 Alpha',
        author: '作者乙',
        bookmarks: bookmarks,
        chapterTitles: const {0: '第一章 · 启程', 1: '第二章 · 远航'},
        exportedAt: t2,
      );
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(decoded['totalCount'], 2);
      expect(decoded['highlightCount'], 1);
      expect(decoded['bookmarkCount'], 1);
      final items = decoded['items'] as List;
      expect((items[0] as Map)['type'], 'highlight');
      expect((items[0] as Map)['chapterTitle'], '第一章 · 启程');
      expect((items[1] as Map)['type'], 'bookmark');
      expect((items[1] as Map)['chapterTitle'], '第二章 · 远航');
    });

    testWidgets('showReadingNotesExportDialog previews Markdown and copies to clipboard', (tester) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final now = DateTime.utc(2026, 12, 6, 8, 0);
      final sampleBookmarks = [
        BookBookmark(
          uuid: 'bm-ui-1',
          mediaItemUuid: 'book-ui',
          title: '关键段落',
          excerpt: '这是一段导出到剪贴板的测试高亮。',
          pageIndex: 0,
          locatorJson: const ReflowBookLocator(
            chapterIndex: 0,
            blockIndex: 1,
            charOffset: 0,
            isHighlight: true,
          ).toJsonString(),
          createdAt: now,
          updatedAt: now,
        ),
      ];

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Consumer(
              builder: (ctx, ref, _) => Center(
                child: Button(
                  key: const Key('open_export_notes_btn'),
                  onPressed: () => showReadingNotesExportDialog(
                    context: ctx,
                    ref: ref,
                    bookTitle: '示例书籍导出',
                    author: '作者丙',
                    bookmarks: sampleBookmarks,
                    chapterTitles: const {0: '序章'},
                  ),
                  child: const Text('Export'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_export_notes_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reading_notes_export_preview')), findsOneWidget);
      expect(find.textContaining('1 条高亮 · 0 条书签'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reading_notes_copy_md_btn')));
      await tester.pumpAndSettle();

      expect(copiedText, isNotNull);
      expect(copiedText, contains('# 示例书籍导出'));
      expect(copiedText, contains('## 序章'));
      expect(copiedText, contains('> 这是一段导出到剪贴板的测试高亮。'));

      // Allow the success toast auto-dismiss timer (3.2s) to finish cleanly.
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
