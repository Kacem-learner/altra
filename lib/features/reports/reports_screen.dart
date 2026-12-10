import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/report_calculator.dart';
import 'charts.dart';

enum _Span { week, month }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _Span _span = _Span.month;
  int _offset = 0; // 0 = current period, -1 = previous, ...

  (DateTime, DateTime, DateTime) _bounds(DateTime today) {
    if (_span == _Span.week) {
      final start = Dates.addDays(Dates.startOfWeek(today), 7 * _offset);
      return (start, Dates.addDays(start, 7), Dates.addDays(start, -7));
    }
    final start = DateTime(today.year, today.month + _offset, 1);
    return (start, DateTime(start.year, start.month + 1, 1), DateTime(start.year, start.month - 1, 1));
  }

  String _title(DateTime start, DateTime end) {
    if (_span == _Span.month) return Dates.month(start);
    if (_offset == 0) return 'This week';
    if (_offset == -1) return 'Last week';
    return '${Dates.short(start)} – ${Dates.short(Dates.addDays(end, -1))}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final today = ref.watch(todayProvider);
    final txs = ref.watch(transactionsProvider);
    final cats = ref.watch(categoryMapProvider);
    final symbol = ref.watch(currencyProvider).symbol;

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: txs.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.bar_chart_rounded,
              title: 'No data to report yet',
              message: 'Record a few transactions and your summaries will appear here.',
              actionLabel: 'Add transaction',
              onAction: () => context.push('/tx/new'),
            );
          }
          final input = [
            for (final t in list)
              ReportTx(t.occurredAt, t.type == 'income', t.categoryId, t.amountCents),
          ];
          final (start, end, prevStart) = _bounds(today);
          final r = ReportCalculator.period(
              txs: input, start: start, end: end, previousStart: prevStart);
          final months = ReportCalculator.monthly(input, Dates.startOfMonth(today), 6);

          // Category slices: top 5 + Other, colors in fixed order.
          final colors = p.chartColors;
          final slices = <DonutSlice>[];
          var other = 0;
          for (var i = 0; i < r.byCategory.length; i++) {
            final c = r.byCategory[i];
            if (i < 5) {
              slices.add(DonutSlice(cats[c.categoryId]?.name ?? 'Unknown', c.cents, colors[i]));
            } else {
              other += c.cents;
            }
          }
          if (other > 0) slices.add(DonutSlice('Other categories', other, p.chartOther));

          final change = r.previousExpenseCents == 0
              ? null
              : ((r.expenseCents - r.previousExpenseCents) * 100 / r.previousExpenseCents).round();
          final spanWord = _span == _Span.week ? 'week' : 'month';
          final days = [for (var i = 0; i < r.days; i++) Dates.addDays(start, i)];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              SegmentedButton<_Span>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Span.week, label: Text('Weekly')),
                  ButtonSegment(value: _Span.month, label: Text('Monthly')),
                ],
                selected: {_span},
                onSelectionChanged: (v) => setState(() {
                  _span = v.first;
                  _offset = 0;
                }),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous $spanWord',
                    onPressed: () => setState(() => _offset--),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(_title(start, end),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  IconButton(
                    tooltip: 'Next $spanWord',
                    onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AltraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Spent', style: TextStyle(color: p.muted)),
                    Text(ref.money(r.expenseCents),
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                    if (change != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(children: [
                          Icon(change > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                              size: 18, color: change > 0 ? p.expense : p.income),
                          const SizedBox(width: 6),
                          Text(
                            change == 0
                                ? 'Same as the previous $spanWord'
                                : '${change.abs()}% ${change > 0 ? 'more' : 'less'} than the previous $spanWord',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        ]),
                      ),
                    const Divider(height: 28),
                    Row(
                      children: [
                        Expanded(child: _Figure('Income', ref.money(r.incomeCents), p.income)),
                        Expanded(
                            child: _Figure('Net', ref.money(r.netCents),
                                r.netCents < 0 ? p.expense : p.text)),
                        Expanded(
                            child: _Figure('Daily average',
                                ref.money(r.averageDailyExpenseCents), p.text)),
                      ],
                    ),
                  ],
                ),
              ),
              const SectionHeader('Spending trend'),
              AltraCard(
                padding: const EdgeInsets.fromLTRB(8, 18, 16, 8),
                child: r.expenseCents == 0
                    ? _NoData('No spending in this $spanWord')
                    : _span == _Span.week
                        ? SpendingBarChart(
                            values: r.dailyExpense,
                            labels: [for (final d in days) Dates.day(d).substring(0, 3)],
                            tooltipLabels: [for (final d in days) Dates.day(d)],
                            symbol: symbol,
                            highlightLast: false,
                          )
                        : TrendLineChart(
                            values: r.dailyExpense,
                            labels: [for (final d in days) '${d.day}'],
                            tooltipLabels: [for (final d in days) Dates.day(d)],
                            symbol: symbol,
                          ),
              ),
              const SectionHeader('Spending by category'),
              AltraCard(
                child: slices.isEmpty
                    ? _NoData('No spending in this $spanWord')
                    : CategoryDonut(slices: slices, symbol: symbol),
              ),
              const SectionHeader('Income vs expenses · last 6 months'),
              AltraCard(
                padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
                child: IncomeExpenseChart(
                  labels: [for (final m in months) Dates.monthShort(m.month)],
                  tooltipLabels: [for (final m in months) Dates.month(m.month)],
                  income: [for (final m in months) m.incomeCents],
                  expense: [for (final m in months) m.expenseCents],
                  symbol: symbol,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ),
      ],
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(child: Text(text, style: TextStyle(color: context.palette.muted))),
      );
}
