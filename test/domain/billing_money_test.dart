import 'package:asset_desk/domain/billing.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

Asset example({
  BillingCycle cycle = BillingCycle.monthly,
  DateTime? startedOn,
  int purchaseAmountMinor = 12000,
  int renewalAmountMinor = 12000,
  AssetStatus status = AssetStatus.active,
  DateTime? pausedOn,
}) => Asset(
  id: 'asset-1',
  name: '订阅服务',
  startedOn: startedOn ?? DateTime(2025, 1, 31),
  cycle: cycle,
  purchaseAmountMinor: purchaseAmountMinor,
  renewalAmountMinor: renewalAmountMinor,
  currency: 'CNY',
  status: status,
  pausedOn: pausedOn,
);

void main() {
  group('calendar billing & auto-derived history', () {
    test('31st clamps in February and returns to 31st without drift', () {
      final due = BillingEngine.occurrences(
        example(),
        DateTime(2025),
        DateTime(2025, 5),
      );
      expect(due.map(BillingEngine.dateKey), [
        '2025-01-31',
        '2025-02-28',
        '2025-03-31',
        '2025-04-30',
      ]);
    });

    test('quarterly calendar retains the original anchor day', () {
      final due = BillingEngine.occurrences(
        example(cycle: BillingCycle.quarterly),
        DateTime(2025),
        DateTime(2026),
      );
      expect(due.map(BillingEngine.dateKey), [
        '2025-01-31',
        '2025-04-30',
        '2025-07-31',
        '2025-10-31',
      ]);
    });

    test(
      'leap-day annual bill returns to February 29 in the next leap year',
      () {
        final due = BillingEngine.occurrences(
          example(cycle: BillingCycle.yearly, startedOn: DateTime(2024, 2, 29)),
          DateTime(2024),
          DateTime(2029),
        );
        expect(due.map(BillingEngine.dateKey), [
          '2024-02-29',
          '2025-02-28',
          '2026-02-28',
          '2027-02-28',
          '2028-02-29',
        ]);
      },
    );

    test(
      'ranges are inclusive at start, exclusive at end and never predate startedOn',
      () {
        expect(
          BillingEngine.occurrences(
            example(),
            DateTime(2024),
            DateTime(2025, 1, 31),
          ),
          isEmpty,
        );
        expect(
          BillingEngine.occurrences(
            example(),
            DateTime(2025, 1, 31),
            DateTime(2025, 2, 28),
          ),
          [DateTime(2025, 1, 31)],
        );
      },
    );

    test(
      'normalized costs use renewal price and ignore paused or once assets',
      () {
        final promo = example(
          purchaseAmountMinor: 5000,
          renewalAmountMinor: 12000,
        );
        expect(BillingEngine.monthlyCostMinor(promo), 12000);
        expect(
          BillingEngine.monthlyCostMinor(
            example(cycle: BillingCycle.quarterly),
          ),
          4000,
        );
        expect(
          BillingEngine.monthlyCostMinor(example(cycle: BillingCycle.yearly)),
          1000,
        );
        expect(BillingEngine.yearlyCostMinor(promo), 144000);
        expect(
          BillingEngine.dailyCostMinor(promo),
          closeTo(144000 / 365, 0.000001),
        );
        expect(
          BillingEngine.monthlyCostMinor(example(cycle: BillingCycle.once)),
          0,
        );
        expect(
          BillingEngine.yearlyCostMinor(example(status: AssetStatus.paused)),
          0,
        );
        expect(
          BillingEngine.dailyCostMinor(example(status: AssetStatus.paused)),
          0,
        );
        expect(
          BillingEngine.referenceDailyCostMinor(
            example(status: AssetStatus.paused),
          ),
          closeTo(144000 / 365, 0.000001),
        );
      },
    );

    test(
      'billingHistory tracks purchase price, renewals, and pause freeze',
      () {
        final vps = example(
          cycle: BillingCycle.yearly,
          startedOn: DateTime(2024, 12, 1),
          purchaseAmountMinor: 9900,
          renewalAmountMinor: 29900,
        );
        final history = BillingEngine.billingHistory(
          vps,
          DateTime(2026, 12, 1),
        );
        expect(history, hasLength(3));
        expect(history[0].label, '本期续费');
        expect(history[0].amountMinor, 29900);
        expect(BillingEngine.dateKey(history[0].date), '2026-12-01');
        expect(history[1].label, '周期续费');
        expect(history[1].amountMinor, 29900);
        expect(history[2].label, '首次开通');
        expect(history[2].amountMinor, 9900);
        expect(
          BillingEngine.totalSpentMinor(vps, DateTime(2026, 12, 1)),
          69700,
        );
        expect(BillingEngine.daysUsed(vps, DateTime(2026, 12, 1)), 730);
        expect(
          BillingEngine.nextRenewalDate(vps, DateTime(2026, 12, 1)),
          DateTime(2027, 12, 1),
        );

        final paused = vps.copyWith(
          status: AssetStatus.paused,
          pausedOn: DateTime(2025, 6, 1),
        );
        final pausedHistory = BillingEngine.billingHistory(
          paused,
          DateTime(2026, 12, 1),
        );
        expect(pausedHistory, hasLength(1));
        expect(pausedHistory.single.label, '首次开通');
        expect(BillingEngine.daysUsed(paused, DateTime(2026, 12, 1)), 182);
        expect(
          BillingEngine.nextRenewalDate(paused, DateTime(2026, 12, 1)),
          isNull,
        );
      },
    );
  });

  group('exact money', () {
    test(
      'parses zero-, two- and three-decimal currencies without rounding',
      () {
        expect(parseAmount('1,234.56', 'CNY'), 123456);
        expect(parseAmount('0.10', 'USD'), 10);
        expect(parseAmount('123', 'JPY'), 123);
        expect(parseAmount('1.234', 'KWD'), 1234);
        expect(parseAmount('-0.01', 'USD'), -1);
        expect(currencyDecimals('cny'), 2);
      },
    );
    test(
      'rejects excess precision, exponent notation and malformed grouping',
      () {
        for (final input in ['1.005', '1e3', '12,34', '', 'NaN', '.']) {
          expect(() => parseAmount(input, 'CNY'), throwsFormatException);
        }
        expect(() => parseAmount('1.0', 'JPY'), throwsFormatException);
        expect(
          () => parseAmount('90071992547409.92', 'USD'),
          throwsFormatException,
        );
        expect(() => currencyDecimals('ZZZ'), throwsArgumentError);
      },
    );
    test('formats integer amounts exactly, including maximum safe integer', () {
      expect(formatMoney(123456, 'CNY'), 'CNY 1,234.56');
      expect(formatMoney(123, 'JPY'), 'JPY 123');
      expect(formatMoney(1, 'KWD'), 'KWD 0.001');
      expect(formatMoney(-1, 'USD', includeCurrency: false), '-0.01');
      expect(
        formatMoney(maxExactMinorAmount, 'CNY', includeCurrency: false),
        '90,071,992,547,409.91',
      );
      expect(
        parseAmount(
          formatMoney(maxExactMinorAmount, 'CNY', includeCurrency: false),
          'CNY',
        ),
        maxExactMinorAmount,
      );
    });
  });
}
