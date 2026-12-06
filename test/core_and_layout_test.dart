import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Color, Locale, Size;

import 'package:charset/charset.dart' show shiftJis;
import 'package:enough_convert/enough_convert.dart';
import 'package:flutter/painting.dart' show TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:media_nook/application/book_reader/reflow_paginator.dart';
import 'package:media_nook/application/book_reader/reflow_typography.dart';
import 'package:media_nook/application/comic_reader/double_page_layout.dart';
import 'package:media_nook/core/utils/lru_cache.dart';
import 'package:media_nook/core/utils/natural_sort.dart';
import 'package:media_nook/core/utils/text_encoding.dart';
import 'package:media_nook/core/utils/video_title_cleaner.dart';
import 'package:media_nook/data/datasources/remote/video_scraper_client.dart';
import 'package:media_nook/data/parsers/nfo_parser.dart';
import 'package:media_nook/domain/entities/reader_settings.dart';
import 'package:media_nook/domain/entities/reflow_book.dart';
import 'package:media_nook/domain/entities/video_scrape_result.dart';
import 'package:media_nook/presentation/windows/widgets/anchored_list.dart';
import 'package:fluent_ui/fluent_ui.dart' show FluentApp, SizedBox, Text;

void main() {
  group('naturalCompare & Chinese Numerals', () {
    test('orders numbered chapters naturally across Latin and Arabic digits', () {
      final list = ['第10话', '第2话', '第1话', 'Chapter 12', 'Chapter 3', 'Chapter 2'];
      list.sort(naturalCompare);
      expect(
        list,
        ['Chapter 2', 'Chapter 3', 'Chapter 12', '第1话', '第2话', '第10话'],
      );
    });

    test('parses counted Chinese numerals while leaving non-counted titles intact', () {
      expect(parseChineseNumber('十二'), 12);
      expect(parseChineseNumber('一百零五'), 105);
      expect(parseChineseNumber('二〇二四'), 2024);

      final volumes = ['第十卷', '第二卷', '第一卷', '第十二卷', '第三卷'];
      expect(
        sortedNaturally(volumes, (s) => s),
        ['第一卷', '第二卷', '第三卷', '第十卷', '第十二卷'],
      );

      // Non-counting Chinese numerals in titles must stay plain text
      final titles = ['七星传', '一剑天下', '三界录'];
      final sortedTitles = sortedNaturally(titles, (s) => s);
      expect(sortedTitles.toSet(), titles.toSet());
      expect(naturalCompare('第二话', '第十话'), lessThan(0));
    });

    test('handles fullwidth digits and leading zero tie-breaking deterministically', () {
      final list = ['Vol １０', 'Vol ２', 'Vol 02'];
      final out = sortedNaturally(list, (s) => s);
      expect(out.last, 'Vol １０');
      expect(naturalCompare('02', '2'), isNonZero);
    });
  });

  group('LruCache', () {
    test('evicts least-recently used entries by count and weight', () {
      final evicted = <String>[];
      final cache = LruCache<String, int>(
        maxEntries: 3,
        maxWeight: 10,
        weightOf: (v) => v,
        onEvict: (k, _) => evicted.add(k),
      );
      cache.put('a', 4);
      cache.put('b', 4);
      expect(cache.get('a'), 4); // touch 'a' so 'b' becomes oldest
      cache.put('c', 4); // total weight 12 -> evicts 'b'
      expect(evicted, ['b']);
      expect(cache.containsKey('a'), isTrue);
      expect(cache.containsKey('c'), isTrue);
    });
  });

  group('TextEncodingDetector (UTF-8 / UTF-16 / GBK / Big5 / Shift-JIS)', () {
    test('decodes UTF-8, UTF-16 LE BOM, GBK Simplified, and Big5 Traditional Chinese', () {
      const simplified = '第一章 风起云涌\n少年站在山巅，望向远方的大海与天空。';
      const traditional =
          '第一章 風起雲湧\n少年站在山巔，望向遠方的大海與天空，心中湧起無限劍意與豪情。';

      final utf8Res = TextEncodingDetector.decodeBytes(
        Uint8List.fromList(utf8.encode(simplified)),
      );
      expect(utf8Res.text, simplified);
      expect(utf8Res.encodingName, 'UTF-8');

      // UTF-16 LE with BOM
      final utf16Bytes = <int>[0xFF, 0xFE];
      for (final cu in simplified.codeUnits) {
        utf16Bytes.add(cu & 0xFF);
        utf16Bytes.add((cu >> 8) & 0xFF);
      }
      final utf16Res =
          TextEncodingDetector.decodeBytes(Uint8List.fromList(utf16Bytes));
      expect(utf16Res.text, simplified);
      expect(utf16Res.encodingName, 'UTF-16 LE');

      // GBK encoded Simplified Chinese
      const gbkCodec = GbkCodec(allowInvalid: true);
      final gbkBytes = Uint8List.fromList(gbkCodec.encode(simplified));
      final gbkRes = TextEncodingDetector.decodeBytes(gbkBytes);
      expect(gbkRes.text, simplified);
      expect(gbkRes.encoding, TextEncoding.gbk);

      // Big5 encoded Traditional Chinese
      const big5Codec = Big5Codec(allowInvalid: true);
      final big5Bytes = Uint8List.fromList(big5Codec.encode(traditional));
      final big5Res = TextEncodingDetector.decodeBytes(big5Bytes);
      expect(big5Res.text, traditional);
      expect(big5Res.encoding, TextEncoding.big5);
      expect(big5Res.encodingName, 'Big5');
    });

    test('decodes non-UTF8 GBK, Big5, and Shift-JIS ZIP entry filenames', () {
      const gbkCodec = GbkCodec(allowInvalid: true);
      const big5Codec = Big5Codec(allowInvalid: true);

      const zhName = '漫画第一卷/第01页.jpg';
      expect(
        TextEncodingDetector.decodeZipFilename(
          Uint8List.fromList(gbkCodec.encode(zhName)),
          isUtf8FlagSet: false,
        ),
        zhName,
      );

      const twName = '漫畫第一集/風雲再起01.jpg';
      expect(
        TextEncodingDetector.decodeZipFilename(
          Uint8List.fromList(big5Codec.encode(twName)),
          isUtf8FlagSet: false,
        ),
        twName,
      );

      const jpName = 'コミック第1巻/ページ01.png';
      expect(
        TextEncodingDetector.decodeZipFilename(
          Uint8List.fromList(shiftJis.encode(jpName)),
          isUtf8FlagSet: false,
        ),
        jpName,
      );
    });
  });

  group('ReflowPaginator & (Chapter, Block, Offset) Locator', () {
    ReflowTypography makeType(double fontSize) => ReflowTypography(
          baseStyle: const TextStyle(color: Color(0xFF222222)),
          quoteColor: const Color(0xFF666666),
          fontSize: fontSize,
          lineHeight: 1.6,
          locale: const Locale('zh', 'CN'),
        );

    test('paginates whole blocks into line windows and preserves locator across font resize', () {
      final blocks = <ReflowBlock>[
        const ReflowHeadingBlock(text: '第一章 星海启航', level: 2),
        for (var i = 0; i < 8; i++)
          ReflowParagraphBlock(
            text: '第${i + 1}段正文：'
                '在漫长的岁月里，星辰大海始终吸引着无数旅人踏上未知的航程，跨越星系与迷雾。' *
                3,
          ),
      ];

      final smallType = makeType(16);
      final pagesSmall = ReflowPaginator.paginateSync(
        blocks: blocks,
        type: smallType,
        content: const Size(380, 320),
      );
      expect(pagesSmall.length, greaterThan(2));

      // Pick page 2's anchor (blockIndex, charOffset)
      final anchorPage = pagesSmall[2];
      final blockIdx = anchorPage.firstBlock;
      final charOffset = anchorPage.firstOffset;

      // Increase font size to 24 and change viewport size -> locate same reading spot
      final largeType = makeType(24);
      final pagesLarge = ReflowPaginator.paginateSync(
        blocks: blocks,
        type: largeType,
        content: const Size(340, 300),
      );
      expect(pagesLarge.length, greaterThan(pagesSmall.length));

      final restoredIdx = ReflowPaginator.pageIndexForLocator(
        pagesLarge,
        blockIdx,
        charOffset,
      );
      final restoredPage = pagesLarge[restoredIdx];
      expect(restoredPage.firstBlock, lessThanOrEqualTo(blockIdx));
      if (restoredPage.firstBlock == blockIdx) {
        expect(restoredPage.firstOffset, lessThanOrEqualTo(charOffset));
      }

      // Also verify scroll offset <-> locator round-trip
      final metrics = ReflowPaginator.measureScrollMetrics(
        blocks: blocks,
        type: smallType,
        columnWidth: 500,
      );
      final targetY = ReflowPaginator.scrollOffsetForLocator(
        metrics,
        blockIdx,
        charOffset,
      );
      final roundTrip = ReflowPaginator.locatorForScrollOffset(metrics, targetY);
      expect(roundTrip.blockIndex, blockIdx);
    });

    test('ReflowBookLocator serializes and parses both new and legacy formats', () {
      const loc = ReflowBookLocator(
        chapterIndex: 3,
        blockIndex: 12,
        charOffset: 48,
        readSeconds: 8280,
      );
      final encoded = loc.toJsonString(currentSubPage: 5);
      final parsed = ReflowBookLocator.fromSaved(
        locatorJson: encoded,
        fallbackChapter: 0,
      );
      expect(parsed.chapterIndex, 3);
      expect(parsed.blockIndex, 12);
      expect(parsed.charOffset, 48);
      expect(parsed.readSeconds, 8280);

      final legacy = ReflowBookLocator.fromSaved(
        locatorJson: '{"chapterIndex":2,"subPage":4}',
        fallbackChapter: 0,
      );
      expect(legacy.chapterIndex, 2);
      expect(legacy.legacySubPage, 4);
      expect(legacy.blockIndex, 0);
      expect(legacy.readSeconds, 0);

      // Weighted book progress: short front-matter (500) vs huge chapter (9500)
      final weighted = computeWeightedBookProgress(
        chapterWeights: const [500, 9500],
        chapterCount: 2,
        chapterIndex: 1,
        intraChapterRatio: 0.0,
      );
      expect(weighted, closeTo(0.05, 0.001));

      // Custom reader color theme round-trip serialization
      const customTheme = CustomReaderTheme(
        id: 'mint-1',
        name: '薄荷绿',
        backgroundArgb: 0xFFDCEFE2,
        foregroundArgb: 0xFF1A2E22,
      );
      final settings = const ReflowReaderSettings(
        savedCustomThemes: [customTheme],
      ).selectCustomTheme(customTheme);
      final restored = ReflowReaderSettings.fromJson(settings.toJson());
      expect(restored.customBackgroundArgb, 0xFFDCEFE2);
      expect(restored.customForegroundArgb, 0xFF1A2E22);
      expect(restored.activeCustomThemeId, 'mint-1');
      expect(restored.savedCustomThemes.single.name, '薄荷绿');
    });
  });

  group('AnchoredList (Bidirectional Webtoon Viewport)', () {
    testWidgets('opens directly at middle index without measuring all prior items and jumps accurately', (tester) async {
      final builtIndices = <int>{};
      final controller = AnchoredListController();
      int? reportedTop;

      await tester.pumpWidget(
        FluentApp(
          home: AnchoredList(
            itemCount: 200,
            initialIndex: 90,
            controller: controller,
            onTopIndexChanged: (top) => reportedTop = top,
            itemBuilder: (context, index) {
              builtIndices.add(index);
              return SizedBox(
                height: 180 + (index % 3) * 40,
                child: Text('Strip $index'),
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(controller.topIndex, 90);
      expect(builtIndices.contains(90), isTrue);
      // Early items far above the anchor were never laid out!
      expect(builtIndices.contains(0), isFalse);

      controller.jumpTo(145);
      await tester.pump();
      expect(controller.topIndex, 145);
      expect(reportedTop, 145);
      expect(find.text('Strip 145'), findsOneWidget);
    });

    testWidgets(
      'scrolls smoothly upward and downward from middle anchor without false start/end detection',
      (tester) async {
        final controller = AnchoredListController();

        await tester.pumpWidget(
          FluentApp(
            home: SizedBox(
              width: 600,
              height: 600,
              child: AnchoredList(
                itemCount: 40,
                initialIndex: 20,
                controller: controller,
                itemBuilder: (context, index) => SizedBox(
                  height: 300,
                  child: Text('Strip $index'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(controller.topIndex, 20);
        expect(controller.isAtStart, isFalse);
        expect(controller.isAtEnd, isFalse);

        // Two rapid upward scroll steps should accumulate cleanly past index 20.
        controller.scrollBy(-320);
        controller.scrollBy(-320);
        await tester.pumpAndSettle();
        expect(controller.topIndex, lessThan(20));
        expect(controller.isAtStart, isFalse);

        // Two rapid downward scroll steps should move back down cleanly.
        final afterUp = controller.topIndex;
        controller.scrollByViewport(0.82);
        controller.scrollByViewport(0.82);
        await tester.pumpAndSettle();
        expect(controller.topIndex, greaterThan(afterUp));
      },
    );
  });

  group('ComicSpreadLayout', () {
    test('supports RTL manga ordering, separate cover page, and auto wide-spread', () {
      final spreads = ComicSpreadLayout.buildSpreads(
        pageCount: 6,
        separateCoverPage: true,
        autoSingleWideSpread: true,
        isRtl: true,
        isWidePage: (idx) => idx == 2,
      );

      expect(spreads.length, 5);
      expect(spreads[0].isSingle, isTrue);
      expect(spreads[0].singlePageIndex, 0);

      expect(spreads[1].isSingle, isTrue);
      expect(spreads[1].singlePageIndex, 1);

      expect(spreads[2].isSingle, isTrue);
      expect(spreads[2].singlePageIndex, 2);

      expect(spreads[3].isSingle, isFalse);
      expect(spreads[3].rightPageIndex, 3);
      expect(spreads[3].leftPageIndex, 4);
      expect(spreads[3].primaryPageIndex, 3);

      expect(spreads[4].isSingle, isTrue);
      expect(spreads[4].singlePageIndex, 5);

      expect(ComicSpreadLayout.findSpreadIndexForPage(spreads, 4), 3);
      expect(ComicSpreadLayout.findSpreadIndexForPage(spreads, 3), 3);
    });

    test('supports LTR ordering without cover offset', () {
      final spreads = ComicSpreadLayout.buildSpreads(
        pageCount: 4,
        separateCoverPage: false,
        autoSingleWideSpread: true,
        isRtl: false,
        isWidePage: (_) => false,
      );
      expect(spreads.length, 2);
      expect(spreads[0].leftPageIndex, 0);
      expect(spreads[0].rightPageIndex, 1);
      expect(spreads[1].leftPageIndex, 2);
      expect(spreads[1].rightPageIndex, 3);
    });
  });

  group('Video Scraper Cleaner, Settings & NFO Export', () {
    test('cleans movie, series, and fansub anime filenames accurately', () {
      final m1 = cleanVideoTitleForScrape('SampleMovie.2010.1080p.BluRay.x265.mkv');
      expect(m1.query, 'SampleMovie');
      expect(m1.year, 2010);

      final m2 = cleanVideoTitleForScrape('[SubGroup][示例番剧][01][1080p][Ma10p].mkv');
      expect(m2.query, '示例番剧');
      expect(m2.year, isNull);

      final m3 = cleanVideoTitleForScrape('示例剧集 (2013) S01E01 简日双语.mp4');
      expect(m3.query, '示例剧集');
      expect(m3.year, 2013);

      final m4 = cleanVideoTitleForScrape('2012.mkv');
      expect(m4.query, '2012');
    });

    test('round-trips VideoScraperSettings and generated Kodi NFO XML', () {
      const settings = VideoScraperSettings(
        tmdbApiKey: 'test_key_123',
        preferredSource: VideoScraperSource.tmdb,
        tmdbApiBaseUrl: 'https://proxy.example.com/3',
        httpProxy: 'http://127.0.0.1:7890',
        exportNfoAndPoster: true,
      );
      final restored = VideoScraperSettings.fromJson(settings.toJson());
      expect(restored.tmdbApiKey, 'test_key_123');
      expect(restored.preferredSource, VideoScraperSource.tmdb);
      expect(restored.effectiveTmdbApiBase, 'https://proxy.example.com/3');
      expect(restored.httpProxy, 'http://127.0.0.1:7890');
      expect(restored.exportNfoAndPoster, isTrue);

      const candidate = VideoScrapeCandidate(
        provider: 'tmdb',
        providerId: '27205',
        mediaKind: 'movie',
        title: '示例影片甲',
        originalTitle: 'SampleMovie',
        year: 2010,
        rating: 8.4,
        summary: 'A sample movie synopsis & overview.',
      );
      final xml = buildNfoXml(candidate, isCollection: false);
      final parsed = parseNfo(Uint8List.fromList(utf8.encode(xml)));
      expect(parsed, isNotNull);
      expect(parsed!.root, 'movie');
      expect(parsed.title, '示例影片甲');
      expect(parsed.originalTitle, 'SampleMovie');
      expect(parsed.year, 2010);
      expect(parsed.rating, closeTo(8.4, 0.01));
      expect(parsed.plot, 'A sample movie synopsis & overview.');
    });
  });
}
