import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../constants/default_categories.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
    tables: [Categories, TxEntries, AllowanceReceipts, Budgets, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'altra'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDefaultCategories();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // Index for date-range queries in history and reports.
          await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_tx_occurred ON transactions (occurred_at)');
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
