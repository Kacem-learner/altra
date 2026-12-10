import '../../core/utils/dates.dart';
import '../models/allowance_config.dart';

class AllowancePeriod {
  const AllowancePeriod(this.start, this.end);
  final DateTime start;

  /// Exclusive end (the next allowance date).
  final DateTime end;

  bool contains(DateTime t) => Dates.inRange(t, start, end);
  int get lengthInDays => Dates.daysBetween(start, end);

  @override
  bool operator ==(Object other) =>
      other is AllowancePeriod && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

/// A recorded allowance: the period it belongs to and its amount (taken
/// from the linked income transaction).
class ReceiptInput {
  const ReceiptInput({
    required this.receiptId,
    required this.transactionId,
    required this.periodStart,
    required this.amountCents,
  });
  final int receiptId;
  final int transactionId;
  final DateTime periodStart;
  final int amountCents;
}

class ExpenseInput {
  const ExpenseInput(this.occurredAt, this.amountCents);
  final DateTime occurredAt;
  final int amountCents;
}

class AllowancePeriodSummary {
  const AllowancePeriodSummary({
    required this.period,
    required this.receivedCents,
    required this.carryInCents,
    required this.spentCents,
    required this.recorded,
    this.receiptTransactionId,
  });
  final AllowancePeriod period;
  final int receivedCents;
  final int carryInCents;
  final int spentCents;
  final bool recorded;
  final int? receiptTransactionId;

  int get availableCents => receivedCents + carryInCents;
  int get remainingCents => availableCents - spentCents;

  /// 0..1+ share of the available allowance already spent.
  double get progress =>
      availableCents <= 0 ? (spentCents > 0 ? 2 : 0) : spentCents / availableCents;
}

class AllowanceSummary {
  const AllowanceSummary({
    required this.current,
    required this.daysLeft,
    required this.dailyLimitCents,
    required this.totalReceivedCents,
    required this.history,
  });

  /// The period containing today, or null before the start date.
  final AllowancePeriodSummary? current;

  /// Days left in the current period including today (>= 1).
  final int daysLeft;

  /// Suggested spending per remaining day (never negative).
  final int dailyLimitCents;
  final int totalReceivedCents;

  /// Newest first, includes the current period.
  final List<AllowancePeriodSummary> history;
}

class AllowanceCalculator {
  AllowanceCalculator._();

  /// Start of the period containing [day], or null if before start date.
  static AllowancePeriod? periodFor(AllowanceConfig c, DateTime day) {
    final d = Dates.dateOnly(day);
    if (d.isBefore(c.startDate)) return null;
    if (d.isBefore(c.nextDate)) return AllowancePeriod(c.startDate, c.nextDate);
    // Estimate k then correct, so monthly/daily schedules stay O(1)-ish.
    var k = _estimateIndex(c, d);
    while (AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k).isAfter(d)) {
      k--;
    }
    while (!AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k + 1).isAfter(d)) {
      k++;
    }
    return AllowancePeriod(
      AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k),
      AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k + 1),
    );
  }

  static int _estimateIndex(AllowanceConfig c, DateTime d) {
    final days = Dates.daysBetween(c.nextDate, d);
    switch (c.schedule) {
      case AllowanceSchedule.daily:
        return days;
      case AllowanceSchedule.weekly:
        return days ~/ 7;
      case AllowanceSchedule.biweekly:
        return days ~/ 14;
      case AllowanceSchedule.monthly:
        return (d.year - c.nextDate.year) * 12 + d.month - c.nextDate.month;
    }
  }

  /// All periods from the start date through the one containing [today].
  static List<AllowancePeriod> periodsUntil(AllowanceConfig c, DateTime today) {
    final current = periodFor(c, today);
    if (current == null) return const [];
    final result = <AllowancePeriod>[AllowancePeriod(c.startDate, c.nextDate)];
    var k = 0;
    while (result.last.end.isBefore(current.end) ||
        result.last.end == current.start) {
      final s = AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k);
      final e = AllowanceConfig.boundaryAfter(c.nextDate, c.schedule, k + 1);
      result.add(AllowancePeriod(s, e));
      k++;
      if (result.length > 20000) break; // safety for absurd configs
    }
    return result;
  }

  static AllowanceSummary summarize({
    required AllowanceConfig config,
    required List<ReceiptInput> receipts,
    required List<ExpenseInput> expenses,
    required DateTime now,
  }) {
    final today = Dates.dateOnly(now);
    final periods = periodsUntil(config, today);
    final totalReceived = receipts.fold<int>(0, (s, r) => s + r.amountCents);

    if (periods.isEmpty) {
      return AllowanceSummary(
        current: null,
        daysLeft: 0,
        dailyLimitCents: 0,
        totalReceivedCents: totalReceived,
        history: const [],
      );
    }

    // Bucket expenses and receipts into periods (both sorted by date).
    final spent = List<int>.filled(periods.length, 0);
    final sortedExpenses = [...expenses]
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    var pi = 0;
    for (final e in sortedExpenses) {
      if (e.occurredAt.isBefore(periods.first.start)) continue;
      while (pi < periods.length && !e.occurredAt.isBefore(periods[pi].end)) {
        pi++;
      }
      if (pi >= periods.length) break;
      spent[pi] += e.amountCents;
    }

    final received = List<int>.filled(periods.length, 0);
    final receiptTx = List<int?>.filled(periods.length, null);
    final recorded = List<bool>.filled(periods.length, false);
    for (final r in receipts) {
      final idx = _indexOf(periods, r.periodStart);
      if (idx == null) continue;
      received[idx] += r.amountCents;
      recorded[idx] = true;
      receiptTx[idx] ??= r.transactionId;
    }

    final summaries = <AllowancePeriodSummary>[];
    var carry = 0;
    for (var i = 0; i < periods.length; i++) {
      final s = AllowancePeriodSummary(
        period: periods[i],
        receivedCents: received[i],
        carryInCents: config.carryover ? carry : 0,
        spentCents: spent[i],
        recorded: recorded[i],
        receiptTransactionId: receiptTx[i],
      );
      summaries.add(s);
      carry = config.carryover && s.remainingCents > 0 ? s.remainingCents : 0;
    }

    final current = summaries.last;
    final daysLeft = Dates.daysBetween(today, current.period.end).clamp(1, 100000);
    final remaining = current.remainingCents;
    final daily = remaining > 0 ? remaining ~/ daysLeft : 0;

    return AllowanceSummary(
      current: current,
      daysLeft: daysLeft,
      dailyLimitCents: daily,
      totalReceivedCents: totalReceived,
      history: summaries.reversed.toList(),
    );
  }

  static int? _indexOf(List<AllowancePeriod> periods, DateTime t) {
    // Binary search for the period containing t.
    var lo = 0, hi = periods.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final p = periods[mid];
      if (t.isBefore(p.start)) {
        hi = mid - 1;
      } else if (!t.isBefore(p.end)) {
        lo = mid + 1;
      } else {
        return mid;
      }
    }
    return null;
  }
}
