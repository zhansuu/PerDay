import 'dart:math' as math;

import 'date_utils.dart' as dates;
import 'models.dart';

class BillingEntry {
  const BillingEntry({
    required this.date,
    required this.amountMinor,
    required this.currency,
    required this.isInitial,
    required this.label,
  });

  final DateTime date;
  final int amountMinor;
  final String currency;
  final bool isInitial;
  final String label;
}

class BillingEngine {
  static String dateKey(DateTime value) => dates.dateKey(value);

  /// Calendar occurrences in [start, end) anchored on [asset.startedOn].
  static List<DateTime> occurrences(Asset asset, DateTime start, DateTime end) {
    final anchor = asset.startedOn;
    if (anchor == null) return [];
    final first = dates.dateOnly(start);
    final exclusiveEnd = dates.dateOnly(end);
    if (!exclusiveEnd.isAfter(first)) return [];
    if (asset.cycle == BillingCycle.once) {
      return !anchor.isBefore(first) && anchor.isBefore(exclusiveEnd)
          ? [anchor]
          : [];
    }
    final months = _months(asset.cycle);
    final delta = (first.year - anchor.year) * 12 + first.month - anchor.month;
    var index = math.max(0, delta ~/ months);
    var candidate = _at(anchor, asset.cycle, index);
    while (candidate.isBefore(first)) {
      candidate = _at(anchor, asset.cycle, ++index);
    }
    final result = <DateTime>[];
    while (candidate.isBefore(exclusiveEnd)) {
      result.add(candidate);
      candidate = _at(anchor, asset.cycle, ++index);
    }
    return result;
  }

  static double yearlyCostMinor(Asset asset) {
    if (asset.status != AssetStatus.active) return 0;
    return referenceYearlyCostMinor(asset);
  }

  static double monthlyCostMinor(Asset asset) => yearlyCostMinor(asset) / 12;

  static double dailyCostMinor(Asset asset) => yearlyCostMinor(asset) / 365;

  static double referenceYearlyCostMinor(Asset asset) => switch (asset.cycle) {
    BillingCycle.monthly => asset.renewalAmountMinor * 12.0,
    BillingCycle.quarterly => asset.renewalAmountMinor * 4.0,
    BillingCycle.yearly => asset.renewalAmountMinor.toDouble(),
    BillingCycle.once => 0,
  };

  static double referenceMonthlyCostMinor(Asset asset) =>
      referenceYearlyCostMinor(asset) / 12;

  static double referenceDailyCostMinor(Asset asset) =>
      referenceYearlyCostMinor(asset) / 365;

  static DateTime _effectiveEnd(Asset asset, DateTime today) {
    final day = dates.dateOnly(today);
    final pausedOn = asset.pausedOn;
    if (asset.status == AssetStatus.paused &&
        pausedOn != null &&
        !pausedOn.isAfter(day)) {
      return pausedOn;
    }
    return day;
  }

  static int daysUsed(Asset asset, DateTime today) {
    final start = asset.startedOn;
    if (start == null) return 0;
    final end = _effectiveEnd(asset, today);
    return math.max(0, end.difference(start).inDays);
  }

  /// Auto-derived billing timeline from [startedOn], [purchaseAmountMinor],
  /// and [renewalAmountMinor], ordered newest-first.
  static List<BillingEntry> billingHistory(Asset asset, DateTime today) {
    final start = asset.startedOn;
    if (start == null) return const [];
    final end = _effectiveEnd(asset, today);
    if (start.isAfter(end)) return const [];

    final entries = <BillingEntry>[
      BillingEntry(
        date: start,
        amountMinor: asset.purchaseAmountMinor,
        currency: asset.currency,
        isInitial: true,
        label: '首次开通',
      ),
    ];

    if (asset.cycle != BillingCycle.once) {
      var index = 1;
      while (true) {
        final date = _at(start, asset.cycle, index);
        if (date.isAfter(end)) break;
        entries.add(
          BillingEntry(
            date: date,
            amountMinor: asset.renewalAmountMinor,
            currency: asset.currency,
            isInitial: false,
            label: '周期续费',
          ),
        );
        index++;
      }
      if (entries.length > 1) {
        final latest = entries.last;
        entries[entries.length - 1] = BillingEntry(
          date: latest.date,
          amountMinor: latest.amountMinor,
          currency: latest.currency,
          isInitial: false,
          label: '本期续费',
        );
      }
    }

    return entries.reversed.toList(growable: false);
  }

  static int totalSpentMinor(Asset asset, DateTime today) => billingHistory(
    asset,
    today,
  ).fold<int>(0, (total, entry) => total + entry.amountMinor);

  static DateTime? nextRenewalDate(Asset asset, DateTime today) {
    if (asset.status != AssetStatus.active ||
        asset.cycle == BillingCycle.once) {
      return null;
    }
    final start = asset.startedOn;
    if (start == null) return null;
    final day = dates.dateOnly(today);
    if (start.isAfter(day)) return start;
    var index = 1;
    while (true) {
      final candidate = _at(start, asset.cycle, index);
      if (candidate.isAfter(day)) return candidate;
      index++;
    }
  }

  static int _months(BillingCycle cycle) => switch (cycle) {
    BillingCycle.monthly => 1,
    BillingCycle.quarterly => 3,
    BillingCycle.yearly => 12,
    BillingCycle.once => throw StateError('一次性购买没有重复账期'),
  };

  static DateTime _at(DateTime anchor, BillingCycle cycle, int index) {
    final totalMonths =
        anchor.year * 12 + anchor.month - 1 + index * _months(cycle);
    final year = totalMonths ~/ 12;
    final month = totalMonths % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, math.min(anchor.day, lastDay));
  }
}
