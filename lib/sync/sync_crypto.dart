import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'sync_exception.dart';

/// Versioned, authenticated file encryption. KDF parameters are not negotiable
/// from remote input, so a malicious file cannot request excessive KDF work.
class SyncCipher {
  SyncCipher({required String passphrase}) : _passphrase = passphrase {
    if (passphrase.length < 8 || utf8.encode(passphrase).length > 4096) {
      throw const SyncException(
        'invalid_passphrase',
        '同步口令至少需要 8 个字符，且不能超过 4096 字节。',
      );
    }
  }

  static const format = 'assetdesk-encrypted';
  static const version = 1;
  static const iterations = 210000;
  static const maxPlaintextBytes = 1024 * 1024;
  static const maxEncryptedBytes = 2 * 1024 * 1024;

  final String _passphrase;
  final _keyCache = <String, SecretKey>{};
  final _cipher = AesGcm.with256bits();
  final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static String randomId() => _randomBytes(
    16,
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  Future<SecretKey> _key(List<int> salt) async {
    final cacheKey = base64Encode(salt);
    final cached = _keyCache[cacheKey];
    if (cached != null) return cached;
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(_passphrase)),
      nonce: salt,
    );
    if (_keyCache.length >= 64) _keyCache.remove(_keyCache.keys.first);
    _keyCache[cacheKey] = key;
    return key;
  }

  void clearCachedKeys() => _keyCache.clear();

  Map<String, dynamic> _header({
    required String context,
    required String salt,
    required String nonce,
  }) => {
    'format': format,
    'version': version,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': iterations,
    'cipher': 'aes-256-gcm',
    'context': context,
    'salt': salt,
    'nonce': nonce,
  };

  Future<List<int>> encrypt(
    List<int> plaintext, {
    required String context,
  }) async {
    if (plaintext.length > maxPlaintextBytes) {
      throw const SyncException('batch_too_large', '单个同步批次过大，请减少记录内容。');
    }
    final saltBytes = _randomBytes(16);
    final nonceBytes = _randomBytes(12);
    final header = _header(
      context: context,
      salt: base64Encode(saltBytes),
      nonce: base64Encode(nonceBytes),
    );
    final box = await _cipher.encrypt(
      plaintext,
      secretKey: await _key(saltBytes),
      nonce: nonceBytes,
      aad: utf8.encode(jsonEncode(header)),
    );
    return utf8.encode(
      jsonEncode({
        ...header,
        'ciphertext': base64Encode(box.cipherText),
        'tag': base64Encode(box.mac.bytes),
      }),
    );
  }

  Future<List<int>> decrypt(
    List<int> encrypted, {
    required String context,
  }) async {
    if (encrypted.length > maxEncryptedBytes) {
      throw const SyncException('remote_file_too_large', '远端同步文件超过大小限制。');
    }
    late Map<String, dynamic> envelope;
    late List<int> saltBytes;
    late List<int> nonceBytes;
    late List<int> ciphertext;
    late List<int> tagBytes;
    late Map<String, dynamic> header;
    try {
      final decoded = jsonDecode(utf8.decode(encrypted));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      envelope = decoded;
      if (envelope['format'] != format ||
          envelope['version'] != version ||
          envelope['kdf'] != 'pbkdf2-hmac-sha256' ||
          envelope['iterations'] != iterations ||
          envelope['cipher'] != 'aes-256-gcm') {
        throw const SyncException('unsupported_format', '远端同步文件格式或加密版本不受支持。');
      }
      if (envelope['context'] != context) {
        throw const SyncException('invalid_remote_file', '远端同步文件的用途或路径不匹配。');
      }
      String encoded(String key, int maxLength) {
        final value = envelope[key];
        if (value is! String || value.length > maxLength) {
          throw const FormatException();
        }
        return value;
      }

      final salt = encoded('salt', 32);
      final nonce = encoded('nonce', 24);
      saltBytes = base64Decode(salt);
      nonceBytes = base64Decode(nonce);
      tagBytes = base64Decode(encoded('tag', 32));
      ciphertext = base64Decode(encoded('ciphertext', maxEncryptedBytes));
      if (saltBytes.length != 16 ||
          nonceBytes.length != 12 ||
          tagBytes.length != 16 ||
          ciphertext.length > maxPlaintextBytes) {
        throw const FormatException();
      }
      header = _header(context: context, salt: salt, nonce: nonce);
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException('invalid_remote_file', '远端同步文件结构损坏，未执行上传。');
    }

    try {
      return await _cipher.decrypt(
        SecretBox(ciphertext, nonce: nonceBytes, mac: Mac(tagBytes)),
        secretKey: await _key(saltBytes),
        aad: utf8.encode(jsonEncode(header)),
      );
    } on SecretBoxAuthenticationError {
      throw const SyncException(
        'decryption_failed',
        '同步口令不正确，或远端加密数据已被修改；本次未上传任何数据。',
      );
    } catch (_) {
      throw const SyncException('decryption_failed', '无法验证远端加密数据；本次未上传任何数据。');
    }
  }
}
