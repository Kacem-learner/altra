import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import 'transaction_tile.dart';

enum _TypeFilter { all, income, expense }

sealed class _Item {}

class _MonthItem extends _Item {
  _MonthItem(this.month, this.income, this.expense);
  final DateTime month;
  int income;
  int expense;
}

class _DayItem extends _Item {
  _DayItem(this.day, this.income, this.expense);
  final DateTime day;
  int income;
  int expense;
}

class _TxItem extends _Item {
  _TxItem(this.tx);
  final TxRecord tx;
}

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  String _query = '';
  _TypeFilter _type = _TypeFilter.all;
  int? _categoryId;
  DateTimeRange? _range;

  bool get _filtered =>
      _query.isNotEmpty || _type != _TypeFilter.all || _categoryId != null || _range != null;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    _search.clear();
    setState(() {
      _query = '';
      _type = _TypeFilter.all;
      _categoryId = null;
      _range = null;
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
    );
    if (r != null) setState(() => _range = r);
  }

  Future<void> _pickCategory() async {
    final cats = (ref.read(categoriesProvider).value ?? const <CategoryRecord>[])
        .where((c) => _type == _TypeFilter.all || c.type == _type.name)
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
              child: Text('Filter by category',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('All categories'),
              onTap: () => Navigator.pop(ctx, -1),
            ),
            for (final c in cats)
              ListTile(
                leading: Icon(iconForKey(c.iconKey),
                    color: c.type == 'income' ? p.income : p.gold),
                title: Text(c.name + (c.archived ? ' (deleted)' : '')),
                subtitle: Text(c.type == 'income' ? 'Income' : 'Expense',
                    style: TextStyle(color: p.muted)),
                trailing: _categoryId == c.id ? Icon(Icons.check_rounded, color: p.gold) : null,
                onTap: () => Navigator.pop(ctx, c.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _categoryId = picked == -1 ? null : picked);
  }

  List<_Item> _build(List<TxRecord> txs, Map<int, CategoryRecord> cats) {
    final q = _query.toLowerCase();
    final items = <_Item>[];
    _MonthItem? month;
    _DayItem? day;
    for (final t in txs) {
      if (_type != _TypeFilter.all && t.type != _type.name) continue;
      if (_categoryId != null && t.categoryId != _categoryId) continue;
      if (_range != null &&
          !Dates.inRange(t.occurredAt, Dates.dateOnly(_range!.start),
              Dates.addDays(Dates.dateOnly(_range!.end), 1))) {
        continue;
      }
      if (q.isNotEmpty) {
        final desc = (t.description ?? '').toLowerCase();
        final cat = (cats[t.categoryId]?.name ?? '').toLowerCase();
        final pay = (t.paymentMethod ?? '').toLowerCase();
        if (!desc.contains(q) && !cat.contains(q) && !pay.contains(q)) continue;
      }
      final m = Dates.startOfMonth(t.occurredAt);
      if (month == null || month.month != m) {
        month = _MonthItem(m, 0, 0);
        items.add(month);
      }
      final d = Dates.dateOnly(t.occurredAt);
      if (day == null || day.day != d) {
        day = _DayItem(d, 0, 0);
        items.add(day);
      }
      if (t.type == 'income') {
        month.income += t.amountCents;
        day.income += t.amountCents;
      } else {
        month.expense += t.amountCents;
        day.expense += t.amountCents;
      }
      items.add(_TxItem(t));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final cats = ref.watch(categoryMapProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (_filtered)
            TextButton(onPressed: _clear, child: const Text('Clear filters')),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: () => context.push('/tx/new'),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v.trim()),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search description or category',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in _TypeFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(switch (f) {
                        _TypeFilter.all => 'All',
                        _TypeFilter.income => 'Income',
                        _TypeFilter.expense => 'Expenses',
                      }),
                      selected: _type == f,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _type = f;
                        final c = cats[_categoryId];
                        if (c != null && f != _TypeFilter.all && c.type != f.name) {
                          _categoryId = null;
                        }
                      }),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    avatar: const Icon(Icons.category_outlined, size: 18),
                    label: Text(_categoryId == null
                        ? 'Category'
                        : (cats[_categoryId]?.name ?? 'Category')),
                    selected: _categoryId != null,
                    showCheckmark: false,
                    onSelected: (_) => _pickCategory(),
                  ),
                ),
                FilterChip(
                  avatar: const Icon(Icons.date_range_rounded, size: 18),
                  label: Text(_range == null
                      ? 'Date range'
                      : '${Dates.short(_range!.start)} – ${Dates.short(_range!.end)}'),
                  selected: _range != null,
                  showCheckmark: false,
                  onSelected: (_) => _pickRange(),
                  onDeleted: _range == null ? null : () => setState(() => _range = null),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: txs.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(e),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No transactions yet',
                    message: 'Your income and expenses will appear here.',
                    actionLabel: 'Add transaction',
                    onAction: () => context.push('/tx/new'),
                  );
                }
                final items = _build(list, cats);
                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matches',
                    message: 'Try a different search or clear the filters.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  itemCount: items.length,
                  itemBuilder: (context, i) => switch (items[i]) {
                    _MonthItem m => _MonthHeader(item: m, first: i == 0),
                    _DayItem d => _DayHeader(item: d),
                    _TxItem t => TransactionTile(tx: t.tx),
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthHeader extends ConsumerWidget {
  const _MonthHeader({required this.item, required this.first});
  final _MonthItem item;
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(top: first ? 8 : 20, bottom: 4),
      child: AltraCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: p.surface,
        child: Row(
          children: [
            Expanded(
              child: Text(Dates.month(item.month),
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('In ${ref.money(item.income)}',
                    style: TextStyle(color: p.income, fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text('Out ${ref.money(item.expense)}',
                    style: TextStyle(color: p.expense, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends ConsumerWidget {
  const _DayHeader({required this.item});
  final _DayItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final parts = [
      if (item.income > 0) '+${ref.money(item.income)}',
      if (item.expense > 0) '-${ref.money(item.expense)}',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2, left: 4, right: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(Dates.relativeDay(item.day),
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          Text(parts.join('  '),
              style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }
}
