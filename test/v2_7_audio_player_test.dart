import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:enough_convert/enough_convert.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'package:media_nook/application/audio_player/audio_playback_controller.dart';
import 'package:media_nook/application/library/library_controller.dart';
import 'package:media_nook/application/providers/app_providers.dart';
import 'package:media_nook/core/l10n/app_localizations.dart';
import 'package:media_nook/data/database/app_database.dart';
import 'package:media_nook/data/datasources/local/local_audio_metadata_service.dart';
import 'package:media_nook/data/datasources/local/local_media_file_source.dart';
import 'package:media_nook/data/datasources/local/windows_folder_drop_service.dart';
import 'package:media_nook/data/parsers/audio_tag_parser.dart';
import 'package:media_nook/data/parsers/lrc_parser.dart';
import 'package:media_nook/data/repositories/drift_repositories.dart';
import 'package:media_nook/data/scanner/media_library_scanner.dart';
import 'package:media_nook/domain/datasources/audio_metadata_service.dart';
import 'package:media_nook/domain/datasources/platform_services.dart';
import 'package:media_nook/domain/entities/audio_player_entities.dart';
import 'package:media_nook/domain/entities/media_enums.dart';
import 'package:media_nook/presentation/windows/pages/audio_player/audio_now_playing_page.dart';
import 'package:media_nook/presentation/windows/pages/library/audio_album_page.dart';

// ---- Synthetic Binary Audio File Builders (Neutral Placeholders Only) ----

Uint8List _sampleJpegCover() {
  final image = img.Image(width: 24, height: 24);
  img.fill(image, color: img.ColorRgb8(40, 140, 220));
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}

List<int> _u32BE(int v) =>
    [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

List<int> _u32LE(int v) =>
    [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];

List<int> _synchsafe(int v) => [
      (v >> 21) & 0x7F,
      (v >> 14) & 0x7F,
      (v >> 7) & 0x7F,
      v & 0x7F,
    ];

Uint8List _buildSyntheticMp3({
  required String title,
  required String artist,
  required String album,
  String year = '2025',
  String track = '1/10',
  String disc = '1/2',
  int durationMs = 215000,
  String? lyrics,
  Uint8List? coverBytes,
}) {
  final frames = BytesBuilder(copy: false);

  void addTextFrame(String id, String text) {
    final payload = [0x03, ...utf8.encode(text)]; // UTF-8 encoding
    frames.add(ascii.encode(id));
    frames.add(_u32BE(payload.length));
    frames.add([0, 0]);
    frames.add(payload);
  }

  addTextFrame('TIT2', title);
  addTextFrame('TPE1', artist);
  addTextFrame('TALB', album);
  addTextFrame('TYER', year);
  addTextFrame('TRCK', track);
  addTextFrame('TPOS', disc);
  addTextFrame('TLEN', '$durationMs');

  if (lyrics != null) {
    final payload = [0x03, ...ascii.encode('eng'), 0x00, ...utf8.encode(lyrics)];
    frames.add(ascii.encode('USLT'));
    frames.add(_u32BE(payload.length));
    frames.add([0, 0]);
    frames.add(payload);
  }

  if (coverBytes != null) {
    final payload = [
      0x00, // latin1
      ...ascii.encode('image/jpeg'),
      0x00,
      0x03, // front cover
      0x00, // empty description
      ...coverBytes,
    ];
    frames.add(ascii.encode('APIC'));
    frames.add(_u32BE(payload.length));
    frames.add([0, 0]);
    frames.add(payload);
  }

  final body = frames.takeBytes();
  final out = BytesBuilder(copy: false)
    ..add(ascii.encode('ID3'))
    ..add([3, 0, 0]) // v2.3.0
    ..add(_synchsafe(body.length))
    ..add(body)
    ..add(List<int>.filled(64, 0));
  return out.takeBytes();
}

Uint8List _buildSyntheticFlac({
  required String title,
  required String artist,
  required String album,
  int sampleRate = 44100,
  int durationSec = 100,
  Uint8List? coverBytes,
}) {
  final out = BytesBuilder(copy: false)..add(ascii.encode('fLaC'));

  // 1. STREAMINFO (type=0, 34 bytes)
  final totalSamples = sampleRate * durationSec;
  final streamInfo = Uint8List(34);
  streamInfo[10] = (sampleRate >> 12) & 0xFF;
  streamInfo[11] = (sampleRate >> 4) & 0xFF;
  streamInfo[12] = ((sampleRate & 0x0F) << 4) | 0x02;
  streamInfo[13] = (totalSamples >> 32) & 0x0F;
  streamInfo[14] = (totalSamples >> 24) & 0xFF;
  streamInfo[15] = (totalSamples >> 16) & 0xFF;
  streamInfo[16] = (totalSamples >> 8) & 0xFF;
  streamInfo[17] = totalSamples & 0xFF;
  out
    ..add([0x00, 0x00, 0x00, 34])
    ..add(streamInfo);

  // 2. VORBIS_COMMENT (type=4)
  final comments = [
    'TITLE=$title',
    'ARTIST=$artist',
    'ALBUM=$album',
    'DATE=2024',
    'TRACKNUMBER=3',
    'GENRE=Soundtrack',
  ];
  final vc = BytesBuilder(copy: false);
  final vendor = utf8.encode('MediaNookTest');
  vc
    ..add(_u32LE(vendor.length))
    ..add(vendor)
    ..add(_u32LE(comments.length));
  for (final c in comments) {
    final cb = utf8.encode(c);
    vc
      ..add(_u32LE(cb.length))
      ..add(cb);
  }
  final vcBytes = vc.takeBytes();
  final vcHeaderFlag = coverBytes == null ? (0x80 | 4) : 4;
  out
    ..add([
      vcHeaderFlag,
      (vcBytes.length >> 16) & 0xFF,
      (vcBytes.length >> 8) & 0xFF,
      vcBytes.length & 0xFF,
    ])
    ..add(vcBytes);

  // 3. Optional PICTURE (type=6, last block)
  if (coverBytes != null) {
    final mime = ascii.encode('image/jpeg');
    final pic = BytesBuilder(copy: false)
      ..add(_u32BE(3)) // front cover
      ..add(_u32BE(mime.length))
      ..add(mime)
      ..add(_u32BE(0)) // desc len
      ..add(List<int>.filled(16, 0)) // dims
      ..add(_u32BE(coverBytes.length))
      ..add(coverBytes);
    final picBytes = pic.takeBytes();
    out
      ..add([
        0x80 | 6,
        (picBytes.length >> 16) & 0xFF,
        (picBytes.length >> 8) & 0xFF,
        picBytes.length & 0xFF,
      ])
      ..add(picBytes);
  }
  return out.takeBytes();
}

Uint8List _mp4Box(String type, List<int> payload) {
  final out = BytesBuilder(copy: false)
    ..add(_u32BE(8 + payload.length))
    ..add(latin1.encode(type))
    ..add(payload);
  return out.takeBytes();
}

Uint8List _mp4DataAtom(String atomType, List<int> dataPayload) {
  final dataBox = _mp4Box('data', [...List<int>.filled(8, 0), ...dataPayload]);
  return _mp4Box(atomType, dataBox);
}

Uint8List _buildSyntheticM4b({
  required String title,
  required String narrator,
  required String album,
  int durationSec = 3600,
  Uint8List? coverBytes,
}) {
  final ftyp = _mp4Box('ftyp', ascii.encode('M4B \x00\x00\x00\x00M4B '));

  // mvhd v0 (timescale=1000, duration=durationSec*1000)
  final mvhdPayload = Uint8List(100);
  final ts = _u32BE(1000);
  final dur = _u32BE(durationSec * 1000);
  mvhdPayload.setRange(12, 16, ts);
  mvhdPayload.setRange(16, 20, dur);
  final mvhd = _mp4Box('mvhd', mvhdPayload);

  final ilstBody = BytesBuilder(copy: false)
    ..add(_mp4DataAtom('\xA9nam', utf8.encode(title)))
    ..add(_mp4DataAtom('\xA9ART', utf8.encode(narrator)))
    ..add(_mp4DataAtom('\xA9alb', utf8.encode(album)))
    ..add(_mp4DataAtom('\xA9day', utf8.encode('2026')))
    ..add(_mp4DataAtom('trkn', [0, 0, 0, 2, 0, 12, 0, 0]));
  if (coverBytes != null) {
    ilstBody.add(_mp4DataAtom('covr', coverBytes));
  }
  final ilst = _mp4Box('ilst', ilstBody.takeBytes());
  final meta = _mp4Box('meta', [0, 0, 0, 0, ...ilst]);
  final udta = _mp4Box('udta', meta);
  final moov = _mp4Box('moov', [...mvhd, ...udta]);

  return Uint8List.fromList([...ftyp, ...moov]);
}

Uint8List _buildSyntheticWav({
  required String title,
  required String artist,
  int durationSec = 10,
}) {
  const sampleRate = 8000;
  const byteRate = sampleRate * 2; // 16-bit mono
  final dataLen = byteRate * durationSec;

  final fmtBody = BytesBuilder(copy: false)
    ..add([1, 0]) // PCM
    ..add([1, 0]) // mono
    ..add(_u32LE(sampleRate))
    ..add(_u32LE(byteRate))
    ..add([2, 0, 16, 0]);
  final fmtBytes = fmtBody.takeBytes();

  List<int> subChunk(String id, List<int> payload) => [
        ...ascii.encode(id),
        ..._u32LE(payload.length),
        ...payload,
        if (payload.length.isOdd) 0,
      ];

  final infoBody = [
    ...ascii.encode('INFO'),
    ...subChunk('INAM', [...utf8.encode(title), 0]),
    ...subChunk('IART', [...utf8.encode(artist), 0]),
  ];
  final body = [
    ...ascii.encode('WAVE'),
    ...subChunk('fmt ', fmtBytes),
    ...subChunk('LIST', infoBody),
    ...ascii.encode('data'),
    ..._u32LE(dataLen),
    ...List<int>.filled(64, 0),
  ];

  return Uint8List.fromList([
    ...ascii.encode('RIFF'),
    ..._u32LE(body.length),
    ...body,
  ]);
}

class _MemoryCoverStorage implements CoverStorageService {
  final Map<String, Uint8List> store = {};

  @override
  Future<void> clearAllCovers() async => store.clear();
  @override
  Future<({int removedCount, int freedBytes})> cleanOrphanCovers(
    Set<String> activeCacheKeys,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<void> deleteCover(String cacheKey) async => store.remove(cacheKey);
  @override
  Future<({int removedCount, int freedBytes})> enforceCacheSizeLimit(
    int maxBytes,
  ) async =>
      (removedCount: 0, freedBytes: 0);
  @override
  Future<int> getCoverCacheSizeBytes() async =>
      store.values.fold<int>(0, (s, b) => s + b.length);
  @override
  Future<bool> hasCover(String cacheKey) async => store.containsKey(cacheKey);
  @override
  Future<Uint8List?> readCoverBytes(String cacheKey) async => store[cacheKey];
  @override
  Future<void> writeCoverBytes(String cacheKey, Uint8List bytes) async =>
      store[cacheKey] = bytes;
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

class _InMemoryAudioMetadataService implements AudioMetadataService {
  const _InMemoryAudioMetadataService(this._lyrics);
  final ParsedLyrics _lyrics;

  @override
  Future<ParsedLyrics?> loadLyricsForTrack(String nativeAudioPath) async =>
      _lyrics;

  @override
  Future<AudioTagMetadata?> readTags(
    String nativeFilePath, {
    bool includeCover = false,
  }) async =>
      null;
}

void main() {
  group('1. LrcParser Synced, Bilingual & Plain Lyrics', () {
    test('parses multi-timestamp LRC, offset, bilingual merge & activeIndexAt', () {
      const raw = '''
[ar:SampleArtist]
[ti:SampleTrack]
[offset:500]
[00:02.50]Opening Line
[00:10.00][01:00.00]Chorus Hook
[00:10.00]副歌翻译
''';
      final parsed = LrcParser.parse(raw, sourceLabel: 'track.lrc');
      expect(parsed, isNotNull);
      expect(parsed!.isSynced, isTrue);
      expect(parsed.lines, hasLength(3));
      // Offset 500ms shifts timestamps earlier by 500ms.
      expect(parsed.lines[0].timestamp, const Duration(milliseconds: 2000));
      expect(parsed.lines[0].text, 'Opening Line');

      expect(parsed.lines[1].timestamp, const Duration(milliseconds: 9500));
      expect(parsed.lines[1].text, 'Chorus Hook');
      expect(parsed.lines[1].translation, '副歌翻译');

      expect(parsed.lines[2].timestamp, const Duration(milliseconds: 59500));
      expect(parsed.lines[2].text, 'Chorus Hook');

      expect(parsed.activeIndexAt(const Duration(milliseconds: 1000)), -1);
      expect(parsed.activeIndexAt(const Duration(milliseconds: 5000)), 0);
      expect(parsed.activeIndexAt(const Duration(milliseconds: 12000)), 1);
      expect(parsed.activeIndexAt(const Duration(seconds: 70)), 2);
    });

    test('falls back cleanly to unsynced plain lines', () {
      const raw = 'First plain verse\nSecond plain verse\n';
      final parsed = LrcParser.parse(raw);
      expect(parsed, isNotNull);
      expect(parsed!.isSynced, isFalse);
      expect(parsed.lines.map((l) => l.text), [
        'First plain verse',
        'Second plain verse',
      ]);
      expect(parsed.activeIndexAt(const Duration(seconds: 10)), -1);
    });
  });

  group('2. AudioTagParser Multi-Format Binary Tag & Cover Extraction', () {
    test('extracts MP3 ID3v2.3 tags, lyrics, duration, and APIC cover art', () {
      final cover = _sampleJpegCover();
      final bytes = _buildSyntheticMp3(
        title: 'Sample Song Alpha',
        artist: 'Composer One',
        album: 'Studio Album X',
        year: '2025',
        track: '4/12',
        disc: '2/2',
        durationMs: 245000,
        lyrics: '[00:01.00]Embedded Lyric Line',
        coverBytes: cover,
      );

      final meta = AudioTagParser.parseBytes(bytes, fileName: 'song.mp3');
      expect(meta, isNotNull);
      expect(meta!.title, 'Sample Song Alpha');
      expect(meta.artist, 'Composer One');
      expect(meta.album, 'Studio Album X');
      expect(meta.year, 2025);
      expect(meta.trackNumber, 4);
      expect(meta.discNumber, 2);
      expect(meta.durationSec, 245);
      expect(meta.lyricsText, contains('Embedded Lyric Line'));
      expect(meta.embeddedCoverBytes, isNotNull);
      expect(meta.embeddedCoverBytes!.length, cover.length);
    });

    test('extracts FLAC STREAMINFO duration, Vorbis comments & PICTURE cover', () {
      final cover = _sampleJpegCover();
      final bytes = _buildSyntheticFlac(
        title: 'Lossless Track Beta',
        artist: 'Orchestra Alpha',
        album: 'Symphony Suite',
        durationSec: 185,
        coverBytes: cover,
      );

      final meta = AudioTagParser.parseBytes(bytes, fileName: 'track.flac');
      expect(meta, isNotNull);
      expect(meta!.title, 'Lossless Track Beta');
      expect(meta.artist, 'Orchestra Alpha');
      expect(meta.album, 'Symphony Suite');
      expect(meta.year, 2024);
      expect(meta.trackNumber, 3);
      expect(meta.genre, 'Soundtrack');
      expect(meta.durationSec, 185);
      expect(meta.embeddedCoverBytes, isNotNull);
    });

    test('extracts M4B audiobook mvhd duration, ilst tags & covr artwork', () {
      final cover = _sampleJpegCover();
      final bytes = _buildSyntheticM4b(
        title: 'Audiobook Chapter 02',
        narrator: 'Narrator Alpha',
        album: 'Chronicle Audiobook',
        durationSec: 3600,
        coverBytes: cover,
      );

      final meta = AudioTagParser.parseBytes(bytes, fileName: 'book.m4b');
      expect(meta, isNotNull);
      expect(meta!.title, 'Audiobook Chapter 02');
      expect(meta.artist, 'Narrator Alpha');
      expect(meta.album, 'Chronicle Audiobook');
      expect(meta.year, 2026);
      expect(meta.trackNumber, 2);
      expect(meta.durationSec, 3600);
      expect(meta.embeddedCoverBytes, isNotNull);
    });

    test('extracts WAV duration and LIST/INFO tags', () {
      final bytes = _buildSyntheticWav(
        title: 'Podcast Episode 01',
        artist: 'Host Beta',
        durationSec: 42,
      );
      final meta = AudioTagParser.parseBytes(bytes, fileName: 'ep01.wav');
      expect(meta, isNotNull);
      expect(meta!.title, 'Podcast Episode 01');
      expect(meta.artist, 'Host Beta');
      expect(meta.durationSec, 42);
    });
  });

  group('3. LocalAudioMetadataService Sidecar LRC & Embedded Lyrics', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mn_v27_lrc_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('discovers GBK sidecar .lrc and falls back to embedded ID3 lyrics', () async {
      const svc = LocalAudioMetadataService();

      final track1 = p.join(tempDir.path, 'Track01.mp3');
      final lrc1 = p.join(tempDir.path, 'Track01.lrc');
      await File(track1).writeAsBytes(
        _buildSyntheticMp3(title: 'T1', artist: 'A1', album: 'Alb'),
      );
      const gbkLrc = '[00:01.00]第一句中文歌词\r\n[00:05.00]第二句中文歌词\r\n';
      await File(lrc1).writeAsBytes(const GbkCodec().encode(gbkLrc));

      final loaded1 = await svc.loadLyricsForTrack(track1);
      expect(loaded1, isNotNull);
      expect(loaded1!.isSynced, isTrue);
      expect(loaded1.sourceLabel, 'Track01.lrc');
      expect(loaded1.lines.first.text, '第一句中文歌词');

      // Track 2 has no sidecar .lrc -> falls back to embedded ID3 USLT lyrics.
      final track2 = p.join(tempDir.path, 'Track02.mp3');
      await File(track2).writeAsBytes(
        _buildSyntheticMp3(
          title: 'T2',
          artist: 'A1',
          album: 'Alb',
          lyrics: '[00:03.00]Embedded Sync Lyric',
        ),
      );
      final loaded2 = await svc.loadLyricsForTrack(track2);
      expect(loaded2, isNotNull);
      expect(loaded2!.sourceLabel, '内嵌歌词');
      expect(loaded2.lines.first.text, 'Embedded Sync Lyric');
    });
  });

  group('4. Audio Library Scanner, Cover Extraction & Drop Classification', () {
    late Directory tempRoot;
    late AppDatabase db;
    late _MemoryCoverStorage coverStorage;
    late MediaLibraryScanner scanner;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v27_scan_');
      db = AppDatabase(NativeDatabase.memory());
      coverStorage = _MemoryCoverStorage();
      scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: coverStorage,
        videoThumbnailExtractor: _NoOpVideoThumb(),
        sourceRepository: DriftMediaSourceRepository(db),
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('scans standalone audio & multi-disc album with tags and embedded cover', () async {
      final cover = _sampleJpegCover();

      // 1. Standalone single at root with embedded cover
      final singlePath = p.join(tempRoot.path, 'SoloTrack.mp3');
      await File(singlePath).writeAsBytes(
        _buildSyntheticMp3(
          title: 'Solo Symphony',
          artist: 'Artist Alpha',
          album: 'Singles Collection',
          durationMs: 190000,
          coverBytes: cover,
        ),
      );

      // 2. Multi-disc audiobook / album folder
      final disc1 = Directory(p.join(tempRoot.path, 'ChronicleSeries', 'Disc 1'));
      final disc2 = Directory(p.join(tempRoot.path, 'ChronicleSeries', 'Disc 2'));
      await disc1.create(recursive: true);
      await disc2.create(recursive: true);

      await File(p.join(disc1.path, '02_second.flac')).writeAsBytes(
        _buildSyntheticFlac(
          title: 'Part 1 - Chapter 2',
          artist: 'Narrator Alpha',
          album: 'ChronicleSeries',
          durationSec: 620,
          coverBytes: cover,
        ),
      );
      await File(p.join(disc1.path, '01_first.mp3')).writeAsBytes(
        _buildSyntheticMp3(
          title: 'Part 1 - Chapter 1',
          artist: 'Narrator Alpha',
          album: 'ChronicleSeries',
          track: '1/2',
          disc: '1/2',
          durationMs: 540000,
        ),
      );
      await File(p.join(disc2.path, '01_epilogue.m4b')).writeAsBytes(
        _buildSyntheticM4b(
          title: 'Part 2 - Epilogue',
          narrator: 'Narrator Alpha',
          album: 'ChronicleSeries',
          durationSec: 900,
        ),
      );

      // Verify drag-and-drop recognizes audio files.
      final drop = WindowsFolderDropService.classifyDroppedPaths([
        singlePath,
        p.join(disc2.path, '01_epilogue.m4b'),
      ]);
      expect(drop.files, hasLength(2));
      expect(drop.unsupportedPaths, isEmpty);

      final srcRepo = DriftMediaSourceRepository(db);
      final src = await srcRepo.addSource(
        name: 'Local Audio',
        rootPath: tempRoot.path,
        mediaType: MediaType.audio,
      );

      final res = await scanner.scanSource(src.uuid);
      expect(res.added, 2);

      final libRepo = DriftMediaLibraryRepository(db);
      final items =
          await libRepo.watchItemsByType(MediaType.audio).first;
      expect(items, hasLength(2));

      final single =
          items.firstWhere((e) => e.item.subType == MediaSubType.audioSingle);
      expect(single.item.title, 'Solo Symphony');
      expect(single.item.author, 'Artist Alpha');
      expect(single.item.unitCount, 190);
      expect(single.item.coverCacheKey, isNotNull);
      expect(await coverStorage.hasCover(single.item.coverCacheKey!), isTrue);

      final album =
          items.firstWhere((e) => e.item.subType == MediaSubType.audioAlbum);
      expect(album.item.title, 'ChronicleSeries');
      expect(album.item.author, 'Narrator Alpha');
      expect(album.item.unitCount, 3);
      expect(album.item.coverCacheKey, isNotNull);

      final chapters = await libRepo.getChaptersForItem(album.item.uuid);
      expect(chapters, hasLength(3));
      expect(chapters[0].title, 'Part 1 - Chapter 1');
      expect(chapters[0].seasonName, 'Disc 1');
      expect(chapters[1].title, 'Part 1 - Chapter 2');
      expect(chapters[2].title, 'Part 2 - Epilogue');
      expect(chapters[2].seasonName, 'Disc 2');
    });
  });

  group('5. AudioPlaybackController Queue, Speed, Sleep Timer, Lyrics & Resume', () {
    late Directory tempRoot;
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('mn_v27_ctrl_');
      db = AppDatabase(NativeDatabase.memory());
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      await container.read(appSettingsProvider.future);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('handles queue, live LRC sync, loop/sleep stop, speed presets & audiobook resume',
        () async {
      final albumDir = Directory(p.join(tempRoot.path, 'AudioDrama'));
      await albumDir.create(recursive: true);
      final ep1Path = p.join(albumDir.path, '01.mp3');
      final ep2Path = p.join(albumDir.path, '02.mp3');
      await File(ep1Path).writeAsBytes(
        _buildSyntheticMp3(
          title: 'Episode 1',
          artist: 'Voice Cast',
          album: 'AudioDrama',
          durationMs: 600000,
        ),
      );
      await File(p.join(albumDir.path, '01.lrc')).writeAsString(
        '[00:05.00]Opening Scene\n[00:20.00]Second Scene\n',
      );
      await File(ep2Path).writeAsBytes(
        _buildSyntheticMp3(
          title: 'Episode 2',
          artist: 'Voice Cast',
          album: 'AudioDrama',
          durationMs: 600000,
        ),
      );

      final src = await DriftMediaSourceRepository(db).addSource(
        name: 'Audio Src',
        rootPath: tempRoot.path,
        mediaType: MediaType.audio,
      );
      final scanner = MediaLibraryScanner(
        db: db,
        fileSource: const LocalMediaFileSource(),
        coverStorage: _MemoryCoverStorage(),
        videoThumbnailExtractor: _NoOpVideoThumb(),
        sourceRepository: DriftMediaSourceRepository(db),
      );
      await scanner.scanSource(src.uuid);

      final entry =
          (await DriftMediaLibraryRepository(db).watchItemsByType(MediaType.audio).first)
              .first;
      final ctrl = container.read(audioPlaybackProvider.notifier);

      await ctrl.playItem(entry);
      await ctrl.waitForLyricsLoad();

      var state = container.read(audioPlaybackProvider);
      expect(state.queue, hasLength(2));
      expect(state.currentIndex, 0);
      expect(state.isPlaying, isTrue);
      expect(state.currentLyrics, isNotNull);

      // Seek to 25s -> active lyric becomes 'Second Scene', seekBy(-15s) -> 10s -> 'Opening Scene'.
      await ctrl.seek(const Duration(seconds: 25));
      expect(
        container.read(audioPlaybackProvider).currentLyricLine?.text,
        'Second Scene',
      );
      await ctrl.seekBy(const Duration(seconds: -15));
      expect(
        container.read(audioPlaybackProvider).position,
        const Duration(seconds: 10),
      );
      expect(
        container.read(audioPlaybackProvider).currentLyricLine?.text,
        'Opening Scene',
      );

      // Custom playback speed + persist default preset
      await ctrl.setPlaybackRate(1.65, persistDefault: true);
      await ctrl.addCustomSpeedPreset(1.65);
      expect(container.read(audioPlaybackProvider).playbackRate, 1.65);
      final savedCfg =
          container.read(appSettingsProvider).asData?.value.audioPlayerSettings;
      expect(savedCfg?.defaultPlaybackRate, 1.65);
      expect(savedCfg?.customSpeedPresets, contains(1.65));

      // Move to Episode 2 at 02:30, persist progress, stop, and verify auto-resume restores Episode 2 @ 02:30!
      await ctrl.nextTrack();
      await ctrl.seek(const Duration(minutes: 2, seconds: 30));
      await ctrl.persistProgressNow();
      await ctrl.stopAndClear();
      expect(container.read(audioPlaybackProvider).hasActiveTrack, isFalse);

      await ctrl.playItem(entry, forceResume: true);
      await ctrl.waitForLyricsLoad();
      state = container.read(audioPlaybackProvider);
      expect(state.currentIndex, 1);
      expect(state.currentTrack?.title, 'Episode 2');
      expect(state.position, const Duration(minutes: 2, seconds: 30));

      // Sleep timer "stop after current track" stops playback on track completion.
      ctrl.setSleepTimer(null, stopAfterCurrent: true);
      expect(container.read(audioPlaybackProvider).stopAfterCurrentTrack, isTrue);
      await ctrl.simulateTrackCompletedForTest();
      await ctrl.waitForLyricsLoad();
      expect(container.read(audioPlaybackProvider).isPlaying, isFalse);
      expect(container.read(audioPlaybackProvider).stopAfterCurrentTrack, isFalse);
    });
  });

  group('6. AudioAlbumPage, Mini-Player Bar & Now Playing Lyrics UI', () {
    testWidgets('plays album from Hero, updates persistent mini-player & opens Now Playing',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final coverStorage = _MemoryCoverStorage();
      final sampleLyrics = LrcParser.parse(
        '[00:00.00]First Lyric Banner\n[00:15.00]Second Lyric Banner\n',
        sourceLabel: '01.lrc',
      )!;

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          coverStorageProvider.overrideWithValue(coverStorage),
          audioMetadataServiceProvider
              .overrideWithValue(_InMemoryAudioMetadataService(sampleLyrics)),
        ],
      );
      addTearDown(container.dispose);

      final entry = await tester.runAsync(() async {
        final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
        final src = await DriftMediaSourceRepository(db).addSource(
          name: 'Music',
          rootPath: 'C:/SampleMusic',
          mediaType: MediaType.audio,
        );
        await db.into(db.mediaItemsTable).insert(
              MediaItemsTableCompanion.insert(
                uuid: 'album-ui-1',
                sourceUuid: src.uuid,
                mediaType: MediaType.audio.value,
                subType: MediaSubType.audioAlbum.value,
                title: 'SampleAlbum',
                author: const Value('Studio Band'),
                relativePath: 'SampleAlbum',
                fileSize: const Value(2048),
                fileModifiedAt: nowMs,
                unitCount: const Value(2),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        await db.into(db.mediaChaptersTable).insert(
              MediaChaptersTableCompanion.insert(
                uuid: 'ch-ui-1',
                mediaItemUuid: 'album-ui-1',
                title: 'Track One',
                relativePath: 'SampleAlbum/01.mp3',
                containerType: ChapterContainerType.audioFile.value,
                sortIndex: const Value(0),
                pageCount: const Value(200),
                fileModifiedAt: nowMs,
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        await db.into(db.mediaChaptersTable).insert(
              MediaChaptersTableCompanion.insert(
                uuid: 'ch-ui-2',
                mediaItemUuid: 'album-ui-1',
                title: 'Track Two',
                relativePath: 'SampleAlbum/02.mp3',
                containerType: ChapterContainerType.audioFile.value,
                sortIndex: const Value(1),
                pageCount: const Value(240),
                fileModifiedAt: nowMs,
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        await container.read(appSettingsProvider.future);
        await container.read(itemChaptersProvider('album-ui-1').future);
        return (await DriftMediaLibraryRepository(db)
                .watchItemsByType(MediaType.audio)
                .first)
            .first;
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AudioAlbumPage(entry: entry!),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Album detail hero and tracks render cleanly.
      expect(find.text('SampleAlbum'), findsWidgets);
      expect(find.text('Track One'), findsOneWidget);
      expect(find.text('Track Two'), findsOneWidget);

      // Tap "全部播放" -> persistent bottom mini-player bar activates!
      await tester.tap(find.text('全部播放'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('1.0x'), findsOneWidget);
      expect(find.textContaining('First Lyric Banner'), findsOneWidget);

      // Cycle speed pill on mini-player bar (1.0x -> 1.25x).
      await tester.tap(find.text('1.0x'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('1.25x'), findsOneWidget);

      // Open full Now Playing page via "歌词 / 详情" button.
      await tester.tap(find.text('歌词 / 详情'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AudioNowPlayingPage), findsOneWidget);
      expect(find.text('Second Lyric Banner'), findsOneWidget);

      // Switch to Queue tab in Now Playing page.
      await tester.tap(find.text('播放队列 (2)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Track Two'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
