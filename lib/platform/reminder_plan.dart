import '../domain/billing.dart';
import '../domain/models.dart';
import '../domain/money.dart';

class ReminderRequest {
  const ReminderRequest({
    required this.id,
    required this.key,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String key;
  final String title;
  final String body;
  final DateTime scheduledAt;
}

int _notificationId(String key) {
  var hash = 0x811c9dc5;
  for (final code in key.codeUnits) {
    hash = ((hash ^ code) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

List<ReminderRequest> buildReminderPlan(
  List<Asset> assets,
  DateTime now, {
  int maximum = 64,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final end = DateTime(today.year + 1, today.month, today.day + 1);
  final result = <ReminderRequest>[];

  DateTime? reminderDate(DateTime due, int leadDays) {
    final day = DateTime(due.year, due.month, due.day);
    final lead = day.subtract(Duration(days: leadDays));
    final preferred = DateTime(lead.year, lead.month, lead.day, 9);
    if (preferred.isAfter(now)) return preferred;
    final onDue = DateTime(day.year, day.month, day.day, 9);
    return onDue.isAfter(now) ? onDue : null;
  }

  for (final asset in assets) {
    if (asset.status != AssetStatus.active ||
        asset.cycle == BillingCycle.once ||
        asset.startedOn == null) {
      continue;
    }
    for (final due in BillingEngine.occurrences(asset, today, end)) {
      if (due == asset.startedOn) continue;
      final dueKey = BillingEngine.dateKey(due);
      final scheduledAt = reminderDate(due, asset.reminderDays);
      if (scheduledAt == null) continue;
      final key = 'asset:${asset.id}:$dueKey';
      result.add(
        ReminderRequest(
          id: _notificationId(key),
          key: key,
          title: '${asset.name} · 续费提醒',
          body:
              '$dueKey 预计续费 ${formatMoney(asset.renewalAmountMinor, asset.currency)}',
          scheduledAt: scheduledAt,
        ),
      );
    }
  }

  result.sort((a, b) {
    final order = a.scheduledAt.compareTo(b.scheduledAt);
    return order == 0 ? a.key.compareTo(b.key) : order;
  });
  return result.take(maximum).toList(growable: false);
}
