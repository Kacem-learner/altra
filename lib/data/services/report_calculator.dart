import '../../core/utils/dates.dart';

class ReportTx {
  const ReportTx(this.occurredAt, this.isIncome, this.categoryId, this.amountCents);
  final DateTime occurredAt;
  final bool isIncome;
  final int categoryId;
  final int amountCents;
}

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.cents);
  final int categoryId;
  final int cents;
}

class PeriodReport {
  const PeriodReport({
    required this.start,
    required this.end,
    required this.incomeCents,
    required this.expenseCents,
    required this.previousExpenseCents,
    required this.byCategory,
    required this.dailyExpense,
    required this.transactionCount,
  });
  final DateTime start;
  final DateTime end;
  final int incomeCents;
  final int expenseCents;
  final int previousExpenseCents;

  /// Sorted largest first.
  final List<CategoryTotal> byCategory;

  /// One entry per day of the period.
  final List<int> dailyExpense;
  final int transactionCount;

  int get netCents => incomeCents - expenseCents;
  int get days => dailyExpense.length;
  int get averageDailyExpenseCents => days == 0 ? 0 : expenseCents ~/ days;
}

class MonthBar {
  const MonthBar(this.month, this.incomeCents, this.expenseCents);
  final DateTime month;
  final int incomeCents;
  final int expenseCents;
}

class ReportCalculator {
  ReportCalculator._();

  static PeriodReport period({
    required List<ReportTx> txs,
    required DateTime start,
    required DateTime end,
    required DateTime previousStart,
  }) {
    var income = 0, expense = 0, prevExpense = 0, count = 0;
    final cats = <int, int>{};
    final days = Dates.daysBetween(start, end);
    final daily = List<int>.filled(days, 0);
    for (final t in txs) {
      if (!t.isIncome && Dates.inRange(t.occurredAt, previousStart, start)) {
        prevExpense += t.amountCents;
      }
      if (!Dates.inRange(t.occurredAt, start, end)) continue;
      count++;
      if (t.isIncome) {
        income += t.amountCents;
      } else {
        expense += t.amountCents;
        cats[t.categoryId] = (cats[t.categoryId] ?? 0) + t.amountCents;
        final i = Dates.daysBetween(start, t.occurredAt);
        if (i >= 0 && i < days) daily[i] += t.amountCents;
      }
    }
    final byCategory = cats.entries.map((e) => CategoryTotal(e.key, e.value)).toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));
    return PeriodReport(
      start: start,
      end: end,
      incomeCents: income,
      expenseCents: expense,
      previousExpenseCents: prevExpense,
      byCategory: byCategory,
      dailyExpense: daily,
      transactionCount: count,
    );
  }

  /// Income vs expense for the [count] months ending with [lastMonth].
  static List<MonthBar> monthly(List<ReportTx> txs, DateTime lastMonth, int count) {
    final first = DateTime(lastMonth.year, lastMonth.month - count + 1, 1);
    final income = List<int>.filled(count, 0);
    final expense = List<int>.filled(count, 0);
    for (final t in txs) {
      final idx = (t.occurredAt.year - first.year) * 12 + t.occurredAt.month - first.month;
      if (idx < 0 || idx >= count) continue;
      if (t.isIncome) {
        income[idx] += t.amountCents;
      } else {
        expense[idx] += t.amountCents;
      }
    }
    return [
      for (var i = 0; i < count; i++)
        MonthBar(DateTime(first.year, first.month + i, 1), income[i], expense[i]),
    ];
  }
}
