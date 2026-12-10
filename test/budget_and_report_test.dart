import 'package:altra/data/services/budget_calculator.dart';
import 'package:altra/data/services/report_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('budget levels at 80% and over 100%', () {
    final now = DateTime(2026, 12, 11);
    final statuses = BudgetCalculator.statuses(
      budgets: const [
        BudgetInput(id: 1, categoryId: null, limitCents: 100000),
        BudgetInput(id: 2, categoryId: 5, limitCents: 10000),
        BudgetInput(id: 3, categoryId: 6, limitCents: 10000),
      ],
      expenses: [
        BudgetExpense(DateTime(2026, 12, 2), 5, 8000), // 80% food
        BudgetExpense(DateTime(2026, 12, 3), 6, 10001), // over transport
        BudgetExpense(DateTime(2026, 11, 30), 6, 50000), // last month: ignored
      ],
      now: now,
    );
    final total = statuses.firstWhere((s) => s.isTotal);
    expect(total.spentCents, 18001);
    expect(total.level, BudgetLevel.ok);
    expect(statuses.firstWhere((s) => s.budget.id == 2).level, BudgetLevel.warning);
    final over = statuses.firstWhere((s) => s.budget.id == 3);
    expect(over.level, BudgetLevel.exceeded);
    expect(over.remainingCents, -1);
  });

  test('period report totals, categories and comparison', () {
    final txs = [
      ReportTx(DateTime(2026, 12, 1, 8), false, 1, 1000),
      ReportTx(DateTime(2026, 12, 1, 18), false, 2, 2500),
      ReportTx(DateTime(2026, 12, 10), true, 9, 50000),
      ReportTx(DateTime(2026, 12, 31, 23, 59), false, 1, 500),
      ReportTx(DateTime(2027, 1, 1), false, 1, 99999), // next month
      ReportTx(DateTime(2026, 11, 15), false, 1, 4000), // previous month
    ];
    final r = ReportCalculator.period(
      txs: txs,
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 1, 1),
      previousStart: DateTime(2026, 11, 1),
    );
    expect(r.expenseCents, 4000);
    expect(r.incomeCents, 50000);
    expect(r.netCents, 46000);
    expect(r.previousExpenseCents, 4000);
    expect(r.days, 31);
    expect(r.dailyExpense.first, 3500);
    expect(r.dailyExpense.last, 500);
    expect(r.byCategory.first.categoryId, 2);
    expect(r.byCategory.first.cents, 2500);
    expect(r.transactionCount, 4);

    final months = ReportCalculator.monthly(txs, DateTime(2027, 1, 1), 3);
    expect(months.map((m) => m.month.month), [11, 12, 1]);
    expect(months[1].expenseCents, 4000);
    expect(months[1].incomeCents, 50000);
    expect(months[2].expenseCents, 99999);
  });
}
