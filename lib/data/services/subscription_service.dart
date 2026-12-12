import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../models/app_settings.dart';
import '../providers.dart';
import '../repositories/subscription_repository.dart';
import '../repositories/transaction_repository.dart';
import 'subscription_schedule.dart';
import 'transaction_entry_service.dart';

class PaymentResult {
  const PaymentResult({
    required this.transactionId,
    required this.cycle,
    required this.amountCents,
    required this.name,
    this.duplicate = false,
    this.budgetWarning,
  });
  final int transactionId;
  final BillingCycle cycle;
  final int amountCents;
  final String name;

  /// This cycle was already paid; nothing new was recorded.
  final bool duplicate;
  final String? budgetWarning;

  String message(String symbol) => duplicate
      ? 'This $name payment was already recorded'
      : '${Money.format(amountCents, symbol)} $name payment recorded as an expense';
}

/// Records subscription payments as ordinary expenses through
/// [TransactionEntryService], so they count everywhere a normal expense does
/// (balance, Calendar, Reports, budgets, allowance).
class SubscriptionService {
  SubscriptionService(this._ref);
  final Ref _ref;

  SubscriptionRepository get _repo => _ref.read(subscriptionRepositoryProvider);

  /// Records the payment for one billing cycle. Safe to repeat: a cycle is
  /// paid at most once, even if the app and a notification action both try.
  Future<PaymentResult> recordPayment({
    required int subscriptionId,
    required String cycleKey,
    int? amountCents,
    DateTime? paidOn,
    bool withBudgetWarning = false,
  }) async {
    final sub = await _repo.byId(subscriptionId);
    if (sub == null) throw const EntryException('This subscription no longer exists.');
    final cycle = SubscriptionSchedule.parseCycle(sub.plan, cycleKey);
    if (cycle == null) throw const EntryException('That payment is not on this schedule.');

    final existing = await _repo.paymentFor(sub.id, cycle.key);
    if (existing != null) {
      return PaymentResult(
        transactionId: existing.transactionId,
        cycle: cycle,
        amountCents: sub.amountCents,
        name: sub.name,
        duplicate: true,
      );
    }
    if (!sub.active) throw const EntryException('This subscription is cancelled.');

    final amount = amountCents ?? sub.amountCents;
    final when = paidOn ?? SubscriptionSchedule.defaultPaidOn(cycle, DateTime.now());
    final now = DateTime.now();
    final saved = await _ref.read(transactionEntryServiceProvider).add(
          TransactionInput(
            amountCents: amount,
            type: TxType.expense,
            categoryId: sub.categoryId,
            // Keep the time of day so entries sort naturally within the day.
            occurredAt: DateTime(when.year, when.month, when.day, now.hour, now.minute),
            description: sub.name,
            paymentMethod: sub.paymentMethod,
          ),
          // Same key for the same cycle: a retried or concurrent attempt
          // finds the expense already saved instead of adding another.
          entryKey: 'sub:${sub.id}:${cycle.key}',
          withBudgetWarning: withBudgetWarning,
        );
    final txId = await _repo.linkPayment(
        subscriptionId: sub.id, cycle: cycle, transactionId: saved.id);
    return PaymentResult(
      transactionId: txId,
      cycle: cycle,
      amountCents: amount,
      name: sub.name,
      duplicate: saved.duplicate,
      budgetWarning: saved.budgetWarning,
    );
  }
}

final subscriptionServiceProvider = Provider((ref) => SubscriptionService(ref));
