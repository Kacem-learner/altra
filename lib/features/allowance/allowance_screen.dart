import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import 'allowance_history_screen.dart';
import 'record_allowance.dart';

class AllowanceScreen extends ConsumerWidget {
  const AllowanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final config = ref.watch(settingsProvider.select((s) => s.allowance));
    final summaryAsync = ref.watch(allowanceSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Allowance'),
        actions: [
          if (config != null)
            IconButton(
              tooltip: 'Edit allowance setup',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => context.push('/allowance/setup'),
            ),
        ],
      ),
      body: config == null
          ? ListView(
              children: [
                EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Set up your allowance',
                  message:
                      'Tell ALTRA how much you receive and how often. You will see what is left and a suggested daily spending limit.',
                  actionLabel: 'Set up allowance',
                  onAction: () => context.push('/allowance/setup'),
                ),
                const _BudgetLink(),
              ],
            )
          : summaryAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(e),
              data: (summary) {
                final cur = summary?.current;
                if (summary == null || cur == null) {
                  return ListView(children: [
                    EmptyState(
                      icon: Icons.event_rounded,
                      title: 'Starts ${Dates.dayYear(config.startDate)}',
                      message: 'Allowance tracking begins on your start date.',
                    ),
                    const _BudgetLink(),
                  ]);
                }
                Widget line(String label, String value, {Color? color}) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Expanded(child: Text(label, style: TextStyle(color: p.muted))),
                        Text(value,
                            style: TextStyle(fontWeight: FontWeight.w600, color: color)),
                      ]),
                    );
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    if (!cur.recorded) ...[
                      AllowancePendingBanner(period: cur.period),
                      const SizedBox(height: 12),
                    ],
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: p.darkLeather,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${config.schedule.label} · ${Dates.short(cur.period.start)} – ${Dates.short(Dates.addDays(cur.period.end, -1))}',
                            style: TextStyle(color: p.champagne, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          Text('Remaining allowance', style: TextStyle(color: p.champagne)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              ref.money(cur.remainingCents),
                              style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: cur.remainingCents < 0 ? p.expense : p.gold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          LevelBar(
                              ratio: cur.progress,
                              level: levelForRatio(cur.progress),
                              height: 10),
                          const SizedBox(height: 8),
                          Text(
                            cur.availableCents > 0
                                ? '${(cur.progress * 100).round()}% of this period\'s allowance spent'
                                : 'No allowance recorded yet for this period',
                            style: TextStyle(color: p.champagne, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AltraCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Suggested daily limit',
                                    style: TextStyle(color: p.muted, fontSize: 12)),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(ref.money(summary.dailyLimitCents),
                                      style: TextStyle(
                                          color: p.gold,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 20)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AltraCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Next allowance',
                                    style: TextStyle(color: p.muted, fontSize: 12)),
                                const SizedBox(height: 4),
                                Text(
                                  summary.daysLeft == 1
                                      ? 'Tomorrow'
                                      : 'In ${summary.daysLeft} days',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800, fontSize: 20),
                                ),
                                Text(Dates.day(cur.period.end),
                                    style: TextStyle(color: p.muted, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AltraCard(
                      child: Column(
                        children: [
                          line('Received this period', ref.money(cur.receivedCents)),
                          if (config.carryover)
                            line('Carried over', ref.money(cur.carryInCents)),
                          line('Spent this period', ref.money(cur.spentCents)),
                          const Divider(height: 18),
                          line('Total allowance received', ref.money(summary.totalReceivedCents)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SectionHeader('Allowance history',
                        action: 'See all',
                        onAction: () => context.push('/allowance/history')),
                    AltraCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Column(
                        children: [
                          for (final h in summary.history.take(3))
                            AllowancePeriodRow(summary: h, carryover: config.carryover),
                        ],
                      ),
                    ),
                    const _BudgetLink(),
                  ],
                );
              },
            ),
    );
  }
}

class _BudgetLink extends StatelessWidget {
  const _BudgetLink();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: AltraCard(
        onTap: () => context.push('/budgets'),
        child: Row(
          children: [
            Icon(Icons.donut_large_rounded, color: p.gold),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Spending budgets', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      ),
    );
  }
}
