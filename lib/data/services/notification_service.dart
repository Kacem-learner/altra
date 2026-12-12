import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A subscription reminder ready to schedule.
class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String payload;
}

/// Notification action ids for subscription reminders.
class ReminderActions {
  ReminderActions._();
  static const paid = 'paid';
  static const view = 'view';
  static const dismiss = 'dismiss';
}

/// Optional local reminders. All of them are ordinary notifications scheduled
/// with inexact timing: no alarm permission is needed, and Android may deliver
/// one a little after its time to save battery.
class NotificationService {
  NotificationService();

  static const _dailyId = 1;
  static const _allowanceId = 2;
  static const _paymentRecordedId = 999999;

  /// First id of subscription reminders (see SubscriptionSchedule).
  static const subscriptionIdBase = 1000000;

  /// Called when a notification (or its "View" action) is opened while
  /// ALTRA runs. Set by the app.
  static void Function(NotificationResponse response)? onResponse;

  /// Handles actions that don't open the app ("Mark as paid") in a
  /// background isolate. Must be a top-level `vm:entry-point` function.
  static DidReceiveBackgroundNotificationResponseCallback? backgroundHandler;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _subscriptionDetails = AndroidNotificationDetails(
    'altra_subscriptions',
    'Subscription reminders',
    channelDescription: 'Reminders before subscription payments are due',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_altra',
    color: Color(0xFFF2C94C),
    category: AndroidNotificationCategory.reminder,
    actions: [
      AndroidNotificationAction(ReminderActions.paid, 'Mark as paid'),
      AndroidNotificationAction(ReminderActions.view, 'View payment',
          showsUserInterface: true),
      AndroidNotificationAction(ReminderActions.dismiss, 'Dismiss'),
    ],
  );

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
        onDidReceiveNotificationResponse: (r) => onResponse?.call(r),
        onDidReceiveBackgroundNotificationResponse: backgroundHandler,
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

  /// The notification that started the app, if one did (taken once).
  Future<NotificationResponse?> launchResponse() async {
    await init();
    if (!_ready) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse;
  }

  /// Whether notifications from ALTRA can appear (permission granted and not
  /// blocked in system settings). Null if unknown.
  Future<bool?> enabled() async {
    await init();
    return _android?.areNotificationsEnabled();
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Makes the scheduled subscription reminders exactly [reminders]:
  /// unchanged ones are left alone, changed ones are replaced (same id) and
  /// any others are cancelled, so nothing is ever scheduled twice.
  Future<void> syncSubscriptionReminders(List<ScheduledReminder> reminders) async {
    await init();
    if (!_ready) throw StateError('Notifications are unavailable');
    // Follow the phone if its time zone changed since the app started.
    tz.setLocalLocation(deviceLocation(DateTime.now()));
    final pending = await _plugin.pendingNotificationRequests();
    final existing = {
      for (final p in pending)
        if (p.id >= subscriptionIdBase) p.id: p.payload,
    };
    final wanted = {for (final r in reminders) r.id};
    for (final id in existing.keys) {
      if (!wanted.contains(id)) await _plugin.cancel(id: id);
    }
    for (final r in reminders) {
      // The payload records the fire time, so an identical pending reminder
      // is recognised and left alone.
      final payload = r.payload;
      if (existing[r.id] == payload) continue;
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        scheduledDate: tz.TZDateTime(
            tz.local, r.at.year, r.at.month, r.at.day, r.at.hour, r.at.minute),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _subscriptionDetails.channelId,
            _subscriptionDetails.channelName,
            channelDescription: _subscriptionDetails.channelDescription,
            importance: _subscriptionDetails.importance,
            priority: _subscriptionDetails.priority,
            icon: _subscriptionDetails.icon,
            color: _subscriptionDetails.color,
            category: _subscriptionDetails.category,
            actions: _subscriptionDetails.actions,
            styleInformation: BigTextStyleInformation(r.body),
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }

  /// Removes shown and scheduled reminders with these ids.
  Future<void> cancelIds(Iterable<int> ids) async {
    await init();
    if (!_ready) return;
    for (final id in ids) {
      await _plugin.cancel(id: id);
    }
  }

  /// Brief confirmation after "Mark as paid" from a notification.
  Future<void> showPaymentRecorded(String message) async {
    await init();
    if (!_ready) return;
    await _plugin.show(
      id: _paymentRecordedId,
      title: 'Payment recorded',
      body: message,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'altra_subscriptions',
          'Subscription reminders',
          channelDescription: 'Reminders before subscription payments are due',
          icon: 'ic_stat_altra',
          color: Color(0xFFF2C94C),
          timeoutAfter: 6000,
        ),
      ),
    );
  }
}
