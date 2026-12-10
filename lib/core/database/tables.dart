// Drift's check() constraints reference the column getter itself by design.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

/// Income and expense categories. Categories are never hard-deleted while
/// transactions reference them: deleting a custom category archives it, so
/// existing records keep their category name.
@DataClassName('CategoryRecord')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();

  /// 'income' or 'expense'
  TextColumn get type => text()();
  TextColumn get iconKey => text().withDefault(const Constant('other'))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  /// Shown only in Student Mode (e.g. School supplies).
  BoolColumn get studentOnly => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(100))();
}

/// Manually recorded income and expenses. Amounts are integer centavos.
@DataClassName('TxRecord')
class TxEntries extends Table {
  @override
  String get tableName => 'transactions';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get amountCents =>
      integer().check(amountCents.isBiggerThanValue(0))();

  /// 'income' or 'expense'
  TextColumn get type => text()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  TextColumn get description => text().nullable()();

  /// Label only (Cash, GCash, Maya, Bank...). Never a separate balance.
  TextColumn get paymentMethod => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// One row per allowance period that has been received. The amount lives on
/// the linked income transaction, so editing that transaction keeps the
/// allowance figures in sync, and deleting it removes this record.
@DataClassName('AllowanceReceiptRecord')
class AllowanceReceipts extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get periodStart => dateTime().unique()();
  DateTimeColumn get periodEnd => dateTime()();
  IntColumn get transactionId => integer()
      .unique()
      .references(TxEntries, #id, onDelete: KeyAction.cascade)();
}

/// Monthly spending limits. A null categoryId is the overall budget.
@DataClassName('BudgetRecord')
class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.cascade)();
  IntColumn get limitCents =>
      integer().check(limitCents.isBiggerThanValue(0))();
}

/// Simple key/value store for preferences and profile.
@DataClassName('SettingRecord')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
