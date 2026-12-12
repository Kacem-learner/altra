import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/subscription_repository.dart';
import '../subscriptions/subscription_widgets.dart';
import '../transactions/transaction_detail_screen.dart';
import '../transactions/transaction_tile.dart';
import 'calendar_math.dart';

/// Financial history as a month calendar. Cells only show small income and
/// expense dots (and a gold ring on subscription due dates); figures appear
/// once a day is selected.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key, this.focusDate});

  /// Day to show (e.g. opened from a subscription).
  final DateTime? focusDate;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month = Dates.startOfMonth(widget.focusDate ?? DateTime.now());
  late DateTime _selected = Dates.dateOnly(widget.focusDate ?? DateTime.now());
  TypeFilter _type = TypeFilter.all;
  int? _categoryId;

  @override
  void didUpdateWidget(CalendarScreen old) {
    super.didUpdateWidget(old);
    final d = widget.focusDate;
    if (d != null && (old.focusDate == null || !Dates.sameDay(d, old.focusDate!))) {
      _month = Dates.startOfMonth(d);
      _selected = Dates.dateOnly(d);
      _type = TypeFilter.all;
      _categoryId = null;
    }
  }

  void _showMonth(DateTime month) {
    final m = Dates.startOfMonth(month);
    final today = Dates.today();
    setState(() {
      _month = m;
      _selected = (today.year == m.year && today.month == m.month) ? today : m;
    });
  }

  Future<void> _pickMonth() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthYearDialog(initial: _month),
    );
    if (picked != null) _showMonth(picked);
  }

  Future<void> _pickCategory() async {
    final cats = (ref.read(categoriesProvider).value ?? const <CategoryRecord>[])
        .where((c) => _type == TypeFilter.all || c.type == _type.name)
        .toList();
    final p = context.palette;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, controller) => ListView(
          controller: controller,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Filter by category',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('All categories'),
              onTap: () => Navigator.pop(ctx, -1),
            ),
            for (final c in cats)
              ListTile(
                leading: Icon(iconForKey(c.iconKey), color: c.type == 'income' ? p.income : p.gold),
                title: Text(c.name + (c.archived ? ' (deleted)' : '')),
                subtitle: Text(
                  c.type == 'income' ? 'Income' : 'Expense',
                  style: TextStyle(color: p.muted),
                ),
                trailing: _categoryId == c.id ? Icon(Icons.check_rounded, color: p.gold) : null,
                onTap: () => Navigator.pop(ctx, c.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _categoryId = picked == -1 ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final txs = ref.watch(transactionsProvider);
    final cats = ref.watch(categoryMapProvider);
    final linkedIds = ref.watch(allowanceTxIdsProvider);
    final now = ref.watch(todayProvider);
    final subs = ref.watch(subscriptionsProvider).value ?? const <SubscriptionRecord>[];
    final subPayments =
        ref.watch(subscriptionPaymentsProvider).value ?? const <SubscriptionPaymentRecord>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          IconButton(
            tooltip: 'Search and list',
            icon: const Icon(Icons.manage_search_rounded),
            onPressed: () => context.push('/history/list'),
          ),
        ],
      ),
      body: txs.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (all) {
          final filter = TxFilter(type: _type, categoryId: _categoryId);
          final monthTotals = periodTotals(
            all,
            Dates.startOfMonth(_month),
            Dates.startOfNextMonth(_month),
            filter,
          );
          final days = dailyTotals(all, _month, filter);
          final dayList = transactionsOn(all, _selected, filter);
          final dayTotals =
              days[_selected.day] ?? const DayTotals(incomeCents: 0, expenseCents: 0, count: 0);
          final selectedInMonth = _selected.year == _month.year && _selected.month == _month.month;
          final dues = subscriptionDuesIn(_month, subs, subPayments, now, filter: filter);
          final dayDues = selectedInMonth
              ? (dues[_selected.day] ?? const [])
              : const <SubscriptionDue>[];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              _MonthHeader(
                month: _month,
                onPrev: () => _showMonth(Dates.addMonths(_month, -1)),
                onNext: () => _showMonth(Dates.addMonths(_month, 1)),
                onPick: _pickMonth,
                onToday: () => _showMonth(DateTime.now()),
              ),
              _TotalsRow(
                incomeCents: monthTotals.incomeCents,
                expenseCents: monthTotals.expenseCents,
                label: 'This month',
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in TypeFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(switch (f) {
                            TypeFilter.all => 'All',
                            TypeFilter.income => 'Income',
                            TypeFilter.expense => 'Expenses',
                          }),
                          selected: _type == f,
                          showCheckmark: false,
                          onSelected: (_) => setState(() {
                            _type = f;
                            final c = cats[_categoryId];
                            if (c != null && f != TypeFilter.all && c.type != f.name) {
                              _categoryId = null;
                            }
                          }),
                        ),
                      ),
                    FilterChip(
                      avatar: const Icon(Icons.category_outlined, size: 18),
                      label: Text(
                        _categoryId == null ? 'Category' : (cats[_categoryId]?.name ?? 'Category'),
                      ),
                      selected: _categoryId != null,
                      showCheckmark: false,
                      onSelected: (_) => _pickCategory(),
                      onDeleted: _categoryId == null
                          ? null
                          : () => setState(() => _categoryId = null),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -250) _showMonth(Dates.addMonths(_month, 1));
                  if (v > 250) _showMonth(Dates.addMonths(_month, -1));
                },
                child: _MonthGrid(
                  month: _month,
                  selected: selectedInMonth ? _selected : null,
                  days: days,
                  dues: dues,
                  onSelect: (d) => setState(() => _selected = d),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Dates.relativeDay(_selected) == Dates.day(_selected)
                          ? DateFormat('EEEE, MMMM d').format(_selected)
                          : '${Dates.relativeDay(_selected)} · ${Dates.short(_selected)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        context.push('/tx/new?date=${DateFormat('yyyy-MM-dd').format(_selected)}'),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _TotalsRow(
                incomeCents: dayTotals.incomeCents,
                expenseCents: dayTotals.expenseCents,
                label: 'This day',
              ),
              if (dayDues.isNotEmpty) ...[
                const SizedBox(height: 10),
                _SubscriptionDues(dues: dayDues),
              ],
              const SizedBox(height: 8),
              if (dayList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    filter.active
                        ? 'No matching transactions on this day'
                        : 'No transactions on this day',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted),
                  ),
                )
              else
                AltraCard(
                  padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                  child: Column(
                    children: [
                      for (final t in dayList)
                        Row(
                          children: [
                            Expanded(child: TransactionTile(tx: t)),
                            PopupMenuButton<String>(
                              tooltip: 'More',
                              icon: Icon(Icons.more_vert_rounded, color: p.muted),
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  context.push('/tx/${t.id}/edit');
                                } else if (await confirmAndDeleteTransaction(
                                      context,
                                      ref,
                                      t.id,
                                      linked: linkedIds.contains(t.id),
                                    ) &&
                                    context.mounted) {
                                  showMessage(context, 'Transaction deleted');
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
    required this.onToday,
  });
  final DateTime month;
  final VoidCallback onPrev, onNext, onPick, onToday;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: onPrev,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Center(
            child: TextButton(
              onPressed: onPick,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    Dates.month(month),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
                  ),
                  Icon(Icons.arrow_drop_down_rounded, color: p.gold),
                ],
              ),
            ),
          ),
        ),
        if (!isCurrent) TextButton(onPressed: onToday, child: const Text('Today')),
        IconButton(
          tooltip: 'Next month',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _TotalsRow extends ConsumerWidget {
  const _TotalsRow({required this.incomeCents, required this.expenseCents, required this.label});
  final int incomeCents;
  final int expenseCents;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final net = incomeCents - expenseCents;
    Widget cell(
      String title,
      String value,
      Color color, {
      CrossAxisAlignment align = CrossAxisAlignment.start,
    }) => Expanded(
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text(title, style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      ),
    );
    return AltraCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Semantics(
        label: label,
        child: Row(
          children: [
            cell('Income', '+${ref.money(incomeCents)}', p.income),
            cell(
              'Expenses',
              '-${ref.money(expenseCents)}',
              p.text,
              align: CrossAxisAlignment.center,
            ),
            cell(
              'Net',
              '${net >= 0 ? '+' : ''}${ref.money(net)}',
              net < 0 ? p.expense : p.gold,
              align: CrossAxisAlignment.end,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.days,
    required this.dues,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime? selected;
  final Map<int, DayTotals> days;
  final Map<int, List<SubscriptionDue>> dues;
  final ValueChanged<DateTime> onSelect;

  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final today = Dates.today();
    final leading = month.weekday - DateTime.monday;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final cells = leading + count;
    final rows = (cells / 7).ceil();
    return Column(
      children: [
        Row(
          children: [
            for (final w in _weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final dayNum = r * 7 + c - leading + 1;
                      if (dayNum < 1 || dayNum > count) return const SizedBox(height: 50);
                      final date = DateTime(month.year, month.month, dayNum);
                      final t = days[dayNum];
                      final due = dues[dayNum];
                      final isSelected = selected != null && Dates.sameDay(selected!, date);
                      final isToday = Dates.sameDay(today, date);
                      return _DayCell(
                        day: dayNum,
                        hasIncome: (t?.incomeCents ?? 0) > 0,
                        hasExpense: (t?.expenseCents ?? 0) > 0,
                        hasSubscription: due != null,
                        selected: isSelected,
                        today: isToday,
                        label:
                            '${DateFormat('MMMM d').format(date)}'
                            '${t == null ? '' : ', ${t.count} ${t.count == 1 ? 'transaction' : 'transactions'}'}'
                            '${due == null ? '' : ', ${due.length == 1 ? 'subscription' : '${due.length} subscriptions'} due'}',
                        onTap: () => onSelect(date),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.hasIncome,
    required this.hasExpense,
    required this.hasSubscription,
    required this.selected,
    required this.today,
    required this.label,
    required this.onTap,
  });
  final int day;
  final bool hasIncome, hasExpense, hasSubscription, selected, today;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget dot(Color c) => Container(
      width: 6,
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: 50,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? p.gold : null,
                  border: today && !selected ? Border.all(color: p.gold, width: 1.5) : null,
                ),
                child: Text(
                  '$day',
                  style: TextStyle(
                    fontWeight: selected || today ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? p.onGold : p.text,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (hasIncome) dot(p.income),
                    if (hasExpense) dot(p.expense),
                    // Subscription due: a small gold ring, unlike the
                    // filled transaction dots.
                    if (hasSubscription)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: p.gold, width: 1.4),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subscriptions due on the selected day, with their payment status.
class _SubscriptionDues extends ConsumerWidget {
  const _SubscriptionDues({required this.dues});
  final List<SubscriptionDue> dues;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final cats = ref.watch(categoryMapProvider);
    return AltraCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.autorenew_rounded, size: 18, color: p.gold),
              const SizedBox(width: 8),
              Text(
                'Subscriptions due',
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          for (final d in dues)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.push('/subscriptions/${d.subscription.id}?cycle=${d.cycle.key}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    CategoryBadge(
                      iconKey: cats[d.subscription.categoryId]?.iconKey ?? 'other',
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.subscription.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${ref.money(d.subscription.amountCents)} · '
                            '${cats[d.subscription.categoryId]?.name ?? 'Uncategorized'}',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    PaymentStatusPill(status: d.status, cycle: d.cycle),
                    if (canMarkPaid(d.status) && d.subscription.active)
                      IconButton(
                        tooltip: 'Mark as paid',
                        icon: Icon(Icons.check_circle_outline_rounded, color: p.gold),
                        onPressed: () =>
                            recordSubscriptionPayment(context, ref, d.subscription, d.cycle),
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthYearDialog extends StatefulWidget {
  const _MonthYearDialog({required this.initial});
  final DateTime initial;

  @override
  State<_MonthYearDialog> createState() => _MonthYearDialogState();
}

class _MonthYearDialogState extends State<_MonthYearDialog> {
  late int _year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxYear = DateTime.now().year + 1;
    return AlertDialog(
      title: Row(
        children: [
          IconButton(
            tooltip: 'Previous year',
            onPressed: _year > 2000 ? () => setState(() => _year--) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(child: Center(child: Text('$_year'))),
          IconButton(
            tooltip: 'Next year',
            onPressed: _year < maxYear ? () => setState(() => _year++) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 300,
        child: GridView.count(
          shrinkWrap: true,
          crossAxisCount: 3,
          childAspectRatio: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (var m = 1; m <= 12; m++)
              Builder(
                builder: (_) {
                  final current = _year == widget.initial.year && m == widget.initial.month;
                  return OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: current ? p.gold.withValues(alpha: 0.18) : null,
                      side: BorderSide(color: current ? p.gold : p.border),
                    ),
                    onPressed: () => Navigator.pop(context, DateTime(_year, m)),
                    child: Text(Dates.monthShort(DateTime(_year, m))),
                  );
                },
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}
