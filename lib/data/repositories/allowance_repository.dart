import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../services/allowance_calculator.dart';

class DuplicateAllowanceException implements Exception {
  @override
  String toString() => 'Allowance for this period is already recorded.';
}

class AllowanceRepository {
  AllowanceRepository(this._db);
  final AppDatabase _db;

  Stream<List<ReceiptInput>> watchReceipts() {
    final q = _db.select(_db.allowanceReceipts).join([
      innerJoin(_db.txEntries,
          _db.txEntries.id.equalsExp(_db.allowanceReceipts.transactionId)),
    ])
      ..orderBy([OrderingTerm.asc(_db.allowanceReceipts.periodStart)]);
    return q.watch().map((rows) => [
          for (final r in rows)
            ReceiptInput(
              receiptId: r.readTable(_db.allowanceReceipts).id,
              transactionId: r.readTable(_db.txEntries).id,
              periodStart: r.readTable(_db.allowanceReceipts).periodStart,
              amountCents: r.readTable(_db.txEntries).amountCents,
            ),
        ]);
  }

  /// Records the allowance for [period] as an income transaction plus a
  /// receipt row, atomically. Throws [DuplicateAllowanceException] if any
  /// allowance is already recorded within this period.
  Future<int> recordReceived({
    required AllowancePeriod period,
    required int amountCents,
    required int allowanceCategoryId,
  }) {
    if (amountCents <= 0) throw ArgumentError('Amount must be greater than zero.');
    return _db.transaction(() async {
      final existing = await (_db.select(_db.allowanceReceipts)
            ..where((r) =>
                r.periodStart.isBiggerOrEqualValue(period.start) &
                r.periodStart.isSmallerThanValue(period.end)))
          .get();
      if (existing.isNotEmpty) throw DuplicateAllowanceException();

      final now = DateTime.now();
      final occurred = period.contains(now) ? now : period.start;
      final txId = await _db.into(_db.txEntries).insert(TxEntriesCompanion.insert(
            amountCents: amountCents,
            type: 'income',
            categoryId: allowanceCategoryId,
            description: Value(
                'Allowance (${Dates.short(period.start)} – ${Dates.short(Dates.addDays(period.end, -1))})'),
            occurredAt: occurred,
            createdAt: now,
            updatedAt: now,
          ));
      await _db.into(_db.allowanceReceipts).insert(AllowanceReceiptsCompanion.insert(
            periodStart: period.start,
            periodEnd: period.end,
            transactionId: txId,
          ));
      return txId;
    });
  }
}
