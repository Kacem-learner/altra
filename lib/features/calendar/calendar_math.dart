import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../data/repositories/subscription_repository.dart';
import '../../data/services/subscription_schedule.dart';

enum TypeFilter { all, income, expense }

/// Calendar filters: type and category.
class TxFilter {
  const TxFilter({this.type = TypeFilter.all, this.categoryId});
  final TypeFilter type;
  final int? categoryId;

  bool get active => type != TypeFilter.all || categoryId != null;

  bool matches(TxRecord t) =>
      (type == TypeFilter.all || t.type == type.name) &&
      (categoryId == null || t.categoryId == categoryId);
}

/// Exact integer totals (centavos) for a day or period.
class DayTotals {
  const DayTotals({
    required this.incomeCents,
    required this.expenseCents,
    required this.count,
  });
  final int incomeCents;
  final int expenseCents;
  final int count;

  int get netCents => incomeCents - expenseCents;
}

/// Totals for transactions from [start] (inclusive) to [end] (exclusive),
/// in local time.
DayTotals periodTotals(
    Iterable<TxRecord> txs, DateTime start, DateTime end, TxFilter filter) {
  var income = 0, expense = 0, count = 0;
  for (final t in txs) {
    if (!filter.matches(t) || !Dates.inRange(t.occurredAt, start, end)) continue;
    count++;
    if (t.type == 'income') {
      income += t.amountCents;
    } else {
      expense += t.amountCents;
    }
  }
  return DayTotals(incomeCents: income, expenseCents: expense, count: count);
}

/// Per-day totals for the month containing [month], keyed by day of month.
/// Days without matching transactions are absent.
Map<int, DayTotals> dailyTotals(
    Iterable<TxRecord> txs, DateTime month, TxFilter filter) {
  final start = Dates.startOfMonth(month), end = Dates.startOfNextMonth(month);
  final income = <int, int>{}, expense = <int, int>{}, count = <int, int>{};
  for (final t in txs) {
    if (!filter.matches(t) || !Dates.inRange(t.occurredAt, start, end)) continue;
    final d = t.occurredAt.day;
    count[d] = (count[d] ?? 0) + 1;
    final bucket = t.type == 'income' ? income : expense;
    bucket[d] = (bucket[d] ?? 0) + t.amountCents;
  }
  return {
    for (final d in count.keys)
      d: DayTotals(
          incomeCents: income[d] ?? 0, expenseCents: expense[d] ?? 0, count: count[d]!),
  };
}

/// Matching transactions on [day], newest first.
List<TxRecord> transactionsOn(Iterable<TxRecord> txs, DateTime day, TxFilter filter) {
  final start = Dates.dateOnly(day), end = Dates.addDays(start, 1);
  return txs
      .where((t) => filter.matches(t) && Dates.inRange(t.occurredAt, start, end))
      .toList()
    ..sort((a, b) {
      final c = b.occurredAt.compareTo(a.occurredAt);
      return c != 0 ? c : b.id.compareTo(a.id);
    });
}

/// A subscription due date shown in the calendar.
class SubscriptionDue {
  const SubscriptionDue(this.subscription, this.cycle, this.status);
  final SubscriptionRecord subscription;
  final BillingCycle cycle;
  final PaymentStatus status;
}

/// Subscription due dates in [month], by day of the month. Includes the
/// schedule's cycles (from the start date, up to a cancellation) and every
/// recorded payment, so paid history stays visible after cancelling or
/// changing the schedule. Each cycle appears once.
Map<int, List<SubscriptionDue>> subscriptionDuesIn(
  DateTime month,
  List<SubscriptionRecord> subscriptions,
  List<SubscriptionPaymentRecord> payments,
  DateTime now, {
  TxFilter filter = const TxFilter(),
}) {
  if (filter.type == TypeFilter.income) return const {};
  final start = Dates.startOfMonth(month), end = Dates.startOfNextMonth(month);
  final paid = <int, Set<String>>{};
  for (final p in payments) {
    paid.putIfAbsent(p.subscriptionId, () => <String>{}).add(p.cycle);
  }
  final out = <int, List<SubscriptionDue>>{};
  for (final s in subscriptions) {
    if (filter.categoryId != null && s.categoryId != filter.categoryId) continue;
    final cycles = paid[s.id] ?? const <String>{};
    final next = SubscriptionSchedule.nextPayment(s.plan, cycles, now);
    final seen = <String>{};
    void add(BillingCycle c) {
      if (!seen.add(c.key)) return;
      out.putIfAbsent(c.due.day, () => []).add(SubscriptionDue(
          s, c, SubscriptionSchedule.statusOf(c, cycles, now, next: next)));
    }

    for (final p in payments) {
      if (p.subscriptionId == s.id && Dates.inRange(p.dueDate, start, end)) {
        add(BillingCycle(p.cycle, Dates.dateOnly(p.dueDate)));
      }
    }
    for (final c in SubscriptionSchedule.cyclesBetween(s.plan, start, end)) {
      add(c);
    }
  }
  return out;
}
