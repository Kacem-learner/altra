import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../models/app_settings.dart';

class CategoryRepository {
  CategoryRepository(this._db);
  final AppDatabase _db;

  /// All categories, including archived ones (needed to label old records).
  Stream<List<CategoryRecord>> watchAll() => (_db.select(_db.categories)
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.name)]))
      .watch();

  Future<void> _checkName(String name, TxType type, {int? exceptId}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('Enter a category name.');
    if (trimmed.length > 40) throw StateError('Keep the name under 40 characters.');
    final existing = await (_db.select(_db.categories)
          ..where((c) => c.type.equals(type.name) & c.archived.equals(false)))
        .get();
    final clash = existing.any((c) =>
        c.id != exceptId && c.name.toLowerCase() == trimmed.toLowerCase());
    if (clash) throw StateError('A category named "$trimmed" already exists.');
  }

  Future<int> add(String name, TxType type, String iconKey) async {
    await _checkName(name, type);
    return _db.into(_db.categories).insert(CategoriesCompanion.insert(
          name: name.trim(),
          type: type.name,
          iconKey: Value(iconKey),
          sortOrder: const Value(50),
        ));
  }

  Future<void> update(CategoryRecord c, String name, String iconKey) async {
    if (c.isDefault) throw StateError('Default categories cannot be renamed.');
    await _checkName(name, TxType.parse(c.type), exceptId: c.id);
    await (_db.update(_db.categories)..where((t) => t.id.equals(c.id))).write(
        CategoriesCompanion(name: Value(name.trim()), iconKey: Value(iconKey)));
  }

  /// Removes a custom category. If transactions use it, it is archived so
  /// those records keep their category; its budget is removed either way.
  Future<void> delete(CategoryRecord c) async {
    if (c.isDefault) throw StateError('Default categories cannot be deleted.');
    await _db.transaction(() async {
      await (_db.delete(_db.budgets)..where((b) => b.categoryId.equals(c.id))).go();
      final used = await (_db.select(_db.txEntries)
            ..where((t) => t.categoryId.equals(c.id))
            ..limit(1))
          .get();
      if (used.isEmpty) {
        await (_db.delete(_db.categories)..where((t) => t.id.equals(c.id))).go();
      } else {
        await (_db.update(_db.categories)..where((t) => t.id.equals(c.id)))
            .write(const CategoriesCompanion(archived: Value(true)));
      }
    });
  }

  /// Saves a new order for categories (the given ids, first to last).
  Future<void> reorder(List<int> orderedIds) async {
    await _db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (_db.update(_db.categories)..where((c) => c.id.equals(orderedIds[i])))
            .write(CategoriesCompanion(sortOrder: Value(i)));
      }
    });
  }

  Future<int> allowanceCategoryId() async {
    final row = await (_db.select(_db.categories)
          ..where((c) =>
              c.type.equals('income') & c.iconKey.equals('allowance') & c.isDefault.equals(true))
          ..limit(1))
        .getSingleOrNull();
    if (row != null) return row.id;
    return _db.into(_db.categories).insert(CategoriesCompanion.insert(
        name: 'Allowance',
        type: 'income',
        iconKey: const Value('allowance'),
        isDefault: const Value(true),
        sortOrder: const Value(2)));
  }
}
