import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dart_des/dart_des.dart';
import 'package:pointycastle/api.dart' as pc;
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';

/// Pure-Dart cryptographic primitives exposed to the sandboxed QuickJS rule
/// engine (`java.createSymmetricCrypto`, `java.aesDecodeToString`,
/// `java.md5Encode`, and the lightweight `javax.crypto.Cipher` /
/// `android.util.Base64` compatibility shim).
abstract final class OnlineJsCrypto {
  /// Performs standard Java/Legado symmetric encryption or decryption
  /// (e.g. `AES/CBC/PKCS5Padding`, `AES/ECB/PKCS5Padding`,
  /// `DES/CBC/PKCS5Padding`, `DESede/CBC/PKCS5Padding`).
  static Uint8List symmetricTransform({
    required String transformation,
    required bool encrypt,
    required Uint8List data,
    required Uint8List key,
    Uint8List? iv,
  }) {
    final parts = transformation
        .trim()
        .split('/')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final algoRaw = (parts.isNotEmpty ? parts[0] : 'AES').toUpperCase();
    final modeRaw = (parts.length >= 2 ? parts[1] : 'ECB').toUpperCase();
    final padRaw =
        (parts.length >= 3 ? parts[2] : 'PKCS5PADDING').toUpperCase();

    final isCbc = modeRaw == 'CBC';
    final blockSize = (algoRaw == 'AES') ? 16 : 8;

    final preparedInput = encrypt
        ? _pad(data, blockSize, padRaw)
        : Uint8List.fromList(data);

    if (preparedInput.isEmpty) return Uint8List(0);
    if (preparedInput.length % blockSize != 0) {
      throw ArgumentError(
        'Input length ${preparedInput.length} is not a multiple of block size $blockSize for $transformation',
      );
    }

    Uint8List rawOut;
    switch (algoRaw) {
      case 'AES':
        rawOut = _runAes(
          encrypt: encrypt,
          isCbc: isCbc,
          input: preparedInput,
          key: _normalizeAesKey(key),
          iv: _normalizeIv(iv, 16),
        );
      case 'DES':
        rawOut = _runDes(
          encrypt: encrypt,
          isCbc: isCbc,
          input: preparedInput,
          key: _normalizeDesKey(key),
          iv: _normalizeIv(iv, 8),
        );
      case 'DESEDE':
      case '3DES':
      case 'TRIPLEDES':
      case 'DES-EDE3':
      case 'DES-EDE':
        rawOut = _runDesEde(
          encrypt: encrypt,
          isCbc: isCbc,
          input: preparedInput,
          key: _normalizeDesEdeKey(key),
          iv: _normalizeIv(iv, 8),
        );
      default:
        throw UnsupportedError('Unsupported cipher algorithm: $algoRaw');
    }

    return encrypt ? rawOut : _unpad(rawOut, blockSize, padRaw);
  }

  static Uint8List _runAes({
    required bool encrypt,
    required bool isCbc,
    required Uint8List input,
    required Uint8List key,
    required Uint8List iv,
  }) {
    final pc.BlockCipher cipher = isCbc ? CBCBlockCipher(AESEngine()) : AESEngine();
    final pc.CipherParameters params = isCbc
        ? pc.ParametersWithIV<pc.KeyParameter>(pc.KeyParameter(key), iv)
        : pc.KeyParameter(key);
    cipher.init(encrypt, params);

    final out = Uint8List(input.length);
    for (var offset = 0; offset < input.length; offset += 16) {
      cipher.processBlock(input, offset, out, offset);
    }
    return out;
  }

  /// Standard NIST DES-ECB / DES-CBC with explicit outer CBC chaining.
  static Uint8List _runDes({
    required bool encrypt,
    required bool isCbc,
    required Uint8List input,
    required Uint8List key,
    required Uint8List iv,
  }) {
    final ecb = DES(
      key: key,
      mode: DESMode.ECB,
      paddingType: DESPaddingType.None,
    );
    return _runBlock64(
      encrypt: encrypt,
      isCbc: isCbc,
      input: input,
      iv: iv,
      processBlock: (block) => encrypt
          ? Uint8List.fromList(ecb.encrypt(block))
          : Uint8List.fromList(ecb.decrypt(block)),
    );
  }

  /// Standard NIST SP 800-67 / Java `DESede` (EDE3) with explicit outer CBC
  /// chaining (`C_i = E_K3(D_K2(E_K1(P_i ^ C_{i-1})))`,
  /// `P_i = D_K1(E_K2(D_K3(C_i))) ^ C_{i-1}`).
  static Uint8List _runDesEde({
    required bool encrypt,
    required bool isCbc,
    required Uint8List input,
    required Uint8List key,
    required Uint8List iv,
  }) {
    final k1 = DES(
      key: key.sublist(0, 8),
      mode: DESMode.ECB,
      paddingType: DESPaddingType.None,
    );
    final k2 = DES(
      key: key.sublist(8, 16),
      mode: DESMode.ECB,
      paddingType: DESPaddingType.None,
    );
    final k3 = DES(
      key: key.sublist(16, 24),
      mode: DESMode.ECB,
      paddingType: DESPaddingType.None,
    );

    return _runBlock64(
      encrypt: encrypt,
      isCbc: isCbc,
      input: input,
      iv: iv,
      processBlock: (block) {
        if (encrypt) {
          final s1 = k1.encrypt(block);
          final s2 = k2.decrypt(s1);
          return Uint8List.fromList(k3.encrypt(s2));
        } else {
          final s1 = k3.decrypt(block);
          final s2 = k2.encrypt(s1);
          return Uint8List.fromList(k1.decrypt(s2));
        }
      },
    );
  }

  static Uint8List _runBlock64({
    required bool encrypt,
    required bool isCbc,
    required Uint8List input,
    required Uint8List iv,
    required Uint8List Function(List<int> block) processBlock,
  }) {
    final out = Uint8List(input.length);
    var prev = Uint8List.fromList(iv);
    final work = Uint8List(8);

    for (var offset = 0; offset < input.length; offset += 8) {
      if (encrypt) {
        for (var i = 0; i < 8; i++) {
          work[i] = isCbc ? (input[offset + i] ^ prev[i]) : input[offset + i];
        }
        final c = processBlock(work);
        out.setRange(offset, offset + 8, c);
        if (isCbc) prev = c;
      } else {
        final cipherBlock = input.sublist(offset, offset + 8);
        final p = processBlock(cipherBlock);
        for (var i = 0; i < 8; i++) {
          out[offset + i] = isCbc ? (p[i] ^ prev[i]) : p[i];
        }
        if (isCbc) prev = cipherBlock;
      }
    }
    return out;
  }

  static Uint8List _normalizeAesKey(Uint8List key) {
    if (key.length == 16 || key.length == 24 || key.length == 32) return key;
    final target = key.length < 16
        ? 16
        : (key.length < 24 ? 24 : 32);
    final out = Uint8List(target);
    final copyLen = key.length < target ? key.length : target;
    out.setRange(0, copyLen, key);
    return out;
  }

  static Uint8List _normalizeDesKey(Uint8List key) {
    if (key.length == 8) return key;
    final out = Uint8List(8);
    final copyLen = key.length < 8 ? key.length : 8;
    out.setRange(0, copyLen, key);
    return out;
  }

  static Uint8List _normalizeDesEdeKey(Uint8List key) {
    if (key.length == 24) return key;
    final out = Uint8List(24);
    if (key.length == 16) {
      // Standard 2-key 3DES: K1 || K2 || K1
      out.setRange(0, 16, key);
      out.setRange(16, 24, key.sublist(0, 8));
      return out;
    }
    final copyLen = key.length < 24 ? key.length : 24;
    out.setRange(0, copyLen, key);
    return out;
  }

  static Uint8List _normalizeIv(Uint8List? iv, int blockSize) {
    final out = Uint8List(blockSize);
    if (iv == null || iv.isEmpty) return out;
    final copyLen = iv.length < blockSize ? iv.length : blockSize;
    out.setRange(0, copyLen, iv);
    return out;
  }

  static Uint8List _pad(Uint8List data, int blockSize, String padding) {
    if (padding == 'NOPADDING') {
      if (data.length % blockSize == 0) return Uint8List.fromList(data);
      final padLen = blockSize - (data.length % blockSize);
      return Uint8List(data.length + padLen)..setRange(0, data.length, data);
    }
    if (padding == 'ZEROPADDING' || padding == 'ZEROBYTEPADDING') {
      final rem = data.length % blockSize;
      if (rem == 0) return Uint8List.fromList(data);
      final padLen = blockSize - rem;
      return Uint8List(data.length + padLen)..setRange(0, data.length, data);
    }
    // PKCS5 / PKCS7 padding
    final padLen = blockSize - (data.length % blockSize);
    final out = Uint8List(data.length + padLen);
    out.setRange(0, data.length, data);
    for (var i = data.length; i < out.length; i++) {
      out[i] = padLen;
    }
    return out;
  }

  static Uint8List _unpad(Uint8List data, int blockSize, String padding) {
    if (data.isEmpty || padding == 'NOPADDING') return data;
    if (padding == 'ZEROPADDING' || padding == 'ZEROBYTEPADDING') {
      var end = data.length;
      while (end > 0 && data[end - 1] == 0) {
        end--;
      }
      return data.sublist(0, end);
    }
    // PKCS5 / PKCS7 unpadding
    final padLen = data.last;
    if (padLen < 1 || padLen > blockSize || padLen > data.length) {
      return data;
    }
    for (var i = data.length - padLen; i < data.length; i++) {
      if (data[i] != padLen) return data;
    }
    return data.sublist(0, data.length - padLen);
  }

  /// Decodes standard, URL-safe, whitespace-containing, or unpadded Base64.
  static Uint8List base64DecodeTolerant(String input) {
    var clean = input
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll('-', '+')
        .replaceAll('_', '/');
    if (clean.isEmpty) return Uint8List(0);
    final rem = clean.length % 4;
    if (rem == 2) clean = '$clean==';
    if (rem == 3) clean = '$clean=';
    return Uint8List.fromList(base64Decode(clean));
  }

  static String base64EncodeStandard(List<int> bytes, {bool urlSafe = false}) {
    return urlSafe ? base64UrlEncode(bytes) : base64Encode(bytes);
  }

  static String hexEncode(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static Uint8List hexDecode(String hex) {
    final clean = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    final len = clean.length ~/ 2;
    final out = Uint8List(len);
    for (var i = 0; i < len; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String md5Hex(String text) =>
      crypto.md5.convert(utf8.encode(text)).toString();

  static String md5Hex16(String text) {
    final full = md5Hex(text);
    return full.length >= 24 ? full.substring(8, 24) : full;
  }

  static String sha1Hex(String text) =>
      crypto.sha1.convert(utf8.encode(text)).toString();

  static String sha256Hex(String text) =>
      crypto.sha256.convert(utf8.encode(text)).toString();

  static String sha512Hex(String text) =>
      crypto.sha512.convert(utf8.encode(text)).toString();

  static String hmacHex(String algo, String key, String message) {
    final hash = switch (algo.trim().toLowerCase()) {
      'md5' || 'hmacmd5' => crypto.md5,
      'sha1' || 'sha-1' || 'hmacsha1' => crypto.sha1,
      'sha512' || 'sha-512' || 'hmacsha512' => crypto.sha512,
      _ => crypto.sha256,
    };
    final mac = crypto.Hmac(hash, utf8.encode(key));
    return mac.convert(utf8.encode(message)).toString();
  }
}
