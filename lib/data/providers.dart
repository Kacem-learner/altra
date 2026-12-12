import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/currencies.dart';
import '../core/database/app_database.dart';
import '../core/utils/dates.dart';
import 'models/app_settings.dart';
import 'repositories/allowance_repository.dart';
import 'repositories/budget_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/subscription_repository.dart';
import 'repositories/transaction_repository.dart';
import 'services/allowance_calculator.dart';
import 'services/budget_calculator.dart';
import 'services/data_transfer_service.dart';
import 'services/notification_service.dart';
import 'services/profile_image_service.dart';
import 'services/security_service.dart';
import 'services/subscription_schedule.dart';
import 'services/transaction_entry_service.dart';

// ---------------------------------------------------------------------------
// Infrastructure (overridden in main()).

final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError());
final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());

final settingsRepositoryProvider =
    Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));
final transactionRepositoryProvider =
    Provider((ref) => TransactionRepository(ref.watch(databaseProvider)));
final categoryRepositoryProvider =
    Provider((ref) => CategoryRepository(ref.watch(databaseProvider)));
final allowanceRepositoryProvider =
    Provider((ref) => AllowanceRepository(ref.watch(databaseProvider)));
final budgetRepositoryProvider =
    Provider((ref) => BudgetRepository(ref.watch(databaseProvider)));
final subscriptionRepositoryProvider =
    Provider((ref) => SubscriptionRepository(ref.watch(databaseProvider)));
final dataTransferServiceProvider =
    Provider((ref) => DataTransferService(ref.watch(databaseProvider)));
final notificationServiceProvider = Provider((ref) => NotificationService());
final securityServiceProvider = Provider((ref) => SecurityService());
final profileImageServiceProvider = Provider((ref) => ProfileImageService());

// ---------------------------------------------------------------------------
// Settings

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    final next = change(state);
    await ref.read(settingsRepositoryProvider).save(next);
    state = next;
  }

  /// Replaces the in-memory settings after a restore (already persisted).
  Future<void> replace(AppSettings next) async {
    await ref.read(settingsRepositoryProvider).save(next);
    state = next;
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

final currencyProvider =
    Provider((ref) => currencyFor(ref.watch(settingsProvider.select((s) => s.currencyCode))));

// ---------------------------------------------------------------------------
// Live data

final categoriesProvider = StreamProvider<List<CategoryRecord>>(
    (ref) => ref.watch(categoryRepositoryProvider).watchAll());

final categoryMapProvider = Provider<Map<int, CategoryRecord>>((ref) {
  final list = ref.watch(categoriesProvider).value ?? const [];
  return {for (final c in list) c.id: c};
});

/// Categories offered when recording a transaction of [TxType], respecting
/// the current mode (student-only categories hidden in Personal Mode).
final selectableCategoriesProvider =
    Provider.family<List<CategoryRecord>, TxType>((ref, type) {
  final isStudent = ref.watch(settingsProvider.select((s) => s.isStudent));
  final list = ref.watch(categoriesProvider).value ?? const [];
  return list
      .where((c) => c.type == type.name && !c.archived && (isStudent || !c.studentOnly))
      .toList();
});

final transactionsProvider = StreamProvider<List<TxRecord>>(
    (ref) => ref.watch(transactionRepositoryProvider).watchAll());

final receiptsProvider = StreamProvider<List<ReceiptInput>>(
    (ref) => ref.watch(allowanceRepositoryProvider).watchReceipts());

final budgetsProvider = StreamProvider<List<BudgetRecord>>(
    (ref) => ref.watch(budgetRepositoryProvider).watchAll());

/// Transaction ids that are linked allowance entries.
final allowanceTxIdsProvider = Provider<Set<int>>((ref) {
  final r = ref.watch(receiptsProvider).value ?? const [];
  return {for (final x in r) x.transactionId};
});

// ---------------------------------------------------------------------------
// Derived figures

class BalanceSummary {
  const BalanceSummary({
    required this.openingCents,
    required this.incomeCents,
    required this.expenseCents,
    required this.todayExpenseCents,
    required this.monthIncomeCents,
    required this.monthExpenseCents,
  });
  final int openingCents;
  final int incomeCents;
  final int expenseCents;
  final int todayExpenseCents;
  final int monthIncomeCents;
  final int monthExpenseCents;

  /// Single unified tracked balance.
  int get balanceCents => openingCents + incomeCents - expenseCents;
}

BalanceSummary computeBalance(List<TxRecord> txs, int openingCents, DateTime now) {
  var income = 0, expense = 0, today = 0, mIncome = 0, mExpense = 0;
  final dayStart = Dates.dateOnly(now);
  final dayEnd = Dates.addDays(dayStart, 1);
  final mStart = Dates.startOfMonth(now);
  final mEnd = Dates.startOfNextMonth(now);
  for (final t in txs) {
    final inMonth = Dates.inRange(t.occurredAt, mStart, mEnd);
    if (t.type == 'income') {
      income += t.amountCents;
      if (inMonth) mIncome += t.amountCents;
    } else {
      expense += t.amountCents;
      if (inMonth) mExpense += t.amountCents;
      if (Dates.inRange(t.occurredAt, dayStart, dayEnd)) today += t.amountCents;
    }
  }
  return BalanceSummary(
    openingCents: openingCents,
    incomeCents: income,
    expenseCents: expense,
    todayExpenseCents: today,
    monthIncomeCents: mIncome,
    monthExpenseCents: mExpense,
  );
}

final balanceProvider = Provider<AsyncValue<BalanceSummary>>((ref) {
  ref.watch(todayProvider);
  final opening = ref.watch(settingsProvider.select((s) => s.openingBalanceCents));
  return ref
      .watch(transactionsProvider)
      .whenData((txs) => computeBalance(txs, opening, DateTime.now()));
});

final allowanceSummaryProvider = Provider<AsyncValue<AllowanceSummary?>>((ref) {
  ref.watch(todayProvider);
  final config = ref.watch(settingsProvider.select((s) => s.allowance));
  final txs = ref.watch(transactionsProvider);
  final receipts = ref.watch(receiptsProvider);
  if (config == null) return const AsyncData(null);
  if (txs.hasError) return AsyncError(txs.error!, txs.stackTrace ?? StackTrace.current);
  if (receipts.hasError) {
    return AsyncError(receipts.error!, receipts.stackTrace ?? StackTrace.current);
  }
  if (!txs.hasValue || !receipts.hasValue) return const AsyncLoading();
  return AsyncData(AllowanceCalculator.summarize(
    config: config,
    receipts: receipts.value!,
    expenses: [
      for (final t in txs.value!)
        if (t.type == 'expense') ExpenseInput(t.occurredAt, t.amountCents),
    ],
    now: DateTime.now(),
  ));
});

final budgetStatusesProvider = Provider<AsyncValue<List<BudgetStatus>>>((ref) {
  ref.watch(todayProvider);
  final txs = ref.watch(transactionsProvider);
  final budgets = ref.watch(budgetsProvider);
  if (txs.hasError) return AsyncError(txs.error!, txs.stackTrace ?? StackTrace.current);
  if (budgets.hasError) {
    return AsyncError(budgets.error!, budgets.stackTrace ?? StackTrace.current);
  }
  if (!txs.hasValue || !budgets.hasValue) return const AsyncLoading();
  return AsyncData(BudgetCalculator.statuses(
    budgets: [
      for (final b in budgets.value!)
        BudgetInput(id: b.id, categoryId: b.categoryId, limitCents: b.limitCents),
    ],
    expenses: [
      for (final t in txs.value!)
        if (t.type == 'expense') BudgetExpense(t.occurredAt, t.categoryId, t.amountCents),
    ],
    now: DateTime.now(),
  ));
});

// ---------------------------------------------------------------------------
// Calendar day, so "today" figures roll over at midnight and on resume.

class TodayNotifier extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    ref.onDispose(() => _timer?.cancel());
    _schedule();
    return Dates.today();
  }

  void refresh() {
    final d = Dates.today();
    if (d != state) state = d;
  }

  void _schedule() {
    _timer?.cancel();
    final now = DateTime.now();
    final next = Dates.addDays(Dates.dateOnly(now), 1);
    _timer = Timer(next.difference(now) + const Duration(seconds: 1), () {
      refresh();
      _schedule();
    });
  }
}

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(TodayNotifier.new);

// ---------------------------------------------------------------------------
// Quick entry

/// Categories for quick entry of [TxType], in quick-entry order: the
/// person's chosen categories first, then the most used.
final quickCategoriesProvider =
    Provider.family<List<CategoryRecord>, TxType>((ref, type) {
  final pinned = ref.watch(settingsProvider.select((s) => s.quickCategoryIds(type)));
  final txs = ref.watch(transactionsProvider).value ?? const <TxRecord>[];
  return orderQuickCategories(
    ref.watch(selectableCategoriesProvider(type)),
    pinned: pinned,
    usage: categoryUsage(txs, ref.watch(todayProvider)),
  );
});

// ---------------------------------------------------------------------------
// Subscriptions

final subscriptionsProvider = StreamProvider<List<SubscriptionRecord>>(
    (ref) => ref.watch(subscriptionRepositoryProvider).watchAll());

final subscriptionPaymentsProvider = StreamProvider<List<SubscriptionPaymentRecord>>(
    (ref) => ref.watch(subscriptionRepositoryProvider).watchPayments());

/// Paid billing cycles per subscription id.
final paidCyclesProvider = Provider<Map<int, Set<String>>>((ref) {
  final out = <int, Set<String>>{};
  for (final p in ref.watch(subscriptionPaymentsProvider).value ?? const []) {
    out.putIfAbsent(p.subscriptionId, () => <String>{}).add(p.cycle);
  }
  return out;
});

/// Expense transaction id -> subscription id, for recorded payments.
final subscriptionTxIdsProvider = Provider<Map<int, int>>((ref) => {
      for (final p in ref.watch(subscriptionPaymentsProvider).value ?? const [])
        p.transactionId: p.subscriptionId,
    });

/// A subscription with its next payment and that payment's status.
class SubscriptionView {
  const SubscriptionView(this.record, this.next, this.status);
  final SubscriptionRecord record;

  /// Null when cancelled.
  final BillingCycle? next;
  final PaymentStatus? status;
}

final subscriptionViewsProvider = Provider<AsyncValue<List<SubscriptionView>>>((ref) {
  final now = ref.watch(todayProvider);
  final paid = ref.watch(paidCyclesProvider);
  ref.watch(subscriptionPaymentsProvider);
  return ref.watch(subscriptionsProvider).whenData((subs) => [
        for (final s in subs)
          () {
            final cycles = paid[s.id] ?? const <String>{};
            final next = SubscriptionSchedule.nextPayment(s.plan, cycles, now);
            return SubscriptionView(
              s,
              next,
              next == null
                  ? null
                  : SubscriptionSchedule.statusOf(next, cycles, now, next: next),
            );
          }(),
      ]);
});
