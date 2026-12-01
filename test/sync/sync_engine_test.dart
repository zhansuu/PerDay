import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:asset_desk/data/ledger_database.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/sync/sync_engine.dart';
import 'package:asset_desk/sync/sync_settings.dart';
import 'fake_webdav_server.dart';

Matcher errorCode(String value) =>
    isA<SyncException>().having((error) => error.code, 'code', value);

Map<String, dynamic> asset(String id, {String notes = ''}) =>
    Asset(id: id, name: 'Asset $id', notes: notes).toJson();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // These tests deliberately use real loopback HTTP rather than Flutter's
  // widget-test mock HTTP client. Production certificate checks are unchanged.
  HttpOverrides.global = null;

  const passphrase = 'correct personal sync passphrase';
  late FakeWebDavServer server;
  late LedgerDatabase a;
  late LedgerDatabase b;
  final engines = <SyncEngine>[];
  final extraServers = <FakeWebDavServer>[];
  final extraDatabases = <LedgerDatabase>[];

  SyncEngine engine(
    LedgerDatabase database, {
    FakeWebDavServer? target,
    String password = passphrase,
  }) {
    final result = SyncEngine(
      database: database,
      settings: SyncSettings(
        serverUrl: (target ?? server).url,
        username: FakeWebDavServer.username,
        password: FakeWebDavServer.password,
        passphrase: password,
        allowInsecure: true,
      ),
    );
    engines.add(result);
    return result;
  }

  setUp(() async {
    server = await FakeWebDavServer.start();
    a = await LedgerDatabase.open(inMemory: true, deviceId: 'device-a');
    b = await LedgerDatabase.open(inMemory: true, deviceId: 'device-b');
  });

  tearDown(() async {
    for (final instance in engines) {
      instance.close();
    }
    engines.clear();
    await a.close();
    await b.close();
    for (final database in extraDatabases) {
      await database.close();
    }
    extraDatabases.clear();
    await server.close();
    for (final extra in extraServers) {
      await extra.close();
    }
    extraServers.clear();
  });

  test(
    'A writes, B receives encrypted records, and repeated sync is idempotent',
    () async {
      final syncA = engine(a);
      final syncB = engine(b);
      await a.put(
        'asset',
        'one',
        asset('one', notes: 'private subscription information'),
      );
      expect((await syncA.synchronize()).uploaded, 1);
      expect(await a.pendingChanges(), isEmpty);
      expect(server.batchPaths, hasLength(1));
      final stored = utf8.decode(server.files[server.batchPaths.single]!);
      expect(stored, isNot(contains('private subscription information')));
      expect(stored, isNot(contains(FakeWebDavServer.password)));
      expect(stored, isNot(contains(passphrase)));
      final received = await syncB.synchronize();
      expect(received.downloaded, 1);
      expect(
        (await b.records()).single.data['notes'],
        'private subscription information',
      );
      final before = server.batchPaths.length;
      final repeated = await syncB.synchronize();
      expect(repeated.uploaded, 0);
      expect(repeated.downloaded, 0);
      expect(server.batchPaths.length, before);
      await syncA.synchronize();
      final repeatedA = await syncA.synchronize();
      expect(repeatedA.uploaded, 0);
      expect(repeatedA.downloaded, 0);
      expect(await a.conflicts(), isEmpty);
      expect(await b.conflicts(), isEmpty);
    },
  );

  test(
    'concurrent edits retain both values and a merged resolution reaches the other device',
    () async {
      final syncA = engine(a);
      final syncB = engine(b);
      await a.put('asset', 'one', asset('one'));
      await syncA.synchronize();
      await syncB.synchronize();
      await syncA.synchronize();
      await a.put('asset', 'one', asset('one', notes: 'edited on A'));
      await b.put('asset', 'one', asset('one', notes: 'edited on B'));
      await syncA.synchronize();
      expect((await syncB.synchronize()).conflicts, 1);
      expect((await syncA.synchronize()).conflicts, 1);
      expect((await a.records()).single.data['notes'], 'edited on A');
      expect((await a.conflicts()).single.remote.data['notes'], 'edited on B');
      await a.resolveConflict((await a.conflicts()).single.id, useRemote: true);
      await syncA.synchronize();
      await syncB.synchronize();
      expect((await b.records()).single.data['notes'], 'edited on B');
      expect(await a.conflicts(), isEmpty);
      expect(await b.conflicts(), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'wrong vault passphrase cannot import or upload local pending changes',
    () async {
      await a.put('asset', 'remote', asset('remote'));
      await engine(a).synchronize();
      await b.put('asset', 'local', asset('local'));
      final puts = server.count(
        'PUT',
        pathPrefix: FakeWebDavServer.changesPath,
      );
      await expectLater(
        engine(b, password: 'a different valid passphrase').synchronize(),
        throwsA(errorCode('decryption_failed')),
      );
      expect((await b.records()).map((record) => record.id), ['local']);
      expect(await b.pendingChanges(), hasLength(1));
      expect(
        server.count('PUT', pathPrefix: FakeWebDavServer.changesPath),
        puts,
      );
    },
  );

  test('failed upload retains the outbox and succeeds on retry', () async {
    final syncA = engine(a);
    await syncA.synchronize();
    await a.put('asset', 'one', asset('one'));
    server.failBatchPuts = 1;
    try {
      await syncA.synchronize();
      fail('Expected a failed upload');
    } on SyncException catch (error) {
      expect(error.code, 'http_error');
      expect(error.toString(), isNot(contains(FakeWebDavServer.password)));
    }
    expect(await a.pendingChanges(), hasLength(1));
    expect(server.batchPaths, isEmpty);
    expect((await syncA.synchronize()).uploaded, 1);
    expect(await a.pendingChanges(), isEmpty);
    await engine(b).synchronize();
    expect((await b.records()).map((record) => record.id), ['one']);
  });

  test(
    'server stored a batch but returned failure: retry does not duplicate records or lose changes',
    () async {
      final syncA = engine(a);
      await a.put('asset', 'one', asset('one'));
      server.failAfterBatchWrites = 1;
      await expectLater(syncA.synchronize(), throwsA(errorCode('http_error')));
      expect(server.batchPaths, hasLength(1));
      expect(await a.pendingChanges(), hasLength(1));
      await syncA.synchronize();
      expect(await a.pendingChanges(), isEmpty);
      await engine(b).synchronize();
      expect(await b.records(), hasLength(1));
      expect(await b.conflicts(), isEmpty);
    },
  );

  test(
    'tampered batch fails before importing any remote state or uploading local data',
    () async {
      await a.put('asset', 'remote', asset('remote'));
      await engine(a).synchronize();
      final path = server.batchPaths.single;
      final payload =
          jsonDecode(utf8.decode(server.files[path]!)) as Map<String, dynamic>;
      final ciphertext = base64Decode(payload['ciphertext'] as String);
      ciphertext[0] ^= 1;
      server.files[path] = utf8.encode(
        jsonEncode({...payload, 'ciphertext': base64Encode(ciphertext)}),
      );
      await b.put('asset', 'local', asset('local'));
      final puts = server.count(
        'PUT',
        pathPrefix: FakeWebDavServer.changesPath,
      );
      await expectLater(
        engine(b).synchronize(),
        throwsA(errorCode('decryption_failed')),
      );
      expect((await b.records()).map((record) => record.id), ['local']);
      expect(await b.pendingChanges(), hasLength(1));
      expect(
        server.count('PUT', pathPrefix: FakeWebDavServer.changesPath),
        puts,
      );
    },
  );

  test(
    'two devices can initialize the same vault concurrently with the same passphrase',
    () async {
      final gate = Completer<void>();
      var attempts = 0;
      server.beforePut = (path, _) async {
        if (path == FakeWebDavServer.vaultPath) {
          attempts++;
          if (attempts == 2) gate.complete();
          await gate.future;
        }
      };
      await a.put('asset', 'from-a', asset('from-a'));
      await b.put('asset', 'from-b', asset('from-b'));
      final syncA = engine(a);
      final syncB = engine(b);
      await Future.wait([syncA.synchronize(), syncB.synchronize()]);
      expect(attempts, 2);
      await syncA.synchronize();
      await syncB.synchronize();
      expect((await a.records()).map((record) => record.id).toSet(), {
        'from-a',
        'from-b',
      });
      expect((await b.records()).map((record) => record.id).toSet(), {
        'from-a',
        'from-b',
      });
      expect(await a.conflicts(), isEmpty);
      expect(await b.conflicts(), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'concurrent first initialization with different passphrases has one winner and no mixed batches',
    () async {
      final gate = Completer<void>();
      var attempts = 0;
      server.beforePut = (path, _) async {
        if (path == FakeWebDavServer.vaultPath) {
          attempts++;
          if (attempts == 2) gate.complete();
          await gate.future;
        }
      };
      await a.put('asset', 'from-a', asset('from-a'));
      await b.put('asset', 'from-b', asset('from-b'));
      Future<Object> outcome(SyncEngine instance) async {
        try {
          return await instance.synchronize();
        } on SyncException catch (error) {
          return error;
        }
      }

      final results = await Future.wait([
        outcome(engine(a)),
        outcome(engine(b, password: 'a different correct-length password')),
      ]);
      expect(results.whereType<SyncResult>(), hasLength(1));
      expect(
        results.whereType<SyncException>().single.code,
        'decryption_failed',
      );
      expect(server.batchPaths, hasLength(1));
      final pendingCounts = [
        (await a.pendingChanges()).length,
        (await b.pendingChanges()).length,
      ]..sort();
      expect(pendingCounts, [0, 1]);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  for (final lies in [false, true]) {
    test(
      'unsupported conditional create ${lies ? 'lies about 412' : 'ignores header'} is refused safely',
      () async {
        server.ignoreConditionalPut = !lies;
        server.lieAboutConditionalPut = lies;
        await a.put('asset', 'one', asset('one'));
        await expectLater(
          engine(a).synchronize(),
          throwsA(errorCode('conditional_put_unsupported')),
        );
        expect(server.files.containsKey(FakeWebDavServer.vaultPath), isFalse);
        expect(server.batchPaths, isEmpty);
        expect(await a.pendingChanges(), hasLength(1));
        expect(server.deletedPaths, hasLength(1));
        expect(
          server.deletedPaths.single,
          matches(r'^/dav/AssetDesk/probe-[0-9a-f]{32}\.json$'),
        );
        expect(server.files, isEmpty);
      },
    );
  }

  test(
    'missing vault with existing change files is not silently reinitialized',
    () async {
      await a.put('asset', 'one', asset('one'));
      await engine(a).synchronize();
      server.files.remove(FakeWebDavServer.vaultPath);
      final puts = server.count('PUT');
      await expectLater(
        engine(b).synchronize(),
        throwsA(errorCode('missing_vault')),
      );
      expect(server.count('PUT'), puts);
      expect(server.files.containsKey(FakeWebDavServer.vaultPath), isFalse);
    },
  );

  test(
    'switching to an empty WebDAV target snapshots live values, tombstones and both conflict versions',
    () async {
      final syncA = engine(a);
      final syncB = engine(b);
      await a.put('asset', 'one', asset('one'));
      await a.put('asset', 'gone', asset('gone'));
      await a.delete('gone');
      await syncA.synchronize();
      await syncB.synchronize();
      await syncA.synchronize();
      await a.put('asset', 'one', asset('one', notes: 'local branch'));
      await b.put('asset', 'one', asset('one', notes: 'remote branch'));
      await syncA.synchronize();
      await syncB.synchronize();
      await syncA.synchronize();
      expect(await a.pendingChanges(), isEmpty);
      expect(await a.conflicts(), hasLength(1));
      final target = await FakeWebDavServer.start();
      extraServers.add(target);
      final migrated = await engine(a, target: target).synchronize();
      expect(migrated.uploaded, 3);
      final c = await LedgerDatabase.open(inMemory: true, deviceId: 'device-c');
      extraDatabases.add(c);
      await engine(c, target: target).synchronize();
      expect((await c.records()).map((record) => record.id), ['one']);
      final all = await c.records(includeDeleted: true);
      expect(all.firstWhere((record) => record.id == 'gone').deleted, isTrue);
      final dispute = (await c.conflicts()).single;
      expect(
        {dispute.local.data['notes'], dispute.remote.data['notes']},
        {'local branch', 'remote branch'},
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'a partially uploaded first snapshot acknowledges no captured pending IDs',
    () async {
      final syncA = engine(a);
      final large = 'x' * (600 * 1024);
      await a.put('asset', 'large-a', asset('large-a', notes: large));
      await a.put('asset', 'large-b', asset('large-b', notes: large));
      server.failBatchPutNumber = 2;
      await expectLater(syncA.synchronize(), throwsA(errorCode('http_error')));
      expect(server.batchPaths, hasLength(1));
      expect(await a.pendingChanges(), hasLength(2));
      await syncA.synchronize();
      expect(await a.pendingChanges(), isEmpty);
      await engine(b).synchronize();
      expect(await b.records(), hasLength(2));
      expect(await b.conflicts(), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'a new local change created while uploading is kept pending for the next sync',
    () async {
      await a.put('asset', 'captured', asset('captured'));
      var inserted = false;
      server.beforePut = (path, _) async {
        if (path.startsWith(FakeWebDavServer.changesPath) && !inserted) {
          inserted = true;
          await a.put('asset', 'during-upload', asset('during-upload'));
        }
      };
      final syncA = engine(a);
      expect((await syncA.synchronize()).uploaded, 1);
      expect((await a.pendingChanges()).single.record.id, 'during-upload');
      await syncA.synchronize();
      expect(await a.pendingChanges(), isEmpty);
      await engine(b).synchronize();
      expect((await b.records()).map((record) => record.id).toSet(), {
        'captured',
        'during-upload',
      });
    },
  );
}
