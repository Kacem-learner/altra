import 'dart:convert';
import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/providers.dart';
import 'package:altra/data/repositories/allowance_repository.dart';
import 'package:altra/data/repositories/budget_repository.dart';
import 'package:altra/data/repositories/category_repository.dart';
import 'package:altra/data/repositories/settings_repository.dart';
import 'package:altra/data/repositories/transaction_repository.dart';
import 'package:altra/data/services/allowance_calculator.dart';
import 'package:altra/data/services/data_transfer_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late TransactionRepository txRepo;
  late CategoryRepository catRepo;
  late AllowanceRepository allowRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    txRepo = TransactionRepository(db);
    catRepo = CategoryRepository(db);
    allowRepo = AllowanceRepository(db);
  });
  tearDown(() => db.close());

  Future<int> catId(String name, String type) async =>
      (await (db.select(db.categories)
                ..where((c) => c.name.equals(name) & c.type.equals(type)))
              .getSingle())
          .id;

  test('default categories are seeded, including student ones', () async {
    final cats = await db.select(db.categories).get();
    expect(cats.where((c) => c.type == 'expense').length, 13);
    expect(cats.where((c) => c.type == 'income').length, 6);
    expect(cats.where((c) => c.studentOnly).length, 4);
  });

  test('add, edit, delete keep the unified balance exact', () async {
    final food = await catId('Food', 'expense');
    final salary = await catId('Salary', 'income');
    final a = await txRepo.add(TransactionInput(
        amountCents: 10010, type: TxType.expense, categoryId: food, occurredAt: DateTime.now(),
        paymentMethod: 'GCash'));
    await txRepo.add(TransactionInput(
        amountCents: 50000, type: TxType.income, categoryId: salary, occurredAt: DateTime.now()));
    var b = computeBalance(await txRepo.watchAll().first, 2000, DateTime.now());
    expect(b.balanceCents, 2000 + 50000 - 10010);
    expect(b.todayExpenseCents, 10010);

    await txRepo.update(a, TransactionInput(
        amountCents: 20020, type: TxType.expense, categoryId: food, occurredAt: DateTime.now()));
    b = computeBalance(await txRepo.watchAll().first, 2000, DateTime.now());
    expect(b.balanceCents, 2000 + 50000 - 20020);

    await txRepo.delete(a);
    b = computeBalance(await txRepo.watchAll().first, 2000, DateTime.now());
    expect(b.balanceCents, 52000);
  });

  test('rejects mismatched category type and zero amount', () async {
    final food = await catId('Food', 'expense');
    expect(
        () => txRepo.add(TransactionInput(
            amountCents: 100, type: TxType.income, categoryId: food, occurredAt: DateTime.now())),
        throwsStateError);
    expect(
        () => txRepo.add(TransactionInput(
            amountCents: 0, type: TxType.expense, categoryId: food, occurredAt: DateTime.now())),
        throwsArgumentError);
  });

  test('allowance can be recorded once per period; deleting the entry removes it', () async {
    final allowanceCat = await catRepo.allowanceCategoryId();
    final period = AllowancePeriod(DateTime(2026, 12, 7), DateTime(2026, 12, 14));
    final txId = await allowRepo.recordReceived(
        period: period, amountCents: 70000, allowanceCategoryId: allowanceCat);
    await expectLater(
        allowRepo.recordReceived(period: period, amountCents: 70000, allowanceCategoryId: allowanceCat),
        throwsA(isA<DuplicateAllowanceException>()));
    expect((await db.select(db.txEntries).get()).length, 1);

    // Editing the linked transaction updates the receipt amount.
    await txRepo.update(txId, TransactionInput(
        amountCents: 65000, type: TxType.income, categoryId: allowanceCat,
        occurredAt: DateTime(2026, 12, 7)));
    expect((await allowRepo.watchReceipts().first).single.amountCents, 65000);
    // Cannot turn it into an expense.
    final food = await catId('Food', 'expense');
    expect(
        () => txRepo.update(txId, TransactionInput(
            amountCents: 65000, type: TxType.expense, categoryId: food,
            occurredAt: DateTime(2026, 12, 7))),
        throwsStateError);

    await txRepo.delete(txId);
    expect(await allowRepo.watchReceipts().first, isEmpty);
    // Can be recorded again after deletion.
    await allowRepo.recordReceived(period: period, amountCents: 70000, allowanceCategoryId: allowanceCat);
    expect((await allowRepo.watchReceipts().first).length, 1);
  });

  test('deleting a used custom category archives it and keeps records', () async {
    final id = await catRepo.add('Coffee', TxType.expense, 'coffee');
    await expectLater(catRepo.add('coffee', TxType.expense, 'coffee'), throwsStateError);
    await txRepo.add(TransactionInput(
        amountCents: 15000, type: TxType.expense, categoryId: id, occurredAt: DateTime.now()));
    await BudgetRepository(db).upsert(id, 100000);
    final cat = await (db.select(db.categories)..where((c) => c.id.equals(id))).getSingle();
    await catRepo.update(cat, 'Cafe', 'coffee');
    final renamed = await (db.select(db.categories)..where((c) => c.id.equals(id))).getSingle();
    expect(renamed.name, 'Cafe');
    await catRepo.delete(renamed);
    final after = await (db.select(db.categories)..where((c) => c.id.equals(id))).getSingle();
    expect(after.archived, isTrue);
    expect((await db.select(db.txEntries).get()).single.categoryId, id);
    expect(await db.select(db.budgets).get(), isEmpty);

    final unused = await catRepo.add('Temp', TxType.income, 'other');
    final unusedRow = await (db.select(db.categories)..where((c) => c.id.equals(unused))).getSingle();
    await catRepo.delete(unusedRow);
    expect(await (db.select(db.categories)..where((c) => c.id.equals(unused))).get(), isEmpty);

    final food = await (db.select(db.categories)..where((c) => c.name.equals('Food'))).getSingle();
    expect(() => catRepo.delete(food), throwsStateError);
  });

  test('budget upsert never duplicates', () async {
    final repo = BudgetRepository(db);
    await repo.upsert(null, 1000);
    await repo.upsert(null, 2000);
    final rows = await db.select(db.budgets).get();
    expect(rows.length, 1);
    expect(rows.single.limitCents, 2000);
  });

  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('settings persist and backup round-trips all data', () async {
    final settingsRepo = SettingsRepository(db);
    final s = const AppSettings(
            onboarded: true, mode: AppMode.student, displayName: 'Ana', openingBalanceCents: 1234)
        .copyWith(lockEnabled: true, pinHash: 'h', pinSalt: 's');
    await settingsRepo.save(s);
    final loaded = await settingsRepo.load();
    expect(loaded.displayName, 'Ana');
    expect(loaded.mode, AppMode.student);
    expect(loaded.openingBalanceCents, 1234);

    final food = await catId('Food', 'expense');
    await txRepo.add(TransactionInput(
        amountCents: 999, type: TxType.expense, categoryId: food,
        occurredAt: DateTime(2026, 12, 1, 10), description: 'Lunch, "special"'));
    final allowanceCat = await catRepo.allowanceCategoryId();
    await allowRepo.recordReceived(
        period: AllowancePeriod(DateTime(2026, 12, 7), DateTime(2026, 12, 14)),
        amountCents: 70000, allowanceCategoryId: allowanceCat);

    final transfer = DataTransferService(db);
    final csvText = await transfer.buildCsv('PHP');
    expect(csvText, contains('"Lunch, ""special"""'));
    expect(csvText, contains('-9.99'));

    final backup = await transfer.buildBackup(loaded);
    expect((backup['settings'] as Map).containsKey('pinHash'), isFalse);

    // Wipe and restore into a fresh database.
    final db2 = AppDatabase(NativeDatabase.memory());
    addTearDown(db2.close);
    final t2 = DataTransferService(db2);
    final parsed = t2.parseBackup(json.encode(backup));
    final restored = await t2.restore(parsed, const AppSettings(onboarded: true));
    expect(restored.displayName, 'Ana');
    expect(restored.mode, AppMode.student);
    final txs = await db2.select(db2.txEntries).get();
    expect(txs.length, 2);
    expect((await db2.select(db2.allowanceReceipts).get()).length, 1);
    expect(() => t2.parseBackup('{"format":"nope"}'), throwsA(isA<BackupFormatException>()));
  });
}
