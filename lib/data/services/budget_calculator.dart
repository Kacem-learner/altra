import '../../core/utils/dates.dart';

enum BudgetLevel { ok, warning, exceeded }

class BudgetInput {
  const BudgetInput({required this.id, required this.categoryId, required this.limitCents});
  final int id;
  final int? categoryId;
  final int limitCents;
}

class BudgetExpense {
  const BudgetExpense(this.occurredAt, this.categoryId, this.amountCents);
  final DateTime occurredAt;
  final int categoryId;
  final int amountCents;
}

class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spentCents});
  final BudgetInput budget;
  final int spentCents;

  bool get isTotal => budget.categoryId == null;
  int get remainingCents => budget.limitCents - spentCents;
  double get ratio => spentCents / budget.limitCents;

  /// Warn from 80% of the limit; exceeded once spending is above the limit.
  BudgetLevel get level {
    if (spentCents > budget.limitCents) return BudgetLevel.exceeded;
    if (spentCents * 100 >= budget.limitCents * 80) return BudgetLevel.warning;
    return BudgetLevel.ok;
  }
}

/// Budgets are monthly and reset on the 1st of each month.
class BudgetCalculator {
  BudgetCalculator._();

  static List<BudgetStatus> statuses({
    required List<BudgetInput> budgets,
    required List<BudgetExpense> expenses,
    required DateTime now,
  }) {
    final start = Dates.startOfMonth(now);
    final end = Dates.startOfNextMonth(now);
    var total = 0;
    final byCategory = <int, int>{};
    for (final e in expenses) {
      if (!Dates.inRange(e.occurredAt, start, end)) continue;
      total += e.amountCents;
      byCategory[e.categoryId] = (byCategory[e.categoryId] ?? 0) + e.amountCents;
    }
    final result = [
      for (final b in budgets)
        BudgetStatus(
          budget: b,
          spentCents: b.categoryId == null ? total : (byCategory[b.categoryId] ?? 0),
        ),
    ];
    // Overall budget first, then most-used category budgets.
    result.sort((a, b) {
      if (a.isTotal != b.isTotal) return a.isTotal ? -1 : 1;
      return b.ratio.compareTo(a.ratio);
    });
    return result;
  }
}
