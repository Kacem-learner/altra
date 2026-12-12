import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../services/subscription_schedule.dart';

class SubscriptionInput {
  const SubscriptionInput({
    required this.name,
    required this.amountCents,
    required this.categoryId,
    required this.startDate,
    this.description,
    this.paymentMethod,
  });
  final String name;
  final int amountCents;
  final int categoryId;
  final DateTime startDate;
  final String? description;
  final String? paymentMethod;

  void validate() {
    if (name.trim().isEmpty) throw StateError('Enter a name.');
    if (name.trim().length > 60) throw StateError('Keep the name under 60 characters.');
    if (amountCents <= 0 || amountCents > Money.maxCents) {
      throw StateError('Amount must be greater than zero.');
    }
  }
}

extension SubscriptionPlanX on SubscriptionRecord {
  SubscriptionPlan get plan => SubscriptionPlan(
        id: id,
        name: name,
        amountCents: amountCents,
        startDate: startDate,
        cancelledAt: cancelledAt,
      );
  bool get active => cancelledAt == null;
}

/// Subscription schedules and their recorded payments. Payments themselves
/// are ordinary expense transactions; this only stores the link.
class SubscriptionRepository {
  SubscriptionRepository(this._db);
  final AppDatabase _db;

  Stream<List<SubscriptionRecord>> watchAll() => (_db.select(_db.subscriptions)
        ..orderBy([(s) => OrderingTerm.asc(s.name), (s) => OrderingTerm.asc(s.id)]))
      .watch();

  Stream<List<SubscriptionPaymentRecord>> watchPayments() =>
      (_db.select(_db.subscriptionPayments)
            ..orderBy([(p) => OrderingTerm.desc(p.dueDate)]))
          .watch();

  Future<List<SubscriptionRecord>> all() => _db.select(_db.subscriptions).get();
  Future<List<SubscriptionPaymentRecord>> payments() =>
      _db.select(_db.subscriptionPayments).get();

  Future<SubscriptionRecord?> byId(int id) =>
      (_db.select(_db.subscriptions)..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<SubscriptionPaymentRecord?> paymentFor(int subscriptionId, String cycle) =>
      (_db.select(_db.subscriptionPayments)
            ..where((p) => p.subscriptionId.equals(subscriptionId) & p.cycle.equals(cycle)))
          .getSingleOrNull();

  Future<int> add(SubscriptionInput input) async {
    input.validate();
    await _checkCategory(input.categoryId);
    final now = DateTime.now();
    return _db.into(_db.subscriptions).insert(SubscriptionsCompanion.insert(
          name: input.name.trim(),
          amountCents: input.amountCents,
          categoryId: input.categoryId,
          startDate: Dates.dateOnly(input.startDate),
          description: Value(_clean(input.description)),
          paymentMethod: Value(_clean(input.paymentMethod)),
          createdAt: now,
          updatedAt: now,
        ));
  }

  /// Saves new details. Payments already recorded (and their expenses) are
  /// not changed; the new amount and date apply to cycles not yet paid.
  Future<void> update(int id, SubscriptionInput input) async {
    input.validate();
    await _checkCategory(input.categoryId);
    await (_db.update(_db.subscriptions)..where((s) => s.id.equals(id))).write(
      SubscriptionsCompanion(
        name: Value(input.name.trim()),
        amountCents: Value(input.amountCents),
        categoryId: Value(input.categoryId),
        startDate: Value(Dates.dateOnly(input.startDate)),
        description: Value(_clean(input.description)),
        paymentMethod: Value(_clean(input.paymentMethod)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Cancels (keeps the record and all payments) or reactivates.
  Future<void> setCancelled(int id, bool cancelled) =>
      (_db.update(_db.subscriptions)..where((s) => s.id.equals(id))).write(
        SubscriptionsCompanion(
          cancelledAt: Value(cancelled ? DateTime.now() : null),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// Removes a subscription that has no recorded payments (e.g. added by
  /// mistake). One with payments can only be cancelled, so its history stays.
  Future<void> delete(int id) async {
    await _db.transaction(() async {
      final paid = await (_db.select(_db.subscriptionPayments)
            ..where((p) => p.subscriptionId.equals(id)))
          .get();
      if (paid.isNotEmpty) {
        throw StateError('This subscription has recorded payments. Cancel it instead.');
      }
      await (_db.delete(_db.subscriptions)..where((s) => s.id.equals(id))).go();
    });
  }

  /// Links an expense to a billing cycle. Does nothing if the cycle already
  /// has a payment, and returns the transaction id that is linked.
  Future<int> linkPayment({
    required int subscriptionId,
    required BillingCycle cycle,
    required int transactionId,
  }) async {
    return _db.transaction(() async {
      final existing = await paymentFor(subscriptionId, cycle.key);
      if (existing != null) return existing.transactionId;
      await _db.into(_db.subscriptionPayments).insert(
            SubscriptionPaymentsCompanion.insert(
              subscriptionId: subscriptionId,
              cycle: cycle.key,
              dueDate: cycle.due,
              transactionId: transactionId,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return (await paymentFor(subscriptionId, cycle.key))?.transactionId ?? transactionId;
    });
  }

  Future<void> _checkCategory(int categoryId) async {
    final c = await (_db.select(_db.categories)..where((c) => c.id.equals(categoryId)))
        .getSingleOrNull();
    if (c == null) throw StateError('Please choose a category.');
    if (c.type != 'expense') throw StateError('Choose an expense category.');
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
