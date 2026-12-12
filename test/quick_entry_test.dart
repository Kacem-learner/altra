import 'dart:io';

import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/repositories/category_repository.dart';
import 'package:altra/data/repositories/settings_repository.dart';
import 'package:altra/data/repositories/transaction_repository.dart';
import 'package:altra/data/services/transaction_entry_service.dart';
import 'package:altra/features/calendar/calendar_math.dart';
import 'package:altra/main.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

TxRecord tx(int id, String type, int cents, DateTime at, {int category = 1}) => TxRecord(
      id: id,
      amountCents: cents,
      type: type,
      categoryId: category,
      occurredAt: at,
      createdAt: at,
      updatedAt: at,
    );

CategoryRecord cat(int id, String name) => CategoryRecord(
      id: id,
      name: name,
      type: 'expense',
      iconKey: 'other',
      isDefault: true,
      studentOnly: false,
      archived: false,
      sortOrder: id,
    );

void main() {
  group('duplicate protection', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('the same entry key is stored once', () async {
      final repo = TransactionRepository(db);
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Food')))
              .getSingle())
          .id;
      final input = TransactionInput(
          amountCents: 5000, type: TxType.expense, categoryId: food, occurredAt: DateTime.now());
      final first = await repo.addOnce(input, entryKey: 'abc');
      final again = await repo.addOnce(input, entryKey: 'abc');
      final other = await repo.addOnce(input, entryKey: 'def');
      expect(first.duplicate, isFalse);
      expect(again.duplicate, isTrue);
      expect(again.id, first.id);
      expect(other.duplicate, isFalse);
      // Entries without a key are never treated as duplicates.
      await repo.add(input);
      await repo.add(input);
      expect(await db.select(db.txEntries).get(), hasLength(4));
    });

    test('the unique index rejects a second row with the same key', () async {
      final row = await db.select(db.categories).get();
      final now = DateTime.now();
      TxEntriesCompanion entry() => TxEntriesCompanion.insert(
          amountCents: 100,
          type: 'expense',
          categoryId: row.first.id,
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
          entryKey: const Value('k1'));
      await db.into(db.txEntries).insert(entry());
      expect(() => db.into(db.txEntries).insert(entry()), throwsA(isA<Exception>()));
    });
  });

  test('upgrading a version 1 database keeps its records', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE categories (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL, type TEXT NOT NULL, icon_key TEXT NOT NULL DEFAULT 'other',
          is_default INTEGER NOT NULL DEFAULT 0, student_only INTEGER NOT NULL DEFAULT 0,
          archived INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 100)''');
      raw.execute('''
        CREATE TABLE transactions (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          amount_cents INTEGER NOT NULL, type TEXT NOT NULL,
          category_id INTEGER NOT NULL REFERENCES categories (id),
          description TEXT NULL, payment_method TEXT NULL, occurred_at INTEGER NOT NULL,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
      raw.execute("INSERT INTO categories (name, type) VALUES ('Food', 'expense')");
      raw.execute('INSERT INTO transactions (amount_cents, type, category_id, description, '
          "occurred_at, created_at, updated_at) VALUES (12345, 'expense', 1, 'Lunch', 1, 1, 1)");
      raw.execute('PRAGMA user_version = 1');
    }));
    addTearDown(db.close);

    final rows = await db.select(db.txEntries).get();
    expect(rows, hasLength(1));
    expect(rows.single.amountCents, 12345);
    expect(rows.single.description, 'Lunch');
    expect(rows.single.entryKey, isNull);
    final saved = await TransactionRepository(db).addOnce(
        TransactionInput(
            amountCents: 100, type: TxType.expense, categoryId: 1, occurredAt: DateTime.now()),
        entryKey: 'new');
    expect(saved.duplicate, isFalse);
  });

  group('widget save (shared entry service)', () {
    late Directory dir;
    late File file;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('altra_widget_test');
      file = File('${dir.path}/altra.sqlite');
    });
    tearDown(() => dir.delete(recursive: true));

    AppDatabase open() => AppDatabase(NativeDatabase(file));

    Future<int> setUpApp({bool enabled = true}) async {
      final db = open();
      await SettingsRepository(db)
          .save(AppSettings(onboarded: true, quickEntryEnabled: enabled));
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Food')))
              .getSingle())
          .id;
      await db.close();
      return food;
    }

    Future<List<TxRecord>> rows() async {
      final db = open();
      final r = await db.select(db.txEntries).get();
      await db.close();
      return r;
    }

    test('saves once per entry key and returns the widget categories', () async {
      final food = await setUpApp();
      Map<String, Object?> request(String key) =>
          {'amount': '75.5', 'type': 'expense', 'categoryId': food, 'entryKey': key};

      final first = await saveFromWidget(() async => request('w1'), open);
      expect(first['ok'], isTrue);
      expect(first['message'], '₱75.50 expense saved to Food');
      final config = first['config'] as Map;
      expect(config['enabled'], isTrue);
      expect((config['categories'] as List).first, {'id': food, 'name': 'Food'});
      expect(config.containsKey('balance'), isFalse);

      // A retry of the same entry (e.g. after a timeout) adds nothing.
      final retry = await saveFromWidget(() async => request('w1'), open);
      expect(retry['ok'], isTrue);
      expect(retry['message'], startsWith('Already saved'));

      final saved = await rows();
      expect(saved, hasLength(1));
      expect(saved.single.amountCents, 7550);
      expect(saved.single.categoryId, food);
    });

    test('reports problems without saving', () async {
      final food = await setUpApp();
      final noCategory = await saveFromWidget(
          () async => {'amount': '10', 'type': 'expense', 'entryKey': 'a'}, open);
      expect(noCategory, {'ok': false, 'message': 'Choose a category'});
      final badAmount = await saveFromWidget(
          () async => {'amount': '0', 'type': 'expense', 'categoryId': food, 'entryKey': 'b'},
          open);
      expect(badAmount['ok'], isFalse);
      expect(await rows(), isEmpty);
    });

    test('respects the quick-entry switch', () async {
      final food = await setUpApp(enabled: false);
      final result = await saveFromWidget(
          () async => {'amount': '10', 'type': 'expense', 'categoryId': food, 'entryKey': 'a'},
          open);
      expect(result['message'], 'Quick entry is turned off in ALTRA settings.');
      expect(await rows(), isEmpty);
    });
  });

  group('quick category order', () {
    final cats = [cat(1, 'Food'), cat(2, 'Transportation'), cat(3, 'Bills'), cat(4, 'Health')];

    test('most used first, then list order', () {
      final order = orderQuickCategories(cats, pinned: const [], usage: {3: 5, 4: 2});
      expect(order.map((c) => c.name), ['Bills', 'Health', 'Food', 'Transportation']);
    });

    test('chosen categories first, in the chosen order', () {
      final order = orderQuickCategories(cats, pinned: const [4, 2, 99], usage: {3: 5});
      expect(order.map((c) => c.name), ['Health', 'Transportation', 'Bills', 'Food']);
    });

    test('usage only counts the last 90 days', () {
      final now = DateTime(2026, 12, 11);
      final usage = categoryUsage([
        tx(1, 'expense', 100, DateTime(2026, 12, 1), category: 1),
        tx(2, 'expense', 100, DateTime(2026, 8, 1), category: 2),
      ], now);
      expect(usage, {1: 1});
    });
  });

  group('category reorder', () {
    test('saves the new order', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = CategoryRepository(db);
      final expense = await (db.select(db.categories)
            ..where((c) => c.type.equals('expense'))
            ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
          .get();
      final ids = [for (final c in expense) c.id].reversed.toList();
      await repo.reorder(ids);
      final names = (await repo.watchAll().first)
          .where((c) => c.type == 'expense')
          .map((c) => c.name)
          .toList();
      expect(names.first, 'Other');
      expect(names.last, 'Food');
    });
  });

  group('calendar figures', () {
    final txs = [
      tx(1, 'income', 50000, DateTime(2026, 12, 1, 9)),
      tx(2, 'expense', 12550, DateTime(2026, 12, 1, 12), category: 2),
      tx(3, 'expense', 4500, DateTime(2026, 12, 1, 18)),
      tx(4, 'expense', 1000, DateTime(2026, 12, 31, 23, 59)),
      tx(5, 'expense', 9999, DateTime(2027, 1, 1, 0, 0)),
      tx(6, 'income', 777, DateTime(2026, 11, 30, 23, 59)),
    ];

    test('daily totals are exact and only for the month', () {
      final days = dailyTotals(txs, DateTime(2026, 12, 15), const TxFilter());
      expect(days.keys.toSet(), {1, 31});
      expect(days[1]!.incomeCents, 50000);
      expect(days[1]!.expenseCents, 17050);
      expect(days[1]!.netCents, 32950);
      expect(days[1]!.count, 3);
      expect(days[31]!.expenseCents, 1000);
    });

    test('monthly totals honour type and category filters', () {
      final start = DateTime(2026, 12), end = DateTime(2027, 1);
      final all = periodTotals(txs, start, end, const TxFilter());
      expect(all.incomeCents, 50000);
      expect(all.expenseCents, 18050);
      final expenses = periodTotals(txs, start, end, const TxFilter(type: TypeFilter.expense));
      expect(expenses.incomeCents, 0);
      expect(expenses.expenseCents, 18050);
      final transport = periodTotals(txs, start, end, const TxFilter(categoryId: 2));
      expect(transport.expenseCents, 12550);
      expect(transport.count, 1);
    });

    test('a day lists its transactions newest first', () {
      final list = transactionsOn(txs, DateTime(2026, 12, 1), const TxFilter());
      expect(list.map((t) => t.id), [3, 2, 1]);
      expect(transactionsOn(txs, DateTime(2026, 12, 2), const TxFilter()), isEmpty);
    });
  });
}
