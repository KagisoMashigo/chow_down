import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'timers.dart';

/// Rings through the phone's own notifications.
class PhoneAlarm implements Alarm {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool?>? _ready;
  bool _asked = false;
  final _wanted = <int, DateTime>{};

  Future<bool?> _prepare() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_timer'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> set(int id, DateTime at, String title, String body) async {
    _wanted[id] = at;
    try {
      await _prepare();
      var exact = await _schedule(id, at, title, body);
      if (_asked) return exact;
      // Asked with the first timer, when it's plain what it's for. And after setting it, as
      // the timer doesn't wait for an answer.
      _asked = true;
      final allowed =
          await (_android?.requestNotificationsPermission() ??
              _plugin
                  .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
                  ?.requestPermissions(alert: true, sound: true)) ??
          true;
      // An iPhone drops what was set before it was allowed. By now the timer may have been
      // stopped or changed, though.
      if (allowed && _wanted[id] == at) exact = await _schedule(id, at, title, body);
      return exact && allowed;
    } on PlatformException catch (e) {
      debugPrint('Alarm: $e');
      return false;
    }
  }

  /// Whether it will ring on time.
  Future<bool> _schedule(int id, DateTime at, String title, String body) async {
    // Already past: the timer shows as done by itself.
    if (!at.isAfter(DateTime.now())) return true;
    final exact = await _android?.canScheduleExactNotifications() ?? true;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'timers',
          'Kitchen timers',
          channelDescription: 'Rings when a timer finishes',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
    );
    return exact;
  }

  @override
  Future<void> cancel(int id) async {
    _wanted.remove(id);
    try {
      await _prepare();
      await _plugin.cancel(id: id);
    } on PlatformException catch (e) {
      debugPrint('Alarm: $e');
    }
  }

  @override
  Future<void> askToRingOnTime() async {
    await _android?.requestNotificationsPermission();
    await _android?.requestExactAlarmsPermission();
  }
}
