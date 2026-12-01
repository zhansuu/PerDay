import 'dart:convert';
import 'dart:math';

import 'package:sqflite_common/sqlite_api.dart';

import '../domain/models.dart';
import '../domain/records.dart';
import 'sqlite_platform.dart';

/// Local SQLite storage. Only immutable changes, never the SQLite file, sync.
class LedgerDatabase {
  LedgerDatabase._(this._db, this.deviceId);
  final Database _db;
  final String deviceId;
  static final Random _random = Random.secure();

  static String _id() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((item) => item.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static Future<LedgerDatabase> open({
    String? path,
    String? deviceId,
    bool inMemory = false,
  }) async {
    if (path != null && path.trim().isEmpty) {
      throw ArgumentError.value(path, 'path');
    }
    if (deviceId != null && deviceId.trim().isEmpty) {
      throw ArgumentError.value(deviceId, 'deviceId');
    }
    final location = inMemory
        ? inMemoryDatabasePath
        : path ?? await defaultLedgerDatabasePath();
    final db = await ledgerDatabaseFactory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA busy_timeout = 5000');
        },
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute('''CREATE TABLE records (
          id TEXT PRIMARY KEY, type TEXT NOT NULL, data TEXT NOT NULL,
          clock TEXT NOT NULL, updated_at TEXT NOT NULL,
          updated_by TEXT NOT NULL, deleted INTEGER NOT NULL DEFAULT 0
        )''');
          await db.execute('''CREATE TABLE changes (
          change_id TEXT PRIMARY KEY, record_json TEXT NOT NULL,
          origin TEXT NOT NULL, created_at TEXT NOT NULL
        )''');
          await db.execute('''CREATE TABLE outbox (
          change_id TEXT PRIMARY KEY REFERENCES changes(change_id) ON DELETE CASCADE
        )''');
          await db.execute(
            'CREATE TABLE seen_batches (path TEXT PRIMARY KEY, applied_at TEXT NOT NULL)',
          );
          await db.execute('''CREATE TABLE conflicts (
          id TEXT PRIMARY KEY, record_id TEXT NOT NULL REFERENCES records(id),
          local_json TEXT NOT NULL, remote_json TEXT NOT NULL, created_at TEXT NOT NULL
        )''');
          await db.execute(
            'CREATE INDEX conflicts_record_id ON conflicts(record_id)',
          );
          await db.execute(
            'CREATE INDEX records_type_deleted ON records(type, deleted)',
          );
        },
      ),
    );
    try {
      final identity = await db.transaction((tx) async {
        final rows = await tx.query(
          'meta',
          where: 'key = ?',
          whereArgs: ['device_id'],
        );
        if (rows.isNotEmpty) return rows.first['value'] as String;
        final value = deviceId ?? _id();
        await tx.insert('meta', {'key': 'device_id', 'value': value});
        return value;
      });
      return LedgerDatabase._(db, identity);
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<void> close() => _db.close();

  Future<List<RecordEnvelope>> records({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'records',
      where: includeDeleted ? null : 'deleted = 0',
      orderBy: 'type, id',
    );
    return rows.map(_recordFromRow).toList();
  }

  Future<void> put(String type, String id, Map<String, dynamic> data) async {
    final canonical = _validatedData(type, id, data);
    await _db.transaction((tx) async {
      final current = await _findRecord(tx, id);
      if (current != null && current.type != type) {
        throw const FormatException('同一记录ID不能用于不同数据类型');
      }
      if (current != null &&
          !current.deleted &&
          canonicalJson(current.data) == canonicalJson(canonical)) {
        return;
      }
      await _writeNewLocal(
        tx,
        type: type,
        id: id,
        data: canonical,
        deleted: false,
      );
    });
  }

  /// Atomically import CSV/form batches as new changes authored on this device.
  /// The caller's clock and timestamps are intentionally ignored.
  Future<void> putMany(List<RecordEnvelope> values) async {
    final prepared = <RecordEnvelope>[];
    final ids = <String>{};
    for (final record in values) {
      if (!ids.add(record.id)) throw const FormatException('批量导入包含重复记录ID');
      prepared.add(_validatedRecord(record));
    }
    await _db.transaction((tx) async {
      for (final record in prepared) {
        final current = await _findRecord(tx, record.id);
        if (current != null && current.type != record.type) {
          throw const FormatException('同一记录ID不能用于不同数据类型');
        }
        await _writeNewLocal(
          tx,
          type: record.type,
          id: record.id,
          data: record.data,
          deleted: record.deleted,
        );
      }
    });
  }

  Future<void> delete(String id) async {
    await _db.transaction((tx) async {
      final current = await _findRecord(tx, id);
      if (current == null || current.deleted) return;
      await _writeNewLocal(
        tx,
        type: current.type,
        id: id,
        data: current.data,
        deleted: true,
      );
    });
  }

  Future<List<SyncChange>> pendingChanges() async {
    final rows = await _db.rawQuery('''
      SELECT c.change_id, c.record_json FROM changes c
      INNER JOIN outbox o ON o.change_id = c.change_id
      ORDER BY c.created_at, c.change_id
    ''');
    return rows
        .map(
          (row) => SyncChange(
            changeId: row['change_id'] as String,
            record: _recordFromJsonString(row['record_json'] as String),
          ),
        )
        .toList();
  }

  Future<void> markChangesUploaded(List<String> ids) async {
    await _db.transaction((tx) async {
      for (final id in ids.toSet()) {
        await tx.delete('outbox', where: 'change_id = ?', whereArgs: [id]);
      }
    });
  }

  Future<bool> hasSeenBatch(String path) async {
    final rows = await _db.query(
      'seen_batches',
      columns: ['path'],
      where: 'path = ?',
      whereArgs: [path],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> applyRemoteBatch(String path, List<SyncChange> changes) async {
    if (path.trim().isEmpty) throw const FormatException('同步批次路径不能为空');
    final prepared = <SyncChange>[];
    final duplicateCheck = <String, String>{};
    final types = <String, String>{};
    for (final change in changes) {
      final record = _validatedRecord(change.record, requireClock: true);
      if (types.containsKey(record.id) && types[record.id] != record.type) {
        throw const FormatException('同一批次的记录ID用于不同类型');
      }
      types[record.id] = record.type;
      final encoded = canonicalJson(record.toJson());
      final prior = duplicateCheck[change.changeId];
      if (prior != null && prior != encoded) {
        throw const FormatException('同一变更ID包含不同内容');
      }
      duplicateCheck[change.changeId] = encoded;
      prepared.add(SyncChange(changeId: change.changeId, record: record));
    }
    await _db.transaction((tx) async {
      final seen = await tx.query(
        'seen_batches',
        columns: ['path'],
        where: 'path = ?',
        whereArgs: [path],
        limit: 1,
      );
      if (seen.isNotEmpty) return;
      for (final change in prepared) {
        await _applyChange(tx, change);
      }
      await tx.insert('seen_batches', {'path': path, 'applied_at': _now()});
    });
  }

  Future<List<SyncConflict>> conflicts() async {
    final rows = await _db.query('conflicts', orderBy: 'created_at, id');
    return rows.map(_conflictFromRow).toList();
  }

  Future<void> resolveConflict(
    String conflictId, {
    required bool useRemote,
  }) async {
    await _db.transaction((tx) async {
      final rows = await tx.query(
        'conflicts',
        where: 'id = ?',
        whereArgs: [conflictId],
      );
      if (rows.isEmpty) return;
      final requested = _conflictFromRow(rows.first);
      final current = await _findRecord(tx, requested.local.id);
      if (current == null) throw StateError('冲突对应的本地记录不存在');
      final all = (await tx.query(
        'conflicts',
        where: 'record_id = ?',
        whereArgs: [current.id],
      )).map(_conflictFromRow).toList();
      final clocks = <Map<String, int>>[current.clock];
      for (final conflict in all) {
        clocks.addAll([conflict.local.clock, conflict.remote.clock]);
      }
      final chosen = useRemote ? requested.remote : current;
      final resolved = RecordEnvelope(
        id: current.id,
        type: chosen.type,
        data: chosen.data,
        clock: incrementClock(mergeClocks(clocks), deviceId),
        updatedAt: DateTime.now().toUtc(),
        updatedBy: deviceId,
        deleted: chosen.deleted,
      );
      await _saveLocal(tx, resolved);
      await tx.delete(
        'conflicts',
        where: 'record_id = ?',
        whereArgs: [current.id],
      );
    });
  }

  Future<String?> getSetting(String key) async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    if (key.trim().isEmpty) throw ArgumentError.value(key, 'key');
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Includes records/tombstones/conflict alternatives, never settings or identity.
  Future<String> exportBackup() => _db.transaction((tx) async {
    final values = (await tx.query(
      'records',
      orderBy: 'type, id',
    )).map(_recordFromRow).toList();
    final disputes = (await tx.query(
      'conflicts',
      orderBy: 'created_at, id',
    )).map(_conflictFromRow).toList();
    return jsonEncode({
      'format': 'personal-ledger-backup',
      'version': 1,
      'exportedAt': _now(),
      'records': values.map((record) => record.toJson()).toList(),
      'conflicts': disputes.map((conflict) => conflict.toJson()).toList(),
    });
  });

  /// Restores backed-up values as new local changes, retaining unrelated data.
  /// All input is validated before a single transaction changes any state.
  Future<void> importBackup(String json) async {
    final document = jsonObject(jsonDecode(json), 'backup');
    if (document['format'] != 'personal-ledger-backup' ||
        document['version'] is! int ||
        document['version'] != 1) {
      throw const FormatException('备份格式或版本不受支持');
    }
    final rawRecords = document['records'];
    final rawConflicts = document['conflicts'] ?? [];
    if (rawRecords is! List || rawConflicts is! List) {
      throw const FormatException('备份记录和冲突必须是列表');
    }
    final values = <RecordEnvelope>[];
    final ids = <String>{};
    final backupTypes = <String, String>{};
    for (final item in rawRecords) {
      final record = _validatedRecord(
        RecordEnvelope.fromJson(jsonObject(item, 'record')),
        requireClock: true,
      );
      if (!ids.add(record.id)) throw const FormatException('备份包含重复记录ID');
      values.add(record);
      backupTypes[record.id] = record.type;
    }
    final disputes = <SyncConflict>[];
    final conflictIds = <String>{};
    for (final item in rawConflicts) {
      final dispute = SyncConflict.fromJson(jsonObject(item, 'conflict'));
      if (!conflictIds.add(dispute.id) || !ids.contains(dispute.local.id)) {
        throw const FormatException('备份冲突ID重复或对应记录不存在');
      }
      if (backupTypes[dispute.local.id] != dispute.local.type ||
          dispute.local.type != dispute.remote.type) {
        throw const FormatException('备份冲突类型与对应记录不一致');
      }
      disputes.add(
        SyncConflict(
          id: dispute.id,
          local: _validatedRecord(dispute.local, requireClock: true),
          remote: _validatedRecord(dispute.remote, requireClock: true),
        ),
      );
    }
    await _db.transaction((tx) async {
      for (final record in values) {
        final current = await _findRecord(tx, record.id);
        if (current != null && current.type != record.type) {
          throw const FormatException('备份中的记录ID与已有数据类型冲突');
        }
        await _writeNewLocal(
          tx,
          type: record.type,
          id: record.id,
          data: record.data,
          deleted: record.deleted,
          clockSeed: record.clock,
        );
      }
      // Preserve alternative contents for review even after the backup's chosen
      // snapshot has become a new local change with a newer logical clock.
      for (final dispute in disputes) {
        final current = (await _findRecord(tx, dispute.local.id))!;
        for (final alternative in [dispute.local, dispute.remote]) {
          if (!_sameContent(current, alternative)) {
            await _persistConflict(tx, current, alternative);
          }
        }
      }
    });
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  static Map<String, dynamic> _validatedData(
    String type,
    String id,
    Map<String, dynamic> data,
  ) {
    if (id.trim().isEmpty) throw const FormatException('记录ID不能为空');
    if (data.containsKey('id') && data['id'] != id) {
      throw const FormatException('数据ID与记录ID不一致');
    }
    final withId = <String, dynamic>{...data, 'id': id};
    try {
      return switch (type) {
        'asset' => Asset.fromJson(withId).toJson(),
        _ => throw const FormatException('不受支持的记录类型'),
      };
    } on ArgumentError catch (error) {
      throw FormatException(error.message?.toString() ?? '记录字段无效');
    }
  }

  static RecordEnvelope _validatedRecord(
    RecordEnvelope record, {
    bool requireClock = false,
  }) {
    if (requireClock &&
        (!record.clock.values.any((value) => value > 0) ||
            (record.clock[record.updatedBy] ?? 0) <= 0)) {
      throw const FormatException('同步记录缺少有效版本向量');
    }
    return record.copyWith(
      data: _validatedData(record.type, record.id, record.data),
    );
  }

  static RecordEnvelope _recordFromRow(Map<String, Object?> row) =>
      RecordEnvelope(
        id: row['id'] as String,
        type: row['type'] as String,
        data: jsonObject(jsonDecode(row['data'] as String), 'data'),
        clock: jsonObject(
          jsonDecode(row['clock'] as String),
          'clock',
        ).map((key, value) => MapEntry(key, value as int)),
        updatedAt: DateTime.parse(row['updated_at'] as String),
        updatedBy: row['updated_by'] as String,
        deleted: row['deleted'] == 1,
      );

  static RecordEnvelope _recordFromJsonString(String value) =>
      RecordEnvelope.fromJson(jsonObject(jsonDecode(value), 'record'));

  static SyncConflict _conflictFromRow(Map<String, Object?> row) =>
      SyncConflict(
        id: row['id'] as String,
        local: _recordFromJsonString(row['local_json'] as String),
        remote: _recordFromJsonString(row['remote_json'] as String),
      );

  static Future<RecordEnvelope?> _findRecord(
    DatabaseExecutor tx,
    String id,
  ) async {
    final rows = await tx.query(
      'records',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _recordFromRow(rows.first);
  }

  static Future<void> _upsertRecord(
    DatabaseExecutor tx,
    RecordEnvelope record,
  ) async {
    final row = {
      'id': record.id,
      'type': record.type,
      'data': canonicalJson(record.data),
      'clock': canonicalJson(record.clock),
      'updated_at': record.updatedAt.toIso8601String(),
      'updated_by': record.updatedBy,
      'deleted': record.deleted ? 1 : 0,
    };
    // UPDATE avoids SQLite REPLACE deleting the parent of conflict rows.
    final count = await tx.update(
      'records',
      row,
      where: 'id = ?',
      whereArgs: [record.id],
    );
    if (count == 0) await tx.insert('records', row);
  }

  Future<void> _writeNewLocal(
    DatabaseExecutor tx, {
    required String type,
    required String id,
    required Map<String, dynamic> data,
    required bool deleted,
    Map<String, int> clockSeed = const {},
  }) async {
    final current = await _findRecord(tx, id);
    final base = mergeClocks([if (current != null) current.clock, clockSeed]);
    await _saveLocal(
      tx,
      RecordEnvelope(
        id: id,
        type: type,
        data: data,
        clock: incrementClock(base, deviceId),
        updatedAt: DateTime.now().toUtc(),
        updatedBy: deviceId,
        deleted: deleted,
      ),
    );
  }

  Future<void> _saveLocal(DatabaseExecutor tx, RecordEnvelope record) async {
    await _upsertRecord(tx, record);
    final changeId = _id();
    await tx.insert('changes', {
      'change_id': changeId,
      'record_json': canonicalJson(record.toJson()),
      'origin': 'local',
      'created_at': _now(),
    });
    await tx.insert('outbox', {'change_id': changeId});
    await _refreshConflicts(tx, record);
  }

  static bool _sameContent(RecordEnvelope left, RecordEnvelope right) =>
      left.type == right.type &&
      left.deleted == right.deleted &&
      canonicalJson(left.data) == canonicalJson(right.data);

  Future<void> _applyChange(DatabaseExecutor tx, SyncChange change) async {
    final encoded = canonicalJson(change.record.toJson());
    final previous = await tx.query(
      'changes',
      columns: ['record_json'],
      where: 'change_id = ?',
      whereArgs: [change.changeId],
      limit: 1,
    );
    if (previous.isNotEmpty) {
      if (previous.first['record_json'] != encoded) {
        throw const FormatException('远端变更ID与已有内容冲突，整个批次已取消');
      }
      return;
    }
    final incoming = change.record;
    final current = await _findRecord(tx, incoming.id);
    if (current != null && current.type != incoming.type) {
      throw const FormatException('远端记录ID与已有数据类型冲突，整个批次已取消');
    }
    await tx.insert('changes', {
      'change_id': change.changeId,
      'record_json': encoded,
      'origin': 'remote',
      'created_at': _now(),
    });
    if (current == null) {
      await _upsertRecord(tx, incoming);
      return;
    }
    switch (compareClocks(incoming.clock, current.clock)) {
      case ClockRelation.dominates:
        await _upsertRecord(tx, incoming);
        await _refreshConflicts(tx, incoming);
      case ClockRelation.equal:
        if (!_sameContent(current, incoming)) {
          await _persistConflict(tx, current, incoming);
        }
      case ClockRelation.concurrent:
        await _persistConflict(tx, current, incoming);
      case ClockRelation.dominated:
        break;
    }
  }

  Future<void> _refreshConflicts(
    DatabaseExecutor tx,
    RecordEnvelope current,
  ) async {
    final rows = await tx.query(
      'conflicts',
      where: 'record_id = ?',
      whereArgs: [current.id],
    );
    for (final row in rows) {
      final conflict = _conflictFromRow(row);
      final relation = compareClocks(current.clock, conflict.remote.clock);
      if (relation == ClockRelation.dominates ||
          (relation == ClockRelation.equal &&
              _sameContent(current, conflict.remote))) {
        await tx.delete('conflicts', where: 'id = ?', whereArgs: [conflict.id]);
      } else {
        await tx.update(
          'conflicts',
          {'local_json': canonicalJson(current.toJson())},
          where: 'id = ?',
          whereArgs: [conflict.id],
        );
      }
    }
  }

  Future<void> _persistConflict(
    DatabaseExecutor tx,
    RecordEnvelope local,
    RecordEnvelope remote,
  ) async {
    final rows = await tx.query(
      'conflicts',
      where: 'record_id = ?',
      whereArgs: [local.id],
    );
    for (final row in rows) {
      final previous = _conflictFromRow(row);
      final relation = compareClocks(previous.remote.clock, remote.clock);
      if (relation == ClockRelation.dominates ||
          (relation == ClockRelation.equal &&
              _sameContent(previous.remote, remote))) {
        return;
      }
    }
    for (final row in rows) {
      final previous = _conflictFromRow(row);
      if (compareClocks(remote.clock, previous.remote.clock) ==
          ClockRelation.dominates) {
        await tx.delete('conflicts', where: 'id = ?', whereArgs: [previous.id]);
      }
    }
    await tx.insert('conflicts', {
      'id': _id(),
      'record_id': local.id,
      'local_json': canonicalJson(local.toJson()),
      'remote_json': canonicalJson(remote.toJson()),
      'created_at': _now(),
    });
  }
}
