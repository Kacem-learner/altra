import 'dart:math';

import '../../core/utils/dates.dart';

/// The parts of a subscription the schedule needs. Kept separate from the
/// database row so the math is easy to test.
class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.name,
    required this.amountCents,
    required this.startDate,
    this.cancelledAt,
  });
  final int id;
  final String name;
  final int amountCents;

  /// First due date. Its day of the month is the billing day.
  final DateTime startDate;
  final DateTime? cancelledAt;

  bool get active => cancelledAt == null;
  int get billingDay => startDate.day;
}

/// One monthly billing cycle of a subscription.
class BillingCycle {
  const BillingCycle(this.key, this.due);

  /// 'YYYY-MM' of [due]. Identifies the cycle; at most one payment each.
  final String key;
  final DateTime due;

  @override
  bool operator ==(Object other) => other is BillingCycle && other.key == key;
  @override
  int get hashCode => key.hashCode;
  @override
  String toString() => 'BillingCycle($key, $due)';
}

enum PaymentStatus {
  /// A payment is recorded for this cycle.
  paid,

  /// Due today, not yet recorded.
  dueToday,

  /// The latest due date has passed without a recorded payment.
  overdue,

  /// Due within the reminder period (5 days).
  dueSoon,

  /// Due later.
  upcoming,

  /// An older cycle that was never recorded.
  notRecorded,
}

/// Monthly recurrence and reminder rules for subscriptions.
class SubscriptionSchedule {
  SubscriptionSchedule._();

  /// Reminders start this many days before the due date.
  static const reminderDays = 5;

  /// Default reminder times (hours, local time): 8:00 AM, 1:00 PM, 9:00 PM.
  static const reminderHours = [8, 13, 21];

  /// Reminder slots per cycle: every reminder day (incl. the due date) at
  /// every reminder time.
  static const slotsPerCycle = (reminderDays + 1) * 3;

  /// Notification ids at or above this belong to subscription reminders.
  static const notificationIdBase = 1000000;

  static String cycleKey(int year, int month) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// The due date in [year]/[month] for a billing day, moved to the last day
  /// of shorter months (a 31st subscription is due Feb 28/29, Apr 30...).
  static DateTime dueIn(int billingDay, int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, min(billingDay, last));
  }

  static BillingCycle cycleIn(SubscriptionPlan s, int year, int month) {
    final first = DateTime(year, month);
    return BillingCycle(
        cycleKey(first.year, first.month), dueIn(s.billingDay, first.year, first.month));
  }

  /// Parses a cycle key for [s]; null if malformed or before the start.
  static BillingCycle? parseCycle(SubscriptionPlan s, String key) {
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    if (m == null) return null;
    final month = int.parse(m.group(2)!);
    if (month < 1 || month > 12) return null;
    final c = cycleIn(s, int.parse(m.group(1)!), month);
    return c.due.isBefore(Dates.dateOnly(s.startDate)) ? null : c;
  }

  /// Whether cycles exist on [due] (on/after the start, and not after a
  /// cancellation).
  static bool _scheduled(SubscriptionPlan s, DateTime due) {
    if (due.isBefore(Dates.dateOnly(s.startDate))) return false;
    final c = s.cancelledAt;
    return c == null || !due.isAfter(Dates.dateOnly(c));
  }

  /// Cycles with a due date in [from, toExclusive).
  static List<BillingCycle> cyclesBetween(
      SubscriptionPlan s, DateTime from, DateTime toExclusive) {
    final out = <BillingCycle>[];
    var y = from.year, m = from.month;
    while (true) {
      final c = cycleIn(s, y, m);
      if (!c.due.isBefore(toExclusive)) break;
      if (!c.due.isBefore(Dates.dateOnly(from)) && _scheduled(s, c.due)) out.add(c);
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
    return out;
  }

  /// The payment to show now: the most recent due cycle while it is unpaid
  /// (due today or overdue), otherwise the next unpaid one. Null when the
  /// subscription is cancelled.
  static BillingCycle? nextPayment(
      SubscriptionPlan s, Set<String> paidCycles, DateTime now) {
    if (!s.active) return null;
    final today = Dates.dateOnly(now);
    final start = Dates.dateOnly(s.startDate);
    BillingCycle c;
    if (today.isBefore(start)) {
      c = cycleIn(s, start.year, start.month);
    } else {
      c = cycleIn(s, today.year, today.month);
      if (c.due.isAfter(today)) c = cycleIn(s, today.year, today.month - 1);
      if (c.due.isBefore(start)) c = cycleIn(s, start.year, start.month);
    }
    // Skip cycles already paid in advance.
    for (var i = 0; i < 120 && paidCycles.contains(c.key); i++) {
      c = cycleIn(s, c.due.year, c.due.month + 1);
    }
    return c;
  }

  static PaymentStatus statusOf(BillingCycle c, Set<String> paidCycles, DateTime now,
      {BillingCycle? next}) {
    if (paidCycles.contains(c.key)) return PaymentStatus.paid;
    final today = Dates.dateOnly(now);
    final days = Dates.daysBetween(today, c.due);
    if (days == 0) return PaymentStatus.dueToday;
    if (days < 0) {
      return next != null && next.key == c.key
          ? PaymentStatus.overdue
          : PaymentStatus.notRecorded;
    }
    return days <= reminderDays ? PaymentStatus.dueSoon : PaymentStatus.upcoming;
  }

  /// The date a payment is recorded on unless the person picks another:
  /// the due date once it has arrived (most services charge on that day),
  /// or today when paying ahead of time.
  static DateTime defaultPaidOn(BillingCycle c, DateTime now) {
    final today = Dates.dateOnly(now);
    return c.due.isAfter(today) ? today : c.due;
  }

  /// Stable notification id for one reminder slot. Cycles alternate between
  /// two id blocks, so the current and the next cycle never collide.
  static int notificationId(int subscriptionId, BillingCycle c, int dayIndex, int hourIndex) =>
      notificationIdBase +
      subscriptionId * 64 +
      ((c.due.year * 12 + c.due.month) % 2) * slotsPerCycle +
      dayIndex * 3 +
      hourIndex;

  /// All notification ids a cycle can use (to cancel them once paid).
  static List<int> notificationIdsFor(int subscriptionId, BillingCycle c) => [
        for (var d = 0; d <= reminderDays; d++)
          for (var h = 0; h < 3; h++) notificationId(subscriptionId, c, d, h),
      ];

  /// Reminders to schedule after [now]: for each active subscription, its
  /// next [cyclesAhead] unpaid cycles due today or later, every day from
  /// [reminderDays] before the due date through the due date, at each of
  /// [hours] (a subset of [reminderHours]). Nearest first, at most [limit].
  static List<ReminderSlot> reminderSlots({
    required List<SubscriptionPlan> subscriptions,
    required Map<int, Set<String>> paidCycles,
    required DateTime now,
    List<int> hours = reminderHours,
    int cyclesAhead = 2,
    int limit = 400,
  }) {
    final today = Dates.dateOnly(now);
    final slots = <ReminderSlot>[];
    for (final s in subscriptions) {
      if (!s.active) continue;
      final paid = paidCycles[s.id] ?? const <String>{};
      var c = cycleIn(s, today.year, today.month);
      if (c.due.isBefore(today)) c = cycleIn(s, today.year, today.month + 1);
      final start = Dates.dateOnly(s.startDate);
      if (c.due.isBefore(start)) c = cycleIn(s, start.year, start.month);
      var taken = 0;
      for (var guard = 0; taken < cyclesAhead && guard < 24; guard++) {
        if (!paid.contains(c.key)) {
          taken++;
          for (var d = 0; d <= reminderDays; d++) {
            final daysLeft = reminderDays - d;
            final day = Dates.addDays(c.due, -daysLeft);
            for (var h = 0; h < reminderHours.length; h++) {
              if (!hours.contains(reminderHours[h])) continue;
              final at = DateTime(day.year, day.month, day.day, reminderHours[h]);
              if (!at.isAfter(now)) continue;
              slots.add(ReminderSlot(
                id: notificationId(s.id, c, d, h),
                at: at,
                subscriptionId: s.id,
                cycle: c,
                daysLeft: daysLeft,
              ));
            }
          }
        }
        c = cycleIn(s, c.due.year, c.due.month + 1);
      }
    }
    slots.sort((a, b) => a.at.compareTo(b.at));
    return slots.length > limit ? slots.sublist(0, limit) : slots;
  }

  /// "Payment due in 5 days." / "Payment due tomorrow." / "Payment due today."
  static String dueText(int daysLeft) => switch (daysLeft) {
        0 => 'Payment due today.',
        1 => 'Payment due tomorrow.',
        _ => 'Payment due in $daysLeft days.',
      };
}

/// One scheduled reminder.
class ReminderSlot {
  const ReminderSlot({
    required this.id,
    required this.at,
    required this.subscriptionId,
    required this.cycle,
    required this.daysLeft,
  });
  final int id;

  /// Local time it fires.
  final DateTime at;
  final int subscriptionId;
  final BillingCycle cycle;
  final int daysLeft;

  /// Identifies the subscription and cycle (and fire time, so an unchanged
  /// reminder is recognised and not scheduled twice).
  String get payload =>
      'sub:$subscriptionId:${cycle.key}:${at.millisecondsSinceEpoch ~/ 60000}';
}

/// Parsed notification payload.
class ReminderPayload {
  const ReminderPayload(this.subscriptionId, this.cycleKey);
  final int subscriptionId;
  final String cycleKey;

  static ReminderPayload? parse(String? raw) {
    final parts = (raw ?? '').split(':');
    if (parts.length < 3 || parts[0] != 'sub') return null;
    final id = int.tryParse(parts[1]);
    if (id == null || !RegExp(r'^\d{4}-\d{2}$').hasMatch(parts[2])) return null;
    return ReminderPayload(id, parts[2]);
  }
}
