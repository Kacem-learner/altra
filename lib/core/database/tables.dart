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

  /// Set by quick-entry methods (in-app pad, widget, lock-screen quick add).
  /// A save retried with the same key is ignored, so an interrupted or
  /// repeated submission never creates a duplicate. Unique when not null
  /// (index created in AppDatabase.beforeOpen).
  TextColumn get entryKey => text().nullable()();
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

/// Recurring monthly payments (Netflix, gym...). This is only the schedule:
/// nothing here counts as spending until a payment is recorded, which
/// creates an ordinary expense transaction (see [SubscriptionPayments]).
@DataClassName('SubscriptionRecord')
class Subscriptions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  IntColumn get amountCents =>
      integer().check(amountCents.isBiggerThanValue(0))();

  /// An expense category.
  IntColumn get categoryId => integer().references(Categories, #id)();

  /// The first due date (date only). Later due dates fall on the same day of
  /// each month, moved to the month's last day when the month is shorter.
  DateTimeColumn get startDate => dateTime()();
  TextColumn get description => text().nullable()();

  /// Label only, like on transactions.
  TextColumn get paymentMethod => text().nullable()();

  /// Set while the subscription is cancelled; cleared when reactivated.
  DateTimeColumn get cancelledAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// One row per billing cycle that has been paid, linked to the expense
/// transaction it created. Deleting that transaction removes this row (the
/// cycle shows as unpaid again); the transaction itself is the only record
/// of the money spent.
@DataClassName('SubscriptionPaymentRecord')
class SubscriptionPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subscriptionId => integer()
      .references(Subscriptions, #id, onDelete: KeyAction.cascade)();

  /// Billing cycle, 'YYYY-MM' of its due date.
  TextColumn get cycle => text().withLength(min: 7, max: 7)();

  /// The due date of that cycle when it was paid (kept if the schedule
  /// changes later).
  DateTimeColumn get dueDate => dateTime()();
  IntColumn get transactionId => integer()
      .unique()
      .references(TxEntries, #id, onDelete: KeyAction.cascade)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {subscriptionId, cycle},
      ];
}

/// Simple key/value store for preferences and profile.
@DataClassName('SettingRecord')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
