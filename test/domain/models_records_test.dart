import 'package:asset_desk/domain/date_utils.dart';
import 'package:asset_desk/domain/models.dart';
import 'package:asset_desk/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'unified asset dates serialize as calendar dates; optional fields clear cleanly',
    () {
      final asset = Asset(
        id: 'a',
        name: '百度网盘',
        category: '娱乐',
        iconKey: 'baidu_pan',
        provider: '百度',
        startedOn: DateTime.utc(2026, 12, 1, 16),
        cycle: BillingCycle.yearly,
        purchaseAmountMinor: 17800,
        renewalAmountMinor: 29800,
        currency: 'cny',
        status: AssetStatus.paused,
        pausedOn: DateTime(2027, 1, 15, 22),
        tags: ['work'],
      );
      expect(asset.toJson()['startedOn'], '2026-12-01');
      expect(asset.toJson()['pausedOn'], '2027-01-15');
      expect(asset.toJson()['currency'], 'CNY');
      expect(asset.toJson()['iconKey'], 'baidu_pan');
      expect(Asset.fromJson(asset.toJson()).toJson(), asset.toJson());

      final cleared = asset.copyWith(startedOn: null, pausedOn: null);
      expect(cleared.startedOn, isNull);
      expect(cleared.pausedOn, isNull);
      expect(() => asset.tags.add('mutate'), throwsUnsupportedError);

      // Legacy 'archived' status maps cleanly to 'paused'.
      final legacy = Asset.fromJson({
        'id': 'legacy-1',
        'name': '旧服务',
        'status': 'archived',
      });
      expect(legacy.status, AssetStatus.paused);
      expect(legacy.cycle, BillingCycle.monthly);
      expect(legacy.purchaseAmountMinor, 0);
      expect(legacy.renewalAmountMinor, 0);
    },
  );

  test('invalid dates, currencies and negative amounts are rejected', () {
    expect(() => parseDate('2025-02-29', 'date'), throwsFormatException);
    expect(() => parseDate('2026-13-01', 'date'), throwsFormatException);
    expect(
      () => parseDate('2026-12-01T00:00:00Z', 'date'),
      throwsFormatException,
    );
    expect(
      () =>
          Asset(id: 'a', name: '测试', purchaseAmountMinor: -1, currency: 'CNY'),
      throwsArgumentError,
    );
    expect(
      () => Asset(id: 'a', name: '测试', renewalAmountMinor: -1, currency: 'CNY'),
      throwsArgumentError,
    );
    expect(
      () => Asset(id: 'a', name: '测试', currency: 'ZZZ'),
      throwsArgumentError,
    );
  });

  group('version vectors', () {
    test(
      'missing counters are zero and logical equality ignores zero entries',
      () {
        expect(compareClocks({'a': 1}, {'a': 1, 'b': 0}), ClockRelation.equal);
        expect(compareClocks({}, {}), ClockRelation.equal);
      },
    );
    test(
      'detects causal dominance in both directions and concurrent branches',
      () {
        expect(
          compareClocks({'a': 2, 'b': 1}, {'a': 1}),
          ClockRelation.dominates,
        );
        expect(
          compareClocks({'a': 1}, {'a': 2, 'b': 1}),
          ClockRelation.dominated,
        );
        expect(
          compareClocks({'a': 2}, {'a': 1, 'b': 1}),
          ClockRelation.concurrent,
        );
      },
    );
    test('merge plus increment dominates every seen branch', () {
      final merged = incrementClock(
        mergeClocks([
          {'a': 2},
          {'a': 1, 'b': 3},
          {'c': 4},
        ]),
        'a',
      );
      expect(merged, {'a': 3, 'b': 3, 'c': 4});
      expect(compareClocks(merged, {'a': 1, 'b': 3}), ClockRelation.dominates);
    });
  });

  test('records and changes round-trip and deeply freeze their payloads', () {
    final tags = ['x'];
    final record = RecordEnvelope(
      id: 'a',
      type: 'asset',
      data: {'id': 'a', 'tags': tags},
      clock: {'a': 1},
      updatedAt: DateTime.utc(2026),
      updatedBy: 'a',
    );
    tags.add('outside');
    expect(record.data['tags'], ['x']);
    expect(
      () => (record.data['tags'] as List).add('inside'),
      throwsUnsupportedError,
    );
    final change = SyncChange(changeId: 'c', record: record);
    expect(SyncChange.fromJson(change.toJson()).toJson(), change.toJson());
    expect(canonicalJson({'b': 2, 'a': 1}), canonicalJson({'a': 1, 'b': 2}));
  });
}
