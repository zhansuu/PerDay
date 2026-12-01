import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:asset_desk/data/ledger_database.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/domain/records.dart';

Map<String, dynamic> asset(String id, {String notes = ''}) =>
    Asset(id: id, name: '云盘 $id', notes: notes).toJson();
RecordEnvelope incoming(
  String id,
  Map<String, int> clock, {
  String notes = '',
  bool deleted = false,
}) => RecordEnvelope(
  id: id,
  type: 'asset',
  data: asset(id, notes: notes),
  clock: clock,
  updatedAt: DateTime.utc(2026, 12, 1),
  updatedBy: clock.isEmpty ? 'draft' : clock.keys.last,
  deleted: deleted,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LedgerDatabase a;
  late LedgerDatabase b;
  setUp(() async {
    a = await LedgerDatabase.open(inMemory: true, deviceId: 'a');
    b = await LedgerDatabase.open(inMemory: true, deviceId: 'b');
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  test(
    'local writes increment a vector and remote receives do not enter the outbox',
    () async {
      await a.put('asset', 'one', asset('one'));
      final pending = await a.pendingChanges();
      expect(pending, hasLength(1));
      expect(pending.single.record.clock, {'a': 1});
      await b.applyRemoteBatch('/a/1.json', pending);
      expect((await b.records()).single.data['name'], '云盘 one');
      expect(await b.pendingChanges(), isEmpty);
      await a.markChangesUploaded(
        pending.map((item) => item.changeId).toList(),
      );
      expect(await a.pendingChanges(), isEmpty);
      await a.put('asset', 'one', asset('one', notes: 'changed'));
      expect((await a.records()).single.clock, {'a': 2});
    },
  );

  test('same batch and same change in another batch are idempotent', () async {
    final change = SyncChange(
      changeId: 'one',
      record: incoming('one', {'b': 1}),
    );
    await a.applyRemoteBatch('/b/1.json', [change]);
    await a.applyRemoteBatch('/b/1.json', [change]);
    await a.applyRemoteBatch('/b/copy.json', [change]);
    expect(await a.records(), hasLength(1));
    expect(await a.conflicts(), isEmpty);
    expect(await a.hasSeenBatch('/b/1.json'), isTrue);
  });

  test(
    'causally newer updates and tombstones replace older state without resurrection',
    () async {
      await a.applyRemoteBatch('one', [
        SyncChange(changeId: '1', record: incoming('one', {'b': 1})),
      ]);
      await a.applyRemoteBatch('two', [
        SyncChange(
          changeId: '2',
          record: incoming('one', {'b': 2}, deleted: true),
        ),
      ]);
      expect(await a.records(), isEmpty);
      expect((await a.records(includeDeleted: true)).single.deleted, isTrue);
      await a.applyRemoteBatch('old', [
        SyncChange(changeId: 'old', record: incoming('one', {'b': 1})),
      ]);
      expect(await a.records(), isEmpty);
      expect(await a.conflicts(), isEmpty);
    },
  );

  test(
    'concurrent edits persist until a choice merges every seen vector',
    () async {
      await a.put('asset', 'one', asset('one'));
      await b.applyRemoteBatch('seed', await a.pendingChanges());
      await a.put('asset', 'one', asset('one', notes: 'local'));
      await b.put('asset', 'one', asset('one', notes: 'remote'));
      await a.applyRemoteBatch('b', await b.pendingChanges());
      await a.applyRemoteBatch('c', [
        SyncChange(
          changeId: 'c',
          record: incoming('one', {'a': 1, 'c': 1}, notes: 'third device'),
        ),
      ]);
      final disputes = await a.conflicts();
      expect(disputes, hasLength(2));
      expect((await a.records()).single.data['notes'], 'local');
      final chooseB = disputes.firstWhere(
        (item) => item.remote.updatedBy == 'b',
      );
      await a.resolveConflict(chooseB.id, useRemote: true);
      final resolved = (await a.records()).single;
      expect(resolved.data['notes'], 'remote');
      expect(resolved.clock, {'a': 3, 'b': 1, 'c': 1});
      expect(await a.conflicts(), isEmpty);
      await b.applyRemoteBatch('resolved', await a.pendingChanges());
      expect((await b.records()).single.data['notes'], 'remote');
      expect(await b.conflicts(), isEmpty);
    },
  );

  test(
    'delete versus concurrent edit preserves both alternatives and a local choice keeps deletion',
    () async {
      await a.put('asset', 'one', asset('one'));
      await b.applyRemoteBatch('seed', await a.pendingChanges());
      await a.delete('one');
      await b.put('asset', 'one', asset('one', notes: 'edited elsewhere'));
      await a.applyRemoteBatch('edited', await b.pendingChanges());
      final conflict = (await a.conflicts()).single;
      expect(conflict.local.deleted, isTrue);
      expect(conflict.remote.deleted, isFalse);
      await a.resolveConflict(conflict.id, useRemote: false);
      expect(await a.records(), isEmpty);
      expect((await a.records(includeDeleted: true)).single.clock, {
        'a': 3,
        'b': 1,
      });
      await a.applyRemoteBatch('retry-edit', await b.pendingChanges());
      expect(await a.records(), isEmpty);
      expect(await a.conflicts(), isEmpty);
    },
  );

  test(
    'newer versions on one conflicting branch replace obsolete alternatives',
    () async {
      await a.put('asset', 'one', asset('one'));
      await a.applyRemoteBatch('b1', [
        SyncChange(
          changeId: 'b1',
          record: incoming('one', {'b': 1}, notes: 'b1'),
        ),
      ]);
      await a.applyRemoteBatch('b2', [
        SyncChange(
          changeId: 'b2',
          record: incoming('one', {'b': 2}, notes: 'b2'),
        ),
      ]);
      expect(await a.conflicts(), hasLength(1));
      expect((await a.conflicts()).single.remote.data['notes'], 'b2');
    },
  );

  test(
    'duplicate remote change IDs roll back records, changes and seen markers for the entire batch',
    () async {
      await a.applyRemoteBatch('seed', [
        SyncChange(changeId: 'existing', record: incoming('seed', {'b': 1})),
      ]);
      await expectLater(
        a.applyRemoteBatch('bad-batch', [
          SyncChange(changeId: 'fresh', record: incoming('fresh', {'b': 1})),
          SyncChange(
            changeId: 'existing',
            record: incoming('seed', {'b': 2}, notes: 'different'),
          ),
        ]),
        throwsFormatException,
      );
      expect((await a.records()).map((item) => item.id), ['seed']);
      expect(await a.hasSeenBatch('bad-batch'), isFalse);
      await a.applyRemoteBatch('fresh-after-rollback', [
        SyncChange(changeId: 'fresh', record: incoming('fresh', {'b': 1})),
      ]);
      expect(await a.records(), hasLength(2));
    },
  );

  test(
    'invalid envelope/data IDs reject a remote batch before any writes',
    () async {
      final invalid = RecordEnvelope(
        id: 'outer',
        type: 'asset',
        data: asset('inner'),
        clock: {'b': 1},
        updatedAt: DateTime.utc(2026),
        updatedBy: 'b',
      );
      await expectLater(
        a.applyRemoteBatch('bad', [
          SyncChange(changeId: 'bad', record: invalid),
        ]),
        throwsFormatException,
      );
      expect(await a.records(), isEmpty);
      expect(await a.hasSeenBatch('bad'), isFalse);
    },
  );

  test(
    'remote type collisions roll back the entire transaction and the seen marker',
    () async {
      await a.put('asset', 'existing', asset('existing'));
      final wrongType = RecordEnvelope(
        id: 'existing',
        type: 'expense',
        data: const {'id': 'existing', 'name': 'wrong type'},
        clock: {'b': 2},
        updatedAt: DateTime.utc(2026),
        updatedBy: 'b',
      );
      await expectLater(
        a.applyRemoteBatch('type-collision', [
          SyncChange(changeId: 'fresh', record: incoming('fresh', {'b': 1})),
          SyncChange(changeId: 'wrong', record: wrongType),
        ]),
        throwsFormatException,
      );
      expect((await a.records()).map((item) => item.id), ['existing']);
      expect(await a.hasSeenBatch('type-collision'), isFalse);
      expect(await a.pendingChanges(), hasLength(1));
    },
  );

  test(
    'equal clocks with different payloads retain a conflict rather than overwrite',
    () async {
      await a.applyRemoteBatch('first', [
        SyncChange(
          changeId: 'first',
          record: incoming('one', {'b': 1}, notes: 'first'),
        ),
      ]);
      await a.applyRemoteBatch('second', [
        SyncChange(
          changeId: 'second',
          record: incoming('one', {'b': 1}, notes: 'different'),
        ),
      ]);
      expect((await a.records()).single.data['notes'], 'first');
      expect(await a.conflicts(), hasLength(1));
    },
  );
  test(
    'bulk local writes roll back all rows and outbox changes on a type collision',
    () async {
      await a.put('asset', 'existing', asset('existing'));
      await expectLater(
        a.putMany([
          incoming('fresh', {}),
          RecordEnvelope(
            id: 'existing',
            type: 'expense',
            data: const {'id': 'existing', 'name': 'wrong type'},
            clock: {},
            updatedAt: DateTime.utc(2026),
            updatedBy: 'csv',
          ),
        ]),
        throwsFormatException,
      );
      expect((await a.records()).map((item) => item.id), ['existing']);
      expect(await a.pendingChanges(), hasLength(1));
    },
  );

  test(
    'backup restores live records and tombstones as new local changes without copying settings or identity',
    () async {
      await a.put('asset', 'one', asset('one', notes: 'saved'));
      await a.put('asset', 'deleted', asset('deleted'));
      await a.delete('deleted');
      await a.setSetting('webdav.password', 'source secret');
      final document =
          jsonDecode(await a.exportBackup()) as Map<String, dynamic>;
      expect(document.containsKey('settings'), isFalse);
      expect(document.containsKey('deviceId'), isFalse);
      expect(jsonEncode(document).contains('source secret'), isFalse);
      document['deviceId'] = 'a';
      document['settings'] = {'webdav.password': 'injected'};
      await b.put('asset', 'extra', asset('extra'));
      await b.setSetting('webdav.password', 'destination secret');
      await b.importBackup(jsonEncode(document));
      expect(b.deviceId, 'b');
      expect(await b.getSetting('webdav.password'), 'destination secret');
      expect((await b.records()).map((item) => item.id).toSet(), {
        'one',
        'extra',
      });
      final restored = (await b.records(
        includeDeleted: true,
      )).firstWhere((item) => item.id == 'one');
      expect(restored.clock, {'a': 1, 'b': 1});
      expect(restored.updatedBy, 'b');
      expect(
        (await b.records(
          includeDeleted: true,
        )).firstWhere((item) => item.id == 'deleted').deleted,
        isTrue,
      );
      expect(await b.pendingChanges(), hasLength(3));
    },
  );

  test(
    'malformed backup validates the whole file and leaves current records/outbox untouched',
    () async {
      await a.put('asset', 'existing', asset('existing'));
      final before = await a.exportBackup();
      final badAsset = Asset(
        id: 'bad',
        name: 'bad',
        purchaseAmountMinor: 100,
        renewalAmountMinor: 100,
        currency: 'CNY',
      );
      final invalid = RecordEnvelope(
        id: 'bad',
        type: 'asset',
        data: badAsset.toJson(),
        clock: {'b': 1},
        updatedAt: DateTime.utc(2026),
        updatedBy: 'b',
      ).toJson();
      (invalid['data'] as Map<String, dynamic>)['purchaseAmountMinor'] = -1;
      await expectLater(
        a.importBackup(
          jsonEncode({
            'format': 'personal-ledger-backup',
            'version': 1,
            'records': [
              incoming('fresh', {'b': 1}).toJson(),
              invalid,
            ],
            'conflicts': [],
          }),
        ),
        throwsFormatException,
      );
      final after = jsonDecode(await a.exportBackup()) as Map<String, dynamic>;
      expect(
        after['records'],
        (jsonDecode(before) as Map<String, dynamic>)['records'],
      );
      expect(await a.pendingChanges(), hasLength(1));
    },
  );

  test(
    'backup retains unresolved alternatives so recovery can still choose a remote value',
    () async {
      await a.put('asset', 'one', asset('one', notes: 'local'));
      await a.applyRemoteBatch('remote', [
        SyncChange(
          changeId: 'r',
          record: incoming('one', {'c': 1}, notes: 'remote'),
        ),
      ]);
      await b.importBackup(await a.exportBackup());
      expect(await b.conflicts(), hasLength(1));
      await b.resolveConflict((await b.conflicts()).single.id, useRemote: true);
      expect((await b.records()).single.data['notes'], 'remote');
      expect((await b.records()).single.clock, {'a': 1, 'b': 2, 'c': 1});
    },
  );

  test(
    'conflicts and installation identity persist across database reopen',
    () async {
      final parent = Directory('test/.tmp').absolute;
      await parent.create(recursive: true);
      final folder = await parent.createTemp('ledger-');
      LedgerDatabase? persistent;
      try {
        final path = '${folder.path}${Platform.pathSeparator}ledger.sqlite';
        persistent = await LedgerDatabase.open(
          path: path,
          deviceId: 'persisted',
        );
        await persistent.put('asset', 'one', asset('one'));
        await persistent.applyRemoteBatch('remote', [
          SyncChange(changeId: 'r', record: incoming('one', {'other': 1})),
        ]);
        await persistent.close();
        persistent = await LedgerDatabase.open(
          path: path,
          deviceId: 'must-not-replace',
        );
        expect(persistent.deviceId, 'persisted');
        expect(await persistent.conflicts(), hasLength(1));
        expect(await persistent.hasSeenBatch('remote'), isTrue);
      } finally {
        await persistent?.close();
        final prefix = '${parent.path}${Platform.pathSeparator}';
        if (!folder.absolute.path.startsWith(prefix)) {
          throw StateError('临时目录超出测试工作区');
        }
        await folder.delete(recursive: true);
      }
    },
  );
}
