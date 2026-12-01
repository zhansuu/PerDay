import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models.dart';
import 'reminder_plan.dart';
import 'reminder_scheduler.dart';

class PlatformReminderScheduler implements ReminderScheduler {
  PlatformReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;
  Future<bool>? _initializing;

  Future<bool> _initialize() {
    if (_ready) return Future.value(true);
    return _initializing ??= _initializeOnce();
  }

  Future<bool> _initializeOnce() async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.linux) return false;
    try {
      tzdata.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      _ready =
          await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              iOS: DarwinInitializationSettings(
                requestAlertPermission: false,
                requestBadgePermission: false,
                requestSoundPermission: false,
              ),
              macOS: DarwinInitializationSettings(
                requestAlertPermission: false,
                requestBadgePermission: false,
                requestSoundPermission: false,
              ),
              windows: WindowsInitializationSettings(
                appName: 'PerDay',
                appUserModelId: 'dev.assetdesk.AssetDesk',
                guid: '3bf03440-99e4-4db7-baa7-4980813977ae',
              ),
            ),
          ) ??
          false;
      return _ready;
    } catch (_) {
      _initializing = null;
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!await _initialize()) return false;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      case TargetPlatform.iOS:
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      case TargetPlatform.macOS:
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      case TargetPlatform.windows:
        return true;
      default:
        return false;
    }
  }

  @override
  Future<void> reschedule(List<Asset> assets, DateTime now) async {
    if (!await _initialize()) return;
    await _plugin.cancelAll();
    final requests = buildReminderPlan(assets, now);
    for (final request in requests) {
      await _plugin.zonedSchedule(
        id: request.id,
        title: request.title,
        body: request.body,
        scheduledDate: tz.TZDateTime.from(request.scheduledAt, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'assetdesk_due_dates',
            '资产续费提醒',
            channelDescription: '周期续费资产的本地到期提醒',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: request.key,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    if (await _initialize()) await _plugin.cancelAll();
  }
}
