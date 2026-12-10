import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Optional local reminders. Uses inexact scheduling, so no exact-alarm
/// permission is needed.
class NotificationService {
  NotificationService();

  static const _dailyId = 1;
  static const _allowanceId = 2;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'altra_reminders',
      'Reminders',
      channelDescription: 'Optional reminders to record your spending',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: 'ic_stat_altra',
    ),
  );

  Future<void> init() async {
    if (_ready) return;
    try {
      // Android only accepts real IANA zone IDs, so pick one that matches
      // the device's current offset; "8:00 PM" then means local 8:00 PM.
      tzdata.initializeTimeZones();
      tz.setLocalLocation(deviceLocation(DateTime.now()));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_altra'),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  /// The IANA zone that best matches [now]'s offset and abbreviation.
  /// Requires the time zone database to be loaded.
  @visibleForTesting
  static tz.Location deviceLocation(DateTime now) {
    final utcMs = now.toUtc().millisecondsSinceEpoch;
    final offset = now.timeZoneOffset;
    final names = tz.timeZoneDatabase.locations.keys.toList()..sort();
    final sameOffset = [
      for (final name in names)
        if (tz.getLocation(name).timeZone(utcMs).offset == offset) name,
    ];
    String? pick;
    for (final name in sameOffset) {
      if (tz.getLocation(name).timeZone(utcMs).abbreviation == now.timeZoneName) {
        pick = name;
        break;
      }
    }
    pick ??= sameOffset.isNotEmpty ? sameOffset.first : 'UTC';
    return tz.getLocation(pick);
  }

  /// Asks for the Android 13+ notification permission. Returns true if
  /// notifications can be shown.
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? false;
  }

  Future<void> scheduleDaily(int hour, int minute) async {
    await init();
    if (!_ready) throw StateError('Notifications are unavailable');
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: _dailyId,
      title: 'ALTRA',
      body: "Take a moment to record today's spending.",
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> cancelDaily() async {
    await init();
    if (!_ready) throw StateError('Notifications are unavailable');
    await _plugin.cancel(id: _dailyId);
  }

  /// One-off reminder at 8:00 AM on the next allowance date.
  Future<void> scheduleAllowance(DateTime nextDate) async {
    await init();
    if (!_ready) throw StateError('Notifications are unavailable');
    final at = tz.TZDateTime(tz.local, nextDate.year, nextDate.month, nextDate.day, 8);
    await _plugin.cancel(id: _allowanceId);
    if (!at.isAfter(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      id: _allowanceId,
      title: 'Allowance day',
      body: 'Record your allowance in ALTRA to keep your budget accurate.',
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelAllowance() async {
    await init();
    if (!_ready) throw StateError('Notifications are unavailable');
    await _plugin.cancel(id: _allowanceId);
  }
}
