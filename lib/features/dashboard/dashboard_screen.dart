import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/budget_calculator.dart';
import '../allowance/record_allowance.dart';
import '../reports/charts.dart';
import '../transactions/transaction_tile.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(settingsProvider);
    final txs = ref.watch(transactionsProvider);
    final balance = ref.watch(balanceProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/tx/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: balance.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(e),
          data: (b) {
            final list = txs.value ?? const [];
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                Row(
                  children: [
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => context.push('/profile'),
                      child: ProfileAvatar(avatar: s.avatar, name: s.displayName, size: 46),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.displayName.isEmpty ? _greeting() : '${_greeting()},',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                          if (s.displayName.isNotEmpty)
                            Text(s.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/branding/altra_mark.png',
                          width: 38, height: 38, semanticLabel: 'ALTRA'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _BalanceCard(b: b),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                          label: 'Total income',
                          value: ref.money(b.incomeCents),
                          icon: Icons.south_west_rounded,
                          color: p.income),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatTile(
                          label: 'Total expenses',
                          value: ref.money(b.expenseCents),
                          icon: Icons.north_east_rounded,
                          color: p.expense),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _StatTile(
                  label: "Today's expenses",
                  value: ref.money(b.todayExpenseCents),
                  icon: Icons.today_rounded,
                  color: p.gold,
                  wide: true,
                ),
                const SizedBox(height: 12),
                if (s.isStudent) const _AllowanceMini() else const _BudgetMini(),
                const SizedBox(height: 8),
                SectionHeader('Last 7 days',
                    action: 'Reports', onAction: () => context.go('/reports')),
                AltraCard(
                  padding: const EdgeInsets.fromLTRB(8, 18, 16, 8),
                  child: _WeekChart(list: list),
                ),
                const SizedBox(height: 8),
                SectionHeader('Recent transactions',
                    action: list.isEmpty ? null : 'See all',
                    onAction: () => context.go('/history')),
                if (list.isEmpty)
                  AltraCard(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      message: 'Tap Add to record your first income or expense.',
                      actionLabel: 'Add transaction',
                      onAction: () => context.push('/tx/new'),
                    ),
                  )
                else
                  AltraCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Column(
                      children: [
                        for (final t in list.take(5)) TransactionTile(tx: t, showDate: true),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({required this.b});
  final BalanceSummary b;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final negative = b.balanceCents < 0;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: p.darkLeather,
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Tracked balance',
                  style: TextStyle(color: p.champagne, fontWeight: FontWeight.w500)),
              const Spacer(),
              Tooltip(
                message:
                    'Starting balance + recorded income − recorded expenses. ALTRA does not read your bank or e-wallet balances.',
                triggerMode: TooltipTriggerMode.tap,
                showDuration: const Duration(seconds: 5),
                child: Icon(Icons.info_outline_rounded, size: 18, color: p.champagne),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              ref.money(b.balanceCents),
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: negative ? p.expense : p.gold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'This month: +${ref.money(b.monthIncomeCents)}  ·  -${ref.money(b.monthExpenseCents)}',
            style: TextStyle(color: p.champagne, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.wide = false,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AltraCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: p.muted, fontSize: 12)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekChart extends ConsumerWidget {
  const _WeekChart({required this.list});
  final List<TxRecord> list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final start = Dates.addDays(today, -6);
    final values = List<int>.filled(7, 0);
    for (final t in ref.watch(transactionsProvider).value ?? const <TxRecord>[]) {
      if (t.type != 'expense') continue;
      final i = Dates.daysBetween(start, t.occurredAt);
      if (i >= 0 && i < 7) values[i] += t.amountCents;
    }
    final days = [for (var i = 0; i < 7; i++) Dates.addDays(start, i)];
    if (values.every((v) => v == 0)) {
      return SizedBox(
        height: 110,
        child: Center(
          child: Text('No spending in the last 7 days',
              style: TextStyle(color: context.palette.muted)),
        ),
      );
    }
    return SpendingBarChart(
      values: values,
      labels: [for (final d in days) Dates.day(d).substring(0, 3)],
      tooltipLabels: [for (final d in days) Dates.relativeDay(d)],
      symbol: ref.watch(currencyProvider).symbol,
      height: 150,
    );
  }
}

class _AllowanceMini extends ConsumerWidget {
  const _AllowanceMini();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final summary = ref.watch(allowanceSummaryProvider).value;
    final config = ref.watch(settingsProvider.select((s) => s.allowance));
    if (config == null) {
      return AltraCard(
        onTap: () => context.push('/allowance/setup'),
        child: Row(
          children: [
            Icon(Icons.account_balance_wallet_outlined, color: p.gold),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Set up your allowance to see a daily spending limit',
                  style: TextStyle(fontWeight: FontWeight.w500)),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      );
    }
    final cur = summary?.current;
    if (summary == null || cur == null) {
      return AltraCard(
        child: Text('Your allowance tracking starts on ${Dates.dayYear(config.startDate)}.',
            style: TextStyle(color: p.muted)),
      );
    }
    return Column(
      children: [
        if (!cur.recorded) ...[
          AllowancePendingBanner(period: cur.period),
          const SizedBox(height: 12),
        ],
        AltraCard(
          onTap: () => context.go('/plan'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Allowance left', style: TextStyle(color: p.muted, fontSize: 12)),
                        Text(ref.money(cur.remainingCents),
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                                color: cur.remainingCents < 0 ? p.expense : p.text)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Suggested per day',
                          style: TextStyle(color: p.muted, fontSize: 12)),
                      Text(ref.money(summary.dailyLimitCents),
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 20, color: p.gold)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LevelBar(ratio: cur.progress, level: levelForRatio(cur.progress)),
              const SizedBox(height: 8),
              Text(
                '${summary.daysLeft} ${summary.daysLeft == 1 ? 'day' : 'days'} until next allowance',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BudgetMini extends ConsumerWidget {
  const _BudgetMini();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final statuses = ref.watch(budgetStatusesProvider).value ?? const <BudgetStatus>[];
    final total = statuses.where((s) => s.isTotal).firstOrNull;
    final alerts = statuses.where((s) => s.level != BudgetLevel.ok).length;
    if (total == null) {
      return AltraCard(
        onTap: () => context.go('/plan'),
        child: Row(
          children: [
            Icon(Icons.donut_large_rounded, color: p.gold),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Set a monthly budget to keep spending in check (optional)',
                  style: TextStyle(fontWeight: FontWeight.w500)),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      );
    }
    return AltraCard(
      onTap: () => context.go('/plan'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Monthly budget', style: TextStyle(color: p.muted, fontSize: 12)),
              const Spacer(),
              if (alerts > 0)
                Row(children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: p.warning),
                  const SizedBox(width: 4),
                  Text('$alerts ${alerts == 1 ? 'alert' : 'alerts'}',
                      style: TextStyle(color: p.warning, fontSize: 12.5)),
                ]),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            total.remainingCents >= 0
                ? '${ref.money(total.remainingCents)} left'
                : '${ref.money(-total.remainingCents)} over budget',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: total.remainingCents < 0 ? p.expense : p.text,
            ),
          ),
          const SizedBox(height: 10),
          LevelBar(ratio: total.ratio, level: total.level),
          const SizedBox(height: 8),
          Text('${ref.money(total.spentCents)} of ${ref.money(total.budget.limitCents)} spent',
              style: TextStyle(color: p.muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}
