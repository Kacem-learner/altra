import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/providers.dart';
import 'package:altra/features/quick_add/amount_entry.dart';
import 'package:altra/features/quick_add/quick_add_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String typed(List<String> keys) => keys.fold('', AmountEntry.press);

/// Lets real async work (the database) run between frames until [finder]
/// matches. pumpAndSettle never finishes while a spinner animates.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  expect(finder, findsWidgets);
}

void main() {
  group('AmountEntry', () {
    test('builds amounts from digits and a decimal point', () {
      expect(typed(['1', '2', '5', '0', '.', '5']), '1250.5');
      expect(typed(['.', '7', '5']), '0.75');
      expect(typed(['0', '0', '8']), '8');
    });

    test('ignores keys that would make the amount invalid', () {
      expect(typed(['1', '.', '2', '5', '9']), '1.25'); // max two decimals
      expect(typed(['1', '.', '.', '5']), '1.5'); // one decimal point
      expect(typed(List.filled(12, '9')), '999999999'); // max nine whole digits
    });

    test('backspace removes the last character', () {
      expect(typed(['4', '2', AmountEntry.backspace]), '4');
      expect(typed([AmountEntry.backspace]), '');
    });

    test('displays with thousands separators', () {
      expect(AmountEntry.display(''), '0');
      expect(AmountEntry.display('1250.5'), '1,250.5');
      expect(AmountEntry.display('1000000.'), '1,000,000.');
    });
  });

  group('QuickAddScreen', () {
    late AppDatabase db;

    /// Unmounts the app, lets drift's stream-cleanup timer fire, then closes
    /// the database on the real clock. Without this the test hangs.
    Future<void> cleanup(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    }

    Future<void> pump(WidgetTester tester, AppSettings settings, {VoidCallback? onClose}) async {
      db = AppDatabase(NativeDatabase.memory());
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(settings),
        ],
        child: QuickAddApp(onClose: onClose ?? () {}),
      ));
      await waitFor(tester, settings.onboarded ? find.text('Food') : find.text('Close'));
    }

    testWidgets('saves an expense and shows no balance', (tester) async {
      var closed = false;
      await pump(tester, const AppSettings(onboarded: true), onClose: () => closed = true);

      expect(find.textContaining('balance'), findsOneWidget); // only the footer note
      expect(find.text('School supplies'), findsNothing); // Personal Mode hides it

      await tester.tap(find.text('Save expense'));
      await tester.pump();
      expect(find.text('Enter an amount'), findsOneWidget);

      for (final k in ['5', '0']) {
        await tester.tap(find.text(k).last);
      }
      await tester.tap(find.text('Save expense'));
      await tester.pump();
      expect(find.text('Choose a category'), findsOneWidget);

      await tester.tap(find.text('Food'));
      await tester.pump();
      await tester.tap(find.text('Save expense'));
      await waitFor(tester, find.text('₱50.00 expense saved to Food'));

      final rows = await tester.runAsync(() => db.select(db.txEntries).get());
      expect(rows, hasLength(1));
      expect(rows!.single.amountCents, 5000);
      expect(rows.single.type, 'expense');
      expect(find.text('₱50.00 expense saved to Food'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(closed, isTrue);
      await cleanup(tester);
    });

    testWidgets('offers student categories in Student Mode', (tester) async {
      await pump(tester, const AppSettings(onboarded: true, mode: AppMode.student));
      await tester.dragUntilVisible(
          find.text('More'), find.byType(ListView), const Offset(-300, 0));
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('School supplies'), findsOneWidget);
      await cleanup(tester);
    });

    testWidgets('asks to finish setup before onboarding', (tester) async {
      await pump(tester, const AppSettings());
      expect(find.text('Open ALTRA and finish setting it up first.'), findsOneWidget);
      expect(find.text('Save expense'), findsNothing);
      await cleanup(tester);
    });
  });
}
