import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/currencies.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../models/app_settings.dart';
import '../providers.dart';
import '../repositories/settings_repository.dart';
import '../repositories/subscription_repository.dart';
import 'notification_service.dart';
import 'subscription_schedule.dart';
import 'subscription_service.dart';
import 'transaction_entry_service.dart';

/// The reminders that should be scheduled right now: 5 days before each
/// unpaid due date through the due date, at the chosen times, for active
/// subscriptions. Empty when reminders are off.
List<ScheduledReminder> subscriptionReminders({
  required List<SubscriptionRecord> subscriptions,
  required List<SubscriptionPaymentRecord> payments,
  required AppSettings settings,
  required DateTime now,
}) {
  if (!settings.onboarded || !settings.subscriptionReminders) return const [];
  final paid = <int, Set<String>>{};
  for (final p in payments) {
    paid.putIfAbsent(p.subscriptionId, () => <String>{}).add(p.cycle);
  }
  final byId = {for (final s in subscriptions) s.id: s};
  final symbol = currencyFor(settings.currencyCode).symbol;
  return [
    for (final slot in SubscriptionSchedule.reminderSlots(
      subscriptions: [for (final s in subscriptions) s.plan],
      paidCycles: paid,
      now: now,
      hours: settings.subscriptionReminderHours,
    ))
      () {
        final s = byId[slot.subscriptionId]!;
        return ScheduledReminder(
          id: slot.id,
          at: slot.at,
          title: 'Upcoming Subscription Payment',
          body: '${s.name} — ${Money.format(s.amountCents, symbol)}\n'
              '${SubscriptionSchedule.dueText(slot.daysLeft)} '
              'Due ${Dates.day(slot.cycle.due)}.',
          payload: slot.payload,
        );
      }(),
  ];
}

/// Re-applies subscription reminders from the database. Returns false if the
/// system refused (reminders are optional; the schedule stays in ALTRA).
Future<bool> syncSubscriptionReminders({
  required SubscriptionRepository repo,
  required NotificationService notifications,
  required AppSettings settings,
}) async {
  try {
    await notifications.syncSubscriptionReminders(subscriptionReminders(
      subscriptions: await repo.all(),
      payments: await repo.payments(),
      settings: settings,
      now: DateTime.now(),
    ));
    return true;
  } catch (e) {
    debugPrint('Could not schedule subscription reminders: $e');
    return false;
  }
}

/// Route to open for a tapped reminder, or null.
String? reminderRoute(String? payload) {
  final p = ReminderPayload.parse(payload);
  return p == null ? null : '/subscriptions/${p.subscriptionId}?cycle=${p.cycleKey}';
}

/// "Mark as paid" pressed on a reminder while ALTRA is closed (or open):
/// runs in a background isolate, records the payment through the same
/// services as the app, then clears that cycle's reminders.
@pragma('vm:entry-point')
Future<void> subscriptionReminderBackground(NotificationResponse response) async {
  if (response.actionId != ReminderActions.paid) return;
  final payload = ReminderPayload.parse(response.payload);
  if (payload == null) return;
  WidgetsFlutterBinding.ensureInitialized();
  NotificationService.backgroundHandler = subscriptionReminderBackground;
  final notifications = NotificationService();
  final outcome = await recordPaymentFromReminder(payload, AppDatabase.new);
  if (outcome.cancelIds.isNotEmpty) await notifications.cancelIds(outcome.cancelIds);
  await notifications.showPaymentRecorded(outcome.message);
}

/// Records a reminder's payment. Separated for testing.
Future<({String message, List<int> cancelIds})> recordPaymentFromReminder(
  ReminderPayload payload,
  AppDatabase Function() openDatabase,
) async {
  AppDatabase? db;
  ProviderContainer? container;
  try {
    db = openDatabase();
    final settings = await SettingsRepository(db).load();
    if (!settings.onboarded) {
      return (message: 'Open ALTRA to finish setting it up.', cancelIds: const <int>[]);
    }
    container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(settings),
    ]);
    container.listen(categoriesProvider, (_, _) {});
    await container.read(categoriesProvider.future);
    final result = await container.read(subscriptionServiceProvider).recordPayment(
          subscriptionId: payload.subscriptionId,
          cycleKey: payload.cycleKey,
        );
    return (
      message: result.message(currencyFor(settings.currencyCode).symbol),
      cancelIds: SubscriptionSchedule.notificationIdsFor(
          payload.subscriptionId, result.cycle),
    );
  } on EntryException catch (e) {
    return (message: e.message, cancelIds: const <int>[]);
  } catch (e) {
    debugPrint('Recording a subscription payment failed: $e');
    return (
      message: "Couldn't record the payment. Open ALTRA to try again.",
      cancelIds: const <int>[],
    );
  } finally {
    container?.dispose();
    await db?.close();
  }
}
