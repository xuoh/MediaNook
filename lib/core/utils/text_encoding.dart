import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart' show shiftJis;
import 'package:enough_convert/enough_convert.dart';

/// Supported text encodings for TXT books, NFO metadata, and legacy ZIP entries.
enum TextEncoding {
  utf8('UTF-8'),
  gbk('GBK / GB18030'),
  big5('Big5'),
  shiftJis('Shift-JIS'),
  utf16le('UTF-16 LE'),
  utf16be('UTF-16 BE'),
  latin1('Latin-1');

  const TextEncoding(this.label);

  final String label;
}

/// Detected encoding result for TXT files, NFO files, and non-UTF8 ZIP entries.
class DecodedText {
  const DecodedText({
    required this.text,
    required this.encodingName,
    this.encoding = TextEncoding.utf8,
  });

  final String text;
  final String encodingName;
  final TextEncoding encoding;
}

/// Pure Dart text encoding detector & decoder supporting UTF-8, UTF-16 (LE/BE),
/// GBK / GB18030, Big5 (Traditional Chinese), Shift-JIS, and Latin-1 fallback.
class TextEncodingDetector {
  const TextEncodingDetector._();

  static const int _sampleSize = 256 * 1024;
  static const GbkCodec _gbkCodec = GbkCodec(allowInvalid: true);
  static const Big5Codec _big5Codec = Big5Codec(allowInvalid: true);

  /// High-frequency characters across both Simplified and Traditional Chinese.
  /// Decoding GBK bytes as Big5 (or vice versa) maps common prose into rare
  /// codepoints, so counting hits reliably separates GBK from Big5.
  static final Set<int> _commonChineseChars = (
    '的一是不了人我在有他中上大和地到以要就出可也你生能而子那得之年下自作里用道行所然家事成方'
    '多去法如都同起看天分好小心她本前但因只想日者意力它十此已工情明性知全三又正外高由很最重物手向文相'
    '個們來時會過對說開進學現發經動還點體機書長見問頭實關與無東風萬劍龍雲國後裡話愛沒樣讓給從當着將'
  ).codeUnits.toSet();

  /// Detects the most likely [TextEncoding] of [bytes] without allocating
  /// full-document strings when [bytes] is large.
  static TextEncoding detectEncoding(Uint8List bytes) {
    final n = bytes.length;
    if (n == 0) return TextEncoding.utf8;

    if (n >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return TextEncoding.utf8;
    }
    if (n >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return TextEncoding.utf16le;
    }
    if (n >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return TextEncoding.utf16be;
    }

    final truncated = n > _sampleSize;
    final sample = truncated
        ? Uint8List.sublistView(bytes, 0, _sampleSize)
        : bytes;

    final utf16 = _guessUtf16(sample);
    if (utf16 != null) return utf16;

    if (_isValidUtf8(sample, allowCutTail: truncated)) {
      return TextEncoding.utf8;
    }

    final cjkSample = sample.length > 32768
        ? Uint8List.sublistView(sample, 0, 32768)
        : sample;

    final gbkText = _gbkCodec.decode(cjkSample);
    final big5Text = _big5Codec.decode(cjkSample);
    final sjisText = _tryDecode(cjkSample, shiftJis);

    final gbkScore = _scoreChinese(gbkText);
    final big5Score = _scoreChinese(big5Text);
    final sjisScore = sjisText == null ? -1000000 : _scoreJapanese(sjisText);

    if (sjisScore > gbkScore && sjisScore > big5Score && sjisScore > 0) {
      return TextEncoding.shiftJis;
    }
    if (big5Score > gbkScore && big5Score > 0) {
      return TextEncoding.big5;
    }
    if (gbkScore >= 0 || big5Score >= 0) {
      return TextEncoding.gbk;
    }
    return TextEncoding.latin1;
  }

  /// Decodes [bytes] using an explicit [encoding].
  static DecodedText decodeWithEncoding(Uint8List bytes, TextEncoding encoding) {
    if (bytes.isEmpty) {
      return DecodedText(
        text: '',
        encodingName: encoding.label,
        encoding: encoding,
      );
    }
    switch (encoding) {
      case TextEncoding.utf8:
        final hasBom = bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF;
        return DecodedText(
          text: utf8.decode(
            hasBom ? Uint8List.sublistView(bytes, 3) : bytes,
            allowMalformed: true,
          ),
          encodingName: hasBom ? 'UTF-8 (BOM)' : 'UTF-8',
          encoding: TextEncoding.utf8,
        );
      case TextEncoding.utf16le:
        return DecodedText(
          text: _decodeUtf16(bytes, Endian.little),
          encodingName: 'UTF-16 LE',
          encoding: TextEncoding.utf16le,
        );
      case TextEncoding.utf16be:
        return DecodedText(
          text: _decodeUtf16(bytes, Endian.big),
          encodingName: 'UTF-16 BE',
          encoding: TextEncoding.utf16be,
        );
      case TextEncoding.gbk:
        return DecodedText(
          text: _gbkCodec.decode(bytes),
          encodingName: TextEncoding.gbk.label,
          encoding: TextEncoding.gbk,
        );
      case TextEncoding.big5:
        return DecodedText(
          text: _big5Codec.decode(bytes),
          encodingName: TextEncoding.big5.label,
          encoding: TextEncoding.big5,
        );
      case TextEncoding.shiftJis:
        return DecodedText(
          text: _safeDecode(bytes, shiftJis),
          encodingName: TextEncoding.shiftJis.label,
          encoding: TextEncoding.shiftJis,
        );
      case TextEncoding.latin1:
        return DecodedText(
          text: latin1.decode(bytes, allowInvalid: true),
          encodingName: TextEncoding.latin1.label,
          encoding: TextEncoding.latin1,
        );
    }
  }

  /// Decodes arbitrary text bytes (such as a local TXT book or `.nfo` file)
  /// with BOM, UTF-8 stream validation, and GBK / Big5 / Shift-JIS frequency scoring.
  static DecodedText decodeBytes(Uint8List bytes) {
    final encoding = detectEncoding(bytes);
    return decodeWithEncoding(bytes, encoding);
  }

  /// Decodes a ZIP entry filename. If [isUtf8FlagSet] is true, uses UTF-8;
  /// otherwise tries strict UTF-8 first and falls back to Shift-JIS / Big5 / GBK.
  static String decodeZipFilename(
    Uint8List rawBytes, {
    required bool isUtf8FlagSet,
  }) {
    if (rawBytes.isEmpty) return '';
    if (isUtf8FlagSet) {
      return utf8.decode(rawBytes, allowMalformed: true);
    }

    // Strict UTF-8 first (many archivers write UTF-8 without setting bit 11).
    if (_isValidUtf8(rawBytes, allowCutTail: false)) {
      return utf8.decode(rawBytes, allowMalformed: true);
    }

    final gbkText = _gbkCodec.decode(rawBytes);
    final big5Text = _big5Codec.decode(rawBytes);
    final sjisText = _tryDecode(rawBytes, shiftJis);

    final gbkScore = _scoreChinese(gbkText);
    final big5Score = _scoreChinese(big5Text);
    final sjisScore = sjisText == null
        ? -1000000
        : _scoreJapanese(sjisText, preferJapaneseKana: true);

    if (sjisScore > gbkScore && sjisScore > big5Score && sjisScore > 0) {
      return sjisText!;
    }
    if (big5Score > gbkScore && big5Score > 0) {
      return big5Text;
    }
    return gbkText;
  }

  static TextEncoding? _guessUtf16(Uint8List sample) {
    final limit = sample.length < 8192 ? sample.length : 8192;
    if (limit < 4) return null;
    var zeroEven = 0;
    var zeroOdd = 0;
    for (var i = 0; i < limit; i++) {
      if (sample[i] == 0) {
        if (i.isEven) {
          zeroEven++;
        } else {
          zeroOdd++;
        }
      }
    }
    if (zeroEven + zeroOdd == 0) return null;
    return zeroOdd >= zeroEven ? TextEncoding.utf16le : TextEncoding.utf16be;
  }

  static bool _isValidUtf8(Uint8List bytes, {required bool allowCutTail}) {
    final n = bytes.length;
    var i = 0;
    while (i < n) {
      final b = bytes[i];
      if (b < 0x80) {
        i++;
        continue;
      }
      final int extra;
      if (b >= 0xC2 && b <= 0xDF) {
        extra = 1;
      } else if (b >= 0xE0 && b <= 0xEF) {
        extra = 2;
      } else if (b >= 0xF0 && b <= 0xF4) {
        extra = 3;
      } else {
        return false;
      }
      if (i + extra >= n) {
        if (!allowCutTail) return false;
        for (var k = i + 1; k < n; k++) {
          if ((bytes[k] & 0xC0) != 0x80) return false;
        }
        return true;
      }
      for (var k = 1; k <= extra; k++) {
        if ((bytes[i + k] & 0xC0) != 0x80) return false;
      }
      i += extra + 1;
    }
    return true;
  }

  static String _decodeUtf16(Uint8List bytes, Endian endian) {
    final data = ByteData.sublistView(bytes);
    final count = bytes.length ~/ 2;
    final units = Uint16List(count);
    for (var i = 0; i < count; i++) {
      units[i] = data.getUint16(i * 2, endian);
    }
    final start = count > 0 && units[0] == 0xFEFF ? 1 : 0;
    return String.fromCharCodes(units, start);
  }

  static String? _tryDecode(Uint8List bytes, Encoding encoding) {
    try {
      return encoding.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  static String _safeDecode(Uint8List bytes, Encoding encoding) {
    try {
      return encoding.decode(bytes);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  static int _scoreChinese(String text) {
    var score = 0;
    for (final rune in text.runes) {
      if (rune == 0xFFFD) {
        score -= 24;
      } else if (_commonChineseChars.contains(rune)) {
        score += 10;
      } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
        score += 2;
      } else if ((rune >= 0x3000 && rune <= 0x303F) ||
          (rune >= 0xFF00 && rune <= 0xFFEF)) {
        score += 3;
      } else if (rune >= 0x20 && rune <= 0x7E) {
        score += 1;
      } else if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        score += 1;
      } else if (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F)) {
        score -= 16;
      } else {
        score -= 3;
      }
    }
    return score;
  }

  static int _scoreJapanese(String text, {bool preferJapaneseKana = false}) {
    var score = 0;
    var kanaCount = 0;
    for (final rune in text.runes) {
      if (rune == 0xFFFD) {
        score -= 30;
      } else if ((rune >= 0x3040 && rune <= 0x309F) ||
          (rune >= 0x30A0 && rune <= 0x30FF)) {
        kanaCount++;
        score += preferJapaneseKana ? 14 : 11;
      } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
        score += 3;
      } else if ((rune >= 0x3000 && rune <= 0x303F) ||
          (rune >= 0xFF00 && rune <= 0xFFEF)) {
        score += 3;
      } else if (rune >= 0x20 && rune <= 0x7E) {
        score += 1;
      } else if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        score += 1;
      } else if (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F)) {
        score -= 16;
      } else {
        score -= 4;
      }
    }
    // Without any Hiragana/Katakana, prefer Chinese codepages over Shift-JIS.
    if (kanaCount == 0) return score - 20;
    return score;
  }
}
