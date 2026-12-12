import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../constants/default_categories.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
    tables: [
      Categories,
      TxEntries,
      AllowanceReceipts,
      Budgets,
      Settings,
      Subscriptions,
      SubscriptionPayments,
    ])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'altra'));

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDefaultCategories();
        },
        onUpgrade: (m, from, to) async {
          // Additive only: existing records and settings are kept as they are.
          if (from < 2) await m.addColumn(txEntries, txEntries.entryKey);
          if (from < 3) {
            await m.createTable(subscriptions);
            await m.createTable(subscriptionPayments);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // Quick add writes from a second process; wait briefly for its lock.
          await customStatement('PRAGMA busy_timeout = 5000');
          // Index for date-range queries in history and reports.
          await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_tx_occurred ON transactions (occurred_at)');
          // One row per quick-entry submission (NULL keys are not compared).
          await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_tx_entry_key ON transactions (entry_key)');
        },
      );

  Future<void> seedDefaultCategories() async {
    await batch((b) {
      b.insertAll(
        categories,
        [
          for (final c in defaultCategories)
            CategoriesCompanion.insert(
              name: c.name,
              type: c.type,
              iconKey: Value(c.iconKey),
              isDefault: const Value(true),
              studentOnly: Value(c.studentOnly),
              sortOrder: Value(c.sortOrder),
            ),
        ],
      );
    });
  }
}
