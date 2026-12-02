import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';

import 'data/ledger_database.dart';
import 'domain/billing.dart';
import 'domain/models.dart';
import 'domain/money.dart';
import 'domain/records.dart';
import 'platform/credential_store.dart';
import 'platform/file_exchange.dart';
import 'platform/reminder_scheduler.dart';
import 'sync/sync_engine.dart';
import 'sync/sync_settings.dart';
import 'sync/webdav_client.dart';

class AppController extends ChangeNotifier {
  AppController({
    LedgerDatabase? database,
    CredentialStore? credentialStore,
    FileExchange? files,
    ReminderScheduler? reminders,
    DateTime Function()? clock,
    bool enableAutomaticSync = true,
  }) : _database = database,
       _credentials = credentialStore ?? PlatformCredentialStore(),
       _files = files ?? PlatformFileExchange(),
       _reminders = reminders ?? SilentReminderScheduler(),
       _clock = clock ?? DateTime.now,
       _enableAutomaticSync = enableAutomaticSync;

  LedgerDatabase? _database;
  final CredentialStore _credentials;
  final FileExchange _files;
  final ReminderScheduler _reminders;
  final DateTime Function() _clock;
  final bool _enableAutomaticSync;
  Timer? _syncDebounce;
  Timer? _syncTimer;
  bool _syncAgain = false;
  bool _disposed = false;

  bool loading = true;
  bool isSyncing = false;
  String? error;
  String? statusMessage;
  List<Asset> assets = const [];
  List<SyncConflict> conflicts = const [];
  SyncSettings? syncSettings;
  DateTime? lastSyncAt;
  ThemeMode themeMode = ThemeMode.system;
  String displayCurrency = 'CNY';
  bool notificationsEnabled = false;

  LedgerDatabase get _db {
    final database = _database;
    if (database == null) throw StateError('Database not initialized');
    return database;
  }

  DateTime get today {
    final date = _clock();
    return DateTime(date.year, date.month, date.day);
  }

  Future<void> initialize() async {
    try {
      _database ??= await LedgerDatabase.open();
      final savedTheme = await _db.getSetting('theme');
      themeMode = ThemeMode.values.firstWhere(
        (mode) => mode.name == savedTheme,
        orElse: () => ThemeMode.system,
      );
      displayCurrency = await _db.getSetting('display_currency') ?? 'CNY';
      notificationsEnabled =
          await _db.getSetting('notifications_enabled') == 'true';
      lastSyncAt = DateTime.tryParse(
        await _db.getSetting('last_sync_at') ?? '',
      );
      await _reload();
      try {
        syncSettings = await _credentials.load();
      } catch (_) {
        error = '无法读取本机保存的 WebDAV 凭据，请在设置中重新填写。';
      }
      await _refreshReminders();
      _configureAutoSync();
    } catch (exception) {
      error = _messageFor(exception);
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> _reload() async {
    final all = await _db.records();
    assets =
        all
            .where((record) => record.type == 'asset')
            .map((record) => Asset.fromJson(record.data))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    conflicts = await _db.conflicts();
  }

  Future<void> _action(
    Future<void> Function() action, {
    String? success,
    bool mutation = false,
  }) => _run(
    () async {
      await action();
      return true;
    },
    success: success,
    mutation: mutation,
  );

  Future<void> _run(
    Future<bool> Function() action, {
    String? success,
    bool mutation = false,
  }) async {
    error = null;
    statusMessage = null;
    try {
      final applied = await action();
      if (applied) {
        if (mutation) {
          await _reload();
          await _refreshReminders();
          _scheduleSync();
        }
        statusMessage = success;
      }
    } catch (exception) {
      error = _messageFor(exception);
    }
    _notify();
  }

  String _messageFor(Object exception) {
    if (exception is SyncException) return exception.message;
    if (exception is FormatException) return exception.message;
    if (exception is ArgumentError && exception.message is String) {
      return exception.message as String;
    }
    return '操作未完成，请重试。已有数据仍保留在本机。';
  }

  Future<void> saveAsset(Asset asset) => _action(
    () async {
      if (asset.name.trim().isEmpty) {
        throw const FormatException('请填写服务或资产名称。');
      }
      await _db.put('asset', asset.id, asset.toJson());
    },
    success: '资产已保存',
    mutation: true,
  );

  Future<void> toggleAssetStatus(Asset asset) {
    final pausing = asset.status == AssetStatus.active;
    final updated = asset.copyWith(
      status: pausing ? AssetStatus.paused : AssetStatus.active,
      pausedOn: pausing ? today : null,
    );
    return _action(
      () => _db.put('asset', updated.id, updated.toJson()),
      success: pausing ? '已暂停「${asset.name}」' : '已恢复「${asset.name}」',
      mutation: true,
    );
  }

  Future<void> deleteAsset(String id) =>
      _action(() => _db.delete(id), success: '资产已删除', mutation: true);

  Future<void> saveSyncSettings(SyncSettings settings) => _action(() async {
    final uri = Uri.tryParse(settings.serverUrl.trim());
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      throw const FormatException('请填写完整的 WebDAV 地址。');
    }
    if (uri.scheme != 'https' &&
        !(uri.scheme == 'http' && settings.allowInsecure)) {
      throw const FormatException('请使用 HTTPS；本地 HTTP 需要开启允许选项。');
    }
    if (settings.passphrase.length < 8) {
      throw const FormatException('同步口令至少需要 8 个字符。');
    }
    await _credentials.save(settings);
    syncSettings = settings;
    _configureAutoSync();
  }, success: 'WebDAV 设置已保存在本机安全存储');

  Future<void> clearSyncSettings() => _action(() async {
    await _credentials.clear();
    syncSettings = null;
    _syncTimer?.cancel();
    _syncDebounce?.cancel();
  }, success: '本机 WebDAV 设置已移除');

  Future<void> testConnection(SyncSettings settings) async {
    if (isSyncing) return;
    isSyncing = true;
    error = null;
    statusMessage = null;
    _notify();
    WebDavClient? client;
    try {
      client = WebDavClient(settings: settings);
      final supportsConditional = await client.testConnection();
      statusMessage = supportsConditional
          ? 'WebDAV 连接成功，目录可以读写'
          : 'WebDAV 连接成功（兼容模式：请先在单台设备完成首次同步，再连接其他设备）';
    } catch (exception) {
      error = _messageFor(exception);
    } finally {
      client?.close();
      isSyncing = false;
      _notify();
    }
  }

  Future<void> synchronize({
    bool quiet = false,
    SyncDirection direction = SyncDirection.both,
  }) async {
    final settings = syncSettings;
    if (settings == null) {
      if (!quiet) {
        error = '请先在设置中填写自己的 WebDAV。';
        _notify();
      }
      return;
    }
    if (isSyncing) {
      if (quiet) _syncAgain = true;
      return;
    }
    isSyncing = true;
    error = null;
    statusMessage = null;
    _notify();
    final engine = SyncEngine(database: _db, settings: settings);
    try {
      final result = await engine.synchronize(direction: direction);
      await _reload();
      lastSyncAt = _clock();
      await _db.setSetting(
        'last_sync_at',
        lastSyncAt!.toUtc().toIso8601String(),
      );
      await _refreshReminders();
      statusMessage = switch (direction) {
        SyncDirection.uploadOnly =>
          result.uploaded == 0
              ? '云端已是最新，本机暂无待上传更改'
              : '已保存到云端：上传 ${result.uploaded} 条',
        SyncDirection.downloadOnly =>
          result.downloaded == 0
              ? '已从云端检查，暂无新数据'
              : '已从云端读取：下载 ${result.downloaded} 条'
                    '${conflicts.isEmpty ? '' : '，${conflicts.length} 项需要处理冲突'}',
        SyncDirection.both =>
          '同步完成：上传 ${result.uploaded} 条，下载 ${result.downloaded} 条'
              '${conflicts.isEmpty ? '' : '，${conflicts.length} 项需要处理冲突'}',
      };
    } catch (exception) {
      error = _messageFor(exception);
    } finally {
      engine.close();
      isSyncing = false;
      _notify();
      if (_syncAgain) {
        _syncAgain = false;
        _scheduleSync();
      }
    }
  }

  Future<void> resolveConflict(String id, {required bool useRemote}) => _action(
    () => _db.resolveConflict(id, useRemote: useRemote),
    success: '冲突已处理，下次同步会发布选择结果',
    mutation: true,
  );

  void _configureAutoSync() {
    _syncTimer?.cancel();
    _syncDebounce?.cancel();
    if (!_enableAutomaticSync || syncSettings?.autoSync != true) return;
    _syncTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      unawaited(synchronize(quiet: true));
    });
    _scheduleSync();
  }

  void _scheduleSync() {
    if (!_enableAutomaticSync || syncSettings?.autoSync != true) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 5), () {
      unawaited(synchronize(quiet: true));
    });
  }

  Future<void> onForeground() async {
    if (loading || _database == null) return;
    await _reload();
    _notify();
    if (syncSettings?.autoSync == true && _enableAutomaticSync) {
      await synchronize(quiet: true);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) => _action(() async {
    await _db.setSetting('theme', mode.name);
    themeMode = mode;
  });

  Future<void> setDisplayCurrency(String currency) => _action(() async {
    currencyDecimals(currency);
    await _db.setSetting('display_currency', currency);
    displayCurrency = currency;
  });

  Future<void> setNotificationsEnabled(bool enabled) => _action(() async {
    if (enabled && !await _reminders.requestPermission()) {
      throw const FormatException('提醒权限未开启，或当前平台暂不支持系统提醒。');
    }
    notificationsEnabled = enabled;
    await _db.setSetting('notifications_enabled', enabled.toString());
    if (enabled) {
      await _refreshReminders();
    } else {
      await _reminders.cancelAll();
    }
  }, success: enabled ? '续费提醒已开启' : '续费提醒已关闭');

  Future<void> _refreshReminders() async {
    if (!notificationsEnabled) return;
    try {
      await _reminders.reschedule(assets, _clock());
    } catch (_) {
      statusMessage = '数据已保存；系统提醒暂时未能更新，请检查通知权限。';
    }
  }

  Future<void> exportBackup() => _run(() async {
    final backup = await _db.exportBackup();
    return _files.save(
      backup,
      'PerDay-backup-${BillingEngine.dateKey(today)}.json',
      'json',
    );
  }, success: '备份已导出');

  Future<void> importBackup() => _run(
    () async {
      final content = await _files.pick('json');
      if (content == null) return false;
      await _db.importBackup(content);
      return true;
    },
    success: '备份已恢复',
    mutation: true,
  );

  static const _csvColumns = [
    'id',
    'name',
    'category',
    'icon_key',
    'provider',
    'started_on',
    'cycle',
    'purchase_amount',
    'renewal_amount',
    'currency',
    'status',
    'paused_on',
    'reminder_days',
    'management_url',
    'notes',
    'tags',
  ];

  String _csvText(String value) {
    if (RegExp(r'^[=+@\-\t\r]').hasMatch(value)) return "'$value";
    return value;
  }

  String _csvUnescape(String value) {
    if (value.startsWith("'") &&
        RegExp(r'^[=+@\-\t\r]').hasMatch(value.substring(1))) {
      return value.substring(1);
    }
    return value;
  }

  String _amountText(int minor, String currency) {
    final digits = currencyDecimals(currency);
    final factor = math.pow(10, digits).toInt();
    if (digits == 0) return minor.toString();
    return '${minor ~/ factor}.${(minor % factor).toString().padLeft(digits, '0')}';
  }

  Future<void> exportCsv() => _run(() async {
    final rows = <List<String>>[List<String>.from(_csvColumns)];
    for (final asset in assets) {
      final values = <String, String>{
        'id': asset.id,
        'name': asset.name,
        'category': asset.category,
        'icon_key': asset.iconKey,
        'provider': asset.provider,
        'started_on': asset.startedOn == null
            ? ''
            : BillingEngine.dateKey(asset.startedOn!),
        'cycle': asset.cycle.name,
        'purchase_amount': _amountText(
          asset.purchaseAmountMinor,
          asset.currency,
        ),
        'renewal_amount': _amountText(asset.renewalAmountMinor, asset.currency),
        'currency': asset.currency,
        'status': asset.status.name,
        'paused_on': asset.pausedOn == null
            ? ''
            : BillingEngine.dateKey(asset.pausedOn!),
        'reminder_days': asset.reminderDays.toString(),
        'management_url': asset.managementUrl,
        'notes': asset.notes,
        'tags': jsonEncode(asset.tags),
      };
      rows.add(
        _csvColumns.map((column) => _csvText(values[column] ?? '')).toList(),
      );
    }
    final csv = const ListToCsvConverter().convert(rows);
    return _files.save(
      '\uFEFF$csv',
      'PerDay-${BillingEngine.dateKey(today)}.csv',
      'csv',
    );
  }, success: 'CSV 已导出');

  Future<void> importCsv() => _run(
    () async {
      final content = await _files.pick('csv');
      if (content == null) return false;
      final normalized = content
          .replaceFirst(RegExp(r'^\uFEFF'), '')
          .replaceAll('\r\n', '\n');
      final rows = const CsvToListConverter(
        shouldParseNumbers: false,
        eol: '\n',
      ).convert(normalized);
      if (rows.isEmpty) throw const FormatException('CSV 文件为空。');
      final header = rows.first
          .map((value) => value.toString().trim())
          .toList();
      if (!header.contains('id') || !header.contains('name')) {
        throw const FormatException('CSV 需要 id 和 name 表头，请先导出模板。');
      }
      if (rows.length > 10001) {
        throw const FormatException('单次最多导入 10000 条记录。');
      }
      final imported = <RecordEnvelope>[];
      for (var index = 1; index < rows.length; index++) {
        final row = rows[index];
        if (row.every((value) => value.toString().trim().isEmpty)) continue;
        String field(String key, [String fallback = '']) {
          final column = header.indexOf(key);
          return column < 0 || column >= row.length
              ? fallback
              : _csvUnescape(row[column].toString());
        }

        DateTime date(String key) {
          final value = field(key);
          final parsed = DateTime.tryParse(value);
          if (parsed == null || BillingEngine.dateKey(parsed) != value) {
            throw FormatException('第 ${index + 1} 行的 $key 日期应为 YYYY-MM-DD。');
          }
          return parsed;
        }

        final id = field('id').trim();
        final currency = field('currency', 'CNY').trim();
        final rawStatus = field('status', 'active').trim();
        final status = rawStatus == 'archived'
            ? AssetStatus.paused
            : AssetStatus.values.byName(rawStatus);
        final cycleText = field('cycle', 'monthly').trim();
        final purchaseText = field('purchase_amount', '0').trim();
        final renewalText = field('renewal_amount', purchaseText).trim();
        final reminderText = field('reminder_days', '3').trim();
        final data = Asset(
          id: id,
          name: field('name'),
          category: field('category', '其他'),
          iconKey: field('icon_key'),
          provider: field('provider'),
          startedOn: field('started_on').isEmpty ? null : date('started_on'),
          cycle: BillingCycle.values.byName(
            cycleText.isEmpty ? 'monthly' : cycleText,
          ),
          purchaseAmountMinor: parseAmount(
            purchaseText.isEmpty ? '0' : purchaseText,
            currency,
          ),
          renewalAmountMinor: parseAmount(
            renewalText.isEmpty ? '0' : renewalText,
            currency,
          ),
          currency: currency,
          status: status,
          pausedOn: field('paused_on').isEmpty ? null : date('paused_on'),
          reminderDays: int.parse(reminderText.isEmpty ? '3' : reminderText),
          managementUrl: field('management_url'),
          notes: field('notes'),
          tags: field('tags').isEmpty
              ? []
              : List<String>.from(jsonDecode(field('tags')) as List),
        ).toJson();
        imported.add(
          RecordEnvelope(
            id: id,
            type: 'asset',
            data: data,
            clock: const {},
            updatedAt: _clock().toUtc(),
            updatedBy: 'csv-import',
          ),
        );
      }
      await _db.putMany(imported);
      return true;
    },
    success: 'CSV 已导入',
    mutation: true,
  );

  Future<void> loadDemoData() => _action(
    () async {
      if (assets.any((asset) => asset.id == 'demo-chatgpt')) {
        throw const FormatException('示例数据已经加载。');
      }
      final now = today;
      final twoMonthsAgo = DateTime(now.year, now.month - 2, 1);
      final oneMonthAgo = DateTime(now.year, now.month - 1, 1);
      final sixMonthsAgo = DateTime(now.year, now.month - 6, 1);
      final oneYearAgo = DateTime(now.year - 1, now.month, 1);
      final demoAssets = [
        Asset(
          id: 'demo-unicom',
          name: '中国联通套餐',
          category: '生活',
          iconKey: 'china_unicom',
          provider: '手机卡',
          startedOn: twoMonthsAgo,
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 2500,
          renewalAmountMinor: 2500,
          currency: 'CNY',
          notes: '示例数据，可编辑或暂停',
        ),
        Asset(
          id: 'demo-baidu-pan',
          name: '百度网盘',
          category: '娱乐',
          iconKey: 'baidu_pan',
          provider: 'SVIP 会员',
          startedOn: oneYearAgo,
          cycle: BillingCycle.yearly,
          purchaseAmountMinor: 17800,
          renewalAmountMinor: 29800,
          currency: 'CNY',
          notes: '首年优惠 ¥178，次年起按 ¥298/年 续费',
        ),
        Asset(
          id: 'demo-iqiyi',
          name: '爱奇艺',
          category: '娱乐',
          iconKey: 'iqiyi',
          provider: '黄金会员',
          startedOn: sixMonthsAgo,
          cycle: BillingCycle.yearly,
          purchaseAmountMinor: 14800,
          renewalAmountMinor: 21800,
          currency: 'CNY',
        ),
        Asset(
          id: 'demo-chatgpt',
          name: 'ChatGPT',
          category: 'AI',
          iconKey: 'chatgpt',
          provider: 'OpenAI',
          managementUrl: 'https://chatgpt.com',
          startedOn: twoMonthsAgo,
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 2000,
          renewalAmountMinor: 2000,
          currency: 'USD',
        ),
        Asset(
          id: 'demo-deepseek',
          name: 'DeepSeek API',
          category: 'AI',
          iconKey: 'deepseek',
          provider: 'DeepSeek',
          startedOn: oneMonthAgo,
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 3000,
          renewalAmountMinor: 3000,
          currency: 'CNY',
        ),
        Asset(
          id: 'demo-vps',
          name: 'VPS 云服务器',
          category: '基础设施',
          iconKey: 'vps',
          provider: '轻量主机',
          startedOn: oneYearAgo,
          cycle: BillingCycle.yearly,
          purchaseAmountMinor: 9900,
          renewalAmountMinor: 29900,
          currency: 'CNY',
          notes: '首年特惠 ¥99，续费 ¥299/年',
        ),
      ];
      final entries = demoAssets
          .map(
            (asset) => RecordEnvelope(
              id: asset.id,
              type: 'asset',
              data: asset.toJson(),
              clock: const {},
              updatedAt: _clock().toUtc(),
              updatedBy: 'demo',
            ),
          )
          .toList();
      await _db.putMany(entries);
    },
    success: '示例数据已加载，可以编辑、暂停或删除',
    mutation: true,
  );

  void clearError() {
    error = null;
    statusMessage = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _syncTimer?.cancel();
    _syncDebounce?.cancel();
    super.dispose();
  }
}
