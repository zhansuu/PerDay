import 'package:asset_desk/app_controller.dart';
import 'package:asset_desk/data/ledger_database.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/platform/credential_store.dart';
import 'package:asset_desk/platform/file_exchange.dart';
import 'package:asset_desk/platform/reminder_scheduler.dart';
import 'package:asset_desk/sync/sync_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFileExchange implements FileExchange {
  String? savedName;
  String? savedExtension;
  String? savedContent;
  bool saveResult = true;
  String? nextPickedContent;

  @override
  Future<bool> save(String content, String name, String extension) async {
    savedContent = content;
    savedName = name;
    savedExtension = extension;
    return saveResult;
  }

  @override
  Future<String?> pick(String extension) async => nextPickedContent;
}

class FakeReminderScheduler implements ReminderScheduler {
  bool grantPermission = true;
  int rescheduleCount = 0;
  int cancelCount = 0;

  @override
  Future<bool> requestPermission() async => grantPermission;

  @override
  Future<void> reschedule(List<Asset> assets, DateTime now) async {
    rescheduleCount++;
  }

  @override
  Future<void> cancelAll() async {
    cancelCount++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LedgerDatabase db;
  late MemoryCredentialStore credentials;
  late FakeFileExchange files;
  late FakeReminderScheduler reminders;
  late AppController controller;

  setUp(() async {
    db = await LedgerDatabase.open(inMemory: true, deviceId: 'dev-a');
    credentials = MemoryCredentialStore();
    files = FakeFileExchange();
    reminders = FakeReminderScheduler();
    controller = AppController(
      database: db,
      credentialStore: credentials,
      files: files,
      reminders: reminders,
      clock: () => DateTime(2026, 12, 1, 10, 0),
      enableAutomaticSync: false,
    );
    await controller.initialize();
  });

  tearDown(() async {
    controller.dispose();
    await db.close();
  });

  test('saves, pauses, resumes, and deletes assets cleanly', () async {
    final asset = Asset(
      id: 'a1',
      name: 'VPS 云服务器',
      category: '基础设施',
      iconKey: 'vps',
      startedOn: DateTime(2026, 1, 1),
      cycle: BillingCycle.yearly,
      purchaseAmountMinor: 9900,
      renewalAmountMinor: 29900,
      currency: 'CNY',
    );
    await controller.saveAsset(asset);
    expect(controller.assets, hasLength(1));
    expect(controller.error, isNull);

    await controller.toggleAssetStatus(controller.assets.single);
    expect(controller.assets.single.status, AssetStatus.paused);
    expect(controller.assets.single.pausedOn, DateTime(2026, 12, 1));
    expect(controller.statusMessage, contains('已暂停'));

    await controller.toggleAssetStatus(controller.assets.single);
    expect(controller.assets.single.status, AssetStatus.active);
    expect(controller.assets.single.pausedOn, isNull);
    expect(controller.statusMessage, contains('已恢复'));

    await controller.deleteAsset('a1');
    expect(controller.assets, isEmpty);
  });

  test('preferences and notifications toggle behave cleanly', () async {
    await controller.setThemeMode(ThemeMode.dark);
    await controller.setDisplayCurrency('USD');
    expect(controller.themeMode, ThemeMode.dark);
    expect(controller.displayCurrency, 'USD');

    reminders.grantPermission = false;
    await controller.setNotificationsEnabled(true);
    expect(controller.notificationsEnabled, isFalse);
    expect(controller.error, isNotNull);

    reminders.grantPermission = true;
    await controller.setNotificationsEnabled(true);
    expect(controller.notificationsEnabled, isTrue);
    expect(reminders.rescheduleCount, 1);

    await controller.setNotificationsEnabled(false);
    expect(controller.notificationsEnabled, isFalse);
    expect(reminders.cancelCount, 1);
  });

  test('JSON backup export, cancel, and restore round-trip', () async {
    await controller.saveAsset(
      Asset(
        id: 'a1',
        name: '个人域名',
        category: '基础设施',
        iconKey: 'domain',
        purchaseAmountMinor: 6500,
        renewalAmountMinor: 8500,
      ),
    );

    files.saveResult = false;
    await controller.exportBackup();
    expect(controller.statusMessage, isNull);

    files.saveResult = true;
    await controller.exportBackup();
    expect(controller.statusMessage, '备份已导出');
    expect(files.savedExtension, 'json');
    expect(files.savedName, startsWith('PerDay-backup-'));
    final exported = files.savedContent!;

    await controller.deleteAsset('a1');
    expect(controller.assets, isEmpty);

    files.nextPickedContent = null;
    await controller.importBackup();
    expect(controller.statusMessage, isNull);
    expect(controller.assets, isEmpty);

    files.nextPickedContent = exported;
    await controller.importBackup();
    expect(controller.statusMessage, '备份已恢复');
    expect(controller.assets.single.name, '个人域名');
    expect(controller.assets.single.renewalAmountMinor, 8500);
  });

  test(
    'CSV export/import escapes formula prefixes and round-trips cleanly',
    () async {
      final asset = Asset(
        id: 'csv-a1',
        name: '=SUM(A1:A2)',
        category: '工作',
        iconKey: 'vps',
        provider: '+Vendor',
        startedOn: DateTime(2026, 10, 1),
        cycle: BillingCycle.quarterly,
        purchaseAmountMinor: 1234,
        renewalAmountMinor: 2345,
        currency: 'USD',
        notes: '-leading dash and @mention',
        tags: ['dev'],
      );
      await controller.saveAsset(asset);

      await controller.exportCsv();
      expect(files.savedExtension, 'csv');
      expect(files.savedName, startsWith('PerDay-'));
      final csv = files.savedContent!;
      expect(csv, contains("'=SUM(A1:A2)"));
      expect(csv, contains("'+Vendor"));
      expect(csv, contains("'-leading dash and @mention"));

      final db2 = await LedgerDatabase.open(inMemory: true, deviceId: 'dev-b');
      final files2 = FakeFileExchange()..nextPickedContent = csv;
      final controller2 = AppController(
        database: db2,
        credentialStore: MemoryCredentialStore(),
        files: files2,
        reminders: FakeReminderScheduler(),
        clock: () => DateTime(2026, 12, 1),
        enableAutomaticSync: false,
      );
      await controller2.initialize();

      await controller2.importCsv();
      expect(controller2.error, isNull);
      final imported = controller2.assets.single;
      expect(imported.name, '=SUM(A1:A2)');
      expect(imported.iconKey, 'vps');
      expect(imported.provider, '+Vendor');
      expect(imported.notes, '-leading dash and @mention');
      expect(imported.cycle, BillingCycle.quarterly);
      expect(imported.purchaseAmountMinor, 1234);
      expect(imported.renewalAmountMinor, 2345);
      expect(imported.currency, 'USD');

      controller2.dispose();
      await db2.close();
    },
  );

  test(
    'loadDemoData prevents duplicates and saveSyncSettings validates inputs',
    () async {
      await controller.loadDemoData();
      expect(controller.assets.length, 6);

      await controller.loadDemoData();
      expect(controller.error, contains('示例数据已经加载'));

      await controller.saveSyncSettings(
        const SyncSettings(
          serverUrl: 'not-a-url',
          username: 'u',
          password: 'p',
          passphrase: 'secret-passphrase',
        ),
      );
      expect(controller.error, contains('WebDAV 地址'));

      await controller.saveSyncSettings(
        const SyncSettings(
          serverUrl: 'http://nas.local/dav/',
          username: 'u',
          password: 'p',
          passphrase: 'secret-passphrase',
          allowInsecure: false,
        ),
      );
      expect(controller.error, contains('HTTPS'));

      await controller.saveSyncSettings(
        const SyncSettings(
          serverUrl: 'https://dav.example.com/dav/',
          username: 'u',
          password: 'p',
          passphrase: 'short',
        ),
      );
      expect(controller.error, contains('8 个字符'));

      await controller.saveSyncSettings(
        const SyncSettings(
          serverUrl: 'https://dav.example.com/dav/',
          username: 'u',
          password: 'p',
          passphrase: 'strong-passphrase',
        ),
      );
      expect(controller.error, isNull);
      expect(
        controller.syncSettings?.serverUrl,
        'https://dav.example.com/dav/',
      );

      await controller.clearSyncSettings();
      expect(controller.syncSettings, isNull);
    },
  );
}
