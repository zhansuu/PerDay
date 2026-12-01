import 'package:asset_desk/app_controller.dart';
import 'package:asset_desk/app_info.dart';
import 'package:asset_desk/data/ledger_database.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/domain/records.dart';
import 'package:asset_desk/main.dart';
import 'package:asset_desk/platform/credential_store.dart';
import 'package:asset_desk/platform/file_exchange.dart';
import 'package:asset_desk/platform/reminder_scheduler.dart';
import 'package:asset_desk/ui/asset_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestFileExchange implements FileExchange {
  @override
  Future<String?> pick(String extension) async => null;

  @override
  Future<bool> save(String content, String name, String extension) async =>
      true;
}

Future<({LedgerDatabase db, AppController controller})> _createController({
  String deviceId = 'test-device',
}) async {
  final db = await LedgerDatabase.open(inMemory: true, deviceId: deviceId);
  final controller = AppController(
    database: db,
    credentialStore: MemoryCredentialStore(),
    files: _TestFileExchange(),
    reminders: SilentReminderScheduler(),
    clock: () => DateTime(2026, 12, 1, 9, 0),
    enableAutomaticSync: false,
  );
  await controller.initialize();
  return (db: db, controller: controller);
}

Future<void> _drainAsync(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('built-in icon library auto-matches common vendors and utilities', () {
    expect(suggestAssetIcon('中国联通套餐')?.key, 'china_unicom');
    expect(suggestAssetIcon('移动宽带')?.key, 'china_mobile');
    expect(suggestAssetIcon('电信 5G')?.key, 'china_telecom');
    expect(suggestAssetIcon('ChatGPT Plus')?.key, 'chatgpt');
    expect(suggestAssetIcon('Gemini Advanced')?.key, 'gemini');
    expect(suggestAssetIcon('Claude Pro')?.key, 'claude');
    expect(suggestAssetIcon('DeepSeek API')?.key, 'deepseek');
    expect(suggestAssetIcon('家里水费')?.key, 'water');
    expect(suggestAssetIcon('本月电费')?.key, 'electricity');
    expect(suggestAssetIcon('racknerd vps')?.key, 'vps');
  });

  testWidgets(
    'desktop shell loads demo data, shows timeline, pauses service, adds asset, and opens about',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final env = (await tester.runAsync(_createController))!;

      await tester.pumpWidget(
        AssetDeskApp(controller: env.controller, initialize: false),
      );
      await _drainAsync(tester);

      expect(find.text('PerDay'), findsOneWidget);
      expect(find.text('添加你的第一项资产或服务'), findsOneWidget);

      await tester.ensureVisible(find.text('先用示例数据体验'));
      await tester.tap(find.text('先用示例数据体验'));
      await _drainAsync(tester);

      expect(find.text('添加示例数据？'), findsOneWidget);
      await tester.tap(find.text('添加示例'));
      await _drainAsync(tester);

      expect(find.text('每日总成本'), findsOneWidget);
      expect(find.text('每月平均成本'), findsOneWidget);
      expect(find.text('中国联通套餐'), findsOneWidget);
      expect(find.text('ChatGPT'), findsOneWidget);

      // Open detail dialog for ChatGPT and verify auto-derived timeline
      await tester.ensureVisible(find.text('ChatGPT'));
      await tester.tap(find.text('ChatGPT'));
      await _drainAsync(tester);

      expect(find.text('周期记录'), findsOneWidget);
      expect(find.text('累计支出'), findsOneWidget);

      // Pause ChatGPT from detail dialog
      await tester.tap(find.widgetWithText(OutlinedButton, '暂停服务'));
      await _drainAsync(tester);

      final chatgpt = env.controller.assets.firstWhere(
        (a) => a.id == 'demo-chatgpt',
      );
      expect(chatgpt.status, AssetStatus.paused);
      expect(find.text('已暂停'), findsWidgets);

      // Open Add Asset dialog and pick an icon + set purchase & renewal prices
      await tester.tap(find.widgetWithText(FilledButton, '新增资产'));
      await _drainAsync(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, '服务 / 资产名称'),
        '宿舍水费',
      );
      await _drainAsync(tester);

      await tester.tap(find.text('更换图标'));
      await _drainAsync(tester);
      expect(find.text('选择服务图标'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, '搜索图标，例如：联通、GPT、DeepSeek、水费、VPS'),
        '水费',
      );
      await _drainAsync(tester);
      await tester.ensureVisible(find.text('水费').last);
      await tester.tap(find.text('水费').last);
      await _drainAsync(tester);

      await tester.enterText(find.widgetWithText(TextFormField, '购买价格'), '30');
      await _drainAsync(tester);

      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await _drainAsync(tester);

      expect(
        env.controller.assets.any(
          (a) => a.name == '宿舍水费' && a.iconKey == 'water',
        ),
        isTrue,
      );

      // Navigate to Settings and verify About PerDay section
      await tester.tap(find.text('设置'));
      await _drainAsync(tester);

      expect(find.text('关于 ${AppInfo.appName}'), findsOneWidget);
      expect(find.text(AppInfo.languageAndFramework), findsOneWidget);
      expect(find.text('GitHub 仓库'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        env.controller.dispose();
        await env.db.close();
      });
    },
  );

  testWidgets('mobile navigation switches tabs and resolves sync conflicts', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = (await tester.runAsync(() async {
      final created = await _createController(deviceId: 'phone-a');
      await created.controller.saveAsset(
        Asset(
          id: 'conflict-1',
          name: '云盘 A',
          category: '基础设施',
          purchaseAmountMinor: 1000,
          renewalAmountMinor: 1000,
        ),
      );
      await created.db.applyRemoteBatch('changes/batch-0001.json', [
        SyncChange(
          changeId: 'remote-c1',
          record: RecordEnvelope(
            id: 'conflict-1',
            type: 'asset',
            data: Asset(
              id: 'conflict-1',
              name: '云盘 B',
              category: '基础设施',
              purchaseAmountMinor: 1000,
              renewalAmountMinor: 1500,
            ).toJson(),
            clock: const {'phone-b': 1},
            updatedAt: DateTime.utc(2026, 12, 1),
            updatedBy: 'phone-b',
          ),
        ),
      ]);
      await created.controller.onForeground();
      return created;
    }))!;

    await tester.pumpWidget(
      AssetDeskApp(controller: env.controller, initialize: false),
    );
    await _drainAsync(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('有 1 条同步冲突需要选择版本'), findsOneWidget);

    await tester.tap(find.text('查看'));
    await _drainAsync(tester);

    expect(find.text('需要处理的同步冲突'), findsOneWidget);
    expect(find.text('WebDAV 同步'), findsOneWidget);

    await tester.tap(find.text('查看版本'));
    await _drainAsync(tester);

    expect(find.text('保留本机版本'), findsOneWidget);
    expect(find.text('采用远端版本'), findsOneWidget);
    await tester.tap(find.text('采用远端版本'));
    await _drainAsync(tester);

    expect(env.controller.conflicts, isEmpty);
    expect(env.controller.assets.single.name, '云盘 B');

    await tester.tap(find.text('资产'));
    await _drainAsync(tester);
    expect(find.text('云盘 B'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      env.controller.dispose();
      await env.db.close();
    });
  });
}
