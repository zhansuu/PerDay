import '../domain/models.dart';

abstract class ReminderScheduler {
  Future<bool> requestPermission();
  Future<void> reschedule(List<Asset> assets, DateTime now);
  Future<void> cancelAll();
}

class SilentReminderScheduler implements ReminderScheduler {
  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> reschedule(List<Asset> assets, DateTime now) async {}

  @override
  Future<void> cancelAll() async {}
}
