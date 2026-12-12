import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/subscription_repository.dart';
import '../../data/services/subscription_schedule.dart';
import '../settings/reminder_sync.dart';
import 'subscription_widgets.dart';

class SubscriptionDetailScreen extends ConsumerWidget {
  const SubscriptionDetailScreen({super.key, required this.id, this.cycleKey});
  final int id;

  /// A billing cycle to show (from a reminder); defaults to the next payment.
  final String? cycleKey;

  Future<void> _setCancelled(
      BuildContext context, WidgetRef ref, SubscriptionRecord s, bool cancel) async {
    if (cancel &&
        !await confirmAction(
          context,
          title: 'Cancel ${s.name}?',
          message: 'No more due dates or reminders. Payments already recorded stay in your '
              'history, Calendar and reports. You can reactivate it later.',
          confirmLabel: 'Cancel subscription',
          destructive: true,
        )) {
      return;
    }
    await ref.read(subscriptionRepositoryProvider).setCancelled(s.id, cancel);
    await syncReminders(ref);
    if (context.mounted) {
      showMessage(context, cancel ? '${s.name} cancelled' : '${s.name} reactivated');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, SubscriptionRecord s) async {
    if (!await confirmAction(
      context,
      title: 'Delete ${s.name}?',
      message: 'This removes the subscription. It has no recorded payments.',
      confirmLabel: 'Delete',
      destructive: true,
    )) {
      return;
    }
    try {
      await ref.read(subscriptionRepositoryProvider).delete(s.id);
      if (context.mounted) {
        context.popOrHome();
        showMessage(context, '${s.name} deleted');
      }
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final subs = ref.watch(subscriptionsProvider);
    final payments = ref.watch(subscriptionPaymentsProvider).value ?? const [];
    final txs = {
      for (final t in ref.watch(transactionsProvider).value ?? const <TxRecord>[]) t.id: t,
    };
    final now = ref.watch(todayProvider);

    return subs.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(e)),
      data: (list) {
        final s = list.where((x) => x.id == id).firstOrNull;
        if (s == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.autorenew_rounded,
              title: 'Subscription not found',
              message: 'It may have been deleted.',
            ),
          );
        }
        final cat = ref.watch(categoryMapProvider)[s.categoryId];
        final mine = payments.where((x) => x.subscriptionId == s.id).toList()
          ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
        final paid = {for (final x in mine) x.cycle};
        final next = SubscriptionSchedule.nextPayment(s.plan, paid, now);
        final asked = cycleKey == null ? null : SubscriptionSchedule.parseCycle(s.plan, cycleKey!);
        final shown = (asked != null && s.active) ? asked : next;
        final status = shown == null
            ? null
            : SubscriptionSchedule.statusOf(shown, paid, now, next: next);

        Widget row(IconData icon, String label, String value) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: p.champagne),
                  const SizedBox(width: 14),
                  SizedBox(width: 110, child: Text(label, style: TextStyle(color: p.muted))),
                  Expanded(
                      child: Text(value,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w500))),
                ],
              ),
            );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Subscription'),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => context.push('/subscriptions/${s.id}/edit'),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) {
                  switch (v) {
                    case 'cancel':
                      _setCancelled(context, ref, s, true);
                    case 'reactivate':
                      _setCancelled(context, ref, s, false);
                    case 'delete':
                      _delete(context, ref, s);
                  }
                },
                itemBuilder: (_) => [
                  if (s.active)
                    const PopupMenuItem(value: 'cancel', child: Text('Cancel subscription'))
                  else
                    const PopupMenuItem(value: 'reactivate', child: Text('Reactivate')),
                  if (mine.isEmpty)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Row(
                children: [
                  CategoryBadge(iconKey: cat?.iconKey ?? 'other', size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: Theme.of(context).textTheme.titleLarge),
                        Text(s.active ? 'Active · monthly' : 'Cancelled',
                            style: TextStyle(color: s.active ? p.gold : p.muted)),
                      ],
                    ),
                  ),
                  Text(ref.money(s.amountCents),
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
                ],
              ),
              const SizedBox(height: 18),
              if (shown != null && status != null)
                AltraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                                status == PaymentStatus.paid ? 'Payment' : 'Next payment',
                                style: TextStyle(color: p.muted)),
                          ),
                          PaymentStatusPill(status: status, cycle: shown),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(DateFormat('EEEE, MMMM d, yyyy').format(shown.due),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.go(
                                  '/history?date=${DateFormat('yyyy-MM-dd').format(shown.due)}'),
                              icon: const Icon(Icons.calendar_month_rounded, size: 18),
                              label: const Text('Calendar'),
                            ),
                          ),
                          if (canMarkPaid(status)) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () =>
                                    recordSubscriptionPayment(context, ref, s, shown),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('Mark as paid'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                )
              else
                AltraCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Cancelled. No due dates or reminders.',
                            style: TextStyle(color: p.muted)),
                      ),
                      TextButton(
                        onPressed: () => _setCancelled(context, ref, s, false),
                        child: const Text('Reactivate'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              AltraCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    row(Icons.category_outlined, 'Category', cat?.name ?? 'Uncategorized'),
                    row(Icons.event_repeat_rounded, 'Repeats',
                        'Monthly on day ${s.plan.billingDay}'
                        '${s.plan.billingDay > 28 ? ' (or last day)' : ''}'),
                    if (s.paymentMethod != null)
                      row(Icons.account_balance_wallet_outlined, 'Payment label',
                          s.paymentMethod!),
                    if (s.description != null)
                      row(Icons.notes_rounded, 'Description', s.description!),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const SectionHeader('Payment history'),
              if (mine.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No payments recorded yet.',
                      textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                )
              else
                AltraCard(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Column(
                    children: [
                      for (final pay in mine)
                        ListTile(
                          leading: Icon(Icons.check_circle_rounded, color: p.income),
                          title: Text('Due ${Dates.dayYear(pay.dueDate)}'),
                          subtitle: Text(
                            txs[pay.transactionId] == null
                                ? 'Recorded'
                                : 'Paid ${Dates.dayYear(txs[pay.transactionId]!.occurredAt)}',
                            style: TextStyle(color: p.muted),
                          ),
                          trailing: Text(
                            txs[pay.transactionId] == null
                                ? ''
                                : '-${ref.money(txs[pay.transactionId]!.amountCents)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          onTap: () => context.push('/tx/${pay.transactionId}'),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                'Each payment is a normal expense, so it appears in Calendar, Reports and '
                'budgets. Deleting that expense marks the payment as not recorded again.',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
        );
      },
    );
  }
}
