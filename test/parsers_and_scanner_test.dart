import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:charset/charset.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/library/book_collections_controller.dart';
import 'package:media_nook/core/errors/app_failure.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/parsers/epub_parser.dart';
import 'package:media_nook/data/parsers/nfo_parser.dart';
import 'package:media_nook/data/parsers/txt_parser.dart';
import 'package:media_nook/data/parsers/zip_random_access_reader.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/data/scanner/video_grouping.dart';
import 'package:media_nook/domain/entities/video_grouping_change.dart';
import 'package:media_nook/domain/datasources/media_file_source.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';

class _InMemoryRandomAccess implements RandomAccessByteSource {
  _InMemoryRandomAccess(this._data);
  final Uint8List _data;
  int rangeReads = 0;

  @override
  int get length => _data.length;

  @override
  Future<Uint8List> readRange(int offset, int length) async {
    rangeReads++;
    if (offset >= _data.length || length <= 0) return Uint8List(0);
    final end = (offset + length).clamp(0, _data.length);
    return Uint8List.sublistView(_data, offset, end);
  }

  @override
  Future<void> close() async {}
}

class _InMemoryCoverStorage implements CoverStorageService {
  final Map<String, Uint8List> store = {};

  @override
  Future<void> clearAllCovers() async => store.clear();

  @override
  Future<int> getCoverCacheSizeBytes() async =>
      store.values.fold<int>(0, (sum, b) => sum + b.length);

  @override
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);

  @override
  Future<void> deleteCover(String cacheKey) async => store.remove(cacheKey);

  @override
  Future<bool> hasCover(String cacheKey) async => store.containsKey(cacheKey);

  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => store[cacheKey];

  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async =>
      store[cacheKey] = bytes;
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

class _FakeMediaFileSource implements MediaFileSource {
  _FakeMediaFileSource(this.files, {Set<String>? unreadableDirs})
      : unreadableDirs = unreadableDirs ?? <String>{};

  /// Map of relativePath -> bytes (directories are inferred from path segments).
  final Map<String, Uint8List> files;
  final Set<String> unreadableDirs;

  @override
  Future<bool> exists(String sourceRoot, String relativePath) async =>
      files.containsKey(relativePath);

  @override
  Future<List<MediaFsEntry>> listDirectory(
    String sourceRoot,
    String relativePath, {
    bool recursive = false,
  }) async {
    if (unreadableDirs.contains(relativePath)) {
      throw Exception('Directory unreadable: $relativePath');
    }
    final prefix = relativePath.isEmpty ? '' : '$relativePath/';
    final seenDirs = <String>{};
    final out = <MediaFsEntry>[];
    final now = DateTime.utc(2026, 1, 1);

    for (final entry in files.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final rest = entry.key.substring(prefix.length);
      if (rest.isEmpty) continue;
      final parts = rest.split('/');
      if (parts.length == 1) {
        out.add(
          MediaFsEntry(
            name: parts.first,
            relativePath: entry.key,
            isDirectory: false,
            size: entry.value.length,
            modifiedAt: now,
          ),
        );
      } else {
        final dirName = parts.first;
        final dirRel = prefix.isEmpty ? dirName : '$prefix$dirName';
        if (seenDirs.add(dirRel)) {
          out.add(
            MediaFsEntry(
              name: dirName,
              relativePath: dirRel,
              isDirectory: true,
              size: 0,
              modifiedAt: now,
            ),
          );
        }
        if (recursive) {
          out.add(
            MediaFsEntry(
              name: parts.last,
              relativePath: entry.key,
              isDirectory: false,
              size: entry.value.length,
              modifiedAt: now,
            ),
          );
        }
      }
    }
    return out;
  }

  @override
  Future<RandomAccessByteSource> openRandomAccess(
    String sourceRoot,
    String relativePath,
  ) async =>
      _InMemoryRandomAccess(files[relativePath] ?? Uint8List(0));

  @override
  Future<Uint8List> readAllBytes(String sourceRoot, String relativePath) async =>
      files[relativePath] ?? Uint8List(0);

  @override
  String resolveNativePath(String sourceRoot, String relativePath) =>
      '$sourceRoot/$relativePath';

  @override
  Future<MediaFsStat> stat(String sourceRoot, String relativePath) async {
    final b = files[relativePath];
    return MediaFsStat(
      exists: b != null,
      isDirectory: false,
      size: b?.length ?? 0,
      modifiedAt: DateTime.utc(2026, 1, 1),
    );
  }
}

Uint8List _buildZipBytes(Map<String, List<int>> entries, {bool compress = true}) {
  final archive = Archive();
  for (final e in entries.entries) {
    final file = compress
        ? ArchiveFile.bytes(e.key, e.value)
        : ArchiveFile.noCompress(e.key, e.value.length, e.value);
    archive.addFile(file);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('ZipRandomAccessReader', () {
    test('reads Central Directory and decompresses individual entries on demand', () async {
      final zipBytes = _buildZipBytes({
        '01.txt': utf8.encode('Hello Stored/Deflated Page 1! ' * 20),
        '02.txt': utf8.encode('Second page payload'),
      });
      final mem = _InMemoryRandomAccess(zipBytes);
      final reader = await ZipRandomAccessReader.open(mem);
      expect(reader.entries.length, 2);

      final e1 = reader.findEntry('01.txt');
      expect(e1, isNotNull);
      final data1 = await reader.readEntryBytes(e1!);
      expect(utf8.decode(data1), 'Hello Stored/Deflated Page 1! ' * 20);

      final e2 = reader.findEntry('02.txt');
      expect(e2, isNotNull);
      expect(utf8.decode(await reader.readEntryBytes(e2!)), 'Second page payload');
      await reader.close();
    });
  });

  group('TxtBookHandle', () {
    test('detects GBK encoding and splits chapters via regex', () async {
      const novel = '''
序章 启程
这是序章正文第一段。
第一章 初遇
少年走进了书店。
第二章 归途
夕阳西下，微风拂面。
''';
      final handle = TxtBookHandle.fromBytes(
        title: '测试小说',
        bytes: Uint8List.fromList(gbk.encode(novel)),
      );
      expect(handle.detectedEncoding, contains('GBK'));
      expect(handle.chapterCount, 3);
      expect(handle.toc.map((t) => t.title).toList(), [
        '序章 启程',
        '第一章 初遇',
        '第二章 归途',
      ]);

      final ch1 = await handle.loadChapter(1);
      expect(ch1.title, '第一章 初遇');
      expect(
        ch1.blocks.whereType<ReflowParagraphBlock>().first.text,
        '少年走进了书店。',
      );
      await handle.close();
    });
  });

  group('EpubBookHandle', () {
    test('parses OPF metadata, NCX TOC, XHTML paragraphs, and cover bytes', () async {
      final coverPng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
      final epubBytes = _buildZipBytes({
        'META-INF/container.xml': utf8.encode('''
<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
'''),
        'OEBPS/content.opf': utf8.encode('''
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>MediaNook Sample Book</dc:title>
    <dc:creator>Antigravity</dc:creator>
    <meta name="cover" content="cover-img"/>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
    <item id="cover-img" href="images/cover.png" media-type="image/png"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="ch1"/>
  </spine>
</package>
'''),
        'OEBPS/toc.ncx': utf8.encode('''
<?xml version="1.0" encoding="utf-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/">
  <navMap>
    <navPoint id="p1" playOrder="1">
      <navLabel><text>Chapter One</text></navLabel>
      <content src="ch1.xhtml"/>
    </navPoint>
  </navMap>
</ncx>
'''),
        'OEBPS/ch1.xhtml': utf8.encode('''
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
  <h1>Chapter One</h1>
  <p>Welcome to pure Flutter EPUB rendering.</p>
  <img src="images/cover.png" alt="Cover"/>
</body>
</html>
'''),
        'OEBPS/images/cover.png': coverPng,
      });

      final coverOut =
          await EpubBookHandle.extractCoverBytes(_InMemoryRandomAccess(epubBytes));
      expect(coverOut, coverPng);

      final handle = await EpubBookHandle.open(_InMemoryRandomAccess(epubBytes));
      expect(handle.title, 'MediaNook Sample Book');
      expect(handle.author, 'Antigravity');
      expect(handle.toc.length, 1);
      expect(handle.toc.first.title, 'Chapter One');

      final ch = await handle.loadChapter(0);
      expect(ch.blocks.whereType<ReflowHeadingBlock>().first.text, 'Chapter One');
      expect(
        ch.blocks.whereType<ReflowParagraphBlock>().first.text,
        'Welcome to pure Flutter EPUB rendering.',
      );
      expect(
        ch.blocks.whereType<ReflowImageBlock>().first.resourcePath,
        'OEBPS/images/cover.png',
      );
      await handle.close();
    });

    test('strips <rt>/<rp> furigana, preserves inline styles & #fragment anchors, supports image spine & detects DRM', () async {
      // 1. Rich HTML + Furigana + Anchors
      final parsed = epubHtmlToBlocks(
        '''
<html><body>
  <h2 align="center">序幕</h2>
  <p>少年发动了<ruby>超電磁砲<rp>(</rp><rt>レールガン</rt><rp>)</rp></ruby>，<b>光芒</b>划破<i>夜空</i>。</p>
  <p style="display:none">隐藏广告</p>
  <h3 id="sec-2">第二节 锚点</h3>
  <ol start="3"><li>第三条规则</li></ol>
</body></html>
''',
        chapterZipPath: 'OEBPS/ch1.xhtml',
      );
      expect(parsed.anchors['sec-2'], 2);
      final h = parsed.blocks[0] as ReflowHeadingBlock;
      expect(h.isCentered, isTrue);

      final p1 = parsed.blocks[1] as ReflowParagraphBlock;
      expect(p1.text, '少年发动了超電磁砲，光芒划破夜空。');
      expect(p1.effectiveRuns.any((r) => r.bold && r.text == '光芒'), isTrue);
      expect(p1.effectiveRuns.any((r) => r.italic && r.text == '夜空'), isTrue);

      final listItem = parsed.blocks[3] as ReflowParagraphBlock;
      expect(listItem.text, '3. 第三条规则');

      // 2. DRM detection (non-font encryption must throw friendly ParserFailure)
      final drmEpub = _buildZipBytes({
        'META-INF/encryption.xml': utf8.encode('''
<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <EncryptedData xmlns="http://www.w3.org/2001/04/xmlenc#">
    <EncryptionMethod Algorithm="http://www.w3.org/2001/04/xmlenc#aes128-cbc"/>
  </EncryptedData>
</encryption>
'''),
        'META-INF/container.xml': utf8.encode('<container/>'),
      });
      await expectLater(
        () => EpubBookHandle.open(_InMemoryRandomAccess(drmEpub)),
        throwsA(
          isA<ParserFailure>().having(
            (e) => e.message,
            'message',
            contains('DRM'),
          ),
        ),
      );

      // 3. TOC #fragment & standalone image spine item
      final illustEpub = _buildZipBytes({
        'META-INF/container.xml': utf8.encode('''
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles>
</container>
'''),
        'OEBPS/content.opf': utf8.encode('''
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Illust Novel</dc:title></metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="illust" href="illust.jpg" media-type="image/jpeg"/>
    <item id="main" href="main.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="illust"/>
    <itemref idref="main"/>
  </spine>
</package>
'''),
        'OEBPS/nav.xhtml': utf8.encode('''
<html xmlns:epub="http://www.idpf.org/2007/ops"><body>
  <nav epub:type="toc"><ol>
    <li><a href="illust.jpg">彩插</a></li>
    <li><a href="main.xhtml#part-b">正篇后半</a></li>
  </ol></nav>
</body></html>
'''),
        'OEBPS/illust.jpg': [1, 2, 3, 4],
        'OEBPS/main.xhtml': utf8.encode('''
<html><body><p>前半段</p><h2 id="part-b">正篇后半</h2><p>后半正文</p></body></html>
'''),
      });

      final h2 = await EpubBookHandle.open(_InMemoryRandomAccess(illustEpub));
      expect(h2.chapterCount, 2);
      expect(h2.toc.length, 2);
      expect(h2.toc[1].anchorId, 'part-b');
      final chIllust = await h2.loadChapter(0);
      expect(chIllust.blocks.single, isA<ReflowImageBlock>());
      final chMain = await h2.loadChapter(1);
      expect(chMain.anchors['part-b'], 1);
      await h2.close();
    });
  });

  group('MediaLibraryScanner (Incremental & Two-Level Recognition)', () {
    test('scans two-level comics, folder-aggregated videos, and soft-deletes missing items', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final covers = _InMemoryCoverStorage();

      final files = <String, Uint8List>{
        // Multi-chapter comic series
        'OnePiece/Ch 10/01.jpg': Uint8List.fromList([1, 2, 3]),
        'OnePiece/Ch 2/01.jpg': Uint8List.fromList([1, 2, 3]),
        // Single-archive comic
        'ShortStory.cbz': _buildZipBytes({'01.jpg': [1, 2, 3]}),
        // PDF comic in comic source
        'MangaVol1.pdf': Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
      };
      final fakeFs = _FakeMediaFileSource(files);

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: fakeFs,
        coverStorage: covers,
        videoThumbnailExtractor: _NoopVideoThumb(),
        sourceRepository: sourceRepo,
      );

      final comicSource = await sourceRepo.addSource(
        name: 'Comics',
        rootPath: 'C:/Comics',
        mediaType: MediaType.comic,
      );

      final r1 = await scanner.scanSource(comicSource.uuid);
      expect(r1.added, 3);
      expect(r1.removed, 0);

      final items = await libraryRepo.watchItemsByType(MediaType.comic).first;
      expect(items.length, 3);

      final pdfComic = items.firstWhere((e) => e.item.title == 'MangaVol1');
      final pdfChapters =
          await libraryRepo.getChaptersForItem(pdfComic.item.uuid);
      expect(pdfChapters.single.containerType, ChapterContainerType.pdf);

      final series = items.firstWhere((e) => e.item.title == 'OnePiece');
      expect(series.item.subType, MediaSubType.comicSeries);
      expect(series.item.unitCount, 2);

      final chapters = await libraryRepo.getChaptersForItem(series.item.uuid);
      expect(chapters.map((c) => c.title).toList(), ['Ch 2', 'Ch 10']);

      // Remove ShortStory.cbz and rescan -> should soft-delete it
      files.remove('ShortStory.cbz');
      final r2 = await scanner.scanSource(comicSource.uuid);
      expect(r2.removed, 1);

      final itemsAfter =
          await libraryRepo.watchItemsByType(MediaType.comic).first;
      expect(itemsAfter.length, 2);
      expect(itemsAfter.any((e) => e.item.title == 'OnePiece'), isTrue);
    });

    test('preserves UUID and reading progress across file move/rename, and protects offline roots/subdirs', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final progressRepo = DriftReadingProgressRepository(db);
      final covers = _InMemoryCoverStorage();

      final payloadA = Uint8List.fromList(utf8.encode('Novel Volume 1 Unique Payload'));
      final payloadB = Uint8List.fromList(utf8.encode('Subfolder Locked Book Payload'));
      final files = <String, Uint8List>{
        'Unsorted/Vol1_OldName.txt': payloadA,
        'LockedDir/SecretBook.txt': payloadB,
      };
      final unreadable = <String>{};
      final fakeFs = _FakeMediaFileSource(files, unreadableDirs: unreadable);

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: fakeFs,
        coverStorage: covers,
        videoThumbnailExtractor: _NoopVideoThumb(),
        sourceRepository: sourceRepo,
      );

      final bookSrc = await sourceRepo.addSource(
        name: 'Books',
        rootPath: 'D:/Books',
        mediaType: MediaType.book,
      );

      await scanner.scanSource(bookSrc.uuid);
      var list = await libraryRepo.watchItemsByType(MediaType.book).first;
      expect(list.length, 2);

      final oldVol1 = list.firstWhere((e) => e.item.title == 'Vol1_OldName');
      await progressRepo.saveProgress(
        mediaItemUuid: oldVol1.item.uuid,
        pageIndex: 4,
        totalPages: 10,
        scrollFraction: 0.5,
        progressRatio: 0.45,
        locatorJson: '{"chapterIndex":4,"block":6,"offset":18}',
      );

      // 1. Move AND rename Vol1_OldName.txt -> Sorted/第一卷 新名.txt
      files.remove('Unsorted/Vol1_OldName.txt');
      files['Sorted/第一卷 新名.txt'] = payloadA;

      // 2. Make LockedDir temporarily unreadable -> SecretBook must NOT be deleted!
      unreadable.add('LockedDir');

      final moveScan = await scanner.scanSource(bookSrc.uuid);
      expect(moveScan.moved, 1);
      expect(moveScan.removed, 0);
      expect(moveScan.failedDirs, ['LockedDir']);

      list = await libraryRepo.watchItemsByType(MediaType.book).first;
      expect(list.length, 2);

      final movedVol1 = list.firstWhere((e) => e.item.title == '第一卷 新名');
      expect(movedVol1.item.uuid, oldVol1.item.uuid);
      expect(movedVol1.item.relativePath, 'Sorted/第一卷 新名.txt');
      expect(movedVol1.progress?.progressRatio, 0.45);

      // 3. Simulate entire drive D:/Books offline -> root unreadable aborts cleanly
      unreadable.add('');
      final offlineScan = await scanner.scanSource(bookSrc.uuid);
      expect(offlineScan.ok, isFalse);
      expect(offlineScan.removed, 0);

      list = await libraryRepo.watchItemsByType(MediaType.book).first;
      expect(list.length, 2);
    });

    test('a new earlier episode preserves the standalone video and checkpoint',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final sources = DriftMediaSourceRepository(db);
      final library = DriftMediaLibraryRepository(db);
      final progress = DriftReadingProgressRepository(db);
      final source = await sources.addSource(
        name: 'Videos',
        rootPath: 'E:/Videos',
        mediaType: MediaType.video,
      );
      final files = {'Example/S01E02.mkv': Uint8List(20)};
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: _FakeMediaFileSource(files),
        coverStorage: _InMemoryCoverStorage(),
        videoThumbnailExtractor: _NoopVideoThumb(),
        sourceRepository: sources,
      );
      await scanner.scanSource(source.uuid);
      final single = (await library.watchItemsByType(MediaType.video).first).single;
      expect(single.item.subType, MediaSubType.videoSingle);
      final id = single.item.uuid;
      final episode = (await library.getChaptersForItem(id)).single;
      await progress.saveProgress(
        mediaItemUuid: id,
        pageIndex: 0,
        totalPages: 1,
        scrollFraction: .42,
        progressRatio: .42,
        locatorJson: '{"positionMs":42000,"durationMs":100000}',
      );
      await library.updateItemShelfStatus(id, ShelfStatus.onHold);
      await library.updateItemUserRating(id, 4);
      files['Example/S01E01.mkv'] = Uint8List(10);
      for (var pass = 0; pass < 2; pass++) {
        expect((await scanner.scanSource(source.uuid)).removed, 0);
        final work = (await library.watchItemsByType(MediaType.video).first).single;
        expect(work.item.uuid, id);
        expect(work.item.subType, MediaSubType.videoCollection);
        expect(work.item.shelfStatus, ShelfStatus.onHold);
        expect(work.item.userRating, 4);
        expect(work.progress!.chapterUuid, episode.uuid);
        expect(work.progress!.pageIndex, 1);
        expect(work.progress!.totalPages, 2);
        expect(work.progress!.progressRatio, closeTo(.71, .001));
        final cp = await progress.getChapterProgress(id, episode.uuid);
        expect(cp!.locatorJson, contains('42000'));
      }
      await progress.saveProgress(
        mediaItemUuid: id,
        chapterUuid: episode.uuid,
        pageIndex: 0,
        totalPages: 1,
        scrollFraction: .60,
        progressRatio: .60,
      );
      expect((await progress.getProgress(id))!.pageIndex, 1);
    });

    test(
      'a renamed locked movie keeps its identity, chapter, progress and link',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final sources = DriftMediaSourceRepository(db);
        final library = DriftMediaLibraryRepository(db);
        final progress = DriftReadingProgressRepository(db);
        final source = await sources.addSource(
          name: 'Videos',
          rootPath: 'E:/Videos',
          mediaType: MediaType.video,
        );
        const a = 'Example/S01E01.mkv';
        const b = 'Example/S01E02.mkv';
        const c = 'Other/clip.mp4';
        final files = {a: Uint8List(10), b: Uint8List(20), c: Uint8List(30)};
        Future<void> scan([VideoGroupingChange? edit]) async {
          final scanner = MediaLibraryScanner(
            db: db,
            fileSource: _FakeMediaFileSource(files),
            coverStorage: _InMemoryCoverStorage(),
            videoThumbnailExtractor: _NoopVideoThumb(),
            sourceRepository: sources,
            groupingChange: edit,
          );
          expect((await scanner.scanSource(source.uuid)).ok, isTrue);
        }

        await scan();
        final original = (await library.watchItemsByType(MediaType.video).first)
            .firstWhere((e) => e.item.relativePath == 'Example');
        final id = original.item.uuid;
        final chapter = (await library.getChaptersForItem(id)).last;
        await scan(
          const VideoGroupingChange(
            series: 'Example',
            assignments: {
              a: VideoAssignment(
                owner: 'Example',
                series: 'Example',
                role: VideoSeriesRole.main,
                title: 'Example',
              ),
              b: VideoAssignment(
                owner: b,
                series: 'Example',
                role: VideoSeriesRole.movie,
                title: 'Detached',
                single: true,
              ),
            },
          ),
        );
        final movie = (await library.watchItemsByType(MediaType.video).first)
            .singleWhere(
              (w) => w.item.videoSeriesRole == VideoSeriesRole.movie,
            );
        await progress.saveProgress(
          mediaItemUuid: movie.item.uuid,
          chapterUuid: chapter.uuid,
          pageIndex: 0,
          totalPages: 1,
          scrollFraction: .42,
          progressRatio: .42,
          locatorJson: '{"positionMs":42000,"durationMs":100000}',
        );
        const renamed = 'Example/S01E02-new.mkv';
        files[renamed] = files.remove(b)!;
        files['Example/S01E03.mkv'] = Uint8List(20)..[0] = 1;
        await scan();
        await scan();
        final work = (await library.watchItemsByType(MediaType.video).first)
            .singleWhere(
              (w) => w.item.videoSeriesRole == VideoSeriesRole.movie,
            );
        expect(work.item.uuid, movie.item.uuid);
        expect(work.item.relativePath, renamed);
        expect(work.item.videoSeriesPath, 'Example');
        expect(work.progress!.locatorJson, contains('42000'));
        expect(
          (await library.getChaptersForItem(movie.item.uuid)).single.uuid,
          chapter.uuid,
        );
        final rules = await VideoGrouping.load(db, source.uuid);
        expect(rules.files[renamed.toLowerCase()]!.owner, renamed);
        expect(rules.files.containsKey(b.toLowerCase()), isFalse);
        files['Example/CopyA.mkv'] = files.remove(renamed)!;
        files['Example/CopyB.mkv'] = Uint8List(20);
        await scan();
        expect(
          (await VideoGrouping.load(
            db,
            source.uuid,
          )).files.containsKey(renamed.toLowerCase()),
          isTrue,
        );
      },
    );

    test('manual grouping survives rescans and preserves checkpoints on merge and reset', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final sources = DriftMediaSourceRepository(db);
      final library = DriftMediaLibraryRepository(db);
      final progress = DriftReadingProgressRepository(db);
      final source = await sources.addSource(
        name: 'Videos',
        rootPath: 'E:/Videos',
        mediaType: MediaType.video,
      );
      const a = 'Example/S01E01.mkv';
      const b = 'Example/S01E02.mkv';
      const c = 'Other/clip.mp4';
      final files = {a: Uint8List(10), b: Uint8List(20), c: Uint8List(30)};
      Future<void> scan([VideoGroupingChange? edit]) async {
        final scanner = MediaLibraryScanner(
          db: db,
          fileSource: _FakeMediaFileSource(files),
          coverStorage: _InMemoryCoverStorage(),
          videoThumbnailExtractor: _NoopVideoThumb(),
          sourceRepository: sources,
          groupingChange: edit,
        );
        expect((await scanner.scanSource(source.uuid)).ok, isTrue);
      }

      await scan();
      final original = (await library.watchItemsByType(MediaType.video).first)
          .firstWhere((e) => e.item.relativePath == 'Example');
      final id = original.item.uuid;
      final chapter = (await library.getChaptersForItem(id)).last;
      await progress.saveProgress(
        mediaItemUuid: id,
        chapterUuid: chapter.uuid,
        pageIndex: 1,
        totalPages: 2,
        scrollFraction: .42,
        progressRatio: .71,
        locatorJson: '{"positionMs":42000,"durationMs":100000}',
      );
      const main = VideoAssignment(
        owner: 'Example',
        series: 'Example',
        role: VideoSeriesRole.main,
        title: 'Example',
        season: 3,
        episode: 5,
      );
      await scan(
        const VideoGroupingChange(
          series: 'Example',
          assignments: {
            a: main,
            b: VideoAssignment(
              owner: b,
              series: 'Example',
              role: VideoSeriesRole.movie,
              title: 'Detached',
              single: true,
            ),
            c: VideoAssignment(
              owner: c,
              series: 'Example',
              role: VideoSeriesRole.spinoff,
              title: 'Other',
              single: true,
            ),
          },
        ),
      );
      await scan();
      final works = await library.watchItemsByType(MediaType.video).first;
      expect(works, hasLength(3));
      expect(works.map((e) => e.item.videoSeriesPath).toSet(), {'Example'});
      final film = works.singleWhere((e) => e.item.title == 'Detached');
      expect(film.progress!.chapterUuid, chapter.uuid);
      expect(film.progress!.locatorJson, contains('42000'));
      expect((await library.getChaptersForItem(id)).single.seasonNumber, 3);
      await scan(
        const VideoGroupingChange(
          series: 'Example',
          assignments: {
            b: VideoAssignment(
              owner: 'Example',
              series: 'Example',
              role: VideoSeriesRole.main,
              title: 'Example',
              season: 3,
              episode: 6,
            ),
          },
        ),
      );
      await scan();
      expect((await library.getChaptersForItem(id)).last.episodeNumber, 6);
      expect((await progress.getProgress(id))!.chapterUuid, chapter.uuid);
      expect(
        await progress.getChapterProgress(film.item.uuid, chapter.uuid),
        isNull,
      );
      await scan(
        const VideoGroupingChange(
          series: 'Example',
          assignments: {
            b: VideoAssignment(
              owner: 'Example',
              series: 'Example',
              role: VideoSeriesRole.main,
              title: 'Example',
              season: 2,
              episode: 1,
            ),
          },
        ),
      );
      expect((await progress.getProgress(id))!.pageIndex, 0);
      expect(
        (await progress.getChapterProgress(id, chapter.uuid))!.pageIndex,
        0,
      );
      await scan(
        const VideoGroupingChange(
          series: 'Example',
          assignments: {},
          reset: true,
        ),
      );
      expect((await progress.getProgress(id))!.pageIndex, 1);
      expect((await VideoGrouping.load(db, source.uuid)).files, isEmpty);
      expect((await library.getChaptersForItem(id)).first.seasonNumber, 1);
      expect((await progress.getProgress(id))!.locatorJson, contains('42000'));
    });

    for (final withChapterId in [true, false]) {
      test(
        'splits and migrates series with legacy chapter ID present: $withChapterId',
        () async {
          final db = AppDatabase.inMemory();
          addTearDown(db.close);
          final sources = DriftMediaSourceRepository(db);
          final library = DriftMediaLibraryRepository(db);
          final progress = DriftReadingProgressRepository(db);
          final source = await sources.addSource(
            name: 'Videos',
            rootPath: 'E:/Videos',
            mediaType: MediaType.video,
          );
          const root = '示例奇幻系列';
          const main = '$root/Season 1/S01E01.mkv';
          const second = '$root/Season 2/S02E01.mkv';
          const spin = '$root/Side Story North/Season 1/S01E01.mkv';
          const movie = '$root/$root！Afterlight.mkv';
          const another = '$root/Movies/Nightfall.mkv';
          final files = <String, Uint8List>{
            for (final path in [main, second, spin, movie, another])
              path: Uint8List(100),
          };
          final unreadable = <String>{};
          final scanner = MediaLibraryScanner(
            db: db,
            fileSource: _FakeMediaFileSource(files, unreadableDirs: unreadable),
            coverStorage: _InMemoryCoverStorage(),
            videoThumbnailExtractor: _NoopVideoThumb(),
            sourceRepository: sources,
          );
          await db
              .into(db.mediaItemsTable)
              .insert(
                MediaItemsTableCompanion.insert(
                  uuid: 'old',
                  sourceUuid: source.uuid,
                  mediaType: 'video',
                  subType: 'video_collection',
                  title: root,
                  relativePath: root,
                  fileModifiedAt: 1,
                  createdAt: 1,
                  updatedAt: 1,
                ),
              );
          for (final entry in [
            main,
            second,
            spin,
            movie,
            another,
          ].asMap().entries) {
            await db
                .into(db.mediaChaptersTable)
                .insert(
                  MediaChaptersTableCompanion.insert(
                    uuid: 'ch-${entry.key}',
                    mediaItemUuid: 'old',
                    title: entry.key == 3 ? '错误匹配的分集' : 'Episode',
                    relativePath: entry.value,
                    containerType: 'video_file',
                    sortIndex: Value(entry.key == 3 ? 5 : 4 - entry.key),
                    seasonNumber: Value(switch (entry.key) {
                      0 || 3 => 1,
                      1 => 2,
                      _ => null,
                    }),
                    episodeNumber: Value(entry.key == 3 ? 12 : null),
                    coverCacheKey: Value(
                      entry.key == 3 ? 'ep_still_ch-3.jpg' : null,
                    ),
                    summary: Value(entry.key == 3 ? '属于正篇的简介' : null),
                    seasonName: Value(
                      entry.key < 2 || entry.key == 3
                          ? null
                          : entry.key == 2
                          ? 'Side Story North'
                          : 'Movies',
                    ),
                    fileModifiedAt: 1,
                    createdAt: 1,
                    updatedAt: 1,
                  ),
                );
          }
          for (final i in [0, 2]) {
            await progress.saveChapterProgress(
              mediaItemUuid: 'old',
              chapterUuid: 'ch-$i',
              pageIndex: i,
              totalPages: 5,
              scrollFraction: .25,
              progressRatio: .25,
              locatorJson: '{"positionMs":25000,"durationMs":100000}',
            );
          }
          // The old player wrote only a work-level checkpoint for this film.
          await progress.saveProgress(
            mediaItemUuid: 'old',
            chapterUuid: withChapterId ? 'ch-3' : null,
            pageIndex: 1,
            totalPages: 5,
            scrollFraction: .42,
            progressRatio: .284,
            locatorJson: '{"positionMs":42000,"durationMs":100000}',
          );
          await library.updateItemShelfStatus('old', ShelfStatus.onHold);

          await scanner.scanSource(source.uuid);
          unreadable.add('$root/Season 1');
          expect(
            (await scanner.scanSource(source.uuid)).failedDirs,
            contains('$root/Season 1'),
          );
          unreadable.clear();
          final works = await library.watchItemsByType(MediaType.video).first;
          expect(works, hasLength(4));
          expect(works.map((e) => e.item.videoSeriesPath).toSet(), {root});
          expect(works.map((e) => e.item.shelfStatus).toSet(), {
            ShelfStatus.onHold,
          });
          final core = works.singleWhere(
            (e) => e.item.videoSeriesRole == VideoSeriesRole.main,
          );
          expect(core.item.uuid, 'old');
          expect(core.progress!.chapterUuid, 'ch-0');
          expect(
            (await library.getChaptersForItem('old'))
                .map((c) => c.seasonNumber),
            [1, 2],
          );
          final side =
              (await library
                      .watchItemsByType(MediaType.video, searchQuery: 'North')
                      .first)
                  .single;
          expect(side.item.videoSeriesRole, VideoSeriesRole.spinoff);
          expect(side.progress!.chapterUuid, 'ch-2');
          expect(
            (await library.getChaptersForItem(side.item.uuid)).single.uuid,
            'ch-2',
          );
          expect(await progress.getChapterProgress('old', 'ch-2'), isNull);
          final film =
              (await library
                      .watchItemsByType(
                        MediaType.video,
                        searchQuery: 'Afterlight',
                      )
                      .first)
                  .single;
          expect(film.item.subType, MediaSubType.videoSingle);
          expect(film.item.videoSeriesRole, VideoSeriesRole.movie);
          final filmChapter = (await library.getChaptersForItem(film.item.uuid))
              .single;
          expect(filmChapter.uuid, 'ch-3');
          expect(filmChapter.title, '$root！Afterlight');
          expect(filmChapter.seasonNumber, isNull);
          expect(filmChapter.episodeNumber, isNull);
          expect(filmChapter.summary, isNull);
          expect(filmChapter.coverCacheKey, isNull);
          expect(film.progress!.locatorJson, contains('42000'));
          expect(film.progress!.pageIndex, 0);
          expect(film.progress!.totalPages, 1);
          // A player that was open before the scan can still flush its old playlist.
          await progress.saveProgress(
            mediaItemUuid: 'old',
            chapterUuid: 'ch-2',
            pageIndex: 2,
            totalPages: 5,
            scrollFraction: .55,
            progressRatio: .51,
            locatorJson: '{"positionMs":55000,"durationMs":100000}',
          );
          expect(
            (await progress.getProgress(side.item.uuid))!.locatorJson,
            contains('55000'),
          );
          expect((await progress.getProgress('old'))!.chapterUuid, 'ch-0');
          await library.updateItemShelfStatus(
            side.item.uuid,
            ShelfStatus.completed,
          );
          files['$root/Movies/Later.mkv'] = Uint8List(50);
          await scanner.scanSource(source.uuid);
          final again = await library.watchItemsByType(MediaType.video).first;
          expect(again, hasLength(5));
          expect(
            again
                .singleWhere((e) => e.item.uuid == side.item.uuid)
                .item
                .shelfStatus,
            ShelfStatus.completed,
          );
          expect(
            again
                .singleWhere((e) => e.item.uuid == film.item.uuid)
                .progress!
                .locatorJson,
            contains('42000'),
          );
          expect(
            again.singleWhere((e) => e.item.title == 'Later').item.shelfStatus,
            ShelfStatus.unread,
          );
        },
      );
    }

    test('parses Kodi NFO metadata and prioritizes sidecar posters for movie folders & TV shows', () async {
      // Unit check on parseNfo with trailing Kodi URL and modern <ratings>
      final sampleNfo = parseNfo(
        Uint8List.fromList(
          utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<movie>
  <title>星际穿越</title>
  <originaltitle>Interstellar</originaltitle>
  <year>2014</year>
  <ratings>
    <rating name="imdb" default="true"><value>8.7</value></rating>
  </ratings>
  <plot>穿越虫洞寻找人类新家园。</plot>
</movie>
https://www.themoviedb.org/movie/157336
'''),
        ),
      );
      expect(sampleNfo, isNotNull);
      expect(sampleNfo!.title, '星际穿越');
      expect(sampleNfo.originalTitle, 'Interstellar');
      expect(sampleNfo.year, 2014);
      expect(sampleNfo.rating, 8.7);
      expect(sampleNfo.plot, '穿越虫洞寻找人类新家园。');

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final covers = _InMemoryCoverStorage();

      final moviePosterBytes = Uint8List.fromList([10, 20, 30, 40]);
      final tvPosterBytes = Uint8List.fromList([50, 60, 70, 80]);
      final epThumbBytes = Uint8List.fromList([90, 91, 92]);

      final files = <String, Uint8List>{
        // Movie folder holding 1 video + movie.nfo + poster.jpg -> merges into videoSingle
        'Interstellar (2014)/Interstellar.1080p.mkv': Uint8List.fromList([1, 2, 3, 4]),
        'Interstellar (2014)/movie.nfo': Uint8List.fromList(
          utf8.encode('''
<movie>
  <title>星际穿越</title>
  <originaltitle>Interstellar</originaltitle>
  <premiered>2014-11-07</premiered>
  <rating>8.7</rating>
  <plot>虫洞与五维空间。</plot>
</movie>
'''),
        ),
        'Interstellar (2014)/poster.jpg': moviePosterBytes,

        // Multi-episode TV show folder + tvshow.nfo + poster.jpg + episode thumb
        'SeriesAlpha/tvshow.nfo': Uint8List.fromList(
          utf8.encode('''
<tvshow>
  <title>示例番剧甲</title>
  <originaltitle>SeriesAlpha</originaltitle>
  <year>2023</year>
  <rating>9.4</rating>
  <plot>示例剧情简介。</plot>
</tvshow>
'''),
        ),
        'SeriesAlpha/poster.jpg': tvPosterBytes,
        'SeriesAlpha/S01E01.mkv': Uint8List.fromList([5, 6, 7]),
        'SeriesAlpha/S01E01-thumb.jpg': epThumbBytes,
        'SeriesAlpha/S01E02.mkv': Uint8List.fromList([8, 9, 10]),
      };

      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: _FakeMediaFileSource(files),
        coverStorage: covers,
        videoThumbnailExtractor: _NoopVideoThumb(),
        sourceRepository: sourceRepo,
      );

      final vidSrc = await sourceRepo.addSource(
        name: 'Videos',
        rootPath: 'E:/Videos',
        mediaType: MediaType.video,
      );
      await scanner.scanSource(vidSrc.uuid);

      final videos = await libraryRepo.watchItemsByType(MediaType.video).first;
      expect(videos.length, 2);

      final movie = videos.firstWhere((v) => v.item.title == '星际穿越');
      expect(movie.item.subType, MediaSubType.videoSingle);
      expect(movie.item.relativePath, 'Interstellar (2014)/Interstellar.1080p.mkv');
      expect(movie.item.year, 2014);
      expect(movie.item.rating, 8.7);
      expect(movie.item.originalTitle, 'Interstellar');
      expect(movie.item.summary, '虫洞与五维空间。');
      expect(movie.item.coverCacheKey, startsWith('art_'));
      expect(await covers.readCoverBytes(movie.item.coverCacheKey!), moviePosterBytes);

      // Search by originalTitle should also hit!
      final searchHits = await libraryRepo
          .watchItemsByType(MediaType.video, searchQuery: 'interstellar')
          .first;
      expect(searchHits.length, 1);

      final tv = videos.firstWhere((v) => v.item.title == '示例番剧甲');
      expect(tv.item.subType, MediaSubType.videoCollection);
      expect(tv.item.unitCount, 2);
      expect(tv.item.year, 2023);
      expect(tv.item.rating, 9.4);
      expect(await covers.readCoverBytes(tv.item.coverCacheKey!), tvPosterBytes);

      final episodes = await libraryRepo.getChaptersForItem(tv.item.uuid);
      expect(episodes.length, 2);
      expect(episodes.first.coverCacheKey, startsWith('ep_art_'));
      expect(await covers.readCoverBytes(episodes.first.coverCacheKey!), epThumbBytes);
    });
  });

  group('Book Collections (Light Novel Multi-Volume Grouping)', () {
    test('suggestCollectionTitle extracts common series prefix cleanly', () {
      expect(
        suggestCollectionTitle(['测试系列 第01卷', '测试系列 第02卷', '测试系列 第10卷']),
        '测试系列',
      );
      expect(
        suggestCollectionTitle(['Re:Zero Vol.1', 'Re:Zero Vol.2']),
        'Re:Zero',
      );
    });

    test('creates, appends, renames, removes volume, and dissolves collection', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final sourceRepo = DriftMediaSourceRepository(db);
      final libraryRepo = DriftMediaLibraryRepository(db);
      final colRepo = DriftBookCollectionRepository(db);
      final covers = _InMemoryCoverStorage();

      final files = <String, Uint8List>{
        '测试系列 第10卷.txt': Uint8List.fromList(utf8.encode('Vol 10')),
        '测试系列 第2卷.txt': Uint8List.fromList(utf8.encode('Vol 2')),
        '测试系列 第1卷.txt': Uint8List.fromList(utf8.encode('Vol 1')),
      };
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: _FakeMediaFileSource(files),
        coverStorage: covers,
        videoThumbnailExtractor: _NoopVideoThumb(),
        sourceRepository: sourceRepo,
      );

      final bookSrc = await sourceRepo.addSource(
        name: 'Light Novels',
        rootPath: 'C:/Books',
        mediaType: MediaType.book,
      );
      await scanner.scanSource(bookSrc.uuid);

      final books = await libraryRepo.watchItemsByType(MediaType.book).first;
      expect(books.length, 3);

      // Group Vol 10 + Vol 1 first -> should naturally sort Vol 1 before Vol 10
      final v10 = books.firstWhere((b) => b.item.title.contains('10'));
      final v1 = books.firstWhere((b) => b.item.title.contains('第1卷'));
      final v2 = books.firstWhere((b) => b.item.title.contains('第2卷'));

      final col = await colRepo.createCollection(
        title: '测试系列',
        mediaItemUuids: [v10.item.uuid, v1.item.uuid],
      );

      var allCols = await colRepo.watchCollections().first;
      expect(allCols.length, 1);
      expect(allCols.first.items.map((e) => e.item.title).toList(), [
        '测试系列 第1卷',
        '测试系列 第10卷',
      ]);

      // Append Vol 2 & rename
      await colRepo.addBooksToCollection(
        collectionUuid: col.uuid,
        mediaItemUuids: [v2.item.uuid],
      );
      await colRepo.renameCollection(
        collectionUuid: col.uuid,
        newTitle: '系列重命名',
      );
      final updated = await colRepo.watchCollectionByUuid(col.uuid).first;
      expect(updated?.collection.title, '系列重命名');
      expect(updated?.volumeCount, 3);

      // Remove one volume
      await colRepo.removeBookFromCollection(
        collectionUuid: col.uuid,
        mediaItemUuid: v2.item.uuid,
      );
      final afterRemove = await colRepo.watchCollectionByUuid(col.uuid).first;
      expect(afterRemove?.volumeCount, 2);

      // Dissolve collection
      await colRepo.softDeleteCollection(col.uuid);
      allCols = await colRepo.watchCollections().first;
      expect(allCols, isEmpty);
    });
  });

  group('EPUB Rich CSS, Inline Images, Circular Badges, Tables & Vertical-RL', () {
    test(
        'resolves external CSS, inline chibi images, giant font-size, circular colored badge, and vertical-rl credits',
        () {
      const css = '''
        .no-indent { text-indent: 0; font-weight: bold; }
        .bang { font-size: 2.8em; font-weight: bold; }
        .vol-row { margin-left: 18%; text-indent: 0; }
        .vol-num { color: #f26500; font-size: 2.6em; font-weight: bold; }
        .circle-badge {
          margin-left: 18%;
          width: 6em;
          background-color: #f26500;
          border-radius: 50%;
          text-align: center;
        }
        .credits { writing-mode: vertical-rl; }
        .pink { color: #ff0066; font-weight: bold; }
      ''';

      const html = '''
      <html>
        <head><link rel="stylesheet" href="../Styles/title.css"/></head>
        <body>
          <p class="no-indent">为美好的</p>
          <p class="no-indent"><img src="../Images/megumin.png"/>世界献上</p>
          <p class="no-indent">祝福<span class="bang">!</span></p>
          <p class="vol-row"><span class="vol-num">1</span><img src="../Images/darkness.png"/></p>
          <div class="circle-badge">
            <p>啊<br/>呵，<br/>没用的</p>
          </div>
          <div class="credits">
            <p><span class="pink">暁</span>なつめ</p>
            <p>三嶋くろね</p>
          </div>
        </body>
      </html>
      ''';

      final parsed = epubHtmlToBlocks(
        html,
        chapterZipPath: 'OEBPS/Text/title.xhtml',
        externalStylesheets: const [css],
      );

      // 1. "为美好的" has explicit zero indent
      final b0 = parsed.blocks[0] as ReflowParagraphBlock;
      expect(b0.text, '为美好的');
      expect(b0.boxStyle?.noFirstLineIndent, isTrue);

      // 2. Inline image + "世界献上" stays in ONE paragraph block
      final b1 = parsed.blocks[1] as ReflowParagraphBlock;
      expect(b1.effectiveRuns.first.isInlineImage, isTrue);
      expect(b1.effectiveRuns.first.inlineImagePath, 'OEBPS/Images/megumin.png');
      expect(b1.text, contains('世界献上'));

      // 3. Giant "!" has scaled font size (~2.8x)
      final b2 = parsed.blocks[2] as ReflowParagraphBlock;
      final bangRun = b2.effectiveRuns.last;
      expect(bangRun.text, '!');
      expect(bangRun.effectiveScale, closeTo(2.8, 0.05));

      // 4. Orange "1" + inline Darkness image + left margin ratio 18%
      final b3 = parsed.blocks[3] as ReflowParagraphBlock;
      expect(b3.boxStyle?.leftMarginRatio, closeTo(0.18, 0.01));
      expect(b3.effectiveRuns.first.textColorArgb, 0xFFF26500);
      expect(b3.effectiveRuns.last.isInlineImage, isTrue);

      // 5. Circular orange badge keeps all 3 `<br/>` lines unified inside one circle
      final b4 = parsed.blocks[4] as ReflowParagraphBlock;
      expect(b4.boxStyle?.isCircularBadge, isTrue);
      expect(b4.boxStyle?.backgroundColorArgb, 0xFFF26500);
      expect(b4.text, '啊\n呵，\n没用的');

      // 6. `vertical-rl` credits become a right-aligned 2-column table (rightmost = 暁なつめ)
      final b5 = parsed.blocks[5] as ReflowTableBlock;
      expect(b5.align, ReflowBlockAlign.right);
      expect(b5.rows.single.length, 2);
      final rightCol = b5.rows.single[1].blocks.single as ReflowParagraphBlock;
      expect(rightCol.effectiveRuns.first.text, '暁');
      expect(rightCol.effectiveRuns.first.textColorArgb, 0xFFFF0066);
    });
  });
}
