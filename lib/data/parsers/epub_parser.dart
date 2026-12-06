import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/lru_cache.dart';
import '../../core/utils/text_encoding.dart';
import '../../domain/datasources/media_file_source.dart';
import '../../domain/entities/reflow_book.dart';
import 'epub_css.dart';
import 'zip_random_access_reader.dart';

const Set<String> _allowedFontObfuscationAlgorithms = {
  'http://www.idpf.org/2008/embedding',
  'http://ns.adobe.com/pdf/enc#rc',
};

const Set<String> _skippedHtmlTags = {
  'script',
  'style',
  'head',
  'title',
  'template',
  'noscript',
  'rt',
  'rp',
  'audio',
  'video',
  'iframe',
  'object',
  'embed',
  'math',
  'canvas',
  'map',
  'link',
  'meta',
  'base',
  'input',
  'select',
  'textarea',
  'button',
};

const Set<String> _blockContainerTags = {
  'p',
  'div',
  'section',
  'article',
  'aside',
  'header',
  'footer',
  'main',
  'nav',
  'figure',
  'figcaption',
  'li',
  'dd',
  'dt',
  'ul',
  'ol',
  'dl',
  'address',
  'center',
  'body',
  'html',
  'form',
  'fieldset',
  'details',
  'summary',
  'caption',
  'blockquote',
  'pre',
  'hgroup',
};

const Map<String, int> _headingLevels = {
  'h1': 1,
  'h2': 2,
  'h3': 3,
  'h4': 4,
  'h5': 5,
  'h6': 6,
};

class _SpineItem {
  const _SpineItem({
    required this.id,
    required this.href,
    required this.fullZipPath,
    required this.isImage,
    required this.uncompressedSize,
  });

  final String id;
  final String href;
  final String fullZipPath;
  final bool isImage;
  final int uncompressedSize;
}

/// Lightweight OPF metadata extracted on-demand from an EPUB archive.
class EpubMetadata {
  const EpubMetadata({
    this.title,
    this.authors = const [],
    this.publisher,
    this.description,
    this.language,
    this.publishDate,
    this.subjects = const [],
  });

  final String? title;
  final List<String> authors;
  final String? publisher;
  final String? description;
  final String? language;
  final String? publishDate;
  final List<String> subjects;
}

/// Converts an EPUB XHTML document into rich [ReflowBlock]s, preserving:
/// - External `.css` & internal `<style>` rules (colors, font sizes, margins,
///   circular/rounded colored badges, alignments)
/// - Inline images (`<img>` alongside text) & floated image-text pairs
/// - Multi-column `<table>` layouts & `writing-mode: vertical-rl` columns
/// - Inline bold/italic/underline/strikethrough/small, `<pre>`, blockquotes, lists
/// - Element `id` / `<a name>` anchors mapped to block indices
/// - Filtering out `<rt>`/`<rp>` furigana and `hidden` / `display:none` elements.
({List<ReflowBlock> blocks, Map<String, int> anchors, String? title})
    epubHtmlToBlocks(
  String htmlStr, {
  required String chapterZipPath,
  List<String> externalStylesheets = const [],
}) {
  final doc = html_parser.parse(htmlStr);
  final inlineStyleTags = doc
      .querySelectorAll('style')
      .map((e) => e.text)
      .where((s) => s.trim().isNotEmpty);
  final sheet = EpubStyleSheet.parseAll([
    ...externalStylesheets,
    ...inlineStyleTags,
  ]);

  final builder = _HtmlBlockBuilder(chapterZipPath, sheet);
  final root = doc.body ?? doc.documentElement;
  if (root != null) {
    final rootComputed = sheet.computeForElement(root, EpubComputedStyle.root);
    builder.visit(root, _InlineStyleState.fromComputed(rootComputed));
  }
  builder.flush();
  final docTitle = doc.querySelector('title')?.text.trim();
  return (
    blocks: builder.blocks,
    anchors: builder.anchors,
    title: builder.firstHeading ??
        ((docTitle == null || docTitle.isEmpty) ? null : docTitle),
  );
}

/// Pure Flutter/Dart EPUB parser backed by [ZipRandomAccessReader] (on-demand,
/// no temp files, zero `dart:io` coupling).
///
/// Features:
/// - `META-INF/encryption.xml` DRM inspection with friendly Chinese error message
/// - Rich HTML block builder (furigana `<rt>`/`<rp>` stripping, inline styles,
///   lists, tables, `<pre>` code, centered paragraphs)
/// - Intra-chapter `#fragment` TOC anchors & pure-image spine pages (light novel illustrations)
/// - Byte-weighted `chapterWeights` for accurate whole-book progress
class EpubBookHandle implements ReflowBookHandle {
  EpubBookHandle._({
    required this._zip,
    required this.title,
    required this.author,
    required this.toc,
    required this._spine,
    this.coverZipPath,
  }) : chapterWeights = [
          for (final s in _spine)
            s.isImage ? 500 : s.uncompressedSize + 500,
        ];

  final ZipRandomAccessReader _zip;
  final List<_SpineItem> _spine;
  final String? coverZipPath;

  final LruCache<int, ReflowChapterContent> _chapterCache =
      LruCache<int, ReflowChapterContent>(
        maxEntries: 6,
        maxWeight: 6,
        weightOf: (_) => 1,
      );

  /// Cached decoded CSS stylesheets shared across chapters in this EPUB.
  final Map<String, String> _cssCache = {};

  @override
  final String title;

  @override
  final String? author;

  @override
  String? get detectedEncoding => 'UTF-8 (EPUB)';

  @override
  final List<ReflowTocEntry> toc;

  @override
  int get chapterCount => _spine.length;

  @override
  final List<int> chapterWeights;

  /// Quickly reads OPF metadata (`dc:title`, `dc:creator`, `dc:publisher`,
  /// `dc:description`, `dc:language`, `dc:date`, `dc:subject`) without loading
  /// spine chapters or parsing TOC.
  static Future<EpubMetadata?> readMetadata(
    RandomAccessByteSource source,
  ) async {
    ZipRandomAccessReader? zip;
    try {
      zip = await ZipRandomAccessReader.open(source);
      String? opfPath;
      final containerEntry = zip.findEntry('META-INF/container.xml');
      if (containerEntry != null) {
        final containerXml = XmlDocument.parse(
          TextEncodingDetector.decodeBytes(
            await zip.readEntryBytes(containerEntry),
          ).text,
        );
        final rootfileElem = _findFirstLocalName(containerXml, 'rootfile');
        opfPath = rootfileElem?.getAttribute('full-path');
      }
      if (opfPath == null || opfPath.isEmpty || zip.findEntry(opfPath) == null) {
        opfPath = zip.entries
            .where((e) => !e.isDirectory && e.name.toLowerCase().endsWith('.opf'))
            .map((e) => e.name)
            .firstOrNull;
      }
      if (opfPath == null || opfPath.isEmpty) return null;
      final opfEntry = zip.findEntry(opfPath);
      if (opfEntry == null) return null;

      final opfText = TextEncodingDetector.decodeBytes(
        await zip.readEntryBytes(opfEntry),
      ).text.replaceFirst('\uFEFF', '');

      String? clean(String? s) {
        if (s == null) return null;
        final trimmed = s.trim();
        return trimmed.isEmpty ? null : trimmed;
      }

      String? cleanHtmlDesc(String? raw) {
        if (raw == null || raw.trim().isEmpty) return null;
        final text = html_parser.parseFragment(raw).text?.trim();
        if (text == null || text.isEmpty) return null;
        return text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
      }

      try {
        final opfDoc = XmlDocument.parse(opfText);
        final authors = _findAllLocalName(opfDoc, 'creator')
            .map((e) => e.innerText.trim())
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList();
        final subjects = _findAllLocalName(opfDoc, 'subject')
            .map((e) => e.innerText.trim())
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList();

        return EpubMetadata(
          title: clean(_findFirstLocalName(opfDoc, 'title')?.innerText),
          authors: authors,
          publisher: clean(_findFirstLocalName(opfDoc, 'publisher')?.innerText),
          description: cleanHtmlDesc(
            _findFirstLocalName(opfDoc, 'description')?.innerText,
          ),
          language: clean(_findFirstLocalName(opfDoc, 'language')?.innerText),
          publishDate: clean(_findFirstLocalName(opfDoc, 'date')?.innerText),
          subjects: subjects,
        );
      } catch (_) {
        // Resilient fallback for fan-made EPUBs with unescaped XML entities in OPF.
        List<String> extractAll(String tag) {
          final rx = RegExp(
            '<[^\\s>/]*:?$tag\\b[^>]*>([\\s\\S]*?)</[^\\s>]*:?$tag>',
            caseSensitive: false,
          );
          final out = <String>[];
          for (final m in rx.allMatches(opfText)) {
            final v = html_parser.parseFragment(m.group(1) ?? '').text?.trim();
            if (v != null && v.isNotEmpty && !out.contains(v)) {
              out.add(v);
            }
          }
          return out;
        }

        final titles = extractAll('title');
        final publishers = extractAll('publisher');
        final descriptions = extractAll('description');
        final languages = extractAll('language');
        final dates = extractAll('date');
        return EpubMetadata(
          title: titles.firstOrNull,
          authors: extractAll('creator'),
          publisher: publishers.firstOrNull,
          description:
              descriptions.isEmpty ? null : cleanHtmlDesc(descriptions.first),
          language: languages.firstOrNull,
          publishDate: dates.firstOrNull,
          subjects: extractAll('subject'),
        );
      }
    } catch (_) {
      return null;
    } finally {
      if (zip != null) {
        await zip.close();
      } else {
        await source.close();
      }
    }
  }

  static Future<EpubBookHandle> open(RandomAccessByteSource source) async {
    final zip = await ZipRandomAccessReader.open(source);
    try {
      // 0. Check META-INF/encryption.xml for DRM protection
      final encryptionEntry = zip.findEntry('META-INF/encryption.xml');
      if (encryptionEntry != null) {
        final encText =
            TextEncodingDetector.decodeBytes(await zip.readEntryBytes(encryptionEntry)).text;
        try {
          final encDoc = XmlDocument.parse(encText);
          for (final ed in _findAllLocalName(encDoc, 'EncryptedData')) {
            final method = _findFirstLocalName(ed, 'EncryptionMethod');
            final alg =
                (method?.getAttribute('Algorithm') ?? method?.getAttribute('algorithm') ?? '')
                    .toLowerCase();
            if (!_allowedFontObfuscationAlgorithms.contains(alg)) {
              throw const ParserFailure('这本书带有 DRM 版权保护，无法打开');
            }
          }
        } on ParserFailure {
          rethrow;
        } catch (_) {
          // Malformed encryption.xml without valid EncryptedData is ignored.
        }
      }

      // 1. Locate OPF via META-INF/container.xml (with fallback to first .opf entry)
      String? opfPath;
      final containerEntry = zip.findEntry('META-INF/container.xml');
      if (containerEntry != null) {
        final containerXml = XmlDocument.parse(
          TextEncodingDetector.decodeBytes(
            await zip.readEntryBytes(containerEntry),
          ).text,
        );
        final rootfileElem =
            _findFirstLocalName(containerXml, 'rootfile');
        opfPath = rootfileElem?.getAttribute('full-path');
      }
      if (opfPath == null || opfPath.isEmpty || zip.findEntry(opfPath) == null) {
        opfPath = zip.entries
            .where((e) => !e.isDirectory && e.name.toLowerCase().endsWith('.opf'))
            .map((e) => e.name)
            .firstOrNull;
      }
      if (opfPath == null || opfPath.isEmpty) {
        throw const ParserFailure('无效的 EPUB 文件：未找到 OPF 包描述文件');
      }

      final opfEntry = zip.findEntry(opfPath);
      if (opfEntry == null) {
        throw ParserFailure('无效的 EPUB 文件：缺少 $opfPath');
      }
      final opfDir = p.posix.dirname(opfPath);
      final opfDoc = XmlDocument.parse(
        TextEncodingDetector.decodeBytes(await zip.readEntryBytes(opfEntry)).text,
      );

      // 2. Metadata
      final title = _findFirstLocalName(opfDoc, 'title')?.innerText.trim();
      final author = _findFirstLocalName(opfDoc, 'creator')?.innerText.trim();

      // 3. Manifest
      final manifest = <String, ({String href, String mediaType, String props})>{};
      String? coverManifestId;
      String? coverHrefFromProps;
      String? navHref;
      String? ncxHref;

      for (final meta in _findAllLocalName(opfDoc, 'meta')) {
        if (meta.getAttribute('name')?.toLowerCase() == 'cover') {
          coverManifestId = meta.getAttribute('content');
        }
      }

      for (final item in _findAllLocalName(opfDoc, 'item')) {
        final id = item.getAttribute('id') ?? '';
        final rawHref = item.getAttribute('href') ?? '';
        final href = _safeDecodeUri(rawHref);
        final mediaType = (item.getAttribute('media-type') ?? '').toLowerCase();
        final props = (item.getAttribute('properties') ?? '').toLowerCase();
        if (id.isNotEmpty && href.isNotEmpty) {
          manifest[id] = (href: href, mediaType: mediaType, props: props);
        }
        final propTokens = props.split(RegExp(r'\s+'));
        if (propTokens.contains('cover-image')) {
          coverHrefFromProps = href;
        }
        if (propTokens.contains('nav')) {
          navHref = href;
        }
        if (mediaType == 'application/x-dtbncx+xml') {
          ncxHref = href;
        }
      }

      String? coverZipPath;
      if (coverHrefFromProps != null) {
        coverZipPath = _resolveZipPath(opfDir, coverHrefFromProps);
      } else if (coverManifestId != null && manifest.containsKey(coverManifestId)) {
        coverZipPath = _resolveZipPath(opfDir, manifest[coverManifestId]!.href);
      } else {
        // Fallback: OPF <guide><reference type="cover" href="..."/>
        for (final ref in _findAllLocalName(opfDoc, 'reference')) {
          if (ref.getAttribute('type')?.toLowerCase() == 'cover') {
            final refHref = _safeDecodeUri(ref.getAttribute('href') ?? '');
            if (refHref.isNotEmpty && _isImageMediaPath(refHref)) {
              coverZipPath = _resolveZipPath(opfDir, refHref);
              break;
            }
          }
        }
      }

      // 4. Spine (supports both XHTML documents and standalone illustration images)
      final spineElem = _findFirstLocalName(opfDoc, 'spine');
      final tocAttrId = spineElem?.getAttribute('toc');
      if (ncxHref == null && tocAttrId != null && manifest.containsKey(tocAttrId)) {
        ncxHref = manifest[tocAttrId]!.href;
      }

      final spine = <_SpineItem>[];
      final spinePathToIndex = <String, int>{};
      for (final itemref in _findAllLocalName(opfDoc, 'itemref')) {
        final idref = itemref.getAttribute('idref');
        if (idref == null) continue;
        final m = manifest[idref];
        if (m == null) continue;

        final isImg = m.mediaType.startsWith('image/') || _isImageMediaPath(m.href);
        final isDoc = m.mediaType.contains('html') ||
            m.mediaType.contains('xml') ||
            m.href.toLowerCase().endsWith('.xhtml') ||
            m.href.toLowerCase().endsWith('.html') ||
            m.href.toLowerCase().endsWith('.htm');
        if (!isImg && !isDoc) continue;

        final fullPath = _resolveZipPath(opfDir, m.href);
        final zipEntry = zip.findEntry(fullPath);
        spinePathToIndex.putIfAbsent(fullPath.toLowerCase(), () => spine.length);
        spine.add(
          _SpineItem(
            id: idref,
            href: m.href,
            fullZipPath: fullPath,
            isImage: isImg,
            uncompressedSize: zipEntry?.uncompressedSize ?? 0,
          ),
        );
      }

      if (spine.isEmpty) {
        throw const ParserFailure('这本 EPUB 中没有可阅读的正文内容');
      }

      // 5. Table of Contents (EPUB3 nav.xhtml first, then EPUB2 .ncx)
      final toc = <ReflowTocEntry>[];
      if (navHref != null) {
        final navPath = _resolveZipPath(opfDir, navHref);
        final navEntry = zip.findEntry(navPath);
        if (navEntry != null) {
          _parseNavToc(
            TextEncodingDetector.decodeBytes(await zip.readEntryBytes(navEntry)).text,
            p.posix.dirname(navPath),
            spinePathToIndex,
            toc,
          );
        }
      }
      if (toc.isEmpty && ncxHref != null) {
        final ncxPath = _resolveZipPath(opfDir, ncxHref);
        final ncxEntry = zip.findEntry(ncxPath);
        if (ncxEntry != null) {
          _parseNcxToc(
            TextEncodingDetector.decodeBytes(await zip.readEntryBytes(ncxEntry)).text,
            p.posix.dirname(ncxPath),
            spinePathToIndex,
            toc,
          );
        }
      }
      if (toc.isEmpty) {
        for (var i = 0; i < spine.length; i++) {
          toc.add(
            ReflowTocEntry(
              title: p.posix.basenameWithoutExtension(spine[i].href),
              chapterIndex: i,
            ),
          );
        }
      }

      return EpubBookHandle._(
        zip: zip,
        title: (title == null || title.isEmpty) ? 'Untitled EPUB' : title,
        author: (author == null || author.isEmpty) ? null : author,
        toc: toc,
        spine: spine,
        coverZipPath: coverZipPath,
      );
    } catch (e) {
      await zip.close();
      rethrow;
    }
  }

  /// Fast cover extraction helper for the library scanner.
  static Future<Uint8List?> extractCoverBytes(
    RandomAccessByteSource source,
  ) async {
    try {
      final handle = await open(source);
      try {
        if (handle.coverZipPath != null) {
          final direct = await handle.loadResourceBytes(handle.coverZipPath!);
          if (direct != null && direct.isNotEmpty) return direct;
        }
        // Fallback: inspect first spine item for a cover image
        if (handle.chapterCount > 0) {
          final ch0 = await handle.loadChapter(0);
          final firstImg = ch0.blocks.whereType<ReflowImageBlock>().firstOrNull;
          if (firstImg != null) {
            return await handle.loadResourceBytes(firstImg.resourcePath);
          }
        }
        return null;
      } finally {
        await handle.close();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ReflowChapterContent> loadChapter(int chapterIndex) async {
    if (chapterIndex < 0 || chapterIndex >= _spine.length) {
      return ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: '',
        blocks: const [],
      );
    }

    final cached = _chapterCache.get(chapterIndex);
    if (cached != null) return cached;

    final spineItem = _spine[chapterIndex];
    final tocTitle = _titleForChapter(chapterIndex);

    if (spineItem.isImage) {
      final imgChapter = ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: tocTitle.isNotEmpty ? tocTitle : 'Illustration ${chapterIndex + 1}',
        blocks: [ReflowImageBlock(resourcePath: spineItem.fullZipPath)],
      );
      _chapterCache.put(chapterIndex, imgChapter);
      return imgChapter;
    }

    final entry = _zip.findEntry(spineItem.fullZipPath);
    if (entry == null) {
      return ReflowChapterContent(
        chapterIndex: chapterIndex,
        title: tocTitle,
        blocks: const [],
      );
    }

    final rawBytes = await _zip.readEntryBytes(entry);
    final htmlStr = TextEncodingDetector.decodeBytes(rawBytes).text;
    final externalCss = await _loadLinkedStylesheets(
      htmlStr,
      p.posix.dirname(spineItem.fullZipPath),
    );
    final parsed = epubHtmlToBlocks(
      htmlStr,
      chapterZipPath: spineItem.fullZipPath,
      externalStylesheets: externalCss,
    );

    final chapter = ReflowChapterContent(
      chapterIndex: chapterIndex,
      title: tocTitle.isNotEmpty
          ? tocTitle
          : (parsed.title ?? 'Section ${chapterIndex + 1}'),
      blocks: parsed.blocks,
      anchors: parsed.anchors,
    );
    _chapterCache.put(chapterIndex, chapter);
    return chapter;
  }

  String _titleForChapter(int chapterIndex) {
    return toc
            .where((t) => t.chapterIndex == chapterIndex)
            .map((t) => t.title)
            .firstOrNull ??
        '';
  }

  @override
  Future<Uint8List?> loadResourceBytes(String resourcePath) async {
    if (resourcePath.startsWith('data:')) {
      final commaIdx = resourcePath.indexOf(',');
      if (commaIdx > 0 && commaIdx + 1 < resourcePath.length) {
        try {
          final header = resourcePath.substring(0, commaIdx).toLowerCase();
          final payload = resourcePath.substring(commaIdx + 1);
          if (header.contains(';base64')) {
            return base64Decode(payload.replaceAll(RegExp(r'\s+'), ''));
          }
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    var entry = _zip.findEntry(resourcePath);
    if (entry == null) {
      final cleaned = _safeDecodeUri(resourcePath)
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'^[./]+'), '');
      entry = _zip.findEntry(cleaned);
      if (entry == null && cleaned.isNotEmpty) {
        final lowerTarget = cleaned.toLowerCase();
        final baseName = p.posix.basename(lowerTarget);
        for (final candidate in _zip.entries) {
          if (candidate.isDirectory) continue;
          final candLower = candidate.name.replaceAll('\\', '/').toLowerCase();
          if (candLower == lowerTarget || candLower.endsWith('/$lowerTarget')) {
            entry = candidate;
            break;
          }
        }
        if (entry == null && baseName.isNotEmpty) {
          for (final candidate in _zip.entries) {
            if (candidate.isDirectory) continue;
            final candBase =
                p.posix.basename(candidate.name.replaceAll('\\', '/')).toLowerCase();
            if (candBase == baseName) {
              entry = candidate;
              break;
            }
          }
        }
      }
    }
    if (entry == null) return null;
    return _zip.readEntryBytes(entry);
  }

  Future<List<String>> _loadLinkedStylesheets(
    String htmlStr,
    String chapterDir,
  ) async {
    final results = <String>[];
    final visited = <String>{};

    Future<void> loadOneCss(String baseDir, String rawHref) async {
      final decoded = _safeDecodeUri(rawHref.trim());
      if (decoded.isEmpty || decoded.startsWith('http')) return;
      final zipPath = _resolveZipPath(baseDir, decoded);
      if (zipPath.isEmpty || !visited.add(zipPath.toLowerCase())) return;

      var cssText = _cssCache[zipPath];
      if (cssText == null) {
        final bytes = await loadResourceBytes(zipPath);
        if (bytes == null || bytes.isEmpty) return;
        cssText = TextEncodingDetector.decodeBytes(bytes).text;
        _cssCache[zipPath] = cssText;
      }

      // Resolve nested `@import "..."` or `@import url(...)` first
      final cssDir = p.posix.dirname(zipPath);
      final importRegex = RegExp(
        r'''@import\s+(?:url\(\s*)?['"]?([^'")\s;]+)['"]?\s*\)?''',
        caseSensitive: false,
      );
      for (final m in importRegex.allMatches(cssText)) {
        final imp = m.group(1);
        if (imp != null && imp.isNotEmpty) {
          await loadOneCss(cssDir, imp);
        }
      }
      results.add(cssText);
    }

    // Fast head scan for `<link ... rel="stylesheet" ... href="...">`
    final doc = html_parser.parse(htmlStr);
    for (final link in doc.querySelectorAll('link')) {
      final rel = (link.attributes['rel'] ?? '').toLowerCase();
      final type = (link.attributes['type'] ?? '').toLowerCase();
      final href = link.attributes['href'];
      if (href != null &&
          href.isNotEmpty &&
          (rel.contains('stylesheet') ||
              type == 'text/css' ||
              href.toLowerCase().endsWith('.css'))) {
        await loadOneCss(chapterDir, href);
      }
    }
    return results;
  }

  @override
  Future<void> close() {
    _chapterCache.clear();
    _cssCache.clear();
    return _zip.close();
  }

  static void _parseNavToc(
    String htmlStr,
    String navDir,
    Map<String, int> spinePathToIndex,
    List<ReflowTocEntry> out,
  ) {
    final doc = html_parser.parse(htmlStr);
    dom.Element? tocNav;
    for (final nav in doc.querySelectorAll('nav')) {
      final epubType =
          nav.attributes['epub:type'] ?? nav.attributes['type'] ?? '';
      if (epubType.contains('toc')) {
        tocNav = nav;
        break;
      }
    }
    tocNav ??= doc.querySelector('nav');
    if (tocNav == null) return;

    void walkList(dom.Element listElem, int depth) {
      for (final li in listElem.children.where((c) => c.localName == 'li')) {
        final link = li.querySelector('a');
        if (link != null) {
          final split = _splitHrefAndFragment(link.attributes['href'] ?? '');
          final resolved = _resolveZipPath(navDir, split.path).toLowerCase();
          final idx = spinePathToIndex[resolved];
          final label = _cleanSingleLine(link.text);
          if (idx != null && label.isNotEmpty) {
            out.add(
              ReflowTocEntry(
                title: label,
                chapterIndex: idx,
                anchorId: split.fragment,
                depth: depth,
              ),
            );
          }
        }
        for (final sub in li.children.where(
          (c) => c.localName == 'ol' || c.localName == 'ul',
        )) {
          walkList(sub, depth + 1);
        }
      }
    }

    for (final ol in tocNav.children.where(
      (c) => c.localName == 'ol' || c.localName == 'ul',
    )) {
      walkList(ol, 0);
    }
  }

  static void _parseNcxToc(
    String xmlStr,
    String ncxDir,
    Map<String, int> spinePathToIndex,
    List<ReflowTocEntry> out,
  ) {
    try {
      final doc = XmlDocument.parse(xmlStr);
      final navMap = _findFirstLocalName(doc, 'navMap');
      if (navMap == null) return;

      void walkPoints(XmlElement parent, int depth) {
        for (final pt in parent.childElements
            .where((e) => e.name.local.toLowerCase() == 'navpoint')) {
          final labelElem = _findFirstLocalName(pt, 'text');
          final contentElem = _findFirstLocalName(pt, 'content');
          final src = contentElem?.getAttribute('src') ?? '';
          if (src.isNotEmpty) {
            final split = _splitHrefAndFragment(src);
            final resolved = _resolveZipPath(ncxDir, split.path).toLowerCase();
            final idx = spinePathToIndex[resolved];
            final label = _cleanSingleLine(labelElem?.innerText ?? '');
            if (idx != null && label.isNotEmpty) {
              out.add(
                ReflowTocEntry(
                  title: label,
                  chapterIndex: idx,
                  anchorId: split.fragment,
                  depth: depth,
                ),
              );
            }
          }
          walkPoints(pt, depth + 1);
        }
      }

      walkPoints(navMap, 0);
    } catch (_) {
      // Ignore malformed NCX and fall back to spine entries.
    }
  }

  static ({String path, String? fragment}) _splitHrefAndFragment(String rawHref) {
    final hashIdx = rawHref.indexOf('#');
    final pathPart = hashIdx >= 0 ? rawHref.substring(0, hashIdx) : rawHref;
    final fragPart = hashIdx >= 0 && hashIdx + 1 < rawHref.length
        ? _safeDecodeUri(rawHref.substring(hashIdx + 1))
        : null;
    final cleanPath = _safeDecodeUri(pathPart.split('?').first);
    return (
      path: cleanPath,
      fragment: (fragPart == null || fragPart.isEmpty) ? null : fragPart,
    );
  }

  static String _safeDecodeUri(String input) {
    try {
      return Uri.decodeFull(input);
    } catch (_) {
      return input;
    }
  }

  static bool _isImageMediaPath(String href) {
    final lower = href.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.bmp');
  }

  static String _cleanSingleLine(String raw) => raw
      .replaceAll('\u00A0', ' ')
      .replaceAll(RegExp(r'[\t\r\n]+'), ' ')
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();

  static String _resolveZipPath(String baseDir, String relativeHref) {
    final cleanHref = relativeHref.replaceAll('\\', '/').split('#').first.split('?').first;
    if (cleanHref.isEmpty) return baseDir == '.' ? '' : baseDir;
    if (cleanHref.startsWith('/')) {
      return p.posix.normalize(cleanHref.substring(1));
    }
    final joined = (baseDir.isEmpty || baseDir == '.')
        ? cleanHref
        : p.posix.join(baseDir, cleanHref);
    return p.posix.normalize(joined).replaceFirst(RegExp(r'^\./'), '');
  }

  static XmlElement? _findFirstLocalName(XmlNode root, String localName) {
    final target = localName.toLowerCase();
    for (final elem in root.descendants.whereType<XmlElement>()) {
      if (elem.name.local.toLowerCase() == target) return elem;
    }
    return null;
  }

  static Iterable<XmlElement> _findAllLocalName(XmlNode root, String localName) {
    final target = localName.toLowerCase();
    return root.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local.toLowerCase() == target);
  }
}

class _InlineStyleState {
  const _InlineStyleState({
    this.computed = EpubComputedStyle.root,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.fontSizeScale = 1.0,
    this.textColorArgb,
    this.inlineBgColorArgb,
    this.pre = false,
    this.quote = false,
    this.inListOrCell = false,
    this.boxStyle,
  });

  factory _InlineStyleState.fromComputed(EpubComputedStyle c) {
    return _InlineStyleState(
      computed: c,
      bold: c.bold,
      italic: c.italic,
      underline: c.underline,
      strikethrough: c.strikethrough,
      fontSizeScale: c.fontSizeScale,
      textColorArgb: c.textColorArgb,
    );
  }

  final EpubComputedStyle computed;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final double fontSizeScale;
  final int? textColorArgb;
  final int? inlineBgColorArgb;
  final bool pre;
  final bool quote;
  final bool inListOrCell;
  final ReflowBoxStyle? boxStyle;

  bool sameInline(_InlineStyleState other) =>
      bold == other.bold &&
      italic == other.italic &&
      underline == other.underline &&
      strikethrough == other.strikethrough &&
      fontSizeScale == other.fontSizeScale &&
      textColorArgb == other.textColorArgb &&
      inlineBgColorArgb == other.inlineBgColorArgb;
}

bool _isLeadingIndentChar(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0xA0 || unit == 0x3000;

bool _isCollapsibleHtmlSpace(int unit) =>
    unit == 0x20 ||
    unit == 0x09 ||
    unit == 0x0A ||
    unit == 0x0D ||
    unit == 0x0C;

class _HtmlBlockBuilder {
  _HtmlBlockBuilder(
    this.chapterZipPath,
    this.sheet, {
    this.inTableCell = false,
  }) : chapterDir = p.posix.dirname(chapterZipPath);

  final String chapterZipPath;
  final String chapterDir;
  final EpubStyleSheet sheet;
  final bool inTableCell;

  final List<ReflowBlock> blocks = [];
  final Map<String, int> anchors = {};
  String? firstHeading;

  final List<ReflowTextRun> _runs = [];
  final StringBuffer _text = StringBuffer();
  _InlineStyleState _runStyle = const _InlineStyleState();
  bool _pendingSpace = false;
  bool _hasContent = false;
  bool _hasInlineImage = false;
  bool _insideMergedVisualBox = false;

  int _headingLevel = 0;
  bool _quote = false;
  bool _pre = false;
  bool _inListOrCell = false;
  ReflowBlockAlign? _align;
  bool _explicitNoIndent = false;
  ReflowBoxStyle? _activeBoxStyle;

  /// Active list counters (`null` = bullet `<ul>`, `int` = numbered `<ol>`).
  final List<int?> _lists = [];

  void visit(dom.Node node, _InlineStyleState style) {
    if (node is dom.Text) {
      _addText(node.data, style);
      return;
    }
    if (node is! dom.Element) return;

    final tag = node.localName?.toLowerCase() ?? '';
    if (_skippedHtmlTags.contains(tag)) return;

    final attrs = node.attributes;
    if (attrs.containsKey('hidden')) return;

    final computed = sheet.computeForElement(node, style.computed);
    if (computed.displayHidden) return;

    final id = attrs['id'] ?? (tag == 'a' ? attrs['name'] : null);
    if (id != null && id.isNotEmpty) {
      anchors.putIfAbsent(id, () => blocks.length);
    }

    // 1. Vertical writing-mode container (`writing-mode: vertical-rl` on title pages)
    if (computed.isVerticalWriting &&
        !style.computed.isVerticalWriting &&
        tag != 'body' &&
        tag != 'html') {
      if (_tryEmitVerticalColumns(node, computed)) {
        return;
      }
    }

    // 2. HTML `<table>` multi-column layout
    if (tag == 'table') {
      flush();
      final tableBlock = _parseTable(node, computed);
      if (tableBlock != null) {
        blocks.add(tableBlock);
      }
      return;
    }

    // 3. Void / media elements (`br`, `hr`, `img`, `svg`)
    switch (tag) {
      case 'br':
        _addLineBreak(style);
        return;
      case 'hr':
        if (!_insideMergedVisualBox) {
          flush();
          blocks.add(const ReflowDividerBlock());
        }
        return;
      case 'img':
        _handleImgElement(
          node,
          attrs['src'] ?? attrs['data-src'],
          attrs['alt'],
          computed,
          style,
        );
        return;
      case 'image':
        _handleImgElement(
          node,
          _svgImageHref(node) ?? attrs['src'],
          attrs['alt'],
          computed,
          style,
        );
        return;
      case 'svg':
        final innerImg = node.querySelector('image');
        if (innerImg != null) {
          final innerComp = sheet.computeForElement(innerImg, computed);
          _handleImgElement(
            node,
            _svgImageHref(innerImg),
            innerImg.attributes['alt'],
            innerComp,
            style,
          );
        }
        return;
    }

    final ownBox = _composeBoxStyle(computed, style.boxStyle);
    final childStyle = _InlineStyleState(
      computed: computed,
      bold: computed.bold,
      italic: computed.italic,
      underline: computed.underline,
      strikethrough: computed.strikethrough,
      fontSizeScale: computed.fontSizeScale,
      textColorArgb: computed.textColorArgb,
      inlineBgColorArgb: !_isBlockLike(tag)
          ? (computed.backgroundColorArgb ?? style.inlineBgColorArgb)
          : style.inlineBgColorArgb,
      pre: style.pre || tag == 'pre',
      quote: style.quote || tag == 'blockquote',
      inListOrCell: style.inListOrCell || inTableCell || tag == 'li',
      boxStyle: ownBox,
    );

    // 4. Headings (`h1` .. `h6`)
    final hLevel = _headingLevels[tag];
    if (hLevel != null) {
      if (_insideMergedVisualBox) {
        if (_hasContent) _addLineBreak(childStyle);
        _visitChildren(node, childStyle);
        return;
      }
      flush();
      _headingLevel = hLevel;
      _align = computed.align;
      _activeBoxStyle = ownBox;
      _visitChildren(node, childStyle);
      final collected = _collectedPlainText();
      if (collected.isNotEmpty) firstHeading ??= collected;
      flush();
      return;
    }

    // 5. Block containers (`p`, `div`, `section`, `blockquote`, `ul`, `ol`, `li`, ...)
    if (_blockContainerTags.contains(tag)) {
      if (_insideMergedVisualBox) {
        if (_hasContent) _addLineBreak(childStyle);
        if (tag == 'li') _addText(_nextListMarker(), childStyle);
        _visitChildren(node, childStyle);
        return;
      }

      flush();

      final startsOwnVisualBox = tag != 'body' &&
          tag != 'html' &&
          (computed.backgroundColorArgb != null ||
              (computed.borderColorArgb != null && computed.borderWidth > 0) ||
              computed.isCircularBadge);

      if (tag == 'ol') {
        _lists.add(int.tryParse(attrs['start'] ?? '') ?? 1);
      } else if (tag == 'ul') {
        _lists.add(null);
      }

      if (startsOwnVisualBox && !_containsNestedTables(node)) {
        _insideMergedVisualBox = true;
        _activeBoxStyle = ownBox;
        _align = computed.align;
        _explicitNoIndent = true;
        if (tag == 'li') _addText(_nextListMarker(), childStyle);
        _visitChildren(node, childStyle);
        _insideMergedVisualBox = false;
        flush();
      } else {
        if (tag == 'li') {
          _inListOrCell = true;
          _explicitNoIndent = true;
          _addText(_nextListMarker(), childStyle);
        }
        _visitChildrenWithFloatPairing(node, childStyle);
        flush();
      }

      if (tag == 'ol' || tag == 'ul') _lists.removeLast();
      return;
    }

    // 6. Inline elements (`span`, `b`, `i`, `a`, `ruby`, `em`, `strong`, ...)
    _visitChildren(node, childStyle);
  }

  bool _isBlockLike(String tag) =>
      _blockContainerTags.contains(tag) ||
      _headingLevels.containsKey(tag) ||
      tag == 'table' ||
      tag == 'tr' ||
      tag == 'td' ||
      tag == 'th';

  ReflowBoxStyle? _composeBoxStyle(
    EpubComputedStyle c,
    ReflowBoxStyle? inherited,
  ) {
    final bg = c.backgroundColorArgb ?? inherited?.backgroundColorArgb;
    final bColor = c.borderColorArgb ?? inherited?.borderColorArgb;
    final bWidth =
        c.borderWidth > 0 ? c.borderWidth : (inherited?.borderWidth ?? 0.0);
    final bRadius =
        c.borderRadius > 0 ? c.borderRadius : (inherited?.borderRadius ?? 0.0);
    final circular = c.isCircularBadge || (inherited?.isCircularBadge ?? false);
    final leftEm = (inherited?.leftMarginEm ?? 0.0) + c.leftMarginEm;
    final rightEm = (inherited?.rightMarginEm ?? 0.0) + c.rightMarginEm;
    final leftRatio =
        ((inherited?.leftMarginRatio ?? 0.0) + c.leftMarginRatio).clamp(0.0, 0.7);
    final rightRatio =
        ((inherited?.rightMarginRatio ?? 0.0) + c.rightMarginRatio).clamp(0.0, 0.7);
    final wEm = c.widthEm ?? inherited?.widthEm;
    final wRatio = c.widthRatio ?? inherited?.widthRatio;
    final padEm = c.paddingEm > 0 ? c.paddingEm : (inherited?.paddingEm ?? 0.0);
    final noIndent = c.explicitZeroIndent ||
        inTableCell ||
        c.align == ReflowBlockAlign.center ||
        c.align == ReflowBlockAlign.right ||
        c.align == ReflowBlockAlign.left ||
        bg != null ||
        bWidth > 0 ||
        circular ||
        leftEm > 0.1 ||
        leftRatio > 0.01;

    if (c.align == null &&
        !noIndent &&
        leftEm == 0 &&
        rightEm == 0 &&
        leftRatio == 0 &&
        rightRatio == 0 &&
        wEm == null &&
        wRatio == null &&
        bg == null &&
        bWidth == 0 &&
        !circular) {
      return null;
    }

    return ReflowBoxStyle(
      align: c.align,
      noFirstLineIndent: noIndent,
      leftMarginEm: leftEm,
      rightMarginEm: rightEm,
      leftMarginRatio: leftRatio,
      rightMarginRatio: rightRatio,
      widthEm: wEm,
      widthRatio: wRatio,
      backgroundColorArgb: bg,
      borderColorArgb: bColor,
      borderWidth: bWidth,
      borderRadius: bRadius,
      isCircularBadge: circular,
      paddingEm: padEm,
    );
  }

  bool _containsNestedTables(dom.Element el) =>
      el.querySelector('table') != null;

  /// Visits children while pairing `<img style="float:left">` + adjacent text
  /// block into a clean side-by-side 2-column [ReflowTableBlock].
  void _visitChildrenWithFloatPairing(
    dom.Element elem,
    _InlineStyleState style,
  ) {
    final nodes = elem.nodes;
    var i = 0;
    while (i < nodes.length) {
      final cur = nodes[i];
      if (cur is dom.Element) {
        final curTag = cur.localName?.toLowerCase() ?? '';
        if (curTag == 'img' || curTag == 'div' || curTag == 'p') {
          final comp = sheet.computeForElement(cur, style.computed);
          final imgEl = curTag == 'img' ? cur : cur.querySelector('img');
          final floatSide = comp.floatSide ??
              (imgEl != null
                  ? sheet.computeForElement(imgEl, comp).floatSide
                  : null);
          final onlyImgInCur =
              curTag == 'img' || (imgEl != null && cur.text.trim().isEmpty);

          if (onlyImgInCur && (floatSide == 'left' || floatSide == 'right')) {
            var j = i + 1;
            while (j < nodes.length &&
                nodes[j] is dom.Text &&
                (nodes[j] as dom.Text).data.trim().isEmpty) {
              j++;
            }
            if (j < nodes.length && nodes[j] is dom.Element) {
              final nextEl = nodes[j] as dom.Element;
              final nextTag = nextEl.localName?.toLowerCase() ?? '';
              if (_blockContainerTags.contains(nextTag) ||
                  _headingLevels.containsKey(nextTag)) {
                flush();
                final imgSub =
                    _HtmlBlockBuilder(chapterZipPath, sheet, inTableCell: true);
                imgSub.visit(cur, style);
                imgSub.flush();

                final txtSub =
                    _HtmlBlockBuilder(chapterZipPath, sheet, inTableCell: true);
                txtSub.visit(nextEl, style);
                txtSub.flush();

                if (imgSub.blocks.isNotEmpty && txtSub.blocks.isNotEmpty) {
                  final imgCell = ReflowTableCell(blocks: imgSub.blocks);
                  final txtCell = ReflowTableCell(blocks: txtSub.blocks);
                  blocks.add(
                    ReflowTableBlock(
                      rows: [
                        floatSide == 'left'
                            ? [imgCell, txtCell]
                            : [txtCell, imgCell],
                      ],
                      isCompactColumns: true,
                    ),
                  );
                  i = j + 1;
                  continue;
                }
              }
            }
          }
        }
      }
      visit(cur, style);
      i++;
    }
  }

  void _visitChildren(dom.Element elem, _InlineStyleState style) {
    for (final child in elem.nodes) {
      visit(child, style);
    }
  }

  /// Converts short `writing-mode: vertical-rl` lines (such as Japanese/Chinese
  /// light novel title-page author/illustrator credits) into right-to-left
  /// vertical character columns aligned to the right edge.
  bool _tryEmitVerticalColumns(
    dom.Element elem,
    EpubComputedStyle elemComputed,
  ) {
    final sub = _HtmlBlockBuilder(chapterZipPath, sheet, inTableCell: true);
    sub._visitChildren(
      elem,
      _InlineStyleState.fromComputed(
        EpubComputedStyle(
          bold: elemComputed.bold,
          italic: elemComputed.italic,
          fontSizeScale: elemComputed.fontSizeScale,
          textColorArgb: elemComputed.textColorArgb,
        ),
      ),
    );
    sub.flush();

    final textBlocks = sub.blocks
        .where((b) => b is ReflowParagraphBlock || b is ReflowHeadingBlock)
        .toList();
    if (textBlocks.isEmpty || textBlocks.length > 8) return false;

    for (final b in textBlocks) {
      final len = switch (b) {
        ReflowHeadingBlock(:final text) => text.length,
        ReflowParagraphBlock(:final text) => text.length,
        _ => 0,
      };
      if (len > 28) return false;
    }

    flush();
    final columnsRtl = <ReflowTableCell>[];
    for (final b in textBlocks.reversed) {
      final runs = switch (b) {
        ReflowHeadingBlock(:final effectiveRuns) => effectiveRuns,
        ReflowParagraphBlock(:final effectiveRuns) => effectiveRuns,
        _ => const <ReflowTextRun>[],
      };
      final vertRuns = <ReflowTextRun>[];
      var firstChar = true;
      for (final r in runs) {
        if (r.isInlineImage) continue;
        for (final rune in r.text.runes) {
          if (rune == 0x0A || rune == 0x0D || _isLeadingIndentChar(rune)) {
            continue;
          }
          final ch = String.fromCharCode(rune);
          vertRuns.add(
            ReflowTextRun(
              firstChar ? ch : '\n$ch',
              bold: r.bold,
              italic: r.italic,
              underline: r.underline,
              strikethrough: r.strikethrough,
              fontSizeScale: r.fontSizeScale,
              textColorArgb: r.textColorArgb,
              bgColorArgb: r.bgColorArgb,
            ),
          );
          firstChar = false;
        }
      }
      if (vertRuns.isNotEmpty) {
        final plain = vertRuns.map((r) => r.text).join();
        columnsRtl.add(
          ReflowTableCell(
            align: ReflowBlockAlign.center,
            blocks: [
              ReflowParagraphBlock(
                text: plain,
                isCentered: true,
                runs: vertRuns,
                boxStyle: const ReflowBoxStyle(
                  align: ReflowBlockAlign.center,
                  noFirstLineIndent: true,
                ),
              ),
            ],
          ),
        );
      }
    }

    if (columnsRtl.isEmpty) return false;
    blocks.add(
      ReflowTableBlock(
        rows: [columnsRtl],
        align: ReflowBlockAlign.right,
        isCompactColumns: true,
      ),
    );
    return true;
  }

  /// Parses an HTML `<table>` into a structured multi-column [ReflowTableBlock]
  /// with accurate `rowspan` and `colspan` slot tracking.
  ReflowTableBlock? _parseTable(
    dom.Element tableEl,
    EpubComputedStyle tableStyle,
  ) {
    final trElements = <dom.Element>[];
    void collectTrs(dom.Element container) {
      for (final ch in container.children) {
        final t = ch.localName?.toLowerCase();
        if (t == 'tr') {
          trElements.add(ch);
        } else if (t == 'thead' || t == 'tbody' || t == 'tfoot') {
          collectTrs(ch);
        }
      }
    }

    collectTrs(tableEl);
    if (trElements.isEmpty) return null;

    var hasBorders = tableStyle.borderWidth > 0 ||
        ((tableEl.attributes['border'] ?? '0').trim() != '0' &&
            tableEl.attributes.containsKey('border'));

    final activeRowSpans = <int, int>{};
    final rows = <List<ReflowTableCell>>[];

    for (final tr in trElements) {
      final trStyle = sheet.computeForElement(tr, tableStyle);
      final rowCells = <ReflowTableCell>[];
      var colCursor = 0;

      void consumeSpannedSlots() {
        while ((activeRowSpans[colCursor] ?? 0) > 0) {
          activeRowSpans[colCursor] = activeRowSpans[colCursor]! - 1;
          rowCells.add(const ReflowTableCell(blocks: []));
          colCursor++;
        }
      }

      for (final cellEl in tr.children) {
        final cellTag = cellEl.localName?.toLowerCase();
        if (cellTag != 'td' && cellTag != 'th') continue;

        consumeSpannedSlots();

        final cellComp = sheet.computeForElement(cellEl, trStyle);
        if (cellComp.borderWidth > 0) hasBorders = true;

        final colSpan =
            (int.tryParse(cellEl.attributes['colspan'] ?? '') ?? 1).clamp(1, 12);
        final rowSpan =
            (int.tryParse(cellEl.attributes['rowspan'] ?? '') ?? 1).clamp(1, 32);

        final cellBuilder =
            _HtmlBlockBuilder(chapterZipPath, sheet, inTableCell: true);
        cellBuilder._visitChildren(
          cellEl,
          _InlineStyleState.fromComputed(cellComp),
        );
        cellBuilder.flush();

        rowCells.add(
          ReflowTableCell(
            blocks: cellBuilder.blocks,
            colSpan: colSpan,
            align: cellComp.align ??
                (cellTag == 'th'
                    ? ReflowBlockAlign.center
                    : ReflowBlockAlign.left),
            backgroundColorArgb: cellComp.backgroundColorArgb,
            borderColorArgb: cellComp.borderColorArgb,
          ),
        );

        if (rowSpan > 1) {
          for (var c = 0; c < colSpan; c++) {
            activeRowSpans[colCursor + c] = rowSpan - 1;
          }
        }
        colCursor += colSpan;
      }

      consumeSpannedSlots();
      if (rowCells.isNotEmpty) {
        rows.add(rowCells);
      }
    }

    if (rows.isEmpty) return null;

    final tableAlign = tableStyle.floatSide == 'right' || tableStyle.autoLeftMargin
        ? ReflowBlockAlign.right
        : (tableStyle.autoHorizontalMargin
            ? ReflowBlockAlign.center
            : (tableStyle.align ?? ReflowBlockAlign.left));
    final compact = !hasBorders &&
        (tableAlign == ReflowBlockAlign.right ||
            tableAlign == ReflowBlockAlign.center ||
            tableStyle.widthRatio == null ||
            tableStyle.widthRatio! < 0.85);

    return ReflowTableBlock(
      rows: rows,
      align: tableAlign,
      widthRatio: tableStyle.widthRatio,
      hasBorders: hasBorders,
      isCompactColumns: compact,
    );
  }

  String _nextListMarker() {
    if (_lists.isEmpty) return '• ';
    final count = _lists.last;
    if (count == null) return '• ';
    _lists[_lists.length - 1] = count + 1;
    return '$count. ';
  }

  static String? _svgImageHref(dom.Element element) {
    for (final entry in element.attributes.entries) {
      final k = entry.key;
      final name = k is dom.AttributeName ? k.name : k.toString();
      final lower = name.toLowerCase();
      if (lower == 'href' || lower == 'xlink:href') {
        return entry.value;
      }
    }
    return null;
  }

  void _addLineBreak(_InlineStyleState style) {
    if (!_hasContent) return;
    _pendingSpace = false;
    _closeRun();
    _runs.add(
      ReflowTextRun(
        '\n',
        fontSizeScale: style.fontSizeScale,
      ),
    );
  }

  void _captureBlockAttributesFrom(_InlineStyleState style) {
    if (_hasContent) return;
    _quote = style.quote;
    _pre = style.pre;
    _inListOrCell = style.inListOrCell || inTableCell;
    _align ??= style.computed.align ?? style.boxStyle?.align;
    _activeBoxStyle ??= style.boxStyle;
    if (style.computed.explicitZeroIndent ||
        (style.boxStyle?.noFirstLineIndent ?? false)) {
      _explicitNoIndent = true;
    }
  }

  void _addText(String data, _InlineStyleState style) {
    if (data.isEmpty) return;
    if (!style.sameInline(_runStyle)) {
      if (_pendingSpace && _hasContent) {
        _text.writeCharCode(0x20);
        _pendingSpace = false;
      }
      _closeRun();
      _runStyle = style;
    }
    if (style.pre) {
      _captureBlockAttributesFrom(style);
      _text.write(data.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
      _hasContent = true;
      return;
    }
    for (var i = 0; i < data.length; i++) {
      final unit = data.codeUnitAt(i);
      if (_isCollapsibleHtmlSpace(unit)) {
        _pendingSpace = true;
        continue;
      }
      _captureBlockAttributesFrom(style);
      if (_pendingSpace && _hasContent) _text.writeCharCode(0x20);
      _pendingSpace = false;
      _text.writeCharCode(unit);
      _hasContent = true;
    }
  }

  void _closeRun() {
    if (_text.isEmpty) return;
    _runs.add(
      ReflowTextRun(
        _text.toString(),
        bold: _runStyle.bold,
        italic: _runStyle.italic,
        underline: _runStyle.underline,
        strikethrough: _runStyle.strikethrough,
        fontSizeScale: _runStyle.fontSizeScale,
        textColorArgb: _runStyle.textColorArgb,
        bgColorArgb: _runStyle.inlineBgColorArgb,
      ),
    );
    _text.clear();
  }

  String _collectedPlainText() => (_runs
              .where((r) => !r.isInlineImage)
              .map((r) => r.text)
              .join() +
          _text.toString())
      .replaceAll('\n', ' ')
      .trim();

  bool _hasInlineTextSiblings(dom.Element imgNode) {
    final parent = imgNode.parent;
    if (parent == null) return false;
    final parentTag = parent.localName?.toLowerCase() ?? '';
    if (parentTag == 'body' || parentTag == 'html' || parentTag == 'svg') {
      return false;
    }
    for (final sib in parent.nodes) {
      if (identical(sib, imgNode)) continue;
      if (sib is dom.Text && sib.data.trim().isNotEmpty) return true;
      if (sib is dom.Element) {
        final st = sib.localName?.toLowerCase() ?? '';
        if (!_isBlockLike(st) && sib.text.trim().isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  String? _resolveImageResource(String? rawSrc) {
    if (rawSrc == null) return null;
    final trimmed = rawSrc.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('data:')) return trimmed;
    final decoded = EpubBookHandle._safeDecodeUri(trimmed);
    final resolved = EpubBookHandle._resolveZipPath(chapterDir, decoded);
    return resolved.isEmpty ? null : resolved;
  }

  void _handleImgElement(
    dom.Element imgNode,
    String? rawSrc,
    String? alt,
    EpubComputedStyle imgComp,
    _InlineStyleState style,
  ) {
    final resolved = _resolveImageResource(rawSrc);
    if (resolved == null) return;

    final treatAsInline = _hasContent ||
        _insideMergedVisualBox ||
        imgComp.displayInline ||
        imgComp.displayInlineBlock ||
        _hasInlineTextSiblings(imgNode);

    if (treatAsInline) {
      _captureBlockAttributesFrom(style);
      if (_pendingSpace && _hasContent) {
        _text.writeCharCode(0x20);
        _pendingSpace = false;
      }
      _closeRun();
      _runs.add(
        ReflowTextRun(
          '\uFFFC',
          inlineImagePath: resolved,
          inlineImageWidthEm: imgComp.widthEm,
          inlineImageHeightEm: imgComp.heightEm,
          fontSizeScale: imgComp.fontSizeScale,
        ),
      );
      _hasContent = true;
      _hasInlineImage = true;
      return;
    }

    flush();
    blocks.add(
      ReflowImageBlock(
        resourcePath: resolved,
        altText: alt ?? '',
        align: imgComp.floatSide == 'left'
            ? ReflowBlockAlign.left
            : (imgComp.floatSide == 'right'
                ? ReflowBlockAlign.right
                : (imgComp.align ??
                    style.computed.align ??
                    ReflowBlockAlign.center)),
        widthRatio: imgComp.widthRatio,
        widthEm: imgComp.widthEm,
      ),
    );
  }

  void flush() {
    _closeRun();
    final trimmed = _trimRuns(_runs, keepLeading: _pre);
    if (trimmed.isNotEmpty) {
      final plain = trimmed.map((r) => r.text).join();
      final hasLargeRun = trimmed.any((r) => r.effectiveScale >= 1.25);
      final effectiveAlign = _align ?? _activeBoxStyle?.align;
      final isCentered = effectiveAlign == ReflowBlockAlign.center;
      final shouldSuppressIndent = _explicitNoIndent ||
          _inListOrCell ||
          inTableCell ||
          _hasInlineImage ||
          hasLargeRun ||
          isCentered ||
          effectiveAlign == ReflowBlockAlign.right ||
          effectiveAlign == ReflowBlockAlign.left ||
          (_activeBoxStyle?.hasVisualBox ?? false);

      ReflowBoxStyle? finalBox = _activeBoxStyle;
      if (shouldSuppressIndent || effectiveAlign != null) {
        finalBox = ReflowBoxStyle(
          align: effectiveAlign,
          noFirstLineIndent: shouldSuppressIndent,
          leftMarginEm: finalBox?.leftMarginEm ?? 0.0,
          rightMarginEm: finalBox?.rightMarginEm ?? 0.0,
          leftMarginRatio: finalBox?.leftMarginRatio ?? 0.0,
          rightMarginRatio: finalBox?.rightMarginRatio ?? 0.0,
          widthEm: finalBox?.widthEm,
          widthRatio: finalBox?.widthRatio,
          backgroundColorArgb: finalBox?.backgroundColorArgb,
          borderColorArgb: finalBox?.borderColorArgb,
          borderWidth: finalBox?.borderWidth ?? 0.0,
          borderRadius: finalBox?.borderRadius ?? 0.0,
          isCircularBadge: finalBox?.isCircularBadge ?? false,
          paddingEm: finalBox?.paddingEm ?? 0.0,
        );
      }

      if (_headingLevel > 0) {
        blocks.add(
          ReflowHeadingBlock(
            text: plain,
            level: _headingLevel,
            isCentered: isCentered,
            runs: trimmed,
            boxStyle: finalBox,
          ),
        );
      } else {
        blocks.add(
          ReflowParagraphBlock(
            text: plain,
            isQuote: _quote,
            isPreformatted: _pre,
            isCentered: isCentered,
            runs: trimmed,
            boxStyle: finalBox,
          ),
        );
      }
    }
    _runs.clear();
    _pendingSpace = false;
    _hasContent = false;
    _hasInlineImage = false;
    _headingLevel = 0;
    _quote = false;
    _pre = false;
    _inListOrCell = false;
    _align = null;
    _explicitNoIndent = false;
    _activeBoxStyle = null;
    _runStyle = const _InlineStyleState();
  }

  static List<ReflowTextRun> _trimRuns(
    List<ReflowTextRun> runs, {
    required bool keepLeading,
  }) {
    final result = <ReflowTextRun>[];
    var stripLead = !keepLeading;
    for (final run in runs) {
      if (run.isInlineImage) {
        stripLead = false;
        result.add(run);
        continue;
      }
      var t = run.text;
      if (stripLead) {
        var start = 0;
        while (start < t.length &&
            (_isLeadingIndentChar(t.codeUnitAt(start)) ||
                t.codeUnitAt(start) == 0x0A)) {
          start++;
        }
        t = t.substring(start);
        if (t.isEmpty) continue;
        stripLead = false;
      }
      if (result.isNotEmpty && result.last.sameStyle(run)) {
        final prev = result.removeLast();
        result.add(
          ReflowTextRun(
            prev.text + t,
            bold: run.bold,
            italic: run.italic,
            small: run.small,
            underline: run.underline,
            strikethrough: run.strikethrough,
            fontSizeScale: run.fontSizeScale,
            textColorArgb: run.textColorArgb,
            bgColorArgb: run.bgColorArgb,
          ),
        );
      } else {
        result.add(
          ReflowTextRun(
            t,
            bold: run.bold,
            italic: run.italic,
            small: run.small,
            underline: run.underline,
            strikethrough: run.strikethrough,
            fontSizeScale: run.fontSizeScale,
            textColorArgb: run.textColorArgb,
            bgColorArgb: run.bgColorArgb,
          ),
        );
      }
    }

    while (result.isNotEmpty) {
      final last = result.last;
      if (last.isInlineImage) break;
      result.removeLast();
      var end = last.text.length;
      while (end > 0 &&
          (_isLeadingIndentChar(last.text.codeUnitAt(end - 1)) ||
              last.text.codeUnitAt(end - 1) == 0x0A)) {
        end--;
      }
      if (end > 0) {
        result.add(
          ReflowTextRun(
            last.text.substring(0, end),
            bold: last.bold,
            italic: last.italic,
            small: last.small,
            underline: last.underline,
            strikethrough: last.strikethrough,
            fontSizeScale: last.fontSizeScale,
            textColorArgb: last.textColorArgb,
            bgColorArgb: last.bgColorArgb,
          ),
        );
        break;
      }
    }
    return result;
  }
}
