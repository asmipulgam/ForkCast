import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/time.dart';

/// Reminders scheduled on the phone itself, so they work offline.
class NudgeService {
  NudgeService(this._clock);
  final Clock _clock;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  /// Schedules a "time to leave" reminder. False if the phone can't show it.
  Future<bool> leaveAt(DateTime when, {required String title, required String body}) async {
    if (kIsWeb) return false;
    try {
      await (_ready ??= _plugin.initialize(
          settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_nudge'),
        iOS: DarwinInitializationSettings(),
      )));
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.requestNotificationsPermission() == false) return false;
      final exact = await android?.canScheduleExactNotifications() ?? true;
      await _plugin.zonedSchedule(
        id: 1,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(_clock.toDevice(when), tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('leave', 'Time to leave for class',
              importance: Importance.high, priority: Priority.high),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e) {
      debugPrint('Could not schedule nudge: $e');
      return false;
    }
  }

  Future<void> cancelAll() async {
    if (_ready != null) await _plugin.cancelAll();
  }
}
