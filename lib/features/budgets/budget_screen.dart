import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/services/budget_calculator.dart';

/// Monthly budgets: an optional overall limit and optional category limits.
class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key, this.standalone = false});
  final bool standalone;

  Future<void> _edit(BuildContext context, WidgetRef ref, {BudgetStatus? status, bool total = false}) async {
    final result = await showModalBottomSheet<_BudgetEdit>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BudgetSheet(status: status, total: total),
    );
    if (result == null || !context.mounted) return;
    final repo = ref.read(budgetRepositoryProvider);
    try {
      if (result.delete) {
        final ok = await confirmAction(context,
            title: 'Remove budget?',
            message: 'Your transactions are not affected.',
            confirmLabel: 'Remove',
            destructive: true);
        if (!ok) return;
        await repo.delete(status!.budget.id);
        if (context.mounted) showMessage(context, 'Budget removed');
      } else {
        await repo.upsert(result.categoryId, result.limitCents!);
        if (context.mounted) showMessage(context, 'Budget saved');
      }
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final statuses = ref.watch(budgetStatusesProvider);
    final cats = ref.watch(categoryMapProvider);
    final today = ref.watch(todayProvider);
    return Scaffold(
      appBar: AppBar(title: Text(standalone ? 'Budgets' : 'Budget')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'budget_fab',
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Category limit', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: statuses.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (list) {
          final total = list.where((s) => s.isTotal).firstOrNull;
          final categories = list.where((s) => !s.isTotal).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              Text('${Dates.month(today)} · resets on the 1st',
                  style: TextStyle(color: p.muted)),
              const SizedBox(height: 12),
              if (total == null)
                AltraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Overall monthly budget',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(
                        'Optional. Set a spending limit for the whole month and ALTRA will warn you as you get close.',
                        style: TextStyle(color: p.muted, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () => _edit(context, ref, total: true),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Set monthly budget'),
                      ),
                    ],
                  ),
                )
              else
                _BudgetCard(
                  status: total,
                  title: 'Overall monthly budget',
                  iconKey: null,
                  big: true,
                  onTap: () => _edit(context, ref, status: total, total: true),
                ),
              const SizedBox(height: 8),
              const SectionHeader('Category limits'),
              if (categories.isEmpty)
                AltraCard(
                  child: EmptyState(
                    compact: true,
                    icon: Icons.category_outlined,
                    title: 'No category limits',
                    message: 'Add a limit for categories you want to watch, like Food.',
                  ),
                )
              else
                for (final s in categories)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _BudgetCard(
                      status: s,
                      title: cats[s.budget.categoryId]?.name ?? 'Category',
                      iconKey: cats[s.budget.categoryId]?.iconKey ?? 'other',
                      onTap: () => _edit(context, ref, status: s),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({
    required this.status,
    required this.title,
    required this.iconKey,
    required this.onTap,
    this.big = false,
  });
  final BudgetStatus status;
  final String title;
  final String? iconKey;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = status;
    final (IconData? icon, Color color, String note) = switch (s.level) {
      BudgetLevel.ok => (null, p.muted, '${ref.money(s.remainingCents)} left'),
      BudgetLevel.warning => (
          Icons.warning_amber_rounded,
          p.warning,
          'Almost there · ${ref.money(s.remainingCents)} left'
        ),
      BudgetLevel.exceeded => (
          Icons.error_outline_rounded,
          p.expense,
          'Over by ${ref.money(-s.remainingCents)}'
        ),
    };
    return AltraCard(
      onTap: onTap,
      borderColor: s.level == BudgetLevel.ok ? null : color.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (iconKey != null) ...[
                CategoryBadge(iconKey: iconKey!, size: 34),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(title,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: big ? 16 : 15)),
              ),
              Icon(Icons.edit_outlined, size: 18, color: p.muted),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${ref.money(s.spentCents)} of ${ref.money(s.budget.limitCents)}',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: big ? 22 : 17),
          ),
          const SizedBox(height: 10),
          LevelBar(ratio: s.ratio, level: s.level, height: big ? 10 : 8),
          const SizedBox(height: 8),
          Row(
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 6)],
              Expanded(child: Text(note, style: TextStyle(color: color, fontSize: 13))),
              Text('${(s.ratio * 100).round()}%',
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetEdit {
  const _BudgetEdit({this.categoryId, this.limitCents, this.delete = false});
  final int? categoryId;
  final int? limitCents;
  final bool delete;
}

class _BudgetSheet extends ConsumerStatefulWidget {
  const _BudgetSheet({this.status, required this.total});
  final BudgetStatus? status;
  final bool total;

  @override
  ConsumerState<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<_BudgetSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
      text: widget.status == null ? '' : Money.toInput(widget.status!.budget.limitCents));
  late int? _categoryId = widget.status?.budget.categoryId;
  String? _catError;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isTotal = widget.total;
    final editing = widget.status != null;
    final existing = ref.watch(budgetsProvider).value ?? const <BudgetRecord>[];
    final usedIds = {for (final b in existing) b.categoryId};
    final options = ref
        .watch(selectableCategoriesProvider(TxType.expense))
        .where((c) => c.id == _categoryId || !usedIds.contains(c.id))
        .toList();
    final catName = ref.watch(categoryMapProvider)[_categoryId]?.name;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isTotal
                  ? 'Monthly budget'
                  : editing
                      ? '${catName ?? 'Category'} limit'
                      : 'New category limit',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            if (!isTotal && !editing) ...[
              if (options.isEmpty)
                Text('Every expense category already has a limit.',
                    style: TextStyle(color: p.muted))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in options)
                      ChoiceChip(
                        avatar: Icon(iconForKey(c.iconKey), size: 18, color: p.champagne),
                        label: Text(c.name),
                        selected: _categoryId == c.id,
                        showCheckmark: false,
                        onSelected: (_) => setState(() {
                          _categoryId = c.id;
                          _catError = null;
                        }),
                      ),
                  ],
                ),
              if (_catError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_catError!, style: TextStyle(color: p.expense, fontSize: 12.5)),
                ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _amount,
              autofocus: editing || isTotal,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(
                labelText: 'Monthly limit',
                prefixText: '${ref.watch(currencyProvider).symbol} ',
              ),
              validator: (v) => Money.validate(v),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                final ok = _form.currentState?.validate() ?? false;
                if (!isTotal && _categoryId == null) {
                  setState(() => _catError = 'Choose a category');
                  return;
                }
                if (!ok) return;
                Navigator.pop(
                    context,
                    _BudgetEdit(
                      categoryId: isTotal ? null : _categoryId,
                      limitCents: Money.tryParse(_amount.text),
                    ));
              },
              child: const Text('Save'),
            ),
            if (editing) ...[
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: p.expense),
                onPressed: () => Navigator.pop(context, const _BudgetEdit(delete: true)),
                child: const Text('Remove budget'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
