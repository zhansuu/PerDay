import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/platform/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'buildReminderPlan schedules active recurring assets and skips paused or once',
    () {
      final now = DateTime(2026, 12, 1, 8, 0);
      final assets = [
        Asset(
          id: 'asset-gpt',
          name: 'ChatGPT',
          startedOn: DateTime(2026, 11, 10),
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 2000,
          renewalAmountMinor: 2000,
          currency: 'USD',
          reminderDays: 3,
          status: AssetStatus.active,
        ),
        Asset(
          id: 'asset-fallback',
          name: '宽带续费',
          startedOn: DateTime(2026, 11, 2),
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 10000,
          renewalAmountMinor: 10000,
          currency: 'CNY',
          reminderDays: 5,
          status: AssetStatus.active,
        ),
        Asset(
          id: 'asset-paused',
          name: '已暂停服务',
          startedOn: DateTime(2026, 11, 15),
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 1500,
          renewalAmountMinor: 1500,
          currency: 'CNY',
          status: AssetStatus.paused,
        ),
        Asset(
          id: 'asset-once',
          name: '买断软件',
          startedOn: DateTime(2026, 12, 15),
          cycle: BillingCycle.once,
          purchaseAmountMinor: 9900,
          renewalAmountMinor: 0,
          currency: 'CNY',
          status: AssetStatus.active,
        ),
      ];

      final plan = buildReminderPlan(assets, now);

      expect(plan.any((r) => r.key.startsWith('asset:asset-paused:')), isFalse);
      expect(plan.any((r) => r.key.startsWith('asset:asset-once:')), isFalse);

      final fallback = plan.firstWhere(
        (r) => r.key == 'asset:asset-fallback:2026-12-02',
      );
      expect(fallback.scheduledAt, DateTime(2026, 12, 2, 9));

      final gptDec = plan.firstWhere(
        (r) => r.key == 'asset:asset-gpt:2026-12-10',
      );
      expect(gptDec.scheduledAt, DateTime(2026, 12, 7, 9));
      expect(gptDec.body, contains('USD 20.00'));

      for (var i = 1; i < plan.length; i++) {
        expect(plan[i - 1].scheduledAt.isAfter(plan[i].scheduledAt), isFalse);
      }
    },
  );

  test('buildReminderPlan respects maximum cap and deterministic IDs', () {
    final now = DateTime(2026, 12, 1, 8, 0);
    final assets = [
      for (var i = 0; i < 10; i++)
        Asset(
          id: 'asset-$i',
          name: '服务 $i',
          startedOn: DateTime(2026, 12, 5 + i),
          cycle: BillingCycle.monthly,
          purchaseAmountMinor: 1000 + i,
          renewalAmountMinor: 1000 + i,
          currency: 'CNY',
          reminderDays: 1,
        ),
    ];

    final capped = buildReminderPlan(assets, now, maximum: 5);
    final again = buildReminderPlan(assets, now, maximum: 5);
    expect(capped, hasLength(5));
    expect(capped.map((r) => r.id).toList(), again.map((r) => r.id).toList());
  });
}
