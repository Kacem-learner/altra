import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../models/app_settings.dart';
import '../providers.dart';
import '../repositories/transaction_repository.dart';
import 'budget_calculator.dart';

/// Where a new transaction was entered.
enum EntrySource {
  /// The full transaction form inside ALTRA.
  form,

  /// The Quick Expense Pad inside ALTRA.
  pad,

  /// The add-only screen from the Quick Settings tile (may be over the lock
  /// screen) or the launcher shortcut.
  quickAdd,

  /// The home-screen widget.
  widget;

  /// Opened from outside the app, so it honours the quick-entry switch.
  bool get external => this == quickAdd || this == widget;
}

/// A problem the person can fix (shown as-is).
class EntryException implements Exception {
  const EntryException(this.message);
  final String message;
  @override
  String toString() => message;
}

class EntryResult {
  const EntryResult({
    required this.id,
    required this.amountCents,
    required this.type,
    required this.categoryName,
    this.duplicate = false,
    this.budgetWarning,
  });
  final int id;
  final int amountCents;
  final TxType type;
  final String categoryName;

  /// The same submission was already saved; nothing new was added.
  final bool duplicate;
  final String? budgetWarning;

  /// e.g. "₱50.00 expense saved to Food".
  String message(String symbol) =>
      '${Money.format(amountCents, symbol)} ${type.name} saved to $categoryName';
}

/// The one place transactions are created, changed and deleted. The main
/// form, the Quick Expense Pad, lock-screen quick add and the home-screen
/// widget all go through it, so they share validation, duplicate protection
/// and budget checks, and write to the same database.
class TransactionEntryService {
  TransactionEntryService(this._ref);
  final Ref _ref;

  TransactionRepository get _repo => _ref.read(transactionRepositoryProvider);

  /// Quick entry: amount typed on a keypad, a category, optional note.
  /// The date and time are now.
  Future<EntryResult> quickAdd({
    required String amountText,
    required TxType type,
    required int? categoryId,
    required EntrySource source,
    String? description,
    String? entryKey,
  }) async {
    final settings = _ref.read(settingsProvider);
    if (!settings.onboarded) {
      throw const EntryException('Open ALTRA and finish setting it up first.');
    }
    if (source.external && !settings.quickEntryEnabled) {
      throw const EntryException('Quick entry is turned off in ALTRA settings.');
    }
    final amountError = Money.validate(amountText);
    if (amountError != null) throw EntryException(amountError);
    if (categoryId == null) throw const EntryException('Choose a category');
    return add(
      TransactionInput(
        amountCents: Money.tryParse(amountText)!,
        type: type,
        categoryId: categoryId,
        occurredAt: DateTime.now(),
        description: description,
      ),
      entryKey: entryKey,
      // Budget figures are never shown outside the app.
      withBudgetWarning: !source.external,
    );
  }

  Future<EntryResult> add(TransactionInput input,
      {String? entryKey, bool withBudgetWarning = false}) async {
    final warning = withBudgetWarning ? _budgetWarning(input) : null;
    final saved = await _repo.addOnce(input, entryKey: entryKey);
    return EntryResult(
      id: saved.id,
      amountCents: input.amountCents,
      type: input.type,
      categoryName: await _categoryName(input.categoryId),
      duplicate: saved.duplicate,
      budgetWarning: saved.duplicate ? null : warning,
    );
  }

  /// Saves changes; returns a budget warning when one applies.
  Future<String?> update(int id, TransactionInput input,
      {TxRecord? original, bool withBudgetWarning = false}) async {
    final warning = withBudgetWarning ? _budgetWarning(input, original: original) : null;
    await _repo.update(id, input);
    return warning;
  }

  Future<void> delete(int id) => _repo.delete(id);

  Future<String> _categoryName(int id) async {
    final known = _ref.read(categoryMapProvider)[id];
    if (known != null) return known.name;
    final db = _ref.read(databaseProvider);
    final row = await (db.select(db.categories)..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    return row?.name ?? 'Uncategorized';
  }

  String? _budgetWarning(TransactionInput input, {TxRecord? original}) {
    if (!_ref.read(settingsProvider).budgetAlerts) return null;
    return budgetWarningFor(
      input: input,
      statuses: _ref.read(budgetStatusesProvider).value ?? const [],
      categoryNames: {
        for (final c in _ref.read(categoryMapProvider).values) c.id: c.name,
      },
      original: original,
      now: DateTime.now(),
    );
  }
}

final transactionEntryServiceProvider =
    Provider((ref) => TransactionEntryService(ref));

/// Message if saving this expense crosses 80% or 100% of a budget this month.
String? budgetWarningFor({
  required TransactionInput input,
  required List<BudgetStatus> statuses,
  required Map<int, String> categoryNames,
  required DateTime now,
  TxRecord? original,
}) {
  if (input.type != TxType.expense) return null;
  final mStart = Dates.startOfMonth(now), mEnd = Dates.startOfNextMonth(now);
  if (!Dates.inRange(input.occurredAt, mStart, mEnd)) return null;
  final o = original;
  for (final s in statuses) {
    final applies = s.isTotal || s.budget.categoryId == input.categoryId;
    if (!applies) continue;
    var before = s.spentCents;
    // When editing, remove the original amount if it counted here.
    if (o != null &&
        o.type == 'expense' &&
        Dates.inRange(o.occurredAt, mStart, mEnd) &&
        (s.isTotal || s.budget.categoryId == o.categoryId)) {
      before -= o.amountCents;
    }
    final after = before + input.amountCents;
    final limit = s.budget.limitCents;
    final name = s.isTotal
        ? 'monthly budget'
        : '${categoryNames[s.budget.categoryId] ?? ''} budget';
    if (after > limit && before <= limit) return 'Heads up: you have exceeded your $name.';
    if (after * 100 >= limit * 80 && before * 100 < limit * 80) {
      return 'Heads up: you have used ${(after * 100 ~/ limit)}% of your $name.';
    }
  }
  return null;
}

/// How many times each category was used in the last 90 days.
Map<int, int> categoryUsage(Iterable<TxRecord> txs, DateTime now) {
  final since = Dates.addDays(Dates.dateOnly(now), -90);
  final counts = <int, int>{};
  for (final t in txs) {
    if (t.occurredAt.isBefore(since)) continue;
    counts[t.categoryId] = (counts[t.categoryId] ?? 0) + 1;
  }
  return counts;
}

/// Quick-entry order: the person's chosen categories first, in their order;
/// then the rest, most used first, then in the category list order.
List<CategoryRecord> orderQuickCategories(
  List<CategoryRecord> selectable, {
  required List<int> pinned,
  required Map<int, int> usage,
}) {
  final byId = {for (final c in selectable) c.id: c};
  final first = [
    for (final id in pinned)
      if (byId[id] != null) byId[id]!,
  ];
  final firstIds = {for (final c in first) c.id};
  final position = {for (var i = 0; i < selectable.length; i++) selectable[i].id: i};
  final rest = selectable.where((c) => !firstIds.contains(c.id)).toList()
    ..sort((a, b) {
      final byUse = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
      return byUse != 0 ? byUse : position[a.id]!.compareTo(position[b.id]!);
    });
  return [...first, ...rest];
}

/// A random key identifying one quick-entry submission.
String newEntryKey() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}
