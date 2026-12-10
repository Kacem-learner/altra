import 'package:altra/data/models/allowance_config.dart';
import 'package:altra/data/services/allowance_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final weekly = AllowanceConfig(
    amountCents: 70000, // 700.00 a week
    schedule: AllowanceSchedule.weekly,
    startDate: DateTime(2026, 12, 7), // Monday
    nextDate: DateTime(2026, 12, 14),
  );

  test('period lookup', () {
    expect(AllowanceCalculator.periodFor(weekly, DateTime(2026, 12, 6)), isNull);
    expect(AllowanceCalculator.periodFor(weekly, DateTime(2026, 12, 9)),
        AllowancePeriod(DateTime(2026, 12, 7), DateTime(2026, 12, 14)));
    expect(AllowanceCalculator.periodFor(weekly, DateTime(2026, 12, 14)),
        AllowancePeriod(DateTime(2026, 12, 14), DateTime(2026, 12, 21)));
    expect(AllowanceCalculator.periodFor(weekly, DateTime(2027, 1, 3, 23, 59)),
        AllowancePeriod(DateTime(2026, 12, 28), DateTime(2027, 1, 4)));
  });

  test('monthly periods clamp to month length without drifting', () {
    final monthly = AllowanceConfig(
      amountCents: 300000,
      schedule: AllowanceSchedule.monthly,
      startDate: DateTime(2026, 12, 31),
      nextDate: DateTime(2027, 1, 31),
    );
    expect(AllowanceCalculator.periodFor(monthly, DateTime(2027, 2, 15)),
        AllowancePeriod(DateTime(2027, 1, 31), DateTime(2027, 2, 28)));
    expect(AllowanceCalculator.periodFor(monthly, DateTime(2027, 3, 30)),
        AllowancePeriod(DateTime(2027, 2, 28), DateTime(2027, 3, 31)));
  });

  test('remaining, days left and daily limit', () {
    final s = AllowanceCalculator.summarize(
      config: weekly,
      receipts: [
        ReceiptInput(
            receiptId: 1, transactionId: 10, periodStart: DateTime(2026, 12, 7), amountCents: 70000),
      ],
      expenses: [
        ExpenseInput(DateTime(2026, 12, 7, 9), 12000),
        ExpenseInput(DateTime(2026, 12, 8, 12), 8050),
        ExpenseInput(DateTime(2026, 12, 6, 12), 99900), // before start: ignored
      ],
      now: DateTime(2026, 12, 10, 15), // Thursday
    );
    final cur = s.current!;
    expect(cur.receivedCents, 70000);
    expect(cur.spentCents, 20050);
    expect(cur.remainingCents, 49950);
    expect(s.daysLeft, 4); // Thu, Fri, Sat, Sun
    expect(s.dailyLimitCents, 12487); // floor(49950 / 4)
    expect(s.totalReceivedCents, 70000);
  });

  test('carryover adds unused allowance to the next period only when enabled', () {
    final receipts = [
      ReceiptInput(receiptId: 1, transactionId: 1, periodStart: DateTime(2026, 12, 7), amountCents: 70000),
      ReceiptInput(receiptId: 2, transactionId: 2, periodStart: DateTime(2026, 12, 14), amountCents: 70000),
    ];
    final expenses = [
      ExpenseInput(DateTime(2026, 12, 8), 50000), // 200 left in week 1
      ExpenseInput(DateTime(2026, 12, 15), 10000),
    ];
    final now = DateTime(2026, 12, 16);
    final without = AllowanceCalculator.summarize(
        config: weekly, receipts: receipts, expenses: expenses, now: now);
    expect(without.current!.carryInCents, 0);
    expect(without.current!.remainingCents, 60000);

    final withCarry = AllowanceCalculator.summarize(
        config: weekly.copyWith(carryover: true), receipts: receipts, expenses: expenses, now: now);
    expect(withCarry.current!.carryInCents, 20000);
    expect(withCarry.current!.remainingCents, 80000);
    expect(withCarry.history.length, 2);
  });

  test('overspending yields negative remaining and zero daily limit', () {
    final s = AllowanceCalculator.summarize(
      config: weekly,
      receipts: [
        ReceiptInput(receiptId: 1, transactionId: 1, periodStart: DateTime(2026, 12, 7), amountCents: 70000),
      ],
      expenses: [ExpenseInput(DateTime(2026, 12, 9), 80000)],
      now: DateTime(2026, 12, 9),
    );
    expect(s.current!.remainingCents, -10000);
    expect(s.dailyLimitCents, 0);
  });

  test('unrecorded period shows not recorded', () {
    final s = AllowanceCalculator.summarize(
        config: weekly, receipts: const [], expenses: const [], now: DateTime(2026, 12, 20));
    expect(s.current!.recorded, isFalse);
    expect(s.current!.receivedCents, 0);
    expect(s.history.length, 2);
  });

  test('daily schedule across a long span stays fast and correct', () {
    final daily = AllowanceConfig(
      amountCents: 15000,
      schedule: AllowanceSchedule.daily,
      startDate: DateTime(2024, 1, 1),
      nextDate: DateTime(2024, 1, 2),
    );
    final s = AllowanceCalculator.summarize(
        config: daily, receipts: const [], expenses: const [], now: DateTime(2026, 12, 11, 8));
    expect(s.current!.period, AllowancePeriod(DateTime(2026, 12, 11), DateTime(2026, 12, 12)));
    expect(s.daysLeft, 1);
  });
}
