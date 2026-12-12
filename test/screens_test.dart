import 'package:altra/app/theme/app_theme.dart';
import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/providers.dart';
import 'package:altra/data/repositories/transaction_repository.dart';
import 'package:altra/features/calendar/calendar_screen.dart';
import 'package:altra/features/dashboard/dashboard_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  expect(finder, findsWidgets);
}

void main() {
  late AppDatabase db;

  Future<void> cleanup(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  }

  /// Opens [screen] with an expense of ₱125.50 and income of ₱500 today.
  Future<void> pump(WidgetTester tester, Widget screen) async {
    db = AppDatabase(NativeDatabase.memory());
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      Future<int> cat(String name) async =>
          (await (db.select(db.categories)..where((c) => c.name.equals(name))).getSingle()).id;
      final repo = TransactionRepository(db);
      final now = DateTime.now();
      await repo.add(TransactionInput(
          amountCents: 12550, type: TxType.expense, categoryId: await cat('Food'), occurredAt: now));
      await repo.add(TransactionInput(
          amountCents: 50000, type: TxType.income, categoryId: await cat('Salary'), occurredAt: now));
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider
            .overrideWithValue(const AppSettings(onboarded: true, openingBalanceCents: 10000)),
      ],
      child: MaterialApp(theme: AppTheme.dark(), home: screen),
    ));
  }

  testWidgets('Home shows the balance, this month and recent entries only', (tester) async {
    await pump(tester, const DashboardScreen());
    await waitFor(tester, find.text('Available balance'));
    expect(find.text('₱474.50'), findsOneWidget); // 100 + 500 - 125.50
    expect(find.text('₱125.50'), findsOneWidget); // spent this month
    expect(find.text('Add transaction'), findsOneWidget);
    expect(find.text('Recent transactions'), findsOneWidget);
    // Detailed figures live elsewhere now.
    expect(find.text('Total income'), findsNothing);
    expect(find.text('Last 7 days'), findsNothing);
    await cleanup(tester);
  });

  testWidgets('Calendar shows the selected day and updates after a delete', (tester) async {
    await pump(tester, const CalendarScreen());
    await waitFor(tester, find.text('-₱125.50'));
    expect(find.text('+₱500.00'), findsWidgets); // month and day income
    expect(find.text('-₱125.50'), findsNWidgets(3)); // month, day, and the entry
    expect(find.text('+₱374.50'), findsWidgets); // net

    // Delete the first entry in the day's list: the income (same time as
    // the expense, added later, so listed first).
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();
    // Month and day totals update straight away.
    await waitFor(tester, find.text('+₱0.00'));
    expect(find.text('+₱0.00'), findsNWidgets(2));
    expect(find.text('+₱500.00'), findsNothing);
    expect(find.text('-₱125.50'), findsNWidgets(5)); // expenses, net (x2), entry
    final rows = await tester.runAsync(() => db.select(db.txEntries).get());
    expect(rows, hasLength(1));
    expect(rows!.single.type, 'expense');
    await tester.pumpAndSettle();
    await cleanup(tester);
  });
}
