import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/subscription_schedule.dart';
import '../subscriptions/subscription_widgets.dart';
import '../transactions/transaction_tile.dart';

/// Home: greeting, available balance, this month's spending, one Add button
/// and the latest few transactions. Details live in Calendar, Reports,
/// Budget and Allowance.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String greeting(DateTime now) {
    final h = now.hour;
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
    final hello = greeting(DateTime.now());

    return Scaffold(
      body: SafeArea(
        child: balance.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(e),
          data: (b) {
            final list = txs.value ?? const [];
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Row(
                  children: [
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => context.push('/profile'),
                      child: ProfileAvatar(avatar: s.avatar, name: s.displayName, size: 48),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.displayName.isEmpty ? hello : '$hello,',
                              style: TextStyle(color: p.muted, fontSize: 14)),
                          if (s.displayName.isNotEmpty)
                            Text(s.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _BalanceCard(balanceCents: b.balanceCents),
                const SizedBox(height: 14),
                _MonthSummary(
                  month: DateTime.now(),
                  spentCents: b.monthExpenseCents,
                  incomeCents: b.monthIncomeCents,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 56,
                  child: FilledButton.icon(
                    onPressed: () => context.push('/tx/new'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add transaction'),
                  ),
                ),
                const _UpcomingPayments(),
                const SizedBox(height: 28),
                SectionHeader('Recent transactions',
                    action: list.isEmpty ? null : 'See all',
                    onAction: () => context.go('/history')),
                if (list.isEmpty)
                  AltraCard(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      message: 'Tap Add transaction to record your first income or expense.',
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
  const _BalanceCard({required this.balanceCents});
  final int balanceCents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: p.darkLeather,
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Available balance',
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
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              ref.money(balanceCents),
              style: TextStyle(
                fontSize: 44,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: balanceCents < 0 ? p.expense : p.gold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthSummary extends ConsumerWidget {
  const _MonthSummary({
    required this.month,
    required this.spentCents,
    required this.incomeCents,
  });
  final DateTime month;
  final int spentCents;
  final int incomeCents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return AltraCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      onTap: () => context.go('/reports'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Spent in ${Dates.month(month).split(' ').first}',
                    style: TextStyle(color: p.muted, fontSize: 13)),
                const SizedBox(height: 2),
                Text(ref.money(spentCents),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Income', style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 2),
              Text(ref.money(incomeCents),
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: p.income)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Subscriptions due within the reminder period or overdue. Always shown in
/// the app, so nothing is missed when notifications are turned off.
class _UpcomingPayments extends ConsumerWidget {
  const _UpcomingPayments();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final views = ref.watch(subscriptionViewsProvider).value ?? const <SubscriptionView>[];
    final soon = views
        .where((v) =>
            v.status == PaymentStatus.overdue ||
            v.status == PaymentStatus.dueToday ||
            v.status == PaymentStatus.dueSoon)
        .toList()
      ..sort((a, b) => a.next!.due.compareTo(b.next!.due));
    if (soon.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader('Upcoming payments',
              action: 'Subscriptions', onAction: () => context.push('/subscriptions')),
          AltraCard(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Column(
              children: [
                for (final v in soon)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push('/subscriptions/${v.record.id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(Icons.autorenew_rounded, color: p.gold, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(v.record.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(
                                  '${ref.money(v.record.amountCents)} · '
                                  '${paymentStatusLabel(v.status!, v.next!, DateTime.now())}'
                                  ' (${Dates.short(v.next!.due)})',
                                  style: TextStyle(
                                      color: v.status == PaymentStatus.overdue
                                          ? p.expense
                                          : p.muted,
                                      fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                recordSubscriptionPayment(context, ref, v.record, v.next!),
                            child: const Text('Mark paid'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
