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

  Future<int> add(TransactionInput input) async =>
      (await addOnce(input)).id;

  /// Adds a transaction. When [entryKey] is given and a transaction with that
  /// key already exists (a repeated or retried submission, possibly from
  /// another process), nothing is inserted and the existing id is returned
  /// with `duplicate: true`.
  Future<({int id, bool duplicate})> addOnce(TransactionInput input,
      {String? entryKey}) async {
    input.validate();
    Future<int?> existing() async {
      if (entryKey == null) return null;
      final row = await (_db.select(_db.txEntries)
            ..where((t) => t.entryKey.equals(entryKey)))
          .getSingleOrNull();
      return row?.id;
    }

    try {
      return await _db.transaction(() async {
        final found = await existing();
        if (found != null) return (id: found, duplicate: true);
        await _checkCategory(input.categoryId, input.type);
        final now = DateTime.now();
        final id = await _db.into(_db.txEntries).insert(TxEntriesCompanion.insert(
              amountCents: input.amountCents,
              type: input.type.name,
              categoryId: input.categoryId,
              description: Value(_clean(input.description)),
              paymentMethod: Value(_clean(input.paymentMethod)),
              occurredAt: input.occurredAt,
              createdAt: now,
              updatedAt: now,
              entryKey: Value(entryKey),
            ));
        return (id: id, duplicate: false);
      });
    } on Exception {
      // Another process inserted the same key between our check and insert:
      // the unique index rejected ours, so report the stored one.
      final found = await existing();
      if (found != null) return (id: found, duplicate: true);
      rethrow;
    }
  }

  Future<void> update(int id, TransactionInput input) async {
    input.validate();
    await _db.transaction(() async {
      await _checkCategory(input.categoryId, input.type);
      final linked = await isAllowanceEntry(id);
      if (linked && input.type != TxType.income) {
        throw StateError('Allowance entries must stay as income.');
      }
      if (input.type != TxType.expense && await isSubscriptionPayment(id)) {
        throw StateError('Subscription payments must stay as expenses.');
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

  /// Deletes a transaction; a linked allowance record or subscription payment
  /// link is removed with it (the subscription cycle shows as unpaid again).
  Future<void> delete(int id) async {
    await _db.transaction(() async {
      await (_db.delete(_db.allowanceReceipts)
            ..where((r) => r.transactionId.equals(id)))
          .go();
      await (_db.delete(_db.subscriptionPayments)
            ..where((p) => p.transactionId.equals(id)))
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

  Future<bool> isSubscriptionPayment(int id) async {
    final p = await (_db.select(_db.subscriptionPayments)
          ..where((p) => p.transactionId.equals(id)))
        .getSingleOrNull();
    return p != null;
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
