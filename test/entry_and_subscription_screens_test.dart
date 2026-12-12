import 'package:altra/app/theme/app_theme.dart';
import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/providers.dart';
import 'package:altra/data/repositories/subscription_repository.dart';
import 'package:altra/features/calendar/calendar_screen.dart';
import 'package:altra/features/subscriptions/subscriptions_screen.dart';
import 'package:altra/features/transactions/transaction_form_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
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

  Future<int> cat(String name) async =>
      (await (db.select(db.categories)..where((c) => c.name.equals(name))).getSingle()).id;

  Future<void> pump(WidgetTester tester, Widget screen,
      {Future<void> Function()? seed}) async {
    db = AppDatabase(NativeDatabase.memory());
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    if (seed != null) await tester.runAsync(seed);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('HOME')),
          routes: [GoRoute(path: 'screen', builder: (_, _) => screen)],
        ),
        GoRoute(path: '/categories', builder: (_, _) => const Scaffold(body: Text('CATEGORIES'))),
        GoRoute(
            path: '/subscriptions/:id',
            builder: (_, s) => Scaffold(body: Text('SUB ${s.pathParameters['id']}'))),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true)),
      ],
      child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    ));
    router.push('/home/screen');
    await tester.pump();
  }

  double top(WidgetTester tester, Finder f) => tester.getTopLeft(f.first).dy;

  testWidgets('Add transaction: amount, category + manage, scrolling chips, description, details',
      (tester) async {
    await pump(tester, const TransactionFormScreen());
    await waitFor(tester, find.widgetWithText(ChoiceChip, 'Food'));

    final amount = find.widgetWithText(TextFormField, 'Amount');
    final category = find.text('Category');
    final manage = find.text('Manage categories');
    final chip = find.widgetWithText(ChoiceChip, 'Food');
    final description = find.widgetWithText(TextFormField, 'Description (optional)');
    final details = find.text('Details');
    final payment = find.text('Payment method label');
    expect(top(tester, amount), lessThan(top(tester, category)));
    expect((top(tester, category) - top(tester, manage)).abs(), lessThan(20)); // side by side
    expect(top(tester, category), lessThan(top(tester, chip)));
    expect(top(tester, chip), lessThan(top(tester, description)));
    expect(top(tester, description), lessThan(top(tester, details)));
    expect(top(tester, details), lessThan(top(tester, payment)));
    expect(find.text('Save expense'), findsOneWidget);

    // Categories are one horizontal row with More at the end.
    final rowFinder = find
        .byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal)
        .first;
    expect(tester.widget<ListView>(rowFinder).scrollDirection, Axis.horizontal);
    final rowScroll = find.descendant(of: rowFinder, matching: find.byType(Scrollable)).first;
    final more = find.widgetWithText(ActionChip, 'More');
    await tester.scrollUntilVisible(more, 200, scrollable: rowScroll);
    expect(more, findsOneWidget);
    await tester.drag(rowScroll, const Offset(3000, 0)); // back to the start
    await tester.pumpAndSettle();

    // Amount is required.
    await tester.tap(find.text('Save expense'));
    await tester.pump();
    expect(find.text('Choose a category'), findsOneWidget);

    // Decimal amount, clear, re-enter.
    await tester.enterText(amount, '99');
    await tester.pump();
    await tester.tap(find.byTooltip('Clear amount'));
    await tester.pump();
    expect(find.text('99'), findsNothing);
    await tester.enterText(amount, '45.75');
    await tester.tap(chip);
    await tester.pump();
    // Two quick taps save once.
    await tester.tap(find.text('Save expense'));
    await tester.tap(find.text('Save expense'), warnIfMissed: false);
    await waitFor(tester, find.text('HOME'));
    final rows = await tester.runAsync(() => db.select(db.txEntries).get());
    expect(rows, hasLength(1));
    expect(rows!.single.amountCents, 4575);
    expect(rows.single.categoryId, await tester.runAsync(() => cat('Food')));
    // (Shown on both scaffolds during the route transition.)
    expect(find.textContaining('₱45.75 expense saved to Food'), findsWidgets);
    await cleanup(tester);
  });

  testWidgets('Manage categories opens category management', (tester) async {
    await pump(tester, const TransactionFormScreen());
    await waitFor(tester, find.text('Manage categories'));
    await tester.tap(find.text('Manage categories'));
    await tester.pumpAndSettle();
    expect(find.text('CATEGORIES'), findsOneWidget);
    await cleanup(tester);
  });

  testWidgets('Subscriptions list a due payment and record it as an expense', (tester) async {
    final today = DateTime.now();
    final due = DateTime(today.year, today.month, today.day).add(const Duration(days: 2));
    await pump(tester, const SubscriptionsScreen(), seed: () async {
      final repo = SubscriptionRepository(db);
      await repo.add(SubscriptionInput(
          name: 'Netflix',
          amountCents: 54900,
          categoryId: await cat('Entertainment'),
          startDate: due));
      final gym = await repo.add(SubscriptionInput(
          name: 'Gym', amountCents: 150000, categoryId: await cat('Health'), startDate: due));
      await repo.setCancelled(gym, true);
    });
    await waitFor(tester, find.text('Netflix'));
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text(due.day == today.day + 1 ? 'Due tomorrow' : 'Due in 2 days'), findsOneWidget);

    await tester.tap(find.text('Mark as paid'));
    await tester.pumpAndSettle();
    expect(find.text('Record Netflix payment'), findsOneWidget);
    await tester.tap(find.text('Record payment'));
    await waitFor(tester, find.text('₱549.00 Netflix payment recorded as an expense'));
    // The next payment is now next month's.
    await waitFor(tester, find.text('Upcoming'));
    final rows = await tester.runAsync(() => db.select(db.txEntries).get());
    expect(rows, hasLength(1));
    expect(rows!.single.amountCents, 54900);
    expect(rows.single.description, 'Netflix');
    await cleanup(tester);
  });

  testWidgets('Calendar marks a subscription due date and lists it on that day',
      (tester) async {
    final today = DateTime.now();
    final d = DateTime(today.year, today.month, today.day);
    await pump(tester, CalendarScreen(focusDate: d), seed: () async {
      await SubscriptionRepository(db).add(SubscriptionInput(
          name: 'Spotify',
          amountCents: 19400,
          categoryId: await cat('Entertainment'),
          startDate: d));
    });
    await waitFor(tester, find.text('Subscriptions due'));
    expect(find.text('Spotify'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget);
    expect(
        find.byWidgetPredicate((w) =>
            w is Semantics && (w.properties.label ?? '').endsWith('subscription due')),
        findsOneWidget);
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SUB '), findsOneWidget);
    await cleanup(tester);
  });
}
