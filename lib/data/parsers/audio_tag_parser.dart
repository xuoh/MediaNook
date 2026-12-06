import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../core/utils/text_encoding.dart';
import '../../domain/entities/audio_player_entities.dart';

/// Pure-Dart binary metadata, embedded cover art, embedded lyrics, and duration
/// parser for local audio formats:
/// - **MP3** (ID3v2.2 / v2.3 / v2.4 + ID3v1 fallback + MPEG frame duration)
/// - **FLAC** (`STREAMINFO` exact duration + `VORBIS_COMMENT` + `PICTURE`)
/// - **MP4 / M4A / M4B / ALAC** (`moov/mvhd` exact duration + `ilst` tags + `covr`)
/// - **OGG / OPUS** (VorbisComment / `OpusTags` + `METADATA_BLOCK_PICTURE`)
/// - **WAV** (RIFF `fmt ` + `data` exact duration + `LIST/INFO` tags)
abstract final class AudioTagParser {
  static const int _maxHeaderReadBytes = 8 * 1024 * 1024; // 8 MB cap for tags + cover

  /// Reads metadata (and optionally embedded artwork) directly from a native
  /// file path without reading entire multi-hundred-MB lossless files into RAM.
  static Future<AudioTagMetadata?> parseFile(
    String nativePath, {
    bool includeCover = false,
  }) async {
    final file = File(nativePath);
    if (!await file.exists()) return null;
    final raf = await file.open(mode: FileMode.read);
    try {
      final length = await raf.length();
      if (length < 16) return null;
      final ext = p.extension(nativePath).toLowerCase();
      final headLen = length < 64 ? length : 64;
      final head = await raf.read(headLen);

      if (head.length >= 4 &&
          head[0] == 0x66 &&
          head[1] == 0x4C &&
          head[2] == 0x61 &&
          head[3] == 0x43) {
        return await _parseFlac(raf, length, includeCover: includeCover);
      }
      if (head.length >= 8 &&
          head[4] == 0x66 &&
          head[5] == 0x74 &&
          head[6] == 0x79 &&
          head[7] == 0x70) {
        return await _parseMp4(raf, length, includeCover: includeCover);
      }
      if (head.length >= 4 &&
          head[0] == 0x4F &&
          head[1] == 0x67 &&
          head[2] == 0x67 &&
          head[3] == 0x53) {
        return await _parseOgg(raf, length, includeCover: includeCover);
      }
      if (head.length >= 12 &&
          head[0] == 0x52 &&
          head[1] == 0x49 &&
          head[2] == 0x46 &&
          head[3] == 0x46 &&
          head[8] == 0x57 &&
          head[9] == 0x41 &&
          head[10] == 0x56 &&
          head[11] == 0x45) {
        return await _parseWav(raf, length);
      }
      if ((head.length >= 3 &&
              head[0] == 0x49 &&
              head[1] == 0x44 &&
              head[2] == 0x33) ||
          ext == '.mp3') {
        return await _parseMp3(raf, length, includeCover: includeCover);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await raf.close();
    }
  }

  /// Parses audio tags directly from an in-memory byte buffer (handy for unit
  /// tests and embedded streams).
  static AudioTagMetadata? parseBytes(
    Uint8List bytes, {
    String fileName = '',
    bool includeCover = true,
  }) {
    if (bytes.length < 16) return null;
    final ext = p.extension(fileName).toLowerCase();
    if (bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return _parseFlacBytes(bytes, includeCover: includeCover);
    }
    if (bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      return _parseMp4Bytes(bytes, includeCover: includeCover);
    }
    if (bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return _parseOggBytes(bytes, includeCover: includeCover);
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45) {
      return _parseWavBytes(bytes);
    }
    if ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
        ext == '.mp3') {
      return _parseMp3Bytes(bytes, bytes.length, includeCover: includeCover);
    }
    return null;
  }

  // ===========================================================================
  // 1. MP3 (ID3v2.2 / v2.3 / v2.4 + ID3v1 + MPEG Frame Bitrate Duration)
  // ===========================================================================

  static Future<AudioTagMetadata?> _parseMp3(
    RandomAccessFile raf,
    int fileLength, {
    required bool includeCover,
  }) async {
    await raf.setPosition(0);
    final header = await raf.read(10);
    Uint8List? tagSlice;
    var audioStartOffset = 0;

    if (header.length == 10 &&
        header[0] == 0x49 &&
        header[1] == 0x44 &&
        header[2] == 0x33) {
      final tagSize = _readSynchsafeInt(header, 6);
      final totalTagBytes = 10 + tagSize;
      audioStartOffset = totalTagBytes;
      final readLen = totalTagBytes > _maxHeaderReadBytes
          ? _maxHeaderReadBytes
          : (totalTagBytes > fileLength ? fileLength : totalTagBytes);
      await raf.setPosition(0);
      tagSlice = await raf.read(readLen);
    }

    // Read a small sample after ID3v2 header to estimate MPEG duration.
    Uint8List? mpegSample;
    if (audioStartOffset < fileLength) {
      await raf.setPosition(audioStartOffset);
      final rem = fileLength - audioStartOffset;
      mpegSample = await raf.read(rem < 8192 ? rem : 8192);
    }

    // Read trailing 128 bytes for ID3v1 fallback if needed.
    Uint8List? id3v1;
    if (fileLength >= 128) {
      await raf.setPosition(fileLength - 128);
      final tail = await raf.read(128);
      if (tail.length == 128 &&
          tail[0] == 0x54 &&
          tail[1] == 0x41 &&
          tail[2] == 0x47) {
        id3v1 = tail;
      }
    }

    return _parseMp3Parts(
      id3v2Bytes: tagSlice,
      mpegSample: mpegSample,
      id3v1Tail: id3v1,
      audioByteLength:
          (fileLength - audioStartOffset - (id3v1 != null ? 128 : 0))
              .clamp(0, fileLength),
      includeCover: includeCover,
    );
  }

  static AudioTagMetadata? _parseMp3Bytes(
    Uint8List bytes,
    int totalFileLength, {
    required bool includeCover,
  }) {
    var audioStart = 0;
    Uint8List? id3v2;
    if (bytes.length >= 10 &&
        bytes[0] == 0x49 &&
        bytes[1] == 0x44 &&
        bytes[2] == 0x33) {
      final tagSize = _readSynchsafeInt(bytes, 6);
      final end = (10 + tagSize).clamp(10, bytes.length);
      id3v2 = Uint8List.sublistView(bytes, 0, end);
      audioStart = end;
    }
    Uint8List? id3v1;
    if (bytes.length >= 128) {
      final start = bytes.length - 128;
      if (bytes[start] == 0x54 &&
          bytes[start + 1] == 0x41 &&
          bytes[start + 2] == 0x47) {
        id3v1 = Uint8List.sublistView(bytes, start);
      }
    }
    final mpegEnd = (audioStart + 8192).clamp(audioStart, bytes.length);
    final mpegSample =
        audioStart < mpegEnd ? Uint8List.sublistView(bytes, audioStart, mpegEnd) : null;

    return _parseMp3Parts(
      id3v2Bytes: id3v2,
      mpegSample: mpegSample,
      id3v1Tail: id3v1,
      audioByteLength:
          (totalFileLength - audioStart - (id3v1 != null ? 128 : 0))
              .clamp(0, totalFileLength),
      includeCover: includeCover,
    );
  }

  static AudioTagMetadata? _parseMp3Parts({
    Uint8List? id3v2Bytes,
    Uint8List? mpegSample,
    Uint8List? id3v1Tail,
    required int audioByteLength,
    required bool includeCover,
  }) {
    String? title;
    String? artist;
    String? album;
    String? albumArtist;
    String? genre;
    int? year;
    int? trackNumber;
    int? discNumber;
    int? durationSec;
    String? comment;
    String? lyricsText;
    Uint8List? coverBytes;

    if (id3v2Bytes != null && id3v2Bytes.length >= 10) {
      final version = id3v2Bytes[3]; // 2, 3, or 4
      final flags = id3v2Bytes[5];
      final unsync = (flags & 0x80) != 0;
      final hasExtHeader = (flags & 0x40) != 0;
      final declaredSize = _readSynchsafeInt(id3v2Bytes, 6);
      final rawEnd = (10 + declaredSize).clamp(10, id3v2Bytes.length);

      var body = Uint8List.sublistView(id3v2Bytes, 10, rawEnd);
      if (unsync && version <= 3) {
        body = _removeUnsync(body);
      }

      var pos = 0;
      if (hasExtHeader && body.length >= 4) {
        final extSize = version == 4
            ? _readSynchsafeInt(body, 0)
            : _readUint32BE(body, 0);
        pos = (version == 4 ? extSize : extSize + 4).clamp(0, body.length);
      }

      final frameHeaderLen = version == 2 ? 6 : 10;
      while (pos + frameHeaderLen <= body.length) {
        if (body[pos] == 0) break; // Padding reached
        final String frameId;
        final int frameSize;
        var frameFlags = 0;

        if (version == 2) {
          frameId = latin1.decode(body.sublist(pos, pos + 3));
          frameSize =
              (body[pos + 3] << 16) | (body[pos + 4] << 8) | body[pos + 5];
        } else {
          frameId = latin1.decode(body.sublist(pos, pos + 4));
          frameSize = version == 4
              ? _readSynchsafeInt(body, pos + 4)
              : _readUint32BE(body, pos + 4);
          frameFlags = (body[pos + 8] << 8) | body[pos + 9];
        }

        pos += frameHeaderLen;
        if (frameSize <= 0 || pos + frameSize > body.length) break;

        var data = Uint8List.sublistView(body, pos, pos + frameSize);
        pos += frameSize;

        if (version == 4 && (frameFlags & 0x0002) != 0) {
          data = _removeUnsync(data);
        }
        // Skip data length indicator (4 bytes) in v2.4 if set.
        if (version == 4 && (frameFlags & 0x0001) != 0 && data.length >= 4) {
          data = Uint8List.sublistView(data, 4);
        }

        switch (frameId) {
          case 'TIT2':
          case 'TT2':
            title ??= _decodeId3TextFrame(data);
          case 'TPE1':
          case 'TP1':
            artist ??= _decodeId3TextFrame(data);
          case 'TALB':
          case 'TAL':
            album ??= _decodeId3TextFrame(data);
          case 'TPE2':
          case 'TP2':
            albumArtist ??= _decodeId3TextFrame(data);
          case 'TCON':
          case 'TCO':
            genre ??= _decodeId3TextFrame(data);
          case 'TYER':
          case 'TDRC':
          case 'TYE':
            year ??= _extractYear(_decodeId3TextFrame(data));
          case 'TRCK':
          case 'TRK':
            trackNumber ??= _extractSlashNumber(_decodeId3TextFrame(data));
          case 'TPOS':
          case 'TPA':
            discNumber ??= _extractSlashNumber(_decodeId3TextFrame(data));
          case 'TLEN':
          case 'TLE':
            final ms = int.tryParse(_decodeId3TextFrame(data) ?? '');
            if (ms != null && ms > 0) durationSec ??= (ms / 1000).round();
          case 'COMM':
          case 'COM':
            comment ??= _decodeId3CommentOrLyricsFrame(data);
          case 'USLT':
          case 'ULT':
            lyricsText ??= _decodeId3CommentOrLyricsFrame(data);
          case 'APIC':
          case 'PIC':
            if (includeCover && coverBytes == null) {
              coverBytes = _decodeId3PictureFrame(data, isV22: frameId == 'PIC');
            }
        }
      }
    }

    // ID3v1 fallback for legacy MP3 files missing ID3v2 tags.
    if (id3v1Tail != null && id3v1Tail.length == 128) {
      title ??= _cleanId3v1String(id3v1Tail.sublist(3, 33));
      artist ??= _cleanId3v1String(id3v1Tail.sublist(33, 63));
      album ??= _cleanId3v1String(id3v1Tail.sublist(63, 93));
      year ??= _extractYear(_cleanId3v1String(id3v1Tail.sublist(93, 97)));
      if (id3v1Tail[125] == 0 && id3v1Tail[126] > 0) {
        trackNumber ??= id3v1Tail[126];
        comment ??= _cleanId3v1String(id3v1Tail.sublist(97, 125));
      } else {
        comment ??= _cleanId3v1String(id3v1Tail.sublist(97, 127));
      }
    }

    if (durationSec == null && mpegSample != null && audioByteLength > 0) {
      durationSec = _estimateMpegDurationSec(mpegSample, audioByteLength);
    }

    final meta = AudioTagMetadata(
      title: title,
      artist: artist,
      album: album,
      albumArtist: albumArtist,
      genre: genre,
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      durationSec: durationSec,
      comment: comment,
      lyricsText: lyricsText,
      embeddedCoverBytes: coverBytes,
    );
    return (meta.hasAnyMetadata || coverBytes != null || lyricsText != null)
        ? meta
        : null;
  }

  static int? _estimateMpegDurationSec(Uint8List sample, int audioBytes) {
    // MPEG-1 Layer III bitrate table (kbps)
    const bitratesV1L3 = [
      0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0,
    ];
    for (var i = 0; i + 4 <= sample.length; i++) {
      if (sample[i] == 0xFF && (sample[i + 1] & 0xE0) == 0xE0) {
        final versionBits = (sample[i + 1] >> 3) & 0x03;
        final layerBits = (sample[i + 1] >> 1) & 0x03;
        final bitrateIdx = (sample[i + 2] >> 4) & 0x0F;
        final sampleRateIdx = (sample[i + 2] >> 2) & 0x03;
        if (versionBits == 1 || layerBits == 0 || bitrateIdx == 0 || bitrateIdx == 15 || sampleRateIdx == 3) {
          continue;
        }
        if (versionBits == 3 && layerBits == 1) {
          final kbps = bitratesV1L3[bitrateIdx];
          if (kbps > 0) {
            return (audioBytes * 8 / (kbps * 1000)).round();
          }
        }
      }
    }
    return null;
  }

  // ===========================================================================
  // 2. FLAC (STREAMINFO + VORBIS_COMMENT + PICTURE)
  // ===========================================================================

  static Future<AudioTagMetadata?> _parseFlac(
    RandomAccessFile raf,
    int fileLength, {
    required bool includeCover,
  }) async {
    await raf.setPosition(4); // Skip "fLaC"
    final tags = <String, String>{};
    int? durationSec;
    Uint8List? coverBytes;

    var pos = 4;
    while (pos + 4 <= fileLength) {
      await raf.setPosition(pos);
      final blkHdr = await raf.read(4);
      if (blkHdr.length < 4) break;
      final isLast = (blkHdr[0] & 0x80) != 0;
      final type = blkHdr[0] & 0x7F;
      final size = (blkHdr[1] << 16) | (blkHdr[2] << 8) | blkHdr[3];
      pos += 4;
      if (pos + size > fileLength) break;

      if (type == 0 && size >= 18) {
        // STREAMINFO
        final info = await raf.read(18);
        durationSec = _parseFlacStreamInfoDuration(info);
      } else if (type == 4 && size <= _maxHeaderReadBytes) {
        // VORBIS_COMMENT
        final data = await raf.read(size);
        _parseVorbisCommentBlock(data, tags);
      } else if (type == 6 &&
          includeCover &&
          coverBytes == null &&
          size <= _maxHeaderReadBytes) {
        // PICTURE
        final data = await raf.read(size);
        coverBytes = _parseFlacPictureBlock(data);
      }

      pos += size;
      if (isLast) break;
    }

    return _buildFromVorbisMap(
      tags,
      durationSec: durationSec,
      coverBytes: coverBytes,
    );
  }

  static AudioTagMetadata? _parseFlacBytes(
    Uint8List bytes, {
    required bool includeCover,
  }) {
    final tags = <String, String>{};
    int? durationSec;
    Uint8List? coverBytes;

    var pos = 4;
    while (pos + 4 <= bytes.length) {
      final isLast = (bytes[pos] & 0x80) != 0;
      final type = bytes[pos] & 0x7F;
      final size =
          (bytes[pos + 1] << 16) | (bytes[pos + 2] << 8) | bytes[pos + 3];
      pos += 4;
      if (pos + size > bytes.length) break;
      final block = Uint8List.sublistView(bytes, pos, pos + size);
      if (type == 0 && size >= 18) {
        durationSec = _parseFlacStreamInfoDuration(block);
      } else if (type == 4) {
        _parseVorbisCommentBlock(block, tags);
      } else if (type == 6 && includeCover && coverBytes == null) {
        coverBytes = _parseFlacPictureBlock(block);
      }
      pos += size;
      if (isLast) break;
    }

    return _buildFromVorbisMap(
      tags,
      durationSec: durationSec,
      coverBytes: coverBytes,
    );
  }

  static int? _parseFlacStreamInfoDuration(Uint8List info) {
    if (info.length < 18) return null;
    // Bytes 10..17: 20 bits sampleRate, 3 bits channels, 5 bits bps, 36 bits totalSamples
    final sampleRate =
        (info[10] << 12) | (info[11] << 4) | ((info[12] >> 4) & 0x0F);
    final totalSamplesHi = info[13] & 0x0F;
    final totalSamplesLo = _readUint32BE(info, 14);
    final totalSamples = (totalSamplesHi * 0x100000000) + totalSamplesLo;
    if (sampleRate <= 0 || totalSamples <= 0) return null;
    return (totalSamples / sampleRate).round();
  }

  static void _parseVorbisCommentBlock(Uint8List data, Map<String, String> out) {
    if (data.length < 8) return;
    var pos = 0;
    final vendorLen = _readUint32LE(data, pos);
    pos += 4 + vendorLen;
    if (pos + 4 > data.length) return;
    final count = _readUint32LE(data, pos);
    pos += 4;
    for (var i = 0; i < count && pos + 4 <= data.length; i++) {
      final len = _readUint32LE(data, pos);
      pos += 4;
      if (len < 0 || pos + len > data.length) break;
      final entry = utf8.decode(
        Uint8List.sublistView(data, pos, pos + len),
        allowMalformed: true,
      );
      pos += len;
      final eq = entry.indexOf('=');
      if (eq > 0) {
        final k = entry.substring(0, eq).trim().toUpperCase();
        final v = entry.substring(eq + 1).trim();
        if (v.isNotEmpty) {
          out.putIfAbsent(k, () => v);
        }
      }
    }
  }

  static Uint8List? _parseFlacPictureBlock(Uint8List data) {
    if (data.length < 32) return null;
    var pos = 4; // pictureType
    final mimeLen = _readUint32BE(data, pos);
    pos += 4 + mimeLen;
    if (pos + 4 > data.length) return null;
    final descLen = _readUint32BE(data, pos);
    pos += 4 + descLen;
    pos += 16; // width, height, depth, indexed colors
    if (pos + 4 > data.length) return null;
    final imgLen = _readUint32BE(data, pos);
    pos += 4;
    if (imgLen <= 0 || pos + imgLen > data.length) return null;
    return Uint8List.fromList(data.sublist(pos, pos + imgLen));
  }

  static AudioTagMetadata? _buildFromVorbisMap(
    Map<String, String> tags, {
    int? durationSec,
    Uint8List? coverBytes,
  }) {
    var cover = coverBytes;
    if (cover == null && tags['METADATA_BLOCK_PICTURE'] != null) {
      try {
        final rawPic = base64Decode(tags['METADATA_BLOCK_PICTURE']!);
        cover = _parseFlacPictureBlock(rawPic);
      } catch (_) {}
    }

    final meta = AudioTagMetadata(
      title: tags['TITLE'],
      artist: tags['ARTIST'],
      album: tags['ALBUM'],
      albumArtist: tags['ALBUMARTIST'] ?? tags['ALBUM ARTIST'],
      genre: tags['GENRE'],
      year: _extractYear(tags['DATE'] ?? tags['YEAR']),
      trackNumber: _extractSlashNumber(tags['TRACKNUMBER']),
      discNumber: _extractSlashNumber(tags['DISCNUMBER']),
      durationSec: durationSec,
      comment: tags['COMMENT'] ?? tags['DESCRIPTION'],
      lyricsText: tags['LYRICS'] ?? tags['UNSYNCEDLYRICS'],
      embeddedCoverBytes: cover,
    );
    return (meta.hasAnyMetadata || cover != null || meta.lyricsText != null)
        ? meta
        : null;
  }

  // ===========================================================================
  // 3. MP4 / M4A / M4B (ISO BMFF `moov` -> `mvhd` + `udta/meta/ilst`)
  // ===========================================================================

  static Future<AudioTagMetadata?> _parseMp4(
    RandomAccessFile raf,
    int fileLength, {
    required bool includeCover,
  }) async {
    var pos = 0;
    while (pos + 8 <= fileLength) {
      await raf.setPosition(pos);
      final hdr = await raf.read(8);
      if (hdr.length < 8) break;
      var boxSize = _readUint32BE(hdr, 0);
      final boxType = latin1.decode(hdr.sublist(4, 8));
      var headerLen = 8;
      if (boxSize == 1 && pos + 16 <= fileLength) {
        final ext = await raf.read(8);
        boxSize = _readUint64BE(ext, 0);
        headerLen = 16;
      } else if (boxSize == 0) {
        boxSize = fileLength - pos;
      }
      if (boxSize < headerLen || pos + boxSize > fileLength) break;

      if (boxType == 'moov') {
        final payloadLen = boxSize - headerLen;
        if (payloadLen > 0 && payloadLen <= _maxHeaderReadBytes) {
          await raf.setPosition(pos + headerLen);
          final moovBytes = await raf.read(payloadLen);
          return _parseMp4MoovBody(moovBytes, includeCover: includeCover);
        }
        break;
      }
      pos += boxSize;
    }
    return null;
  }

  static AudioTagMetadata? _parseMp4Bytes(
    Uint8List bytes, {
    required bool includeCover,
  }) {
    var pos = 0;
    while (pos + 8 <= bytes.length) {
      var boxSize = _readUint32BE(bytes, pos);
      final boxType = latin1.decode(bytes.sublist(pos + 4, pos + 8));
      var headerLen = 8;
      if (boxSize == 1 && pos + 16 <= bytes.length) {
        boxSize = _readUint64BE(bytes, pos + 8);
        headerLen = 16;
      } else if (boxSize == 0) {
        boxSize = bytes.length - pos;
      }
      if (boxSize < headerLen || pos + boxSize > bytes.length) break;
      if (boxType == 'moov') {
        return _parseMp4MoovBody(
          Uint8List.sublistView(bytes, pos + headerLen, pos + boxSize),
          includeCover: includeCover,
        );
      }
      pos += boxSize;
    }
    return null;
  }

  static AudioTagMetadata? _parseMp4MoovBody(
    Uint8List moov, {
    required bool includeCover,
  }) {
    int? durationSec;
    String? title;
    String? artist;
    String? album;
    String? albumArtist;
    String? genre;
    int? year;
    int? trackNumber;
    int? discNumber;
    String? comment;
    String? lyricsText;
    Uint8List? coverBytes;

    void walkIlst(Uint8List ilst) {
      var pos = 0;
      while (pos + 8 <= ilst.length) {
        final size = _readUint32BE(ilst, pos);
        if (size < 8 || pos + size > ilst.length) break;
        final atom = latin1.decode(ilst.sublist(pos + 4, pos + 8));
        final atomBody = Uint8List.sublistView(ilst, pos + 8, pos + size);
        pos += size;

        // Locate child `data` box inside atomBody.
        var dPos = 0;
        while (dPos + 16 <= atomBody.length) {
          final dSize = _readUint32BE(atomBody, dPos);
          final dType = latin1.decode(atomBody.sublist(dPos + 4, dPos + 8));
          if (dSize < 16 || dPos + dSize > atomBody.length) break;
          if (dType == 'data') {
            final payload =
                Uint8List.sublistView(atomBody, dPos + 16, dPos + dSize);
            String asText() =>
                utf8.decode(payload, allowMalformed: true).trim();
            switch (atom) {
              case '\xA9nam':
                title ??= asText();
              case '\xA9ART':
                artist ??= asText();
              case '\xA9alb':
                album ??= asText();
              case 'aART':
                albumArtist ??= asText();
              case '\xA9gen':
                genre ??= asText();
              case '\xA9day':
                year ??= _extractYear(asText());
              case '\xA9cmt':
                comment ??= asText();
              case '\xA9lyr':
                lyricsText ??= asText();
              case 'trkn':
                if (payload.length >= 4) {
                  final n = (payload[2] << 8) | payload[3];
                  if (n > 0) trackNumber ??= n;
                }
              case 'disk':
                if (payload.length >= 4) {
                  final n = (payload[2] << 8) | payload[3];
                  if (n > 0) discNumber ??= n;
                }
              case 'covr':
                if (includeCover && coverBytes == null && payload.isNotEmpty) {
                  coverBytes = Uint8List.fromList(payload);
                }
            }
            break;
          }
          dPos += dSize;
        }
      }
    }

    void walkContainer(Uint8List data) {
      var pos = 0;
      while (pos + 8 <= data.length) {
        var size = _readUint32BE(data, pos);
        final type = latin1.decode(data.sublist(pos + 4, pos + 8));
        var hdr = 8;
        if (size == 1 && pos + 16 <= data.length) {
          size = _readUint64BE(data, pos + 8);
          hdr = 16;
        } else if (size == 0) {
          size = data.length - pos;
        }
        if (size < hdr || pos + size > data.length) break;
        final body = Uint8List.sublistView(data, pos + hdr, pos + size);
        pos += size;

        if (type == 'mvhd' && body.length >= 20) {
          final ver = body[0];
          if (ver == 0 && body.length >= 20) {
            final timescale = _readUint32BE(body, 12);
            final dur = _readUint32BE(body, 16);
            if (timescale > 0 && dur > 0) durationSec = (dur / timescale).round();
          } else if (ver == 1 && body.length >= 32) {
            final timescale = _readUint32BE(body, 20);
            final dur = _readUint64BE(body, 24);
            if (timescale > 0 && dur > 0) durationSec = (dur / timescale).round();
          }
        } else if (type == 'udta') {
          walkContainer(body);
        } else if (type == 'meta' && body.length > 4) {
          // FullBox: 4 bytes version+flags before child boxes.
          walkContainer(Uint8List.sublistView(body, 4));
        } else if (type == 'ilst') {
          walkIlst(body);
        }
      }
    }

    walkContainer(moov);
    final meta = AudioTagMetadata(
      title: title,
      artist: artist,
      album: album,
      albumArtist: albumArtist,
      genre: genre,
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      durationSec: durationSec,
      comment: comment,
      lyricsText: lyricsText,
      embeddedCoverBytes: coverBytes,
    );
    return (meta.hasAnyMetadata || coverBytes != null || lyricsText != null)
        ? meta
        : null;
  }

  // ===========================================================================
  // 4. OGG / OPUS (VorbisComment / OpusTags)
  // ===========================================================================

  static Future<AudioTagMetadata?> _parseOgg(
    RandomAccessFile raf,
    int fileLength, {
    required bool includeCover,
  }) async {
    await raf.setPosition(0);
    final readLen = fileLength < 256 * 1024 ? fileLength : 256 * 1024;
    final bytes = await raf.read(readLen);
    return _parseOggBytes(bytes, includeCover: includeCover);
  }

  static AudioTagMetadata? _parseOggBytes(
    Uint8List bytes, {
    required bool includeCover,
  }) {
    final tags = <String, String>{};
    // Scan first few Ogg pages for `\x03vorbis` or `OpusTags` packet headers.
    final vorbisIdx = _indexOfBytes(bytes, [0x03, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73]);
    if (vorbisIdx >= 0 && vorbisIdx + 7 < bytes.length) {
      _parseVorbisCommentBlock(Uint8List.sublistView(bytes, vorbisIdx + 7), tags);
    } else {
      final opusIdx = _indexOfBytes(bytes, utf8.encode('OpusTags'));
      if (opusIdx >= 0 && opusIdx + 8 < bytes.length) {
        _parseVorbisCommentBlock(Uint8List.sublistView(bytes, opusIdx + 8), tags);
      }
    }
    if (tags.isEmpty) return null;
    if (!includeCover) {
      tags.remove('METADATA_BLOCK_PICTURE');
    }
    return _buildFromVorbisMap(tags);
  }

  // ===========================================================================
  // 5. WAV (RIFF `fmt ` + `data` duration + `LIST/INFO`)
  // ===========================================================================

  static Future<AudioTagMetadata?> _parseWav(
    RandomAccessFile raf,
    int fileLength,
  ) async {
    await raf.setPosition(0);
    final head = await raf.read(fileLength < 65536 ? fileLength : 65536);
    return _parseWavBytes(head, totalFileLength: fileLength);
  }

  static AudioTagMetadata? _parseWavBytes(
    Uint8List bytes, {
    int? totalFileLength,
  }) {
    if (bytes.length < 12) return null;
    var byteRate = 0;
    var dataSize = 0;
    String? title;
    String? artist;
    String? album;
    int? year;
    String? comment;

    var pos = 12;
    while (pos + 8 <= bytes.length) {
      final chunkId = latin1.decode(bytes.sublist(pos, pos + 4));
      final chunkSize = _readUint32LE(bytes, pos + 4);
      pos += 8;
      if (chunkId == 'fmt ' && pos + 12 <= bytes.length) {
        byteRate = _readUint32LE(bytes, pos + 8);
      } else if (chunkId == 'data') {
        dataSize = chunkSize;
      } else if (chunkId == 'LIST' &&
          pos + 4 <= bytes.length &&
          latin1.decode(bytes.sublist(pos, pos + 4)) == 'INFO') {
        final end = (pos + chunkSize).clamp(pos + 4, bytes.length);
        var iPos = pos + 4;
        while (iPos + 8 <= end) {
          final id = latin1.decode(bytes.sublist(iPos, iPos + 4));
          final sz = _readUint32LE(bytes, iPos + 4);
          iPos += 8;
          if (iPos + sz > end) break;
          final val = _cleanNullTerminated(
            Uint8List.sublistView(bytes, iPos, iPos + sz),
          );
          switch (id) {
            case 'INAM':
              title ??= val;
            case 'IART':
              artist ??= val;
            case 'IPRD':
              album ??= val;
            case 'ICRD':
              year ??= _extractYear(val);
            case 'ICMT':
              comment ??= val;
          }
          iPos += sz + (sz.isOdd ? 1 : 0);
        }
      }
      final next = pos + chunkSize + (chunkSize.isOdd ? 1 : 0);
      if (next <= pos || next > bytes.length) break;
      pos = next;
    }

    int? durationSec;
    if (byteRate > 0) {
      final effectiveData =
          dataSize > 0 ? dataSize : ((totalFileLength ?? bytes.length) - 44);
      if (effectiveData > 0) {
        durationSec = (effectiveData / byteRate).round();
      }
    }

    final meta = AudioTagMetadata(
      title: title,
      artist: artist,
      album: album,
      year: year,
      durationSec: durationSec,
      comment: comment,
    );
    return meta.hasAnyMetadata ? meta : null;
  }

  // ===========================================================================
  // Helpers (ID3 text encodings, integers, cleanup)
  // ===========================================================================

  static int _readSynchsafeInt(Uint8List b, int offset) =>
      ((b[offset] & 0x7F) << 21) |
      ((b[offset + 1] & 0x7F) << 14) |
      ((b[offset + 2] & 0x7F) << 7) |
      (b[offset + 3] & 0x7F);

  static int _readUint32BE(Uint8List b, int offset) =>
      (b[offset] << 24) |
      (b[offset + 1] << 16) |
      (b[offset + 2] << 8) |
      b[offset + 3];

  static int _readUint64BE(Uint8List b, int offset) {
    final hi = _readUint32BE(b, offset);
    final lo = _readUint32BE(b, offset + 4);
    return (hi * 0x100000000) + lo;
  }

  static int _readUint32LE(Uint8List b, int offset) =>
      b[offset] |
      (b[offset + 1] << 8) |
      (b[offset + 2] << 16) |
      (b[offset + 3] << 24);

  static Uint8List _removeUnsync(Uint8List raw) {
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < raw.length; i++) {
      out.addByte(raw[i]);
      if (raw[i] == 0xFF && i + 1 < raw.length && raw[i + 1] == 0x00) {
        i++; // Skip inserted 0x00
      }
    }
    return out.takeBytes();
  }

  static String? _decodeId3TextFrame(Uint8List data) {
    if (data.length < 2) return null;
    final encoding = data[0];
    final payload = Uint8List.sublistView(data, 1);
    final text = _decodeId3String(payload, encoding)?.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static String? _decodeId3CommentOrLyricsFrame(Uint8List data) {
    if (data.length < 5) return null;
    final encoding = data[0];
    // Bytes 1..3: ISO-639-2 language code
    var pos = 4;
    if (encoding == 1 || encoding == 2) {
      // UTF-16 null terminator (0x00 0x00) for short content descriptor.
      while (pos + 1 < data.length) {
        if (data[pos] == 0 && data[pos + 1] == 0) {
          pos += 2;
          break;
        }
        pos += 2;
      }
    } else {
      while (pos < data.length && data[pos] != 0) {
        pos++;
      }
      if (pos < data.length) pos++;
    }
    if (pos >= data.length) return null;
    final text =
        _decodeId3String(Uint8List.sublistView(data, pos), encoding)?.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static Uint8List? _decodeId3PictureFrame(
    Uint8List data, {
    required bool isV22,
  }) {
    if (data.length < 10) return null;
    final encoding = data[0];
    var pos = 1;
    if (isV22) {
      pos += 3; // 3-byte image format ("JPG" / "PNG")
    } else {
      while (pos < data.length && data[pos] != 0) {
        pos++;
      }
      pos++; // skip null terminator after MIME type
    }
    if (pos >= data.length) return null;
    pos++; // skip picture type byte
    if (encoding == 1 || encoding == 2) {
      while (pos + 1 < data.length) {
        if (data[pos] == 0 && data[pos + 1] == 0) {
          pos += 2;
          break;
        }
        pos += 2;
      }
    } else {
      while (pos < data.length && data[pos] != 0) {
        pos++;
      }
      pos++;
    }
    if (pos >= data.length) return null;
    return Uint8List.fromList(data.sublist(pos));
  }

  static String? _decodeId3String(Uint8List bytes, int encoding) {
    if (bytes.isEmpty) return null;
    // Strip trailing null bytes
    var end = bytes.length;
    if (encoding == 1 || encoding == 2) {
      while (end >= 2 && bytes[end - 1] == 0 && bytes[end - 2] == 0) {
        end -= 2;
      }
    } else {
      while (end > 0 && bytes[end - 1] == 0) {
        end--;
      }
    }
    if (end <= 0) return null;
    final slice = Uint8List.sublistView(bytes, 0, end);
    switch (encoding) {
      case 0:
        // Many CJK ID3v2.3 tags write GBK/Big5/Shift-JIS into encoding=0.
        return TextEncodingDetector.decodeBytes(slice).text;
      case 1:
        if (slice.length >= 2 && slice[0] == 0xFE && slice[1] == 0xFF) {
          return TextEncodingDetector.decodeWithEncoding(
            slice,
            TextEncoding.utf16be,
          ).text;
        }
        return TextEncodingDetector.decodeWithEncoding(
          slice,
          TextEncoding.utf16le,
        ).text;
      case 2:
        return TextEncodingDetector.decodeWithEncoding(
          slice,
          TextEncoding.utf16be,
        ).text;
      case 3:
      default:
        return utf8.decode(slice, allowMalformed: true);
    }
  }

  static String? _cleanId3v1String(List<int> slice) {
    var end = slice.length;
    while (end > 0 && (slice[end - 1] == 0 || slice[end - 1] == 0x20)) {
      end--;
    }
    if (end <= 0) return null;
    final text = TextEncodingDetector.decodeBytes(
      Uint8List.fromList(slice.sublist(0, end)),
    ).text.trim();
    return text.isEmpty ? null : text;
  }

  static String? _cleanNullTerminated(Uint8List slice) {
    var end = slice.length;
    while (end > 0 && slice[end - 1] == 0) {
      end--;
    }
    if (end <= 0) return null;
    final text = TextEncodingDetector.decodeBytes(
      Uint8List.sublistView(slice, 0, end),
    ).text.trim();
    return text.isEmpty ? null : text;
  }

  static int? _extractYear(String? raw) {
    if (raw == null) return null;
    final m = RegExp(r'(1[89]|20|21)\d\d').firstMatch(raw);
    if (m == null) return null;
    return int.tryParse(m.group(0)!);
  }

  static int? _extractSlashNumber(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final head = raw.trim().split('/').first.trim();
    final n = int.tryParse(head);
    return (n != null && n > 0) ? n : null;
  }

  static int _indexOfBytes(Uint8List haystack, List<int> needle) {
    if (needle.isEmpty || haystack.length < needle.length) return -1;
    final limit = haystack.length - needle.length;
    for (var i = 0; i <= limit; i++) {
      var matched = true;
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) {
          matched = false;
          break;
        }
      }
      if (matched) return i;
    }
    return -1;
  }
}
