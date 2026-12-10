import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/money.dart';
import '../models/app_settings.dart';

class TransactionInput {
  const TransactionInput({
    required this.amountCents,
    required this.type,
    required this.categoryId,
    required this.occurredAt,
    this.description,
    this.paymentMethod,
  });
  final int amountCents;
  final TxType type;
  final int categoryId;
  final DateTime occurredAt;
  final String? description;
  final String? paymentMethod;

  void validate() {
    if (amountCents <= 0 || amountCents > Money.maxCents) {
      throw ArgumentError('Amount must be greater than zero.');
    }
  }
}

class TransactionRepository {
  TransactionRepository(this._db);
  final AppDatabase _db;

  Stream<List<TxRecord>> watchAll() => (_db.select(_db.txEntries)
        ..orderBy([
          (t) => OrderingTerm.desc(t.occurredAt),
          (t) => OrderingTerm.desc(t.id),
        ]))
      .watch();

  Future<TxRecord?> byId(int id) =>
      (_db.select(_db.txEntries)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> add(TransactionInput input) async {
    input.validate();
    await _checkCategory(input.categoryId, input.type);
    final now = DateTime.now();
    return _db.into(_db.txEntries).insert(TxEntriesCompanion.insert(
          amountCents: input.amountCents,
          type: input.type.name,
          categoryId: input.categoryId,
          description: Value(_clean(input.description)),
          paymentMethod: Value(_clean(input.paymentMethod)),
          occurredAt: input.occurredAt,
          createdAt: now,
          updatedAt: now,
        ));
  }

  Future<void> update(int id, TransactionInput input) async {
    input.validate();
    await _db.transaction(() async {
      await _checkCategory(input.categoryId, input.type);
      final linked = await isAllowanceEntry(id);
      if (linked && input.type != TxType.income) {
        throw StateError('Allowance entries must stay as income.');
      }
      await (_db.update(_db.txEntries)..where((t) => t.id.equals(id))).write(
        TxEntriesCompanion(
          amountCents: Value(input.amountCents),
          type: Value(input.type.name),
          categoryId: Value(input.categoryId),
          description: Value(_clean(input.description)),
          paymentMethod: Value(_clean(input.paymentMethod)),
          occurredAt: Value(input.occurredAt),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Deletes a transaction; a linked allowance record is removed with it
  /// (ON DELETE CASCADE).
  Future<void> delete(int id) async {
    await _db.transaction(() async {
      await (_db.delete(_db.allowanceReceipts)
            ..where((r) => r.transactionId.equals(id)))
          .go();
      await (_db.delete(_db.txEntries)..where((t) => t.id.equals(id))).go();
    });
  }

  Future<bool> isAllowanceEntry(int id) async {
    final r = await (_db.select(_db.allowanceReceipts)
          ..where((r) => r.transactionId.equals(id)))
        .getSingleOrNull();
    return r != null;
  }

  Future<void> _checkCategory(int categoryId, TxType type) async {
    final c = await (_db.select(_db.categories)..where((c) => c.id.equals(categoryId)))
        .getSingleOrNull();
    if (c == null) throw StateError('Please choose a category.');
    if (c.type != type.name) {
      throw StateError('That category is not an ${type.name} category.');
    }
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
