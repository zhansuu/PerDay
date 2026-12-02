import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:asset_desk/sync/sync_crypto.dart';
import 'package:asset_desk/sync/sync_exception.dart';
import 'package:asset_desk/sync/sync_settings.dart';
import 'package:asset_desk/sync/webdav_client.dart';
import 'fake_webdav_server.dart';

Matcher code(String value) =>
    isA<SyncException>().having((error) => error.code, 'code', value);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late FakeWebDavServer server;
  final clients = <WebDavClient>[];
  final others = <FakeWebDavServer>[];
  const filename = 'batch-00000000000000000000000000000000.json';
  const relativePath = 'changes/$filename';

  SyncSettings settings({
    String? url,
    String? password,
    bool insecure = true,
  }) => SyncSettings(
    serverUrl: url ?? server.url,
    username: FakeWebDavServer.username,
    password: password ?? FakeWebDavServer.password,
    passphrase: 'valid test synchronization passphrase',
    allowInsecure: insecure,
  );

  WebDavClient client({
    SyncSettings? config,
    Duration timeout = const Duration(seconds: 30),
  }) {
    final result = WebDavClient(
      settings: config ?? settings(),
      timeout: timeout,
    );
    clients.add(result);
    return result;
  }

  setUp(() async {
    server = await FakeWebDavServer.start();
  });
  tearDown(() async {
    for (final instance in clients) {
      instance.close();
    }
    clients.clear();
    await server.close();
    for (final other in others) {
      await other.close();
    }
    others.clear();
  });

  test(
    'standard namespaces and relative/absolute DAV hrefs resolve within the collection',
    () async {
      server.defaultNamespace = true;
      server.collectionHrefOverride = './';
      final transport = client();
      expect(await transport.testConnection(), isTrue);
      expect(server.files, isEmpty);
      expect(server.deletedPaths, hasLength(1));
      server.files['${FakeWebDavServer.changesPath}$filename'] = utf8.encode(
        'test bytes',
      );
      server.relativeHrefs = true;
      expect(await transport.listBatchPaths(), [relativePath]);
      expect(
        utf8.decode(await transport.readBatch(relativePath)),
        'test bytes',
      );
      server.relativeHrefs = false;
      server.absoluteUrlHrefs = true;
      server.collectionHrefOverride = null;
      server.defaultNamespace = false;
      expect(await transport.listBatchPaths(), [relativePath]);
    },
  );

  for (final unsafe in [
    '/outside/$filename',
    '/dav-neighbor/AssetDesk/changes/$filename',
    '/dav/AssetDesk/changes/%2e%2e/vault.json',
    '/dav/AssetDesk/changes/%252e%252e/vault.json',
    '/dav/AssetDesk/changes/%2foutside.json',
    '/dav/AssetDesk/changes/%5coutside.json',
    '/dav/AssetDesk/changes/$filename?token=private-query',
    '/dav/AssetDesk/changes/$filename#fragment',
  ]) {
    test('unsafe DAV href is refused before any GET: $unsafe', () async {
      final transport = client();
      await transport.ensureDirectories();
      server.extraHref = unsafe;
      final before = server.count('GET');
      await expectLater(
        transport.listBatchPaths(),
        throwsA(code('unsafe_remote_path')),
      );
      expect(server.count('GET'), before);
    });
  }

  test('cross-origin DAV href never receives Authorization', () async {
    final other = await FakeWebDavServer.start();
    other.requireAuthentication = false;
    others.add(other);
    final transport = client();
    await transport.ensureDirectories();
    server.extraHref = '${other.origin}/stolen/$filename';
    await expectLater(
      transport.listBatchPaths(),
      throwsA(code('unsafe_remote_path')),
    );
    expect(other.requests, isEmpty);
  });

  test('cross-origin redirect never forwards credentials', () async {
    final other = await FakeWebDavServer.start();
    other.requireAuthentication = false;
    others.add(other);
    final transport = client();
    await transport.ensureDirectories();
    server.redirects['GET ${FakeWebDavServer.vaultPath}'] =
        '${other.origin}/stolen';
    await expectLater(transport.readVault(), throwsA(code('redirect_blocked')));
    expect(other.requests, isEmpty);
    expect(server.requests.last.authorization, isNotNull);
  });

  test(
    'same-origin redirects are also refused, requiring the final configured URL',
    () async {
      final transport = client();
      await transport.ensureDirectories();
      server.redirects['GET ${FakeWebDavServer.vaultPath}'] =
          '${server.origin}/dav/another/';
      await expectLater(
        transport.readVault(),
        throwsA(code('redirect_blocked')),
      );
      expect(
        server.requests.where((request) => request.path == '/dav/another/'),
        isEmpty,
      );
    },
  );

  test(
    'HTTP requires explicit opt-in and credentials cannot be embedded in server URLs',
    () {
      expect(
        () => client(config: settings(insecure: false)),
        throwsA(code('https_required')),
      );
      expect(
        () => client(
          config: settings(
            url:
                '${server.origin.replaceFirst('http://', 'http://user:secret@')}/dav/',
          ),
        ),
        throwsA(code('invalid_settings')),
      );
      expect(
        () => client(config: settings(url: '${server.url}?token=secret')),
        throwsA(code('invalid_settings')),
      );
      expect(server.requests, isEmpty);
    },
  );

  test(
    'authentication errors do not include server bodies or either password',
    () async {
      final transport = client(
        config: settings(password: 'private-wrong-password'),
      );
      try {
        await transport.testConnection();
        fail('Expected authentication failure');
      } on SyncException catch (error) {
        expect(error.code, 'authentication_failed');
        expect(error.toString(), isNot(contains(FakeWebDavServer.password)));
        expect(error.toString(), isNot(contains('private-wrong-password')));
        expect(error.toString(), isNot(contains(server.url)));
      }
      expect(server.deletedPaths, isEmpty);
    },
  );

  test('request deadline ends an unresponsive server request', () async {
    server.responseDelay = const Duration(milliseconds: 150);
    final transport = client(timeout: const Duration(milliseconds: 25));
    await expectLater(transport.testConnection(), throwsA(code('timeout')));
  });

  for (final streaming in [false, true]) {
    test(
      'oversized ${streaming ? 'chunked' : 'Content-Length'} responses are rejected',
      () async {
        final transport = client();
        await transport.ensureDirectories();
        server.omitContentLength = streaming;
        server.files['${FakeWebDavServer.changesPath}$filename'] =
            List<int>.filled(SyncCipher.maxEncryptedBytes + 1, 120);
        await expectLater(
          transport.readBatch(relativePath),
          throwsA(code('remote_file_too_large')),
        );
      },
    );
  }

  test('batch API cannot be used to write or read other files', () async {
    final transport = client();
    await transport.ensureDirectories();
    final before = server.requests.length;
    await expectLater(
      transport.readBatch('../vault.json'),
      throwsA(code('unsafe_remote_path')),
    );
    await expectLater(
      transport.createBatch('changes/../vault.json', [1]),
      throwsA(code('unsafe_remote_path')),
    );
    expect(server.requests.length, before);
  });

  for (final lies in [false, true]) {
    test(
      'testConnection enters compatibility mode when server ${lies ? 'lies about 412' : 'ignores If-None-Match'}',
      () async {
        server.ignoreConditionalPut = !lies;
        server.lieAboutConditionalPut = lies;
        final transport = client();
        expect(await transport.testConnection(), isFalse);
        expect(server.files, isEmpty);
        expect(server.deletedPaths, hasLength(1));
        expect(
          server.deletedPaths.single,
          matches(r'^/dav/AssetDesk/probe-[0-9a-f]{32}\.json$'),
        );
      },
    );
  }

  test('HTTP 429 maps to rate_limited error', () async {
    server.forceStatus = 429;
    final transport = client();
    await expectLater(
      transport.testConnection(),
      throwsA(code('rate_limited')),
    );
  });
}
