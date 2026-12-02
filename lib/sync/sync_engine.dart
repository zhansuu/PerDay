import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/ledger_database.dart';
import '../domain/records.dart';
import '../domain/models.dart';
import 'sync_crypto.dart';
import 'sync_exception.dart';
import 'sync_settings.dart';
import 'webdav_client.dart';

export 'sync_exception.dart';

enum SyncDirection { both, uploadOnly, downloadOnly }

class SyncResult {
  const SyncResult({
    this.uploaded = 0,
    this.downloaded = 0,
    this.conflicts = 0,
  });

  /// Successfully acknowledged changes, not HTTP requests.
  final int uploaded;
  final int downloaded;

  /// Total currently unresolved conflicts after this synchronization.
  final int conflicts;
}

/// Pull, authenticate, merge, then append immutable encrypted change batches.
/// Neither a SQLite file nor shared mutable record documents are uploaded.
class SyncEngine {
  SyncEngine({
    required this.database,
    required this.settings,
    http.Client? client,
  }) : _webdav = WebDavClient(settings: settings, client: client),
       _cipher = SyncCipher(passphrase: settings.passphrase);

  static const _maxChangesPerBatch = 500;
  static const _maxPullBytes = 64 * 1024 * 1024;
  static final _idPattern = RegExp(r'^[0-9a-f]{32}$');

  final LedgerDatabase database;
  final SyncSettings settings;
  final WebDavClient _webdav;
  final SyncCipher _cipher;
  bool _running = false;
  bool _closed = false;

  String _batchKey(String vaultId, String path) => '$vaultId/$path';

  Map<String, dynamic> _jsonObject(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return decoded;
    } catch (_) {
      throw const SyncException('invalid_remote_file', '远端同步数据不是有效的 JSON 对象。');
    }
  }

  Future<String> _decodeVault(List<int> encrypted) async {
    final vault = _jsonObject(
      await _cipher.decrypt(encrypted, context: 'vault.json'),
    );
    if (vault['format'] != 'assetdesk-vault' ||
        vault['version'] != 1 ||
        vault['vaultId'] is! String ||
        !_idPattern.hasMatch(vault['vaultId'] as String)) {
      throw const SyncException('invalid_vault', '远端同步库标识无效，请恢复备份。');
    }
    return vault['vaultId'] as String;
  }

  Future<String> _ensureVault() async {
    var encrypted = await _webdav.readVault();
    if (encrypted == null) {
      final existing = await _webdav.listBatchPaths();
      if (existing.isNotEmpty) {
        // Another device may have completed initialization after our first GET.
        encrypted = await _webdav.readVault();
        if (encrypted == null) {
          throw const SyncException(
            'missing_vault',
            '远端已有同步批次，但缺少同步库标识。请恢复 vault.json 备份，避免混合不同加密数据。',
          );
        }
      }
      if (encrypted == null) {
        final supportsConditional = await _webdav.probeWriteCapabilities();
        final candidateVaultId = SyncCipher.randomId();
        final candidate = utf8.encode(
          jsonEncode({
            'format': 'assetdesk-vault',
            'version': 1,
            'vaultId': candidateVaultId,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        await _webdav.createVault(
          await _cipher.encrypt(candidate, context: 'vault.json'),
        );
        // Always read the winner, including after a 412 initialization race.
        encrypted = await _webdav.readVault();
        if (encrypted == null) {
          throw const SyncException(
            'vault_initialization_failed',
            '同步库初始化未完成，请重试。',
          );
        }
        final remoteVaultId = await _decodeVault(encrypted);
        if (!supportsConditional && remoteVaultId != candidateVaultId) {
          throw const SyncException(
            'vault_initialization_conflict',
            '检测到另一台设备同时初始化同步库，已安全中止本次同步，请重试。',
          );
        }
        return remoteVaultId;
      }
    }
    return _decodeVault(encrypted);
  }

  Future<_DecodedBatch> _decodeBatch(
    String path,
    String vaultId,
    List<int> encrypted,
  ) async {
    final payload = _jsonObject(
      await _cipher.decrypt(encrypted, context: path),
    );
    final batchId = path.substring(
      'changes/batch-'.length,
      path.length - '.json'.length,
    );
    if (payload['format'] != 'assetdesk-changes' ||
        payload['version'] != 1 ||
        payload['vaultId'] != vaultId ||
        payload['batchId'] != batchId) {
      throw const SyncException('invalid_batch', '远端批次版本、文件标识或所属同步库不匹配。');
    }
    final items = payload['changes'];
    if (items is! List || items.isEmpty || items.length > _maxChangesPerBatch) {
      throw const SyncException('invalid_batch', '远端同步批次包含无效数量的变更。');
    }
    try {
      final changes = items.map((item) {
        if (item is! Map<String, dynamic>) throw const FormatException();
        final change = SyncChange.fromJson(item);
        final record = change.record;
        if ((record.clock[record.updatedBy] ?? 0) <= 0 ||
            (record.data.containsKey('id') && record.data['id'] != record.id)) {
          throw const FormatException();
        }
        final data = {...record.data, 'id': record.id};
        switch (record.type) {
          case 'asset':
            Asset.fromJson(data);
          default:
            throw const FormatException();
        }
        return change;
      }).toList();
      return _DecodedBatch(path, changes);
    } catch (_) {
      throw const SyncException('invalid_batch', '远端变更记录结构损坏，未执行上传。');
    }
  }

  Future<List<_DecodedBatch>> _pullAndValidate(String vaultId) async {
    final decoded = <_DecodedBatch>[];
    final fingerprints = <String, String>{};
    final types = <String, String>{
      for (final record in await database.records(includeDeleted: true))
        record.id: record.type,
    };
    var totalBytes = 0;
    for (final path in await _webdav.listBatchPaths()) {
      if (await database.hasSeenBatch(_batchKey(vaultId, path))) continue;
      final encrypted = await _webdav.readBatch(path);
      totalBytes += encrypted.length;
      if (totalBytes > _maxPullBytes) {
        throw const SyncException(
          'pull_too_large',
          '待导入同步数据超过 64 MB，请使用本地备份迁移。',
        );
      }
      final batch = await _decodeBatch(path, vaultId, encrypted);
      for (final change in batch.changes) {
        final previousType = types[change.record.id];
        if (previousType != null && previousType != change.record.type) {
          throw const SyncException(
            'record_type_collision',
            '远端记录 ID 与已有数据类型冲突。',
          );
        }
        types[change.record.id] = change.record.type;
        final fingerprint = canonicalJson(change.toJson());
        final previous = fingerprints[change.changeId];
        if (previous != null && previous != fingerprint) {
          throw const SyncException(
            'duplicate_change_id',
            '远端变更标识对应不同内容，已停止同步。',
          );
        }
        fingerprints[change.changeId] = fingerprint;
      }
      decoded.add(batch);
    }
    return decoded;
  }

  Future<List<SyncChange>> _snapshot(List<SyncChange> capturedPending) async {
    final changes = List<SyncChange>.of(capturedPending);
    final represented = changes
        .map((change) => canonicalJson(change.record.toJson()))
        .toSet();
    final types = <String, String>{};
    void add(RecordEnvelope record) {
      final type = types[record.id];
      if (type != null && type != record.type) {
        throw const SyncException(
          'record_type_collision',
          '快照中同一记录 ID 对应不同数据类型。',
        );
      }
      types[record.id] = record.type;
      if (represented.add(canonicalJson(record.toJson()))) {
        changes.add(
          SyncChange(changeId: SyncCipher.randomId(), record: record),
        );
      }
    }

    for (final pending in capturedPending) {
      final previous = types[pending.record.id];
      if (previous != null && previous != pending.record.type) {
        throw const SyncException(
          'record_type_collision',
          '待上传记录 ID 对应不同数据类型。',
        );
      }
      types[pending.record.id] = pending.record.type;
    }
    for (final record in await database.records(includeDeleted: true)) {
      add(record);
    }
    for (final conflict in await database.conflicts()) {
      add(conflict.local);
      add(conflict.remote);
    }
    return changes;
  }

  List<List<SyncChange>> _chunks(List<SyncChange> changes) {
    final result = <List<SyncChange>>[];
    var current = <SyncChange>[];
    // Leave room for the surrounding version, vault and batch metadata.
    var bytes = 1024;
    try {
      for (final change in changes) {
        final size = utf8.encode(jsonEncode(change.toJson())).length + 1;
        if (size + 1024 > SyncCipher.maxPlaintextBytes) {
          throw const SyncException('record_too_large', '某条本地记录过大，无法加入同步批次。');
        }
        if (current.length == _maxChangesPerBatch ||
            bytes + size > SyncCipher.maxPlaintextBytes) {
          result.add(current);
          current = [];
          bytes = 1024;
        }
        current.add(change);
        bytes += size;
      }
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException('invalid_local_record', '本地记录无法编码为同步数据。');
    }
    if (current.isNotEmpty) result.add(current);
    return result;
  }

  Future<int> _pull(String vaultId) async {
    // Validate every new batch before importing anything or uploading local
    // changes. A wrong key or damaged batch therefore cannot mix new data in.
    final incoming = await _pullAndValidate(vaultId);
    var downloaded = 0;
    for (final batch in incoming) {
      await database.applyRemoteBatch(
        _batchKey(vaultId, batch.path),
        batch.changes,
      );
      downloaded += batch.changes.length;
    }
    return downloaded;
  }

  Future<int> _push(String vaultId) async {
    var uploaded = 0;
    final marker = '$vaultId/__snapshot_complete__';
    final needsSnapshot = !await database.hasSeenBatch(marker);
    // Capture outbox IDs first. Later user edits may enter the snapshot, but
    // only these captured IDs can be acknowledged by this synchronization.
    final capturedPending = await database.pendingChanges();
    final capturedIds = capturedPending
        .map((change) => change.changeId)
        .toList();
    final outgoing = needsSnapshot
        ? await _snapshot(capturedPending)
        : capturedPending;
    final chunks = _chunks(outgoing);
    for (final changes in chunks) {
      final batchId = SyncCipher.randomId();
      final path = 'changes/batch-$batchId.json';
      final plaintext = utf8.encode(
        jsonEncode({
          'format': 'assetdesk-changes',
          'version': 1,
          'vaultId': vaultId,
          'batchId': batchId,
          'deviceId': database.deviceId,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'changes': changes.map((change) => change.toJson()).toList(),
        }),
      );
      final encrypted = await _cipher.encrypt(plaintext, context: path);
      final created = await _webdav.createBatch(path, encrypted);
      if (!created) {
        // A unique path should never already exist. Retain the outbox rather
        // than acknowledging a remote file whose contents we did not write.
        throw const SyncException('batch_collision', '远端批次文件已存在，请重试生成新的批次。');
      }
      // The snapshot already exists locally. Mark the path without replaying
      // its alternatives into the user's current conflict state.
      await database.applyRemoteBatch(_batchKey(vaultId, path), const []);
      if (!needsSnapshot) {
        await database.markChangesUploaded(
          changes.map((change) => change.changeId).toList(),
        );
      }
      uploaded += changes.length;
    }
    if (needsSnapshot) {
      // A partial snapshot must retain every captured outbox item for retry.
      await database.markChangesUploaded(capturedIds);
      await database.applyRemoteBatch(marker, const []);
    }
    return uploaded;
  }

  Future<SyncResult> synchronize({
    SyncDirection direction = SyncDirection.both,
  }) async {
    if (_closed) throw const SyncException('client_closed', '同步连接已经关闭。');
    if (_running) {
      throw const SyncException('sync_in_progress', '同步正在进行，请等待完成。');
    }
    _running = true;
    try {
      final String vaultId;
      if (direction == SyncDirection.downloadOnly) {
        await _webdav.verifyBaseDirectory();
        final encryptedVault = await _webdav.readVault();
        if (encryptedVault == null) {
          throw const SyncException(
            'remote_vault_not_found',
            '云端尚未有同步数据，请先在已有数据的设备上执行「保存到云端」。',
          );
        }
        vaultId = await _decodeVault(encryptedVault);
      } else {
        await _webdav.ensureDirectories();
        vaultId = await _ensureVault();
      }
      final downloaded = direction == SyncDirection.uploadOnly
          ? 0
          : await _pull(vaultId);
      final uploaded = direction == SyncDirection.downloadOnly
          ? 0
          : await _push(vaultId);
      return SyncResult(
        uploaded: uploaded,
        downloaded: downloaded,
        conflicts: (await database.conflicts()).length,
      );
    } finally {
      _running = false;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _webdav.close();
    _cipher.clearCachedKeys();
  }
}

class _DecodedBatch {
  const _DecodedBatch(this.path, this.changes);
  final String path;
  final List<SyncChange> changes;
}
