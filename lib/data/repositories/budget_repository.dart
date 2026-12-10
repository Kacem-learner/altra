import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';

class BudgetRepository {
  BudgetRepository(this._db);
  final AppDatabase _db;

  Stream<List<BudgetRecord>> watchAll() => _db.select(_db.budgets).watch();

  /// Creates or updates the budget for [categoryId] (null = overall).
  Future<void> upsert(int? categoryId, int limitCents) async {
    if (limitCents <= 0) throw ArgumentError('Limit must be greater than zero.');
    await _db.transaction(() async {
      final q = _db.select(_db.budgets)
        ..where((b) => categoryId == null
            ? b.categoryId.isNull()
            : b.categoryId.equals(categoryId));
      final existing = await q.get();
      if (existing.isEmpty) {
        await _db.into(_db.budgets).insert(BudgetsCompanion.insert(
            categoryId: Value(categoryId), limitCents: limitCents));
      } else {
        await (_db.update(_db.budgets)..where((b) => b.id.equals(existing.first.id)))
            .write(BudgetsCompanion(limitCents: Value(limitCents)));
        // Clean up any accidental duplicates.
        for (final extra in existing.skip(1)) {
          await (_db.delete(_db.budgets)..where((b) => b.id.equals(extra.id))).go();
        }
      }
    });
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.budgets)..where((b) => b.id.equals(id))).go();
}
