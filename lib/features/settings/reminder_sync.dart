import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/services/allowance_calculator.dart';
import '../../data/services/subscription_reminders.dart';

/// Applies the saved reminder preferences to the system scheduler.
/// Returns false if the system refused to schedule them.
Future<bool> syncReminders(WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  final n = ref.read(notificationServiceProvider);
  try {
    if (s.dailyReminder) {
      await n.scheduleDaily(s.reminderHour, s.reminderMinute);
    } else {
      await n.cancelDaily();
    }
    final config = s.allowance;
    if (s.isStudent && s.allowanceReminder && config != null) {
      final period = AllowanceCalculator.periodFor(config, DateTime.now());
      await n.scheduleAllowance(period?.end ?? config.startDate);
    } else {
      await n.cancelAllowance();
    }
    return await syncSubscriptionReminders(
      repo: ref.read(subscriptionRepositoryProvider),
      notifications: n,
      settings: s,
    );
  } catch (e) {
    // Reminders are optional; never block the app.
    debugPrint('Could not schedule reminders: $e');
    return false;
  }
}
