import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:asset_desk/sync/sync_crypto.dart';
import 'package:asset_desk/sync/sync_exception.dart';
import 'package:asset_desk/sync/sync_settings.dart';

Matcher code(String value) =>
    isA<SyncException>().having((error) => error.code, 'code', value);

void main() {
  const passphrase = 'a private sync passphrase';

  test(
    'encryption has random salt/nonce, fixed strong parameters and round-trips bytes',
    () async {
      final cipher = SyncCipher(passphrase: passphrase);
      final plaintext = utf8.encode(
        '{"notes":"private subscription information"}',
      );
      final first = await cipher.encrypt(
        plaintext,
        context: 'changes/batch-one.json',
      );
      final second = await cipher.encrypt(
        plaintext,
        context: 'changes/batch-one.json',
      );
      final a = jsonDecode(utf8.decode(first)) as Map<String, dynamic>;
      final b = jsonDecode(utf8.decode(second)) as Map<String, dynamic>;
      expect(a['iterations'], greaterThanOrEqualTo(210000));
      expect(a['cipher'], 'aes-256-gcm');
      expect(base64Decode(a['salt'] as String), hasLength(16));
      expect(base64Decode(a['nonce'] as String), hasLength(12));
      expect(base64Decode(a['tag'] as String), hasLength(16));
      expect(a['salt'], isNot(b['salt']));
      expect(a['nonce'], isNot(b['nonce']));
      expect(
        utf8.decode(first),
        isNot(contains('private subscription information')),
      );
      expect(
        await cipher.decrypt(first, context: 'changes/batch-one.json'),
        plaintext,
      );
      expect(
        await cipher.decrypt(second, context: 'changes/batch-one.json'),
        plaintext,
      );
    },
  );

  test(
    'a wrong passphrase fails authentication without exposing plaintext',
    () async {
      final encrypted = await SyncCipher(
        passphrase: passphrase,
      ).encrypt(utf8.encode('private bytes'), context: 'vault.json');
      await expectLater(
        SyncCipher(
          passphrase: 'a different valid password',
        ).decrypt(encrypted, context: 'vault.json'),
        throwsA(code('decryption_failed')),
      );
    },
  );

  test(
    'tampering with ciphertext or authenticated header is rejected',
    () async {
      final cipher = SyncCipher(passphrase: passphrase);
      final encrypted = await cipher.encrypt(
        utf8.encode('original'),
        context: 'vault.json',
      );
      final payload =
          jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
      final ciphertext = base64Decode(payload['ciphertext'] as String);
      ciphertext[0] ^= 1;
      final changed = {...payload, 'ciphertext': base64Encode(ciphertext)};
      await expectLater(
        cipher.decrypt(utf8.encode(jsonEncode(changed)), context: 'vault.json'),
        throwsA(code('decryption_failed')),
      );
      final salt = base64Decode(payload['salt'] as String);
      salt[0] ^= 1;
      await expectLater(
        cipher.decrypt(
          utf8.encode(jsonEncode({...payload, 'salt': base64Encode(salt)})),
          context: 'vault.json',
        ),
        throwsA(code('decryption_failed')),
      );
      await expectLater(
        cipher.decrypt(encrypted, context: 'changes/renamed.json'),
        throwsA(code('invalid_remote_file')),
      );
    },
  );

  test(
    'remote input cannot choose arbitrary KDF work or unknown versions',
    () async {
      final cipher = SyncCipher(passphrase: passphrase);
      final encrypted = await cipher.encrypt(
        utf8.encode('data'),
        context: 'vault.json',
      );
      final payload =
          jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
      await expectLater(
        cipher.decrypt(
          utf8.encode(jsonEncode({...payload, 'iterations': 2147483647})),
          context: 'vault.json',
        ),
        throwsA(code('unsupported_format')),
      );
      await expectLater(
        cipher.decrypt(
          utf8.encode(jsonEncode({...payload, 'version': 999})),
          context: 'vault.json',
        ),
        throwsA(code('unsupported_format')),
      );
      await expectLater(
        cipher.decrypt(utf8.encode('not json'), context: 'vault.json'),
        throwsA(code('invalid_remote_file')),
      );
    },
  );

  test('short passwords and oversized plaintext are rejected', () async {
    expect(
      () => SyncCipher(passphrase: 'short'),
      throwsA(code('invalid_passphrase')),
    );
    await expectLater(
      SyncCipher(passphrase: passphrase).encrypt(
        List<int>.filled(SyncCipher.maxPlaintextBytes + 1, 0),
        context: 'vault.json',
      ),
      throwsA(code('batch_too_large')),
    );
  });

  test('settings round-trip locally and default to HTTPS protection', () {
    const settings = SyncSettings(
      serverUrl: 'https://example.test/dav/',
      username: 'example',
      password: 'application password',
      passphrase: passphrase,
    );
    final restored = SyncSettings.fromJson(settings.toJson());
    expect(restored.serverUrl, settings.serverUrl);
    expect(restored.password, settings.password);
    expect(restored.passphrase, settings.passphrase);
    expect(restored.allowInsecure, isFalse);
    expect(restored.autoSync, isTrue);
    expect(restored.copyWith(autoSync: false).autoSync, isFalse);
    expect(restored.copyWith(username: 'changed').password, settings.password);
  });
}
