import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Protects local secrets (such as TMDB API keys) at rest using the Windows
/// Data Protection API (DPAPI, user-scoped `CryptProtectData` /
/// `CryptUnprotectData`), while remaining backward-compatible with legacy
/// plaintext values and safe to strip before exporting portable backups.
abstract final class SecretCipher {
  static const String dpapiPrefix = 'dpapi:';
  static const int _cryptProtectUiForbidden = 0x1;
  static final Uint8List _appEntropy =
      Uint8List.fromList(utf8.encode('MediaNook.SecretCipher.v1'));

  /// Returns `true` when [value] is already wrapped in a DPAPI envelope.
  static bool isProtected(String value) => value.startsWith(dpapiPrefix);

  /// Encrypts [plaintext] with Windows DPAPI (CurrentUser scope).
  ///
  /// Empty strings remain empty; already-protected strings are returned as-is.
  /// On non-Windows platforms, returns [plaintext] unchanged.
  static String protect(String plaintext) {
    if (plaintext.isEmpty || isProtected(plaintext)) return plaintext;
    if (!Platform.isWindows) return plaintext;

    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    final encrypted = _dpapiTransform(plainBytes, encrypt: true);
    if (encrypted == null) return plaintext;
    return '$dpapiPrefix${base64Encode(encrypted)}';
  }

  /// Decrypts a DPAPI-protected string back to plaintext.
  ///
  /// Legacy unencrypted strings (without [dpapiPrefix]) are returned unchanged
  /// for transparent migration. If a DPAPI blob cannot be decrypted (e.g.
  /// moved to another Windows account/machine or corrupted), returns `''`
  /// rather than exposing ciphertext as an invalid credential.
  static String unprotect(String stored) {
    if (stored.isEmpty) return '';
    if (!isProtected(stored)) return stored;
    if (!Platform.isWindows) return '';

    final encoded = stored.substring(dpapiPrefix.length);
    if (encoded.isEmpty) return '';
    Uint8List cipherBytes;
    try {
      cipherBytes = Uint8List.fromList(base64Decode(encoded));
    } catch (_) {
      return '';
    }
    if (cipherBytes.isEmpty) return '';

    final plainBytes = _dpapiTransform(cipherBytes, encrypt: false);
    if (plainBytes == null) return '';
    try {
      return utf8.decode(plainBytes);
    } catch (_) {
      return '';
    }
  }

  /// Strips embedded `user:pass@` credentials from a proxy URL (if any) before
  /// exporting a shareable backup archive.
  static String stripUrlCredentials(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.userInfo.isEmpty) return trimmed;
    return uri.replace(userInfo: '').toString();
  }

  static Uint8List? _dpapiTransform(
    Uint8List input, {
    required bool encrypt,
  }) {
    final pDataIn = calloc<CRYPT_INTEGER_BLOB>();
    final pDataOut = calloc<CRYPT_INTEGER_BLOB>();
    final pEntropy = calloc<CRYPT_INTEGER_BLOB>();
    final pInBytes = calloc<Uint8>(input.length);
    final pEntropyBytes = calloc<Uint8>(_appEntropy.length);

    try {
      pInBytes.asTypedList(input.length).setAll(0, input);
      pDataIn.ref.cbData = input.length;
      pDataIn.ref.pbData = pInBytes;

      pEntropyBytes.asTypedList(_appEntropy.length).setAll(0, _appEntropy);
      pEntropy.ref.cbData = _appEntropy.length;
      pEntropy.ref.pbData = pEntropyBytes;

      final result = encrypt
          ? CryptProtectData(
              pDataIn,
              null,
              pEntropy,
              null,
              _cryptProtectUiForbidden,
              pDataOut,
            )
          : CryptUnprotectData(
              pDataIn,
              null,
              pEntropy,
              null,
              _cryptProtectUiForbidden,
              pDataOut,
            );

      if (!result.value ||
          pDataOut.ref.pbData == nullptr ||
          pDataOut.ref.cbData <= 0) {
        return null;
      }

      try {
        return Uint8List.fromList(
          pDataOut.ref.pbData.asTypedList(pDataOut.ref.cbData),
        );
      } finally {
        LocalFree(HLOCAL(pDataOut.ref.pbData));
      }
    } catch (_) {
      return null;
    } finally {
      calloc.free(pInBytes);
      calloc.free(pEntropyBytes);
      calloc.free(pDataIn);
      calloc.free(pDataOut);
      calloc.free(pEntropy);
    }
  }
}
